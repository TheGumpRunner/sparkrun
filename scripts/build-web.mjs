// Copies the game (the same files GitHub Pages serves) into www/, which Capacitor packs into the apps,
// and adds Capacitor's runtime so the game can reach native GPS, sign-in links and haptics.
import { cpSync, mkdirSync, rmSync, readFileSync, writeFileSync } from 'node:fs';
rmSync('www', { recursive: true, force: true });
mkdirSync('www');
for (const f of ['config.js', 'supabase.js']) cpSync(f, 'www/' + f);
cpSync('node_modules/@capacitor/core/dist/capacitor.js', 'www/capacitor.js');
const tag = '<script src="config.js"></script>';
const html = readFileSync('index.html', 'utf8');
if (!html.includes(tag)) throw new Error('index.html no longer loads config.js; update scripts/build-web.mjs');
writeFileSync('www/index.html', html.replace(tag, '<script src="capacitor.js"></script>\n' + tag));
console.log('www/ is ready');
