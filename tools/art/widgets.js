'use strict';
// Интерфейс: кнопки и панели (растягиваются по девяти частям), ячейки героев, планки HUD, пергамент.
const A = require('./kit');
const { solid, hex, rrect, circle, ellipse, capsule, poly, mix, shade, tint, withAlpha, clamp, softPaint, at, blob, union, minus, both, grow, bevel, glow, grad, grad3 } = A;
const PI = Math.PI;

// ---------------------------------------------------------------- кнопка
// c: [светлый, основной, тёмный, нижняя грань]; s — сторона холста, r — радиус угла
function button(cv, c, o = {}) {
  const w = cv.w, h = cv.h, r = o.r || 22, cx = w / 2;
  const lip = o.lip || 7, k = o.k || 1;
  const outer = rrect(cx, h / 2, w - 2, h - 2, r);
  const rimS = rrect(cx, h / 2 - 0.5, w - 6 * k, h - 7 * k, r - 2);
  const well = grow(rimS, -3.4 * k);
  const face = rrect(cx, h / 2 - 0.5 - lip / 2, w - 6 * k - 8.4 * k, h - 7 * k - 8.4 * k - lip, r - 6);
  const [hi, base, lo, side] = c.map(v => hex(v));
  cv.paint(outer, solid(hex('#0f0a12')));
  bevel(cv, rimS, { color: grad3(o.rim ? o.rim[0] : '#ffeeb0', o.rim ? o.rim[1] : '#e0a63c', o.rim ? o.rim[2] : '#8a5416', 4, h - 4), w: 2.8 * k, h: 1.7, spec: 0.8, gloss: 14, amb: 0.5 });
  cv.paint(well, solid(shade(side, 0.45)));
  cv.paint(grow(well, -0.9), solid(side)); // нижняя грань
  cv.paint(face, (x, y) => {
    const t = clamp((y - 8) / (h - 24), 0, 1);
    return t < 0.5 ? mix(hi, base, t * 2) : mix(base, lo, t * 2 - 1);
  });
  // стеклянный верх: ровная полоса, гаснущая к середине
  const top = both(grow(face, -2.6 * k), rrect(cx, h * 0.27, w, h * 0.36, 0));
  cv.paint(top, (x, y) => [1, 1, 1, 0.34 * (1 - 0.72 * clamp((y - 8) / (h * 0.36), 0, 1))]);
  bevelLines(cv, face, k);
}
// тонкий свет по верхней кромке и тень по нижней
function bevelLines(cv, face, k) {
  const e = 0.6;
  cv.each(face.bbox, (x, y, dx, dy) => {
    const d = -face.d(x, y);
    if (d < 0 || d > 3.4 * k) return;
    const ny = (face.d(x, y + e) - face.d(x, y - e)) / (2 * e);
    const a = Math.pow(1 - d / (3.4 * k), 1.2) * clamp(d * 2 + 0.3, 0, 1);
    if (ny < 0) cv.put(dx, dy, 1, 1, 1, 0.75 * a * -ny); else cv.put(dx, dy, 0, 0, 0, 0.34 * a * ny);
  });
}
const BTN = {
  green: ['#b2ec5c', '#58b82e', '#2f8a22', '#1c5a18'],
  blue: ['#84c8ff', '#3484e2', '#1f58b4', '#143a80'],
  gold: ['#ffe884', '#f4ac2a', '#d07a12', '#8a4a0a'],
  purple: ['#d6a2ff', '#8c46da', '#5f27a8', '#3c1674'],
  red: ['#ff9a84', '#da3e34', '#a42026', '#6c1018'],
  grey: ['#c2c2cc', '#8a8a98', '#62626e', '#3e3e4a'],
};
const STEEL = ['#e4e4ee', '#9a9aaa', '#55555f'];

