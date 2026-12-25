#!/usr/bin/env node
// Иконка и обложки магазина: собирает детали из captures/store/parts в невидимом браузере.
//   node tools/store/parts.js && node tools/store/covers.js [фильтр имени]
// Выход: store/icon_512.png, store/cover_<язык>_800x470.png, большие размеры — .jpg; без языка в имени — без надписи.
'use strict';
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');

const ROOT = path.resolve(__dirname, '../..');
const PARTS = path.join(ROOT, 'captures/store/parts');
const OUT = path.join(ROOT, 'store');
const url = p => 'file:///' + p.replace(/\\/g, '/').replace(/ /g, '%20');
const img = n => url(path.join(PARTS, n + '.png'));
const EDGE = ['C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Google/Chrome/Application/chrome.exe'].find(p => fs.existsSync(p));

const TITLE = { ru: ['Дуэль 4×4', 'Битва героев'], en: ['Duel 4×4', 'Hero Battle'], tr: ['Düello 4×4', 'Kahraman Savaşı'], pt: ['Duelo 4×4', 'Batalha de Heróis'] };
// размеры: Яндекс — 800×470; Playgama — 1920×1080, 800×800, 1080×1920
const SIZES = { '800x470': 'wide', '1920x1080': 'wide', '800x800': 'square', '1080x1920': 'tall' };

const CARD = { warrior_2: ['card_strike', '#4a90e8'], pyromancer_1: ['card_magic', '#e8602a'], lightning: ['card_spell', '#b45cff'], priestess_1: ['card_support', '#4cd45c'] };
const card = (id, w, x, y, rot, z = 5) => {
  const h = w * 1.4, [frame] = CARD[id];
  return `<div class="card" style="width:${w}px;height:${h}px;left:${x}px;top:${y}px;transform:translate(-50%,-50%) rotate(${rot}deg);z-index:${z}">
    <div class="art" style="background-image:url(${img('art_' + id)})"></div><img src="${img(frame)}"></div>`;
};
const fig = (id, size, x, y, o = {}) => `<img class="fig" src="${img(id)}" style="width:${size}px;left:${x}px;top:${y}px;z-index:${o.z || 3};
  transform:translate(-50%,-50%) scaleX(${o.flip ? -1 : 1}) rotate(${o.rot || 0}deg);filter:brightness(${o.b || 1}) drop-shadow(0 0 ${size * 0.012}px ${o.rim || '#000'}) drop-shadow(0 ${size * 0.02}px ${size * 0.03}px #000a)">`;

function bolt(w, h, seed) { // молния, которая делит кадр пополам
  let r = seed; const rnd = () => (r = (r * 16807) % 2147483647) / 2147483647;
  const line = (x0, y0, x1, y1, n, amp) => { const p = [[x0, y0]]; for (let i = 1; i < n; i++) p.push([x0 + (x1 - x0) * i / n + (rnd() - 0.5) * amp, y0 + (y1 - y0) * i / n + (rnd() - 0.5) * amp * 0.4]); p.push([x1, y1]); return p; };
  const main = line(w * 0.56, -20, w * 0.46, h + 20, 11, w * 0.075);
  let s = '';
  const draw = (p, k) => { const d = 'M' + p.map(q => q.map(v => v.toFixed(1)).join(' ')).join('L'); s += `<path d="${d}" stroke="#7a5cff" stroke-width="${26 * k}" opacity=".45" filter="url(#g)"/><path d="${d}" stroke="#8ad8ff" stroke-width="${11 * k}" filter="url(#g2)"/><path d="${d}" stroke="#fff" stroke-width="${5 * k}"/>`; };
  const k = Math.max(w, h) / 1100;
  for (const i of [2, 4, 5, 7, 9]) { const [x, y] = main[i], d = i % 2 ? 1 : -1; draw(line(x, y, x + d * w * (0.08 + rnd() * 0.10), y + h * (0.05 + rnd() * 0.10), 4, w * 0.03), k * 0.42); }
  draw(main, k);
  return `<svg style="position:absolute;inset:0;z-index:2" width="${w}" height="${h}" fill="none" stroke-linejoin="round" stroke-linecap="round"><defs><filter id="g" x="-50%" y="-10%" width="200%" height="120%"><feGaussianBlur stdDeviation="${16 * k}"/></filter><filter id="g2" x="-50%" y="-10%" width="200%" height="120%"><feGaussianBlur stdDeviation="${4 * k}"/></filter></defs>${s}</svg>`;
}
function sparks(w, h) {
  let r = 77, s = ''; const rnd = () => (r = (r * 16807) % 2147483647) / 2147483647;
  for (let i = 0; i < 90; i++) { const x = rnd() * w, y = rnd() * h, d = (1 + rnd() * 3.4) * w / 1100, c = x > w / 2 ? '#ff9a3a' : '#8ad8ff'; s += `<i style="left:${x}px;top:${y}px;width:${d}px;height:${d}px;background:#fff;box-shadow:0 0 ${d * 2}px ${d}px ${c};opacity:${0.35 + rnd() * 0.6}"></i>`; }
  return `<div class="sparks">${s}</div>`;
}
function title(t, cx, y, px, sub) {
  // надпись: тень, тёмный контур, золотой контур, золотая заливка с бликом
  const main = t[0], w = px * 6.4, h = px * 2.1;
  return `<svg class="title" style="left:${cx - w / 2}px;top:${y - px * 0.75}px" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" text-anchor="middle">
    <defs><linearGradient id="au" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fffbe0"/><stop offset=".45" stop-color="#ffd84e"/><stop offset=".52" stop-color="#f0a41e"/><stop offset="1" stop-color="#ffe27a"/></linearGradient></defs>
    <g font-family="T" font-weight="900" font-size="${px}" stroke-linejoin="round" letter-spacing="${px * 0.01}">
      <text x="${w / 2}" y="${px * 0.95 + px * 0.05}" fill="#000" stroke="#000" stroke-width="${px * 0.26}" opacity=".45">${main}</text>
      <text x="${w / 2}" y="${px * 0.95}" fill="#1c0e2e" stroke="#1c0e2e" stroke-width="${px * 0.24}">${main}</text>
      <text x="${w / 2}" y="${px * 0.95}" fill="#a8560e" stroke="#a8560e" stroke-width="${px * 0.09}">${main}</text>
      <text x="${w / 2}" y="${px * 0.93}" fill="url(#au)">${main}</text>
    </g>
    ${sub ? `<image href="${img('title_ribbon')}" x="${w / 2 - px * 2.35}" y="${px * 1.10}" width="${px * 4.7}" height="${px * 0.86}" preserveAspectRatio="none"/>
    <text x="${w / 2}" y="${px * (1.50 + 0.135 * Math.min(1, 12.5 / t[1].length))}" font-family="T" font-weight="800" font-size="${px * 0.40 * Math.min(1, 12.5 / t[1].length)}" fill="#fff4d8" stroke="#3a0a10" stroke-width="${px * 0.05}" paint-order="stroke" stroke-linejoin="round">${t[1]}</text>` : ''}
  </svg>`;
}

