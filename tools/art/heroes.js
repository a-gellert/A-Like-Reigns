'use strict';
// Портреты 256×256: фон-сцена, фигура на отдельном слое, цветной контровой свет по силуэту.
// Каждый герой описан строкой в LIST: голова, одежда, головной убор, волосы, оружие, цвета.
const A = require('./kit');
const { solid, hex, rrect, circle, ellipse, capsule, poly, mix, shade, tint, withAlpha, clamp, softPaint, at, blob, stroke, curve, union, smooth, both, minus, grow, bevel, glow, grad, grad3, radial, Canvas } = A;
const PI = Math.PI, INK = '#190e16', CX = 128;
const mx = (s) => ({ bbox: [256 - s.bbox[2], s.bbox[1], 256 - s.bbox[0], s.bbox[3]], d: (x, y) => s.d(256 - x, y) });
const B = (cv, s, color, o = {}) => bevel(cv, s, { color, w: 10, h: 1.1, line: 3.2, lineC: INK, spec: 0.3, gloss: 14, ...o });
const two = (f) => { f(s => s, 1); f(mx, -1); };
// тон внутри формы base: мягкое пятно, не выходящее за её контур
function tone(cv, base, s, color, blur, a, mode) {
  const c = A.col(color), b = s.bbox;
  cv.each([Math.max(b[0] - blur, base.bbox[0]), Math.max(b[1] - blur, base.bbox[1]), Math.min(b[2] + blur, base.bbox[2]), Math.min(b[3] + blur, base.bbox[3])], (x, y, dx, dy) => {
    const cov = clamp(0.5 - base.d(x, y) * cv.s, 0, 1); if (cov <= 0) return;
    const t = clamp((s.d(x, y) + blur) / (2 * blur), 0, 1), k = a * cov * (1 - t * t * (3 - 2 * t));
    if (k > 0.003) cv.put(dx, dy, c[0], c[1], c[2], k, mode);
  });
}
const METAL = (c, y0, y1) => (x, y) => { const t = clamp((y - y0) / (y1 - y0), 0, 1), k = A.col(c), n = A.noise(x * 0.05, y * 0.4, 6) * 0.1 - 0.05; const v = t < 0.45 ? tint(k, 0.32 * (1 - t / 0.45)) : shade(k, 1 - 0.5 * (t - 0.45) / 0.55); return n > 0 ? tint(v, n) : shade(v, 1 + n * 2); };
const CLOTH = (c, y0, y1) => (x, y) => { const k = A.col(c), n = A.fbm(x * 0.06, y * 0.02, 3, 12); return shade(tint(k, 0.16 * (1 - clamp((y - y0) / (y1 - y0), 0, 1))), 0.72 + n * 0.5); };
const HAIR = (c, cx, cy) => (x, y) => { const k = A.col(c), a = Math.atan2(y - cy, x - cx), r = Math.hypot(x - cx, y - cy), n = A.noise(a * 13 + 40, r * 0.018, 3) * 0.65 + A.noise(a * 29 + 90, r * 0.03, 8) * 0.35; return n > 0.5 ? tint(k, (n - 0.5) * 0.75) : shade(k, 0.45 + n * 1.1); };
const GOLD = (y0, y1) => grad3('#fff0b0', '#eeb23e', '#96590f', y0, y1);

// ---------------------------------------------------------------- фон
function backdrop(cv, c) {
  const a = hex(c.bg[0]), b = hex(c.bg[1]), rim = hex(c.rim);
  cv.fill((x, y) => { const r = Math.hypot(x - 128, (y - 100) * 0.92) / 172, n = A.fbm(x / 62, y / 62, 4, c.seed); return shade(mix(a, b, clamp(Math.pow(r, 1.15), 0, 1)), 0.74 + n * 0.52); });
  A.rays(cv, 128, 104, 15, tint(a, 0.4), 0.34, { r: 215, sharp: 2, fall: 0.8, seed: c.seed, rot: c.seed * 0.07 });
  glow(cv, circle(128, 108, 44), tint(a, 0.35), 84, 0.6);
  glow(cv, circle(186, 92, 14), rim, 92, 0.45, 'screen');
  const r = A.rng(c.seed + 5), fx = c.air;
  for (let i = 0; i < 26; i++) {
    const x = r() * 256, y = r() * 256, s = 0.8 + r() * 2.4, q = 0.35 + r() * 0.65;
    if (fx === 'snow') cv.paint(circle(x, y, s), withAlpha([0.92, 0.97, 1], q));
    else if (fx === 'ember') { glow(cv, circle(x, y, s * 0.4), '#ff8a2a', s * 4, q); cv.paint(circle(x, y, s * 0.6), withAlpha(hex('#ffe0a0'), q)); }
    else if (fx === 'spore') { glow(cv, circle(x, y, s), '#b0ff6a', s * 3, q * 0.5); }
    else if (fx === 'star') { if (i % 2) A.sparkle(cv, x, y, s * 3, tint(rim, 0.6), q * 0.8); }
    else if (i % 3 === 0) glow(cv, circle(x, y, s * 2), tint(a, 0.6), s * 3, q * 0.25);
  }
}

// ---------------------------------------------------------------- одежда
const TORSO = blob([[-10, 262, 1], [4, 224], [40, 200], [88, 188], [128, 192], [168, 188], [216, 200], [252, 224], [266, 262, 1]]);
function neck(cv, c, w = 20) {
  const n = blob([[128 - w, 146, 1], [128 + w, 146, 1], [128 + w + 2, 186], [128 + w + 18, 206, 1], [128 - w - 18, 206, 1], [128 - w - 2, 186]]);
  B(cv, n, shade(hex(c.skin), 0.8), { w: 12 });
  tone(cv, n, ellipse(134, 160, 34, 18), c.skinS, 12, 0.85);
}
function plate(cv, c) {
  const m = c.metal || '#a8b4c6', tr = c.trim || '#e8b040';
  B(cv, TORSO, METAL(shade(hex(m), 0.8), 186, 256), { w: 14 });
  tone(cv, TORSO, capsule(128, 200, 128, 256, 3), '#000000', 7, 0.35); tone(cv, TORSO, capsule(124, 206, 124, 256, 1), '#ffffff', 3, 0.5);
  // горжет
  const g = blob([[84, 178, 1], [104, 190], [128, 194], [152, 190], [172, 178, 1], [180, 198], [156, 214], [128, 219], [100, 214], [76, 198]]);
  B(cv, g, METAL(m, 176, 220), { w: 8, spec: 0.6 });
  B(cv, curve([84, 179], [104, 192], [152, 192], [172, 179], 3.4), GOLD(176, 196), { w: 3.4, line: 1.6, spec: 0.7 });
  two((f) => {
    for (const i of [1, 0]) {
      const s = f(blob([[-14, 262, 1], [-10, 214 + i * 15], [14, 190 + i * 14], [52, 184 + i * 14], [82, 200 + i * 12], [90, 226 + i * 10], [88, 262, 1]]));
      B(cv, s, METAL(m, 184 + i * 14, 256), { w: 13, spec: 0.7, metal: 0.05 });
      const e = f(curve([90, 228 + i * 10], [84, 202 + i * 12], [66, 188 + i * 13], [48, 186 + i * 13.5], 3.2)); B(cv, e, GOLD(184, 232), { w: 3.2, line: 1.6, spec: 0.7 });
      void tr;
    }
    B(cv, f(circle(38, 220, 7)), GOLD(212, 228), { w: 6, line: 2, spec: 0.8 });
    for (const [x, y] of [[62, 206], [76, 224]]) B(cv, f(circle(x, y, 2.6)), '#fff0c0', { w: 2.5, line: 1.2 });
  });
  emblem(cv, c);
}
function leather(cv, c) {
  B(cv, TORSO, CLOTH(c.cloth, 188, 256), { w: 14 });
  const v = poly([[100, 186], [128, 236], [156, 186]]); B(cv, v, CLOTH(c.shirt || '#d8c8a8', 186, 236), { w: 5, line: 2.4 });
  two((f) => {
    B(cv, f(blob([[88, 180, 1], [106, 186], [130, 240, 1], [116, 236], [92, 206]])), CLOTH(tint(hex(c.cloth), 0.12), 180, 240), { w: 6, line: 2.4 });
    const s = f(blob([[-12, 262, 1], [-8, 220], [18, 196], [54, 194], [78, 210], [84, 234], [70, 246], [40, 240], [18, 262, 1]]));
    B(cv, s, CLOTH(c.pad || '#7a4c2a', 194, 250), { w: 9, spec: 0.35 });
    const st = [[10, 214], [24, 204], [42, 202], [58, 206], [70, 216], [75, 230]]; for (let i = 0; i < st.length - 1; i++) { const [a, b] = [st[i], st[i + 1]]; cv.paint(f(capsule(a[0], a[1], a[0] + (b[0] - a[0]) * 0.55, a[1] + (b[1] - a[1]) * 0.55, 1.1)), withAlpha(hex('#f0d8a0'), 0.75)); }
    B(cv, f(circle(44, 224, 5)), GOLD(218, 230), { w: 5, line: 1.8, spec: 0.8 });
  });
  const st = stroke([[62, 196, 8], [204, 268, 8]]); B(cv, st, CLOTH('#6a3e20', 190, 260), { w: 5, line: 2.6 });
  const bk = at(minus(rrect(0, 0, 25, 25, 5), rrect(0, 0, 13, 13, 2)), 128, 229, 27); B(cv, bk, GOLD(216, 244), { w: 4, line: 2.2, spec: 0.8 });
}
function robe(cv, c) {
  B(cv, TORSO, CLOTH(c.cloth, 188, 256), { w: 16 });
  for (const [x1, x2, y] of [[44, 22, 206], [70, 60, 202], [98, 100, 214]]) two((f) => { tone(cv, TORSO, f(curve([x1, y], [x1 - 4, y + 18], [x2, 240], [x2 - 4, 262], t => 1 + t * 3)), shade(hex(c.cloth), 0.3), 5, 0.7); tone(cv, TORSO, f(curve([x1 + 8, y], [x1 + 4, y + 18], [x2 + 9, 240], [x2 + 5, 262], 1.4)), tint(hex(c.cloth), 0.5), 3, 0.4); });
  // ворот с каймой
  two((f) => {
    const s = f(blob([[76, 174, 1], [98, 186], [130, 250, 1], [112, 246], [84, 216], [62, 192]]));
    B(cv, s, CLOTH(c.collar || tint(hex(c.cloth), 0.2), 174, 250), { w: 8 });
    B(cv, f(curve([64, 193], [84, 216], [104, 238], [120, 250], 2.8)), GOLD(190, 250), { w: 2.8, line: 1.4, spec: 0.7 });
  });
  B(cv, circle(128, 238, 13), GOLD(224, 252), { w: 5, spec: 0.8 }); B(cv, circle(128, 238, 8), c.gem || '#ff5a3a', { w: 8, line: 1.6, spec: 1, rim: '#ffffff', rimA: 0.35 });
  if (c.stars) for (const [x, y] of [[36, 232], [58, 246], [212, 226], [196, 246], [30, 250]]) cv.paint(A.spark4(x, y, 7, 0.3), solid(hex('#ffe08a')));
}
function bare(cv, c) {
  B(cv, TORSO, (x, y) => mix(tint(hex(c.skin), 0.05), hex(c.skinS), clamp((y - 196) / 90, 0, 1)), { w: 20 });
  two((f) => { tone(cv, TORSO, f(ellipse(86, 250, 38, 14)), tint(hex(c.skin), 0.35), 16, 0.5); tone(cv, TORSO, f(curve([128, 238], [100, 232], [80, 214], [66, 206], 2)), c.skinS, 5, 0.8); tone(cv, TORSO, f(curve([36, 212], [48, 226], [48, 246], [42, 262], 2.4)), c.skinS, 6, 0.8); });
  tone(cv, TORSO, capsule(128, 214, 128, 262, 1.6), c.skinS, 5, 0.85);
  if (c.straps !== false) {
    two((f) => { const s = f(stroke([[50, 192, 8.5], [138, 264, 8.5]])); B(cv, s, CLOTH('#6a3e20', 190, 260), { w: 5, line: 2.8 }); for (const t of [0.18, 0.42, 0.66]) B(cv, f(circle(50 + 88 * t, 192 + 72 * t, 3.2)), GOLD(190, 260), { w: 3, line: 1.3 }); });
    B(cv, circle(128, 250, 15), METAL('#a8b0c0', 236, 262), { w: 6, spec: 0.7 }); 
  }
}
function fur(cv, color, y = 0) { // меховой ворот: ряды прядей, верхний ряд ложится на нижний
  const k = hex(color);
  for (const [row, n, len, dy] of [[0, 15, 40, 12], [1, 14, 36, 0], [2, 13, 30, -11]]) for (let j = 0; j < n; j++) {
    const i = j % 2 ? (n - 1 - (j >> 1)) : j >> 1, t = (i + 0.5) / n, x = 6 + t * 244, base = 200 - Math.sin(t * PI) * 24 + y + dy, o = A.hash2(i, row, 6) - 0.5;
    const l = at(blob([[-10, -9], [10, -9], [12, 4], [5, len * 0.62], [1 + o * 5, len * (0.86 + o * 0.3), 1], [-6, len * 0.58], [-12, 4]]), x, base, (0.5 - t) * 58 + o * 22);
    B(cv, l, (px, py) => shade(tint(k, 0.1), 0.66 + 0.1 * row + A.noise(px * 0.28, py * 0.09, 4) * 0.34 - clamp((py - base - 8) / 60, 0, 0.3)), { w: 8, h: 0.9, line: 1.7, spec: 0.1 });
  }
}
function emblem(cv, c) {
  const e = c.emblem; if (!e) return;
  if (e === 'star') B(cv, at(A.starForm(16, 7.4), 128, 240), GOLD(224, 252), { w: 6, line: 2.4, spec: 0.8 });
  if (e === 'gem') A.crystal(cv, 128, 240, 19, 28, c.gem || c.rim, { line: 2.4, glow: 9 });
  if (e === 'skull') { const { skullMark } = require('./frames'); skullMark(cv, 128, 240, 0.62); }
  if (e === 'cross') B(cv, union(rrect(128, 240, 8, 32, 1), rrect(128, 235, 25, 8, 1)), GOLD(222, 254), { w: 3.4, line: 2.2 });
}
const BODY = { plate, leather, robe, bare };

