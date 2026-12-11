// Snapfeel — haptic alignment feedback for Figma Design. Main thread (plugin sandbox).
// Read-only: never writes to the document. Settings live in figma.clientStorage (local, per user).

'use strict';

var SETTINGS_VERSION = 2;

// Relevant alignments are on by default; generic guides are off and fully independent.
var DEFAULTS = {
  v: SETTINGS_VERSION,
  enabled: true,
  compact: false,
  tolerance: 1,            // screen pixels (converted to canvas units with the zoom)
  cooldown: 80,            // ms, minimum gap between any two pulses
  rearm: 180,              // ms, same alignment cannot re-fire sooner than this after leaving it
  poll: true,              // sample geometry from the UI clock (events alone lag ~110 ms)
  indicator: 'mini',       // without panel: 'mini' = small static chip in a corner, 'figma' = Figma's own "Running…" bar
  axisX: true,
  axisY: true,
  features: {
    grids:       { on: true,  pattern: 3 },  // margins, columns, rows
    frameCenter: { on: true,  pattern: 0 },  // selection centre on frame centre
    centers:     { on: true,  pattern: 6 },  // centre to centre between elements
    edges:       { on: true,  pattern: 6 },  // edge to edge between elements
    spacing:     { on: true,  pattern: 9 },  // equal spacing between elements
    frameEdges:  { on: false, pattern: 6 },  // generic: selection edge on frame edge
    squareGrid:  { on: false, pattern: 6 },  // generic: uniform "Grid" layout grid (every N px)
    guides:      { on: false, pattern: 6 }   // generic: ruler guides (red)
  }
};

// Highest wins when several alignments start in the same sample (one pulse only).
var PRIORITY = { frameCenter: 8, grids: 7, centers: 6, edges: 5, spacing: 4, frameEdges: 3, squareGrid: 2, guides: 1 };

var MAX_SIBLINGS = 400;     // cap for candidate scan (keeps cost bounded on huge pages)
var MAX_GAP_SIBLINGS = 400; // cap for the reference-gap precomputation
var MAX_GRID_LINES = 600;
var IDLE_AFTER = 600;       // ms without movement before the UI clock drops to idle rate

var settings = clone(DEFAULTS);
var mode = 'panel';         // 'panel' | 'background'

// ---- tracking state -------------------------------------------------------
var tracked = [];           // selected SceneNodes
var trackedIds = {};
var parentId = null;
// Sorted target lines per axis, split by which part of the selection they match.
var T = emptyTargets();
var sibs = [];              // sibling boxes (for equal spacing)
var gapsX = [];             // sorted reference gaps between adjacent siblings
var gapsY = [];
var active = {};            // key -> kind (currently aligned)
var lastLeft = {};          // key -> timestamp it was left
var lastBox = null;
var lastPulse = 0;
var fast = false;
var lastMoveAt = 0;
var lastErr = null;
var stats = newStats();
var lastFlush = 0;

function clone(o) { return JSON.parse(JSON.stringify(o)); }
function newStats() { return { events: 0, polls: 0, moves: 0, pulses: 0, recovered: 0, log: [] }; }
function emptyTargets() { return { xEdge: [], xCenter: [], yEdge: [], yCenter: [] }; }

// ---- settings -------------------------------------------------------------
// Upgrades v1 settings (guides/objects/frame/grids) without losing user choices
// that still make sense; v1 tolerance/cooldown were defaults, so take the new ones.
function migrate(saved) {
  if (!saved || typeof saved !== 'object' || !saved.features) return clone(DEFAULTS);
  var s = clone(DEFAULTS);
  var f = saved.features;
  if (saved.v !== SETTINGS_VERSION) {
    s.enabled = saved.enabled !== false;
    s.axisX = saved.axisX !== false;
    s.axisY = saved.axisY !== false;
    s.poll = saved.poll !== false;
    if (f.grids) s.features.grids = { on: f.grids.on !== false, pattern: f.grids.pattern };
    if (f.objects) {
      s.features.edges.pattern = f.objects.pattern;
      s.features.centers.pattern = f.objects.pattern;
      s.features.edges.on = s.features.centers.on = f.objects.on !== false;
    }
    if (f.frame) { s.features.frameCenter = { on: f.frame.on !== false, pattern: f.frame.pattern }; }
    if (f.guides) s.features.guides.pattern = f.guides.pattern; // stays off by default
    return s;
  }
  for (var k in s) if (k !== 'features' && k in saved) s[k] = saved[k];
  for (var name in s.features) if (f[name]) s.features[name] = { on: !!f[name].on, pattern: f[name].pattern | 0 };
  return s;
}

