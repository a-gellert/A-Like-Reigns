'use strict';
// Фоны. Столы — вид сверху: центр спокойный, детали по краям. menu — ночной замок для главного экрана.
// Цвета заранее сведены к шагам яркости по 1/255 без шума: такие PNG сжимаются в разы лучше.
const A = require('./kit');
const { lerp, solid, hex, rrect, circle, ellipse, capsule, poly, mix, shade, tint, withAlpha, clamp, softPaint, at, blob, stroke, curve, union, both, minus, grow, bevel, glow, grad, grad3, radial, Canvas } = A;
const PI = Math.PI, N = 1024;
const sm = (t) => { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); };

// общая доводка стола: свет сверху слева, тёмные края
function light(cv, warm, dark, k = 0.62) {
  const w = hex(warm), d = hex(dark);
  cv.each([0, 0, N, N], (x, y, dx, dy) => {
    const r = Math.hypot(x - 470, y - 430) / 720, a = 0.24 * Math.pow(clamp(1 - r * 1.25, 0, 1), 1.4); if (a > 0.003) cv.put(dx, dy, w[0], w[1], w[2], a, 'screen');
    const v = clamp((Math.hypot(x - 512, y - 512) - 330) / 400, 0, 1), b = k * v * v; if (b > 0.003) cv.put(dx, dy, d[0], d[1], d[2], b);
  });
}
// трещина-ломаная с ответвлениями
function crack(x, y, a, len, w, sd, depth = 0) {
  const l = [], p = [[x, y, w]]; let k = 0;
  for (let d = 0; d < len; k++) { const st = 18 + A.hash2(k, sd, 1) * 26; a += (A.hash2(k, sd, 2) - 0.5) * 1.1; x += Math.cos(a) * st; y += Math.sin(a) * st; d += st; p.push([x, y, Math.max(0.5, w * (1 - d / len))]); if (depth < 1 && A.hash2(k, sd, 3) > 0.62) l.push(...crack(x, y, a + (A.hash2(k, sd, 4) > 0.5 ? 0.9 : -0.9), len * 0.4, w * 0.6, sd * 3 + k, depth + 1)); }
  l.push(p); return l;
}
const strokes = (list) => list.map(stroke);
// угловая ковка: 4 отражения
const four = (f) => { for (const [sx, sy] of [[1, 1], [-1, 1], [1, -1], [-1, -1]]) f(s => ({ bbox: [sx < 0 ? N - s.bbox[2] : s.bbox[0], sy < 0 ? N - s.bbox[3] : s.bbox[1], sx < 0 ? N - s.bbox[0] : s.bbox[2], sy < 0 ? N - s.bbox[1] : s.bbox[3]], d: (x, y) => s.d(sx < 0 ? N - x : x, sy < 0 ? N - y : y) })); };
function corner(cv, c, gemC, metal) {
  four((m) => {
    const s = blob([[-20, -20, 1], [250, -20, 1], [214, 26], [150, 36], [120, 58], [128, 96], [104, 104, 1], [96, 128], [58, 120], [36, 150], [26, 214], [-20, 250, 1]]);
    softPaint(cv, at(m(s), 4, 10), [0, 0, 0], 16, 0.5);
    bevel(cv, m(s), { color: (x, y) => shade(hex(c), 0.8 + 0.4 * A.fbm(x * 0.02, y * 0.02, 3, 4)), w: 13, h: 1.5, spec: metal, gloss: 14, line: 4, lineC: '#0c0810' });
    bevel(cv, m(minus(grow(s, -15), grow(s, -19))), { color: tint(hex(c), 0.35), w: 2, h: 1.4, spec: 0.5 });
    bevel(cv, m(circle(58, 58, 24)), { color: tint(hex(c), 0.2), w: 9, h: 1.5, spec: 0.8, line: 3, lineC: '#0c0810' });
    glow(cv, m(circle(58, 58, 14)), gemC, 26, 0.5); bevel(cv, m(circle(58, 58, 15)), { color: gemC, w: 15, h: 1.4, spec: 1, line: 2.4, lineC: '#0c0810', rim: '#ffffff', rimA: 0.3 });
    for (const [x, y] of [[150, 14], [208, 8], [14, 150], [8, 208], [104, 30], [30, 104]]) bevel(cv, m(circle(x, y, 6)), { color: tint(hex(c), 0.5), w: 5, h: 1.6, spec: 0.8, line: 2, lineC: '#0c0810' });
  });
}
function table(cv) { // дубовые доски
  const ph = 128;
  cv.fill((x, y) => {
    const i = Math.floor(y / ph), v = y - i * ph, off = A.hash2(i, 3, 1) * 900, jx = [A.hash2(i, 1, 9) * 520 + 60, A.hash2(i, 2, 9) * 420 + 560];
    const seg = x < jx[0] ? 0 : x < jx[1] ? 1 : 2, h = A.hash2(i, seg, 5), n = A.fbm((x + off + seg * 300) / 330, v / 34 + i * 7 + seg * 3, 3, 11), g = 0.5 + 0.5 * Math.sin(n * 34);
    let c = mix(hex('#9a6234'), hex('#6c3f1e'), g * 0.62 + h * 0.34); c = shade(c, 0.9 + h * 0.16);
    const e = Math.min(v, ph - v), jd = Math.min(Math.abs(x - jx[0]), Math.abs(x - jx[1]));
    if (v < 7 && v > 2.4) c = tint(c, 0.16 * (1 - (v - 2.4) / 4.6)); if (e < 2.6 || jd < 2) c = shade(c, 0.3); else if (ph - v < 9) c = shade(c, 0.66 + 0.34 * (ph - v) / 9); else if (jd < 5) c = shade(c, 0.8);
    return c;
  });
  for (let i = 0; i < 8; i++) for (let s = 0; s < 2; s++) { const x = A.hash2(i, s + 1, 9) * (s ? 420 : 520) + (s ? 560 : 60); for (const m of [-14, 14]) for (const q of [26, 102]) bevel(cv, circle(x + m, i * 128 + q, 4.4), { color: '#5a5058', w: 4, h: 1.5, line: 1.8, lineC: '#24120a' }); }
  light(cv, '#ffcf8a', '#140804'); corner(cv, '#a87a34', '#d8402e', 0.7);
}
// каменные плиты: клетки со смещёнными узлами
function slabs(x, y, size, sd) {
  let d1 = 1e9, d2 = 1e9, id = 0; const gx = Math.floor(x / size), gy = Math.floor(y / size);
  for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) { const cx = gx + i, cy = gy + j, px = (cx + 0.5 + (A.hash2(cx, cy, sd) - 0.5) * 0.62) * size, py = (cy + 0.5 + (A.hash2(cx, cy, sd + 1) - 0.5) * 0.62) * size, d = Math.max(Math.abs(x - px), Math.abs(y - py)) * 0.55 + Math.hypot(x - px, y - py) * 0.45; if (d < d1) { d2 = d1; d1 = d; id = cx * 131 + cy; } else if (d < d2) d2 = d; }
  return [d2 - d1, id];
}
function slabTable(cv, o) {
  const a = hex(o.a), b = hex(o.b), g = hex(o.gap);
  cv.fill((x, y) => {
    const wx = x + (A.noise(x / 60, y / 60, 2) - 0.5) * 16, wy = y + (A.noise(x / 60, y / 60, 5) - 0.5) * 16, [e, id] = slabs(wx, wy, o.size, o.sd), h = A.hash2(id, 7, 3);
    const n = A.fbm(x / 90 + h * 40, y / 90, 4, 8); let c = shade(mix(a, b, n * 0.8 + h * 0.3), 0.92 + h * 0.14);
    if (e < 5) return g; if (e < 15) { const [e2] = slabs(wx - 5, wy - 6, o.size, o.sd); const k = (15 - e) / 10; return e2 < e ? tint(c, 0.16 * k) : shade(c, 1 - 0.34 * k); } return c;
  });
}
function stoneT(cv) {
  slabTable(cv, { a: '#7c7a8a', b: '#54525f', gap: '#24222c', size: 210, sd: 4 });
  for (const [x, y, a, l, w, s] of [[0, 330, 0.3, 330, 5, 3], [1024, 700, 3.5, 320, 5, 8], [700, 0, 1.4, 260, 4, 12], [260, 1024, -1.2, 280, 4, 17]]) for (const q of strokes(crack(x, y, a, l, w, s))) { cv.paint(at(q, 1.6, 2), withAlpha([1, 1, 1], 0.16)); cv.paint(q, solid(hex('#211f29'))); }
  // мох по краям
  for (let i = 0; i < 46; i++) { const a = A.hash2(i, 1, 21) * 2 * PI, r = 500 + A.hash2(i, 2, 21) * 150, x = 512 + Math.cos(a) * r * 1.1, y = 512 + Math.sin(a) * r, q = 16 + A.hash2(i, 3, 21) * 40; softPaint(cv, ellipse(x, y, q * 1.3, q), hex(i % 2 ? '#5a7a3e' : '#46643a'), q * 0.45, 0.72); }
  light(cv, '#cfd8ff', '#0a0912'); corner(cv, '#6e7488', '#58c8ff', 0.5);
}
function iceT(cv) {
  cv.fill((x, y) => { const n = A.fbm(x / 210, y / 170, 4, 6), m = A.fbm(x / 70 + 9, y / 70, 3, 9), v = clamp(n * 1.3 - 0.2 + (m - 0.5) * 0.2, 0, 1); return v < 0.5 ? mix(hex('#2a5f94'), hex('#4c93c4'), v * 2) : mix(hex('#4c93c4'), hex('#9cd4ec'), (v - 0.5) * 1.7); });
  for (const [x, y, a, l, w, s] of [[0, 210, 0.5, 520, 5, 5], [1024, 380, 2.9, 430, 4.4, 9], [330, 1024, -1.1, 430, 5, 14], [1024, 900, 3.6, 480, 5, 19], [560, 0, 1.9, 340, 4, 23]]) for (const q of strokes(crack(x, y, a, l, w, s))) { glow(cv, q, '#e8fbff', 13, 0.3); cv.paint(at(q, 2, 3), withAlpha(hex('#143a66'), 0.5)); cv.paint(q, withAlpha(hex('#eefcff'), 0.85)); }
  // снежные наносы
  for (let i = 0; i < 40; i++) { const a = i / 40 * 2 * PI, r = 590 + A.hash2(i, 2, 31) * 110, q = 70 + A.hash2(i, 3, 31) * 70; softPaint(cv, ellipse(512 + Math.cos(a) * r, 512 + Math.sin(a) * r, q * 1.2, q), hex('#eaf6ff'), 36, 0.8); }
  four((m) => { for (const [x, y, w, h, q] of [[60, 74, 74, 190, 128], [128, 46, 56, 150, 104], [46, 138, 56, 146, 156], [28, 30, 80, 150, 135]]) { const s = at(poly([[0, -h / 2], [w / 2, -h / 5], [w / 2.4, h / 2], [-w / 2.4, h / 2], [-w / 2, -h / 5]]), x, y, q); softPaint(cv, at(m(s), 4, 9), [0.04, 0.12, 0.28], 14, 0.5); bevel(cv, m(s), { color: (px, py) => mix(hex('#e4faff'), hex('#3a90cc'), clamp(A.fbm(px / 60, py / 60, 2, 3), 0, 1)), w: 24, h: 1.5, spec: 0.7, line: 4, lineC: '#123a66', rim: '#c8f4ff' }); } });
  light(cv, '#e8fbff', '#081a38', 0.55);
}
function lavaT(cv) {
  slabTable(cv, { a: '#5a4244', b: '#33242a', gap: '#1c1014', size: 230, sd: 9 });
  // раскалённые щели только по краям
  cv.each([0, 0, N, N], (x, y, dx, dy) => { const r = Math.hypot(x - 512, y - 512), k = sm((r - 330) / 190); if (k <= 0) return; const wx = x + (A.noise(x / 60, y / 60, 2) - 0.5) * 16, wy = y + (A.noise(x / 60, y / 60, 5) - 0.5) * 16, [e] = slabs(wx, wy, 230, 9); if (e < 44) { const g = Math.pow(1 - e / 44, 2.6) * k; cv.put(dx, dy, 1, 0.34, 0.06, 0.75 * g, 'screen'); if (e < 8) { const c = mix(hex('#fff0a0'), hex('#ff7a1a'), e / 8); cv.put(dx, dy, c[0], c[1], c[2], k * clamp((8 - e) / 3, 0, 1)); } } });
  for (let i = 0; i < 50; i++) { const a = A.hash2(i, 1, 41) * 2 * PI, r = 400 + A.hash2(i, 2, 41) * 260, s = 1.6 + A.hash2(i, 3, 41) * 3, x = 512 + Math.cos(a) * r, y = 512 + Math.sin(a) * r; glow(cv, circle(x, y, s * 0.4), '#ff8a2a', s * 5, 0.8, 'screen'); cv.paint(circle(x, y, s * 0.6), solid(hex('#ffe8a8'))); }
  light(cv, '#ffb070', '#100406', 0.45); corner(cv, '#5e5460', '#ff7a1e', 0.6);
}
function darkT(cv) {
  slabTable(cv, { a: '#4a4060', b: '#2c2540', gap: '#120d1e', size: 256, sd: 14 });
  const C = '#a86aff', R = [];
  for (const [r, w] of [[448, 3.4], [424, 1.6], [352, 1.6]]) R.push(minus(circle(512, 512, r + w), circle(512, 512, r - w)));
  for (let i = 0; i < 24; i++) { const a = i * PI / 12, g = [[[-9, -13, -9, 13], [-9, -13, 9, 0], [9, 0, -9, 4]], [[0, -13, 0, 13], [-9, 0, 9, -10]], [[-9, 13, 0, -13], [0, -13, 9, 13]], [[-9, -13, 9, 13], [9, -13, -9, 13]], [[-8, -13, 8, -13], [0, -13, 0, 13], [0, 0, 9, 6]]][i % 5]; for (const l of g) R.push(at(capsule(l[0], l[1], l[2], l[3], 2.2), 512 + Math.cos(a) * 388, 512 + Math.sin(a) * 388, a * 180 / PI + 90)); }
  for (const s of R) { glow(cv, s, C, 15, 0.34, 'screen'); cv.paint(s, withAlpha(hex('#c8a0ff'), 0.62)); }
  light(cv, '#b8a0ff', '#05030c', 0.6); corner(cv, '#6a5c88', '#d05aff', 0.55);
}

