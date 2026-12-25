'use strict';
// Эффекты. Белые рисунки (glow, rays, smoke, confetti, dot, beam, ring, spark) красит код.
const A = require('./kit');
const { solid, hex, rrect, circle, ellipse, capsule, poly, mix, tint, shade, withAlpha, clamp, softPaint, at, blob, stroke, both, minus, grow, bevel, glow, grad, radial } = A;
const PI = Math.PI;
const field = (cv, f) => cv.each([0, 0, cv.w, cv.h], (x, y, dx, dy) => { const a = f(x, y); if (a > 0.003) cv.put(dx, dy, 1, 1, 1, Math.min(1, a)); });
const sm = (t) => { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); };

function burst(cv, c1, c2, c3) {
  const C = 64;
  glow(cv, circle(C, C, 14), c2, 48, 0.75);
  const r = A.rng(6), long = [], short = [];
  for (let i = 0; i < 12; i++) { const a = i * PI / 6 + (r() - 0.5) * 0.16, L = i % 2 ? 36 + r() * 8 : 52 + r() * 9; (i % 2 ? short : long).push(at(poly([[0, -6], [L, 0], [0, 6], [-6, 0]]), C, C, a * 180 / PI)); }
  for (const s of short) cv.paint(s, solid(hex(c2)));
  for (const s of long) cv.paint(s, radial(C, C, 62, c1, c2, 1.2));
  for (const s of long) cv.paint(both(grow(s, -2), circle(C, C, 46)), radial(C, C, 40, '#ffffff', c1));
  softPaint(cv, circle(C, C, 17), hex(c1), 11, 1); softPaint(cv, circle(C, C, 9), [1, 1, 1], 8, 1);
  for (let i = 0; i < 12; i++) { const a = r() * 2 * PI, d = 36 + r() * 20; cv.paint(circle(C + Math.cos(a) * d, C + Math.sin(a) * d, 1 + r() * 1.8), solid(hex(i % 2 ? c3 : '#ffffff'))); }
}
function comet(cv) { // голова справа, хвост влево
  const tail = (c, w, x0, seed, a) => { for (let i = 0; i < 3; i++) { const o = (i - 1) * w * 0.55, y1 = 32 + o + (A.hash2(i, seed, 1) - 0.5) * 6; cv.paint(A.curve([98, 32 + o * 0.7], [70, 32 + o * 1.3], [44, y1 - 4 + i * 4], [x0 + i * 9, y1], t => w * Math.pow(1 - t, 1.15) * 0.62 + 0.4, 14), withAlpha(hex(c), a)); } };
  glow(cv, stroke([[96, 32, 16], [26, 32, 2]]), '#ff6a1a', 15, 0.6);
  tail('#d8320c', 21, 8, 3, 0.95); tail('#ff8418', 15, 24, 5, 1); tail('#ffd23e', 9, 44, 7, 1);
  bevel(cv, circle(98, 32, 21), { color: radial(102, 30, 24, '#fff6b0', '#f0651a', 1.2), w: 9, h: 0.6, amb: 0.75, spec: 0.2 });
  softPaint(cv, circle(101, 31, 10), hex('#fffbe0'), 8, 1);
  for (const [x, y, r] of [[30, 12, 1.8], [52, 8, 2.4], [18, 46, 1.5], [44, 55, 2.2], [70, 58, 1.6]]) cv.paint(circle(x, y, r), solid(hex('#ffc84a')));
}
function orb(cv) {
  glow(cv, circle(48, 48, 22), '#a45cff', 25, 0.9);
  bevel(cv, circle(48, 48, 25), { color: radial(41, 38, 36, '#f0d4ff', '#5a1cb0', 0.9), w: 12, h: 0.9, amb: 0.7, spec: 0.8, line: 2, lineC: '#2a0c4a', rim: '#ff9af8' });
  for (const [r, a, l] of [[17, 0.4, 2.2], [11, 2.8, 2.4]]) { const p = []; for (let i = 0; i <= 14; i++) { const t = a + l * i / 14, q = r * (1 - i / 22); p.push([48 + Math.cos(t) * q, 48 + Math.sin(t) * q, 2 * Math.sin(PI * i / 14) + 0.2]); } cv.paint(stroke(p), withAlpha([1, 1, 1], 0.75)); }
  const o = minus(at(ellipse(0, 0, 41, 12), 48, 48, -24), at(ellipse(0, 0, 38.4, 9.8), 48, 48, -24));
  cv.each(o.bbox, (x, y, dx, dy) => { const c = clamp(0.5 - o.d(x, y), 0, 1), u = (x - 48) * Math.sin(24 * PI / 180) + (y - 48) * Math.cos(24 * PI / 180); if (c > 0 && (u > 0 || Math.hypot(x - 48, y - 48) > 26)) cv.put(dx, dy, 0.92, 0.8, 1, c * 0.95); });
  A.sparkle(cv, 38, 36, 12, '#ffffff'); A.sparkle(cv, 78, 24, 8, '#e8c8ff'); A.sparkle(cv, 20, 70, 7, '#e8c8ff');
}