// ---------------------------------------------------------------- глаза, брови
function eye(cv, x, y, s, c, o = {}) {
  const k = o.k || 1, w = (o.w || 13) * k, h = (o.h || 8) * k, st = c.stern ? 2.4 : 0;
  const P = (q) => blob(q.map(p => [x + s * p[0], y + p[1], p[2] || 0]));
  const e = P([[-w, 1.5 + st, 1], [-w * 0.45, -h * 0.75 + st], [w * 0.35, -h - st * 0.2], [w, -1 - st * 0.4, 1], [w * 0.5, h * 0.72], [-w * 0.4, h * 0.85]]);
  if (c.glowEye) {
    cv.paint(grow(e, 2.2), solid(hex('#12080c'))); glow(cv, e, c.glowEye, 14, 0.85); cv.paint(e, radial(x, y, w, '#ffffff', c.glowEye, 0.8)); return e;
  }
  cv.paint(grow(e, 1.7), solid(hex('#2a1418')));
  cv.paint(e, grad('#c8ccdc', '#ffffff', y - h, y + 2));
  const ic = hex(c.eyes), iy = y - 0.4 + st * 0.3, ir = h * 0.92, ix = x + s * 0.4;
  const iris = both(e, circle(ix, iy, ir)); cv.paint(iris, solid(shade(ic, 0.35))); cv.paint(both(e, circle(ix, iy, ir - 1.3)), grad(shade(ic, 0.7), tint(ic, 0.45), iy - ir, iy + ir));
  if (c.slit) cv.paint(both(e, ellipse(ix, iy, 1.9 * k, ir)), solid(hex('#0c0608'))); else cv.paint(both(e, circle(ix, iy, ir * 0.48)), solid(hex('#0c0608')));
  cv.paint(circle(ix - 2.6 * k, iy - 2.8 * k, 2.2 * k), solid([1, 1, 1, 1])); cv.paint(circle(ix + 2.6 * k, iy + 2.6 * k, 1 * k), withAlpha([1, 1, 1], 0.7));
  // тень века и ресницы
  cv.each(e.bbox, (px, py, dx, dy) => { const cov = clamp(0.5 - e.d(px, py), 0, 1); if (cov > 0) { const a = 0.45 * clamp(1 - (py - (y - h)) / (h * 0.9), 0, 1); if (a > 0) cv.put(dx, dy, 0.1, 0.03, 0.08, a * cov); } });
  cv.paint(P([[-w - 1, 2 + st, 1], [-w * 0.45, -h * 0.75 - 1 + st], [w * 0.35, -h - 1.4 - st * 0.2], [w + (c.fem ? 5 : 1.5), -2.5 - st * 0.4 - (c.fem ? 3 : 0), 1], [w * 0.35, -h + 1.8 + (c.fem ? 0.8 : 0)], [-w * 0.4, -h * 0.75 + 2 + st]]), solid(hex('#1c0c12')));
  return e;
}
function brow(cv, s, c, y, o = {}) {
  const st = c.stern ? 1 : c.kind ? -0.95 : -0.45, w = c.fem ? 2.5 : 4.1, col = c.browC || shade(hex(c.hair || '#3a2a20'), 0.62);
  const b = curve([CX + s * 8, y + 3 + st * 6], [CX + s * 17, y - 2 + st * 1.6], [CX + s * 27, y - 5 - st * 1.5], [CX + s * 38, y + 2 - st * 2], t => w * (1 - Math.pow(t, 1.8)) + 0.6, 10);
  cv.paint(grow(b, 0.6), solid(hex(INK))); bevel(cv, b, { color: col, w: 3, h: 1, spec: 0.1 }); void o;
}
const mouthLine = (cv, c, y, w, sm) => {
  cv.paint(curve([CX - w, y - sm], [CX - w * 0.4, y + sm * 0.9], [CX + w * 0.4, y + sm * 0.9], [CX + w, y - sm * 1.25], t => 0.5 + 1.7 * Math.sin(t * PI), 10), solid(hex('#4a1a1e')));
};

