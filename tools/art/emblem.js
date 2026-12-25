'use strict';
// Герб игры и иконка: щит, два меча, корона, четыре самоцвета.
const A = require('./kit');
const { solid, hex, rrect, circle, ellipse, poly, mix, shade, tint, withAlpha, clamp, softPaint, at, blob, both, minus, grow, bevel, glow, grad, grad3, radial } = A;
const PI = Math.PI;

function wing(cv, cx, cy, s, k) { // крыло из перьев за щитом
  for (let i = 5; i >= 0; i--) {
    const a = -78 + i * 21, L = 122 - i * 11;
    const f = at(blob([[0, -9], [L * 0.5, -13], [L * 0.92, -7], [L, 3, 1], [L * 0.8, 10], [L * 0.4, 12], [0, 9]]), 0, 0, a);
    const m = { bbox: [-140, -140, 140, 140], d: (x, y) => f.d(s * x, y) };
    bevel(cv, at(m, cx + s * 34 * k, cy + (12 + i * 3) * k, 0, k), { color: (x, y) => mix(hex('#fff0b8'), hex('#c07c1e'), clamp((y - cy + 110 * k) / (190 * k), 0, 1)), w: 7 * k, h: 1.3, spec: 0.7, gloss: 14, line: 3 * k, lineC: '#1c0e08' });
  }
}
function crest(cv, cx, cy, k, o = {}) {
  if (o.glow) glow(cv, circle(cx, cy - 6 * k, 70 * k), o.glow, 92 * k, 0.55);
  if (o.wings) { wing(cv, cx, cy, 1, k); wing(cv, cx, cy, -1, k); }
  for (const s of [1, -1]) A.sword(cv, cx - s * 79 * k, cy + 74 * k, s * 44, 1.6 * k, { line: 4.6 * k, width: 11, len: 176 });
  softPaint(cv, at(A.shieldForm, cx, cy + 12 * k, 0, 2.2 * k), [0, 0, 0], 9 * k, 0.6);
  // щит: четыре поля двух цветов
  const T = (s) => at(s, cx, cy + 4 * k, 0, 2.15 * k), out = T(A.shieldForm), inn = T(at(A.shieldForm, 0, -0.5, 0, 0.82));
  bevel(cv, out, { color: grad3('#fff2b4', '#eeb23c', '#96580f', cy - 72 * k, cy + 84 * k), w: 10 * k, h: 1.7, spec: 0.9, gloss: 14, line: 5 * k, lineC: '#1c0e08', metal: 0.06 });
  for (const [x, y] of [[-26, -29], [26, -29], [-27.5, -8], [27.5, -8], [-21, 14], [21, 14], [0, 33]]) bevel(cv, T(circle(x, y, 1.7)), { color: '#fff6d0', w: 3 * k, h: 1.6, line: 1.4 * k, lineC: '#6a3c0a' });
  cv.paint(grow(inn, 2 * k), solid(hex('#1c0e08')));
  bevel(cv, inn, { w: 16 * k, h: 0.8, spec: 0.35, color: (x, y) => { const q = (x < cx) !== (y < cy); const c = hex(q ? '#c8323a' : '#2c68cc'); return shade(tint(c, clamp((cy - 20 * k - y) / (150 * k), 0, 0.3)), 1.06 - 0.4 * clamp((y - cy) / (80 * k), 0, 1)); } });
  const bar = both(grow(inn, 1), { bbox: inn.bbox, d: (x, y) => Math.min(Math.abs(x - cx), Math.abs(y - cy)) - 5.4 * k });
  bevel(cv, bar, { color: grad('#ffeaa4', '#c8842a', cy - 60 * k, cy + 70 * k), w: 4 * k, h: 1.5, spec: 0.8, line: 1.8 * k, lineC: '#1c0e08' });
  // звезда в центре
  const st = at(A.starForm(27, 13), cx, cy + 1 * k, 0, k);
  softPaint(cv, at(st, 0, 4 * k), [0, 0, 0], 5 * k, 0.5);
  bevel(cv, st, { color: grad3('#ffffff', '#ffe28a', '#e89c24', cy - 26 * k, cy + 24 * k), w: 9 * k, h: 1.4, spec: 0.8, line: 3 * k, lineC: '#1c0e08' });
  softPaint(cv, both(inn, at(ellipse(-20, -42, 34, 22), cx, cy, 0, k)), [1, 1, 1], 12 * k, 0.26, 'atop');
  A.crown(cv, cx, cy - 89 * k, 1.55 * k, { line: 4.4 * k, lineC: '#1c0e08' });
}

module.exports = function register(make) {
  make('ui', 'emblem', 420, 340, cv => {
    glow(cv, circle(210, 170, 40), '#ffcf6a', 128, 0.42);
    crest(cv, 210, 184, 1.1, { wings: true });
    for (const [x, y, c] of [[34, 128, '#ff5a3a'], [386, 128, '#3a9cff'], [44, 246, '#4cd45c'], [376, 246, '#b45cff']])
      A.crystal(cv, x, y, 36, 54, c, { line: 3.4, lineC: '#1c0e08', glow: 13, glowA: 0.6 });
    A.sparkle(cv, 164, 112, 17, '#ffffff'); A.sparkle(cv, 286, 70, 12, '#ffffff'); A.sparkle(cv, 344, 96, 10, '#fff2c0');
  }, { raw: true });
  make('bg', 'icon', 512, 512, cv => {
    cv.fill(radial(256, 236, 370, '#6a3ce0', '#140a34', 0.85));
    A.rays(cv, 256, 240, 16, '#c89aff', 0.5, { r: 400, sharp: 1.6, fall: 0.6, seed: 9 });
    glow(cv, circle(256, 240, 60), '#ffb64a', 190, 0.7);
    const r = A.rng(21);
    for (let i = 0; i < 46; i++) { const a = r() * 2 * PI, d = 150 + r() * 160, s = 2 + r() * 5; const x = 256 + Math.cos(a) * d, y = 250 + Math.sin(a) * d; glow(cv, circle(x, y, s * 0.4), '#ffc85a', s * 3, 0.8); cv.paint(circle(x, y, s * 0.5), solid(hex('#fff4c8'))); }
    crest(cv, 256, 284, 1.66);
    A.sparkle(cv, 180, 190, 30, '#ffffff'); A.sparkle(cv, 384, 104, 20, '#ffffff');
    cv.each([0, 0, 512, 512], (x, y, dx, dy) => { const k = clamp((Math.hypot(x - 256, y - 256) - 250) / 130, 0, 1); if (k > 0) cv.put(dx, dy, 0.04, 0.01, 0.12, 0.6 * k * k); });
  }, { raw: true });
};
module.exports.crest = crest;
