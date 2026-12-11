// UI lifecycle: no figma.ui call may run before showUI, events during boot must not break
// anything, and the plugin must recover if the UI goes away.
// Run: node tests/uilifecycletest.mjs plugin/code.js
import fs from 'node:fs'; import vm from 'node:vm';
const src = fs.readFileSync(process.argv[2], 'utf8');
let failures = 0;
const ok = (c, m) => { console.log((c ? 'PASS ' : 'FAIL ') + m); if (!c) failures++; };
const NO_UI = 'in postMessage: No UI to send a message to. Did you forget to create a UI by calling showUI?';

function world({ storageDelay = 30, storageFails = false, command = 'auto', timers = true } = {}) {
  const handlers = {}, pageHandlers = {}, sent = [], errors = [], store = {};
  let ui = false, showCount = 0, closed = false;
  const node = (id, x, y) => ({ id, type: 'RECTANGLE', visible: true, removed: false, width: 40, height: 40,
    absoluteBoundingBox: { x, y, width: 40, height: 40 }, absoluteTransform: [[1, 0, x], [0, 1, y]] });
  const mkPage = (id) => { const p = { id, type: 'PAGE', guides: [], removed: false, selection: [], children: [],
    on: (e, f) => pageHandlers[e] = f, off() {} }; return p; };
  const p1 = mkPage('P1'); const r = node('R', 10, 10); r.parent = p1; p1.children = [r]; p1.selection = [r];
  const need = (what) => { if (!ui) throw new Error(`in ${what}: No UI to send a message to. Did you forget to create a UI by calling showUI?`); };
  const timersQ = [];
  const guard = (f) => () => { try { f(); } catch (e) { errors.push(String(e)); } };
  const figma = { command, root: { name: 'Nuevo' }, currentPage: p1,
    viewport: { zoom: 1, bounds: { x: 0, y: 0, width: 1500, height: 1000 } },
    on: (e, f) => handlers[e] = f, notify() {}, closePlugin() { closed = true; ui = false; },
    showUI() { ui = true; showCount++; },
    ui: { postMessage: (m) => { need('postMessage'); sent.push(m); }, resize() { need('resize'); }, hide() { need('hide'); },
      show() { need('show'); }, reposition() { need('reposition'); },
      getPosition: () => { need('getPosition'); return { windowSpace: { x: 0, y: 0 }, canvasSpace: { x: 0, y: 0 } }; },
      close() { ui = false; }, onmessage: null },
    clientStorage: {
      getAsync: (k) => new Promise((res, rej) => setTimeout(() => storageFails ? rej(new Error('storage')) : res(store[k]), storageDelay)),
      setAsync: async (k, v) => { store[k] = v; } } };
  const ctx = vm.createContext({ figma, __html__: '', Math, JSON, console, Infinity, isFinite, isNaN, Promise, String, Object, Array,
    Date,
    ...(timers ? { setTimeout: (f, ms) => setTimeout(guard(f), Math.min(ms, 5)), clearTimeout, setInterval: (f, ms) => setInterval(guard(f), 5), clearInterval } : {}) });
  try { vm.runInContext(src, ctx); } catch (e) { errors.push(String(e)); }
  const fire = (name, ...a) => { const f = name === 'nodechange' ? pageHandlers[name] : handlers[name]; if (f) try { f(...a); } catch (e) { errors.push(String(e)); } };
  const fromUI = (m) => { try { figma.ui.onmessage && figma.ui.onmessage(m); } catch (e) { errors.push(String(e)); } };
  return { figma, sent, errors, fire, fromUI, mkPage, node, p1, kill: () => { ui = false; }, state: () => ({ ui, showCount, closed }) };
}
const wait = (ms) => new Promise(r => setTimeout(r, ms));

// 1) New document: page/selection events arrive while settings are still loading (before showUI).
let w = world();
w.fire('currentpagechange'); w.fire('selectionchange');
const P2 = w.mkPage('P2'); w.figma.currentPage = P2; w.fire('currentpagechange');
await wait(20);
ok(w.errors.length === 0, 'events before showUI: no "No UI" error (' + (w.errors[0] || '') + ')');
await wait(60);
ok(w.state().ui && w.errors.length === 0, 'UI created after boot, still no error');
ok(w.sent.some(m => m.type === 'init') && w.sent.findIndex(m => m.type === 'init') === 0, 'init is the first message the UI receives');
ok(w.sent.some(m => m.type === 'selection'), 'selection state delivered after init (not lost)');

// 2) Rapid page switching right after start.
w = world({ storageDelay: 40 });
for (let i = 0; i < 30; i++) { const p = w.mkPage('Q' + i); const n = w.node('N' + i, i, i); n.parent = p; p.children = [n]; p.selection = [n]; w.figma.currentPage = p; w.fire('currentpagechange'); w.fire('selectionchange'); await wait(2); }
await wait(100);
ok(w.errors.length === 0, '30 fast page switches during and after boot: no error');

// 3) Settings storage fails: the UI must still be created.
w = world({ storageFails: true });
await wait(60);
ok(w.state().ui, 'clientStorage failure: UI still created with defaults');
ok(w.errors.length === 0, 'clientStorage failure: no error');

// 4) UI disappears mid-session (closed / torn down): no uncaught error, UI recreated.
w = world({ storageDelay: 1 });
await wait(30);
const before = w.state().showCount;
w.kill();
w.fire('selectionchange'); w.fire('currentpagechange');
await wait(60);
ok(w.errors.length === 0, 'UI gone: events do not throw (' + (w.errors[0] || '') + ')');
ok(w.state().ui && w.state().showCount === before + 1, 'UI recreated automatically, once');

// 5) Messages from the UI (helper geometry, ticks) before boot finished.
w = world({ storageDelay: 40 });
w.fromUI({ type: 'figmaWindow', info: { w: 1000, h: 700, top: 38 } });
w.fromUI({ type: 'chipPos', anchor: { ax: 'r', ay: 'b', dx: 50, dy: 50 } });
w.fromUI({ type: 'tick' }); w.fromUI({ type: 'stats' }); w.fromUI({ type: 'where' });
await wait(120);
ok(w.errors.length === 0, 'UI/helper messages racing the boot: no error (' + (w.errors[0] || '') + ')');

// 6) "Detener" command: closes without creating a UI and without errors.
w = world({ command: 'stop' });
w.fire('selectionchange'); w.fire('currentpagechange');
await wait(30);
ok(w.state().closed && !w.state().ui && w.errors.length === 0, 'stop: closes cleanly, no UI, no error');

// 7) Plugin closing while timers are pending (tab closed / Cancel / ×).
w = world({ storageDelay: 1 });
await wait(20);
w.fire('close'); w.figma.closePlugin();
w.fire('selectionchange');
await wait(60);
ok(w.errors.length === 0, 'after close: pending timers and late events do nothing (' + (w.errors[0] || '') + ')');

console.log(failures ? failures + ' FAILED' : 'ALL PASS');
process.exit(0);