// ---------------------------------------------------------------- головы
const HEAD_M = blob([[128, 48], [158, 54], [174, 80], [174, 110], [169, 136], [152, 160], [128, 170], [104, 160], [87, 136], [82, 110], [82, 80], [98, 54]]);
const HEAD_F = blob([[128, 48], [156, 54], [171, 80], [171, 108], [163, 134], [145, 157], [128, 168], [111, 157], [93, 134], [85, 108], [85, 80], [100, 54]]);
const SKIN = (c, y0 = 50, y1 = 170) => (x, y) => { const t = clamp((y - y0) / (y1 - y0), 0, 1); const k = hex(c.skin), w = c.head && c.head !== 'human' ? tint(k, 0.14) : mix(tint(k, 0.1), hex(c.warm || '#ffd9a8'), 0.3); return mix(w, mix(k, hex(c.skinS), 0.34), t); };
function faceBase(cv, c, H, ears = true) {
  if (ears) two((f) => { const e = f(blob([[88, 100], [78, 94], [71, 103], [75, 122], [86, 128]])); B(cv, e, SKIN(c), { w: 7 }); tone(cv, e, f(ellipse(80, 111, 4, 8)), c.skinS, 4, 0.9); });
  B(cv, H, SKIN(c), { w: 30, h: 0.55, spec: 0.1, line: 3.6, amb: 0.52, dif: 0.68 });
  const D = c.skinS;
  tone(cv, H, blob([[176, 60], [178, 170], [140, 176], [152, 150], [160, 110], [158, 76]]), D, 13, 0.6); // теневая сторона
  tone(cv, H, ellipse(128, 171, 38, 12), D, 10, 0.7);
  two((f) => tone(cv, H, f(ellipse(107, 109, 18, 11)), D, 9, 0.5));
  tone(cv, H, blob([[131, 104], [143, 138], [134, 144], [128, 138]]), D, 5, 0.55); // тень носа
  tone(cv, H, ellipse(106, 74, 22, 14), '#fff0d4', 16, 0.26);
  tone(cv, H, ellipse(103, 132, 11, 8), '#fff0d4', 9, 0.2);
}
function nose(cv, c, H, y = 137, k = 1) {
  tone(cv, H, capsule(126, 106, 126, y - 6, 2.4), tint(hex(c.skin), 0.75), 4, 0.6);
  tone(cv, H, ellipse(126, y - 3, 7 * k, 6 * k), tint(hex(c.skin), 0.7), 4.5, 0.6);
  tone(cv, H, ellipse(129, y + 5, 12 * k, 3.4), c.skinS, 3.4, 0.95);
  cv.paint(curve([CX - 9 * k, y + 1], [CX - 7 * k, y + 5], [CX + 7 * k, y + 5], [CX + 10 * k, y], t => 0.5 + 1.2 * Math.abs(Math.cos(t * PI)), 9), solid(shade(hex(c.skinS), 0.42)));
}
function peak(cv, color, spikesUp) { // «вдовий мыс» и гребень для демонов
  const s = blob([[82, 92, 1], [86, 62], [106, 46], [128, 40], [150, 46], [170, 62], [174, 92, 1], [160, 76], [142, 76], [128, 98, 1], [114, 76], [96, 76]]);
  if (spikesUp) for (const [x, h, q] of [[104, 30, -14], [152, 30, 14], [116, 42, -7], [140, 42, 7], [128, 54, 0]]) B(cv, at(poly([[-8, 6], [0, -h], [8, 6]]), x, 50, q), color, { w: 6, line: 2.6 });
  B(cv, s, HAIR(color, 128, 110), { w: 9, h: 0.9, spec: 0.3 });
}
function human(cv, c) {
  const H = c.fem ? HEAD_F : HEAD_M; faceBase(cv, c, H, !c.noEars);
  if (c.blush !== 0) two((f) => tone(cv, H, f(ellipse(100, 134, 10, 6.5)), c.blushC || '#f0583e', 8, c.fem ? 0.42 : 0.26));
  if (c.under) two((f) => tone(cv, H, f(ellipse(108, 121, 13, 4)), c.under, 4, 0.75));
  if (c.shadow) two((f) => tone(cv, H, f(ellipse(108, 106, 17, 9)), c.shadow, 6, 0.85));
  two((f, s) => eye(cv, CX - s * 20.5, 113, -s, c, c.fem ? { w: 13.5, h: 9.2 } : { w: 13, h: 7.6 }));
  two((f, s) => brow(cv, -s, c, c.fem ? 96 : 97));
  nose(cv, c, H, 138, c.fem ? 0.75 : 1.05);
  if (!c.mask) {
    const y = 152;
    if (c.fem) {
      const u = blob([[113, y, 1], [122, y - 5], [128, y - 3], [134, y - 5], [143, y - 0.6, 1], [134, y + 1.5], [122, y + 1.5]]), l = blob([[114, y + 0.6, 1], [128, y + 2.4], [142, y, 1], [135, y + 7], [121, y + 7]]);
      const q = c.lips || '#c8424a'; cv.paint(u, solid(shade(hex(q), 0.75))); cv.paint(l, solid(hex(q))); tone(cv, l, ellipse(125, y + 4, 5, 1.6), '#ffffff', 2.4, 0.55); mouthLine(cv, c, y + 0.6, 15, c.stern ? 0.2 : 1.8);
    } else { mouthLine(cv, c, y, 15.5, c.stern ? -1.6 : c.smile || 1.8); tone(cv, H, ellipse(127, y + 7.5, 9, 2.4), tint(hex(c.skin), 0.6), 3, 0.45); tone(cv, H, ellipse(128, y + 12, 9, 2), c.skinS, 3, 0.7); }
  }
  if (c.scar) { const s = stroke([[100, 88, 0.6], [104, 104, 1.8], [103, 126, 1.6], [98, 138, 0.5]]); cv.paint(grow(s, 1), withAlpha(hex(c.skinS), 0.9)); cv.paint(s, solid(hex('#ffd8c8'))); }
  if (c.paint) two((f, s) => { if (c.paint2 || s > 0) for (const i of [0, 1]) tone(cv, H, f(stroke([[92 + i * 2, 126 + i * 9, 2.8], [112, 131 + i * 8, 2]])), c.paint, 1.4, 0.9); });
  if (c.wrinkles) two((f) => { for (const q of [[[112, 142], [104, 148], [103, 156], [106, 162]], [[94, 121], [98, 126], [106, 127], [114, 125]], [[110, 78], [116, 75], [122, 75], [127, 77]]]) tone(cv, H, f(curve(...q, 0.9)), c.skinS, 2.2, 0.95); });
  return H;
}
function teeth(cv, xs, y, h, w, up, col = '#fff6dc') { for (const [x, k] of xs) { const t = poly([[x - w, y], [x + w, y], [x, y + (up ? -h : h) * k]]); cv.paint(grow(t, 1), solid(hex('#2a1010'))); cv.paint(t, grad(col, '#d8b880', y - h, y + h)); } }
function goblin(cv, c) {
  const H = blob([[128, 56], [164, 62], [186, 88], [182, 116], [166, 142], [148, 162], [128, 168], [108, 162], [90, 142], [74, 116], [70, 88], [92, 62]]);
  two((f) => { const e = f(blob([[82, 92], [54, 78], [8, 62, 1], [26, 92], [44, 116], [84, 126]])); B(cv, e, SKIN(c), { w: 9 }); tone(cv, e, f(blob([[78, 100], [50, 88], [24, 74], [38, 98], [54, 110], [78, 116]])), mix(hex(c.skinS), hex('#8a2a3a'), 0.4), 5, 0.75); if (c.ring) { B(cv, f(minus(circle(38, 108, 8), circle(38, 108, 4.4))), GOLD(100, 116), { w: 2.4, line: 1.8, spec: 0.8 }); } });
  B(cv, H, SKIN(c, 56, 168), { w: 30, h: 0.7, spec: 0.14, line: 3.6 });
  tone(cv, H, blob([[188, 70], [184, 160], [140, 174], [156, 146], [172, 112], [168, 80]]), c.skinS, 13, 0.75); tone(cv, H, ellipse(104, 80, 24, 13), '#ffffff', 15, 0.22);
  two((f) => tone(cv, H, f(ellipse(102, 106, 22, 14)), c.skinS, 9, 0.8));
  two((f, s) => eye(cv, CX - s * 25, 107, -s, { ...c, stern: true }, { w: 16, h: 10.5 }));
  two((f) => { const b = f(blob([[78, 92, 1], [92, 84], [112, 92], [122, 104, 1], [108, 101], [92, 95]])); B(cv, b, shade(hex(c.skin), 0.82), { w: 5, line: 2.4 }); });
  // пасть
  const m = blob([[92, 137, 1], [110, 142], [128, 143], [146, 142], [166, 134, 1], [154, 154], [128, 162], [102, 154]]); cv.paint(grow(m, 2.4), solid(hex(INK))); cv.paint(m, grad('#5a0f1c', '#a83a40', 138, 162));
  teeth(cv, [[102, 0.8], [112, 1.1], [123, 0.9], [134, 1.1], [145, 0.9], [155, 0.8]], 141, 10, 4.6, false); teeth(cv, [[110, 0.9], [128, 0.7], [147, 0.9]], 157, 10, 4.4, true);
  // нос
  const n = blob([[121, 102], [135, 102], [141, 122], [148, 132], [137, 140], [128, 137], [119, 140], [108, 132], [115, 122]]); B(cv, n, tint(hex(c.skin), 0.05), { w: 12, h: 0.9, line: 2.4 }); for (const x of [119, 137]) cv.paint(ellipse(x, 134, 3.2, 2), solid(hex('#2a1410'))); tone(cv, n, ellipse(124, 118, 4, 8), '#ffffff', 5, 0.4);
  if (c.wart) for (const [x, y] of [[158, 126], [94, 128], [146, 74]]) B(cv, circle(x, y, 3.4), tint(hex(c.skin), 0.15), { w: 3.4, line: 1.2 });
  return H;
}
function orc(cv, c) {
  const H = blob([[128, 50], [160, 56], [176, 80], [176, 104], [184, 130], [176, 156], [152, 172], [128, 175], [104, 172], [80, 156], [72, 130], [80, 104], [80, 80], [96, 56]]);
  two((f) => B(cv, f(blob([[84, 96], [62, 82, 1], [58, 104], [70, 122], [86, 122]])), SKIN(c), { w: 7 }));
  B(cv, H, SKIN(c, 50, 175), { w: 30, h: 0.72, spec: 0.14, line: 3.6 });
  tone(cv, H, blob([[180, 60], [190, 160], [140, 182], [160, 150], [166, 110], [162, 76]]), c.skinS, 13, 0.8); tone(cv, H, ellipse(106, 72, 22, 12), '#ffffff', 15, 0.22);
  two((f) => tone(cv, H, f(ellipse(105, 108, 19, 11)), shade(hex(c.skinS), 0.7), 7, 0.9));
  two((f, s) => eye(cv, CX - s * 22, 110, -s, { ...c, stern: true }, { w: 11.5, h: 6.6 }));
  const br = blob([[84, 100, 1], [94, 88], [114, 92], [128, 99], [142, 92], [162, 88], [172, 100, 1], [152, 101], [128, 110], [104, 101]]); B(cv, br, tint(hex(c.skin), 0.02), { w: 9, line: 2.4 });
  const n = blob([[121, 106], [135, 106], [142, 124], [146, 134], [128, 139], [110, 134], [114, 124]]); B(cv, n, tint(hex(c.skin), 0.04), { w: 10, line: 2.2 }); for (const x of [119, 137]) cv.paint(ellipse(x, 131, 4, 2.8), solid(hex('#20120e')));
  const m = blob([[94, 153, 1], [112, 149], [128, 148], [144, 149], [162, 153, 1], [146, 160], [128, 161], [110, 160]]); cv.paint(grow(m, 2), solid(hex(INK))); cv.paint(m, solid(hex('#4a1018')));
  for (const x of [118, 128, 138]) { cv.paint(rrect(x, 154, 8, 7, 2), solid(hex('#e8d8b0'))); }
  two((f) => { const t = f(blob([[96, 158], [112, 158], [109, 144], [100, 126, 1], [94, 144]])); B(cv, t, grad('#fffbe8', '#d8b478', 126, 158), { w: 6, line: 2.6, spec: 0.4 }); });
  if (c.scar) { const s = stroke([[146, 72, 0.6], [150, 92, 2], [146, 122, 1.8], [150, 134, 0.6]]); cv.paint(grow(s, 1), solid(hex(c.skinS))); cv.paint(s, solid(tint(hex(c.skin), 0.5))); }
  return H;
}
function skull(cv, c) {
  const H = blob([[128, 46], [162, 54], [180, 82], [178, 112], [166, 126], [160, 142], [154, 164], [128, 172], [102, 164], [96, 142], [90, 126], [78, 112], [76, 82], [94, 54]]);
  B(cv, H, grad3('#fff8e8', c.skin, c.skinS, 46, 172), { w: 28, h: 0.8, line: 3.6, spec: 0.15 });
  tone(cv, H, blob([[182, 66], [182, 160], [146, 176], [158, 142], [170, 108], [168, 78]]), c.skinS, 12, 0.8); two((f) => tone(cv, H, f(ellipse(95, 134, 6, 12)), c.skinS, 6, 0.9));
  two((f) => { const e = f(blob([[88, 104], [98, 92], [114, 96], [121, 110], [114, 123], [98, 124], [89, 116]])); cv.paint(grow(e, 1.6), solid(shade(hex(c.skinS), 0.6))); cv.paint(e, solid(hex('#150a14'))); const o = f(circle(106, 109, 5)); glow(cv, o, c.glowEye || '#5ad8ff', 17, 0.95); cv.paint(o, solid(hex('#ffffff'))); });
  two((f) => tone(cv, H, f(curve([84, 96], [96, 86], [110, 88], [122, 98], 2)), '#ffffff', 4, 0.6));
  const n = blob([[128, 118, 1], [136, 134], [128, 131], [120, 134]]); cv.paint(n, solid(hex('#1c0e14')));
  const j = blob([[100, 147, 1], [128, 144], [156, 147, 1], [150, 164], [128, 168], [106, 164]]); cv.paint(j, solid(hex('#2a161a')));
  for (let i = 0; i < 6; i++) for (const r of [0, 1]) { const x = 107.5 + i * 8.2; const t = rrect(x, 151.4 + r * 9, 6.9, 8, 2); cv.paint(t, grad('#fffdf0', '#cbb48e', 148 + r * 9, 156 + r * 9)); }
  for (const q of [[[146, 54, 1], [142, 66, 1.6], [148, 76, 1.2], [144, 84, 0.4]], [[96, 70, 0.4], [104, 74, 1.4], [108, 84, 0.4]]]) cv.paint(stroke(q), solid(hex('#4a3638')));
  return H;
}
function stone(cv, c) { // голем: гранёная глыба
  const H = poly([[92, 50], [160, 46], [182, 76], [184, 128], [166, 168], [92, 170], [72, 130], [74, 78]]), k = hex(c.skin);
  B(cv, H, k, { w: 12, h: 1 });
  const F = [[[92, 50], [160, 46], [150, 74], [104, 76]], [[74, 78], [92, 50], [104, 76], [90, 98]], [[160, 46], [182, 76], [166, 98], [150, 74]], [[72, 130], [74, 78], [90, 98], [94, 134]], [[182, 76], [184, 128], [162, 134], [166, 98]], [[104, 76], [150, 74], [166, 98], [128, 104], [90, 98]], [[92, 170], [72, 130], [94, 134], [108, 152]], [[184, 128], [166, 168], [150, 152], [162, 134]], [[108, 152], [150, 152], [166, 168], [92, 170]]], V = [1.5, 1.32, 0.96, 1.12, 0.66, 1.2, 0.8, 0.54, 0.7];
  F.forEach((q, i) => { const p = grow(poly(q), -0.8); cv.paint(p, (x, y) => { const n = A.fbm(x * 0.07, y * 0.07, 3, 4) * 0.34 - 0.17, v = V[i] + n; return v > 1 ? tint(k, v - 1) : shade(k, v); }); });
  const br = poly([[84, 96], [104, 84], [128, 96], [152, 82], [174, 94], [166, 108], [128, 113], [90, 110]]); B(cv, br, tint(k, 0.12), { w: 8, line: 2.6 });
  two((f) => { const e = f(poly([[94, 113], [120, 117], [116, 126], [98, 124]])); cv.paint(grow(e, 2.6), solid(hex('#120c14'))); glow(cv, e, c.glowEye, 17, 1); cv.paint(e, radial(107, 119, 15, '#ffffff', c.glowEye)); });
  const m = poly([[100, 146], [156, 144], [152, 158], [104, 159]]); cv.paint(grow(m, 2), solid(hex('#120c14'))); cv.paint(m, solid(shade(hex(c.glowEye), c.lava ? 0.85 : 0.35))); for (const x of [112, 122, 132, 142]) cv.paint(capsule(x, 143, x, 160, 1.6), solid(hex('#120c14')));
  const cr = union(stroke([[150, 48, 2.2], [142, 62, 2.6], [150, 72, 2], [144, 82, 0.6]]), stroke([[76, 104, 0.6], [86, 114, 2.4], [82, 128, 2.6], [92, 140, 2], [90, 158, 0.6]]), stroke([[182, 112, 2], [172, 122, 2.2], [174, 138, 1.6], [164, 148, 0.5]]));
  if (c.lava) { glow(cv, cr, '#ff6a1a', 11, 0.9); cv.paint(grow(cr, 1), solid(hex('#ff8a1e'))); cv.paint(grow(cr, -0.7), solid(hex('#fff0a0'))); }
  else { cv.paint(grow(cr, 0.4), solid(hex('#18141e'))); if (c.runes) { const r = union(capsule(116, 60, 128, 54, 1.6), capsule(128, 54, 140, 60, 1.6), capsule(128, 54, 128, 70, 1.6)); glow(cv, r, c.glowEye, 10, 0.9); cv.paint(r, solid(hex('#ffffff'))); } }
  if (c.moss) for (const [x, y, r] of [[98, 52, 9], [110, 49, 8], [86, 60, 7], [176, 74, 7]]) B(cv, circle(x, y, r), '#6a9a3a', { w: 7, line: 2, h: 0.9 });
  return H;
}
function devil(cv, c) {
  const H = blob([[128, 52], [158, 58], [174, 82], [176, 108], [164, 136], [146, 158], [128, 176, 1], [110, 158], [92, 136], [80, 108], [82, 82], [98, 58]]);
  two((f) => B(cv, f(blob([[86, 100], [58, 80], [34, 74, 1], [48, 100], [66, 120], [88, 124]])), SKIN(c), { w: 8 }));
  B(cv, H, SKIN(c, 52, 172), { w: 28, h: 0.75, spec: 0.2, line: 3.6 });
  tone(cv, H, blob([[180, 66], [180, 150], [136, 180], [154, 142], [166, 108], [164, 80]]), c.skinS, 12, 0.8); tone(cv, H, ellipse(106, 76, 20, 12), '#ffffff', 14, 0.25);
  two((f) => { tone(cv, H, f(ellipse(105, 110, 19, 11)), shade(hex(c.skinS), 0.55), 7, 0.95); tone(cv, H, f(curve([90, 124], [98, 136], [104, 144], [112, 150], 2.4)), c.skinS, 5, 0.8); });
  two((f, s) => eye(cv, CX - s * 21, 111, -s, { ...c, stern: true }, { w: 14, h: 7.6 }));
  two((f) => { const b = f(blob([[80, 94, 1], [96, 90], [112, 99], [125, 112, 1], [106, 106], [92, 102]])); B(cv, b, shade(hex(c.skin), 0.72), { w: 5, line: 2.2 }); });
  tone(cv, H, capsule(127, 110, 127, 130, 2), '#ffffff', 4, 0.4); cv.paint(blob([[120, 135, 1], [128, 131], [136, 135, 1], [128, 139]]), solid(hex('#2a0a0e')));
  const m = blob([[98, 142, 1], [114, 147], [128, 146], [142, 147], [160, 140, 1], [146, 157], [128, 161], [111, 157]]); cv.paint(grow(m, 2.2), solid(hex(INK))); cv.paint(m, grad('#4a0a10', '#d8542a', 142, 162));
  teeth(cv, [[107, 1.25], [118, 0.8], [128, 0.7], [138, 0.8], [150, 1.25]], 145, 10, 4.4, false); teeth(cv, [[114, 0.8], [128, 0.6], [142, 0.8]], 158, 9, 4, true);
  return H;
}
const HEADS = { human, goblin, orc, skull, stone, devil };