// ---------------------------------------------------------------- главный экран 1280×1280
function menu(cv) {
  const M = 1280, MX = 640, MY = 372, h = hex, SKY = [[0, '#0b1036'], [0.3, '#24296c'], [0.5, '#5a3f96'], [0.62, '#a8609a'], [0.7, '#e89a84']];
  const sky = (y) => { const t = y / M; for (let i = 1; i < SKY.length; i++) if (t < SKY[i][0]) return mix(h(SKY[i - 1][1]), h(SKY[i][1]), sm((t - SKY[i - 1][0]) / (SKY[i][0] - SKY[i - 1][0]))); return h('#e89a84'); };
  cv.fill((x, y) => { let c = sky(y); const r = Math.hypot(x - MX, y - MY) / 520; return mix(c, h('#ffe8c8'), 0.5 * Math.pow(clamp(1 - r, 0, 1), 2)); });
  const r = A.rng(77);
  for (let i = 0; i < 190; i++) { const x = r() * M, y = r() * 640, s = 0.7 + r() * 1.7, a = (1 - y / 700) * (0.4 + r() * 0.6); if (Math.hypot(x - MX, y - MY) < 190) continue; cv.paint(circle(x, y, s), withAlpha([1, 1, 1], a)); if (i % 17 === 0) A.sparkle(cv, x, y, s * 6, '#d8e4ff', a); }
  // луна
  glow(cv, circle(MX, MY, 150), '#ffe6c0', 230, 0.55, 'screen');
  cv.paint(circle(MX, MY, 150), (x, y) => { const n = A.fbm(x / 74, y / 74, 4, 5); return mix(mix(h('#fffaea'), h('#ffe2b4'), clamp((y - MY + 150) / 300, 0, 1)), h('#e0b896'), clamp((n - 0.5) * 2.1, 0, 0.6)); });
  // облака: пологие полосы
  const cloud = (y, th, c, a, sd, sc) => cv.each([0, y - th, M, y + th], (x, py, dx, dy) => { const u = (py - y) / th, n = A.fbm(x / sc, py / (sc * 0.22), 4, sd), k = sm((n - 0.42 - u * u * 0.4) * 4.4) * a; if (k > 0.004) { const q = h(c); cv.put(dx, dy, q[0], q[1], q[2], k); } });
  cloud(300, 90, '#8a6ab8', 0.5, 3, 300); cloud(470, 80, '#d88aa4', 0.6, 8, 340); cloud(600, 80, '#ffc09a', 0.6, 13, 380);
  // горы слоями
  const ridge = (base, amp, sc, sd, top, bot, snow) => { const H = new Float32Array(M + 2); for (let x = 0; x < H.length; x++) { let v = 0, a = 1, s = sc, q = 0; for (let o = 0; o < 5; o++) { v += a * (1 - Math.abs(A.noise(x / s + sd * 9, sd, sd + o) * 2 - 1)); q += a; a *= 0.48; s *= 0.5; } H[x] = base - amp * v / q; }
    const T = h(top), D = h(bot); cv.each([0, base - amp, M, M], (x, y, dx, dy) => { const e = H[Math.floor(x)]; const c0 = clamp(y - e + 0.5, 0, 1); if (c0 <= 0) return; const t = clamp((y - e) / (amp * 1.1), 0, 1); let c = mix(T, D, sm(t)); const n = A.fbm(x / 22, y / 34, 3, sd), g = A.fbm(x / 60, y / 60, 3, sd + 3), q = clamp(x - (y - e) * 0.42 + (g - 0.5) * 110, 20, M - 20), i = Math.floor(q), f = q - i, D2 = (j) => H[j + 18] - H[j - 18], sl = sm(0.5 + lerp(D2(i), D2(i + 1), f) / 34); if (snow) c = mix(c, h(snow), sm((amp * (0.1 + n * 0.34) - (y - e)) / 9) * lerp(0.9, 0.42, sl)); c = shade(c, lerp(1.08, 0.8, sl) + (n - 0.5) * 0.1); cv.put(dx, dy, c[0], c[1], c[2], c0); }); };
  const mist = (y, th, c, a, sd) => cv.each([0, y - th, M, y + th], (x, py, dx, dy) => { const u = (py - y) / th, n = A.fbm(x / 260, py / 70, 3, sd), k = a * Math.pow(1 - u * u, 1.4) * clamp(0.35 + n, 0, 1); const q = h(c); if (k > 0.004) cv.put(dx, dy, q[0], q[1], q[2], k); });
  ridge(790, 330, 300, 3, '#8a78b8', '#c890a8', '#f8e0e4'); mist(770, 90, '#f0b0a8', 0.6, 4);
  ridge(870, 290, 230, 7, '#574e94', '#94709e', '#cbb8e0'); mist(850, 80, '#c88cb0', 0.55, 9);
  // замок на скале
  const rock = blob([[330, 960, 1], [390, 872], [440, 850], [468, 806], [520, 790], [640, 776], [762, 790], [812, 806], [842, 850], [894, 874], [960, 960, 1]]);
  cv.paint(rock, (x, y) => { const n = A.fbm(x / 34, y / 60, 4, 6); return shade(mix(h('#4a3f78'), h('#221c46'), clamp((y - 780) / 170, 0, 1)), 0.7 + n * 0.6); });
  const wall0 = (x0, x1, y0, y1, o = {}) => { // башня или стена с зубцами
    const w = x1 - x0, cx = (x0 + x1) / 2, n = Math.max(3, Math.round(w / 17)), z = w / (n * 2 - 1); const t = [rrect(cx, (y0 + y1) / 2, w, y1 - y0, 0)]; const ov = o.over === undefined ? 5 : o.over; t.push(rrect(cx, y0 + 5, w + ov * 2, 15, 0)); const z2 = (w + ov * 2) / (n * 2 - 1); if (!o.roof) for (let i = 0; i < n; i++) t.push(rrect(x0 - ov + z2 * (i * 2 + 0.5), y0 - 6, z2, 14, 0)); void z;
    const s = union(...t); cv.paint(grow(s, 2), solid(h('#17122e'))); cv.paint(s, (x, y) => { const u = (x - x0) / w, bx = Math.floor(y / 11), br = A.hash2(Math.floor((x + (bx & 1) * 11) / 22), bx, 3), edge = (y % 11 < 1.3) ? 0.86 : 1; return shade(mix(h('#8a80b8'), h('#3c3468'), clamp(u * 0.95 + (y - y0) / 900, 0, 1)), (0.9 + br * 0.18) * edge); });
    if (o.roof) { const rf = poly([[x0 - 11, y0 + 2], [cx, y0 - o.roof], [x1 + 11, y0 + 2]]); cv.paint(grow(rf, 2), solid(h('#17122e'))); cv.paint(rf, (x, y) => shade(mix(h('#c8505a'), h('#5a1c44'), clamp((x - x0) / w, 0, 1)), (y % 13 < 2) ? 0.82 : 1)); cv.paint(capsule(cx, y0 - o.roof - 26, cx, y0 - o.roof + 2, 1.5), solid(h('#17122e'))); const fl = poly([[cx + 1, y0 - o.roof - 26], [cx + 25, y0 - o.roof - 19], [cx + 1, y0 - o.roof - 11]]); cv.paint(fl, solid(h('#ffc84a'))); }
  };
  const win = (x, y, w = 7, hh = 15) => { const s = union(rrect(x, y, w, hh, 1), circle(x, y - hh / 2, w / 2)); glow(cv, s, '#ffb84a', 22, 0.75, 'screen'); cv.paint(grow(s, 1.6), solid(h('#1a1230'))); cv.paint(s, grad('#fff4b8', '#ffb23e', y - hh, y + hh / 2)); };
  wall0(486, 542, 640, 806, { roof: 92 }); wall0(738, 794, 640, 806, { roof: 92 }); wall0(596, 684, 548, 790, { roof: 132 }); wall0(536, 604, 690, 800); wall0(676, 744, 690, 800);
  wall0(424, 480, 724, 860, { roof: 74 }); wall0(800, 856, 724, 860, { roof: 74 }); wall0(470, 810, 764, 866);
  const gate = union(rrect(640, 844, 54, 48, 0), circle(640, 820, 27)); glow(cv, gate, '#ffb04a', 34, 0.8, 'screen'); cv.paint(grow(gate, 5), solid(h('#17122e'))); cv.paint(gate, grad('#ffd88a', '#c8642a', 794, 866)); for (let i = -2; i <= 2; i++) cv.paint(both(gate, rrect(640 + i * 11, 830, 2.6, 90, 0)), solid(h('#2a1836'))); for (const y of [812, 828, 844]) cv.paint(both(gate, rrect(640, y, 60, 2.6, 0)), solid(h('#2a1836')));
  for (const [x, y] of [[640, 600], [622, 650], [658, 650], [640, 700], [514, 690], [514, 734], [766, 690], [766, 734], [570, 734], [710, 734], [452, 772], [828, 772], [528, 812], [752, 812]]) win(x, y);
  for (const x of [588, 692]) { const b = blob([[x - 14, 780, 1], [x + 14, 780, 1], [x + 14, 822, 1], [x, 812], [x - 14, 822, 1]]); cv.paint(grow(b, 1.6), solid(h('#17122e'))); cv.paint(b, grad('#e84a4a', '#8a1c3a', 780, 822)); cv.paint(at(A.starForm(7, 3.2), x, 797), solid(h('#ffd45a'))); }
  mist(900, 74, '#b07ab0', 0.62, 15);
  // ближние холмы и лес
  const hill = (base, amp, sc, sd, top, bot) => { const T = h(top), D = h(bot); const e = (x) => base - amp * A.fbm(x / sc, sd, 3, sd); cv.each([0, base - amp, M, M], (x, y, dx, dy) => { const c0 = clamp(y - e(x) + 0.5, 0, 1); if (c0 > 0) { const c = mix(T, D, sm((y - base + amp) / (amp * 2.2))); cv.put(dx, dy, c[0], c[1], c[2], c0); } }); return e; };
  const pine = (x, y, k, c, lit) => { const l = []; for (let i = 0; i < 4; i++) l.push(blob([[x, y - (92 - i * 19) * k, 1], [x + (13 + i * 7) * k, y - (52 - i * 17) * k, 1], [x + 5 * k, y - (57 - i * 17) * k], [x - 5 * k, y - (57 - i * 17) * k], [x - (13 + i * 7) * k, y - (52 - i * 17) * k, 1]], 2)); const s = union(rrect(x, y - 4 * k, 6 * k, 20 * k, 0), ...l); cv.paint(s, (px) => mix(h(lit), h(c), clamp((px - x) / (22 * k) + 0.62, 0, 1))); };
  const h1 = hill(1010, 110, 260, 4, '#3a2e66', '#1c1640'); for (let i = 0; i < 44; i++) { const x = i * 30 + A.hash2(i, 1, 51) * 24; if (Math.abs(x - 640) < 66) continue; pine(x, h1(x) + 8, 0.62 + A.hash2(i, 2, 51) * 0.36, '#241c4c', '#57467f'); }
  // дорога к воротам
  const road = blob([[628, 866, 1], [652, 866, 1], [664, 910], [640, 956], [676, 1010], [800, 1090, 1], [560, 1090, 1], [600, 1010], [612, 956], [634, 910]]); cv.paint(road, (x, y) => withAlpha(mix(h('#e8a878'), h('#4a3260'), clamp((y - 866) / 170, 0, 1)), clamp((1070 - y) / 120, 0, 0.75))());
  mist(1010, 56, '#7a5a9a', 0.42, 21);
  const h2 = hill(1120, 120, 330, 9, '#1e1840', '#0c0a20'); for (let i = 0; i < 30; i++) { const x = i * 45 + A.hash2(i, 1, 61) * 34, d = Math.abs(x - 640); if (d < 210) continue; pine(x, h2(x) + 10, 0.9 + A.hash2(i, 2, 61) * 0.6 + d / 1400, '#0f0c26', '#33295c'); }
  // костры у дороги
  for (const [x, y, k] of [[452, 1032, 0.5], [836, 1030, 0.5]]) { glow(cv, circle(x, y, 8), '#ff9a3a', 88, 0.6, 'screen'); A.flame(cv, x, y - 6, 0, k, { glow: 16 }); cv.paint(union(capsule(x - 15, y + 7, x + 15, y + 3, 3), capsule(x - 15, y + 3, x + 15, y + 7, 3)), solid(h('#140c1c'))); }
  for (let i = 0; i < 44; i++) { const x = r() * M, y = 820 + r() * 300, s = 0.8 + r() * 1.6; glow(cv, circle(x, y, s * 0.5), '#ffd07a', s * 7, 0.6, 'screen'); cv.paint(circle(x, y, s * 0.7), withAlpha(h('#fff0c0'), 0.9)); }
  // нижняя треть уходит в темноту под кнопки
  cv.each([0, 0, M, M], (x, y, dx, dy) => { const d = h('#0b0920'), a = 0.94 * sm((y - 880) / 250), v = 0.5 * Math.pow(clamp((Math.hypot(x - 640, y - 560) - 560) / 420, 0, 1), 1.6), k = 1 - (1 - a) * (1 - v); if (k > 0.003) cv.put(dx, dy, d[0], d[1], d[2], k); });
}

module.exports = function register(make) {
  make('bg', 'table', N, N, table); make('bg', 'table_stone', N, N, stoneT); make('bg', 'table_ice', N, N, iceT); make('bg', 'table_lava', N, N, lavaT); make('bg', 'table_dark', N, N, darkT);
  make('bg', 'menu', 1280, 1280, menu);
};