// ---- UI lifecycle -----------------------------------------------------------
// figma.ui only exists between showUI and the plugin's end. Everything that talks to it
// (events, timers, helper messages) goes through send() / withUI(): before the UI exists,
// or after it is gone, messages wait in a small outbox (latest per type; stale haptic
// pulses are dropped, never played late) and are delivered right after 'init'.
// If the UI disappears while the plugin runs, it is recreated automatically.
var uiState = 'none';       // 'none' (not created yet / lost) | 'open' | 'closed' (plugin ending)
var outbox = {}, outboxOrder = [];
var cmdName = 'panel', bootLastBackground = null, uiRetry = null, uiRetries = 0;
var DROP_WHEN_NO_UI = { pulse: 1, rate: 1 };
function send(msg) {
  if (uiState !== 'open') { queue(msg); return false; }
  try { figma.ui.postMessage(msg); return true; }
  catch (err) { uiLost(err); queue(msg); return false; }
}
function queue(msg) {
  if (uiState === 'closed' || DROP_WHEN_NO_UI[msg.type]) return;
  if (!(msg.type in outbox)) outboxOrder.push(msg.type);
  outbox[msg.type] = msg;
}
function flushOutbox() {
  var order = outboxOrder, box = outbox;
  outbox = {}; outboxOrder = [];
  for (var i = 0; i < order.length && uiState === 'open'; i++) send(box[order[i]]);
}
// Runs f only while the UI exists; a failure means the UI went away.
function withUI(f) {
  if (uiState !== 'open') return false;
  try { f(); return true; } catch (err) { if (/No UI|showUI/.test(String(err))) uiLost(err); else lastErr = String(err); return false; }
}
function initMessage() {
  return { type: 'init', settings: settings, mode: mode, lastBackground: bootLastBackground, mainClock: mainClock,
    file: figma.root.name, command: cmdName };
}
function openUI() {
  if (uiState === 'closed') return;
  if (mode === 'mini') {
    figma.showUI(__html__, { width: MINI_W, height: MINI_H, themeColors: true, title: 'Snapfeel',
      visible: true, position: cornerOfViewport() });
  } else {
    figma.showUI(__html__, { width: 280, height: 360, themeColors: true, title: 'Snapfeel', visible: mode === 'panel' });
  }
  uiState = 'open';
  send(initMessage());      // always the first message of a UI
  flushOutbox();
}
function uiLost(err) {
  if (uiState === 'closed') return;
  noteCaught(err);
  uiState = 'none';
  stats.uiRecovered = (stats.uiRecovered || 0) + 1;
  if (uiRetry) return;
  // Recreate after a short pause; back off if it keeps failing (max ~10 s between tries).
  var delay = Math.min(10000, 300 * Math.pow(2, uiRetries++));
  uiRetry = setTimeout(function () {
    uiRetry = null;
    if (uiState !== 'none') return;
    try { openUI(); uiRetries = 0; chip.last = null; if (mode === 'mini') chipStart(); }
    catch (e) { uiLost(e); }
  }, delay);
}
function shutdown() {
  uiState = 'closed';
  outbox = {}; outboxOrder = [];
  if (clockTimer !== null) { clearTimeout(clockTimer); clockTimer = null; }
  if (chip.watch) { clearInterval(chip.watch); chip.watch = null; }
  if (uiRetry) { clearTimeout(uiRetry); uiRetry = null; }
}

// ---- node validity ----------------------------------------------------------
// Node objects can die at any time: delete, cut, undo/redo, ungroup, a collaborator's edit,
// a page being unloaded. Figma removes the node first and announces the new selection
// later, so the sampling clock can meet a dead reference in between. Reading .parent or
// geometry from it throws ("in get_parent: The node with id ... does not exist").
// Rule: references are checked before use, and any failure marks the cache dirty; the
// next sample rebuilds it from figma.currentPage.selection, which is always valid.
function alive(n) {
  try { return !!n && !n.removed; } catch (err) { return false; }
}
var RECOVER_MS = 2000, recoverUntil = 0;
var dirty = false;          // tracked nodes / targets must be rebuilt from the live selection
var targetsDirty = false;   // only the target lines must be rebuilt (a sibling changed)
var sibIds = {};            // ids of the siblings / parent used as targets

// ---- geometry helpers -----------------------------------------------------
function box(node) {
  var b;
  try { b = node.absoluteBoundingBox; } catch (err) { return null; }   // died meanwhile
  return b ? { x: b.x, y: b.y, w: b.width, h: b.height } : null;
}

function unionBox(nodes) {
  var x1 = Infinity, y1 = Infinity, x2 = -Infinity, y2 = -Infinity;
  for (var i = 0; i < nodes.length; i++) {
    var n = nodes[i];
    if (!alive(n)) continue;
    var b = box(n);
    if (!b) continue;
    if (b.x < x1) x1 = b.x;
    if (b.y < y1) y1 = b.y;
    if (b.x + b.w > x2) x2 = b.x + b.w;
    if (b.y + b.h > y2) y2 = b.y + b.h;
  }
  return x1 === Infinity ? null : { x: x1, y: y1, w: x2 - x1, h: y2 - y1 };
}

