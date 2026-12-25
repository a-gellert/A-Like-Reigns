#!/usr/bin/env node
// tools/gen_sfx.js — процедурные звуки без внешних файлов.
// Синусы, шум, фильтры и огибающие → WAV 16 бит, моно, 22 050 Гц. Детерминированно.
//
//   node tools/gen_sfx.js
//
// Пишет assets/sfx/<имя>.wav и <имя>.sound, main/audio.go (компонент на каждый звук и каждую мелодию).
// Звуки проигрывает game/platform/audio.lua: audio.play("hit").
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const OUT = path.join(ROOT, 'assets', 'sfx');
const GO = path.join(ROOT, 'main', 'audio.go');
const RATE = 22050;

// ---------------------------------------------------------------- генератор
let seed = 20261204;
function rnd() { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x7fffffff; }
const noise = () => rnd() * 2 - 1;

function buffer(sec) { return new Float32Array(Math.ceil(sec * RATE)); }
function env(t, a, d) { // атака a, затухание d (экспонента)
  if (t < a) return t / a;
  return Math.exp(-(t - a) / d);
}
// однополюсные фильтры
function lowpass(buf, cutoff) {
  const k = 1 - Math.exp(-2 * Math.PI * cutoff / RATE);
  let y = 0;
  for (let i = 0; i < buf.length; i++) { y += k * (buf[i] - y); buf[i] = y; }
  return buf;
}
function highpass(buf, cutoff) {
  const k = 1 - Math.exp(-2 * Math.PI * cutoff / RATE);
  let y = 0;
  for (let i = 0; i < buf.length; i++) { y += k * (buf[i] - y); buf[i] = buf[i] - y; }
  return buf;
}
function mix(dst, src, gain = 1, offset = 0) {
  const o = Math.floor(offset * RATE);
  for (let i = 0; i < src.length && i + o < dst.length; i++) dst[i + o] += src[i] * gain;
  return dst;
}
// синус со скольжением частоты f0 → f1 (экспоненциально)
function sweep(sec, f0, f1, a, d, shape = 'sine') {
  const b = buffer(sec);
  let ph = 0;
  for (let i = 0; i < b.length; i++) {
    const t = i / RATE;
    const f = f0 * Math.pow(f1 / f0, t / sec);
    ph += 2 * Math.PI * f / RATE;
    let s = Math.sin(ph);
    if (shape === 'square') s = s > 0 ? 0.6 : -0.6;
    if (shape === 'tri') s = (2 / Math.PI) * Math.asin(Math.sin(ph));
    b[i] = s * env(t, a, d);
  }
  return b;
}
function noiseBurst(sec, a, d) {
  const b = buffer(sec);
  for (let i = 0; i < b.length; i++) b[i] = noise() * env(i / RATE, a, d);
  return b;
}
// шум с «плывущим» фильтром — шорохи и свист
function noiseSweep(sec, c0, c1, a, d) {
  const b = buffer(sec);
  let y = 0, y2 = 0;
  for (let i = 0; i < b.length; i++) {
    const t = i / RATE;
    const c = c0 * Math.pow(c1 / c0, t / sec);
    const k = 1 - Math.exp(-2 * Math.PI * c / RATE);
    y += k * (noise() - y);
    y2 += k * (y - y2);
    b[i] = (y - y2) * 3 * env(t, a, d); // полоса около c
  }
  return b;
}
function bell(sec, freqs, d) {
  const b = buffer(sec);
  for (const [f, g] of freqs) mix(b, sweep(sec, f, f, 0.002, d * (1 - f / 8000)), g);
  return b;
}
function normalize(b, peak = 0.85) {
  let m = 0;
  for (const v of b) m = Math.max(m, Math.abs(v));
  if (m > 0) for (let i = 0; i < b.length; i++) b[i] *= peak / m;
  // короткий фейд в конце — без щелчка
  const f = Math.min(b.length, Math.floor(0.008 * RATE));
  for (let i = 0; i < f; i++) b[b.length - 1 - i] *= i / f;
  return b;
}

