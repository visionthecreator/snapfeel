// Indicator ⇄ panel: click to expand, ⤓ to collapse, remembered position, no false "moves".
// Run: node tests/indicatortest.mjs plugin/code.js
import fs from 'node:fs'; import vm from 'node:vm';
const src = fs.readFileSync(process.argv[2], 'utf8');
let failures = 0;
const ok = (c, m) => { console.log((c ? 'PASS ' : 'FAIL ') + m); if (!c) failures++; };
const wait = (ms) => new Promise(r => setTimeout(r, ms));

function world({ command = 'auto', store = {}, indicator } = {}) {
  const handlers = {}, sent = [], errors = [], sizes = [];
  let ui = false, pos = { x: 600, y: 400 }, shown = false, showOpts = null;
  const page = { id: 'P', type: 'PAGE', guides: [], removed: false, selection: [], children: [], on() {}, off() {} };
  if (indicator) store.settings = { v: 2, features: {}, indicator };
  const need = () => { if (!ui) throw new Error('in x: No UI to send a message to.'); };
  const figma = { command, root: { name: 'Doc' }, currentPage: page,
    viewport: { zoom: 1, bounds: { x: 0, y: 0, width: 1200, height: 800 } },
    on: (e, f) => handlers[e] = f, notify() {}, closePlugin() { ui = false; },
    showUI(_, o) { ui = true; showOpts = o; shown = o.visible !== false; sizes.push([o.width, o.height]);
      if (o.position) pos = { x: Math.min(o.position.x, 1200 - o.width), y: Math.min(o.position.y, 800 - o.height) }; },
    ui: { postMessage: (m) => { need(); sent.push(m); }, resize: (w, h) => { need(); sizes.push([w, h]); },
      hide() { need(); shown = false; }, show() { need(); shown = true; },
      reposition: (x, y) => { need(); pos = { x, y }; },
      getPosition: () => { need(); return { windowSpace: { ...pos }, canvasSpace: { ...pos } }; },
      onmessage: null },
    clientStorage: { getAsync: async (k) => store[k], setAsync: async (k, v) => { store[k] = v; } } };
  const guard = (f) => () => { try { f(); } catch (e) { errors.push(String(e)); } };
  const ctx = vm.createContext({ figma, __html__: '', Math, JSON, console, Infinity, isFinite, isNaN, Promise, String,
    Object, Array, Date, setTimeout: (f, ms) => setTimeout(guard(f), Math.min(ms, 5)), clearTimeout,
    setInterval: (f) => setInterval(guard(f), 5), clearInterval });
  try { vm.runInContext(src, ctx); } catch (e) { errors.push(String(e)); }
  const fromUI = (m) => { try { figma.ui.onmessage(m); } catch (e) { errors.push(String(e)); } };
  return { sent, errors, sizes, store, fromUI, kill: () => { ui = false; },
    pos: () => pos, move: (x, y) => { pos = { x, y }; }, shown: () => shown, showOpts: () => showOpts,
    lastMode: () => [...sent].reverse().find(m => m.type === 'mode' || m.type === 'init').mode };
}

// 1) Started by the helper: indicator with a 20 px clickable strip.
let w = world();
await wait(30);
ok(w.showOpts() && w.showOpts().width === 70 && w.showOpts().height === 20, 'indicator window is 70×20 (header + "Settings" strip)');
ok(w.lastMode() === 'mini', 'UI told it is in indicator mode');

// 2) The user drags the indicator: the spot is saved.
w.move(900, 700); await wait(20);
const saved = w.store.chipPos2;
ok(saved && saved.ax === 'r' && saved.ay === 'b', 'manual move saved, anchored to the nearest corner (' + JSON.stringify(saved) + ')');

// 3) Click → panel opens in place, inside the window.
w.fromUI({ type: 'expand' });
ok(w.lastMode() === 'panel', 'click on the indicator opens the panel');
ok(w.sizes.some(([a, b]) => a === 280 && b === 360), 'panel resized to 280×360');
ok(w.shown(), 'panel visible');
const p = w.pos();
ok(p.x + 280 <= 1200 && p.y + 360 <= 800 && p.x >= 0 && p.y >= 0, 'panel kept inside the window (' + p.x + ',' + p.y + ')');
ok(p.x > 500 && p.y > 300, 'panel opened where the indicator was (bottom-right), not elsewhere');