function scene(kind, w, h, t) {
  const u = kind === 'tall' ? w / 1080 : kind === 'square' ? w / 800 : w / 1920;
  const X = v => v * u, small = w === 800 && kind === 'wide';
  let bg, body;
  if (kind === 'wide') {
    bg = `background-size:${X(2300)}px;background-position:50% ${small ? 36 : 36}%`;
    const top = h / 2 + X(190);
    body = fig('archer', X(500), X(130), top - X(60), { b: 0.9, rim: '#4aa8ff', z: 2, rot: -5 }) + fig('pyromancer', X(600), X(690), top - X(30), { rim: '#ffb03a', z: 3, rot: 2 })
      + fig('warrior', X(800), X(400), top + X(10), { rim: '#7ac8ff', z: 4, rot: -3 })
      + fig('frost_orc', X(520), X(1800), top - X(60), { flip: 1, b: 0.9, rim: '#ff5a3a', z: 2, rot: -4 })
      + fig('cmdr_king', X(820), X(1530), top + X(5), { flip: 1, rim: '#ff4a2a', z: 4, rot: -3 })
      + card('priestess_1', X(196), X(700), h - X(96), -20, 6) + card('warrior_2', X(216), X(860), h - X(138), -7, 7) + card('pyromancer_1', X(216), X(1040), h - X(138), 6, 8) + card('lightning', X(196), X(1200), h - X(96), 19, 7)
      + (t ? title(t, w / 2, X(130), X(205), true) : '');
  } else if (kind === 'square') {
    bg = `background-size:${X(1300)}px;background-position:50% 30%`;
    body = fig('pyromancer', X(330), X(335), X(395), { rim: '#ffb03a', z: 3, rot: 2 }) + fig('warrior', X(500), X(190), X(500), { rim: '#7ac8ff', z: 4, rot: -4 })
      + fig('cmdr_king', X(510), X(612), X(500), { flip: 1, rim: '#ff4a2a', z: 4, rot: -4 })
      + card('priestess_1', X(120), X(262), X(705), -20, 6) + card('warrior_2', X(132), X(352), X(680), -7, 7) + card('pyromancer_1', X(132), X(450), X(680), 7, 8) + card('lightning', X(120), X(540), X(705), 20, 7)
      + (t ? title(t, w / 2, X(108), X(128), true) : '');
  } else {
    bg = `background-size:${X(2300)}px;background-position:50% 22%`;
    body = fig('demon', X(640), X(330), X(760), { rim: '#ff6a2a', z: 2, rot: -5 }) + fig('cmdr_lich', X(640), X(850), X(750), { flip: 1, rim: '#4affc0', z: 2, rot: -4, b: 0.95 })
      + fig('cmdr_king', X(900), X(590), X(830), { flip: 1, rim: '#ff4a2a', z: 3, rot: -2 })
      + fig('pyromancer', X(700), X(830), X(1380), { rim: '#ffb03a', z: 4, rot: 4 }) + fig('warrior', X(900), X(370), X(1420), { rim: '#7ac8ff', z: 5, rot: -3 })
      + card('priestess_1', X(230), X(250), X(1745), -20, 6) + card('warrior_2', X(255), X(440), X(1690), -7, 7) + card('pyromancer_1', X(255), X(645), X(1690), 7, 8) + card('lightning', X(230), X(835), X(1745), 20, 7)
      + (t ? title(t, w / 2, X(240), X(178), true) : '');
  }
  const tint = kind === 'tall' ? 'linear-gradient(180deg,#ff3a1a66 0%,#ff5a1a33 45%,#1a6aff33 58%,#1a4aff77 100%)' : 'linear-gradient(97deg,#1a5aff88 0%,#1a6aff33 44%,#ff5a1a33 56%,#ff2a1a88 100%)';
  return `<div class="bg" style="background-image:url(${img('menu')});${bg}"></div><div class="tint" style="background:${tint}"></div>
    <img src="${img('fx_rays')}" style="position:absolute;left:50%;top:50%;width:${Math.max(w, h) * 1.3}px;transform:translate(-50%,-50%);opacity:.5;z-index:1;mix-blend-mode:screen">
    ${kind === 'tall' ? '' : bolt(w, h, 5)}${body}
    <div class="vig"></div>${sparks(w, h)}`;
}
function icon(w) { // два лица и молния между ними: читается и в 64 пикселя
  const half = (cls, clip, id, o) => `<div class="half" style="clip-path:${clip};background:${cls}">${fig(id, o.s, o.x, o.y, o)}</div>`;
  return half('radial-gradient(circle at 30% 40%,#6ab0ff,#1b4fd0 55%,#0a1c5a)', 'polygon(0 0,60% 0,40% 100%,0 100%)', 'warrior', { s: w * 1.02, x: w * 0.235, y: w * 0.56, rim: '#bfe6ff' })
    + half('radial-gradient(circle at 70% 40%,#ff8a3a,#c8281e 55%,#4a0610)', 'polygon(60% 0,100% 0,100% 100%,40% 100%)', 'cmdr_king', { s: w * 1.0, x: w * 0.775, y: w * 0.60, flip: 1, rim: '#ffb07a' })
    + bolt(w, w, 11).replace(/z-index:2/, 'z-index:9');
}
const page = (w, h, body) => `<!doctype html><meta charset="utf-8"><style>
@font-face{font-family:T;src:url(${url(path.join(ROOT, 'assets/fonts/title.ttf'))});font-weight:100 900}
*{margin:0;box-sizing:border-box}body{width:${w}px;height:${h}px;overflow:hidden;position:relative;background:#0a0818}
.bg,.tint,.vig,.sparks,.half{position:absolute;inset:0}.bg{background-repeat:no-repeat;filter:saturate(1.15) brightness(.85)}.tint{z-index:1;mix-blend-mode:hard-light}
.vig{z-index:9;background:radial-gradient(ellipse at 50% 48%,#0000 55%,#0a0418cc 105%)}
.fig,.card,.title,.sparks i{position:absolute}.sparks{z-index:10}.sparks i{border-radius:50%}.title{z-index:12;overflow:visible}.half{overflow:hidden;z-index:3}
.card{filter:drop-shadow(0 8px 14px #000b)}.card img{position:absolute;inset:0;width:100%;height:100%}
.card .art{position:absolute;left:7%;top:4.4%;width:86%;height:61%;background-size:cover;background-position:center;border-radius:4%}
</style>${body}`;

