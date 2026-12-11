import fs from 'node:fs'; import vm from 'node:vm';
const src = fs.readFileSync(process.argv[2], 'utf8');
let failures = 0;
const ok = (cond, msg) => { console.log((cond ? 'PASS ' : 'FAIL ') + msg); if (!cond) failures++; };

async function scene(savedSettings, { guides = [{ axis: 'Y', offset: 333 }] } = {}) {
  const handlers = {}, pageHandlers = {}, sent = [], store = { settings: savedSettings };
  const node = (id, x, y, w, h, extra = {}) => Object.assign({ id, visible: true, removed: false, width: w, height: h, ax: x, ay: y,
    get absoluteBoundingBox() { return { x: this.ax, y: this.ay, width: this.width, height: this.height }; },
    get absoluteTransform() { return [[1, 0, this.ax], [0, 1, this.ay]]; } }, extra);
  const frame = node('F', 0, 0, 1000, 800, { type: 'FRAME',
    layoutGrids: [{ pattern: 'COLUMNS', alignment: 'STRETCH', gutterSize: 20, offset: 40, count: 12 }], guides });
  // A (100..200, y 100..150) and B (300..400, same row): reference horizontal gap = 100.
  const A = node('A', 100, 100, 100, 50, { type: 'RECTANGLE', parent: frame });
  const B = node('B', 300, 100, 100, 50, { type: 'RECTANGLE', parent: frame });
  const me = node('M', 600, 600, 40, 40, { type: 'RECTANGLE', parent: frame });
  frame.children = [A, B, me];
  const page = { type: 'PAGE', guides: [], children: [frame], selection: [me], on: (e, f) => pageHandlers[e] = f, off() {} };
  frame.parent = page;
  let t = 1e9;
  const figma = { command: '', root: { name: 'T' }, currentPage: page, viewport: { zoom: 1, bounds: { x: 0, y: 0, width: 1500, height: 1000 } },
    on: (e, f) => handlers[e] = f, showUI() {}, notify() {}, closePlugin() {},
    ui: { postMessage: (m) => sent.push(m), resize() {}, hide() {}, onmessage: null },
    clientStorage: { getAsync: async (k) => store[k], setAsync: async (k, v) => { store[k] = v; } } };
  const ctx = vm.createContext({ figma, __html__: '', Math, JSON, console, Infinity, isFinite, isNaN, Promise, String,
    Date: { now: () => t } });
  vm.runInContext(src, ctx);
  await new Promise(r => setTimeout(r, 10));
  const move = (x, y, dt = 50) => {
    me.ax = x; me.ay = y; t += dt; const n = sent.length;
    figma.ui.onmessage({ type: 'tick' });
    return sent.slice(n).filter(m => m.type === 'pulse').map(m => m.pattern);
  };
  return { move, store, sent, figma };
}

// ---- fresh install defaults
let s = await scene(undefined);
const st = s.store.settings;
ok(st.tolerance === 1 && st.cooldown === 80, 'defaults: tolerance 1 px, cooldown 80 ms');
ok(st.features.guides.on === false && st.features.frameEdges.on === false, 'defaults: generic guides off');
ok(['grids', 'frameCenter', 'centers', 'edges', 'spacing'].every(k => st.features[k].on), 'defaults: relevant alignments on');

// ---- alignments (pattern: grids 3, frameCenter 0, centers 6, edges 6, spacing 9)
ok(s.move(600, 610).length === 0, 'free move: no pulse');
ok(s.move(600, 333 - 20).length === 0, 'ruler guide (centre y=333) ignored when guides off');
ok(s.move(600, 100 + 0.6 + 200).length === 0, 'reset position');
ok(s.move(100, 300).join() === '6', 'left edge to A left edge -> edges (6)');
ok(s.move(100, 320).length === 0, 'stay aligned while moving perpendicular: no repeat');
ok(s.move(130, 320).join() === '6', 'centre 150 to A centre 150 -> centers (6)');
ok(s.move(131, 320).length === 0, 'leave');
ok(s.move(480, 320).join() === '0', 'centre 500 to frame centre -> frameCenter (0)');
ok(s.move(485, 333).length === 0, 'leave; y nowhere');
ok(s.move(40, 333).join() === '3', 'left edge on grid margin 40 -> grids (3)');
ok(s.move(55, 333).length === 0, 'leave (edge vs centre no longer cross-match)');
// Equal spacing: row y=100..150. Put M (w=40) at x=500 -> gap to B right (400) = 100 = A-B gap.
ok(s.move(500, 102).join() === '9', 'gap 100 equals existing A-B gap -> spacing (9)');
ok(s.move(500, 108).length === 0, 'still equally spaced: no repeat');
ok(s.move(520, 108).length === 0, 'leave spacing');
// Between A and B: A right 200, B left 300; M w=40 centred -> 230..270, gaps 30/30.
ok(s.move(230, 108).join() === '9', 'equidistant between A and B -> spacing (9)');
// Duplicate suppression: two alignments at once -> one pulse, highest priority
ok(s.move(700, 700).length === 0, 'reset');
let p = s.move(480, 380); // x centre 500 = frame centre, y centre 400 = frame centre (both frameCenter)
ok(p.length === 1 && p[0] === 0, 'two simultaneous alignments -> exactly one pulse');
// Cooldown: new alignment 30 ms after a pulse is swallowed
s.move(700, 700); s.move(100, 700, 200);
ok(s.move(100, 100 + 0, 30).length === 0, 'second alignment within 80 ms cooldown suppressed');
// Rearm: flapping in/out of the same line quickly does not re-fire
s.move(700, 700, 500); s.move(100, 700, 200);
s.move(101.5, 700, 20); ok(s.move(100, 700, 20).length === 0, 'flap back within 180 ms: no re-fire');

// ---- guides on: they work independently
s.store.settings.features.guides.on = true;
s.figma.ui.onmessage({ type: 'settings', settings: s.store.settings });
s.move(700, 700, 500);
ok(s.move(700, 313, 200).join() === '6', 'guides enabled: centre on ruler guide -> pulse');

// ---- migration from v1 saved settings
const v1 = { enabled: true, tolerance: 0.5, cooldown: 40, poll: true, axisX: true, axisY: true,
  features: { guides: { on: true, pattern: 6 }, objects: { on: true, pattern: 2 }, frame: { on: true, pattern: 0 }, grids: { on: false, pattern: 3 } } };
s = await scene(v1);
const m = s.store.settings;
ok(m.v === 2 && m.tolerance === 1 && m.cooldown === 80, 'migration: new tolerance/cooldown');
ok(m.features.guides.on === false, 'migration: guides switched off');
ok(m.features.edges.pattern === 2 && m.features.centers.pattern === 2, 'migration: object pattern kept');
ok(m.features.grids.on === false, 'migration: user choice (grids off) kept');

// ---- perf: 400 siblings, 10k evaluations
console.log(failures ? `\n${failures} FAILED` : '\nALL PASS');
