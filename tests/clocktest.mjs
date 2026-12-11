import fs from 'node:fs'; import vm from 'node:vm';
const src = fs.readFileSync(process.argv[2], 'utf8');
const node = (id, x, y, w, h, extra = {}) => Object.assign({ id, visible: true, removed: false, width: w, height: h, ax: x, ay: y,
  get absoluteBoundingBox() { return { x: this.ax, y: this.ay, width: this.width, height: this.height }; },
  get absoluteTransform() { return [[1, 0, this.ax], [0, 1, this.ay]]; } }, extra);
const frame = node('F', 0, 0, 1000, 800, { type: 'FRAME', layoutGrids: [], guides: [] });
const A = node('A', 100, 100, 100, 50, { parent: frame }); const me = node('M', 600, 600, 40, 40, { parent: frame });
frame.children = [A, me];
const page = { type: 'PAGE', guides: [], children: [frame], selection: [me], on() {}, off() {} }; frame.parent = page;
const sent = [];
const figma = { command: '', root: { name: 'T' }, currentPage: page, viewport: { zoom: 1, bounds: { x: 0, y: 0, width: 1500, height: 1000 } }, on() {}, showUI() {}, notify() {},
  ui: { postMessage: (m) => sent.push(m), resize() {}, hide() {} }, clientStorage: { getAsync: async () => undefined, setAsync: async () => {} } };
vm.runInContext(src, vm.createContext({ figma, __html__: '', Math, JSON, Infinity, isFinite, isNaN, Promise, String, Date, setTimeout, clearTimeout }));
await new Promise(r => setTimeout(r, 150));
me.ax = 100; // align left edge with A — nobody sends ticks; the main clock must catch it
await new Promise(r => setTimeout(r, 200));
const init = sent.find(m => m.type === 'init');
console.log(init.mainClock ? 'PASS main clock active' : 'FAIL main clock not active');
console.log(sent.some(m => m.type === 'pulse') ? 'PASS pulse produced by main-thread clock (no UI ticks)' : 'FAIL no pulse');
console.log(!sent.some(m => m.type === 'rate') ? 'PASS UI clock not asked to run' : 'FAIL UI rate messages sent');
process.exit(0);