function isUnrotated(node) {
  var t = node.absoluteTransform;
  return Math.abs(t[0][1]) < 1e-6 && Math.abs(t[1][0]) < 1e-6;
}

function push(list, v, kind) { list.push({ v: v, kind: kind }); }

function addEdges(bx, kind) {
  push(T.xEdge, bx.x, kind); push(T.xEdge, bx.x + bx.w, kind);
  push(T.yEdge, bx.y, kind); push(T.yEdge, bx.y + bx.h, kind);
}
function addCenter(bx, kind) {
  push(T.xCenter, bx.x + bx.w / 2, kind);
  push(T.yCenter, bx.y + bx.h / 2, kind);
}

// Layout grid -> absolute line positions along one axis (column/row edges and margins).
function gridLines(g, origin, size, out) {
  if (g.visible === false) return;
  var n = 0;
  if (g.pattern === 'GRID') {
    var s = g.sectionSize;
    if (!(s > 0)) return;
    for (var p = 0; p <= size + 1e-6 && n < MAX_GRID_LINES; p += s, n++) push(out, origin + p, 'squareGrid');
    return;
  }
  var gut = g.gutterSize || 0, off = g.offset || 0, count = g.count, sec = g.sectionSize || 0;
  var start, width;
  if (g.alignment === 'STRETCH') {
    if (!isFinite(count) || count < 1) return;
    width = (size - 2 * off - (count - 1) * gut) / count;
    start = origin + off;
  } else {
    if (!(sec > 0)) return;
    if (!isFinite(count) || count < 1) count = Math.max(1, Math.floor((size + gut) / (sec + gut)));
    width = sec;
    var total = count * sec + (count - 1) * gut;
    if (g.alignment === 'MIN') start = origin + off;
    else if (g.alignment === 'MAX') start = origin + size - off - total;
    else start = origin + (size - total) / 2; // CENTER
  }
  for (var i = 0; i < count && n < MAX_GRID_LINES; i++, n += 2) {
    var a = start + i * (width + gut);
    push(out, a, 'grids');
    push(out, a + width, 'grids');
  }
}

function overlaps(a1, a2, b1, b2) { return a1 < b2 && b1 < a2; }

// Gaps between each sibling and its nearest neighbour along an axis (with overlap
// on the other axis): the spacings an element can be made "equal" to.
// Sorted by start along the axis, the first later element that begins after `a`
// ends and overlaps it on the other axis is its nearest neighbour: stop there.
function referenceGaps(list, horizontal) {
  var out = [];
  var n = Math.min(list.length, MAX_GAP_SIBLINGS);
  var s = list.slice(0, n).sort(horizontal ? function (p, q) { return p.x - q.x; } : function (p, q) { return p.y - q.y; });
  for (var i = 0; i < n; i++) {
    var a = s[i];
    var end = horizontal ? a.x + a.w : a.y + a.h;
    for (var j = i + 1; j < n; j++) {
      var b = s[j];
      var start = horizontal ? b.x : b.y;
      if (start < end + 0.5) continue;
      if (horizontal ? overlaps(a.y, a.y + a.h, b.y, b.y + b.h) : overlaps(a.x, a.x + a.w, b.x, b.x + b.w)) {
        out.push(start - end);
        break;
      }
    }
  }
  out.sort(function (p, q) { return p - q; });
  return out;
}

// Rebuild everything that does not move while dragging. Runs on selection change only.
function buildTargets() {
  T = emptyTargets(); sibs = []; gapsX = []; gapsY = []; sibIds = {}; targetsDirty = false;
  if (!tracked.length) return;
  var parent = null;
  try { parent = alive(tracked[0]) ? tracked[0].parent : null; } catch (err) { parent = null; }
  if (parent && !alive(parent)) parent = null;
  parentId = parent ? parent.id : null;
  if (!parent) return;
  sibIds[parent.id] = true;
  try { buildTargetsFrom(parent); }
  catch (err) { noteCaught(err); T = emptyTargets(); sibs = []; gapsX = []; gapsY = []; dirty = true; }
}