// ---------------------------------------------------------------- звуки
const S = {};
S.hover = () => normalize(highpass(noiseBurst(0.035, 0.001, 0.008), 2500), 0.35);
S.pick = () => normalize(mix(noiseSweep(0.11, 900, 4000, 0.004, 0.04), sweep(0.08, 500, 900, 0.002, 0.03, 'tri'), 0.25), 0.55);
S.place = () => normalize(mix(lowpass(noiseBurst(0.08, 0.001, 0.02), 900), sweep(0.08, 180, 90, 0.001, 0.025), 0.6), 0.6);
S.play = () => normalize(noiseSweep(0.22, 600, 3200, 0.03, 0.07), 0.6);
S.hit = () => normalize(mix(sweep(0.16, 130, 48, 0.001, 0.05), lowpass(noiseBurst(0.05, 0.0005, 0.012), 3000), 0.7), 0.85);
S.hit_big = () => normalize(mix(mix(sweep(0.3, 105, 34, 0.001, 0.09), lowpass(noiseBurst(0.12, 0.0005, 0.03), 2200), 0.8), sweep(0.2, 60, 40, 0.001, 0.08), 0.6), 0.95);
S.shield = () => normalize(mix(bell(0.35, [[620, 1], [1390, 0.6], [2210, 0.35]], 0.09), highpass(noiseBurst(0.03, 0.0005, 0.006), 3000), 0.4), 0.6);
S.shield_break = () => normalize(mix(bell(0.3, [[880, 0.7], [1730, 0.5]], 0.05), highpass(noiseBurst(0.18, 0.001, 0.05), 1800), 0.9), 0.65);
S.heal = () => {
  const b = buffer(0.45);
  [660, 880, 1100, 1320].forEach((f, i) => mix(b, sweep(0.25, f, f * 1.01, 0.005, 0.07, 'tri'), 0.5, i * 0.05));
  return normalize(b, 0.5);
};
S.death = () => normalize(mix(lowpass(noiseSweep(0.45, 1800, 200, 0.005, 0.14), 2500), sweep(0.4, 160, 45, 0.002, 0.12), 0.7), 0.85);
S.burn = () => {
  const b = buffer(0.42);
  for (let k = 0; k < 14; k++) mix(b, highpass(noiseBurst(0.025, 0.0005, 0.005), 1200), 0.4 + rnd() * 0.6, rnd() * 0.36);
  mix(b, lowpass(noiseBurst(0.42, 0.05, 0.15), 700), 0.5);
  return normalize(b, 0.55);
};
S.draw = () => normalize(noiseSweep(0.1, 1800, 3500, 0.006, 0.03), 0.4);
S.shuffle = () => {
  const b = buffer(0.32);
  for (let k = 0; k < 9; k++) mix(b, noiseSweep(0.04, 1500, 3000, 0.002, 0.01), 0.7, k * 0.03);
  return normalize(b, 0.45);
};
S.turn = () => normalize(mix(bell(0.6, [[523, 1], [1046, 0.3]], 0.16), bell(0.6, [[784, 0.8]], 0.16), 1, 0.08), 0.45);
S.turn_enemy = () => normalize(mix(bell(0.6, [[392, 1], [784, 0.25]], 0.16), bell(0.6, [[311, 0.8]], 0.16), 1, 0.08), 0.45);
S.coin = () => normalize(mix(bell(0.3, [[1568, 1], [3136, 0.3]], 0.06), bell(0.3, [[2093, 0.9]], 0.07), 1, 0.05), 0.5);
S.click = () => normalize(mix(sweep(0.035, 1300, 900, 0.0005, 0.008, 'square'), highpass(noiseBurst(0.01, 0.0002, 0.002), 3000), 0.5), 0.4);
S.deny = () => normalize(sweep(0.14, 150, 120, 0.002, 0.05, 'square'), 0.35);
S.win = () => {
  const b = buffer(1.0);
  [523, 659, 784, 1046].forEach((f, i) => mix(b, bell(0.6, [[f, 1], [f * 2, 0.25]], 0.18), 0.8, i * 0.11));
  return normalize(b, 0.6);
};
S.lose = () => {
  const b = buffer(1.0);
  [392, 330, 262].forEach((f, i) => mix(b, sweep(0.5, f, f * 0.97, 0.01, 0.2, 'tri'), 0.8, i * 0.17));
  return normalize(lowpass(b, 2000), 0.55);
};
S.fury = () => normalize(mix(lowpass(noiseSweep(0.5, 300, 900, 0.05, 0.16), 1500), sweep(0.5, 70, 110, 0.05, 0.18, 'tri'), 0.8), 0.6);
S.poison = () => normalize(mix(sweep(0.18, 300, 180, 0.005, 0.05, 'tri'), lowpass(noiseBurst(0.15, 0.01, 0.04), 1200), 0.5), 0.45);
S.upgrade = () => {
  const b = buffer(0.5);
  [523, 784, 1046].forEach((f, i) => mix(b, sweep(0.22, f, f * 1.02, 0.004, 0.07, 'tri'), 0.6, i * 0.06));
  return normalize(mix(b, S.coin(), 0.5, 0.18), 0.55);
};