// ---------------------------------------------------------------- волосы и бороды
const H1 = {};
H1.short = (cv, c) => { const s = blob([[78, 112, 1], [74, 84], [82, 56], [104, 38], [132, 34], [160, 42], [178, 62], [182, 86], [178, 112, 1], [170, 92], [162, 78], [150, 84, 1], [146, 72], [130, 84, 1], [124, 74], [106, 90, 1], [102, 80], [90, 92], [84, 100]]); B(cv, s, HAIR(c.hair, 128, 20), { w: 12, h: 0.9, spec: 0.35 }); };
H1.swept = (cv, c) => { const s = blob([[80, 114, 1], [72, 88], [78, 58], [98, 38], [124, 28], [152, 30], [178, 44, 1], [176, 58], [184, 84], [178, 114, 1], [170, 88], [150, 74], [122, 78], [100, 88], [88, 100]]); B(cv, s, HAIR(c.hair, 190, 60), { w: 12, h: 0.9, spec: 0.35 }); };
H1.long = (cv, c) => { two((f, s) => { const l = f(blob([[130, 40], [100, 42], [76, 66], [66, 108], [62, 150], [54, 196], [66, 220, 1], [80, 204], [90, 168], [87, 128], [94, 98], [112, 78], [131, 60, 1]])); B(cv, l, HAIR(c.hair, 128, 10), { w: 13, h: 0.9, spec: 0.4 }); }); };
H1.fringe = (cv, c) => { H1.long(cv, c); const s = blob([[90, 92, 1], [92, 62], [128, 40], [164, 62], [166, 92, 1], [152, 84], [146, 92, 1], [136, 84], [128, 92, 1], [118, 84], [108, 93, 1], [100, 86]]); B(cv, s, HAIR(c.hair, 128, 10), { w: 10, h: 0.9, spec: 0.4 }); };
H1.wild = (cv, c) => { const s = blob([[76, 118, 1], [66, 100], [54, 92, 1], [66, 82], [54, 62, 1], [76, 60], [76, 36, 1], [98, 42], [110, 18, 1], [126, 34], [146, 14, 1], [154, 38], [180, 28, 1], [178, 54], [202, 58, 1], [188, 78], [200, 94, 1], [186, 102], [180, 118, 1], [172, 92], [156, 80, 1], [146, 88], [132, 74, 1], [120, 88], [106, 76, 1], [96, 92], [84, 104]]); B(cv, s, HAIR(c.hair, 128, 90), { w: 11, h: 0.9, spec: 0.35 }); };
H1.mohawk = (cv, c) => { tone(cv, HEAD_M, blob([[82, 100], [84, 66], [128, 44], [172, 66], [174, 100], [158, 74], [128, 66], [98, 74]]), shade(hex(c.hair), 0.6), 7, 0.6); const s = blob([[106, 78, 1], [98, 54], [90, 34, 1], [108, 32], [104, 8, 1], [124, 18], [136, 0, 1], [144, 20], [160, 12, 1], [156, 34], [168, 38, 1], [158, 56], [150, 76, 1], [138, 70], [128, 82, 1], [118, 70]]); B(cv, s, HAIR(c.hair, 128, 90), { w: 12, h: 1, spec: 0.35 }); };
H1.slick = (cv, c) => { const s = blob([[80, 106, 1], [76, 74], [92, 46], [128, 36], [164, 46], [180, 74], [176, 106, 1], [168, 82], [150, 64], [128, 72, 1], [106, 64], [90, 82]]); B(cv, s, HAIR(c.hair, 128, 130), { w: 12, h: 0.9, spec: 0.5 }); };
H1.under = (cv, c) => { const s = blob([[80, 118, 1], [78, 80], [100, 50], [128, 42], [158, 50], [178, 82], [176, 122, 1], [168, 104], [158, 84], [138, 68], [126, 82], [108, 92, 1], [98, 94], [90, 106]]); B(cv, s, HAIR(c.hair, 150, 40), { w: 9, h: 0.9, spec: 0.35 }); };
H1.none = () => {};
const hairBack = (cv, c) => { const s = blob([[128, 34], [172, 46], [192, 90], [194, 150], [208, 210], [196, 236, 1], [60, 236, 1], [48, 210], [62, 150], [64, 90], [84, 46]]); B(cv, s, HAIR(shade(hex(c.hair), 0.62), 128, -40), { w: 14, h: 0.8 }); };
function beard(cv, c) {
  const k = c.beardC || c.hair, t = c.beard;
  if (t === 'stubble') { tone(cv, HEAD_M, blob([[86, 128], [104, 146], [128, 144], [152, 146], [170, 128], [164, 156], [128, 172], [92, 156]]), shade(hex(k), 0.5), 8, 0.34); return; }
  if (t === 'goatee') { B(cv, blob([[116, 161, 1], [128, 164], [140, 161, 1], [138, 178], [128, 194, 1], [118, 178]]), HAIR(k, 128, 130), { w: 7 }); stache(cv, k, 0.8); return; }
  const L = t === 'long' ? 62 : t === 'full' ? 30 : 14;
  const s = blob([[80, 112, 1], [88, 130], [100, 143], [112, 141], [128, 146], [144, 141], [156, 143], [168, 130], [176, 112, 1], [178, 146], [168, 170 + L * 0.3], [150, 176 + L * 0.7, 1], [142, 172 + L * 0.7], [128, 178 + L, 1], [114, 172 + L * 0.7], [106, 176 + L * 0.7, 1], [88, 170 + L * 0.3], [78, 146]]);
  B(cv, s, HAIR(k, 128, 110), { w: 14, h: 0.9, spec: 0.25 });
  cv.paint(blob([[114, 154, 1], [128, 151], [142, 154, 1], [128, 160]]), solid(hex('#5a1a1c'))); stache(cv, k, 1.05);
  if (c.braid) for (const x of [106, 150]) B(cv, rrect(x, 184 + L * 0.35, 13, 8, 3), GOLD(180, 206), { w: 3.4, line: 2, spec: 0.8 });
}
function stache(cv, k, q = 1, curl) { two((f) => { const s = f(curl ? blob([[128, 143], [114, 141], [100, 147], [88, 142], [84, 131, 1], [80, 146], [94, 156], [116, 153], [128, 149]]) : blob([[128, 143], [116, 141], [104, 147], [93 - q * 3, 158, 1], [108, 157], [122, 153], [128, 150]])); B(cv, s, HAIR(tint(hex(k), 0.06), 128, 110), { w: 5, line: 2.2 }); }); }