// ---------------------------------------------------------------- панели
function panelDark(cv) {
  const S = rrect(48, 48, 94, 94, 17), I = grow(S, -7);
  cv.paint(S, solid(hex('#0a070d')));
  bevel(cv, grow(S, -1.6), { color: grad('#544a68', '#2c263c', 0, 96), w: 4, h: 1.5, spec: 0.35 });
  cv.paint(grow(I, 1.8), solid(hex('#0a070d')));
  bevel(cv, minus(grow(I, 1.2), grow(I, -0.8)), { color: '#e4b24c', w: 1, h: 1.4, spec: 0.7, amb: 0.5 });
  cv.paint(grow(I, -0.8), grad('#2e2740', '#1c1729', 8, 88));
  cv.each(I.bbox, (x, y, dx, dy) => { const d = -I.d(x, y) - 0.8; if (d > 0) cv.put(dx, dy, 0.02, 0.01, 0.05, 0.42 * Math.pow(clamp(1 - d / 13, 0, 1), 1.6)); });
  // уголки
  for (const [sx, sy] of [[1, 1], [-1, 1], [1, -1], [-1, -1]]) {
    const m = (s) => ({ bbox: [0, 0, 96, 96], d: (x, y) => s.d(sx < 0 ? 96 - x : x, sy < 0 ? 96 - y : y) });
    bevel(cv, m(blob([[3, 8], [8, 3], [25, 4, 1], [17, 9], [13, 13], [9, 17], [4, 25, 1]])), { color: '#ecb94e', w: 2.6, h: 1.5, spec: 0.9, line: 1.2, lineC: '#160c06' });
    bevel(cv, m(circle(8.6, 8.6, 2.5)), { color: '#5ab0ff', w: 2.5, h: 1.5, line: 0.9, lineC: '#160c06' });
  }
}
function panelLight(cv, u = 1) {
  const n = 96 * u, S = rrect(48, 48, 94, 94, 15);
  cv.paint(S, solid(hex('#1a0e08')));
  bevel(cv, grow(S, -1.6), { color: grad('#a5713c', '#5c3718', 0, 96), w: 4, h: 1.5, spec: 0.35 });
  const I = grow(S, -7);
  cv.paint(grow(I, 1.2), solid(hex('#2c180a')));
  cv.paint(I, grad3('#fbeecb', '#f0dcb0', '#dfc48e', 8, 88));
  cv.each(I.bbox, (x, y, dx, dy) => { const d = -I.d(x, y); if (d > 0) cv.put(dx, dy, 0.45, 0.26, 0.08, 0.5 * Math.pow(clamp(1 - d / 11, 0, 1), 1.8)); });
  cv.paint(minus(grow(I, -3.4), grow(I, -4.4)), withAlpha(hex('#a87838'), 0.55));
  for (const [x, y] of [[9, 9], [87, 9], [9, 87], [87, 87]]) {
    bevel(cv, circle(x, y, 4.4), { color: '#f0bc50', w: 4, h: 1.5, spec: 0.9, line: 1.2, lineC: '#1a0e08' });
  }
}
function panelInset(cv) {
  const S = rrect(48, 48, 94, 94, 15);
  bevel(cv, S, { color: grad('#1a1526', '#5a5070', 0, 96), w: 2.4, h: 0.6, spec: 0.1 });
  const I = grow(S, -2.4);
  cv.paint(I, grad('#120e1c', '#1d182a', 2, 90));
  cv.each(I.bbox, (x, y, dx, dy) => { const d = -I.d(x, y); if (d > 0) cv.put(dx, dy, 0, 0, 0, 0.55 * Math.pow(clamp(1 - d / 10, 0, 1), 1.5) * clamp(1.15 - y / 96, 0.2, 1)); });
}
function tab(cv, on) {
  const S = rrect(48, 48, 94, 94, 18);
  cv.paint(S, solid(hex('#0a070d')));
  if (on) {
    bevel(cv, grow(S, -1.8), { color: grad3('#ffeaa8', '#dca23a', '#8a5416', 0, 96), w: 2.8, h: 1.6, spec: 0.8, amb: 0.5 });
    const I = grow(S, -5.2);
    cv.paint(grow(I, 0.8), solid(hex('#1c0f2c')));
    cv.paint(I, grad3('#9a78e0', '#6644b0', '#432a80', 6, 90));
    cv.paint(both(grow(I, -2.4), rrect(48, 24, 96, 34, 0)), (x, y) => [1, 1, 1, 0.26 * (1 - clamp((y - 8) / 34, 0, 1))]);
    bevelLines(cv, I, 1);
  } else {
    bevel(cv, grow(S, -1.8), { color: grad('#5a5270', '#322c42', 0, 96), w: 2.6, h: 1.4, spec: 0.25 });
    const I = grow(S, -5);
    cv.paint(grow(I, 0.8), solid(hex('#0c0912')));
    cv.paint(I, grad('#3c354e', '#262034', 6, 90));
    bevelLines(cv, I, 0.7);
  }
}
function barBg(cv) {
  const S = rrect(48, 20, 95, 39, 18.5);
  cv.paint(S, solid(hex('#0a070d')));
  bevel(cv, grow(S, -1), { color: grad3('#ffeaa8', '#cc9234', '#7a4a14', 0, 40), w: 2, h: 1.5, spec: 0.7 });
  const I = grow(S, -4);
  cv.paint(grow(I, 0.6), solid(hex('#050308')));
  cv.paint(I, grad('#0e0a16', '#2c2540', 4, 36));
  cv.each(I.bbox, (x, y, dx, dy) => { const d = -I.d(x, y); if (d > 0) cv.put(dx, dy, 0, 0, 0, 0.5 * clamp(1 - d / 7, 0, 1) * clamp(1.2 - y / 32, 0, 1)); });
}
function barFill(cv) { // белая: код красит её, поэтому объём — только серым
  const S = rrect(48, 20, 95, 39, 18.5);
  cv.paint(S, (x, y) => { const t = y / 40; const v = t < 0.5 ? 1 : 1 - (t - 0.5) * 0.52; return [v, v, v, 1]; });
  cv.paint(both(grow(S, -3), rrect(48, 11, 96, 14, 0)), (x, y) => [1, 1, 1, 0.5]);
  cv.each(S.bbox, (x, y, dx, dy) => { const d = -S.d(x, y); if (d > 0 && y > 20) cv.put(dx, dy, 0, 0, 0, 0.22 * clamp(1 - d / 4, 0, 1)); });
}
// Лента заголовка: концы по 60 px, середина (60…260) одинакова по горизонтали
function ribbon(cv) {
  const red = ['#f0604a', '#bc2a30', '#7c1220'];
  for (const s of [1, -1]) {
    const X = (x) => s > 0 ? x : 320 - x;
    const tail = poly([[X(3), 24], [X(56), 24], [X(56), 74], [X(3), 74], [X(17), 49]]);
    cv.paint(grow(tail, 2.4), solid(hex('#1a060a')));
    bevel(cv, tail, { color: (x, y) => mix(hex('#a02430'), hex('#5c0c1a'), clamp((s > 0 ? x : 320 - x) / 58, 0, 1)), w: 4, h: 1, spec: 0.3 });
    cv.paint(both(tail, union(rrect(160, 29.5, 320, 2, 0), rrect(160, 68.5, 320, 2, 0))), solid(hex('#e0a840')));
    // складка
    const fold = poly([[X(40), 62], [X(56), 62], [X(56), 74]]);
    cv.paint(grow(fold, 1.2), solid(hex('#1a060a'))); cv.paint(fold, solid(hex('#38060e')));
  }
  const main = rrect(160, 34, 240, 58, 5);
  cv.paint(grow(main, 2.6), solid(hex('#1a060a')));
  cv.paint(main, grad3(red[0], red[1], red[2], 5, 64));
  cv.paint(both(main, rrect(160, 16, 320, 24, 0)), (x, y) => [1, 1, 1, 0.24 * (1 - clamp((y - 6) / 22, 0, 1))]);
  for (const y of [10.5, 57.5]) {
    cv.paint(both(main, rrect(160, y + 1, 320, 4.4, 0)), solid(hex('#4a0a14')));
    cv.paint(both(main, rrect(160, y, 320, 3.2, 0)), grad('#fff0b4', '#d8962a', y - 1.6, y + 1.6));
  }
  for (const s of [1, -1]) {
    const x = s > 0 ? 50 : 270;
    cv.each([x - 14, 4, x + 14, 64], (px, py, dx, dy) => { const d = s > 0 ? px - 41 : 279 - px; if (main.d(px, py) < 0 && d >= 0) cv.put(dx, dy, 0, 0, 0, 0.32 * Math.pow(clamp(1 - d / 14, 0, 1), 1.6)); });
    A.crystal(cv, x + s * 2, 34, 11, 19, '#ffc848', { line: 1.8, lineC: '#3a0810' });
  }
}