function buildTargetsFrom(parent) {
  var f = settings.features;

  if ('children' in parent && (f.edges.on || f.centers.on || f.spacing.on)) {
    var kids = parent.children;
    var vp = figma.viewport.bounds;
    var margin = Math.max(vp.width, vp.height);
    for (var i = 0; i < kids.length && sibs.length < MAX_SIBLINGS; i++) {
      var k = kids[i];
      var b = null;
      try { if (trackedIds[k.id] || k.removed || !k.visible) continue; b = box(k); } catch (err) { continue; }
      if (!b) continue;
      sibIds[k.id] = true;
      if (parent.type === 'PAGE' &&
          (b.x > vp.x + vp.width + margin || b.x + b.w < vp.x - margin ||
           b.y > vp.y + vp.height + margin || b.y + b.h < vp.y - margin)) continue;
      sibs.push(b);
      if (f.edges.on) addEdges(b, 'edges');
      if (f.centers.on) addCenter(b, 'centers');
    }
    if (f.spacing.on) { gapsX = referenceGaps(sibs, true); gapsY = referenceGaps(sibs, false); }
  }

  if (parent.type !== 'PAGE' && 'absoluteTransform' in parent) {
    var pb = box(parent);
    if (pb && f.frameCenter.on) addCenter(pb, 'frameCenter');
    if (pb && f.frameEdges.on) addEdges(pb, 'frameEdges');
    if (isUnrotated(parent)) {
      var ox = parent.absoluteTransform[0][2], oy = parent.absoluteTransform[1][2];
      if ((f.grids.on || f.squareGrid.on) && 'layoutGrids' in parent) {
        var grids = parent.layoutGrids;
        for (var j = 0; j < grids.length; j++) {
          var g = grids[j];
          if (!(g.pattern === 'GRID' ? f.squareGrid.on : f.grids.on)) continue;
          if (g.pattern !== 'ROWS') gridLines(g, ox, parent.width, T.xEdge);
          if (g.pattern !== 'COLUMNS') gridLines(g, oy, parent.height, T.yEdge);
        }
      }
      if (f.guides.on && 'guides' in parent) addGuides(parent.guides, ox, oy);
    }
  } else if (parent.type === 'PAGE' && f.guides.on) {
    addGuides(parent.guides, 0, 0);
  }

  var byV = function (a, b) { return a.v - b.v; };
  T.xEdge.sort(byV); T.xCenter.sort(byV); T.yEdge.sort(byV); T.yCenter.sort(byV);
}

// Ruler guides: Figma snaps both edges and centres to them.
function addGuides(list, ox, oy) {
  for (var q = 0; q < list.length; q++) {
    var gd = list[q];
    if (gd.axis === 'X') { push(T.xEdge, ox + gd.offset, 'guides'); push(T.xCenter, ox + gd.offset, 'guides'); }
    else { push(T.yEdge, oy + gd.offset, 'guides'); push(T.yCenter, oy + gd.offset, 'guides'); }
  }
}

// ---- matching -------------------------------------------------------------
function lowerBound(arr, x, get) {
  var lo = 0, hi = arr.length;
  while (lo < hi) { var mid = (lo + hi) >> 1; if (get(arr[mid]) < x) lo = mid + 1; else hi = mid; }
  return lo;
}
var getV = function (t) { return t.v; };
var getN = function (n) { return n; };

function match(values, targets, tol, axis, out) {
  for (var e = 0; e < values.length; e++) {
    var v = values[e];
    for (var i = lowerBound(targets, v - tol, getV); i < targets.length && targets[i].v <= v + tol; i++) {
      var t = targets[i];
      // One key per (axis, kind, line): several objects sharing a line count once,
      // and resizing while the same line stays aligned does not re-trigger.
      out[axis + '|' + t.kind + '|' + Math.round(t.v * 10)] = t.kind;
    }
  }
}

function hasGap(gaps, g, tol) {
  var i = lowerBound(gaps, g - tol, getN);
  return i < gaps.length && gaps[i] <= g + tol;
}

// Equal spacing: the gap to the nearest neighbour on one side equals the gap on the
// other side, or equals a gap that already exists between two other elements.
function spacing(b, tol, horizontal, gaps, out) {
  var lo = -Infinity, hi = Infinity;
  var a1 = horizontal ? b.x : b.y, a2 = horizontal ? b.x + b.w : b.y + b.h;
  for (var i = 0; i < sibs.length; i++) {
    var s = sibs[i];
    var s1 = horizontal ? s.x : s.y, s2 = horizontal ? s.x + s.w : s.y + s.h;
    if (horizontal ? !overlaps(s.y, s.y + s.h, b.y, b.y + b.h) : !overlaps(s.x, s.x + s.w, b.x, b.x + b.w)) continue;
    if (s2 <= a1 + tol && s2 > lo) lo = s2;
    if (s1 >= a2 - tol && s1 < hi) hi = s1;
  }
  var gL = a1 - lo, gR = hi - a2, axis = horizontal ? 'x' : 'y';
  var okL = isFinite(gL) && gL > 0.5, okR = isFinite(gR) && gR > 0.5;
  if (okL && okR && Math.abs(gL - gR) <= tol) { out[axis + '|spacing|' + Math.round(gL * 10)] = 'spacing'; return; }
  if (okL && hasGap(gaps, gL, tol)) out[axis + '|spacing|' + Math.round(gL * 10)] = 'spacing';
  if (okR && hasGap(gaps, gR, tol)) out[axis + '|spacing|' + Math.round(gR * 10)] = 'spacing';
}