// ---------------------------------------------------------------- головные уборы
const hoodIn = blob([[128, 50], [160, 60], [176, 90], [174, 126], [164, 160], [146, 180], [110, 180], [92, 160], [82, 126], [80, 90], [96, 60]]);
const hoodOut = blob([[128, 14], [168, 26], [196, 62], [204, 112], [200, 160], [214, 204], [168, 212], [128, 204], [88, 212], [42, 204], [56, 160], [52, 112], [60, 62], [88, 26]]);
const HAT = {};
HAT.hood = (cv, c) => {
  const s = minus(hoodOut, hoodIn), k = c.hood; B(cv, s, CLOTH(k, 14, 212), { w: 15, h: 1 });
  two((f) => { tone(cv, s, f(curve([112, 24], [84, 44], [68, 84], [68, 130], t => 1 + 3 * Math.sin(t * PI))), shade(hex(k), 0.3), 5, 0.7); tone(cv, s, f(curve([100, 26], [74, 50], [60, 90], [60, 136], 1.6)), tint(hex(k), 0.5), 4, 0.4); });
  B(cv, minus(grow(hoodIn, 4.5), grow(hoodIn, 0.4)), GOLD(50, 182), { w: 2.4, line: 1.4, spec: 0.6 });
  cv.each(hoodIn.bbox, (x, y, dx, dy) => { const d = -hoodIn.d(x, y); if (d <= 0) return; const a = 0.8 * Math.pow(clamp(1 - d / 24, 0, 1), 1.4) * clamp(1.55 - y / 120, 0.18, 1); if (a > 0) cv.put(dx, dy, 0.05, 0.02, 0.07, a, 'atop'); });
};
HAT.knight = (cv, c) => { // открытый шлем с наносником и плюмажем
  const pl = blob([[122, 32], [128, 6], [152, -8], [184, -2], [206, 20], [214, 52, 1], [196, 40], [176, 34], [150, 36], [136, 46]]); B(cv, pl, HAIR(c.plume, 110, 60), { w: 11, spec: 0.3 });
  const s = blob([[128, 26], [164, 36], [184, 66], [186, 104], [182, 140], [170, 168, 1], [156, 160], [160, 130], [162, 102], [138, 98, 1], [136, 130, 1], [128, 138, 1], [120, 130, 1], [118, 98, 1], [94, 102], [96, 130], [100, 160], [86, 168, 1], [74, 140], [70, 104], [72, 66], [92, 36]]);
  B(cv, s, METAL(c.helm, 26, 168), { w: 13, spec: 0.8, metal: 0.05 });
  B(cv, stroke([[128, 28, 5], [128, 92, 5]]), GOLD(26, 96), { w: 5, line: 2, spec: 0.8 }); two((f) => B(cv, f(curve([120, 97], [108, 98], [96, 98], [82, 102], 3.6)), GOLD(94, 106), { w: 3.4, line: 1.8, spec: 0.8 }));
  two((f) => { for (const [x, y] of [[81, 118], [84, 134], [89, 150]]) B(cv, f(circle(x, y, 2.6)), '#fff2c0', { w: 2.5, line: 1.1 }); });
};
HAT.kettle = (cv, c) => { // широкополый шлем стражи
  const d = blob([[80, 82, 1], [82, 50], [104, 28], [128, 22], [152, 28], [174, 50], [176, 82, 1]]); B(cv, d, METAL(c.helm, 22, 84), { w: 12, spec: 0.8 }); B(cv, stroke([[128, 22, 4], [128, 78, 4]]), METAL(tint(hex(c.helm), 0.2), 20, 80), { w: 4, line: 1.8 });
  const b = blob([[42, 92], [70, 76], [128, 70], [186, 76], [214, 92], [180, 98], [128, 92], [76, 98]]); B(cv, b, METAL(c.helm, 68, 100), { w: 7, spec: 0.8 }); for (const x of [80, 112, 144, 176]) B(cv, circle(x, 83, 2.6), '#fff2c0', { w: 2.4, line: 1.1 });
  two((f) => B(cv, f(curve([82, 98], [82, 130], [98, 160], [122, 174], 3.4)), '#6a3e20', { w: 3, line: 2 }));
};
HAT.cap = (cv, c) => { const s = blob([[72, 108, 1], [74, 66], [98, 36], [128, 30], [158, 36], [182, 66], [184, 108, 1], [166, 92], [128, 82], [90, 92]]); B(cv, s, CLOTH(c.hat, 30, 108), { w: 12, spec: 0.3 }); B(cv, stroke([[128, 31, 3.4], [128, 82, 3.4]]), shade(hex(c.hat), 0.7), { w: 3, line: 1.6 }); B(cv, curve([74, 104], [92, 84], [164, 84], [182, 104], 4.6), CLOTH(tint(hex(c.hat), 0.25), 80, 108), { w: 4, line: 2 }); two((f) => B(cv, f(blob([[74, 100], [90, 100], [92, 138], [84, 152], [74, 138]])), CLOTH(c.hat, 100, 150), { w: 6, line: 2.4 })); };
HAT.wizard = (cv, c) => {
  const s = blob([[72, 84, 1], [86, 48], [104, 12], [120, -26], [170, -30, 1], [152, 0], [166, 44], [184, 84, 1], [128, 74]]); B(cv, s, CLOTH(c.hat, -20, 84), { w: 15 }); tone(cv, s, curve([110, 10], [124, 22], [146, 18], [156, 8], 2), '#000000', 5, 0.5);
  B(cv, blob([[76, 66, 1], [128, 54], [180, 66, 1], [185, 84, 1], [128, 72], [71, 84, 1]]), GOLD(54, 84), { w: 5, spec: 0.7 }); A.crystal(cv, 128, 64, 17, 22, c.gem || c.rim, { line: 2.2 });
  const b = blob([[22, 98], [60, 80], [128, 71], [196, 80], [234, 98], [190, 100], [128, 91], [66, 100]]); B(cv, b, CLOTH(tint(hex(c.hat), 0.08), 70, 102), { w: 8 });
  for (const [x, y, r] of [[104, 38, 8], [146, 30, 6], [134, 2, 5]]) cv.paint(at(A.starForm(r, r * 0.45), x, y, 12), solid(hex('#ffe48a')));
};
HAT.witch = (cv, c) => { HAT.wizard(cv, { ...c }); if (c.shroom) for (const [x, y, k] of [[56, 78, 1], [192, 76, 0.8]]) { B(cv, rrect(x, y + 3, 8 * k, 14 * k, 3), '#e8dcc0', { w: 3, line: 2 }); const q = blob([[x - 15 * k, y - 1], [x - 9 * k, y - 13 * k], [x + 9 * k, y - 13 * k], [x + 15 * k, y - 1]]); B(cv, q, '#d8443a', { w: 6, line: 2.2 }); for (const u of [-6, 1, 7]) cv.paint(circle(x + u * k, y - 7 * k, 2 * k), solid(hex('#fff0dc'))); } };
HAT.bard = (cv, c) => {
  B(cv, curve([176, 62], [200, 40], [214, 14], [200, -14], t => 3 + 9 * Math.sin(t * PI * 0.85), 12), HAIR(c.plume, 176, 80), { w: 7 }); cv.paint(curve([176, 62], [200, 40], [214, 14], [200, -10], 1.1), solid(hex('#fff2d0')));
  const s = blob([[74, 82, 1], [74, 48], [104, 26], [150, 24], [188, 40], [190, 80, 1], [128, 72]]); B(cv, s, CLOTH(c.hat, 24, 82), { w: 14 });
  const b = blob([[38, 96, 1], [60, 82], [128, 68], [196, 74], [226, 62, 1], [212, 90], [168, 97], [128, 91], [76, 97]]); B(cv, b, CLOTH(tint(hex(c.hat), 0.14), 60, 100), { w: 8 }); B(cv, curve([75, 77], [100, 66], [156, 60], [189, 68], 4), GOLD(60, 80), { w: 4, line: 1.8, spec: 0.7 }); B(cv, circle(176, 66, 8), '#4ac0ff', { w: 8, line: 2.2, spec: 1 });
};
HAT.bandana = (cv, c) => { const s = blob([[78, 104, 1], [78, 66], [100, 40], [128, 34], [156, 40], [178, 66], [180, 98, 1], [128, 82]]); two((f, q) => { if (q < 0) { B(cv, f(blob([[76, 92, 1], [52, 98], [34, 118, 1], [58, 112]])), CLOTH(c.hat, 90, 120), { w: 5 }); B(cv, f(blob([[76, 94, 1], [56, 112], [48, 138, 1], [70, 118]])), CLOTH(c.hat, 90, 140), { w: 5 }); } }); B(cv, s, CLOTH(c.hat, 34, 104), { w: 12 }); for (const [x, y] of [[104, 60], [128, 52], [152, 62], [116, 74], [142, 74]]) cv.paint(circle(x, y, 3), withAlpha(hex('#fff0d0'), 0.8)); };
HAT.crown = (cv, c) => { const y = c.crownY || 52; A.crown(cv, 128, y, c.crownK || 1.55, { line: 3.4, lineC: INK }); };
function spikes(cv, list, colF, o) { for (const p of list) B(cv, poly(p), colF, o); }
HAT.ice = (cv, c) => { // ледяной венец
  const L = [[70, 36, 20, -24], [90, 14, 22, -13], [110, -6, 24, -5], [146, -6, 24, 5], [166, 14, 22, 13], [186, 36, 20, 24], [128, -26, 28, 0]];
  for (const [x, y, w, r] of L) { const b = 86 - Math.abs(x - 128) * -0.05, h = b - y; const g = at({ bbox: [-w, -h / 2 - 4, w, h / 2 + 4], d: (u, v) => poly([[-w / 2, h / 2], [-w / 2, -h / 6], [0, -h / 2], [w / 2, -h / 6], [w / 2, h / 2]]).d(u, v) }, x, y + h / 2, r * 0.5); glow(cv, g, '#7ad8ff', 9, 0.5); B(cv, g, grad('#f4fdff', '#4aa8e8', y, b), { w: 7, h: 1.4, spec: 0.8, line: 2.6, lineC: '#123058' }); }
  B(cv, curve([78, 92], [100, 76], [156, 76], [178, 92], 6.4), grad3('#ffffff', '#a8dcf8', '#4a88c8', 72, 98), { w: 6, line: 2.6, lineC: '#123058', spec: 0.8 }); A.crystal(cv, 128, 80, 17, 25, '#3aa0ff', { line: 2.4 });
};
HAT.iron = (cv, c) => { // чёрная корона с шипами
  const k = c.helm || '#4a4658'; const s = poly([[74, 88], [58, 22], [82, 48], [92, 4], [110, 42], [128, -16], [146, 42], [164, 4], [174, 48], [198, 22], [182, 88], [128, 76]]); B(cv, s, METAL(k, -10, 90), { w: 9, h: 1.4, spec: 0.8 });
  B(cv, curve([75, 88], [100, 74], [156, 74], [181, 88], 5.6), GOLD(70, 94), { w: 5, line: 2.4, spec: 0.8 }); for (const [x, y, r] of [[128, 44, 7], [98, 54, 4.6], [158, 54, 4.6]]) { glow(cv, circle(x, y, r), c.gem || '#ff3a2a', 12, 0.8); B(cv, circle(x, y, r), c.gem || '#ff3a2a', { w: r, line: 2, spec: 1 }); }
};
HAT.greathelm = (cv, c) => { // глухой шлем тёмного рыцаря
  HORN.up(cv, c);
  const s = blob([[128, 26], [164, 34], [186, 64], [186, 116], [176, 152], [150, 176, 1], [128, 184, 1], [106, 176, 1], [80, 152], [70, 116], [70, 64], [92, 34]]); B(cv, s, METAL(c.helm, 26, 184), { w: 15, h: 1.1, spec: 0.8, metal: 0.05, line: 3.8 });
  const v = blob([[84, 104, 1], [104, 103], [121, 111, 1], [122, 121], [104, 120], [87, 116]]); two((f) => { cv.paint(grow(f(v), 3), solid(hex('#0c060a'))); const g = f(grow(v, -3)); glow(cv, g, c.glowEye, 17, 1); cv.paint(g, solid(hex('#fff0e0'))); });
  B(cv, blob([[121, 28, 1], [135, 28, 1], [136, 118], [132, 182, 1], [124, 182, 1], [120, 118]]), METAL(tint(hex(c.helm), 0.2), 26, 184), { w: 6, line: 2.2, spec: 0.8 });
  two((f) => { for (let i = 0; i < 4; i++) cv.paint(f(capsule(94 + i * 1.5, 134 + i * 9, 114, 137 + i * 9, 1.9)), solid(hex('#0c060a'))); B(cv, f(curve([72, 96], [88, 92], [104, 94], [120, 102], 3)), GOLD(90, 104), { w: 3, line: 1.7, spec: 0.8 }); });
};
HAT.mitre = (cv, c) => { // высокий убор жреца
  const s = blob([[78, 90, 1], [66, 40], [96, -2], [128, -34, 1], [160, -2], [190, 40], [178, 90, 1], [128, 78]]); B(cv, s, CLOTH(c.hat, -30, 90), { w: 14, spec: 0.3 }); two((f) => B(cv, f(curve([79, 88], [68, 42], [96, 0], [128, -30], 3.6)), GOLD(-30, 90), { w: 3.6, line: 1.8, spec: 0.8 }));
  B(cv, curve([80, 86], [104, 74], [152, 74], [176, 86], 6), GOLD(70, 92), { w: 5, line: 2.2, spec: 0.8 });
  const e = blob([[100, 36, 1], [128, 18], [156, 36, 1], [128, 54]]); glow(cv, e, c.gem, 13, 0.8); B(cv, e, '#f4eaff', { w: 5, line: 2.8 }); cv.paint(circle(128, 36, 11), solid(hex(c.gem))); cv.paint(ellipse(128, 36, 3.2, 10), solid(hex('#14061c'))); cv.paint(circle(124, 31, 3), solid([1, 1, 1, 1]));
};
HAT.goblin = (cv, c) => { const s = blob([[74, 92, 1], [78, 54], [104, 34], [128, 30], [152, 34], [178, 54], [182, 92, 1], [128, 82]]); HORN.side(cv, c); B(cv, s, METAL(c.helm, 30, 92), { w: 13, spec: 0.7 }); B(cv, curve([76, 90], [100, 76], [156, 76], [180, 90], 5.4), GOLD(74, 96), { w: 5, line: 2.4, spec: 0.8 }); for (const x of [92, 116, 140, 164]) B(cv, circle(x, 58 + Math.abs(x - 128) * 0.25, 4), '#e8e8f0', { w: 4, line: 1.7 }); B(cv, blob([[116, 34], [112, 10], [122, -14, 1], [128, 0], [140, -18, 1], [142, 8], [140, 34]]), HAIR(c.plume, 128, 50), { w: 8 }); };
HAT.forge = (cv, c) => { // шлем кузнеца-повелителя: из-под маски бьёт огонь
  for (const [x, y, r, k] of [[92, 40, -22, 1], [164, 40, 22, 1], [128, 22, 0, 1.3], [108, 26, -10, 1], [148, 26, 10, 1]]) A.flame(cv, x, y, r, k, { glow: 14 });
  const s = blob([[72, 102, 1], [72, 66], [96, 42], [128, 36], [160, 42], [184, 66], [184, 102, 1], [160, 96], [128, 108, 1], [96, 96]]); B(cv, s, METAL(c.helm, 36, 106), { w: 13, h: 1.2, spec: 0.8 }); B(cv, stroke([[128, 37, 6], [128, 100, 5]]), GOLD(36, 104), { w: 5, line: 2.4, spec: 0.8 }); two((f) => { B(cv, f(curve([74, 100], [92, 92], [112, 98], [126, 107], 4)), GOLD(90, 110), { w: 4, line: 2, spec: 0.8 }); B(cv, f(circle(92, 68, 5)), '#ff8a2a', { w: 5, line: 2, spec: 0.9 }); });
};
HAT.goggles = (cv, c) => { B(cv, curve([80, 82], [100, 70], [156, 70], [176, 82], 5), '#6a3e20', { w: 4, line: 2.4 }); two((f, s) => { B(cv, f(circle(107, 74, 19)), GOLD(56, 94), { w: 6, line: 3, spec: 0.8 }); B(cv, f(circle(107, 74, 12.5)), radial(CX - s * 25, 68, 20, '#e4ffd8', '#3cae5a'), { w: 8, line: 2, spec: 0.9, h: 0.7 }); cv.paint(f(capsule(s > 0 ? 100 : 114, 70, s > 0 ? 104 : 110, 66, 2)), withAlpha([1, 1, 1], 0.9)); }); };
HAT.circlet = (cv, c) => { B(cv, curve([84, 88], [104, 76], [152, 76], [172, 88], 3.6), GOLD(74, 92), { w: 3.6, line: 2, spec: 0.8 }); A.crystal(cv, 128, 80, 15, 22, c.gem || '#4ac0ff', { line: 2.2, glow: 8 }); };
const HORN = {
  up: (cv, c) => two((f) => { const h = f(curve([84, 66], [46, 60], [28, 28], [44, -14], t => 15 * (1 - Math.pow(t, 1.3)) + 1, 16)); B(cv, h, (x, y) => { const v = Math.sin(y * 0.55) * 0.12; return shade(tint(hex(c.horn), clamp((40 - y) / 160, 0, 0.3)), 0.9 + v); }, { w: 11, h: 1.3, spec: 0.5 }); }),
  side: (cv, c) => two((f) => { const h = f(curve([86, 66], [58, 74], [32, 58], [26, 20], t => 13 * (1 - Math.pow(t, 1.4)) + 1, 14)); B(cv, h, (x, y) => shade(mix(hex('#fff2d0'), hex(c.horn || '#a87a4a'), clamp((y - 20) / 50, 0, 1)), 0.9 + Math.sin((x + y) * 0.5) * 0.1), { w: 9, h: 1.3, spec: 0.5 }); }),
  ram: (cv, c) => two((f) => { const h = f(curve([98, 62], [60, 22], [14, 44], [38, 104], t => 17 * (1 - Math.pow(t, 1.5)) + 1.2, 18)); B(cv, h, (x, y) => shade(hex(c.horn), 0.88 + Math.sin(Math.atan2(y - 74, x - 74) * 16) * 0.16), { w: 12, h: 1.3, spec: 0.5 }); }),
  small: (cv, c) => two((f) => { const h = f(curve([104, 62], [96, 46], [92, 34], [98, 16], t => 9.5 * (1 - t) + 1, 10)); B(cv, h, grad('#fff0c8', c.horn, 16, 62), { w: 8, h: 1.3 }); }),
};

