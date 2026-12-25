#!/usr/bin/env node
// tools/gen_placeholders.js — вся графика Duel 4x4, нарисованная кодом.
// Без npm-зависимостей (только zlib и worker_threads). Детерминирован: повторный запуск
// даёт побайтно те же PNG.
//
//   node tools/gen_placeholders.js            — всё
//   node tools/gen_placeholders.js ic_* golem — только эти имена (атласы пишутся всегда)
//
// Рисунки лежат в tools/art/*.js, порядок модулей и правила размеров — в tools/art/index.js.
// Выход:
//   assets/gen/ui/*.png      → assets/atlas/ui.atlas
//   assets/gen/heroes/*.png  → assets/atlas/heroes.atlas
//   assets/gen/cards/*.png   → assets/atlas/cards.atlas
//   assets/gen/bg/*.png      — столы и сцена главного экрана
//   assets/icon.png
//   captures/placeholders.png (контактный лист) + captures/placeholders.txt
'use strict';

const fs = require('fs');
const path = require('path');
const { Worker, isMainThread, parentPort } = require('worker_threads');
const { groups, render } = require('./art');
const { Canvas, savePNG, rrect, solid, hex, drawText } = require('./art/core');

const ROOT = path.resolve(__dirname, '..');
const file = (g, n) => n === 'icon' ? path.join(ROOT, 'assets', 'icon.png') : path.join(ROOT, 'assets', 'gen', g, n + '.png');

if (!isMainThread) {
  parentPort.on('message', ({ g, n }) => {
    const t = Date.now(), cv = render(groups[g].get(n)), rgba = cv.toRGBA();
    savePNG(file(g, n), cv.W, cv.H, rgba);
    const small = cv.W * cv.H <= 400000;
    parentPort.postMessage({ g, n, w: cv.W, h: cv.H, ms: Date.now() - t, rgba: small ? rgba : null });
  });
} else main();

function writeAtlas(name, group) {
  const names = [...groups[group].keys()].sort();
  const txt = names.map(n => `images {\n  image: "/assets/gen/${group}/${n}.png"\n}\n`).join('') + 'extrude_borders: 2\n';
  fs.writeFileSync(path.join(ROOT, 'assets', 'atlas', name + '.atlas'), txt);
  return names.length;
}

function contactSheet(res) {
  const cols = 10, cw = 190, ch = 200, rows = Math.ceil(res.length / cols);
  const cv = new Canvas(cols * cw, rows * ch);
  cv.fill(() => hex('#262330'));
  res.forEach((r, i) => {
    const x0 = (i % cols) * cw, y0 = Math.floor(i / cols) * ch;
    cv.paint(rrect(x0 + cw / 2, y0 + ch / 2, cw - 8, ch - 8, 8), solid(hex('#3a3646')));
    if (r.rgba) {
      const k = Math.min(1, 170 / r.w, 164 / r.h), src = new Canvas(r.w, r.h);
      for (let p = 0; p < r.rgba.length; p++) src.px[p] = r.rgba[p] / 255;
      cv.draw(src, x0 + cw / 2, y0 + 8 + 82, k);
    }
    drawText(cv, r.n, x0 + cw / 2, y0 + ch - 20, 1.5, hex('#ffffff'), 'center');
  });
  const dir = path.join(ROOT, 'captures');
  fs.mkdirSync(dir, { recursive: true });
  savePNG(path.join(dir, 'placeholders.png'), cv.W, cv.H, cv.toRGBA());
  fs.writeFileSync(path.join(dir, 'placeholders.txt'), res.map(r => `${r.g}/${r.n} ${r.w}x${r.h}`).join('\n') + '\n');
}

async function main() {
  const t0 = Date.now(), args = process.argv.slice(2);
  const pats = args.map(a => new RegExp('^' + a.replace(/\*/g, '.*') + '$'));
  const all = [];
  for (const g of Object.keys(groups)) for (const j of groups[g].values()) all.push(j);
  const jobs = all.filter(j => !pats.length || pats.some(p => p.test(j.name)))
    .sort((a, b) => b.w * b.h * b.s * b.s - a.w * a.h * a.s * a.s);
  for (const g of Object.keys(groups)) fs.mkdirSync(path.join(ROOT, 'assets', 'gen', g), { recursive: true });
  fs.mkdirSync(path.join(ROOT, 'assets', 'atlas'), { recursive: true });
  const res = [];
  let next = 0;
  await Promise.all(Array.from({ length: Math.min(4, jobs.length) }, () => new Promise((ok, fail) => {
    const w = new Worker(__filename);
    const feed = () => { if (next < jobs.length) { const j = jobs[next++]; w.postMessage({ g: j.group, n: j.name }); } else w.terminate().then(ok); };
    w.on('message', m => { m.rgba = m.rgba && new Uint8Array(m.rgba.buffer || m.rgba); res.push(m); feed(); });
    w.on('error', fail);
    feed();
  })));
  const counts = ['ui', 'heroes', 'cards'].map(g => `${g}: ${writeAtlas(g, g)}`);
  if (!pats.length) {
    res.sort((a, b) => (a.g + a.n < b.g + b.n ? -1 : 1));
    contactSheet(res);
  }
  if (process.env.ART_TIMES) console.log(res.sort((a, b) => b.ms - a.ms).slice(0, 25).map(r => `${r.n} ${r.ms}`).join('\n'));
  console.log(`${res.length} спрайтов за ${((Date.now() - t0) / 1000).toFixed(1)} с; в атласах ${counts.join(', ')}`);
}