function currentAlignments(b) {
  var tol = settings.tolerance / figma.viewport.zoom;
  var out = {};
  if (settings.axisX) {
    match([b.x, b.x + b.w], T.xEdge, tol, 'x', out);
    match([b.x + b.w / 2], T.xCenter, tol, 'x', out);
    if (settings.features.spacing.on) spacing(b, tol, true, gapsX, out);
  }
  if (settings.axisY) {
    match([b.y, b.y + b.h], T.yEdge, tol, 'y', out);
    match([b.y + b.h / 2], T.yCenter, tol, 'y', out);
    if (settings.features.spacing.on) spacing(b, tol, false, gapsY, out);
  }
  return out;
}

// ---- core loop ------------------------------------------------------------
// Rebuilds tracked nodes and targets from the live selection, seeding silently (a
// recovery must never buzz). Used after deletions, undo/redo, ungroup, page changes.
function resync() {
  dirty = false;
  var sel = [];
  try { sel = figma.currentPage.selection; } catch (err) { sel = []; }
  tracked = []; trackedIds = {};
  for (var i = 0; i < sel.length; i++) if (alive(sel[i])) { tracked.push(sel[i]); trackedIds[sel[i].id] = true; }
  buildTargets();
  reseed();
}
function reseed() {
  lastBox = tracked.length ? unionBox(tracked) : null;
  active = lastBox ? currentAlignments(lastBox) : {};
}
function trackedAlive() {
  for (var i = 0; i < tracked.length; i++) if (!alive(tracked[i])) return false;
  return true;
}

function evaluate(source) {
  if (dirty || (tracked.length && !trackedAlive())) {
    stats.recovered = (stats.recovered || 0) + 1;
    recoverUntil = Date.now() + RECOVER_MS;     // keep re-reading the selection for a moment
    resync();
    return;
  }
  if (!tracked.length) { if (Date.now() < recoverUntil) resync(); return; }
  try { evaluateLive(source); }
  catch (err) {
    // Any reference that died between the check and the read: never let it escape
    // (it would show "Plugin error" and stop the clock). Rebuild on the next sample.
    noteCaught(err);
    dirty = true;
  }
}
function noteCaught(err) {
  lastErr = String(err);
  stats.caught = (stats.caught || 0) + 1;
  stats.lastCaught = lastErr.slice(0, 120);
}

function evaluateLive(source) {
  if (targetsDirty && !fast) { buildTargets(); reseed(); return; }   // a sibling changed (idle)
  var p = tracked[0].parent;  // re-parented mid-drag (dropped into another frame)
  if ((p ? p.id : null) !== parentId) { buildTargets(); active = {}; }

  var b = unionBox(tracked);
  if (!b) return;
  if (lastBox && b.x === lastBox.x && b.y === lastBox.y && b.w === lastBox.w && b.h === lastBox.h) return;
  lastBox = b;

  var now = Date.now();
  stats.moves++;
  lastMoveAt = now;
  if (!fast) { fast = true; if (!mainClock) send({ type: 'rate', fast: true }); }
  if (stats.t) { if (stats.t.length < 40) stats.t.push(source[0] + (now - stats.t0)); }
  else { stats.t0 = now; stats.t = [source[0] + '0']; }

  var cur = currentAlignments(b);
  var best = null;
  for (var k in cur) {
    if (active[k]) continue;                                         // still aligned: silent
    if (lastLeft[k] && now - lastLeft[k] < settings.rearm) continue; // jitter guard
    if (!best || PRIORITY[cur[k]] > PRIORITY[best]) best = cur[k];
  }
  for (var a in active) if (!cur[a]) lastLeft[a] = now;            // exit detection
  active = cur;

  // One pulse per sample at most, plus a global cooldown: coinciding or
  // back-to-back alignments never stack into a double buzz.
  if (best && settings.enabled && now - lastPulse >= settings.cooldown) {
    lastPulse = now;
    stats.pulses++;
    if (stats.log.length < 30) stats.log.push(best + '@' + (now - stats.t0));
    send({ type: 'pulse', pattern: settings.features[best].pattern });
  }
}

function track() {
  // Seed silently: selecting something already aligned must not vibrate.
  try { resync(); } catch (err) { lastErr = String(err); tracked = []; trackedIds = {}; T = emptyTargets(); dirty = true; }
  lastLeft = {};
  send({ type: 'selection', count: tracked.length,
    targets: T.xEdge.length + T.xCenter.length + T.yEdge.length + T.yCenter.length });
  startClock();
}

// ---- event wiring ---------------------------------------------------------
var GEOMETRY = { x: 1, y: 1, width: 1, height: 1, relativeTransform: 1, rotation: 1, parent: 1 };