// ---------------------------------------------------------------- ячейки героев
const SLOT = {
  ally: { hi: '#a6caff', base: '#3f74cc', lo: '#16305f', gem: '#46a6ff', thread: '#ffd977' },
  enemy: { hi: '#ff9d92', base: '#b23440', lo: '#4a101c', gem: '#ff4a3c', thread: '#ffcf70' },
};
const TANK = blob([[5, 8, 1], [48, 9], [95, 3, 1], [142, 9], [185, 8, 1], [186, 90], [183, 158], [164, 190], [132, 207], [95, 218, 1], [58, 207], [26, 190], [7, 158], [4, 90]], 8);
function slot(cv, k, tank) {
  const S = SLOT[k], hi = hex(S.hi), base = hex(S.base), lo = hex(S.lo);
  const out = tank ? grow(TANK, -4) : rrect(95, 110, 184, 214, 22);
  if (tank) glow(cv, out, '#7ad4ff', 9, 0.95);
  const win = tank ? grow(TANK, -19) : rrect(95, 110, 152, 182, 12);
  cv.paint(out, solid(hex('#0e0a12')));
  bevel(cv, minus(grow(out, -2), grow(win, 1.5)), {
    w: 6, h: 1.5, spec: 0.55, gloss: 14,
    color: (x, y) => {
      const t = y / 220; let c = t < 0.4 ? mix(hi, base, 0.25 + t * 1.8) : mix(base, lo, (t - 0.4) * 1.3);
      const n = A.noise(x * 0.09, y * 0.9, 5) * 0.12 + A.fbm(x * 0.05, y * 0.05, 3, 9) * 0.2 - 0.16;
      return n > 0 ? tint(c, n) : shade(c, 1 + n * 1.5);
    },
  });
  const g = grow(win, 5.5);
  bevel(cv, minus(grow(g, 1.3), grow(g, -1.3)), { color: S.thread, w: 1.3, h: 1.5, spec: 0.8, amb: 0.5 });
  cv.paint(grow(win, 1.5), solid(hex('#0a070d')));
  cv.paint(win, A.radial(95, 90, 140, '#3a3050', '#0f0b15', 1.1));
  cv.each(win.bbox, (x, y, dx, dy) => { const d = -win.d(x, y); if (d > 0) cv.put(dx, dy, 0, 0, 0, 0.6 * Math.pow(clamp(1 - d / 12, 0, 1), 1.5)); });
  const go = { color: A.GOLDC(0, 40), w: 3, h: 1.5, spec: 0.9, gloss: 14, line: 1.6, lineC: '#1c0e04' };
  if (!tank) {
    const c = blob([[3, 12], [12, 3], [40, 5, 1], [26, 13], [18, 18], [13, 26], [5, 40, 1]]);
    for (const [sx, sy] of [[1, 1], [-1, 1], [1, -1], [-1, -1]]) {
      const m = (s) => ({ bbox: [sx < 0 ? 190 - s.bbox[2] : s.bbox[0], sy < 0 ? 220 - s.bbox[3] : s.bbox[1], sx < 0 ? 190 - s.bbox[0] : s.bbox[2], sy < 0 ? 220 - s.bbox[1] : s.bbox[3]], d: (x, y) => s.d(sx < 0 ? 190 - x : x, sy < 0 ? 220 - y : y) });
      bevel(cv, m(c), go);
      bevel(cv, m(circle(12.5, 12.5, 3)), { color: '#fff0b8', w: 3, h: 1.6, line: 1, lineC: '#5a3408' });
    }
  } else {
    // заклёпки щита и нижний шип
    for (const s of [1, -1]) for (const [x, y] of [[14, 24], [12, 66], [12, 108], [14, 148], [31, 178], [60, 197]])
      bevel(cv, circle(s > 0 ? x : 190 - x, y, 3.4), { color: '#ffe08a', w: 3, h: 1.6, spec: 0.9, line: 1.2, lineC: '#1c0e04' });
    bevel(cv, blob([[70, 201, 1], [84, 200], [95, 188, 1], [106, 200], [120, 201, 1], [106, 210], [95, 219, 1], [84, 210]]), go);
  }
  bevel(cv, blob([[60, 3, 1], [78, 8], [95, 27, 1], [112, 8], [130, 3, 1], [95, 1]]), go);
  A.crystal(cv, 95, 12, 14, 20, S.gem, { line: 1.8, glow: 7 });
}
function slotEmpty(cv) {
  const out = rrect(95, 110, 184, 214, 22), win = rrect(95, 110, 152, 182, 12);
  cv.paint(out, solid(hex('#0e0c12')));
  bevel(cv, minus(grow(out, -2), grow(win, 1.5)), { w: 6, h: 1.4, spec: 0.15, color: (x, y) => { const n = A.fbm(x * 0.07, y * 0.07, 4, 21); return mix(hex('#4a4854'), hex('#8e8b9a'), n * 1.1 - y / 700); } });
  cv.paint(grow(win, 1.5), solid(hex('#0a090e')));
  cv.paint(win, (x, y) => mix(hex('#2c2934'), hex('#131118'), clamp(Math.hypot(x - 95, y - 100) / 125 + (A.fbm(x * 0.05, y * 0.05, 3, 4) - 0.5) * 0.4, 0, 1)));
  cv.each(win.bbox, (x, y, dx, dy) => { const d = -win.d(x, y); if (d > 0) cv.put(dx, dy, 0, 0, 0, 0.65 * Math.pow(clamp(1 - d / 14, 0, 1), 1.5)); });
  // надгробная метка: сломанный меч
  const cr = (p, w) => { const s = A.stroke(p.map((q, i) => [q[0], q[1], w * (1 - i / p.length) + 0.4])); cv.paint(at(s, 0.9, 1), withAlpha([1, 1, 1], 0.14)); cv.paint(s, solid(hex('#07060a'))); };
  cr([[20, 34], [34, 46], [36, 62], [52, 70], [58, 88]], 2.6); cr([[36, 62], [26, 74]], 1.4);
  cr([[172, 168], [158, 160], [150, 144], [136, 140]], 2.4); cr([[158, 160], [150, 176]], 1.3);
  const bl = at(poly([[-7, 34], [-7, -10], [-1, -20], [2, -12], [7, -18], [7, 34]]), 95, 96), gd = at(rrect(0, 38, 40, 8, 3), 95, 96), gr = at(rrect(0, 52, 8, 22, 3), 95, 96);
  for (const s of [bl, gd, gr]) bevel(cv, s, { color: '#5c5868', w: 4, h: 1.2, spec: 0.2, line: 2, lineC: '#0a090e' });
}

