'use strict';
// Набор художника: объёмные формы, свечение, шум, операции над формами и готовые предметы
// (меч, щит, пламя, самоцвет…). Из него собраны значки, карты, портреты, герб и иконка.
const K = require('./core');
const { clamp, lerp, hex, mix, circle, ellipse, rrect, capsule, poly, ring, softPaint } = K;

const PI = Math.PI;
const norm3 = (v) => { const l = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0] / l, v[1] / l, v[2] / l]; };
const LIGHT = norm3([-0.5, -0.75, 0.75]);
const col = (c) => typeof c === 'string' ? hex(c) : c;

// ---------------------------------------------------------------- случайность и шум
function rng(seed) {
  let s = (seed * 7919 + 13) % 2147483647;
  return () => (s = s * 16807 % 2147483647) / 2147483647;
}
function hash2(x, y, s) {
  let h = (x * 374761393 + y * 668265263 + s * 144269504) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967295;
}
function noise(x, y, s = 0) {
  const x0 = Math.floor(x), y0 = Math.floor(y);
  let fx = x - x0, fy = y - y0;
  fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy);
  return lerp(lerp(hash2(x0, y0, s), hash2(x0 + 1, y0, s), fx), lerp(hash2(x0, y0 + 1, s), hash2(x0 + 1, y0 + 1, s), fx), fy);
}
function fbm(x, y, oct = 4, s = 0) {
  let v = 0, a = 0.5, n = 0;
  for (let i = 0; i < oct; i++) { v += noise(x, y, s + i * 17) * a; n += a; a *= 0.5; x *= 2.03; y *= 2.03; }
  return v / n;
}

// ---------------------------------------------------------------- операции над формами
const bb = (list, pad = 0) => [
  Math.min(...list.map(s => s.bbox[0])) - pad, Math.min(...list.map(s => s.bbox[1])) - pad,
  Math.max(...list.map(s => s.bbox[2])) + pad, Math.max(...list.map(s => s.bbox[3])) + pad];
const union = (...l) => ({ bbox: bb(l), d: (x, y) => { let d = 1e9; for (const s of l) d = Math.min(d, s.d(x, y)); return d; } });
function smooth(k, ...l) { // слияние с плавным стыком
  return { bbox: bb(l, k / 2), d: (x, y) => {
    let d = l[0].d(x, y);
    for (let i = 1; i < l.length; i++) {
      const e = l[i].d(x, y), h = clamp(0.5 + 0.5 * (e - d) / k, 0, 1);
      d = lerp(e, d, h) - k * h * (1 - h);
    }
    return d;
  } };
}
const minus = (a, ...l) => ({ bbox: a.bbox, d: (x, y) => { let d = a.d(x, y); for (const s of l) d = Math.max(d, -s.d(x, y)); return d; } });
const both = (a, b) => ({ bbox: [Math.max(a.bbox[0], b.bbox[0]), Math.max(a.bbox[1], b.bbox[1]), Math.min(a.bbox[2], b.bbox[2]), Math.min(a.bbox[3], b.bbox[3])], d: (x, y) => Math.max(a.d(x, y), b.d(x, y)) });
const grow = (s, r) => ({ bbox: [s.bbox[0] - r, s.bbox[1] - r, s.bbox[2] + r, s.bbox[3] + r], d: (x, y) => s.d(x, y) - r });
// перенос, поворот (градусы) и масштаб вокруг начала координат формы
function at(s, x, y, deg = 0, k = 1) {
  const a = deg * PI / 180, co = Math.cos(a), si = Math.sin(a), b = s.bbox;
  const pts = [[b[0], b[1]], [b[2], b[1]], [b[0], b[3]], [b[2], b[3]]].map(([u, v]) => [x + (u * co - v * si) * k, y + (u * si + v * co) * k]);
  return {
    bbox: [Math.min(...pts.map(p => p[0])) - 1, Math.min(...pts.map(p => p[1])) - 1, Math.max(...pts.map(p => p[0])) + 1, Math.max(...pts.map(p => p[1])) + 1],
    d: (px, py) => { const u = (px - x) / k, v = (py - y) / k; return s.d(u * co + v * si, -u * si + v * co) * k; },
  };
}
// лента вдоль ломаной или кривой: точки [x, y, r]
function stroke(pts) {
  const l = [];
  for (let i = 0; i < pts.length - 1; i++) {
    const [x1, y1, r1] = pts[i], [x2, y2, r2] = pts[i + 1];
    const dx = x2 - x1, dy = y2 - y1, len2 = Math.max(1e-6, dx * dx + dy * dy), R = Math.max(r1, r2);
    l.push({ bbox: [Math.min(x1, x2) - R - 2, Math.min(y1, y2) - R - 2, Math.max(x1, x2) + R + 2, Math.max(y1, y2) + R + 2],
      d: (x, y) => { const t = clamp(((x - x1) * dx + (y - y1) * dy) / len2, 0, 1); return Math.hypot(x - x1 - dx * t, y - y1 - dy * t) - lerp(r1, r2, t); } });
  }
  return union(...l);
}
// кубическая кривая с толщиной по функции w(t)
function curve(p0, p1, p2, p3, w, n = 14) {
  const pts = [];
  for (let i = 0; i <= n; i++) {
    const t = i / n, u = 1 - t;
    const f = (k) => u * u * u * p0[k] + 3 * u * u * t * p1[k] + 3 * u * t * t * p2[k] + t * t * t * p3[k];
    pts.push([f(0), f(1), typeof w === 'function' ? w(t) : w]);
  }
  return stroke(pts);
}
// замкнутая плавная форма через точки (Катмулл — Ром)
function blob(points, n = 6) {
  const out = [], m = points.length;
  for (let i = 0; i < m; i++) {
    const a = points[(i + m - 1) % m], b = points[i], c = points[(i + 1) % m], d = points[(i + 2) % m];
    if (b[2] === 1) { out.push([b[0], b[1]]); } // [x, y, 1] — острый угол
    for (let j = b[2] === 1 ? 1 : 0; j < n; j++) {
      const t = j / n, t2 = t * t, t3 = t2 * t;
      const f = (k) => {
        const m1 = b[2] === 1 ? (c[k] - b[k]) * 0.5 : (c[k] - a[k]) * 0.5;
        const m2 = c[2] === 1 ? (c[k] - b[k]) * 0.5 : (d[k] - b[k]) * 0.5;
        return (2 * t3 - 3 * t2 + 1) * b[k] + (t3 - 2 * t2 + t) * m1 + (-2 * t3 + 3 * t2) * c[k] + (t3 - t2) * m2;
      };
      out.push([f(0), f(1)]);
    }
  }
  return poly(out);
}

