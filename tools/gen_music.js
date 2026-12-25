#!/usr/bin/env node
// tools/gen_music.js — процедурная музыка без внешних файлов: лютня и арфа (Карплус — Стронг),
// флейта, струнные, рамочный барабан, шейкер, реверберация. Детерминированно.
//
//   node tools/gen_music.js        (нужен ffmpeg с libvorbis в PATH)
//
// Пишет assets/music/<имя>.ogg и <имя>.sound и переписывает main/audio.go.
// Петля бесшовная: хвосты нот и реверберации, выходящие за конец, сложены с началом.
'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const OUT = path.join(ROOT, 'assets', 'music');
const GO = path.join(ROOT, 'main', 'audio.go');
const RATE = 44100;
const TARGET_LUFS = -18;
const PEAK_LIMIT = Math.pow(10, -2.5 / 20); // запас под выбросы кодека

// ---------------------------------------------------------------- случайность и ноты
let state = 1;
function rnd() { // mulberry32
  state = (state + 0x6d2b79f5) | 0;
  let t = Math.imul(state ^ (state >>> 15), 1 | state);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
}
const jitter = (x) => (rnd() * 2 - 1) * x;

const SEMI = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
function midi(name) {
  const m = /^([A-G])([#b]?)(-?\d)$/.exec(name);
  if (!m) throw new Error(`нота ${name}`);
  return 12 * (Number(m[3]) + 1) + SEMI[m[1]] + (m[2] === '#' ? 1 : m[2] === 'b' ? -1 : 0);
}
const hz = (n) => 440 * Math.pow(2, (n - 69) / 12);

// "F4:1.5 R:.5 …" → [{n, at, len}] в долях; такт обязан быть ровно 4 доли
function bar(text) {
  let at = 0;
  const out = [];
  for (const token of text.trim().split(/\s+/)) {
    const [name, len] = token.split(':');
    if (name !== 'R') out.push({ n: midi(name), at, len: Number(len) });
    at += Number(len);
  }
  if (Math.abs(at - 4) > 1e-9) throw new Error(`в такте ${at} долей: ${text}`);
  return out;
}

// аккорд: бас и три-четыре голоса вокруг малой и первой октав
const CHORDS = {
  C: ['C2', 'G3', 'C4', 'E4'], Dm: ['D2', 'A3', 'D4', 'F4'], Eb: ['Eb2', 'G3', 'Bb3', 'Eb4'],
  F: ['F2', 'A3', 'C4', 'F4'], G: ['G2', 'G3', 'B3', 'D4'], Gm: ['G2', 'G3', 'Bb3', 'D4'],
  Gm7: ['G2', 'Bb3', 'D4', 'F4'], Am: ['A1', 'A3', 'C4', 'E4'], A: ['A1', 'A3', 'C#4', 'E4'],
  Bb: ['Bb1', 'F3', 'Bb3', 'D4'],
};
function chord(name) {
  if (!CHORDS[name]) throw new Error(`аккорд ${name}`);
  const [bass, ...voices] = CHORDS[name].map(midi);
  return { bass, voices };
}

// ---------------------------------------------------------------- инструменты (моно-буферы)
function fade(b, inSec, outSec) {
  const a = Math.min(b.length, Math.floor(inSec * RATE));
  const r = Math.min(b.length, Math.floor(outSec * RATE));
  for (let i = 0; i < a; i++) b[i] *= i / a;
  for (let i = 0; i < r; i++) b[b.length - 1 - i] *= i / r;
  return b;
}
function lowpass(b, cutoff) {
  const k = 1 - Math.exp(-2 * Math.PI * cutoff / RATE);
  let y = 0;
  for (let i = 0; i < b.length; i++) { y += k * (b[i] - y); b[i] = y; }
  return b;
}
function highpass(b, cutoff) {
  const k = 1 - Math.exp(-2 * Math.PI * cutoff / RATE);
  let y = 0;
  for (let i = 0; i < b.length; i++) { y += k * (b[i] - y); b[i] -= y; }
  return b;
}
function scaleTo(b, peak) {
  let m = 0;
  for (const v of b) m = Math.max(m, Math.abs(v));
  if (m > 0) for (let i = 0; i < b.length; i++) b[i] *= peak / m;
  return b;
}

// щипок по Карплусу — Стронгу: bright — яркость щипка, decay — секунды до -60 дБ
function pluck(freq, sec, { bright = 0.5, decay = 2, pick = 0.18 } = {}) {
  const b = new Float32Array(Math.ceil(sec * RATE));
  const period = RATE / freq - 0.5; // усредняющий фильтр сам задерживает на полсэмпла
  const size = Math.floor(period);
  const frac = period - size;
  const allpass = (1 - frac) / (1 + frac);
  const line = new Float32Array(size);
  let y = 0;
  for (let i = 0; i < size; i++) { y += (0.15 + bright * 0.8) * (rnd() * 2 - 1 - y); line[i] = y; }
  const raw = Float32Array.from(line);
  const shift = Math.max(1, Math.floor(size * pick)); // гребёнка от места щипка
  let mean = 0;
  for (let i = 0; i < size; i++) { line[i] = raw[i] - raw[(i + shift) % size]; mean += line[i] / size; }
  for (let i = 0; i < size; i++) line[i] -= mean;
  const loss = Math.pow(0.001, 1 / (decay * freq));
  let p = 0, prev = 0, apX = 0, apY = 0;
  for (let i = 0; i < b.length; i++) {
    const v = line[p];
    const avg = loss * 0.5 * (v + prev);
    prev = v;
    apY = allpass * (avg - apY) + apX;
    apX = avg;
    line[p] = apY;
    b[i] = v;
    p = (p + 1) % size;
  }
  return fade(scaleTo(b, 1), 0.002, Math.min(0.12, sec / 3));
}

// флейта: несколько гармоник, вибрато вступает не сразу, немного дыхания
function flute(freq, sec) {
  const b = new Float32Array(Math.ceil((sec + 0.12) * RATE));
  let ph = 0, n1 = 0, n2 = 0;
  const k = 1 - Math.exp(-2 * Math.PI * Math.min(freq * 3, 6000) / RATE);
  const rate = 4.8 + jitter(0.3);
  for (let i = 0; i < b.length; i++) {
    const t = i / RATE;
    const depth = 0.006 * Math.min(1, Math.max(0, (t - 0.22) / 0.35));
    ph += 2 * Math.PI * freq * (1 + depth * Math.sin(2 * Math.PI * rate * t)) / RATE;
    const env = Math.min(1, t / 0.07) * (t < sec ? 1 - 0.18 * Math.min(1, t / sec) : 0.82 * Math.max(0, 1 - (t - sec) / 0.12));
    n1 += k * (rnd() * 2 - 1 - n1);
    n2 += k * (n1 - n2);
    b[i] = env * (Math.sin(ph) + 0.22 * Math.sin(2 * ph) + 0.07 * Math.sin(3 * ph) + (n1 - n2) * (0.11 + 0.25 * Math.exp(-t / 0.05)));
  }
  return b;
}

// пила без алиасинга: таблица из первых гармоник
function sawTable(harmonics) {
  const t = new Float32Array(2048);
  for (let h = 1; h <= harmonics; h++)
    for (let i = 0; i < t.length; i++) t[i] += Math.sin(2 * Math.PI * h * i / t.length) / h * 0.6;
  return t;
}
const SAW = sawTable(14);

// струнные и медь: три расстроенные пилы, медленная атака, фильтр приоткрывается
function ensemble(freq, sec, { attack = 0.5, release = 0.7, cutoff = 1800, vib = 0.003, swell = 0 } = {}) {
  const b = new Float32Array(Math.ceil((sec + release) * RATE));
  const ph = [rnd(), rnd(), rnd()];
  const detune = [0.996, 1, 1.0045];
  const rate = 5 + jitter(0.6);
  let y1 = 0, y2 = 0, wobble = 1, k = 0.1;
  for (let i = 0; i < b.length; i++) {
    const t = i / RATE;
    const env = Math.min(1, t / attack) * (t < sec ? 1 : Math.max(0, 1 - (t - sec) / release));
    if (i % 32 === 0) {
      wobble = 1 + vib * Math.min(1, t / 0.6) * Math.sin(2 * Math.PI * rate * t);
      k = 1 - Math.exp(-2 * Math.PI * cutoff * (1 + swell * env) / RATE);
    }
    let s = 0;
    for (let v = 0; v < 3; v++) {
      ph[v] += freq * detune[v] * wobble / RATE;
      ph[v] -= Math.floor(ph[v]);
      s += SAW[(ph[v] * 2048) | 0];
    }
    y1 += k * (s / 3 - y1);
    y2 += k * (y1 - y2);
    b[i] = y2 * env * env;
  }
  return b;
}

function drumTone(f0, f1, sec, decay) {
  const b = new Float32Array(Math.ceil(sec * RATE));
  let ph = 0;
  for (let i = 0; i < b.length; i++) {
    const t = i / RATE;
    ph += 2 * Math.PI * (f1 + (f0 - f1) * Math.exp(-t / 0.035)) / RATE;
    b[i] = Math.sin(ph) * Math.exp(-t / decay);
  }
  return fade(b, 0.002, 0.03);
}
function noiseHit(sec, attack, decay, lo, hi) {
  const b = new Float32Array(Math.ceil(sec * RATE));
  for (let i = 0; i < b.length; i++) {
    const t = i / RATE;
    b[i] = (rnd() * 2 - 1) * (t < attack ? t / attack : Math.exp(-(t - attack) / decay));
  }
  return fade(highpass(lowpass(b, hi), lo), 0.001, 0.01);
}
function add(dst, src, gain) {
  for (let i = 0; i < src.length && i < dst.length; i++) dst[i] += src[i] * gain;
  return dst;
}
const DRUMS = {
  dum: () => add(drumTone(150, 74, 0.5, 0.13), noiseHit(0.08, 0.001, 0.014, 100, 1400), 0.5),
  tek: () => add(noiseHit(0.12, 0.001, 0.022, 900, 4200), drumTone(380, 310, 0.1, 0.025), 0.35),
  shk: () => noiseHit(0.09, 0.016, 0.018, 4500, 10000),
  war: () => add(add(drumTone(110, 48, 0.9, 0.24), noiseHit(0.2, 0.001, 0.04, 40, 900), 0.7), drumTone(190, 96, 0.3, 0.07), 0.3),
  tom: () => add(drumTone(190, 112, 0.35, 0.09), noiseHit(0.06, 0.001, 0.012, 200, 2200), 0.35),
};

// ---------------------------------------------------------------- сведение
function makeSong(bpm, bars) {
  const beat = RATE * 60 / bpm;
  const length = Math.round(bars * 4 * beat); // ровно целое число тактов
  const dry = [new Float32Array(length), new Float32Array(length)];
  const send = [new Float32Array(length), new Float32Array(length)];
  return {
    bpm, bars, beat, length, dry, send,
    // at — в долях от начала; всё, что выходит за конец, заворачивается в начало
    put(buf, at, gain, pan = 0, rev = 0.2, loose = 0.008) {
      let pos = Math.round(at * beat + jitter(loose) * RATE);
      pos = ((pos % length) + length) % length;
      const g = gain * (1 + jitter(0.1));
      const gl = g * Math.cos((pan + 1) * Math.PI / 4);
      const gr = g * Math.sin((pan + 1) * Math.PI / 4);
      for (let i = 0; i < buf.length; i++) {
        const j = (pos + i) % length;
        const l = buf[i] * gl, r = buf[i] * gr;
        dry[0][j] += l; dry[1][j] += r;
        send[0][j] += l * rev; send[1][j] += r * rev;
      }
    },
    secondsPerBeat: 60 / bpm,
  };
}

// реверберация Шрёдера: 6 гребёнок с демпфированием и 2 всепропускающих на канал.
// Вход — кольцо; первый проход только «разогревает» линии, поэтому хвост конца звучит в начале.
function reverb(input, spread, room) {
  const combs = [1557, 1617, 1491, 1422, 1277, 1356].map(n => ({ line: new Float32Array(n + spread), p: 0, low: 0 }));
  const passes = [556, 441].map(n => ({ line: new Float32Array(n + spread), p: 0 }));
  const n = input.length;
  const out = new Float32Array(n);
  for (let pass = 0; pass < 2; pass++) {
    for (let i = 0; i < n; i++) {
      const x = input[i];
      let s = 0;
      for (const c of combs) {
        const v = c.line[c.p];
        c.low = v * 0.65 + c.low * 0.35;
        c.line[c.p] = x + c.low * room;
        if (++c.p === c.line.length) c.p = 0;
        s += v;
      }
      s /= combs.length;
      for (const a of passes) {
        const v = a.line[a.p];
        a.line[a.p] = s + v * 0.5;
        if (++a.p === a.line.length) a.p = 0;
        s = v - s;
      }
      out[i] = s;
    }
  }
  return out;
}

function master(song, room) {
  return [0, 1].map(ch => {
    const wet = reverb(song.send[ch], ch * 23, room);
    const x = song.dry[ch];
    for (let i = 0; i < x.length; i++) x[i] += wet[i] * 1.6;
    // срез инфразвука по кольцу (два прохода — без скачка на стыке)
    const k = 1 - Math.exp(-2 * Math.PI * 35 / RATE);
    let y = 0;
    for (let i = 0; i < x.length; i++) y += k * (x[i] - y);
    for (let i = 0; i < x.length; i++) { y += k * (x[i] - y); x[i] -= y; }
    return x;
  });
}

// Точку склейки переносим в самое тихое место прямо перед сильной долей: кодек хуже всего
// передаёт края файла. Для кольца это только сдвиг начала на несколько десятков миллисекунд.
function quietStart(channels) {
  const n = channels[0].length;
  let best = 0, bestSum = Infinity;
  for (let back = Math.floor(0.01 * RATE); back < Math.floor(0.09 * RATE); back += 16) {
    let sum = 0;
    for (const x of channels) for (let i = -256; i < 256; i++) sum += x[n - back + i] ** 2;
    if (sum < bestSum) { bestSum = sum; best = n - back; }
  }
  return channels.map(x => {
    const y = new Float32Array(n);
    y.set(x.subarray(best));
    y.set(x.subarray(0, best), n - best);
    return y;
  });
}

// ---------------------------------------------------------------- пьесы
const S = {};

// фа мажор, 80: арфа восьмыми, струнные, флейта. A A' B A'' по 4 такта
S.music_menu = () => {
  const song = makeSong(80, 16);
  const sec = song.secondsPerBeat;
  const harm = 'F Dm Bb C F Dm Gm7 C Dm Am Bb C F Bb C F'.split(' ').map(chord);
  const melody = [
    'A4:1.5 C5:.5 F5:1 E5:.5 D5:.5', 'D5:1.5 F5:.5 A4:2', 'Bb4:1 D5:1 F5:1.5 D5:.5', 'E5:1 D5:.5 C5:.5 G4:1 R:1',
    'A4:1.5 C5:.5 F5:1 G5:1', 'A5:2 F5:1 D5:1', 'Bb4:1 D5:1 G5:1 F5:1', 'E5:1.5 F5:.5 G5:1 R:1',
    'A5:1 G5:.5 F5:.5 D5:2', 'E5:1 C5:1 A4:1.5 C5:.5', 'D5:1 F5:1 Bb5:1.5 A5:.5', 'G5:2 E5:1 C5:1',
    'A4:1.5 C5:.5 F5:1 E5:.5 D5:.5', 'D5:1.5 F5:.5 Bb4:1 D5:1', 'C5:1 E5:1 G5:1 E5:1', 'F5:3 R:1',
  ].map(bar);
  const figures = [[0, 1, 2, 3, 2, 1, 2, 1], [0, 2, 1, 3, 2, 3, 1, 2]];
  harm.forEach((c, i) => {
    const at = i * 4, section = Math.floor(i / 4);
    const notes = [c.voices[0], c.voices[1], c.voices[2], c.voices[0] + 12];
    figures[section === 2 ? 1 : 0].forEach((idx, step) => {
      const accent = step === 0 ? 1 : step === 4 ? 0.85 : 0.65;
      song.put(pluck(hz(notes[idx]), 2.2, { bright: 0.3, decay: 3 }), at + step * 0.5, 0.2 * accent, -0.35 + idx * 0.1, 0.3);
    });
    for (const n of c.voices)
      song.put(ensemble(hz(n), 4 * sec, { attack: 0.9, release: 1.1, cutoff: 1100 }), at, 0.085, (n % 5 - 2) * 0.2, 0.35);
    song.put(pluck(hz(c.bass + 12), 2.4, { bright: 0.25, decay: 2.8 }), at, 0.26, 0, 0.1);
    song.put(pluck(hz(c.bass + 19), 1.6, { bright: 0.25, decay: 2 }), at + 2, 0.15, 0.05, 0.1);
    for (const m of melody[i])
      song.put(flute(hz(m.n), m.len * sec * 0.95), at + m.at, m.at === 0 ? 0.2 : 0.175, 0.18, 0.4, 0.012);
    song.put(DRUMS.dum(), at, 0.17, -0.1, 0.25);
    song.put(DRUMS.dum(), at + 2.5, 0.09, -0.1, 0.25);
    if (section >= 2) for (let s = 0; s < 8; s++) song.put(DRUMS.shk(), at + s * 0.5, s % 2 ? 0.05 : 0.025, 0.4, 0.15);
  });
  return { song, room: 0.82 };
};

// ре дорийский, 105: лютня и бас с пружинящим ритмом. A A' B A'' по 6 тактов
S.music_battle = () => {
  const song = makeSong(105, 24);
  const sec = song.secondsPerBeat;
  const harm = ('Dm C Dm G F C  Dm C Dm G Am Dm  F C G Dm Bb A  Dm C Dm G Am Dm').split(/\s+/).map(chord);
  const melody = [
    'D5:.75 E5:.25 F5:.5 E5:.5 D5:1 A4:1', 'C5:.75 D5:.25 E5:.5 D5:.5 C5:1 G4:1', 'D5:.5 F5:.5 A5:1 G5:.5 F5:.5 E5:1',
    'D5:1 B4:.5 D5:.5 G5:1.5 F5:.5', 'F5:1 A5:1 G5:.5 F5:.5 E5:.5 F5:.5', 'E5:1.5 D5:.5 C5:1 E5:1',
    'D5:.75 E5:.25 F5:.5 G5:.5 A5:1 D5:1', 'G5:.75 F5:.25 E5:.5 D5:.5 E5:1 C5:1', 'F5:.5 G5:.5 A5:1 C6:.5 A5:.5 G5:1',
    'B5:1 G5:.5 A5:.5 B5:1.5 A5:.5', 'C6:1 B5:.5 A5:.5 G5:.5 E5:.5 A5:1', 'D5:3 R:1',
    'A4:2 C5:1 F5:1', 'E5:2 G5:1.5 E5:.5', 'D5:2 G5:1 B5:1', 'A5:3 F5:1', 'D5:1 F5:1 Bb5:1.5 A5:.5', 'A5:1 E5:1 C#5:1 E5:1',
    'D5:.75 E5:.25 F5:.5 E5:.5 D5:1 A4:1', 'C5:.75 D5:.25 E5:.5 D5:.5 C5:1 G4:1', 'D5:.5 F5:.5 A5:1 G5:.5 F5:.5 E5:1',
    'D5:.5 E5:.5 G5:1 B5:1 G5:1', 'A5:1.5 G5:.5 E5:.5 G5:.5 E5:.5 C5:.5', 'D5:2.5 R:.5 A4:.5 C5:.5',
  ].map(bar);
  harm.forEach((c, i) => {
    const at = i * 4, section = Math.floor(i / 6);
    // лютня: перебор и лёгкий удар по струнам на слабые доли
    [[0, 0], [0.5, 2], [1, 1], [2, 0], [2.5, 2], [3, 1]].forEach(([t, v]) =>
      song.put(pluck(hz(c.voices[v]), 1.1, { bright: 0.55, decay: 1.4 }), at + t, t % 2 === 0 ? 0.2 : 0.14, -0.4, 0.18, 0.006));
    for (const t of [1.5, 3.5]) c.voices.forEach((n, v) =>
      song.put(pluck(hz(n + 12), 0.5, { bright: 0.45, decay: 0.6 }), at + t + v * 0.022, 0.085, 0.35, 0.18, 0.004));
    for (const [t, n, g] of [[0, 12, 0.3], [1.5, 12, 0.18], [2, 19, 0.22], [3.5, 12, 0.14]])
      song.put(pluck(hz(c.bass + n), 1, { bright: 0.3, decay: 1.2 }), at + t, g, 0, 0.06, 0.005);
    for (const n of c.voices)
      song.put(ensemble(hz(n), 4 * sec, { attack: 0.35, release: 0.45, cutoff: section === 2 ? 1800 : 1200 }), at, 0.06, (n % 5 - 2) * 0.22, 0.3);
    for (const m of melody[i]) {
      const len = m.len * sec * 0.92;
      song.put(flute(hz(m.n), len), at + m.at, 0.165, 0.15, 0.3, 0.008);
      // во второй фразе и в репризе мелодию поддерживает лютня октавой ниже
      if (section === 1 || section === 3) song.put(pluck(hz(m.n - 12), len + 0.3, { bright: 0.6, decay: 1.5 }), at + m.at, 0.1, -0.15, 0.2);
    }
    song.put(DRUMS.dum(), at, 0.34, 0, 0.14, 0.004);
    song.put(DRUMS.dum(), at + 2, 0.25, 0, 0.14, 0.004);
    song.put(DRUMS.tek(), at + 1, 0.11, 0.25, 0.18, 0.004);
    song.put(DRUMS.tek(), at + 3, 0.13, 0.25, 0.18, 0.004);
    if (i % 2) song.put(DRUMS.dum(), at + 3.5, 0.15, 0, 0.14, 0.004);
    for (let s = 0; s < 8; s++) song.put(DRUMS.shk(), at + s * 0.5, s % 2 ? 0.06 : 0.035, 0.45, 0.12, 0.005);
  });
  return { song, room: 0.77 };
};

// ре минор, 116: остинато струнных, медь, боевые барабаны. A A' B A'' по 6 тактов
S.music_boss = () => {
  const song = makeSong(116, 24);
  const sec = song.secondsPerBeat;
  const harm = ('Dm Dm Bb Bb Gm A  Dm Dm Bb C Eb A  Gm Eb Bb F Gm A  Dm Bb Gm A Dm A').split(/\s+/).map(chord);
  const melody = [
    'D4:1.5 E4:.5 F4:1 D4:1', 'A4:2 G4:.5 F4:.5 E4:1', 'F4:1.5 G4:.5 A4:1 Bb4:1', 'A4:2 F4:2', 'G4:1 Bb4:1 D5:1.5 C5:.5', 'C#5:2 A4:1 E4:1',
    'D4:1.5 E4:.5 F4:1 A4:1', 'D5:2 C5:.5 Bb4:.5 A4:1', 'Bb4:1.5 C5:.5 D5:1 F5:1', 'E5:2 C5:1 G4:1', 'G4:1 Bb4:1 Eb5:2', 'E5:2 C#5:1 A4:1',
    'D5:2 Bb4:1 G4:1', 'Eb5:2 G5:2', 'F5:1.5 D5:.5 Bb4:2', 'C5:2 F5:1 A5:1', 'G5:1.5 F5:.5 D5:1 Bb4:1', 'A4:1 C#5:1 E5:2',
    'D5:1.5 E5:.5 F5:1 D5:1', 'F5:2 D5:1 Bb4:1', 'G5:1.5 F5:.5 D5:2', 'E5:2 C#5:2', 'D5:3 R:1', 'A4:1 C#5:1 E5:1 A4:1',
  ].map(bar);
  harm.forEach((c, i) => {
    const at = i * 4, section = Math.floor(i / 6);
    const root = c.bass + 12;
    [0, 0, 12, 0, 7, 0, 12, 7].forEach((n, s) => // остинато короткими смычками
      song.put(ensemble(hz(root + n), 0.3 * sec, { attack: 0.02, release: 0.1, cutoff: 1500, vib: 0 }),
        at + s * 0.5, s % 4 === 0 ? 0.22 : 0.14, -0.3, 0.15, 0.004));
    song.put(ensemble(hz(c.bass + 12), 4 * sec, { attack: 0.15, release: 0.4, cutoff: 500 }), at, 0.16, 0, 0.1);
    for (const n of c.voices)
      song.put(ensemble(hz(n), 3.8 * sec, { attack: 0.6, release: 0.6, cutoff: 900, swell: 0.8 }), at, 0.065, (n % 5 - 2) * 0.25, 0.3);
    for (const m of melody[i]) {
      const len = m.len * sec * 0.95;
      if (section === 2) { // средняя часть: высокие струнные вместо меди
        song.put(ensemble(hz(m.n), len, { attack: 0.14, release: 0.3, cutoff: 2600, vib: 0.006 }), at + m.at, 0.19, 0.15, 0.35);
      } else {
        song.put(ensemble(hz(m.n), len, { attack: 0.08, release: 0.22, cutoff: 800, swell: 1.6 }), at + m.at, 0.23, 0.12, 0.3);
        if (section === 3) song.put(flute(hz(m.n + 12), len), at + m.at, 0.06, 0.35, 0.35);
      }
    }
    for (const t of [1, 3]) c.voices.forEach((n, v) =>
      song.put(pluck(hz(n + 12), 0.6, { bright: 0.55, decay: 0.8 }), at + t + v * 0.02, 0.07, 0.4, 0.2, 0.004));
    song.put(DRUMS.war(), at, 0.42, 0, 0.16, 0.004);
    song.put(DRUMS.war(), at + 2, 0.3, 0, 0.16, 0.004);
    song.put(DRUMS.war(), at + 2.75, 0.17, 0, 0.16, 0.004);
    song.put(DRUMS.tek(), at + 1, 0.11, 0.3, 0.2, 0.004);
    song.put(DRUMS.tek(), at + 3, 0.13, 0.3, 0.2, 0.004);
    if (i % 6 === 5) [2.5, 3, 3.25, 3.5, 3.75].forEach((t, k) => // сбивка в конце фразы
      song.put(DRUMS.tom(), at + t, 0.14 + k * 0.025, -0.4 + k * 0.2, 0.2, 0.004));
    else song.put(DRUMS.tom(), at + 3.5, 0.13, -0.3, 0.2, 0.004);
    for (let s = 0; s < 8; s++) song.put(DRUMS.shk(), at + s * 0.5, s % 2 ? 0.045 : 0.025, 0.45, 0.1, 0.005);
  });
  return { song, room: 0.8 };
};

// ---------------------------------------------------------------- громкость, файлы
function ffmpeg(args) {
  const r = spawnSync('ffmpeg', ['-hide_banner', '-nostats', '-y', ...args], { encoding: 'utf8', maxBuffer: 1 << 26 });
  if (r.error) throw r.error;
  if (r.status !== 0) throw new Error(`ffmpeg: ${r.stderr.slice(-2000)}`);
  return r.stderr;
}
function wav(channels) {
  const n = channels[0].length;
  const data = Buffer.alloc(n * 4);
  for (let i = 0; i < n; i++)
    for (let ch = 0; ch < 2; ch++)
      data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, channels[ch][i])) * 32767), i * 4 + ch * 2);
  const h = Buffer.alloc(44);
  h.write('RIFF', 0); h.writeUInt32LE(36 + data.length, 4); h.write('WAVE', 8);
  h.write('fmt ', 12); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(2, 22);
  h.writeUInt32LE(RATE, 24); h.writeUInt32LE(RATE * 4, 28); h.writeUInt16LE(4, 32); h.writeUInt16LE(16, 34);
  h.write('data', 36); h.writeUInt32LE(data.length, 40);
  return Buffer.concat([h, data]);
}
function loudness(file) {
  const log = ffmpeg(['-i', file, '-af', 'ebur128=peak=true', '-f', 'null', '-']);
  const summary = log.slice(log.lastIndexOf('Summary:'));
  return { i: Number(/I:\s+(-?[\d.]+) LUFS/.exec(summary)[1]), tp: Number(/Peak:\s+(-?[\d.]+) dBFS/.exec(summary)[1]) };
}
// мягкое колено: всё ниже 70 % порога не трогается, выше — плавно прижимается к порогу
function limit(x) {
  const knee = PEAK_LIMIT * 0.7, a = Math.abs(x);
  if (a <= knee) return x;
  return Math.sign(x) * (knee + (PEAK_LIMIT - knee) * Math.tanh((a - knee) / (PEAK_LIMIT - knee)));
}