// ---------------------------------------------------------------- круглые кнопки и HUD
function roundBtn(cv, cx, cy, R, ring, c) {
  softPaint(cv, circle(cx, cy + R * 0.07, R * 0.94), [0, 0, 0], R * 0.08, 0.6);
  cv.paint(circle(cx, cy, R), solid(hex('#0f0a12')));
  bevel(cv, circle(cx, cy, R - 2), { color: grad3(ring[0], ring[1], ring[2], cy - R, cy + R), w: R * 0.09, h: 1.6, spec: 0.8, gloss: 14, metal: 0.05 });
  const r2 = R * 0.84;
  cv.paint(circle(cx, cy, r2), solid(shade(hex(c[3]), 0.5)));
  cv.paint(circle(cx, cy, r2 - 1.5), solid(hex(c[3])));
  const f = circle(cx, cy - R * 0.045, r2 - R * 0.05);
  cv.paint(f, A.radial(cx - R * 0.2, cy - R * 0.45, R * 1.35, c[0], c[2], 0.9));
  softPaint(cv, both(f, ellipse(cx, cy + R * 0.62, R * 0.6, R * 0.22)), hex(c[0]), R * 0.16, 0.5, 'atop');
  bevelLines(cv, f, R * 0.035);
}
function endTurn(cv) {
  roundBtn(cv, 85, 83, 80, ['#fff0b4', '#dca03a', '#7c4a12'], BTN.green);
  for (let i = 0; i < 12; i++) { const a = i * PI / 6 + PI / 12; bevel(cv, circle(85 + Math.cos(a) * 72.6, 83 + Math.sin(a) * 72.6, 2.6), { color: '#fff4c8', w: 2.4, h: 1.6, line: 1, lineC: '#4a2a08' }); }
  softPaint(cv, both(circle(85, 79, 58), ellipse(85, 42, 44, 22)), [1, 1, 1], 9, 0.36, 'atop');
  for (const x of [52, 80]) {
    const ar = blob([[x, 33, 1], [x + 13, 33, 1], [x + 36, 58, 1], [x + 13, 83, 1], [x, 83, 1], [x + 21, 58, 1]], 2);
    cv.paint(at(grow(ar, 2.4), 0, 2), solid(hex('#17440f')));
    bevel(cv, ar, { color: grad('#ffffff', '#d8f4b8', 34, 82), w: 4, h: 0.9, spec: 0.2, amb: 0.6 });
  }
}
function mulligan(cv) {
  button(cv, ['#8f97b4', '#5c6384', '#3d4362', '#262a42'], { r: 26, rim: ['#ffeeb0', '#e0a63c', '#8a5416'], k: 1.2, lip: 7 });
  // две карты и стрелки обмена
  for (const [x, y, r, c] of [[50, 66, -14, '#3a74cc'], [74, 60, 12, '#f2ead8']]) {
    const s = at(rrect(0, 0, 32, 44, 5), x, y, r);
    softPaint(cv, at(s, 1, 4), [0, 0, 0], 4, 0.4);
    bevel(cv, s, { color: c, w: 4, h: 1.2, line: 2.6, spec: 0.4 });
    cv.paint(at(minus(rrect(0, 0, 25, 37, 3), rrect(0, 0, 22, 34, 2.5)), x, y, r), withAlpha(hex(c === '#f2ead8' ? '#a88a50' : '#bfe0ff'), 0.9));
    if (c === '#f2ead8') bevel(cv, at(A.starForm(9, 4), x, y, r), { color: '#f0b030', w: 3, h: 1.2, line: 1.2 });
    else cv.paint(at(poly([[0, -9], [6, 0], [0, 9], [-6, 0]]), x, y, r), solid(hex('#bfe0ff')));
  }
  for (const s of [0, 1]) {
    const T = (f) => s ? { bbox: [0, 0, 128, 128], d: (x, y) => f.d(126 - x, 122 - y) } : f;
    const a = A.curve([22, 40], [26, 20], [52, 14], [74, 20], 4.2, 12), h = poly([[70, 8], [92, 24], [68, 33]]);
    const u = union(a, h);
    cv.paint(grow(T(u), 2.8), solid(hex('#141828')));
    bevel(cv, T(u), { color: '#aef05c', w: 4, h: 1.2, spec: 0.5 });
  }
}
function stoneBtn(cv) {
  roundBtn(cv, 48, 47, 45, ['#ffeeb0', '#d8a03a', '#7a4a14'], ['#8c93b4', '#555c7c', '#30354e', '#1e2136']);
  softPaint(cv, both(circle(48, 45, 32), ellipse(48, 25, 24, 11)), [1, 1, 1], 5, 0.26, 'atop');
}
function hudRibbon(cv) {
  // дубовая балка с коваными концами
  const S = poly([[10, 9], [170, 4], [330, 9], [330, 55], [170, 60], [10, 55]]);
  softPaint(cv, at(S, 0, 4), [0, 0, 0], 4, 0.45);
  bevel(cv, S, { line: 2.4, w: 6, h: 1.4, spec: 0.3, color: (x, y) => {
    const n = A.fbm(x * 0.012, y * 0.22, 4, 11), v = 0.5 + 0.5 * Math.sin(n * 26);
    return mix(hex('#8a5a30'), hex('#5a3418'), v * 0.7 + (y / 64) * 0.3);
  } });
  for (const y of [13, 50.5]) { cv.paint(both(S, rrect(170, y + 1, 300, 3, 0)), withAlpha([0, 0, 0], 0.5)); cv.paint(both(S, rrect(170, y, 300, 1.8, 0)), solid(hex('#e6b450'))); }
  for (const s of [1, -1]) {
    const X = (x) => s > 0 ? x : 340 - x;
    const cap = blob([[X(5), 6, 1], [X(30), 5], [X(46), 15, 1], [X(38), 24], [X(52), 32, 1], [X(38), 40], [X(46), 49, 1], [X(30), 59], [X(5), 58, 1], [X(8), 32]]);
    bevel(cv, cap, { color: A.GOLDC(4, 60), w: 4, h: 1.5, spec: 0.9, line: 2.2, lineC: '#1c0e04' });
    A.crystal(cv, X(24), 32, 13, 21, '#e8463a', { line: 1.8, lineC: '#1c0e04' });
  }
}
function hudPill(cv) {
  const S = rrect(90, 27, 174, 48, 24);
  softPaint(cv, at(S, 0, 3), [0, 0, 0], 3, 0.5);
  cv.paint(grow(S, 1), solid(hex('#120a06')));
  bevel(cv, grow(S, -0.6), { color: grad3('#ffeaa8', '#d09434', '#7a4a14', 3, 51), w: 2.6, h: 1.6, spec: 0.8 });
  const I = grow(S, -4.6);
  cv.paint(grow(I, 0.8), solid(hex('#0a0504')));
  cv.paint(I, grad3('#2a1c22', '#3a2830', '#543a40', 8, 46));
  cv.each(I.bbox, (x, y, dx, dy) => { const d = -I.d(x, y); if (d > 0) cv.put(dx, dy, 0, 0, 0, 0.55 * clamp(1 - d / 9, 0, 1) * clamp(1.25 - y / 44, 0, 1)); });
}
function badge(cv) {
  softPaint(cv, circle(32, 34, 28), [0, 0, 0], 3, 0.5);
  cv.paint(circle(32, 31, 29.5), solid(hex('#120a08')));
  bevel(cv, circle(32, 31, 28), { color: grad3('#fff0b8', '#e0a63c', '#8a5416', 3, 59), w: 4.5, h: 1.6, spec: 0.9, gloss: 14 });
  cv.paint(circle(32, 31, 22.5), solid(hex('#160a06')));
  cv.paint(circle(32, 31, 21.5), A.radial(28, 22, 38, '#7c3a2a', '#1e0a08'));
  softPaint(cv, both(circle(32, 31, 20), ellipse(32, 18, 14, 7)), [1, 1, 1], 4, 0.24, 'atop');
}
function ringSp(cv) {
  // кольцо с дыркой: портрет лежит под ним
  cv.paint(minus(circle(32, 32, 31), circle(32, 32, 22.6)), solid(hex('#140c0a')));
  bevel(cv, minus(circle(32, 32, 29.6), circle(32, 32, 24)), { color: grad3('#fff2c0', '#e2aa40', '#8a5416', 2, 62), w: 5, h: 1.6, spec: 0.9, gloss: 14 });
  for (let i = 0; i < 8; i++) { const a = PI / 8 + i * PI / 4; bevel(cv, circle(32 + Math.cos(a) * 26.6, 32 + Math.sin(a) * 26.6, 1.9), { color: '#fff6d0', w: 1.8, h: 1.5, line: 0.8, lineC: '#5a3408' }); }
}
function stageGem(cv) {
  A.crystal(cv, 26, 27, 1, 1, '#000000', { line: 0 });
  const D = (r) => poly([[26, 26 - r], [26 + r, 26], [26, 26 + r], [26 - r, 26]]);
  softPaint(cv, at(D(23), 0, 2), [0, 0, 0], 3, 0.5);
  cv.paint(D(25.4), solid(hex('#140c06')));
  bevel(cv, D(23.4), { color: A.GOLDC(3, 49), w: 4, h: 1.6, spec: 0.9, gloss: 14 });
  cv.paint(D(17), solid(hex('#140c06')));
  bevel(cv, D(15.6), { color: grad('#ff8a5a', '#a01c1c', 12, 40), w: 6, h: 1.1, spec: 0.7 });
}
function medallion(cv) {
  // круглый щиток под главное число: по кромке восемь зубцов
  const teeth = [];
  for (let i = 0; i < 48; i++) { const a = i * PI / 24, r = 29.6 + 1.6 * Math.pow(Math.abs(Math.cos(a * 4)), 6) - 0.6; teeth.push([32 + Math.cos(a) * r, 32 + Math.sin(a) * r]); }
  const S = poly(teeth);
  cv.paint(S, solid(hex('#120a08')));
  bevel(cv, grow(S, -1.6), { color: A.GOLDC(3, 61), w: 4, h: 1.7, spec: 0.95, gloss: 14 });
  cv.paint(circle(32, 32, 23.4), solid(hex('#120a08')));
  bevel(cv, circle(32, 32, 22.4), { color: A.radial(30, 24, 34, '#4a3c5c', '#120d1a'), w: 5, h: 0.7, spec: 0.25 });
  cv.paint(minus(circle(32, 32, 20.4), circle(32, 32, 19.4)), withAlpha(hex('#e8b850'), 0.5));
}
function costGem(cv) {
  // огранённый сапфир в золотой оправе, центр спокойный под цифру
  const P = (r, o = 0) => { const p = []; for (let i = 0; i < 8; i++) { const a = PI / 8 + i * PI / 4 + o; p.push([32 + Math.cos(a) * r, 32 + Math.sin(a) * r]); } return p; };
  cv.paint(poly(P(33)), solid(hex('#120a08')));
  bevel(cv, poly(P(31)), { color: A.GOLDC(2, 62), w: 4, h: 1.7, spec: 0.95, gloss: 14 });
  cv.paint(poly(P(25.6)), solid(hex('#06102a')));
  const o = P(24.4), n = P(17), v = [0.62, 0.42, 0.5, 0.8, 1.35, 1.7, 1.55, 0.95], c = hex('#2f86ea');
  for (let i = 0; i < 8; i++) { const j = (i + 1) % 8; cv.paint(grow(poly([o[i], o[j], n[j], n[i]]), 0.3), solid(v[i] > 1 ? tint(c, v[i] - 1) : shade(c, v[i]))); }
  cv.paint(poly(n), A.grad('#3f9cf6', '#1a55b4', 16, 48));
  softPaint(cv, both(poly(n), ellipse(28, 22, 12, 6)), [1, 1, 1], 4, 0.4, 'atop');
}