// ---------------------------------------------------------------- свет
// ореол вокруг формы
function glow(cv, shape, color, r, a = 1, mode = 'over') {
  const c = col(color), b = shape.bbox;
  cv.each([b[0] - r, b[1] - r, b[2] + r, b[3] + r], (x, y, dx, dy) => {
    const d = shape.d(x, y);
    const k = d <= 0 ? 1 : d >= r ? 0 : Math.pow(1 - d / r, 2.4);
    if (k > 0.002) cv.put(dx, dy, c[0], c[1], c[2], a * k, mode);
  });
}
// Объёмная форма: скруглённый край шириной w, свет слева сверху, отражённый свет снизу справа.
//   color — цвет или (x, y) → цвет; amb/dif/spec/gloss — свет; h — крутизна края;
//   rim — цвет отражённого света; line — тёмный контур, px; lineC — его цвет; metal — полосы отражения
function bevel(cv, shape, o = {}) {
  const w = o.w || 8, h = o.h === undefined ? 1.3 : o.h;
  const amb = o.amb === undefined ? 0.42 : o.amb, dif = o.dif === undefined ? 0.75 : o.dif;
  const spec = o.spec === undefined ? 0.45 : o.spec, gloss = o.gloss || 22;
  const L = o.light || LIGHT, H = norm3([L[0], L[1], L[2] + 1]);
  const rim = o.rim ? col(o.rim) : null, rimA = o.rimA === undefined ? 0.55 : o.rimA;
  const base = typeof o.color === 'function' ? o.color : (() => { const c = col(o.color || '#888888'); return () => c; })();
  if (o.line) cv.paint(grow(shape, o.line), K.solid(col(o.lineC || '#120d16')), o.a || 1);
  const e = 0.6, s = cv.s;
  cv.each(shape.bbox, (x, y, dx, dy) => {
    const d = shape.d(x, y);
    const cov = clamp(0.5 - d * s, 0, 1);
    if (cov <= 0.002) return;
    const c = base(x, y);
    const t = clamp(-d / w, 0, 1);
    const slope = h * (1 - t) * (o.flat ? 1 : (1 - t * 0.4));
    let nx = 0, ny = 0;
    if (slope > 0.001) {
      nx = (shape.d(x + e, y) - shape.d(x - e, y)) / (2 * e) * slope;
      ny = (shape.d(x, y + e) - shape.d(x, y - e)) / (2 * e) * slope;
    }
    const l = Math.hypot(nx, ny, 1);
    nx /= l; ny /= l; const nz = 1 / l;
    let li = amb + dif * Math.max(0, nx * L[0] + ny * L[1] + nz * L[2]) / Math.max(0.6, L[2]);
    if (o.metal) li += o.metal * Math.sin((ny * 2.2 + nx * 0.8) * 3.1 + (y / cv.h) * 2);
    const sp = spec * Math.pow(Math.max(0, nx * H[0] + ny * H[1] + nz * H[2]), gloss) * (slope > 0.05 || o.flatSpec ? 1 : 0.15);
    let r = c[0] * li + sp, g = c[1] * li + sp, b = c[2] * li + sp;
    if (rim) {
      const k = Math.pow(clamp(nx * 0.62 + ny * 0.62, 0, 1), 1.6) * rimA;
      r += rim[0] * k; g += rim[1] * k; b += rim[2] * k;
    }
    cv.put(dx, dy, clamp(r, 0, 1), clamp(g, 0, 1), clamp(b, 0, 1), cov * (c[3] === undefined ? 1 : c[3]) * (o.a || 1), o.mode);
  });
}
// лучи из точки: n лучей, плавные, с неровной яркостью
function rays(cv, cx, cy, n, color, a, o = {}) {
  const c = col(color), r1 = o.r || Math.hypot(cv.w, cv.h), seed = o.seed || 3, tw = o.twist || 0;
  cv.each([cx - r1, cy - r1, cx + r1, cy + r1], (x, y, dx, dy) => {
    const r = Math.hypot(x - cx, y - cy);
    if (r > r1) return;
    const an = (Math.atan2(y - cy, x - cx) / (2 * PI) + 1 + (o.rot || 0) + tw * r / r1) * n;
    const i = Math.floor(an) % n, f = an - Math.floor(an);
    const k = Math.pow(Math.sin(f * PI), o.sharp || 3) * (0.45 + 0.55 * hash2(i, seed, 1));
    const fall = Math.pow(1 - r / r1, o.fall || 1) * clamp(r / (o.r0 || 1), 0, 1);
    if (k * fall > 0.004) cv.put(dx, dy, c[0], c[1], c[2], a * k * fall, o.mode || 'over');
  });
}
function spark4(cx, cy, r, k = 0.16) {
  const p = [];
  for (let i = 0; i < 8; i++) { const a = i * PI / 4, q = i % 2 ? r * k : r; p.push([cx + Math.cos(a) * q, cy + Math.sin(a) * q]); }
  return poly(p);
}
function sparkle(cv, x, y, r, color, a = 1, mode) {
  glow(cv, circle(x, y, r * 0.14), color, r * 0.9, a * 0.6, mode);
  cv.paint(spark4(x, y, r, 0.12), K.solid([1, 1, 1, 1]), a, mode);
}
// россыпь мягких частиц: f(r) → [x, y, size, alpha]
function particles(cv, n, seed, color, f, mode) {
  const r = rng(seed), c = col(color);
  for (let i = 0; i < n; i++) {
    const [x, y, s, a] = f(r, i);
    glow(cv, circle(x, y, s * 0.35), c, s * 1.6, a * 0.7, mode);
    cv.paint(circle(x, y, s * 0.42), K.solid(K.tint(c, 0.6)), a, mode);
  }
}