// ---------------------------------------------------------------- оружие и предметы (back — за спиной, front — перед фигурой)
const wood = (c = '#8a5a30') => (x, y) => shade(hex(c), 0.75 + A.noise(x * 0.2, y * 0.2, 3) * 0.5);
const G = {};
G.sword = { back: (cv, c) => A.sword(cv, 198, 168, 24, 1.62, { line: 3.4, lineC: INK, blade: c.blade, glow: c.bladeGlow, gem: c.gem, width: 10 }) };
G.sword2 = { back: (cv, c) => { A.sword(cv, 200, 160, 26, 1.5, { line: 3.4, lineC: INK, blade: c.blade, glow: c.bladeGlow }); A.sword(cv, 56, 160, -26, 1.5, { line: 3.4, lineC: INK, blade: c.blade, glow: c.bladeGlow }); } };
const axe = (cv, x, y, r, s, c) => { const T = q => at(q, x, y, r); B(cv, T(rrect(0, 40, 11, 200, 4)), wood(), { w: 5 }); const h = blob([[6, -44], [22, -52], [44, -62, 1], [54, -34], [44, 2, 1], [24, -10], [6, -14]]); for (const m of c.axe2 ? [1, -1] : [s]) { const g = { bbox: [-60, -70, 60, 20], d: (u, v) => h.d(u * m, v) }; B(cv, T(g), METAL(c.blade || '#b8c4d6', y - 60, y + 10), { w: 10, h: 1.4, spec: 0.8 }); } B(cv, T(rrect(0, -30, 17, 36, 4)), GOLD(y - 50, y - 6), { w: 5, spec: 0.8 }); };
G.axes = { back: (cv, c) => { axe(cv, 204, 92, 14, 1, c); axe(cv, 52, 92, -14, -1, c); } };
G.axe = { back: (cv, c) => axe(cv, 206, 90, 14, 1, { ...c, axe2: true }) };
G.shield = { front: (cv, c) => { const k = c.shieldK || 1.42; softPaint(cv, at(A.shieldForm, 54, 222, -8, k), [0, 0, 0], 8, 0.55); A.shield(cv, 52, 216, -8, k, { color: c.shieldC || '#2f6fd0', edge: c.shieldE || '#f0b840', line: 3.4, cross: c.shieldX !== false }); if (c.shieldX === false) B(cv, at(circle(0, 0, 14), 52, 214, -8), METAL('#c0c8d8', 200, 228), { w: 9, spec: 0.8 }); } };
G.staff = { back: (cv, c) => { B(cv, stroke([[214, 262, 6], [208, 60, 5]]), wood(c.staffC || '#7a5230'), { w: 5 }); two((f, s) => { if (s < 0) for (const q of [[[49, 66], [30, 58], [28, 34], [40, 22]], [[47, 66], [66, 58], [68, 34], [56, 22]]]) B(cv, f(curve(...q, t => 5 - t * 3)), GOLD(20, 68), { w: 4, line: 2.4, spec: 0.7 }); }); const o = c.orb || c.rim; glow(cv, circle(208, 40, 12), o, 40, 0.9); B(cv, circle(208, 40, 15), radial(203, 34, 20, '#ffffff', o, 0.8), { w: 12, h: 0.9, spec: 0.9, line: 2.6 }); if (c.orbSnow) A.snow(cv, 208, 40, 9, '#ffffff', 1.4); } };
G.fire = { front: (cv, c) => { A.flame(cv, 212, 196, 6, 1.45, { glow: 30, glowA: 0.8 }); A.flame(cv, 186, 224, -8, 0.7, { glow: 14 }); hand(cv, c, 212, 236); } };
function hand(cv, c, x, y) { const s = blob([[x - 26, y + 26, 1], [x - 26, y + 2], [x - 32, y - 12], [x - 24, y - 16], [x - 14, y - 4], [x + 12, y - 4], [x + 24, y - 16], [x + 32, y - 10], [x + 26, y + 6], [x + 24, y + 26, 1]]); B(cv, s, SKIN(c, y - 16, y + 26), { w: 9 }); }
G.bow = { back: (cv, c) => { const b = curve([196, 14], [250, 60], [250, 170], [196, 226], t => 3.4 + 4 * Math.sin(t * PI), 20); cv.paint(capsule(197, 16, 197, 224, 1.1), solid(hex('#f0e8d0'))); B(cv, b, wood(c.staffC || '#9a6232'), { w: 6, h: 1.3 }); B(cv, at(rrect(0, 0, 13, 30, 4), 236, 120, 0), GOLD(104, 136), { w: 5, spec: 0.7 }); for (const [x, r] of [[34, -16], [48, -8], [62, -2]]) { B(cv, at(rrect(0, 0, 5, 110, 1), x, 110, r), wood('#c89a5a'), { w: 3, line: 2 }); const f = at(blob([[0, -60, 1], [9, -46], [8, -24], [0, -18], [-8, -24], [-9, -46]]), x, 110, r); B(cv, f, c.fletch || '#e84a3a', { w: 5, line: 2.4 }); } } };
G.crossbow = { front: (cv, c) => { const T = q => at(q, 196, 214, -34); B(cv, T(curve([-58, 16], [-38, -22], [38, -22], [58, 16], t => 3 + 4 * Math.sin(t * PI))), METAL('#a8b4c8', 170, 240), { w: 5, spec: 0.8 }); cv.paint(T(stroke([[-57, 15, 1.1], [0, 30, 1.1], [57, 15, 1.1]])), solid(hex('#f0e8d0'))); B(cv, T(rrect(0, 24, 17, 104, 5)), wood(), { w: 6 }); B(cv, T(capsule(0, -54, 0, 26, 2.6)), GOLD(150, 230), { w: 2.6, line: 2 }); B(cv, T(poly([[-7, -48], [0, -66], [7, -48]])), '#e8f0fa', { w: 4, line: 2.4, spec: 0.8 }); B(cv, T(rrect(0, -18, 24, 11, 3)), GOLD(180, 220), { w: 4, spec: 0.7 }); } };
G.dagger = { front: (cv, c) => { A.sword(cv, 208, 206, 20, 0.98, { line: 3.2, lineC: INK, width: 10, len: 76, blade: c.blade || '#c8d8ec', glow: c.bladeGlow, glowA: 0.7 }); } };
G.daggers = { front: (cv, c) => { A.sword(cv, 210, 206, 22, 0.95, { line: 3.2, lineC: INK, width: 10, len: 76, glow: c.bladeGlow, glowA: 0.7 }); A.sword(cv, 46, 206, -22, 0.95, { line: 3.2, lineC: INK, width: 10, len: 76, glow: c.bladeGlow, glowA: 0.7 }); } };
G.club = { back: (cv, c) => { const T = q => at(q, 208, 116, 18); B(cv, T(blob([[-7, 120, 1], [-9, 40], [-24, -20], [-22, -62], [0, -78], [22, -62], [24, -20], [9, 40], [7, 120, 1]])), wood('#94602f'), { w: 14, h: 1.1 }); for (const [x, y] of [[-14, -50], [10, -58], [2, -30], [-12, -14], [15, -24]]) { B(cv, T(poly([[x - 6, y + 5], [x + 6, y + 5], [x, y - 10]])), '#d8e0ec', { w: 4, line: 2, spec: 0.7 }); } } };
G.banner = { back: (cv, c) => { B(cv, stroke([[212, 262, 5.4], [204, 6, 4.6]]), wood(), { w: 5 }); B(cv, circle(204, 4, 9), GOLD(-6, 14), { w: 8, spec: 0.8 }); const s = blob([[200, 18, 1], [166, 26], [130, 14], [84, 24, 1], [100, 56], [86, 94, 1], [128, 86], [166, 98], [204, 90, 1]]); B(cv, s, (x, y) => { const v = Math.sin(x / 13 + y * 0.03); return v > 0 ? tint(hex(c.flag || '#d8382e'), v * 0.16) : shade(hex(c.flag || '#d8382e'), 1 + v * 0.3); }, { w: 7 }); cv.paint(both(grow(s, -5), minus({ bbox: s.bbox, d: s.d }, grow(s, -7.5))), solid(hex('#ffd66a'))); } };
G.mace = { back: (cv, c) => { B(cv, stroke([[214, 262, 6], [206, 60, 5]]), wood('#5a4a5a'), { w: 5 }); for (let i = 0; i < 8; i++) B(cv, at(poly([[-7, -20], [0, -37], [7, -20]]), 206, 42, i * 45), METAL('#8a90a4', 0, 84), { w: 5, line: 2.6, spec: 0.8 }); B(cv, circle(206, 42, 23), METAL(c.blade || '#8a90a4', 18, 66), { w: 14, spec: 0.8 }); } };
G.hammer = { back: (cv, c) => { B(cv, stroke([[206, 262, 7], [206, 60, 7]]), wood('#5a3420'), { w: 6 }); const h = rrect(200, 44, 92, 54, 7); if (c.hot) glow(cv, h, '#ff6a1a', 20, 0.8); B(cv, h, METAL(c.blade || '#6a6474', 16, 72), { w: 9, h: 1.3, spec: 0.7 }); for (const x of [168, 232]) B(cv, rrect(x, 44, 11, 58, 3), c.hot ? grad3('#fff0a0', '#ff8a2a', '#c83a10', 16, 72) : GOLD(16, 72), { w: 4, spec: 0.7 }); } };
G.flask = { front: (cv, c) => { const s = blob([[196, 166, 1], [220, 166, 1], [219, 190], [242, 226], [236, 250], [208, 254], [180, 250], [174, 226], [197, 190]]); glow(cv, s, '#6aff8a', 26, 0.6); B(cv, s, '#d4f4e4', { w: 8, spec: 0.6 }); const l = both(grow(s, -4.6), rrect(208, 240, 90, 56, 0)); cv.paint(l, grad('#a8ff8a', '#1c9a4a', 212, 252)); cv.paint(both(grow(s, -4.6), ellipse(208, 212, 40, 5)), solid(hex('#d8ffb8'))); for (const [x, y, r] of [[196, 228, 4], [212, 236, 5.4], [222, 222, 3.2], [204, 244, 2.6]]) { cv.paint(circle(x, y, r), withAlpha(hex('#f0ffd8'), 0.75)); } B(cv, rrect(208, 162, 30, 12, 4), wood('#c08a50'), { w: 4 }); cv.paint(curve([187, 222], [184, 230], [185, 238], [190, 244], 2.4), withAlpha([1, 1, 1], 0.9)); } };
G.lute = { front: (cv, c) => { const T = q => at(q, c.px || 196, c.py || 220, c.pr || 42, c.pk || 1); B(cv, T(rrect(0, -72, 15, 78, 3)), wood('#6a3a1c'), { w: 5 }); B(cv, T(poly([[-9, -108], [9, -108], [12, -128], [-12, -128]])), wood('#8a5228'), { w: 4 }); const b = T(blob([[0, -38], [24, -22], [35, 8], [24, 34], [0, 42], [-24, 34], [-35, 8], [-24, -22]])); B(cv, b, (x, y) => shade(hex('#d8944a'), 0.8 + 0.3 * A.noise(x * 0.05 + y * 0.25, y * 0.02, 3)), { w: 11 }); B(cv, T(circle(0, 2, 11)), '#3a1c0c', { w: 4, line: 2.4 }); for (const i of [-3.6, 0, 3.6]) cv.paint(T(capsule(i, -108, i, 24, 0.7)), solid(hex('#fff2d0'))); B(cv, T(rrect(0, 26, 24, 5.4, 2)), '#4a2410', { w: 2, line: 1.4 }); } };
G.book = { front: (cv, c) => { const T = q => at(q, 202, 218, -10); glow(cv, T(rrect(0, 0, 70, 78, 5)), c.gem, 22, 0.7); B(cv, T(rrect(4, 4, 70, 80, 5)), '#e8dcc0', { w: 4 }); B(cv, T(rrect(0, 0, 70, 80, 5)), CLOTH(c.bookC || '#5a2a7a', 178, 258), { w: 7 }); B(cv, T(minus(circle(0, 0, 21), circle(0, 0, 16))), GOLD(196, 240), { w: 3, line: 1.8, spec: 0.8 }); const e = T(blob([[-13, 0, 1], [0, -8], [13, 0, 1], [0, 8]])); glow(cv, e, c.gem, 10, 0.9); cv.paint(e, solid(hex('#ffffff'))); cv.paint(T(circle(0, 0, 5)), solid(hex(c.gem))); } };
G.orbfront = { front: (cv, c) => { glow(cv, circle(210, 212, 20), c.orb, 40, 0.9); B(cv, circle(210, 212, 25), radial(202, 202, 34, '#ffffff', c.orb, 0.8), { w: 18, h: 0.8, spec: 0.9 }); A.rays(cv, 210, 212, 8, '#ffffff', 0.5, { r: 24, seed: 3 }); hand(cv, c, 210, 246); } };
G.trident = { back: (cv, c) => { B(cv, stroke([[208, 262, 5.4], [204, 60, 5]]), METAL('#4a3a44', 60, 256), { w: 5 }); for (const s of [1, -1]) B(cv, curve([204, 62], [204 + s * 26, 64], [204 + s * 28, 40], [204 + s * 24, 8], t => 5.6 * (1 - t * 0.85)), METAL('#c8704a', 6, 70), { w: 5, spec: 0.8 }); B(cv, poly([[196, 62], [204, -8], [212, 62]]), METAL('#e09060', -8, 62), { w: 6, spec: 0.8 }); } };
G.cane = { back: (cv, c) => { B(cv, curve([216, 262], [206, 190], [220, 130], [206, 66], 6.4, 18), wood('#6a5a34'), { w: 6 }); B(cv, curve([206, 68], [196, 40], [226, 22], [236, 46], t => 7 - t * 4, 14), wood('#6a5a34'), { w: 5 }); glow(cv, circle(220, 46, 6), c.orb, 30, 1); B(cv, circle(219, 47, 9), radial(216, 43, 12, '#ffffff', c.orb), { w: 8, line: 2, spec: 0.9 }); } };

// ---------------------------------------------------------------- накидки, крылья, нимб
function cape(cv, color) { const s = blob([[128, 150], [186, 158], [232, 184], [262, 262, 1], [-6, 262, 1], [24, 184], [70, 158]]); B(cv, s, CLOTH(color, 150, 256), { w: 16 }); }
function highCollar(cv, c) { two((f) => { const s = f(blob([[96, 214, 1], [60, 196], [34, 150], [26, 98, 1], [58, 116], [78, 150], [108, 190, 1]])); B(cv, s, CLOTH(c.collarC || c.cloth, 96, 214), { w: 11 }); B(cv, f(curve([28, 101], [58, 118], [78, 150], [104, 186], 2.8)), GOLD(96, 190), { w: 2.8, line: 1.5, spec: 0.8 }); }); }
function wings(cv, c) { two((f) => { const s = f(blob([[96, 200], [60, 120], [36, 60], [6, 10, 1], [-2, 60], [-20, 92, 1], [2, 110], [-10, 150, 1], [20, 158], [20, 196, 1], [56, 200]])); B(cv, s, CLOTH(c.wing, 10, 200), { w: 9 }); for (const q of [[[8, 14], [30, 70], [60, 130], [96, 190]], [[34, 76], [20, 84], [4, 88], [-14, 92]], [[50, 112], [34, 130], [14, 142], [-6, 150]]]) B(cv, f(curve(...q, t => 4.4 - t * 2.4)), shade(hex(c.wing), 0.72), { w: 4, line: 1.6 }); }); }
function halo(cv, c) { const r = minus(ellipse(128, 56, 62, 60), ellipse(128, 56, 53, 51)); glow(cv, r, '#ffe08a', 22, 0.8); B(cv, r, grad('#fffbe0', '#f4c850', -4, 116), { w: 4, line: 1.6, lineC: '#a8761a', spec: 0.7 }); }