// ---------------------------------------------------------------- пергамент-поле и мелкие девятичастные
function parchment(cv) {
  const S = rrect(256, 256, 506, 506, 26);
  softPaint(cv, S, [0, 0, 0], 4, 0.7);
  bevel(cv, grow(S, -2), { line: 0, w: 8, h: 1.4, spec: 0.3, color: (x, y) => {
    // деревянная рама: волокна вдоль стороны, у углов — под 45°
    const hor = Math.min(y, 512 - y) < Math.min(x, 512 - x), n = hor ? A.fbm(x * 0.008, y * 0.16, 3, 5) : A.fbm(x * 0.16, y * 0.008, 3, 6);
    return mix(hex('#8c5b30'), hex('#4e2d14'), 0.5 + 0.5 * Math.sin(n * 24));
  } });
  const I = grow(S, -20);
  cv.paint(grow(I, 3.6), solid(hex('#1a0e06')));
  bevel(cv, grow(I, 2.8), { color: '#e8b64c', w: 1.6, h: 1.6, spec: 0.8, amb: 0.45 });
  cv.paint(grow(I, 0.8), solid(hex('#2c180a')));
  cv.paint(I, (x, y) => {
    const n = A.fbm(x * 0.012, y * 0.012, 4, 2), f = A.fbm(x * 0.05, y * 0.012, 3, 8);
    return shade(mix(hex('#f0dcae'), hex('#d8bb84'), clamp(n * 1.2 - 0.2, 0, 1)), 0.965 + f * 0.07);
  });
  cv.each(I.bbox, (x, y, dx, dy) => { const d = -I.d(x, y); if (d > 0 && d < 46) cv.put(dx, dy, 0.36, 0.2, 0.06, 0.6 * Math.pow(1 - d / 46, 2.2)); });
  // угловые розетки
  for (const [sx, sy] of [[1, 1], [-1, 1], [1, -1], [-1, -1]]) {
    const m = (s) => ({ bbox: [sx < 0 ? 512 - s.bbox[2] : s.bbox[0], sy < 0 ? 512 - s.bbox[3] : s.bbox[1], sx < 0 ? 512 - s.bbox[0] : s.bbox[2], sy < 0 ? 512 - s.bbox[1] : s.bbox[3]], d: (x, y) => s.d(sx < 0 ? 512 - x : x, sy < 0 ? 512 - y : y) });
    bevel(cv, m(blob([[5, 26], [12, 12], [26, 5], [84, 8, 1], [60, 22], [48, 24], [40, 34], [52, 48, 1], [34, 40], [24, 48], [22, 60], [8, 84, 1]])), { color: '#eab84e', w: 5, h: 1.6, spec: 0.9, gloss: 14, line: 2.2, lineC: '#1c0e04' });
    bevel(cv, m(circle(23, 23, 7)), { color: '#d8402e', w: 7, h: 1.5, spec: 1, line: 2, lineC: '#1c0e04', rim: '#ffb080' });
  }
}