// ---------------------------------------------------------------- цвета материалов
const GOLDC = (y0, y1) => ((x, y) => {
  const t = clamp((y - y0) / Math.max(1, y1 - y0), 0, 1);
  return t < 0.45 ? mix(hex('#fff0b8'), hex('#f0bc48'), t / 0.45) : mix(hex('#f0bc48'), hex('#a8691a'), (t - 0.45) / 0.55);
});
const grad = (a, b, y0, y1) => { const p = col(a), q = col(b); return (x, y) => mix(p, q, clamp((y - y0) / Math.max(1, y1 - y0), 0, 1)); };
const grad3 = (a, b, c, y0, y1) => { const p = col(a), q = col(b), r = col(c); return (x, y) => { const t = clamp((y - y0) / Math.max(1, y1 - y0), 0, 1); return t < 0.5 ? mix(p, q, t * 2) : mix(q, r, t * 2 - 1); }; };
const radial = (cx, cy, r, a, b, p = 1) => { const u = col(a), v = col(b); return (x, y) => mix(u, v, Math.pow(clamp(Math.hypot(x - cx, y - cy) / r, 0, 1), p)); };

// ---------------------------------------------------------------- предметы
// Все предметы рисуются «на месте»: x, y — опорная точка, deg — поворот, k — масштаб.

