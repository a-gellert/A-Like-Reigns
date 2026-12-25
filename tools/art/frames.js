'use strict';
// Карты: рамки четырёх категорий, рубашки, накладки редкости, маска блеска.
// Геометрия — договор с кодом игры: холст 200×280, окно арта 16…184 × 14…182, плашка имени
// по центру y=200, 184×29, поле эффектов 218…267.
const A = require('./kit');
const { solid, hex, rrect, circle, capsule, poly, mix, shade, tint, withAlpha, clamp, softPaint, at, blob, union, minus, both, grow, bevel, glow } = A;

const W = 200, H = 280;
const CARD = rrect(100, 140, 198, 278, 16);
const WIN = rrect(100, 98, 168, 168, 11);
const PLATE = poly([[8, 200], [17, 186], [183, 186], [192, 200], [183, 215], [17, 215]]);
const FIELD = rrect(100, 243, 174, 48, 9);

// завиток для углов: рисуется в левом верхнем углу, остальные — отражением
const mirror = (s, sx, sy) => ({
  bbox: [sx < 0 ? W - s.bbox[2] : s.bbox[0], sy < 0 ? H - s.bbox[3] : s.bbox[1], sx < 0 ? W - s.bbox[0] : s.bbox[2], sy < 0 ? H - s.bbox[1] : s.bbox[3]],
  d: (x, y) => s.d(sx < 0 ? W - x : x, sy < 0 ? H - y : y),
});
const corners = (s) => [mirror(s, 1, 1), mirror(s, -1, 1), mirror(s, 1, -1), mirror(s, -1, -1)];

const STYLES = {
  strike: { hi: '#a9c6f2', base: '#4a78c4', lo: '#1c3468', plate: '#23407c', gem: '#5ab4ff', field: '#101a30', thread: '#dbe9ff' },
  magic: { hi: '#ffb070', base: '#c24c1c', lo: '#5a160c', plate: '#7c2410', gem: '#ff7a2a', field: '#260d0a', thread: '#ffd27a' },
  support: { hi: '#fff0b4', base: '#d6a032', lo: '#74480e', plate: '#7a5412', gem: '#52d66a', field: '#231a0a', thread: '#fff3c4' },
  spell: { hi: '#dcb0ff', base: '#7e3cc6', lo: '#341260', plate: '#4c1c88', gem: '#e06aff', field: '#180c2a', thread: '#f0cfff' },
};

