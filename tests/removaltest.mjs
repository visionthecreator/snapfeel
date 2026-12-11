// Deleted / invalidated nodes: they must never throw out of the plugin, and the engine must recover.
import fs from 'node:fs'; import vm from 'node:vm';
const src = fs.readFileSync(process.argv[2], 'utf8');
let failures = 0;
const ok = (c, m) => { console.log((c ? 'PASS ' : 'FAIL ') + m); if (!c) failures++; };
const dead = (id, what) => { throw new Error(`in ${what}: The node with id "${id}" does not exist`); };

function mk(id, x, y, w, h, extra = {}) {
  const n = { id, type: 'RECTANGLE', visible: true, _removed: false, _parent: null, _kids: null, width: w, height: h, ax: x, ay: y,
    get removed() { return this._removed; },
    get parent() { if (this._removed) dead(this.id, 'get_parent'); return this._parent; },
    get absoluteBoundingBox() { if (this._removed) dead(this.id, 'get_absoluteBoundingBox'); return { x: this.ax, y: this.ay, width: this.width, height: this.height }; },
    get absoluteTransform() { if (this._removed) dead(this.id, 'get_absoluteTransform'); return [[1, 0, this.ax], [0, 1, this.ay]]; },
  };
  Object.assign(n, extra);
  return n;
}
function adopt(parent, kids) {
  parent._kids = kids; kids.forEach(k => k._parent = parent);
  Object.defineProperty(parent, 'children', { configurable: true, get() { if (this._removed) dead(this.id, 'get_children'); return this._kids; } });
}
function kill(n) { n._removed = true; if (n._kids) n._kids.forEach(kill); if (n._parent && n._parent._kids) n._parent._kids = n._parent._kids.filter(k => k !== n); }

async function world({ timers = false } = {}) {
  const handlers = {}, pageHandlers = {}, sent = [], store = {};
  const frame = mk('F', 0, 0, 1000, 800, { type: 'FRAME', layoutGrids: [], guides: [] });
  const A = mk('A', 100, 100, 100, 50), B = mk('B', 300, 100, 100, 50), M = mk('M', 600, 600, 40, 40);
  adopt(frame, [A, B, M]);
  const page = { id: 'P1', type: 'PAGE', guides: [], removed: false, selection: [M], on: (e, f) => pageHandlers[e] = f, off() {} };
  adopt(page, [frame]);
  let t = 1e9, errors = [];
  const figma = { command: '', root: { name: 'T' }, currentPage: page, viewport: { zoom: 1, bounds: { x: 0, y: 0, width: 1500, height: 1000 } },
    on: (e, f) => handlers[e] = f, showUI() {}, notify() {}, closePlugin() {},
    ui: { postMessage: (m) => sent.push(m), resize() {}, hide() {}, show() {}, reposition() {}, getPosition: () => ({ windowSpace: { x: 0, y: 0 }, canvasSpace: { x: 0, y: 0 } }), onmessage: null },
    clientStorage: { getAsync: async (k) => store[k], setAsync: async (k, v) => { store[k] = v; } } };
  const pending = [];
  const ctx = vm.createContext({ figma, __html__: '', Math, JSON, console, Infinity, isFinite, isNaN, Promise, String, Object, Array,
    Date: { now: () => t },
    ...(timers ? { setTimeout: (f, ms) => { pending.push(f); return pending.length; }, clearTimeout() {}, setInterval() { return 1; } } : {}) });
  vm.runInContext(src, ctx);
  await new Promise(r => setTimeout(r, 10));
  const call = (f) => { try { f(); return null; } catch (e) { errors.push(String(e)); return e; } };
  const tick = (dt = 50) => { t += dt; const n = sent.length; call(() => figma.ui.onmessage({ type: 'tick' })); return sent.slice(n).filter(m => m.type === 'pulse'); };
  const runTimers = (dt = 10) => { t += dt; const fs2 = pending.splice(0); fs2.forEach(f => call(f)); return fs2.length; };
  const select = (sel) => { page.selection = sel; call(() => handlers.selectionchange()); };
  const nodeEvent = (changes) => call(() => pageHandlers.nodechange({ nodeChanges: changes }));
  return { figma, page, frame, A, B, M, sent, errors, tick, runTimers, select, nodeEvent, handlers, mk, adopt, kill, setT: (v) => t = v };
}

// 1) Delete the selected element: Figma removes it before announcing the new selection.
let w = await world();
w.kill(w.M);
w.tick(); w.tick();
console.log("  first error:", w.errors[0]);
ok(w.errors.length === 0, 'deleted selection, clock ticks before selectionchange: no error');
w.nodeEvent([{ type: 'DELETE', id: 'M', origin: 'LOCAL' }]);
ok(w.errors.length === 0, 'DELETE event for the tracked node: no error');
w.select([]);
ok(w.errors.length === 0, 'then selection becomes empty: no error');

// 2) Delete the parent frame (the selection goes with it).
w = await world();
w.kill(w.frame);
w.tick(); w.nodeEvent([{ type: 'DELETE', id: 'F', origin: 'LOCAL' }]); w.tick();
ok(w.errors.length === 0, 'parent frame deleted: no error');