// меч остриём вверх, длина 100, рукоять внизу (0,0 — гарда)
function sword(cv, x, y, deg, k, o = {}) {
  const T = (s) => at(s, x, y, deg, k);
  const L = o.len || 92, W = o.width || 9;
  const blade = T(poly([[-W, 0], [-W * 0.92, -L + W * 1.8], [0, -L], [W * 0.92, -L + W * 1.8], [W, 0]]));
  const half = T(poly([[0, 2], [0, -L], [W * 0.92, -L + W * 1.8], [W, 2]]));
  const guard = T(blob([[-26, -5], [-14, -4], [0, -7], [14, -4], [26, -5], [29, 3], [14, 5], [0, 8], [-14, 5], [-29, 3]]));
  const grip = T(rrect(0, 17, 8.5, 24, 3)), pommel = T(circle(0, 33, 7.5));
  const line = o.line === undefined ? 3 * k : o.line, lc = K.solid(col(o.lineC || '#120d16'));
  if (o.glow) glow(cv, blade, o.glow, 16 * k, o.glowA || 0.8, o.glowMode);
  for (const s of [blade, guard, grip, pommel]) cv.paint(grow(s, line), lc);
  bevel(cv, grip, { color: o.grip || '#6a3a22', w: 4 * k, h: 1.4, spec: 0.2 });
  for (let i = 0; i < 4; i++) cv.paint(T(capsule(-4, 10 + i * 5, 4, 8 + i * 5, 0.9)), K.withAlpha([0, 0, 0], 0.45));
  bevel(cv, blade, { color: o.blade || '#c4d4ea', w: W * 0.95 * k, h: 1.1, amb: 0.5, dif: 0.7, spec: 0.7, gloss: 14, metal: 0.05 });
  cv.paint(half, K.withAlpha(col(o.bladeShade || '#30486e'), 0.32));
  cv.paint(T(capsule(0, -6, 0, -L + 20, 1.1)), K.withAlpha([1, 1, 1], 0.75));
  bevel(cv, guard, { color: o.gold || '#f0b840', w: 5 * k, h: 1.5, spec: 0.8, gloss: 16 });
  bevel(cv, pommel, { color: o.gold || '#f0b840', w: 6 * k, h: 1.5, spec: 0.8 });
  gem(cv, T, 0, 0, 4.6, o.gem || '#e23a3a', k);
}
// маленький круглый самоцвет в координатах преобразования T
function gem(cv, T, x, y, r, color, k = 1) {
  cv.paint(T(circle(x, y, r + 1.4)), K.solid(hex('#3a1e06')));
  bevel(cv, T(circle(x, y, r)), { color, w: r * k, h: 1.5, amb: 0.5, spec: 0.9, gloss: 18, rim: K.tint(col(color), 0.4) });
}
// гранёный самоцвет (вертикальный), грани с разной яркостью
function crystal(cv, x, y, w, h, color, o = {}) {
  const c = col(color), hw = w / 2, hh = h / 2, y1 = y - hh * 0.38, y2 = y + hh * 0.42;
  const top = [x, y - hh], bot = [x, y + hh], a = [x - hw, y1], b = [x + hw, y1], d = [x - hw, y2], e = [x + hw, y2], m = [x - hw * 0.18, y1 + hh * 0.12], n = [x - hw * 0.18, y2 - hh * 0.06];
  const body = poly([top, b, e, bot, d, a]);
  if (o.glow) glow(cv, body, o.glowC || c, o.glow, o.glowA || 0.7);
  cv.paint(grow(body, o.line === undefined ? 2.6 : o.line), K.solid(col(o.lineC || '#120d16')));
  const F = (pts, v) => cv.paint(poly(pts), K.solid(v >= 1 ? K.tint(c, v - 1) : K.shade(c, v)));
  cv.paint(body, K.solid(c));
  F([top, a, m], 1.55); F([top, m, b], 1.12); F([a, m, n, d], 1.28); F([m, b, e, n], 0.78); F([d, n, bot], 0.86); F([n, e, bot], 0.52);
  softPaint(cv, both(body, circle(x - hw * 0.3, y - hh * 0.35, w * 0.3)), [1, 1, 1], w * 0.12, 0.35, 'atop');
  cv.paint(capsule(x - hw * 0.62, y1 + 2, x - hw * 0.62, y1 + hh * 0.45, Math.max(0.7, w * 0.04)), K.withAlpha([1, 1, 1], 0.85));
}
// геральдический щит с центром (0,0), 60×72
const shieldForm = blob([[-30, -33, 1], [-15, -31], [0, -36, 1], [15, -31], [30, -33, 1], [31, -8], [24, 16], [12, 29], [0, 37, 1], [-12, 29], [-24, 16], [-31, -8]]);
function shield(cv, x, y, deg, k, o = {}) {
  const T = (s) => at(s, x, y, deg, k);
  const out = T(shieldForm), inn = T(at(shieldForm, 0, -0.5, 0, 0.8));
  if (o.glow) glow(cv, out, o.glow, (o.glowR || 18) * k, o.glowA || 0.8, o.glowMode);
  bevel(cv, out, { color: o.edge || '#f0b840', w: 5 * k, h: 1.6, spec: 0.8, line: o.line === undefined ? 3 * k : o.line, metal: 0.08 });
  cv.paint(grow(inn, 1.2 * k), K.solid(hex('#1a1016')));
  bevel(cv, inn, { color: grad(K.tint(col(o.color || '#2f6fd0'), 0.18), K.shade(col(o.color || '#2f6fd0'), 0.62), y - 30 * k, y + 32 * k), w: 9 * k, h: 0.8, spec: 0.35 });
  if (o.cross) {
    const cc = o.crossC || '#f6d273';
    bevel(cv, both(inn, T(union(rrect(0, 0, 9, 80, 0), rrect(0, -8, 70, 9, 0)))), { color: cc, w: 3 * k, h: 1.2 });
  }
  if (o.split) cv.paint(both(inn, T(rrect(20, 0, 40, 90, 0))), K.withAlpha([0, 0, 0], 0.22));
  // стеклянный блик
  softPaint(cv, both(inn, T(ellipse(-12, -20, 15, 14))), [1, 1, 1], 8 * k, 0.28, 'atop');
}
// языки пламени: корень (0,0), вверх
const flameForm = blob([[0, -50, 1], [9, -30], [7, -19], [15, -26, 1], [21, -8], [19, 8], [10, 20], [0, 22], [-11, 20], [-20, 8], [-20, -8], [-13, -22, 1], [-8, -14], [-9, -30]]);
function flame(cv, x, y, deg, k, o = {}) {
  const T = (s, kk = 1, dy = 0) => at(s, x + Math.sin(-deg * PI / 180) * -dy * 0, y + dy * k, deg, k * kk);
  const c = o.colors || ['#d8380e', '#ff8a1e', '#ffd84a', '#fffbd8'];
  if (o.glow !== 0) glow(cv, T(flameForm), o.glowC || c[1], (o.glow || 22) * k, o.glowA || 0.55, o.glowMode);
  if (o.line) cv.paint(grow(T(flameForm), o.line), K.solid(col(o.lineC || '#2a0a06')));
  cv.paint(T(flameForm), grad(K.tint(col(c[0]), 0.05), K.shade(col(c[0]), 0.85), y - 50 * k, y + 20 * k));
  softPaint(cv, T(flameForm, 0.72, 5.5), col(c[1]), 3 * k, 1);
  softPaint(cv, T(flameForm, 0.46, 9.5), col(c[2]), 3 * k, 1);
  softPaint(cv, at(ellipse(0, 0, 6, 8), x, y + 12 * k, deg, k), col(c[3]), 4 * k, 0.95);
}
// снежинка
function snow(cv, x, y, r, color, w = 2.4, o = {}) {
  const l = [];
  for (let i = 0; i < 6; i++) {
    const a = i * PI / 3 + (o.rot || 0), ca = Math.cos(a), sa = Math.sin(a);
    l.push(capsule(x, y, x + ca * r, y + sa * r, w));
    for (const [q, len] of [[0.5, 0.34], [0.78, 0.22]]) for (const d of [-1, 1]) {
      const b = a + d * 0.95;
      l.push(capsule(x + ca * r * q, y + sa * r * q, x + ca * r * q + Math.cos(b) * r * len, y + sa * r * q + Math.sin(b) * r * len, w * 0.8));
    }
  }
  const s = union(...l);
  if (o.glow) glow(cv, s, color, o.glow, 0.6, o.mode);
  if (o.line) cv.paint(grow(s, o.line), K.solid(col(o.lineC || '#0c1a30')));
  bevel(cv, s, { color, w: w, h: 1, amb: 0.7, spec: 0.5 });
}
// монета
function coin(cv, x, y, r, o = {}) {
  const sq = o.squash || 1, e = ellipse(x, y, r, r * sq);
  if (o.depth) for (let i = o.depth; i > 0; i--) cv.paint(ellipse(x, y + i, r + (i === o.depth ? 1.6 : 0), r * sq + (i === o.depth ? 1.6 : 0)), K.solid(i === o.depth ? hex('#2a1404') : hex('#9a5f14')));
  bevel(cv, e, { color: '#f4bc3c', w: r * 0.2, h: 1.6, spec: 0.8, line: o.line === undefined ? r * 0.1 : o.line, lineC: '#2a1404' });
  const inn = ellipse(x, y, r * 0.74, r * 0.74 * sq);
  cv.paint(inn, K.solid(hex('#b8741a')));
  bevel(cv, ellipse(x + r * 0.02, y + r * 0.03, r * 0.7, r * 0.7 * sq), { color: grad('#ffd968', '#e8a028', y - r * sq, y + r * sq), w: r * 0.3, h: 0.35, spec: 0.3 });
  if (!o.plain) {
    const cr = crownForm;
    cv.paint(at(sq === 1 ? cr : cr, x + r * 0.03, y + r * 0.08 * sq, 0, r / 44), K.withAlpha(hex('#8a5410'), 0.9));
    bevel(cv, at(cr, x, y + r * 0.03 * sq, 0, r / 44), { color: '#ffe48a', w: r * 0.08, h: 1, spec: 0.4 });
  }
  softPaint(cv, both(e, ellipse(x - r * 0.35, y - r * 0.5 * sq, r * 0.4, r * 0.22 * sq)), [1, 1, 1], r * 0.18, 0.5, 'atop');
}
const crownForm = union(poly([[-24, 12], [-28, -14], [-14, -2], [0, -22], [14, -2], [28, -14], [24, 12]]), circle(-28, -16, 4), circle(0, -24, 4.4), circle(28, -16, 4), rrect(0, 14, 48, 7, 2));
function crown(cv, x, y, k, o = {}) {
  const T = (s) => at(s, x, y, o.deg || 0, k);
  if (o.glow) glow(cv, T(crownForm), o.glow, 20 * k, 0.6);
  bevel(cv, T(crownForm), { color: grad('#ffe488', '#d8901e', y - 24 * k, y + 18 * k), w: 6 * k, h: 1.3, spec: 0.9, gloss: 14, line: (o.line === undefined ? 3 : o.line) * (o.line === undefined ? k : 1), lineC: o.lineC || '#2a1404', metal: 0.06 });
  cv.paint(T(rrect(0, 10, 47, 2.2, 1)), K.withAlpha(hex('#8a5210'), 0.6));
  gem(cv, T, 0, 1, 4.4, '#e23a4a', k); gem(cv, T, -15, 5, 3, '#3a8af0', k); gem(cv, T, 15, 5, 3, '#3ac86a', k);
}
const heartForm = blob([[0, -13, 1], [8, -24], [21, -26], [31, -15], [29, 1], [17, 16], [0, 31, 1], [-17, 16], [-29, 1], [-31, -15], [-21, -26], [-8, -24]]);
const boltForm = poly([[7, -34], [-18, 5], [-3, 5], [-10, 34], [19, -8], [4, -8], [16, -34]]);
const starForm = (ro, ri, n = 5) => { const p = []; for (let i = 0; i < n * 2; i++) { const a = -PI / 2 + i * PI / n, r = i % 2 ? ri : ro; p.push([Math.cos(a) * r, Math.sin(a) * r]); } return poly(p); };
const dropForm = blob([[0, -32, 1], [9, -14], [19, 4], [17, 20], [0, 29], [-17, 20], [-19, 4], [-9, -14]]);

module.exports = {
  ...K, PI, col, rng, hash2, noise, fbm, union, smooth, minus, both, grow, at, stroke, curve, blob, glow, bevel, rays, spark4, sparkle, particles,
  GOLDC, grad, grad3, radial, sword, gem, crystal, shieldForm, shield, flameForm, flame, snow, coin, crownForm, crown, heartForm, boltForm, starForm, dropForm,
};
