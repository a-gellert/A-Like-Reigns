'use strict';
// Реестр спрайтов. make(группа, имя, w, h, рисовать, {out}) запоминает, как нарисовать спрайт;
// повторный вызов с тем же именем заменяет прежний. Порядок модулей важен: поздние перекрывают ранние.
//   w, h — размер холста в единицах рисунка; out — ширина файла в пикселях (холст растеризуется сразу в неё).
const { Canvas } = require('./core');

const groups = { ui: new Map(), heroes: new Map(), cards: new Map(), bg: new Map() };
const DEFAULT_SCALE = { ui: 0.8, heroes: 240 / 256, cards: 1, bg: 1 };

function make(group, name, w, h, fn, opts = {}) {
  let s = opts.raw ? 1 : DEFAULT_SCALE[group];
  if (opts.out) s = opts.out / w;
  if (name === 'hud_ribbon') s = 1;
  groups[group].set(name, { group, name, w, h, fn, s });
}
for (const m of ['frames', 'widgets', 'icons', 'fx', 'heroes', 'cards', 'bg', 'emblem']) require('./' + m)(make);
function render(job) {
  const cv = new Canvas(job.w, job.h, job.s);
  job.fn(cv);
  return cv;
}
module.exports = { groups, render };