function shot(name, w, h, body) {
  const html = path.join(os.tmpdir(), 'duel_store.html'), prof = path.join(os.tmpdir(), 'duel_store_prof');
  fs.writeFileSync(html, page(w, h, body));
  const file = path.join(OUT, name + '.png');
  spawnSync(EDGE, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--allow-file-access-from-files', '--force-device-scale-factor=1', `--user-data-dir=${prof}`, `--window-size=${w},${h}`, '--virtual-time-budget=4000', `--screenshot=${file}`, url(html)], { stdio: 'ignore', windowsHide: true });
  let done = file;
  if (w * h > 800 * 800 && fs.existsSync(file)) { // большие обложки — JPG: PNG весит по 2 МБ
    done = file.replace(/png$/, 'jpg');
    spawnSync('ffmpeg', ['-y', '-v', 'error', '-i', file, '-q:v', '2', done], { windowsHide: true });
    fs.unlinkSync(file);
  }
  console.log(path.basename(done), fs.existsSync(done) ? (fs.statSync(done).size / 1024).toFixed(0) + ' КБ' : 'НЕТ');
}
fs.mkdirSync(OUT, { recursive: true });
const only = process.argv[2] || '';
const jobs = [['icon_512', 512, 512, () => icon(512)]];
for (const [size, kind] of Object.entries(SIZES)) {
  const [w, h] = size.split('x').map(Number);
  jobs.push([`cover_${size}`, w, h, () => scene(kind, w, h, null)]);
  for (const l of Object.keys(TITLE)) jobs.push([`cover_${l}_${size}`, w, h, () => scene(kind, w, h, TITLE[l])]);
}
for (const [n, w, h, f] of jobs) if (n.includes(only)) shot(n, w, h, f());