module.exports = function register(make) {
  const raw = { raw: true };
  for (const n in BTN) make('ui', 'btn_' + n, 96, 96, cv => button(cv, BTN[n], n === 'grey' ? { rim: STEEL } : {}), raw);
  make('ui', 'panel_dark', 96, 96, panelDark, raw);
  make('ui', 'panel_light', 96, 96, cv => panelLight(cv), raw);
  make('ui', 'panel_inset', 96, 96, panelInset, raw);
  make('ui', 'tab_on', 96, 96, cv => tab(cv, true), raw);
  make('ui', 'tab_off', 96, 96, cv => tab(cv, false), raw);
  make('ui', 'bar_bg', 96, 40, barBg, raw);
  make('ui', 'bar_fill', 96, 40, barFill, raw);
  make('ui', 'title_ribbon', 320, 80, ribbon, raw);
  make('ui', 'medallion', 64, 64, medallion, raw);
  make('ui', 'cost_gem', 64, 64, costGem, raw);
  make('ui', 'slot_ally', 190, 220, cv => slot(cv, 'ally'));
  make('ui', 'slot_enemy', 190, 220, cv => slot(cv, 'enemy'));
  make('ui', 'slot_tank_ally', 190, 220, cv => slot(cv, 'ally', true));
  make('ui', 'slot_tank_enemy', 190, 220, cv => slot(cv, 'enemy', true));
  make('ui', 'slot_empty', 190, 220, slotEmpty);
  make('ui', 'btn_end_turn', 170, 170, endTurn);
  make('ui', 'btn_mulligan', 128, 128, mulligan);
  make('ui', 'btn_stone', 96, 96, stoneBtn);
  make('ui', 'btn_wide', 64, 64, cv => button(cv, BTN.blue, { r: 17, k: 0.8, lip: 5 }));
  make('ui', 'btn_rewarded', 64, 64, cv => button(cv, BTN.purple, { r: 17, k: 0.8, lip: 5 }));
  make('ui', 'panel', 96, 96, cv => panelLight(cv));
  make('ui', 'hud_ribbon', 340, 66, hudRibbon);
  make('ui', 'hud_pill', 180, 56, hudPill);
  make('ui', 'hud_stage_gem', 52, 52, stageGem);
  make('ui', 'badge_round', 64, 64, badge);
  make('ui', 'portrait_ring', 64, 64, ringSp);
  make('ui', 'parchment', 512, 512, parchment);
};