// 4) While the panel is open, its position is not taken as a manual indicator move.
await wait(30);
ok(JSON.stringify(w.store.chipPos2) === JSON.stringify(saved), 'panel position not saved as the indicator position');
w.fromUI({ type: 'resize', width: 280, height: 420 });
ok(w.pos().y + 420 <= 800, 'panel growing taller stays inside the window');

// 5) ⤓ → back to the indicator at the remembered spot.
w.fromUI({ type: 'background' });
ok(w.lastMode() === 'mini', 'collapse returns to indicator mode');
ok(w.sizes.at(-1)[0] === 70 && w.sizes.at(-1)[1] === 20, 'indicator size restored');
ok(Math.abs(w.pos().x - 900) < 1 && Math.abs(w.pos().y - 700) < 1, 'indicator back at the spot the user chose (' + w.pos().x + ',' + w.pos().y + ')');
await wait(30);
ok(JSON.stringify(w.store.chipPos2) === JSON.stringify(saved), 'collapsing does not change the saved spot');

// 6) Expand twice / when already open: harmless.
w.fromUI({ type: 'expand' }); w.fromUI({ type: 'expand' });
ok(w.errors.length === 0 && w.lastMode() === 'panel', 'repeated expand is harmless');

// 7) Restart (new document / Figma restart): the saved spot is used.
const w2 = world({ store: { chipPos2: saved } });
await wait(30);
ok(Math.abs(w2.pos().x - 900) < 1 && Math.abs(w2.pos().y - 700) < 1, 'saved spot restored after a restart');

// 8) "Figma bar" style (hidden UI): the menu-bar "Settings" request still shows the panel.
const w3 = world({ indicator: 'figma' });
await wait(30);
ok(!w3.shown(), 'Figma-bar style starts hidden');
w3.fromUI({ type: 'expand' });
ok(w3.shown() && w3.lastMode() === 'panel', 'expand shows the panel from the hidden style');

// 9) UI gone: expand must not throw.
const w4 = world(); await wait(20); w4.kill();
w4.fromUI({ type: 'expand' }); await wait(20);
ok(w4.errors.length === 0, 'expand with the UI gone: no uncaught error (' + (w4.errors[0] || '') + ')');

// 10) Default spot: bottom-right corner, 12 px from the right and bottom (outer window 70×62);
//     it follows the corner when Figma's window is resized. An old "chipPos" (v1) is ignored.
const w5 = world({ store: { chipPos: { ax: 'l', ay: 't', dx: 5, dy: 5 } } });
w5.fromUI({ type: 'figmaWindow', info: { w: 1200, h: 830, top: 30 } }); await wait(30);
ok(w5.pos().x === 1200 - 12 - 70 && w5.pos().y === 800 - 12 - 62, 'default: 12 px right and bottom margins (' + w5.pos().x + ',' + w5.pos().y + ')');
w5.fromUI({ type: 'figmaWindow', info: { w: 1000, h: 660, top: 30 } }); await wait(30);
ok(w5.pos().x === 1000 - 12 - 70 && w5.pos().y === 630 - 12 - 62, 'window resized: still 12 px from the corner (' + w5.pos().x + ',' + w5.pos().y + ')');
ok(!w5.store.chipPos2, 'resize is not taken as a manual move');
w5.fromUI({ type: 'expand' }); w5.fromUI({ type: 'background' });
ok(w5.pos().x === 918 && w5.pos().y === 556, 'minimize returns exactly to the previous spot');
ok(w5.errors.length === 0, 'no errors (default corner)');

ok(w.errors.length + w2.errors.length + w3.errors.length === 0, 'no uncaught errors overall');
console.log(failures ? failures + ' FAILED' : 'ALL PASS');
process.exit(failures ? 1 : 0);