module.exports = function register(make) {
  const raw = { raw: true };
  make('ui', 'fx_glow', 128, 128, cv => field(cv, (x, y) => { const r = Math.hypot(x - 64, y - 64) / 63; return r < 1 ? Math.pow(1 - r, 2) * 0.95 : 0; }));
  make('ui', 'fx_dot', 32, 32, cv => field(cv, (x, y) => { const r = Math.hypot(x - 16, y - 16) / 15.5; return r < 1 ? sm((1 - r) * 1.5) : 0; }), raw);
  make('ui', 'fx_halo', 128, 128, cv => { const s = rrect(64, 64, 74, 74, 16); field(cv, (x, y) => { const d = s.d(x, y); return d <= 0 ? 0.95 : 0.95 * Math.pow(clamp(1 - d / 26, 0, 1), 2); }); });
  make('ui', 'fx_ring', 64, 64, cv => field(cv, (x, y) => { const r = Math.hypot(x - 32, y - 32), d = r - 26.5; return clamp(1.6 - Math.abs(d) / 1.6, 0, 1) + (d < 0 ? 0.55 * Math.pow(clamp(1 + d / 13, 0, 1), 2) : 0.5 * clamp(1 - d / 5, 0, 1)); }), raw);
  make('ui', 'fx_spark', 64, 64, cv => { glow(cv, circle(32, 32, 4), '#ffe9a8', 24, 0.7); cv.paint(A.spark4(32, 32, 30, 0.13), solid(hex('#fff2c4'))); cv.paint(at(A.spark4(0, 0, 14, 0.2), 32, 32, 45), solid(hex('#fff2c4'))); softPaint(cv, circle(32, 32, 5), [1, 1, 1], 4, 1); }, raw);
  make('ui', 'fx_flame', 64, 64, cv => A.flame(cv, 32, 40, 0, 0.68, { glow: 13, glowA: 0.45 }), raw);
  make('ui', 'fx_ember', 24, 24, cv => { glow(cv, circle(12, 12, 1.5), '#ff7a1e', 10, 0.9); softPaint(cv, circle(12, 12, 3.2), hex('#ffd66a'), 2, 1); cv.paint(circle(12, 12, 1.6), solid([1, 1, 1, 1])); }, raw);
  make('ui', 'fx_crack', 64, 64, cv => {
    const main = [[12, 5, 0.6], [22, 17, 3], [18, 27, 3.6], [34, 36, 3.8], [28, 46, 3], [42, 60, 0.6]], br = [[[22, 17, 2], [36, 14, 1.2], [46, 6, 0.4]], [[18, 27, 2], [6, 34, 0.4]], [[34, 36, 2.2], [48, 34, 1.4], [58, 40, 0.4]], [[28, 46, 1.8], [15, 54, 0.4]]];
    const s = A.union(...[main, ...br].map(stroke)); cv.paint(at(grow(s, 0.8), 1.4, 1.6), withAlpha(hex('#fff2d8'), 0.95)); cv.paint(grow(s, 0.4), solid(hex('#1a1220')));
  }, raw);
  make('ui', 'fx_comet', 128, 64, comet, raw);
  make('ui', 'fx_burst', 128, 128, cv => burst(cv, '#fff0a0', '#ff9a1e', '#ffc83a'), raw);
  make('ui', 'fx_burst_blue', 128, 128, cv => burst(cv, '#d8f4ff', '#3c9cff', '#8ad4ff'), raw);
  make('ui', 'fx_slash', 128, 128, cv => { // след клинка: дуга, толстая к концу удара
    const p = (k, r) => { const l = []; for (let i = 0; i <= 28; i++) { const t = i / 28, a = (-112 + 142 * t) * PI / 180; l.push([42 + Math.cos(a) * r, 80 + Math.sin(a) * r, k * Math.pow(Math.sin(PI * Math.pow(t, 1.5)), 0.85) + 0.2]); } return stroke(l); };
    glow(cv, p(9, 60), '#ffb040', 13, 0.75); cv.paint(p(9, 60), solid(hex('#ffd878'))); cv.paint(p(5.4, 62.4), solid(hex('#fff6d8'))); cv.paint(p(2.6, 64), solid([1, 1, 1, 1]));
    for (const [x, y, r] of [[112, 34, 9], [92, 14, 6], [116, 104, 6]]) A.sparkle(cv, x, y, r, '#fff0b0');
  }, raw);
  make('ui', 'fx_orb', 96, 96, orb, raw);
  make('ui', 'fx_rays', 256, 256, cv => field(cv, (x, y) => {
    const r = Math.hypot(x - 128, y - 128) / 127; if (r >= 1) return 0;
    const a = (Math.atan2(y - 128, x - 128) / (2 * PI) + 1) % 1; let v = 0;
    for (const [n, p, k, o] of [[12, 2.4, 0.75, 0], [18, 5, 0.42, 0.013]]) { const u = (a + o) * n, i = Math.floor(u) % n, f = u - Math.floor(u); v += k * Math.pow(Math.sin(f * PI), p) * (0.6 + 0.4 * A.hash2(i, n, 4)); }
    return v * Math.pow(1 - r, 0.9) * sm(r * 5) + 0.6 * Math.pow(clamp(1 - r * 2.4, 0, 1), 2);
  }), raw);
  make('ui', 'fx_smoke', 96, 96, cv => field(cv, (x, y) => {
    const dx = x - 48, dy = y - 48, r = Math.hypot(dx, dy) / 46, n = A.fbm(x / 21, y / 21, 4, 14);
    return 0.85 * sm((1 - r) * 1.5 + (n - 0.55) * 1.5) * clamp((1 - r) * 5, 0, 1);
  }), raw);
  make('ui', 'fx_confetti', 24, 24, cv => { const s = at(rrect(0, 0, 11, 18, 2.5), 12, 12, 24); cv.paint(s, (x, y) => { const v = x + y * 0.45 > 17.4 ? 0.78 : 1; return [v, v, v, 1]; }); }, raw);
  make('ui', 'fx_beam', 64, 256, cv => field(cv, (x, y) => {
    const u = Math.abs(x - 32) / 31, e = sm(y / 40) * sm((256 - y) / 40), n = 1;
    return u < 1 ? e * (0.62 * Math.pow(1 - u, 1.7) * n + 0.85 * Math.exp(-u * u * 38)) : 0;
  }), raw);
  make('ui', 'fx_shard', 32, 48, cv => {
    const p = [[15, 3], [27, 17], [21, 44], [6, 27]]; cv.paint(grow(poly(p), 1.4), solid(hex('#20303f')));
    const F = (q, c) => cv.paint(poly(q), solid(hex(c)));
    F(p, '#a8c8e4'); F([[15, 3], [16, 20], [6, 27]], '#f4fbff'); F([[15, 3], [27, 17], [16, 20]], '#c4dcf0'); F([[27, 17], [21, 44], [16, 20]], '#6f94b8'); F([[6, 27], [16, 20], [21, 44]], '#94b6d6');
  }, raw);
  make('ui', 'card_shadow', 220, 290, cv => { const s = rrect(110, 145, 168, 238, 20); field(cv, () => 0); cv.each([0, 0, 220, 290], (x, y, dx, dy) => { const a = 0.8 * Math.pow(sm(1 - (s.d(x, y) + 6) / 31), 1.2); if (a > 0.003) cv.put(dx, dy, 0, 0, 0, a); }); });
};