// 3) Delete a sibling used as a target: no error, and the engine keeps working.
w = await world();
w.kill(w.A);
w.nodeEvent([{ type: 'DELETE', id: 'A', origin: 'LOCAL' }]);
w.M.ax = 700; w.M.ay = 700; w.tick(500);
w.M.ax = 300; w.M.ay = 700; let p = w.tick(200);      // left edge on B (still there)
ok(w.errors.length === 0 && p.length === 1, 'sibling deleted: B still aligns -> 1 pulse');
w.M.ax = 700; w.tick(500);
w.M.ax = 100; p = w.tick(200);                          // left edge where deleted A was
ok(p.length === 0, 'deleted sibling A is no longer a target (cache refreshed)');

// 4) Ungroup / undo of a creation: the tracked node vanishes and the selection moves to new nodes.
w = await world();
w.kill(w.M);
const N = w.mk('N', 650, 650, 40, 40); w.frame._kids.push(N); N._parent = w.frame;
w.page.selection = [N];                                  // Figma's selection already changed...
w.tick();                                                // ...but selectionchange not delivered yet
ok(w.errors.length === 0, 'ungroup/undo: stale reference, new selection pending -> no error');
N.ax = 700; N.ay = 700; w.tick(500);
N.ax = 300; p = w.tick(200);
ok(p.length === 1, 'engine recovers by itself onto the new selection (pulse on B edge)');

// 5) Duplicate (Cmd+D): selection moves to the copy.
w = await world();
const D = w.mk('D', 610, 610, 40, 40); w.frame._kids.push(D); D._parent = w.frame;
w.nodeEvent([{ type: 'CREATE', id: 'D', origin: 'LOCAL' }]);
w.select([D]);
D.ax = 700; D.ay = 700; w.tick(500);
D.ax = 600; D.ay = 700; p = w.tick(200);                  // left edge on original M (now a sibling)
ok(w.errors.length === 0 && p.length === 1, 'duplicate: original becomes a target -> 1 pulse');

// 6) Group: selection becomes a new group inside the frame; then move the group.
w = await world();
const G = w.mk('G', 600, 600, 40, 40, { type: 'GROUP' });
w.frame._kids = w.frame._kids.filter(k => k !== w.M); w.adopt(G, [w.M]); w.frame._kids.push(G); G._parent = w.frame;
w.select([G]);
G.ax = 700; G.ay = 700; w.tick(500);
G.ax = 300; p = w.tick(200);
ok(w.errors.length === 0 && p.length === 1, 'group: grouped selection aligns -> 1 pulse');

// 7) Move into another frame mid-drag (reparent), then that frame is deleted.
w = await world();
const F2 = w.mk('F2', 1200, 0, 300, 300, { type: 'FRAME', layoutGrids: [], guides: [] });
w.page._kids.push(F2); F2._parent = w.page; F2._kids = [];
Object.defineProperty(F2, 'children', { get() { if (this._removed) dead(this.id, 'get_children'); return this._kids; } });
w.frame._kids = w.frame._kids.filter(k => k !== w.M); F2._kids.push(w.M); w.M._parent = F2; w.M.ax = 1250;
w.tick();
w.kill(F2); w.tick(); w.tick();
ok(w.errors.length === 0, 'reparented into a frame that is then deleted: no error');

// 8) Page change: selection on another page; the old page's nodes may be unloaded.
w = await world();
const P2 = { id: 'P2', type: 'PAGE', guides: [], removed: false, selection: [], on() {}, off() {} };
const X = w.mk('X', 0, 0, 10, 10); w.adopt(P2, [X]); P2.selection = [X];
w.kill(w.M);
w.figma.currentPage = P2;
w.tick();
w.handlers.currentpagechange();
w.tick();
ok(w.errors.length === 0, 'page change with stale nodes: no error');

// 9) Main-thread clock survives an error and keeps sampling.
w = await world({ timers: true });
w.runTimers();
w.kill(w.M);
for (let i = 0; i < 5; i++) w.runTimers();
ok(w.errors.length === 0, 'timer clock: no uncaught error after deletion');
const N2 = w.mk('N2', 700, 700, 40, 40); w.frame._kids.push(N2); N2._parent = w.frame; w.page.selection = [N2];
let alive = 0; for (let i = 0; i < 5; i++) alive += w.runTimers();
ok(alive > 0, 'timer clock still running after the deletion (no frozen engine)');

// 10) Long session: many delete/create cycles do not grow state.
w = await world();
for (let i = 0; i < 2000; i++) {
  const n = w.mk('Z' + i, 600, 600, 40, 40); w.frame._kids.push(n); n._parent = w.frame;
  w.select([n]); n.ax = 600 + (i % 7); w.tick(20); w.kill(n); w.tick(20);
}
ok(w.errors.length === 0, '2000 create/delete cycles: no error');

console.log(failures ? failures + ' FAILED' : 'ALL PASS');