function onNodeChange(e) {
  if (!tracked.length) return;
  var changes = e.nodeChanges, geo = false;
  for (var i = 0; i < changes.length; i++) {
    var c = changes[i];
    if (c.type === 'DELETE') {
      if (trackedIds[c.id]) dirty = true;               // the selection itself is gone
      else if (sibIds[c.id]) targetsDirty = true;       // a target (or the parent) is gone
      continue;
    }
    if (c.type !== 'PROPERTY_CHANGE') continue;
    if (!trackedIds[c.id]) {
      // A sibling moved/resized (undo, redo, collaborator): refresh its line once idle.
      if (sibIds[c.id] && hasGeometry(c.properties)) targetsDirty = true;
      continue;
    }
    if (c.origin !== 'REMOTE' && hasGeometry(c.properties)) geo = true;
  }
  if (dirty && !trackedAlive()) { resync(); return; }
  if (geo) { stats.events++; evaluate('event'); }
  else if (dirty || targetsDirty) evaluate('event');
}
function hasGeometry(props) {
  for (var j = 0; j < props.length; j++) if (GEOMETRY[props[j]]) return true;
  return false;
}

var watchedPage = null;
function watchPage() {
  if (watchedPage) { try { watchedPage.off('nodechange', onNodeChange); } catch (err) {} }
  watchedPage = figma.currentPage;
  watchedPage.on('nodechange', onNodeChange);
}

// Background mode has no diagnostics panel: keep a small summary in clientStorage
// so the panel can show what happened in the last background session.
function flushBackgroundStats(force) {
  if (mode === 'panel') return;   // background and mini modes keep a session summary
  var now = Date.now();
  if (!force && now - lastFlush < 2000) return;
  lastFlush = now;
  figma.clientStorage.setAsync('lastBackground', { at: now, stats: stats }).catch(function () {});
}

function save() { figma.clientStorage.setAsync('settings', settings).catch(function () {}); }

// Registered by boot() once the UI exists: a page or selection event during the initial
// settings read (typical when a new document opens) is covered by boot's own track().
function wireEvents() {
  figma.on('selectionchange', function () { if (uiState !== 'closed') track(); });
  figma.on('currentpagechange', function () {
    if (uiState === 'closed') return;
    tracked = []; trackedIds = {}; sibIds = {};      // references of the old page: drop them
    try { watchPage(); } catch (err) { lastErr = String(err); }
    track();
  });
}
figma.on('close', function () { flushBackgroundStats(true); shutdown(); });

// ---- sampling clock -------------------------------------------------------
// Preferred: a timer in the main thread. It keeps full rate when the panel is
// hidden (Chromium throttles timers of hidden iframes: measured ~150 ms there).
// Fallback: the UI iframe drives 'tick' messages if the sandbox has no timers.
var FAST_MS = 8, IDLE_MS = 100;
var mainClock = typeof setTimeout === 'function';
var clockTimer = null;

function sample(source) {
  stats.polls++;
  evaluate(source);
  if (fast && Date.now() - lastMoveAt > IDLE_AFTER) {
    fast = false;
    if (!mainClock) send({ type: 'rate', fast: false });
    flushBackgroundStats(false);
  }
}

function clockLoop() {
  clockTimer = null;
  if (uiState === 'closed') return;
  if (!settings.enabled || !settings.poll) return;                    // restarted by track()/settings
  if (!tracked.length && !dirty && Date.now() >= recoverUntil) return;  // restarted by track()
  try { sample('poll'); } catch (err) { noteCaught(err); dirty = true; }
  if (clockTimer === null) clockTimer = setTimeout(clockLoop, fast ? FAST_MS : IDLE_MS);
}

function startClock() {
  if (!mainClock) return;
  if (clockTimer !== null) { clearTimeout(clockTimer); clockTimer = null; }
  if (tracked.length && settings.enabled && settings.poll) clockTimer = setTimeout(clockLoop, IDLE_MS);
}