// main/audio.go — по всем .sound в assets/sfx и assets/music. Та же функция есть в gen_sfx.js:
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
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gen_music-'));
const names = ['music_menu', 'music_battle', 'music_boss'];
try {
  names.forEach((name, index) => {
    state = 20261225 + index * 7919;
    const { song, room } = S[name]();
    const mixed = quietStart(master(song, room));
    const temp = path.join(tmp, `${name}.wav`);
    let peak = 0;
    for (const ch of mixed) for (const v of ch) peak = Math.max(peak, Math.abs(v));
    let gain = 0.5 / peak;
    const apply = () => wav(mixed.map(ch => ch.map(v => limit(v * gain))));
    for (let pass = 0; pass < 2; pass++) { // второй проход поправляет то, что съел ограничитель
      fs.writeFileSync(temp, apply());
      gain *= Math.pow(10, (TARGET_LUFS - loudness(temp).i) / 20);
    }
    fs.writeFileSync(temp, apply());
    const ogg = path.join(OUT, `${name}.ogg`);
    ffmpeg(['-i', temp, '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact',
      '-c:a', 'libvorbis', '-q:a', '0.6', ogg]);
    fs.writeFileSync(path.join(OUT, `${name}.sound`),
      `sound: "/assets/music/${name}.ogg"\nlooping: 1\ngroup: "music"\ngain: 1.0\npan: 0.0\nspeed: 1.0\n`);
    const out = loudness(ogg);
    console.log(`${name}: ${song.bpm} BPM, ${song.bars} тактов, ${(song.length / RATE).toFixed(2)} с, `
      + `${(fs.statSync(ogg).size / 1024).toFixed(0)} КБ, ${out.i} LUFS, TP ${out.tp} дБ`);
  });
} finally {
  fs.rmSync(tmp, { recursive: true, force: true });
}
writeAudioGo();
console.log(`музыка → ${path.relative(ROOT, OUT)}, ${path.relative(ROOT, GO)}`);