function frame(cv, kind) {
  const S = STYLES[kind], hi = hex(S.hi), base = hex(S.base), lo = hex(S.lo);
  // мягкая тень рамки на рисунок
  const edge = (x, y) => -WIN.d(x, y);
  cv.each(WIN.bbox, (x, y, dx, dy) => {
    const e = edge(x, y);
    if (e < 0) return;
    const a = 0.62 * Math.pow(clamp(1 - e / 11, 0, 1), 1.7) + 0.5 * Math.pow(clamp((y - 152) / 36, 0, 1), 1.5);
    if (a > 0.004) cv.put(dx, dy, 0.03, 0.02, 0.05, Math.min(a, 0.8));
  });
  const body = minus(CARD, WIN);
  cv.paint(body, solid(hex('#0d0a12')));
  const metal = minus(rrect(100, 140, 194.5, 274.5, 14.5), grow(WIN, 0.8));
  bevel(cv, metal, {
    w: 5, h: 1.5, spec: 0.55, gloss: 14, amb: 0.4, dif: 0.75,
    color: (x, y) => {
      const t = clamp(y / H, 0, 1);
      let c = t < 0.4 ? mix(hi, base, 0.35 + t * 1.6) : mix(base, lo, (t - 0.4) * 1.25);
      // шлифовка металла и мелкая порча
      const n = A.noise(x * 0.09, y * 0.9, 5) * 0.13 + A.fbm(x * 0.05, y * 0.05, 3, 9) * 0.22 - 0.17;
      c = n > 0 ? tint(c, n) : shade(c, 1 + n * 1.6);
      if (kind === 'magic') { // жар в трещинах
        const v = Math.abs(A.fbm(x * 0.045, y * 0.045, 3, 31) - 0.5);
        c = mix(hex('#ffc04a'), c, clamp(v * 34, 0, 1));
      }
      if (kind === 'spell') { // звёздная пыль
        const ix = Math.floor(x / 6), iy = Math.floor(y / 6), v = A.hash2(ix, iy, 77);
        if (v > 0.6) c = tint(c, clamp(1 - Math.hypot(x - ix * 6 - 1 - 4 * A.hash2(ix, iy, 3), y - iy * 6 - 1 - 4 * A.hash2(ix, iy, 4)) / (0.7 + v), 0, 1) * 0.8);
      }
      return c;
    },
  });
  // нижняя половина: филёнка под плашкой
  bevel(cv, minus(rrect(100, 236, 184, 78, 11), grow(FIELD, 0)), { color: (x, y) => mix(base, lo, 0.55 + (y - 200) / 160), w: 4, h: 1.1, spec: 0.3, line: 1, lineC: '#0d0a12' });
  // золотая нить вокруг окна
  bevel(cv, minus(grow(WIN, 3), grow(WIN, 0.6)), { color: S.thread, w: 1.4, h: 1.4, spec: 0.9, amb: 0.5 });
  cv.paint(minus(grow(WIN, 0.8), WIN), solid(hex('#0d0a12')));

  ornament(cv, kind, S);

  // поле эффектов: утоплено, спокойное
  cv.paint(grow(FIELD, 1.4), solid(hex(S.thread)));
  cv.paint(grow(FIELD, 0.3), solid(hex('#07050a')));
  const f = hex(S.field);
  cv.paint(FIELD, (x, y) => mix(shade(f, 0.62), tint(f, 0.07), clamp((y - 219) / 40, 0, 1)));
  cv.each(FIELD.bbox, (x, y, dx, dy) => { const d = -FIELD.d(x, y); if (d > 0) cv.put(dx, dy, 0, 0, 0, 0.42 * clamp(1 - d / 7, 0, 1) * clamp((256 - y) / 20, 0, 1)); });

  // плашка имени
  softPaint(cv, at(PLATE, 0, 3), [0, 0, 0], 4, 0.6);
  cv.paint(grow(PLATE, 1.6), solid(hex('#0d0a12')));
  bevel(cv, PLATE, { color: S.thread, w: 2.4, h: 1.6, spec: 0.8, amb: 0.42 });
  const pi = grow(PLATE, -2.4), pc = hex(S.plate);
  cv.paint(pi, solid(hex('#0d0a12')));
  bevel(cv, grow(PLATE, -3), { color: (x, y) => mix(tint(pc, 0.2), shade(pc, 0.62), clamp((y - 187) / 27, 0, 1)), w: 4, h: 0.9, spec: 0.35, gloss: 10 });
  softPaint(cv, both(grow(PLATE, -4), rrect(100, 190, 190, 9, 0)), [1, 1, 1], 2, 0.13, 'atop');
  for (const x of [15, 185]) A.crystal(cv, x, 200.5, 7, 12, S.gem, { line: 1.2 });
}