// ---- карточки, награды, интерфейс
// удар о дерево: несколько затухающих «досочных» резонансов
function wood(sec, freqs, d) {
  const b = buffer(sec);
  for (const [f, g] of freqs) mix(b, sweep(sec, f, f * 0.97, 0.0008, d), g);
  return b;
}
// россыпь искр: короткие высокие колокольчики в случайные моменты
function sparkle(b, from, len, count, gain) {
  const scale = [2093, 2349, 2637, 3136, 3520, 4186];
  for (let k = 0; k < count; k++) {
    const f = scale[Math.floor(rnd() * scale.length) % scale.length];
    mix(b, sweep(0.12, f, f, 0.002, 0.03), gain * (0.5 + rnd() * 0.5), from + len * (k + rnd() * 0.6) / count);
  }
  return b;
}
// мягкий «колокольчик-струна» для арпеджио
function chime(sec, f, d) { return bell(sec, [[f, 1], [f * 2, 0.3], [f * 3, 0.1]], d); }
function arp(sec, notes, step, len, d, gain = 0.7) {
  const b = buffer(sec);
  notes.forEach((f, i) => mix(b, chime(len, f, d), gain, i * step));
  return b;
}
S.card_flip = () => {
  const b = buffer(0.12);
  mix(b, highpass(noiseSweep(0.07, 2500, 7000, 0.001, 0.014), 1200), 1);
  mix(b, highpass(noiseBurst(0.02, 0.0003, 0.004), 3000), 0.5, 0.055);
  mix(b, sweep(0.04, 420, 260, 0.001, 0.01, 'tri'), 0.15, 0.055);
  return normalize(b, 0.55);
};
S.slam = () => {
  const b = wood(0.25, [[82, 1], [137, 0.55], [233, 0.3], [410, 0.12]], 0.05);
  mix(b, lowpass(noiseBurst(0.07, 0.0004, 0.012), 2600), 1.1);
  return normalize(b, 0.9);
};
S.energy = () => normalize(mix(bell(0.15, [[2637, 1], [3951, 0.5], [5274, 0.2]], 0.035), highpass(noiseBurst(0.008, 0.0002, 0.002), 5000), 0.2), 0.3);
S.combo = () => {
  const b = sweep(0.25, 660, 660, 0.002, 0.06, 'tri');
  mix(b, sweep(0.2, 1320, 1320, 0.002, 0.035), 0.35);
  mix(b, sweep(0.1, 1980, 1980, 0.001, 0.015), 0.2);
  return normalize(b, 0.5);
};
S.star = () => normalize(sparkle(arp(0.5, [1319, 1976, 2637], 0.045, 0.4, 0.1), 0.1, 0.3, 7, 0.25), 0.5);
S.chest_shake = () => {
  const b = buffer(0.35);
  for (let k = 0; k < 7; k++) {
    const at = k * 0.042 + rnd() * 0.012;
    mix(b, wood(0.06, [[190 + rnd() * 70, 1], [470 + rnd() * 120, 0.5]], 0.012), 0.6 + rnd() * 0.4, at);
    mix(b, highpass(noiseBurst(0.015, 0.0003, 0.003), 1800), 0.35, at + 0.008);
  }
  return normalize(b, 0.6);
};
S.chest_open = () => {
  const b = buffer(0.9);
  // скрип: низкий «зубчатый» тон с дрожащей амплитудой
  const creak = sweep(0.28, 95, 190, 0.05, 0.3, 'square');
  for (let i = 0; i < creak.length; i++) creak[i] *= 0.35 + 0.65 * Math.abs(Math.sin(Math.PI * 34 * i / RATE)) * Math.min(1, (creak.length - i) / 600);
  mix(b, lowpass(highpass(creak, 250), 1600), 0.6);
  mix(b, lowpass(noiseBurst(0.25, 0.002, 0.05), 3500), 1, 0.26);
  mix(b, sweep(0.3, 130, 55, 0.001, 0.08), 0.8, 0.26);
  [784, 988, 1175, 1568].forEach((f, i) => mix(b, chime(0.5, f, 0.15), 0.28, 0.3 + i * 0.05));
  sparkle(b, 0.36, 0.45, 12, 0.18);
  return normalize(b, 0.75);
};
S.reward = () => normalize(mix(arp(0.45, [784, 1175, 1568], 0.06, 0.32, 0.09), noiseSweep(0.15, 1500, 6000, 0.05, 0.05), 0.12), 0.5);
S.reward_rare = () => {
  const b = arp(0.9, [523, 659, 784, 1046, 1319, 1568], 0.07, 0.5, 0.16, 0.6);
  mix(b, sweep(0.9, 262, 262, 0.08, 0.35, 'tri'), 0.35);
  mix(b, noiseSweep(0.4, 800, 7000, 0.25, 0.08), 0.15);
  return normalize(sparkle(b, 0.42, 0.4, 10, 0.22), 0.65);
};
S.levelup = () => {
  const b = buffer(0.9);
  const horn = (f, len, at, g) => {
    const h = sweep(len, f, f, 0.015, len * 0.6, 'tri');
    mix(h, sweep(len, f * 2, f * 2, 0.02, len * 0.4), 0.3);
    mix(h, sweep(len, f * 3, f * 3, 0.025, len * 0.3), 0.12);
    mix(b, h, g, at);
  };
  horn(523, 0.16, 0, 0.7); horn(659, 0.16, 0.11, 0.7); horn(784, 0.16, 0.22, 0.7);
  [523, 659, 784, 1046].forEach(f => horn(f, 0.56, 0.34, 0.45));
  return normalize(lowpass(b, 5000), 0.65);
};
S.quest = () => {
  const b = buffer(0.4);
  mix(b, chime(0.3, 659, 0.08), 0.7);
  mix(b, chime(0.28, 988, 0.09), 0.8, 0.12);
  return normalize(b, 0.45);
};
S.gold_tick = () => normalize(bell(0.05, [[2637, 1], [3951, 0.4]], 0.014), 0.2);
S.tab = () => normalize(mix(sweep(0.06, 700, 950, 0.001, 0.014, 'tri'), highpass(noiseBurst(0.012, 0.0003, 0.003), 2500), 0.3), 0.3);
S.whoosh = () => normalize(noiseSweep(0.2, 500, 4500, 0.09, 0.035), 0.45);
S.finisher = () => {
  const b = buffer(0.9);
  mix(b, sweep(0.9, 110, 30, 0.001, 0.26), 1);
  mix(b, sweep(0.5, 62, 41, 0.002, 0.2), 0.6);
  mix(b, lowpass(noiseBurst(0.1, 0.0004, 0.022), 4000), 0.9);
  mix(b, lowpass(noiseBurst(0.9, 0.02, 0.24), 450), 0.9);
  mix(b, bell(0.7, [[196, 1], [277, 0.6], [523, 0.25]], 0.22), 0.2);
  return normalize(b, 0.95);
};

