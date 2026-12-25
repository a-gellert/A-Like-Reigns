#!/usr/bin/env node
// Снимки экрана для карточки игры: 4 языка, портрет 1080×1920 и ландшафт 1920×1080 (снимает сборка из bundle/web).
//   node tools/store/shots.js [язык]      → store/screens/<язык>/<portrait|landscape>_<номер>.jpg
'use strict';
const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');
const ROOT = path.resolve(__dirname, '../..');
const TMP = path.join(ROOT, 'captures/store/shots');
const VIEW = { portrait: ['540x960', 2], landscape: ['1280x720', 1.5] };
const STEPS = ['ready', 'wait:0.6', 'shot:2', 'tap:tab_heroes', 'wait:0.6', 'shot:3', 'tap:hero_ice_mage', 'wait:0.6', 'shot:4', 'tap:close',
  'tap:tab_shop', 'tap:buy_big', 'wait:4.2', 'shot:5', 'tap:chest_close', 'tap:tab_home', 'tap:fight', 'until:window.__game.screen=="draft",5', 'wait:0.6', 'shot:6', 'tap:fight', 'wait:3.2', 'aim:2,B1', 'wait:0.35', 'shot:1'];
for (const lang of process.argv[2] ? [process.argv[2]] : ['ru', 'en', 'tr', 'pt']) {
  for (const [view, [size, dpr]] of Object.entries(VIEW)) {
    const r = spawnSync('node', [path.join(ROOT, 'tools/web_smoke.js'), path.join(ROOT, 'bundle/web/duel4x4'), TMP, '--platform=1', `--lang=${lang}`, `--size=${size}`, `--dpr=${dpr}`,
      '--save=@' + path.join(ROOT, 'tools/web/save_show.json'), '--steps=' + STEPS.join(';')], { encoding: 'utf8', windowsHide: true });
    const bad = r.stdout.split('\n').filter(l => /fail|err/.test(l));
    console.log(lang, view, r.status === 0 ? 'ок' : 'ОШИБКА ' + bad.join(' '));
    if (r.status) { process.exitCode = 1; continue; }
    const out = path.join(ROOT, 'store/screens', lang);
    fs.mkdirSync(out, { recursive: true });
    for (let i = 1; i <= 6; i++) spawnSync('ffmpeg', ['-y', '-v', 'error', '-i', path.join(TMP, `${i}_${size}.png`), '-q:v', '2', path.join(out, `${view}_${i}.jpg`)], { windowsHide: true });
  }
}