function ornament(cv, kind, S) {
  const o = { color: A.GOLDC(0, 26), w: 2.6, h: 1.5, spec: 0.9, gloss: 14, line: 1.3, lineC: '#160c06' };
  if (kind === 'strike') {
    // стальные угольники с заклёпками и клинки по бокам
    const plate = poly([[2, 14], [14, 2], [44, 2], [36, 11], [18, 12], [12, 18], [11, 36], [2, 44]]);
    for (const c of corners(plate)) bevel(cv, c, { ...o, color: (x, y) => mix(hex('#eef4ff'), hex('#7f97bf'), clamp((y % 140) / 60, 0, 1)) });
    for (const [x, y] of [[11, 11], [189, 11], [11, 269], [189, 269], [31, 6.5], [169, 6.5]]) bevel(cv, circle(x, y, 2.3), { color: '#ffd873', w: 2, h: 1.6, line: 0.9 });
    for (const s of [1, -1]) {
      const x = s > 0 ? 7.6 : 192.4;
      bevel(cv, poly([[x, 60], [x + 3.4, 72], [x + 2.6, 128], [x, 140], [x - 2.6, 128], [x - 3.4, 72]]), { color: '#dce8fa', w: 2.6, h: 1.4, spec: 0.8, line: 1 });
    }
  } else if (kind === 'magic') {
    // языки пламени в углах и руны по бокам
    const f = blob([[2, 48, 1], [5, 32], [2, 18], [10, 5], [24, 3], [46, 2, 1], [34, 8], [27, 14, 1], [21, 11], [14, 15], [13, 25, 1], [9, 34]]);
    for (const c of corners(f)) bevel(cv, c, { ...o, color: (x, y) => mix(hex('#ffe27a'), hex('#e0561a'), clamp(((y < 140 ? y : 280 - y) - 4) / 38, 0, 1)) });
    const run = [[[-2.5, -5, -2.5, 5], [-2.5, -5, 2.5, -1], [2.5, -1, -2.5, 2]], [[0, -5, 0, 5], [0, -3, 3, 0], [0, 1, -3, 4]], [[-2.5, 5, 0, -5], [0, -5, 2.5, 5]], [[-2.5, -5, 2.5, 5], [2.5, -5, -2.5, 5]]];
    for (const s of [0, 1]) run.forEach((g, i) => {
      const x = s ? 192 : 8, y = 68 + i * 24, r = union(...g.map(l => capsule(x + l[0], y + l[1], x + l[2], y + l[3], 0.9)));
      glow(cv, r, '#ff9a2a', 5, 0.9); cv.paint(r, solid(hex('#fff0b0')));
    });
  } else if (kind === 'support') {
    // лавровые ветви
    for (const m of [[1, 1], [-1, 1], [1, -1], [-1, -1]]) {
      const P = [];
      for (let i = 0; i < 5; i++) { P.push(at(A.ellipse(0, 0, 6, 2.5), 7 + (i % 2) * 2.5, 18 + i * 8, 62 - (i % 2) * 40)); P.push(at(A.ellipse(0, 0, 6, 2.5), 18 + i * 8, 7 + (i % 2) * 2.5, 28 + (i % 2) * 40)); }
      for (const p of P) bevel(cv, mirror(p, m[0], m[1]), { ...o, w: 2, line: 1, color: '#fff2bc' });
      bevel(cv, mirror(circle(10, 10, 5), m[0], m[1]), { ...o, color: '#58d070', w: 4 });
    }
    for (const x of [8, 192]) for (let i = 0; i < 4; i++) bevel(cv, circle(x, 78 + i * 15, 2.4), { color: '#fff6d0', w: 2.2, h: 1.5, line: 0.9, lineC: '#4a2c06' });
  } else {
    // кристаллические друзы
    for (const m of [[1, 1], [-1, 1], [1, -1], [-1, -1]]) {
      const F = (p) => p.map(([x, y]) => [m[0] < 0 ? W - x : x, m[1] < 0 ? H - y : y]);
      const sh = [[[[3, 40], [2, 10], [9, 14], [11, 30]], '#c07cff'], [[[40, 3], [10, 2], [14, 9], [30, 11]], '#a05cf0'], [[[3, 3], [22, 7], [26, 20], [20, 26], [7, 22]], '#e0a6ff']];
      for (const [p, c] of sh) {
        const s = poly(F(p));
        glow(cv, s, '#d070ff', 5, 0.5);
        bevel(cv, s, { color: c, w: 4, h: 1.4, spec: 0.9, line: 1.1, lineC: '#1c0834', rim: '#ff9af0' });
      }
      const q = F([[3, 3], [26, 20]]); cv.paint(capsule(q[0][0], q[0][1], q[1][0], q[1][1], 0.6), withAlpha([1, 1, 1], 0.6));
    }
    for (const x of [8, 192]) for (let i = 0; i < 4; i++) { const y = 74 + i * 19; glow(cv, circle(x, y, 1), '#f0b0ff', 6, 0.8); cv.paint(A.spark4(x, y, i % 2 ? 3.4 : 5.2, 0.25), solid([1, 1, 1, 1])); }
  }
  // самоцвет-замок сверху
  const lock = blob([[78, 1, 1], [88, 4], [100, 15], [112, 4], [122, 1, 1], [100, 0]]);
  bevel(cv, both(lock, CARD), o);
  cv.keep(CARD);
}

