#!/usr/bin/env node
// Видео для карточки: настоящий бой, снятый с релизной сборки, и музыка игры. 1280×720, до 28 секунд.
//   node tools/store/video.js [язык]      → store/video_<язык>.mp4 (русский и английский)
'use strict';
const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');
const ROOT = path.resolve(__dirname, '../..');
const TMP = path.join(ROOT, 'captures/store/video');
// враг ослаблен (duel.foe_hp), чтобы за два хода дойти до добивания и экрана победы
const STEPS = ['ready', 'tap:fight', 'until:window.__game.screen=="draft",5', 'wait:0.4', 'startcast:v', 'wait:0.8', 'tap:fight', 'wait:2.2',
  'card:0,B1', 'wait:0.9', 'card:0,B2', 'wait:0.9', 'card:0,B3', 'wait:0.9', 'tap:end_turn', 'until:window.__game.active=="A",9', 'wait:1.3',
  'card:0,B4', 'wait:1.1', 'card:2,B0', 'until:window.__game.result,8', 'wait:3.6', 'stopcast'];
for (const lang of process.argv[2] ? [process.argv[2]] : ['ru', 'en']) {
  fs.rmSync(TMP, { recursive: true, force: true });
  const r = spawnSync('node', [path.join(ROOT, 'tools/web_smoke.js'), path.join(ROOT, 'bundle/web/duel4x4'), TMP, `--lang=${lang}`, '--size=1280x720', '--cfg=duel.foe_hp=4',
    '--save=@' + path.join(ROOT, 'tools/web/save_show.json'), '--steps=' + STEPS.join(';')], { encoding: 'utf8', windowsHide: true });
  console.log(lang, r.stdout.split('\n').filter(l => /fail|err|frames/.test(l)).join(' '));
  if (!fs.existsSync(path.join(TMP, 'v.txt'))) { process.exitCode = 1; continue; }
  const out = path.join(ROOT, 'store', `video_${lang}.mp4`);
  const len = Math.min(27.8, fs.readFileSync(path.join(TMP, 'v.txt'), 'utf8').match(/duration ([\d.]+)/g).reduce((s, d) => s + Number(d.slice(9)), 0));
  const f = spawnSync('ffmpeg', ['-y', '-v', 'error', '-f', 'concat', '-i', path.join(TMP, 'v.txt'), '-i', path.join(ROOT, 'assets/music/music_battle.ogg'), '-t', String(len),
    '-vf', `fps=30,scale=1280:720,fade=t=out:st=${len - 0.5}:d=0.5`, '-af', `afade=t=in:d=0.4,afade=t=out:st=${len - 1.2}:d=1.2,volume=0.7`,
    '-c:v', 'libx264', '-crf', '25', '-preset', 'medium', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '128k', '-movflags', '+faststart', out], { encoding: 'utf8', windowsHide: true });
  if (f.status) { console.error(f.stderr); process.exitCode = 1; continue; }
  console.log(path.basename(out), len.toFixed(1) + ' с', (fs.statSync(out).size / 1e6).toFixed(1) + ' МБ');
}