// ---------------------------------------------------------------- WAV и ресурсы Defold
function wav(samples) {
  const data = Buffer.alloc(samples.length * 2);
  for (let i = 0; i < samples.length; i++) data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, samples[i])) * 32767), i * 2);
  const h = Buffer.alloc(44);
  h.write('RIFF', 0); h.writeUInt32LE(36 + data.length, 4); h.write('WAVE', 8);
  h.write('fmt ', 12); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22);
  h.writeUInt32LE(RATE, 24); h.writeUInt32LE(RATE * 2, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34);
  h.write('data', 36); h.writeUInt32LE(data.length, 40);
  return Buffer.concat([h, data]);
}

// Зерно шума закреплено за именем: у первых звуков — их прежние номера, новые дописываются в конец.
// Так добавление звука не меняет уже существующие файлы.
const SEED_ORDER = ('burn click coin death deny draw fury heal hit hit_big hover lose pick place play poison shield '
  + 'shield_break shuffle turn turn_enemy upgrade win card_flip slam energy combo star chest_shake chest_open '
  + 'reward reward_rare levelup quest gold_tick tab whoosh finisher').split(' ');

// main/audio.go — по всем .sound в assets/sfx и assets/music. Та же функция есть в gen_music.js:
// итог не зависит от того, какой скрипт запущен последним.
function writeAudioGo() {
  let go = '';
  for (const dir of ['sfx', 'music']) {
    const abs = path.join(ROOT, 'assets', dir);
    if (!fs.existsSync(abs)) continue;
    for (const file of fs.readdirSync(abs).filter(f => f.endsWith('.sound')).sort()) {
      go += `components {\n  id: "${file.slice(0, -6)}"\n  component: "/assets/${dir}/${file}"\n}\n`;
    }
  }
  fs.writeFileSync(GO, go);
}

fs.mkdirSync(OUT, { recursive: true });
const names = Object.keys(S).sort();
let total = 0;
for (const name of names) {
  const index = SEED_ORDER.indexOf(name);
  if (index < 0) throw new Error(`звук ${name} не внесён в SEED_ORDER`);
  seed = 1000 + index * 7919; // у каждого звука свой детерминированный шум
  const buf = wav(S[name]());
  total += buf.length;
  fs.writeFileSync(path.join(OUT, `${name}.wav`), buf);
  fs.writeFileSync(path.join(OUT, `${name}.sound`),
    `sound: "/assets/sfx/${name}.wav"\nlooping: 0\ngroup: "sfx"\ngain: 1.0\npan: 0.0\nspeed: 1.0\n`);
}
writeAudioGo();
console.log(`sfx: ${names.length} звуков, ${(total / 1024).toFixed(0)} КБ → ${path.relative(ROOT, OUT)}, ${path.relative(ROOT, GO)}`);