function back(cv, foe) {
  const C = foe ? { a: '#b8343c', b: '#4a0c18', m: '#d8a24a', g: '#ff5a4a', l: '#e8686a', dark: '#22060c' } : { a: '#3f78dc', b: '#0f2256', m: '#e8bc58', g: '#62c0ff', l: '#7aaaf4', dark: '#080f26' };
  cv.paint(CARD, solid(hex('#0d0a12')));
  bevel(cv, rrect(100, 140, 194.5, 274.5, 14.5), { color: (x, y) => { const n = A.noise(x * 0.09, y * 0.9, 5) * 0.16 - 0.08; const c = mix(hex('#ffe69a'), hex('#a8701e'), clamp(y / H, 0, 1)); return n > 0 ? tint(c, n) : shade(c, 1 + n); }, w: 5, h: 1.5, spec: 0.7, gloss: 14 });
  const inn = rrect(100, 140, 176, 256, 9);
  cv.paint(grow(inn, 1.6), solid(hex(C.dark)));
  const a = hex(C.a), b = hex(C.b), l = hex(C.l);
  cv.paint(inn, (x, y) => {
    const r = clamp(Math.hypot((x - 100) / 1.0, (y - 140) / 1.35) / 118, 0, 1);
    let c = mix(a, b, Math.pow(r, 0.9));
    // ромбическая сетка с точками
    const u = (x + y * 0.75) / 22, v = (x - y * 0.75) / 22, fu = Math.abs(u - Math.round(u)), fv = Math.abs(v - Math.round(v));
    const line = Math.max(clamp(1 - fu * 22, 0, 1), clamp(1 - fv * 22, 0, 1));
    c = mix(c, l, line * 0.3 * (0.4 + r * 0.6));
    if (fu < 0.09 && fv < 0.09) c = mix(c, hex(C.m), 0.8);
    return shade(c, 0.93 + A.fbm(x * 0.03, y * 0.03, 3, 3) * 0.16);
  });
  A.rays(cv, 100, 140, 18, C.l, 0.28, { r: 150, mode: 'atop', seed: 5 });
  // тень от рамки
  cv.each(inn.bbox, (x, y, dx, dy) => { const d = -inn.d(x, y); if (d > 0) { const k = clamp(1 - d / 13, 0, 1); if (k > 0) cv.put(dx, dy, 0, 0, 0, 0.55 * k * k); } });
  cv.paint(minus(grow(inn, -5), grow(inn, -6.4)), withAlpha(hex(C.m), 0.85));
  // угловые накладки
  const go = { color: A.GOLDC(0, 40), w: 3, h: 1.5, spec: 0.9, gloss: 14, line: 1.5, lineC: '#1c0e04' };
  const cor = blob([[4, 4, 1], [54, 5, 1], [43, 13], [32, 13], [27, 20], [34, 29, 1], [22, 29], [20, 34], [13, 43], [5, 56, 1]]);
  for (const m of [[1, 1], [-1, 1], [1, -1], [-1, -1]]) {
    bevel(cv, mirror(cor, m[0], m[1]), { ...go, color: '#eab84e' });
    bevel(cv, mirror(circle(15, 15, 5), m[0], m[1]), { ...go, color: C.g, w: 5, rim: '#ffffff', rimA: 0.35 });
  }
  // пики сверху и снизу
  for (const s of [1, -1]) {
    const m = (p) => mirror(p, 1, s);
    bevel(cv, m(blob([[72, 12, 1], [90, 17], [100, 40, 1], [110, 17], [128, 12, 1]])), { ...go, color: '#eab84e' });
    bevel(cv, m(circle(100, 20, 4)), { ...go, color: C.g, w: 4 });
  }
  // медальон
  const star = A.starForm(62, 45, 8);
  softPaint(cv, at(star, 100, 145), [0, 0, 0], 9, 0.5);
  bevel(cv, at(star, 100, 140), { ...go, color: A.GOLDC(80, 205), w: 5, metal: 0.05 });
  cv.paint(circle(100, 140, 43.5), solid(hex('#1c0e04')));
  bevel(cv, circle(100, 140, 42), { color: A.radial(92, 128, 60, C.a, C.b), w: 9, h: 0.9, spec: 0.35 });
  A.rays(cv, 100, 140, 14, foe ? '#ff9a7a' : '#a8d8ff', 0.4, { r: 41, seed: 8 });
  cv.paint(minus(circle(100, 140, 38), circle(100, 140, 36.8)), withAlpha(hex(C.m), 0.9));
  if (foe) skullMark(cv, 100, 141, 0.95);
  else {
    A.sword(cv, 82, 160, 45, 0.52, { line: 1.6 }); A.sword(cv, 118, 160, -45, 0.52, { line: 1.6 });
    A.shield(cv, 100, 143, 0, 0.56, { color: '#2f62c4', cross: true, line: 1.6 });
    A.crown(cv, 100, 114, 0.4, { line: 1.6 });
  }
  cv.keep(CARD);
}