var notifiedConn = false;
var silent = false;         // launched by the helper ('auto'): never show notifications
figma.ui.onmessage = function (msg) {
  var t = msg.type;
  if (t === 'tick') { if (!mainClock) sample('poll'); }
  else if (t === 'settings') { settings = msg.settings; save(); track(); }
  else if (t === 'stats') {
    send({ type: 'stats', stats: stats, zoom: figma.viewport.zoom, err: lastErr });
  }
  else if (t === 'resetStats') stats = newStats();
  else if (t === 'resize' && mode === 'panel') {
    withUI(function () { figma.ui.resize(msg.width || 280, Math.max(36, Math.min(800, msg.height | 0))); });
    if (panelFromChip) placePanel(msg.width || 280, msg.height | 0);
  }
  else if (t === 'expand') expand();
  else if (t === 'background') {
    // Leave the panel; the iframe (WebSocket + clock) keeps running either way.
    panelFromChip = null;
    if (settings.indicator === 'figma') {
      mode = 'background';
      send({ type: 'mode', mode: mode });
      withUI(function () { figma.ui.hide(); });
      figma.notify('Snapfeel keeps running. To reopen the panel: Plugins → Snapfeel → Open panel', { timeout: 3000 });
    } else {
      toMini();
    }
  }
  else if (t === 'figmaWindow') {
    chip.win = msg.info || null;
    if (chip.ready) placeChip();
  }
  else if (t === 'chipPos') {                 // moved in another tab
    if (msg.anchor && msg.anchor.ax) { chip.anchor = msg.anchor; if (chip.ready) placeChip(); }
  }
  else if (t === 'conn' && mode === 'background' && !notifiedConn && !silent) {
    notifiedConn = true;
    figma.notify(msg.ok ? 'Snapfeel is running in the background' : 'Snapfeel: haptics server not found. Is HapticWebPlugin installed in Logi Options+?',
      { timeout: 2500, error: !msg.ok });
  }
};

// ---- quiet indicator --------------------------------------------------------
// Figma shows its animated "Running <plugin> · Cancel" bar only while a plugin runs with
// a hidden UI. A visible but minimal window (70×0: just Figma's tiny header with the
// plugin icon and ×) replaces that bar with a small static chip in the bottom-right corner.
var MINI_W = 70, MINI_H = 20;     // content: one 20 px "Settings" strip under the header
function cornerOfViewport() {
  var b = figma.viewport.bounds;   // canvas space; Figma keeps the window inside the viewport
  return { x: b.x + b.width, y: b.y + b.height };
}
function toMini() {
  mode = 'mini';
  chip.last = null;                 // the panel's position is not a manual chip move
  send({ type: 'mode', mode: mode });
  withUI(function () { figma.ui.resize(MINI_W, MINI_H); figma.ui.show(); });
  if (chip.ready) placeChip(); else chipStart();
}

// Indicator → panel, in place: the panel opens where the indicator is (kept inside the
// window), and collapsing goes back to the indicator's remembered spot.
var PANEL_W = 280, PANEL_H = 360, panelFromChip = null;
function expand() {
  if (mode === 'panel' || uiState === 'closed') return;
  var from = mode === 'mini' ? chip.last : null;
  mode = 'panel';
  chip.last = null;
  panelFromChip = from ? { x: from.x, y: from.y } : null;
  send({ type: 'mode', mode: mode });
  withUI(function () {
    figma.ui.resize(settings && settings.compact ? 210 : PANEL_W, PANEL_H);
    figma.ui.show();
  });
  if (panelFromChip) placePanel(PANEL_W, PANEL_H);
}
function placePanel(w, h) {
  if (mode !== 'panel' || uiState !== 'open' || !panelFromChip) return;
  try {
    var m = viewMap(), a = chipArea(m), hd = CHIP_H - MINI_H;    // hd = Figma's header height
    // Keep the indicator's corner nearest to the window edge: grow up/left when it sits at the bottom/right.
    var right = panelFromChip.x + CHIP_W / 2 > a.w / 2, bottom = panelFromChip.y + CHIP_H / 2 > a.h / 2;
    var x = right ? panelFromChip.x + CHIP_W - (w + CHIP_W - MINI_W) : panelFromChip.x;
    var y = bottom ? panelFromChip.y + CHIP_H - (h + hd) : panelFromChip.y;
    x = Math.max(0, Math.min(a.w - w - (CHIP_W - MINI_W), x));
    y = Math.max(0, Math.min(a.h - h - hd, y));
    figma.ui.reposition(m.b.x + (x - m.ox) / m.z, m.b.y + (y - m.oy) / m.z);
  } catch (err) { lastErr = String(err); }
}

// ---- chip position ------------------------------------------------------------
// Positions are kept in Figma's "window space" (points, origin at the top-left of the
// area under the tab bar), which is the same in every document. figma.ui.reposition
// takes canvas coordinates, so each placement converts through the current viewport.
// The chosen spot is stored relative to the nearest window corner, so it follows that
// corner when the window is resized, and it is always clamped inside the window.
// The helper (if running) reports the window size and where Figma's "?" button is;
// without it the chip goes to the bottom-right corner of the canvas area.
var CHIP_W = MINI_W, CHIP_H = 42 + MINI_H;   // outer size of the indicator window: Figma's 42 px header + strip (measured on screen)
var CHIP_CX = 35, CHIP_CY = 21;   // centre of Figma's header from the window's top-left
var CHIP_KEY = 'chipPos2';         // v2: the default moved from over "?" to the corner
var chip = { anchor: null, win: null, last: null, watch: null, ready: false };