// ---------------------------------------------------------------- сборка
function drawBust(cv, c, i) {
  c = { seed: i + 3, ...DEF, ...c };
  backdrop(cv, c);
  const F = figure(c, cv.s);
  // тень фигуры на фон
  const sh = new Canvas(256, 256, cv.s); for (let p = 3; p < sh.px.length; p += 4) sh.px[p] = F.px[p] * 0.7; sh.blur(9 * cv.s); cv.draw(sh, 132, 134, 1 / cv.s);
  cv.draw(F, 128, 128, 1 / cv.s);
  // нижняя дымка и виньетка
  cv.each([0, 0, 256, 256], (x, y, dx, dy) => { const v = clamp((Math.hypot(x - 128, y - 120) - 118) / 74, 0, 1), k = 0.6 * v * v + 0.4 * Math.pow(clamp((y - 200) / 60, 0, 1), 1.6); if (k > 0.004) cv.put(dx, dy, 0.05, 0.02, 0.07, Math.min(k, 0.8)); });
  cv.clipRounded(30);
}
const DEF = { rim: '#8ac8ff', skin: '#f2c49b', skinS: '#b8764e', eyes: '#3a6aa8', air: 'dust' };
// фигура без фона на прозрачном слое (её же берут иллюстрации карт)
function figure(c, s) {
  c = { ...DEF, ...c };
  const F = new Canvas(256, 256, s), g = c.gear ? c.gear.split('+').map(n => G[n]) : [];
  if (c.wing) wings(F, c);
  if (c.cape) cape(F, c.cape);
  for (const q of g) if (q.back) q.back(F, c);
  if (c.halo) halo(F, c);
  const long = c.hairS === 'long' || c.hairS === 'fringe';
  if (long && c.hatS !== 'hood') hairBack(F, c);
  if (c.high) highCollar(F, c);
  if (c.hatS === 'hood') { B(F, hoodOut, shade(hex(c.hood), 0.3)); }
  neck(F, c, c.head === 'orc' ? 30 : c.head === 'skull' ? 13 : c.fem ? 15 : 20);
  BODY[c.body](F, c);
  if (c.fur) fur(F, c.fur);
  if (c.horns && c.hatS !== 'greathelm' && c.hatS !== 'goblin' && c.horns !== 'small') HORN[c.horns](F, c);
  // тень головы на груди
  softPaint(F, ellipse(132, 184, 50, 14), [0.06, 0.02, 0.06], 14, 0.5, 'atop');
  if (c.hatS !== 'greathelm') HEADS[c.head || 'human'](F, c);
  if (c.beard) beard(F, c);
  if (c.curl) stache(F, c.hair, 1, true);
  if (c.horns === 'small') HORN.small(F, c);
  if (c.mask) { const m = blob([[86, 126, 1], [106, 133], [128, 128], [150, 133], [170, 126, 1], [166, 150], [150, 172], [128, 186, 1], [106, 172], [90, 150]]); B(F, m, CLOTH(c.mask, 126, 184), { w: 9 }); two((f) => tone(F, m, f(curve([92, 138], [104, 144], [116, 146], [126, 144], 1.4)), '#000000', 3, 0.5)); }
  if (c.hairS) H1[c.hairS](F, c);
  if (c.hatS) HAT[c.hatS](F, c);
  for (const q of g) if (q.front) q.front(F, c);
  if (c.after) c.after(F, c);
  // свет по силуэту: справа цветной, слева слабый тёплый
  const W = F.W, H = F.H, al = new Float32Array(W * H); for (let p = 0; p < al.length; p++) al[p] = F.px[p * 4 + 3];
  const S = new Canvas(256, 256, s); for (let p = 0; p < al.length; p++) S.px[p * 4 + 3] = al[p];
  S.blur(3.2 * s);
  const rim = hex(c.rim), O = (x, y) => (x < 0 || y < 0 || x >= W || y >= H) ? 1 : S.px[(y * W + x) * 4 + 3];
  const ox = Math.round(8 * s), oy = Math.round(4 * s);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const p = y * W + x, a = al[p]; if (a <= 0) continue;
    const r = Math.pow(clamp(a - O(x + ox, y - oy), 0, 1), 0.9) * 0.95, l = Math.pow(clamp(a - O(x - ox, y - oy), 0, 1), 1.2) * 0.3, q = p * 4;
    F.px[q] = Math.min(1, F.px[q] + rim[0] * r + l); F.px[q + 1] = Math.min(1, F.px[q + 1] + rim[1] * r + l * 0.95); F.px[q + 2] = Math.min(1, F.px[q + 2] + rim[2] * r + l * 0.8);
  }
  return F;
}