// череп с рогами — знак врага
function skullMark(cv, x, y, k, o = {}) {
  const T = (s) => at(s, x, y, 0, k), line = { line: 2 * k, lineC: '#16060a' };
  for (const s of [1, -1]) {
    const horn = A.curve([s * 13, -14], [s * 26, -18], [s * 34, -26], [s * 27, -38], (t) => 6.5 * (1 - t) + 0.6);
    bevel(cv, T(horn), { color: (px, py) => mix(hex('#f0dcb0'), hex('#8a5a34'), clamp((y - py) / (40 * k), 0, 1) * 0.6), w: 5 * k, h: 1.4, spec: 0.5, ...line });
  }
  const head = blob([[0, -24], [15, -20], [21, -6], [17, 6], [12, 10], [11, 21], [0, 24], [-11, 21], [-12, 10], [-17, 6], [-21, -6], [-15, -20]]);
  bevel(cv, T(head), { color: o.color || A.grad('#fff6e0', '#c8a888', y - 24 * k, y + 24 * k), w: 9 * k, h: 1.1, spec: 0.3, ...line });
  for (const s of [1, -1]) {
    cv.paint(T(blob([[s * 3, -3], [s * 9, -8], [s * 15, -4], [s * 14, 3], [s * 7, 5]])), solid(hex('#1c060a')));
    glow(cv, T(circle(s * 9, -1, 1.8)), '#ff4a2a', 6 * k, 0.9); cv.paint(T(circle(s * 9, -1, 1.7)), solid(hex('#ffd080')));
  }
  cv.paint(T(blob([[0, 3, 1], [3, 10], [0, 9], [-3, 10]])), solid(hex('#1c060a')));
  for (let i = -2; i <= 2; i++) cv.paint(T(capsule(i * 4, 15, i * 4, 22, 0.7)), solid(hex('#4a2a26')));
}

function trim(cv, holo) {
  const band = minus(rrect(100, 140, 197, 277, 15.5), rrect(100, 140, 188.5, 268.5, 12));
  const rb = (x, y) => { // переливы
    const t = (x + y) / 76, f = (o) => 0.62 + 0.38 * Math.sin(t * 2.1 + o);
    return [f(0), f(2.1) * 0.95 + 0.05, f(4.2), 1];
  };
  const color = holo ? (x, y) => tint(rb(x, y), 0.22) : (x, y) => mix(hex('#fff3b8'), hex('#d8941e'), 0.5 + 0.5 * Math.sin((x * 0.6 + y) / 34));
  const gl = holo ? '#b8e8ff' : '#ffd24a';
  const cor = holo
    ? poly([[1, 1], [46, 2], [30, 8], [22, 9], [24, 24], [9, 22], [8, 30], [2, 46]])
    : blob([[1, 6], [6, 1], [30, 1], [54, 3, 1], [40, 8], [30, 9], [26, 14], [31, 21, 1], [21, 21], [21, 31, 1], [14, 26], [9, 30], [8, 40], [3, 54, 1], [1, 30]]);
  glow(cv, band, gl, 5, 0.35);
  bevel(cv, band, { color, w: 2.4, h: 1.5, spec: 0.9, gloss: 12, amb: 0.55 });
  for (const c of corners(cor)) { glow(cv, c, gl, 5, 0.4); bevel(cv, c, { color, w: 3, h: 1.5, spec: 0.9, gloss: 14, amb: 0.5, line: 1.2, lineC: holo ? '#1a1840' : '#3a1e04' }); }
  for (const m of [[1, 1], [-1, 1], [1, -1], [-1, -1]]) {
    const x = m[0] < 0 ? 187 : 13, y = m[1] < 0 ? 267 : 13;
    if (holo) A.crystal(cv, x, y, 11, 15, '#8adcff', { line: 1.3 }); else bevel(cv, circle(x, y, 4.6), { color: '#ff5a3a', w: 4.6, h: 1.5, spec: 1, line: 1.3, lineC: '#3a1e04', rim: '#ffd0a0' });
  }
  const mid = holo ? poly([[82, 1], [118, 1], [106, 8], [100, 14], [94, 8]]) : blob([[74, 1, 1], [126, 1, 1], [112, 7], [100, 15], [88, 7]]);
  for (const s of [1, -1]) bevel(cv, mirror(mid, 1, s), { color, w: 3, h: 1.5, spec: 0.9, amb: 0.5, line: 1.2, lineC: holo ? '#1a1840' : '#3a1e04' });
  cv.keep(CARD);
}

module.exports = function register(make) {
  for (const k of Object.keys(STYLES)) make('ui', 'card_' + k, W, H, cv => frame(cv, k), { raw: true });
  make('ui', 'card_back', W, H, cv => back(cv, false), { raw: true });
  make('ui', 'card_back_enemy', W, H, cv => back(cv, true), { raw: true });
  make('ui', 'card_trim_gold', W, H, cv => trim(cv, false), { raw: true });
  make('ui', 'card_trim_holo', W, H, cv => trim(cv, true), { raw: true });
  make('ui', 'fx_foil', W, H, cv => cv.paint(CARD, solid(hex('#ffffff'))), { raw: true });
};
module.exports.skullMark = skullMark;
