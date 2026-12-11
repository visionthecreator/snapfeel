// Builds the two plugin variants from plugin/ into dist/:
//
//   dist/community/  For Figma Community. Self-contained: no helper, no localhost access.
//   dist/companion/  For use with Snapfeel Helper (auto-start). Imported into Figma once
//                    with Plugins → Development → Import plugin from manifest…
//
// Usage: node scripts/build-plugin.mjs [--community-id <id from Figma>]
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const pkg = JSON.parse(fs.readFileSync(path.join(root, 'version.json'), 'utf8'));
const arg = (name) => { const i = process.argv.indexOf(name); return i > 0 ? process.argv[i + 1] : null; };

const HAPTICS = 'wss://local.jmw.nz:41443';
const HELPER = 'ws://localhost:41445';

const variants = {
  community: {
    name: pkg.pluginName,
    // Figma assigns the real ID the first time the plugin is published; keep it in version.json.
    id: arg('--community-id') || pkg.communityPluginId || 'snapfeel-community-unpublished',
    helper: false,
    menu: [
      { name: 'Open panel', command: 'panel' },
      { name: 'Run in background', command: 'background' },
      { separator: true },
      { name: 'Stop', command: 'stop' },
    ],
    networkAccess: {
      allowedDomains: [HAPTICS],
      reasoning: 'local.jmw.nz resolves to 127.0.0.1: it is HapticWebPlugin, a free open-source Logi Options+ plugin ' +
        'running on your own computer that drives the haptic motor of the Logitech MX Master 4. ' +
        'Snapfeel only sends it one byte per pulse (the waveform number). No data leaves your computer.',
    },
  },
  companion: {
    name: pkg.companionPluginName,
    id: 'snapfeel-companion',
    helper: true,
    menu: [
      { name: 'Open panel', command: 'panel' },
      { name: 'Run in background', command: 'background' },
      { name: 'Start automatically', command: 'auto' },
      { separator: true },
      { name: 'Stop', command: 'stop' },
    ],
    networkAccess: {
      allowedDomains: [HAPTICS, HELPER],
      reasoning: 'local.jmw.nz resolves to 127.0.0.1: HapticWebPlugin (Logi Options+) on your computer, which drives ' +
        'the MX Master 4 haptic motor. localhost:41445 is Snapfeel Helper on your Mac, used for the on/off switch ' +
        'and to know in which documents the plugin is running. No data leaves your computer.',
    },
  },
};

const code = fs.readFileSync(path.join(root, 'plugin/code.js'), 'utf8');
const ui = fs.readFileSync(path.join(root, 'plugin/ui.html'), 'utf8');
const FLAG = 'var HELPER_ENABLED = true;';
if (!ui.includes(FLAG)) throw new Error('ui.html: helper flag not found');

for (const [key, v] of Object.entries(variants)) {
  const out = path.join(root, 'dist', key);
  fs.rmSync(out, { recursive: true, force: true });
  fs.mkdirSync(out, { recursive: true });
  const manifest = {
    name: v.name,
    id: v.id,
    api: '1.0.0',
    main: 'code.js',
    ui: 'ui.html',
    editorType: ['figma'],
    documentAccess: 'dynamic-page',
    menu: v.menu,
    networkAccess: v.networkAccess,
  };
  fs.writeFileSync(path.join(out, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
  // The product name in user-facing strings comes from version.json (see scripts/rename.sh).
  const named = (t) => t.replaceAll('Snapfeel', pkg.pluginName);
  fs.writeFileSync(path.join(out, 'code.js'), `// ${v.name} ${pkg.version}\n` + named(code));
  fs.writeFileSync(path.join(out, 'ui.html'), named(ui).replace(FLAG, `var HELPER_ENABLED = ${v.helper};`));
  console.log(`built dist/${key}  (${v.name}, id ${v.id})`);
}