function viewMap() {
  var p = figma.ui.getPosition(), b = figma.viewport.bounds, z = figma.viewport.zoom;
  return { ox: p.windowSpace.x - (p.canvasSpace.x - b.x) * z, oy: p.windowSpace.y - (p.canvasSpace.y - b.y) * z, b: b, z: z };
}
function chipArea(m) {
  // With the helper: the whole window under the tab bar (some files show panels such as a
  // timeline under the canvas, so the canvas edge is not the window edge).
  if (chip.win && chip.win.top != null) return { w: chip.win.w, h: chip.win.h - chip.win.top, tabBar: chip.win.top };
  // Without it: the visible canvas area.
  return { w: m.ox + m.b.width * m.z, h: m.oy + m.b.height * m.z, tabBar: 0 };
}
var CHIP_MARGIN = 12;              // default spot: bottom-right corner, same right and bottom margin
function chipDefault(a) {
  return { x: a.w - CHIP_MARGIN - CHIP_W, y: a.h - CHIP_MARGIN - CHIP_H };
}
function fromAnchor(an, a) {
  return { x: an.ax === 'r' ? a.w - an.dx : an.dx, y: an.ay === 'b' ? a.h - an.dy : an.dy };
}
function toAnchor(p, a) {
  var r = p.x + CHIP_CX > a.w / 2, bt = p.y + CHIP_CY > a.h / 2;
  return { ax: r ? 'r' : 'l', ay: bt ? 'b' : 't', dx: r ? a.w - p.x : p.x, dy: bt ? a.h - p.y : p.y };
}
function clampTo(p, a) {
  return { x: Math.max(0, Math.min(a.w - CHIP_W, p.x)), y: Math.max(0, Math.min(a.h - CHIP_H, p.y)) };
}
function placeChip() {
  if (mode !== 'mini' || uiState !== 'open') return;
  try {
    var m = viewMap(), a = chipArea(m);
    var p = clampTo(chip.anchor ? fromAnchor(chip.anchor, a) : chipDefault(a), a);
    figma.ui.reposition(m.b.x + (p.x - m.ox) / m.z, m.b.y + (p.y - m.oy) / m.z);
    chip.last = figma.ui.getPosition().windowSpace;
  } catch (err) { lastErr = String(err); }
}
// Manual moves: Figma has no event for them, so the position is read once a second
// (only while the chip is shown; a cheap call). A change we did not make = the user's.
function watchChip() {
  if (chip.watch) return;
  chip.watch = setInterval(function () {
    if (mode !== 'mini' || !chip.last || uiState !== 'open') return;
    var p;
    try { p = figma.ui.getPosition().windowSpace; } catch (e) { if (/No UI|showUI/.test(String(e))) uiLost(e); return; }
    if (Math.abs(p.x - chip.last.x) < 1 && Math.abs(p.y - chip.last.y) < 1) return;
    chip.last = p;
    chip.anchor = toAnchor(p, chipArea(viewMap()));
    figma.clientStorage.setAsync(CHIP_KEY, chip.anchor).catch(function () {});
    send({ type: 'chipMoved', anchor: chip.anchor });   // the UI tells the helper
  }, 1000);
}
function chipStart() {
  figma.clientStorage.getAsync(CHIP_KEY).catch(function () { return null; }).then(function (saved) {
    if (uiState === 'closed') return;
    if (saved && saved.ax) chip.anchor = saved;
    // Wait briefly for the helper's window geometry; place anyway if it does not come.
    chip.ready = true;
    send({ type: 'where' });
    if (chip.win) placeChip();                       // geometry already here
    else setTimeout(function () { if (!chip.last) placeChip(); }, 400);
    watchChip();
  });
}

// ---- boot -----------------------------------------------------------------
(function boot() {
  var cmd = figma.command || 'panel';
  if (cmd === 'stop') { figma.closePlugin('Snapfeel stopped'); return; }
  // 'auto' = launched by the menu-bar helper: no panel, no notifications.
  silent = cmd === 'auto';
  var quiet = cmd === 'auto' || cmd === 'background';

  // Settings first: they decide which window to create.
  cmdName = cmd;
  var read = function (k) { return figma.clientStorage.getAsync(k).catch(function () { return undefined; }); };
  Promise.all([read('settings'), read('lastBackground')]).then(function (r) {
    if (uiState === 'closed') return;
    settings = migrate(r[0]);
    if (!r[0] || r[0].v !== SETTINGS_VERSION) save();
    bootLastBackground = r[1] || null;
    mode = !quiet ? 'panel' : settings.indicator === 'figma' ? 'background' : 'mini';
    openUI();
    wireEvents();
    try { watchPage(); } catch (err) { lastErr = String(err); }
    track();
    if (mode === 'mini') chipStart();
  }).catch(function (err) {
    // Last resort: never leave a running plugin without a window.
    noteCaught(err);
    if (uiState === 'none') { try { openUI(); wireEvents(); track(); } catch (e) { noteCaught(e); } }
  });
})();
