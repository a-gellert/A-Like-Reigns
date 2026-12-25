#!/usr/bin/env node
// Детали обложек в большом размере: фигуры героев без фона, карты, сцена. Рисует тот же код, что и графику игры.
//   node tools/store/parts.js        → captures/store/parts/*.png (около минуты, все ядра кроме двух)
'use strict';
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Worker, isMainThread, parentPort } = require('worker_threads');
const { groups } = require('../art');
const { Canvas, savePNG } = require('../art/core');
const heroes = require('../art/heroes');

const OUT = path.resolve(__dirname, '../../captures/store/parts');
const FIG = { warrior: 4, pyromancer: 3.4, paladin: 3.4, cmdr_player: 4, cmdr_king: 4, demon: 3.4, cmdr_lich: 3.4, archer: 3, goblin_brute: 3, frost_orc: 3 };
const SPRITES = { ui: { card_strike: 2.6, card_magic: 2.6, card_spell: 2.6, card_support: 2.6, cost_gem: 4, emblem: 2.4, fx_rays: 3, title_ribbon: 5 },
  cards: { art_warrior_2: 2.6, art_pyromancer_1: 2.6, art_lightning: 2.6, art_priestess_1: 2.6, art_meteor: 2.6 }, bg: { menu: 1.7 } };

if (!isMainThread) {
  parentPort.on('message', ({ kind, name, s }) => {
    let cv;
    if (kind === 'fig') cv = heroes.figure(heroes.LIST[name], s);
    else {
      const job = groups[kind].get(name);
      cv = new Canvas(job.w, job.h, s);
      job.fn(cv);
    }
    savePNG(path.join(OUT, name + '.png'), cv.W, cv.H, cv.toRGBA());
    parentPort.postMessage(name + ' ' + cv.W + 'x' + cv.H);
  });
} else {
  fs.mkdirSync(OUT, { recursive: true });
  const jobs = Object.entries(FIG).map(([name, s]) => ({ kind: 'fig', name, s }));
  for (const [kind, list] of Object.entries(SPRITES)) for (const [name, s] of Object.entries(list)) jobs.push({ kind, name, s });
  jobs.sort((a, b) => (b.kind === 'bg') - (a.kind === 'bg') || b.s - a.s);
  const n = Math.max(1, Math.min(jobs.length, os.cpus().length - 4));
  for (let i = 0; i < n; i++) {
    const w = new Worker(__filename);
    const next = () => { const j = jobs.shift(); if (j) w.postMessage(j); else w.terminate(); };
    w.on('message', m => { console.log(m); next(); });
    w.on('error', e => { console.error(e); process.exitCode = 1; });
    next();
  }
}