const LIST = {
  // ---- герои игрока
  paladin: { bg: ['#3f7ad8', '#0e1c44'], rim: '#7ac8ff', hair: '#e0a83c', body: 'plate', metal: '#b4c2d8', emblem: 'star', hatS: 'knight', helm: '#c0cee2', plume: '#2f7af0', gear: 'shield', shieldC: '#2f6fd0', noEars: true, eyes: '#2f78d8' },
  golem: { bg: ['#3a86a8', '#0c2230'], rim: '#6ae8ff', head: 'stone', skin: '#8494ac', skinS: '#44506a', body: 'plate', metal: '#76869e', emblem: 'gem', gem: '#4ae0ff', glowEye: '#4ae0ff', runes: false, after: (cv) => { for (const [x, y, w, h, q] of [[96, 38, 17, 42, -16], [116, 28, 20, 56, -4], [138, 36, 16, 40, 8], [170, 62, 14, 32, 34], [30, 190, 18, 42, -22], [48, 178, 15, 34, -4], [214, 184, 17, 40, 14]]) { const g = at({ bbox: [-w, -h, w, h], d: (u, v) => poly([[0, -h / 2], [w / 2, -h / 5], [w / 2.4, h / 2], [-w / 2.4, h / 2], [-w / 2, -h / 5]]).d(u, v) }, x, y, q); glow(cv, g, '#4ae0ff', 11, 0.6); B(cv, g, grad('#eaffff', '#1c8ac8', y - h / 2, y + h / 2), { w: 6, h: 1.4, spec: 0.8, line: 2.8, lineC: '#0c2a40' }); } } },
  berserker: { bg: ['#b8502a', '#360f08'], rim: '#ffb04a', skin: '#e4a070', skinS: '#9c5a38', hair: '#c8441a', hairS: 'mohawk', beard: 'full', braid: true, body: 'bare', gear: 'axes', eyes: '#3aa06a', stern: true, paint: '#3a74d8', paint2: true, fur: null, air: 'ember' },
  warrior: { bg: ['#a8483a', '#2c0c10'], rim: '#ffc07a', skin: '#eebc90', skinS: '#ac6c46', hair: '#7a4422', hairS: 'swept', beard: 'stubble', body: 'plate', metal: '#98a4b8', emblem: 'cross', gear: 'sword', eyes: '#5a8a3a', scar: true, stern: true, cape: '#a82a2a' },
  rogue: { bg: ['#6a44a8', '#170a2c'], rim: '#b08aff', skin: '#e8b48c', skinS: '#9a6248', hair: '#54406a', hairS: 'under', hatS: 'hood', hood: '#4a3270', body: 'leather', cloth: '#3a2850', pad: '#4a3644', mask: '#2e2042', gear: 'daggers', bladeGlow: '#7aff8a', eyes: '#4ad86a', stern: true },
  bannerman: { bg: ['#c07a2c', '#341808'], rim: '#ffd87a', skin: '#d8966a', skinS: '#8e5234', hair: '#5a3018', hairS: 'short', beard: 'short', body: 'plate', metal: '#c89a4c', emblem: 'star', gear: 'banner', eyes: '#6a4420', kind: true, cape: '#8a2420' },
  pyromancer: { bg: ['#d85a1c', '#3a0a08'], rim: '#ffb03a', fem: true, skin: '#f4c09a', skinS: '#b86c4c', hair: '#e8481c', hairS: 'long', body: 'robe', cloth: '#a82a20', collar: '#5e1418', gem: '#ffa02a', gear: 'fire', eyes: '#e88a1e', hatS: 'circlet', air: 'ember', lips: '#c83a30' },
  archer: { bg: ['#3c9a52', '#0a2a18'], rim: '#a8ff8a', fem: true, skin: '#f0c49c', skinS: '#ac7450', hair: '#d8963a', hairS: 'under', hatS: 'hood', hood: '#2e7a42', body: 'leather', cloth: '#3e6e3a', pad: '#74502c', gear: 'bow', eyes: '#3aa84a' },
  ice_mage: { bg: ['#3c8ad8', '#0a1c44'], rim: '#a8f0ff', skin: '#f0d0b8', skinS: '#a88078', hair: '#e4ecf8', browC: '#b8c4d8', hairS: 'long', beard: 'long', beardC: '#eef4fc', body: 'robe', cloth: '#2c5ea8', collar: '#a8d0ec', gem: '#6ae0ff', stars: true, hatS: 'wizard', hat: '#2a4a9c', gear: 'staff', orb: '#6ae0ff', orbSnow: true, eyes: '#2f8ae0', air: 'snow', kind: true },
  priestess: { bg: ['#d8a83c', '#4a2a10'], rim: '#fff0a0', fem: true, skin: '#f0c4a0', skinS: '#b47a5a', hair: '#5a3428', hairS: 'fringe', body: 'robe', cloth: '#f2e8d4', collar: '#e8c25a', gem: '#5ad86a', halo: true, eyes: '#8a5a2a', kind: true, air: 'star', lips: '#d0605a' },
  bard: { bg: ['#9a4ab8', '#2a0e3a'], rim: '#ff9af0', skin: '#f2c8a0', skinS: '#b47858', hair: '#a8622a', hairS: 'swept', beard: 'goatee', body: 'leather', cloth: '#7a3a8c', pad: '#b8862e', shirt: '#f4ecdc', hatS: 'bard', hat: '#6a2a82', plume: '#ffb83a', gear: 'lute', eyes: '#3a8ab0', smile: 3.4, kind: true },
  alchemist: { bg: ['#5c9a34', '#14280c'], rim: '#b8ff7a', skin: '#ecd0a4', skinS: '#a47a54', hair: '#7a6a5a', hairS: 'wild', body: 'leather', cloth: '#5a7238', pad: '#7a4c2a', hatS: 'goggles', gear: 'flask', eyes: '#5a9a2a', smile: 3.2, wrinkles: true, beard: 'stubble', air: 'spore' },
  cmdr_player: { bg: ['#3a6ad0', '#0c1640'], rim: '#ffe08a', skin: '#f2c49b', skinS: '#b0704a', hair: '#e8b040', hairS: 'short', body: 'plate', metal: '#d8b056', emblem: 'star', cape: '#2a50b0', fur: null, hatS: 'crown', crownY: 40, crownK: 1.6, eyes: '#2f78d8', gear: 'sword', gem: '#4ac0ff' },
  // ---- враги лагеря
  goblin_brute: { bg: ['#6a9a3a', '#16280c'], rim: '#e8ff7a', head: 'goblin', skin: '#86ba48', skinS: '#44702a', body: 'leather', cloth: '#6e4626', pad: '#8a5a30', eyes: '#f0b020', slit: true, gear: 'club', ring: true, wart: true },
  goblin_stabber: { bg: ['#a88a34', '#2a1e0a'], rim: '#ffe27a', head: 'goblin', skin: '#a8c050', skinS: '#5c7628', body: 'leather', cloth: '#4a5230', pad: '#5c3c28', eyes: '#e8602a', slit: true, hatS: 'bandana', hat: '#b0342e', gear: 'dagger' },
  goblin_shaman: { bg: ['#7a4aa8', '#1c0c2c'], rim: '#e08aff', head: 'goblin', skin: '#6cb070', skinS: '#35683f', body: 'robe', cloth: '#5a3080', collar: '#8a5ab0', gem: '#ff7af0', eyes: '#f0d03a', slit: true, gear: 'staff', orb: '#e07aff', paint: null, after: (cv) => { for (const [x, r, k] of [[92, -24, '#d8443a'], [112, -10, '#f0b83a'], [144, 10, '#3aa0d8'], [164, 24, '#d8443a']]) { B(cv, at(blob([[0, -44, 1], [10, -24], [8, -4], [0, 8], [-8, -4], [-10, -24]]), x, 56, r), k, { w: 6, line: 2.4 }); cv.paint(at(capsule(0, -36, 0, 4, 0.9), x, 56, r), solid(hex('#fff0d0'))); } B(cv, curve([76, 80], [100, 62], [156, 62], [180, 80], 5.4), '#7a4c2a', { w: 4, line: 2.2 }); const { skullMark } = require('./frames'); skullMark(cv, 128, 60, 0.5); } },
  orc_guard: { bg: ['#4a8a6a', '#0c241c'], rim: '#8affc8', head: 'orc', skin: '#5c9464', skinS: '#2c5038', body: 'plate', metal: '#6c7488', eyes: '#e8a020', hatS: 'cap', hat: '#5c6478', gear: 'shield', shieldC: '#7a3a2a', shieldE: '#8a92a6', shieldX: false },
  skeleton_archer: { bg: ['#5a7a9a', '#121a2a'], rim: '#7ae8ff', head: 'skull', skin: '#e4dac4', skinS: '#8e806c', body: 'leather', cloth: '#3a5248', pad: '#4c3c30', hatS: 'hood', hood: '#355a4a', gear: 'bow', fletch: '#5a8ad8', glowEye: '#5ae0ff' },
  cmdr_goblin: { bg: ['#b8342c', '#300810'], rim: '#ffb04a', head: 'goblin', skin: '#74a83e', skinS: '#3a6224', body: 'plate', metal: '#7c7888', emblem: 'skull', hatS: 'goblin', helm: '#8c8a9c', horn: '#a8743c', plume: '#e0342a', eyes: '#ffc020', slit: true, gear: 'axe', ring: true, cape: '#8a1e20', air: 'ember' },
  // ---- мороз
  frost_orc: { bg: ['#5aa8d8', '#0e2848'], rim: '#d0f8ff', head: 'orc', skin: '#7aa4c4', skinS: '#3c5c84', body: 'bare', straps: true, fur: '#e8eef8', eyes: '#3ae0ff', hair: '#e8f0fa', gear: 'axe', blade: '#a8e4ff', scar: true, air: 'snow', after: (cv) => { const c = { hair: '#dfeaf6' }; B(cv, blob([[108, 62, 1], [104, 34], [128, 6, 1], [152, 34], [148, 62, 1], [128, 54]]), HAIR(c.hair, 128, 90), { w: 10 }); } },
  frost_witch: { bg: ['#4a78d8', '#0c1444'], rim: '#b8e8ff', fem: true, skin: '#c4dcf0', skinS: '#6484b8', hair: '#f0f6ff', browC: '#8aa4cc', hairS: 'long', body: 'robe', cloth: '#3a4c9c', collar: '#c8e4f8', gem: '#7ae8ff', eyes: '#3ac8ff', stern: true, hatS: 'witch', hat: '#3c4a94', gear: 'staff', orb: '#8ae8ff', orbSnow: true, blushC: '#6a7ad8', lips: '#5a6ac8', air: 'snow' },
  cmdr_ice: { bg: ['#5ab8e8', '#0c2458'], rim: '#e0ffff', fem: true, skin: '#d4e8f6', skinS: '#6e96c4', hair: '#eaf4ff', browC: '#7a9ccc', hairS: 'long', body: 'robe', cloth: '#2c6cb8', collar: '#e0f4ff', gem: '#4ac8ff', stern: true, eyes: '#2ab0ff', high: true, collarC: '#5aa0dc', hatS: 'ice', gear: 'orbfront', orb: '#6ad8ff', blushC: '#6a8ae0', lips: '#3f6ac0', air: 'snow' },
  // ---- кузни
  lava_golem: { bg: ['#d8501a', '#2c0806'], rim: '#ffb03a', head: 'stone', skin: '#6a5458', skinS: '#2c2026', body: 'plate', metal: '#6a5458', emblem: 'gem', gem: '#ff7a1e', glowEye: '#ffb02a', lava: true, air: 'ember' },
  imp: { bg: ['#c87a24', '#30100a'], rim: '#ffd85a', head: 'devil', skin: '#e8763a', skinS: '#983418', body: 'bare', straps: false, eyes: '#ffe04a', slit: true, horns: 'small', horn: '#6a3a2a', gear: 'trident', after: (cv) => { peak(cv, '#5a1c1c', true); for (const s of [1, -1]) HORN.small(cv, { horn: '#6a3a2a' }, s); }, air: 'ember' },
  demon: { bg: ['#b02424', '#240408'], rim: '#ff8a3a', head: 'devil', skin: '#c83a34', skinS: '#6a121c', body: 'bare', straps: true, glowEye: '#ffc83a', horns: 'ram', horn: '#5a4650', wing: '#7a1c24', after: (cv) => { peak(cv, '#2c1016'); for (const [x, y, q, h] of [[128, 172, 180, 30], [112, 166, 196, 20], [144, 166, 164, 20]]) B(cv, at(poly([[-6, 4], [0, -h], [6, 4]]), x, y, q), '#e8c8a0', { w: 5, line: 2.4 }); }, air: 'ember' },
  cmdr_fire: { bg: ['#e8641a', '#38080a'], rim: '#ffd04a', skin: '#c87850', skinS: '#6e3020', hair: '#ff7a1e', beard: 'long', beardC: '#f0581a', braid: true, body: 'plate', metal: '#5e5664', emblem: 'gem', gem: '#ff8a2a', hatS: 'forge', helm: '#5e5868', glowEye: '#ffc84a', gear: 'hammer', hot: true, noEars: true, stern: true, blush: 0, air: 'ember' },
  // ---- болото
  swamp_orc: { bg: ['#7a8a34', '#1a2009'], rim: '#d8ff6a', head: 'orc', skin: '#8a9a4a', skinS: '#4a5524', body: 'leather', cloth: '#5a5030', pad: '#5c6a30', eyes: '#f0d82a', gear: 'club', air: 'spore', scar: true, after: (cv) => { B(cv, blob([[74, 92, 1], [74, 66], [92, 46], [128, 38], [164, 46], [182, 66], [180, 94, 1], [172, 80], [164, 88], [156, 72], [146, 78], [138, 66], [128, 76], [118, 66], [108, 80], [98, 72], [90, 90], [82, 78]]), (x, y) => shade(hex('#5a9a34'), 0.62 + A.fbm(x * 0.14, y * 0.14, 3, 5) * 0.72), { w: 9, line: 2.8, h: 1 }); for (const [x, y, k] of [[112, 34, 1], [140, 30, 1.2]]) { B(cv, rrect(x, y + 6, 7 * k, 15 * k, 3), '#e8dcc0', { w: 3, line: 2.2 }); B(cv, blob([[x - 14 * k, y], [x - 8 * k, y - 12 * k], [x + 8 * k, y - 12 * k], [x + 14 * k, y]]), '#c86ad8', { w: 5, line: 2.4 }); } } },
  swamp_witch: { bg: ['#4a9a5a', '#0c2416'], rim: '#b8ff8a', fem: true, skin: '#a8c87a', skinS: '#587a40', hair: '#2c4a34', hairS: 'long', body: 'robe', cloth: '#3e4a2c', collar: '#7a5aa0', gem: '#c86aff', eyes: '#d84ae8', stern: true, hatS: 'witch', hat: '#3c4a34', shroom: true, gear: 'cane', orb: '#b06aff', lips: '#6a3a7a', blushC: '#4a7a3a', air: 'spore' },
  cmdr_hag: { bg: ['#6a9a2c', '#17240a'], rim: '#e0ff6a', head: 'goblin', skin: '#98ae6a', skinS: '#526434', hair: '#c8ccb8', hairS: null, body: 'robe', cloth: '#4c3c5c', collar: '#5c7a34', gem: '#a8ff4a', eyes: '#ff6a2a', slit: true, wart: true, ring: true, hatS: 'hood', hood: '#54426a', gear: 'cane', orb: '#a8ff4a', air: 'spore', after: (cv) => { for (const s of [1, -1]) B(cv, curve([128 + s * 40, 70], [128 + s * 58, 110], [128 + s * 44, 150], [128 + s * 58, 206], t => 8 - t * 6), HAIR('#c8ccb8', 128, 0), { w: 6, line: 2.4 }); } },
  // ---- замок
  guard: { bg: ['#8a94b0', '#1c2034'], rim: '#cfe0ff', skin: '#e8b48c', skinS: '#a06a48', hair: '#6a4a2c', body: 'plate', metal: '#8a94aa', emblem: 'cross', hatS: 'kettle', helm: '#9aa4ba', beard: 'stubble', gear: 'shield', shieldC: '#a8322c', stern: true, eyes: '#5a6a7a' },
  bandit: { bg: ['#9a6a3a', '#26140a'], rim: '#ffd08a', skin: '#d89a6e', skinS: '#8a5232', hair: '#3a2418', body: 'leather', cloth: '#5a3a28', pad: '#4a4048', mask: '#8a2a26', hatS: 'bandana', hat: '#3a4a6a', gear: 'sword', stern: true, eyes: '#8a6a2a', scar: true },
  crossbow: { bg: ['#5a8a8a', '#0e2224'], rim: '#a8fff0', skin: '#ecc096', skinS: '#a87250', hair: '#8a5a2c', body: 'leather', cloth: '#3e6468', pad: '#6a4a2c', hatS: 'cap', hat: '#7a5230', gear: 'crossbow', beard: 'goatee', eyes: '#4a7a6a', stern: true },
  dark_knight: { bg: ['#7a3448', '#14060e'], rim: '#ff6a5a', body: 'plate', metal: '#4c4a5c', emblem: 'skull', hatS: 'greathelm', helm: '#56546a', horn: '#3e3a48', glowEye: '#ff4a2a', gear: 'sword', blade: '#8a7a9a', bladeGlow: '#ff4a3a', cape: '#5a1424' },
  cmdr_baron: { bg: ['#b8843c', '#301808'], rim: '#ffe6a0', skin: '#f0bc98', skinS: '#b06c50', hair: '#3a2a28', body: 'leather', cloth: '#8a1e34', pad: '#d8a23c', shirt: '#fff6e8', hairS: 'slick', curl: true, beard: 'goatee', high: true, collarC: '#6a1428', eyes: '#4a6a3a', stern: true, gear: 'sword', gem: '#4ac86a', after: (cv) => { B(cv, minus(circle(148.5, 113, 18.5), circle(148.5, 113, 14.5)), GOLD(94, 132), { w: 3, line: 1.6, spec: 0.8 }); cv.paint(curve([166, 118], [178, 140], [170, 176], [176, 204], 1), solid(hex('#ffd66a'))); cv.paint(capsule(140, 106, 146, 101, 1.6), withAlpha([1, 1, 1], 0.8)); for (const [y, w] of [[232, 30], [214, 24], [198, 17]]) { B(cv, blob([[128 - w * 0.5, y - 16], [128 + w * 0.5, y - 16], [128 + w, y + 10], [128 + w * 0.62, y + 6], [128 + w * 0.34, y + 14], [128, y + 8], [128 - w * 0.34, y + 14], [128 - w * 0.62, y + 6], [128 - w, y + 10]]), (px, py) => shade(hex('#fffaf0'), 0.86 + 0.14 * Math.cos((px - 128) * 0.42)), { w: 6, line: 2 }); } B(cv, circle(128, 188, 8), '#4ac86a', { w: 8, line: 2.4, spec: 1 }); } },
  // ---- храм и трон
  cultist: { bg: ['#8a2a7a', '#1c061e'], rim: '#ff7ae0', skin: '#5a3a62', skinS: '#1c0e24', warm: '#6a4470', body: 'robe', cloth: '#4a1e4e', collar: '#8a2a4a', gem: '#ff4a8a', hatS: 'hood', hood: '#5a2460', glowEye: '#ff5aa8', gear: 'dagger', bladeGlow: '#ff5aa8', blush: 0, shadow: '#1a0a1e', mask: '#2c1436', hair: '#1c0c20', after: (cv) => { const q = union(minus(circle(128, 80, 8), circle(128, 80, 5.6)), capsule(128, 62, 128, 98, 1.3), capsule(113, 80, 143, 80, 1.3)), v = union(capsule(116, 152, 128, 164, 1.5), capsule(140, 152, 128, 164, 1.5), capsule(128, 142, 128, 164, 1.5)); for (const z of [q, v]) { glow(cv, z, '#ff4a9a', 9, 0.9); cv.paint(z, solid(hex('#ffd0e8'))); } } },
  gargoyle: { bg: ['#6a6ab0', '#10102a'], rim: '#a8b8ff', head: 'devil', skin: '#8488a0', skinS: '#40445e', body: 'bare', straps: false, glowEye: '#8ad0ff', horns: 'up', horn: '#6a6c84', wing: '#5c607c', after: (cv) => { peak(cv, '#5a5e78', true); for (const q of [[[92, 74, 0.5], [100, 82, 1.8], [96, 92, 0.5]], [[156, 62, 0.5], [150, 76, 1.8], [158, 86, 0.5]], [[60, 226, 0.6], [76, 236, 2.2], [72, 252, 0.8]], [[190, 214, 0.6], [180, 230, 2], [188, 246, 0.8]]]) { cv.paint(at(stroke(q), 1, 1), withAlpha([1, 1, 1], 0.3)); cv.paint(stroke(q), solid(hex('#1c1c2e'))); } } },
  cmdr_priest: { bg: ['#7a3ac8', '#14062c'], rim: '#e08aff', skin: '#d8c4d0', skinS: '#80608c', hair: '#e8e0f0', body: 'robe', cloth: '#3c1c64', collar: '#c89a3a', gem: '#ff4ae0', high: true, collarC: '#6a2a9a', hatS: 'mitre', hat: '#4a2280', glowEye: '#f06aff', gear: 'book', bookC: '#4a1c6a', stern: true, under: '#5a3a7a', wrinkles: true, beard: 'goatee', blush: 0, air: 'star' },
  cmdr_lich: { bg: ['#3a9a8a', '#06201e'], rim: '#8affe0', head: 'skull', skin: '#dcd8c0', skinS: '#7a7c68', body: 'robe', cloth: '#2c3a4c', collar: '#4a7a6a', gem: '#4affc0', high: true, collarC: '#34485c', hatS: 'iron', helm: '#6a7488', glowEye: '#4affc0', gear: 'staff', orb: '#4affc0', staffC: '#5a5868', cape: '#1c2c38', air: 'spore' },
  cmdr_king: { bg: ['#a8283a', '#12040c'], rim: '#ff7a4a', skin: '#c8b0a4', skinS: '#6e4c50', hair: '#b8b4c0', hairS: 'long', beard: 'long', beardC: '#c4c0cc', body: 'plate', metal: '#4e4a60', emblem: 'skull', fur: '#d8d0cc', cape: '#6a1020', hatS: 'iron', helm: '#565068', gem: '#ff3a2a', glowEye: '#ff5a2a', gear: 'sword', blade: '#a890b8', bladeGlow: '#ff3a3a', stern: true, blush: 0, under: '#5a2a3a', air: 'ember' },
};
module.exports = function register(make) { Object.keys(LIST).forEach((id, i) => make('heroes', id, 256, 256, cv => drawBust(cv, LIST[id], i))); };
Object.assign(module.exports, { LIST, drawBust, figure, HAIR, METAL, CLOTH, GOLD_G: GOLD, B, G });
