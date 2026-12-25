'use strict';
// Значки 64×64: общий тёмный контур, объёмные формы, свет слева сверху, рисунок почти во весь кадр.
const A = require('./kit');
const { solid, hex, rrect, circle, ellipse, capsule, poly, ring, mix, shade, tint, withAlpha, clamp, softPaint, at, blob, stroke, curve, union, smooth, minus, both, grow, bevel, glow, grad, grad3, radial } = A;
const PI = Math.PI, INK = '#170e18';
const GOLD = grad3('#fff0a8', '#f4b836', '#b06c14', 4, 60);
const b = (cv, s, color, o = {}) => bevel(cv, s, { color, w: 5, h: 1.3, line: 2.6, lineC: INK, spec: 0.5, gloss: 14, ...o });
const shine = (cv, s, x, y, rx, ry, a = 0.45) => softPaint(cv, both(s, ellipse(x, y, rx, ry)), [1, 1, 1], Math.min(rx, ry) * 0.6, a, 'atop');
const rot = (cx, cy, s, deg) => at({ bbox: [s.bbox[0] - cx, s.bbox[1] - cy, s.bbox[2] - cx, s.bbox[3] - cy], d: (x, y) => s.d(x + cx, y + cy) }, cx, cy, deg);
const flip = (s) => ({ bbox: [64 - s.bbox[2], s.bbox[1], 64 - s.bbox[0], s.bbox[3]], d: (x, y) => s.d(64 - x, y) });

const I = {};
// ---- бой
const heart = (c1, c2, c3) => cv => {
  const s = at(A.heartForm, 32, 31, 0, 0.93);
  b(cv, s, grad3(c1, c2, c3, 8, 58), { w: 9, h: 1.1, spec: 0.55, rim: c1, rimA: 0.35 });
  shine(cv, s, 20, 17, 7.5, 5, 0.75);
};
I.heart_red = heart('#ff8078', '#e2303a', '#8c1022');
I.heart_green = heart('#a2f07a', '#3cb83c', '#14682a');
I.ic_heart = I.heart_green;
I.shield_chip = cv => A.shield(cv, 32, 31.5, 0, 0.8, { color: '#2f7ae0', edge: '#cfe0f8', line: 2.4 });
I.ic_shield = cv => A.shield(cv, 32, 31.5, 0, 0.8, { color: '#2f7ae0', cross: true, crossC: '#d4e8ff', line: 2.4 });
I.ic_sword = cv => A.sword(cv, 19.5, 44.5, 45, 0.54, { line: 2.5, width: 14 });
I.ic_swords = cv => { A.sword(cv, 48, 47, -43, 0.5, { line: 2.3, width: 11 }); A.sword(cv, 16, 47, 43, 0.5, { line: 2.3, width: 11 }); };
I.ic_fire = cv => A.flame(cv, 32, 41.5, 0, 0.82, { line: 2.4, glow: 0 });
I.ic_ice = cv => A.snow(cv, 32, 32, 26, '#9fe4ff', 3, { line: 2.4, lineC: '#0f2848', rot: PI / 6 });
I.ic_poison = cv => {
  const s = at(A.dropForm, 32, 33, 0, 0.96);
  b(cv, s, grad3('#c8f860', '#58b828', '#1c6a20', 6, 60), { w: 10, h: 1.1, rim: '#e8ffa0', rimA: 0.4 });
  // череп
  const k = union(ellipse(32, 38, 8.6, 7.6), rrect(32, 45, 9, 7, 2.5));
  cv.paint(k, solid(hex('#0f3a16'))); for (const x of [28.4, 35.6]) cv.paint(ellipse(x, 38.5, 2.2, 2.6), solid(hex('#b8f05a')));
  shine(cv, s, 24, 28, 3.5, 8, 0.6);
};
I.ic_break = cv => {
  const s = at(A.shieldForm, 32, 31.5, 0, 0.8);
  const zig = [[34, -4], [27, 14], [37, 24], [27, 38], [34, 68]];
  const L = poly([[-10, -10], ...zig, [-10, 80]]), R = poly([[80, -10], ...zig, [80, 80]]);
  for (const [h, dx, r] of [[L, -2.5, -5], [R, 3, 6]]) {
    const p = at({ bbox: both(s, h).bbox.map((v, i) => v - 32), d: (x, y) => Math.max(s.d(x + 32, y + 32), h.d(x + 32, y + 32)) }, 32 + dx, 32, r, 0.95);
    b(cv, p, '#cfe0f8', { w: 4, h: 1.4 });
    b(cv, grow(p, -5), grad('#5aa2f4', '#1c4896', 8, 56), { w: 4, line: 0.8 });
  }
  for (const [x, y, r] of [[32, 7, 0], [40, 57, 40], [24, 55, 100]]) b(cv, at(poly([[-3, 4], [0, -5], [4, 3]]), x, y, r), '#ffd860', { line: 1.4, w: 2 });
};
I.ic_pierce = cv => {
  A.shield(cv, 32, 32, 0, 0.72, { color: '#4a5a86', edge: '#a8b6d2', line: 2.4 });
  const sh = capsule(6, 54, 46, 17, 2.6), hd = rot(48, 15, poly([[48, 1], [57, 19], [48, 14], [39, 19]]), 47);
  const fl = union(rot(10, 50, poly([[4, 46], [14, 44], [18, 50], [14, 56], [4, 54], [9, 50]]), -43));
  b(cv, sh, '#ffd050', { w: 2.6 }); b(cv, fl, '#ff6a4a', { w: 3 }); b(cv, hd, '#fff4d0', { w: 4 });
};
I.ic_aoe = cv => {
  const s = at(A.starForm(30, 17, 9), 32, 32, 8);
  b(cv, s, radial(32, 32, 30, '#fff0a0', '#f0641e', 0.8), { w: 6 });
  b(cv, at(A.starForm(17, 9, 9), 32, 32, 24), radial(32, 32, 16, '#ffffff', '#ffd850'), { w: 4, line: 0, spec: 0.2 });
};
I.ic_burn = cv => {
  const c = rot(30, 36, rrect(27, 36, 34, 46, 5), -8);
  b(cv, c, '#f0e4cc', { w: 4 }); cv.paint(minus(grow(c, -4.5), grow(c, -6)), withAlpha(hex('#a88a50'), 0.8));
  A.flame(cv, 40, 42, 8, 0.66, { line: 2.4, glow: 0 });
};
I.ic_draw = cv => {
  const c1 = rot(24, 36, rrect(24, 36, 32, 44, 5), -12), c2 = rot(34, 36, rrect(33, 36, 32, 44, 5), 6);
  b(cv, c1, '#4a86e0', { w: 4 }); b(cv, c2, '#f2e8d2', { w: 4 }); cv.paint(minus(grow(c2, -4.5), grow(c2, -6)), withAlpha(hex('#a88a50'), 0.7));
  const p = union(rrect(47, 17, 27, 9.4, 2.5), rrect(47, 17, 9.4, 27, 2.5)); b(cv, p, grad('#b8f470', '#38a030', 4, 30), { w: 4 });
};
I.ic_energy = cv => { A.crystal(cv, 32, 32, 42, 60, '#3ccff0', { line: 2.8 }); };
I.crystal_on = cv => { A.crystal(cv, 32, 32, 34, 54, '#34d0f4', { line: 2.6, glow: 9, glowC: '#8af0ff', glowA: 0.8 }); A.sparkle(cv, 23, 18, 8, '#ffffff', 0.9); };
I.crystal_off = cv => A.crystal(cv, 32, 32, 34, 54, '#4a4858', { line: 2.6 });
const handC = grad3('#ffe0b8', '#f0b47c', '#b86e40', 6, 60);
I.ic_fist = cv => {
  const s = [rrect(14, 27, 12.5, 24, 6), rrect(26, 24, 12.5, 25, 6), rrect(38, 25, 12.5, 24, 6), rrect(50, 28, 12, 22, 6)];
  const base = blob([[8, 32], [20, 30], [44, 30], [56, 34], [55, 48], [47, 58], [20, 58], [9, 47]]);
  cv.paint(grow(union(base, ...s), 2.6), solid(hex(INK)));
  b(cv, base, handC, { line: 0, w: 7 }); for (const f of s) b(cv, f, handC, { line: 1.3, w: 6 });
  const th = curve([14, 44], [24, 40], [34, 41], [42, 45], 5.6, 8); b(cv, th, handC, { line: 1.6, w: 6 });
};
I.ic_hand = cv => { // указующая рука: подсказка «нажми сюда»
  const pal = blob([[17, 34], [28, 31], [44, 32], [52, 38], [51, 50], [44, 60], [24, 60], [16, 50]]);
  const fi = [rrect(25, 21, 11, 37, 5.5), rrect(35.6, 34, 10.4, 18, 5.2), rrect(45, 36, 9.6, 17, 4.8), rrect(52.4, 40, 7.6, 14, 3.8)];
  const th = curve([20, 50], [12, 46], [8, 40], [7, 33], 4.8, 8), u = union(pal, th, ...fi);
  cv.paint(grow(at(u, 1, 2.4), 2.6), withAlpha([0, 0, 0], 0.35)); cv.paint(grow(u, 2.8), solid(hex(INK)));
  const g = grad3('#ffffff', '#f4ecdf', '#c8b49c', 4, 62);
  b(cv, th, g, { line: 0, w: 5, h: 1.1 }); b(cv, pal, g, { line: 0, w: 7, h: 1.1 }); for (const f of fi) b(cv, f, g, { line: 1.2, w: 5.4, h: 1.1 });
  b(cv, rrect(34, 58, 31, 9, 3), '#d8493c', { w: 4, line: 2 });
};
I.skull = cv => {
  const h = blob([[32, 4], [50, 9], [58, 24], [54, 38], [46, 43], [45, 57], [32, 61], [19, 57], [18, 43], [10, 38], [6, 24], [14, 9]]);
  b(cv, h, grad3('#fffaf0', '#e6d8c0', '#a08a78', 4, 60), { w: 10, h: 1 });
  for (const s of [0, 1]) { const e = blob([[13, 27], [20, 20], [28, 25], [27, 34], [18, 37]]); cv.paint(s ? flip(e) : e, solid(hex('#241420'))); const p = s ? 43 : 21; glow(cv, circle(p, 29, 2), '#ff5a30', 7, 0.8); cv.paint(circle(p, 29, 2.4), solid(hex('#ffd27a'))); }
  cv.paint(blob([[32, 34, 1], [36, 42], [32, 41], [28, 42]]), solid(hex('#241420')));
  for (const x of [23, 29, 35, 41]) cv.paint(capsule(x, 48, x, 57, 1.1), solid(hex('#5a4240')));
};
const target = (c, d, mark) => cv => {
  const r = minus(circle(32, 32, 24), circle(32, 32, 16.5)), t = [];
  for (let i = 0; i < 4; i++) t.push(rot(32, 32, rrect(32, 9, 7.5, 16, 2), i * 90));
  const u = union(r, ...t); cv.paint(grow(u, 2.6), solid(hex(INK)));
  b(cv, u, grad(c, d, 4, 60), { line: 0, w: 3.6 });
  mark(cv);
};
I.ic_target = target('#ff8a70', '#c01c28', cv => b(cv, circle(32, 32, 6), '#ff5a48', { w: 5 }));
I.ic_target_ally = target('#b4f47a', '#2a9238', cv => b(cv, union(rrect(32, 32, 17, 6.6, 1.5), rrect(32, 32, 6.6, 17, 1.5)), '#8cec58', { w: 3 }));
I.ic_self = cv => {
  const bd = blob([[8, 60, 1], [10, 46], [22, 38], [42, 38], [54, 46], [56, 60, 1]]);
  b(cv, bd, grad('#5a9cf0', '#1e4a98', 38, 60), { w: 7 }); b(cv, circle(32, 21, 15.5), handC, { w: 9 }); shine(cv, circle(32, 21, 15), 26, 13, 6, 4, 0.5);
};
const sides = { role_tank: '#4a8cf0', role_fighter: '#e8503c', role_mage: '#9a58e8', role_support: '#46b846' };
const role = (c, f) => cv => {
  cv.paint(circle(32, 32, 31.4), solid(hex(INK)));
  bevel(cv, circle(32, 32, 29.4), { color: GOLD, w: 4, h: 1.6, spec: 0.9, gloss: 14 });
  cv.paint(circle(32, 32, 24.4), solid(hex(INK)));
  bevel(cv, circle(32, 32, 23.2), { color: radial(26, 22, 36, tint(hex(c), 0.35), shade(hex(c), 0.55)), w: 6, h: 0.7, spec: 0.3 });
  f(cv);
};
const W = { color: grad('#ffffff', '#d4d8ea', 14, 50), w: 3, h: 1, line: 2, lineC: INK, spec: 0.3 };
I.role_tank = role(sides.role_tank, cv => bevel(cv, minus(at(A.shieldForm, 32, 32, 0, 0.45), rrect(32, 31, 3, 24, 0)), W));
I.role_fighter = role(sides.role_fighter, cv => {
  const s = rot(32, 32, union(poly([[28, 38], [28, 18], [32, 11], [36, 18], [36, 38]]), rrect(32, 40, 19, 5, 2), rrect(32, 47, 5.4, 10, 2)), 45); bevel(cv, s, W);
});
I.role_mage = role(sides.role_mage, cv => { bevel(cv, A.spark4(33, 30, 17, 0.27), W); bevel(cv, A.spark4(20, 44, 7, 0.3), { ...W, line: 1.6 }); });
I.role_support = role(sides.role_support, cv => bevel(cv, union(rrect(32, 32, 28, 9.6, 2.4), rrect(32, 32, 9.6, 28, 2.4)), W));

// ---- предметы
I.ic_coin = cv => A.coin(cv, 32, 32, 27);
const pile = (cv, list, r) => list.forEach(([x, y]) => A.coin(cv, x, y, r, { squash: 0.52, depth: 6, plain: true, line: 0 }));
I.ic_coins = cv => { pile(cv, [[20, 48], [20, 40], [44, 50], [44, 43], [44, 36], [44, 29]], 14.5); A.coin(cv, 22, 23, 15.5, { line: 2.2 }); };
I.ic_coins_big = cv => {
  const s = blob([[12, 57], [8, 40], [15, 27], [25, 20], [40, 20], [50, 28], [56, 42], [51, 57], [32, 61]]);
  b(cv, s, grad3('#c88a4a', '#96592a', '#54280e', 18, 60), { w: 9, h: 1.1, spec: 0.25 });
  b(cv, blob([[20, 6, 1], [26, 10], [32, 5], [39, 10], [46, 6, 1], [41, 19], [24, 19]]), '#b87a3c', { w: 4 });
  b(cv, curve([20, 19], [26, 23], [38, 23], [45, 19], 2.4, 6), '#f4c044', { w: 2.4, line: 1.6 });
  A.coin(cv, 32, 41, 13, { line: 2 });
  A.coin(cv, 12, 57, 9, { squash: 0.55, depth: 4, plain: true, line: 0 }); A.coin(cv, 52, 56, 9, { squash: 0.55, depth: 4, plain: true, line: 0 });
};
I.ic_crown = cv => A.crown(cv, 32, 34, 0.97, { line: 2.6 });
I.ic_star = cv => { const s = at(A.starForm(31, 15.5), 32, 34); b(cv, s, GOLD, { w: 9, h: 1.3, spec: 0.7 }); shine(cv, s, 25, 23, 5, 6, 0.5); };
I.ic_dice = cv => {
  const t = poly([[32, 4], [58, 17], [32, 31], [6, 17]]), l = poly([[6, 17], [32, 31], [32, 61], [6, 46]]), r = poly([[58, 17], [32, 31], [32, 61], [58, 46]]);
  cv.paint(grow(union(t, l, r), 2.6), solid(hex(INK)));
  bevel(cv, t, { color: '#ffffff', w: 2.4, amb: 0.5 }); bevel(cv, l, { color: '#d8d8e8', w: 2.4 }); bevel(cv, r, { color: '#a4a4c0', w: 2.4 });
  const dot = (x, y, rx, ry, c = '#2a2038') => cv.paint(ellipse(x, y, rx, ry), solid(hex(c)));
  dot(32, 17.5, 5.4, 3.2, '#d03838'); for (const [x, y] of [[13, 27], [25, 47], [13, 41], [25, 34]]) dot(x, y, 2.7, 3.6); for (const [x, y] of [[39, 50], [45, 38.5], [51, 27]]) dot(x, y, 2.7, 3.6);
};
I.ic_flag = cv => {
  b(cv, capsule(14, 7, 14, 60, 3), grad('#d8a060', '#6a3c1a', 4, 60), { w: 3 });
  const f = blob([[16, 9, 1], [28, 6], [40, 13], [58, 10, 1], [48, 23, 1], [58, 38, 1], [42, 40], [28, 34], [16, 38, 1]]);
  b(cv, f, (x, y) => { const v = Math.sin((x + y * 0.15) / 6.2); return v > 0 ? tint(hex('#e23c34'), v * 0.18) : shade(hex('#e23c34'), 1 + v * 0.25); }, { w: 4 });
  b(cv, circle(14, 7, 4.6), '#f8c848', { w: 4 }); b(cv, at(A.starForm(7.5, 3.6), 32, 23), '#ffdc68', { w: 2.5, line: 1.4 });
};
I.ic_hourglass = cv => {
  const g = blob([[15, 11, 1], [49, 11, 1], [47, 22], [36, 32, 1], [47, 42], [49, 53, 1], [15, 53, 1], [17, 42], [28, 32, 1], [17, 22]]);
  b(cv, g, '#a8dcf0', { w: 6, amb: 0.55 });
  const inn = grow(g, -3.6); cv.paint(both(inn, rrect(32, 24, 40, 14, 0)), grad('#ffd45a', '#e09a24', 17, 31)); cv.paint(capsule(32, 30, 32, 46, 1), solid(hex('#f0b436')));
  cv.paint(both(inn, poly([[32, 38], [52, 54], [12, 54]])), grad('#ffd45a', '#d88c1c', 38, 52));
  for (const y of [8, 56]) b(cv, rrect(32, y, 46, 8.6, 3), GOLD, { w: 4 });
  shine(cv, g, 21, 19, 2.6, 5, 0.8);
};
I.ic_trash = cv => {
  const s = blob([[13, 21, 1], [51, 21, 1], [47, 56], [43, 60], [21, 60], [17, 56]]); b(cv, s, grad3('#c8ccdc', '#8e94aa', '#5a6078', 14, 60), { w: 6 });
  for (const x of [24, 32, 40]) cv.paint(capsule(x, 29, 32 + (x - 32) * 0.8, 52, 1.9), solid(hex('#3a4058')));
  b(cv, rrect(32, 9, 15, 9, 3), '#a4a8bc', { w: 3 }); b(cv, rrect(32, 16, 48, 9, 3.4), '#d4d8e6', { w: 4 });
};
I.ic_video = cv => {
  const s = rrect(32, 36, 57, 44, 8); b(cv, s, grad3('#6a5aa8', '#43367c', '#261c50', 14, 58), { w: 5 });
  const cl = rrect(32, 12, 57, 13, 4); b(cv, cl, '#f4f0ff', { w: 4 });
  for (let i = 0; i < 4; i++) cv.paint(both(grow(cl, -1), poly([[6 + i * 15, 4], [14 + i * 15, 4], [8 + i * 15, 20], [i * 15, 20]])), solid(hex('#2a2048')));
  b(cv, blob([[24, 26, 1], [45, 38, 1], [24, 50, 1]], 3), grad('#fff2a0', '#f0a020', 26, 50), { w: 5 });
};
I.lock = cv => {
  const sh = minus(union(circle(32, 21, 17), rrect(32, 30, 34, 18, 0)), union(circle(32, 21, 9.6), rrect(32, 31, 19.2, 20, 0)));
  b(cv, sh, grad('#e8ecf6', '#7c849c', 4, 38), { w: 4 });
  const bd = rrect(32, 43, 46, 36, 8); b(cv, bd, GOLD, { w: 7 });
  cv.paint(union(circle(32, 40, 5.4), poly([[29.6, 42], [34.4, 42], [36.4, 53], [27.6, 53]])), solid(hex('#3a1e08'))); shine(cv, bd, 19, 31, 6, 3, 0.7);
};
I.ic_lock = I.lock;
I.ic_gift = cv => {
  b(cv, rrect(32, 42, 46, 36, 5), grad('#e8504a', '#8c1626', 24, 60), { w: 6 }); b(cv, rrect(32, 25, 56, 15, 4), grad('#ff7466', '#c02c34', 18, 33), { w: 5 });
  cv.paint(rrect(32, 25, 12, 15, 0), solid(hex(INK))); cv.paint(rrect(32, 44, 12, 34, 0), solid(hex(INK)));
  bevel(cv, rrect(32, 25, 9, 14.6, 0), { color: '#ffd24e', w: 2 }); bevel(cv, rrect(32, 46, 9, 28, 0), { color: '#f0b030', w: 2 });
  for (const s of [0, 1]) { const l = minus(blob([[32, 18], [23, 5], [11, 4], [10, 14], [20, 19]]), blob([[27, 15], [21, 9], [15, 9], [16, 13], [21, 15]])); b(cv, s ? flip(l) : l, GOLD, { w: 3.6 }); }
  b(cv, circle(32, 17, 5), '#ffdc6a', { w: 4 });
};
I.ic_cards = cv => {
  const c = [[19, 37, -20, '#3f7ce0'], [32, 33, -2, '#d8483e'], [45, 37, 18, '#f4ead4']];
  c.forEach(([x, y, r, k]) => { const s = at(rrect(0, 0, 29, 43, 5), x, y, r); b(cv, s, k, { w: 4 }); cv.paint(minus(at(rrect(0, 0, 22, 36, 3), x, y, r), at(rrect(0, 0, 19.6, 33.6, 2.4), x, y, r)), withAlpha(hex(k === '#f4ead4' ? '#a88a50' : '#ffe49a'), 0.9)); });
  b(cv, at(A.starForm(8.6, 4), 45, 37, 18), GOLD, { w: 3, line: 1.4 });
};
I.ic_home = cv => {
  // башня замка
  b(cv, poly([[12, 28], [52, 28], [50, 60], [14, 60]]), grad3('#d8d4e4', '#a49eb8', '#6c6484', 24, 60), { w: 5 });
  b(cv, poly([[6, 14], [15, 14], [15, 19], [21, 19], [21, 14], [30, 14], [30, 19], [35, 19], [35, 14], [44, 14], [44, 19], [49, 19], [49, 14], [58, 14], [58, 31], [6, 31]]), '#c8c2d8', { w: 3.6 });
  const d = blob([[23, 60, 1], [23, 47], [32, 39], [41, 47], [41, 60, 1]]); b(cv, d, grad('#a86430', '#5a2c10', 40, 60), { w: 3 });
  for (const x of [20, 44]) { const w = rrect(x, 38, 4.6, 8, 2.2); cv.paint(grow(w, 1.4), solid(hex(INK))); cv.paint(w, solid(hex('#ffd95e'))); }
  b(cv, capsule(32, 3, 32, 15, 1.4), '#d8a060', { w: 1.4, line: 1.6 }); b(cv, poly([[33, 2], [47, 6], [33, 11]]), '#e84038', { w: 2, line: 1.6 });
};
I.ic_shop = cv => {
  b(cv, rrect(32, 45, 47, 30, 4), grad('#e4b87c', '#8c5426', 30, 60), { w: 5 }); const d = rrect(43, 48, 14, 23, 2); b(cv, d, '#6a3a18', { w: 3, line: 1.4 });
  const w = rrect(21, 44, 18, 13, 2); b(cv, w, grad('#fff2a8', '#f0b23c', 38, 50), { w: 2, line: 1.4, spec: 0.1 });
  const R = blob([[10, 7, 1], [54, 7, 1], [61, 27], [57, 33], [50, 33], [46, 29, 1], [41, 34], [35, 34], [32, 29, 1], [29, 34], [23, 34], [18, 29, 1], [14, 33], [7, 33], [3, 27]]);
  b(cv, R, (x, y) => { const u = 32 + (x - 32) / (0.72 + (y - 7) / 80), i = Math.floor((u + 1) / 9.3); return hex(i & 1 ? '#fff4e4' : '#e2403c'); }, { w: 5 });
};
I.ic_quest = cv => {
  const s = rrect(33, 33, 40, 50, 3); b(cv, s, grad('#fbeccb', '#dcbf86', 8, 58), { w: 5 });
  for (const y of [9, 57]) b(cv, rrect(33, y, 53, 10, 5), grad('#f0d8a0', '#a87a40', y - 5, y + 5), { w: 5 });
  for (const [y, w] of [[22, 24], [30, 24]]) cv.paint(capsule(33 - w / 2, y, 33 + w / 2, y, 1.7), solid(hex('#8a6434')));
  b(cv, stroke([[24, 42, 2.8], [31, 49, 2.8], [44, 37, 2.8]]), '#6cd43c', { w: 2.8, line: 2 });
};
I.ic_trophy = cv => {
  for (const s of [0, 1]) { const h = minus(ellipse(13, 19, 11, 12), ellipse(14, 18, 5, 6)); b(cv, s ? flip(h) : h, GOLD, { w: 3.6 }); }
  b(cv, poly([[27, 36], [37, 36], [39, 52], [25, 52]]), '#c8841e', { w: 4 }); b(cv, rrect(32, 56, 34, 10, 3), grad('#8a5a34', '#4a2610', 51, 61), { w: 4 });
  const c = blob([[12, 5, 1], [52, 5, 1], [50, 26], [41, 38], [32, 41], [23, 38], [14, 26]]); b(cv, c, GOLD, { w: 9, h: 1.2, spec: 0.7 });
  shine(cv, c, 20, 16, 3.4, 9, 0.7); b(cv, at(A.starForm(8.6, 4), 33, 20), '#fff6c8', { w: 3, line: 1.4, lineC: '#7a4408' });
};
I.ic_calendar = cv => {
  b(cv, rrect(32, 35, 54, 52, 7), grad('#fffaf0', '#dcd0bc', 20, 60), { w: 5 }); b(cv, rrect(32, 17, 54, 17, 6), grad('#ff6a58', '#b8242e', 8, 26), { w: 5 });
  for (const x of [18, 46]) b(cv, rrect(x, 9, 6.6, 14, 3.3), '#d8dcea', { w: 3, line: 2 });
  for (let i = 0; i < 8; i++) { const x = 15.5 + (i % 4) * 11, y = 34 + Math.floor(i / 4) * 12; if (i === 5) continue; cv.paint(rrect(x, y, 7, 7, 1.6), solid(hex('#b4a488'))); }
  b(cv, stroke([[21, 46, 2.4], [26, 51, 2.4], [34, 41, 2.4]]), '#4cc038', { w: 2.4, line: 1.8 });
};
I.ic_heroes = cv => {
  // шлем рыцаря с плюмажем
  const pl = blob([[30, 14], [34, 4], [50, 3], [59, 12], [60, 28], [52, 22], [44, 17], [36, 19]]); b(cv, pl, grad('#ff6a50', '#a81a28', 2, 28), { w: 5 });
  const h = blob([[10, 58, 1], [8, 36], [12, 20], [26, 11], [42, 14], [52, 26], [54, 40], [50, 58, 1], [34, 61], [22, 61]]); b(cv, h, grad3('#f0f4fc', '#a8b4cc', '#5c6884', 10, 60), { w: 10, h: 1.1, spec: 0.7 });
  const v = blob([[11, 31, 1], [26, 32], [30, 28], [34, 32], [50, 31, 1], [47, 39], [34, 40], [32, 56, 1], [27, 56, 1], [26, 40], [14, 39]]); cv.paint(v, solid(hex('#1c1626')));
  for (const x of [20, 41]) { glow(cv, circle(x, 35.4, 1.5), '#ffc048', 5, 0.8); cv.paint(ellipse(x, 35.4, 3, 1.7), solid(hex('#ffe48a'))); }
  b(cv, stroke([[29, 11, 2.2], [30, 27, 1.8]]), '#f4bc44', { w: 2, line: 1.4 });
  for (const [x, y] of [[13, 47], [13, 54], [47, 47], [47, 54]]) cv.paint(circle(x, y, 1.6), solid(hex('#4a5470')));
};
I.ic_no_ads = cv => {
  const s = rrect(32, 32, 52, 36, 7); b(cv, s, grad('#f4f2fc', '#b4b0c8', 14, 50), { w: 5 });
  const t = union(stroke([[14, 42, 2.4], [20.5, 23, 2.4], [27, 42, 2.4]]), capsule(16.5, 36.5, 24.5, 36.5, 2)); cv.paint(t, solid(hex('#4a3a70')));
  cv.paint(minus(union(circle(38, 32.5, 9.8), rrect(35, 32.5, 6, 19.6, 1.5)), union(circle(37.6, 32.5, 5), rrect(35.6, 32.5, 3, 10, 0))), solid(hex('#4a3a70')));
  const n = union(minus(circle(32, 32, 30), circle(32, 32, 23.4)), both(circle(32, 32, 26), rot(32, 32, rrect(32, 32, 60, 5.4, 0), 45))); b(cv, n, grad('#ff6a54', '#b41626', 4, 60), { w: 3.4, line: 2 });
};

// ---- служебные: светлые знаки с контуром
const sign = (f, c = ['#ffffff', '#d2d2e4']) => cv => b(cv, f, grad(c[0], c[1], 8, 58), { w: 4.4, h: 1, spec: 0.25 });
const G = ['#c4f880', '#36a230'];
I.ic_check = cv => { cv.paint(circle(32, 32, 31), solid(hex(INK))); bevel(cv, circle(32, 32, 28.6), { color: radial(26, 20, 44, '#a4ee5c', '#1f7a2a'), w: 6, h: 1.2, spec: 0.5 }); b(cv, stroke([[18, 33, 4.4], [28, 43, 4.4], [46, 22, 4.4]]), '#ffffff', { w: 4, line: 2, lineC: '#124a18' }); };
I.ic_close = cv => { cv.paint(circle(32, 32, 31), solid(hex(INK))); bevel(cv, circle(32, 32, 28.6), { color: radial(26, 20, 44, '#ff8a70', '#a01624'), w: 6, h: 1.2, spec: 0.5 }); b(cv, union(capsule(21, 21, 43, 43, 4.6), capsule(43, 21, 21, 43, 4.6)), '#ffffff', { w: 4, line: 2, lineC: '#5a0a18' }); };
I.ic_info = cv => { cv.paint(circle(32, 32, 31), solid(hex(INK))); bevel(cv, circle(32, 32, 28.6), { color: radial(26, 20, 44, '#7cc4ff', '#1c4ca4'), w: 6, h: 1.2, spec: 0.5 }); b(cv, union(circle(32, 17.5, 4.8), rrect(32, 37, 9, 24, 3), rrect(30, 28, 11, 6, 2), rrect(32, 48, 18, 6, 2)), '#ffffff', { w: 3.4, line: 2, lineC: '#0c2458' }); };
I.ic_gear = cv => {
  const t = []; for (let i = 0; i < 8; i++) t.push(rot(32, 32, blob([[25, 10, 1], [27.5, 1.6, 1], [36.5, 1.6, 1], [39, 10, 1]], 1), i * 45));
  b(cv, minus(union(circle(32, 32, 23.5), ...t), circle(32, 32, 9.6)), grad3('#ffffff', '#c4c8da', '#868ca6', 4, 60), { w: 5 });
};
I.ic_globe = cv => {
  const c = circle(32, 32, 28); b(cv, c, radial(24, 20, 44, '#8ad8ff', '#1c60b8'), { w: 9, h: 1 });
  const land = [blob([[12, 18], [24, 9], [34, 13], [30, 22], [24, 26], [22, 36], [14, 32]]), blob([[36, 24], [48, 18], [58, 28], [56, 42], [46, 50], [40, 40]]), blob([[22, 44], [32, 44], [34, 54], [26, 58]])];
  for (const l of land) { const s = both(l, grow(c, -1)); bevel(cv, s, { color: '#6cc848', w: 3, h: 1, line: 1, lineC: '#1c5a30' }); }
  shine(cv, c, 22, 14, 9, 5, 0.55);
};
const play = blob([[16, 7, 1], [56, 32, 1], [16, 57, 1]], 2);
I.ic_play = sign(play);
I.ic_pause = sign(union(rrect(20.5, 32, 14, 46, 4), rrect(43.5, 32, 14, 46, 4)));
const arrow = poly([[5, 23], [32, 23], [32, 8], [60, 32], [32, 56], [32, 41], [5, 41]]);
I.ic_next = sign(arrow);
const chev = stroke([[23, 12, 6], [43, 32, 6], [23, 52, 6]]);
I.ic_right = sign(chev); I.ic_left = sign(flip(chev));
I.ic_up = sign(poly([[23, 59], [23, 32], [8, 32], [32, 4], [56, 32], [41, 32], [41, 59]]), G);
I.ic_plus = sign(union(rrect(32, 32, 50, 17, 4), rrect(32, 32, 17, 50, 4)), G);
const arcS = (a0, a1, r, w) => { const p = []; for (let i = 0; i <= 16; i++) { const a = a0 + (a1 - a0) * i / 16; p.push([32 + Math.cos(a) * r, 33 + Math.sin(a) * r, w]); } return stroke(p); };
const headAt = (a, r, k) => at(poly([[-3, -13], [15, 0], [-3, 13]]), 32 + Math.cos(a) * r, 33 + Math.sin(a) * r, a * 180 / PI + 90, k);
I.ic_retry = sign(union(arcS(-PI * 0.12, PI * 1.42, 20.5, 4.8), at(poly([[-3, -13], [15, 0], [-3, 13]]), 32 + Math.cos(PI * 1.45) * 20.5, 33 + Math.sin(PI * 1.45) * 20.5, PI * 1.45 * 180 / PI + 90, 1)));
I.ic_refresh = sign(union(arcS(PI * 1.08, PI * 1.68, 20.5, 4.6), headAt(PI * 1.72, 20.5, 0.95), arcS(PI * 0.08, PI * 0.68, 20.5, 4.6), headAt(PI * 0.72, 20.5, 0.95)));
const spk = blob([[5, 23, 1], [16, 23, 1], [31, 9, 1], [31, 55, 1], [16, 41, 1], [5, 41, 1]], 2);
const wave = (r, w) => { const p = []; for (let i = 0; i <= 10; i++) { const a = -0.85 + 1.7 * i / 10; p.push([28 + Math.cos(a) * r, 32 + Math.sin(a) * r, w]); } return stroke(p); };
const cross = union(capsule(41, 24, 57, 40, 3.8), capsule(57, 24, 41, 40, 3.8));
const RED = grad('#ff8a72', '#c01c2c', 20, 44), WH = grad('#ffffff', '#d2d2e4', 8, 58);
I.ic_sound_on = cv => { b(cv, spk, WH, { w: 4.4 }); b(cv, wave(15, 2.9), WH, { w: 3 }); b(cv, wave(26, 3.1), WH, { w: 3 }); };
I.ic_sound_off = cv => { b(cv, spk, WH, { w: 4.4 }); b(cv, cross, RED, { w: 3.6 }); };
const note = union(rot(17, 50, ellipse(17, 50, 10.4, 7.6), -18), rot(46, 45, ellipse(46, 45, 10.4, 7.6), -18), rrect(24.6, 30, 5.4, 40, 1), rrect(53.6, 25, 5.4, 40, 1), poly([[21.9, 10], [56.3, 4], [56.3, 17], [21.9, 23]]));
I.ic_music_on = cv => b(cv, note, WH, { w: 4.4 });
I.ic_music_off = cv => { b(cv, note, grad('#b8b8c8', '#7c7c90', 8, 58), { w: 4.4 }); b(cv, capsule(9, 9, 55, 55, 4), RED, { w: 3.8, line: 3 }); };
const wv = (y, amp) => { const p = []; for (let i = 0; i <= 24; i++) { const x = 8 + i * 2; p.push([x, y + Math.sin(i / 24 * PI * 4) * amp, 3.4]); } return stroke(p); };
I.ic_motion = cv => { for (const y of [15, 32, 49]) b(cv, wv(y, 4.4), WH, { w: 3.4, line: 2.4 }); };
I.ic_motion_off = cv => { for (const y of [15, 32, 49]) b(cv, wv(y, 0), grad('#c8c8d6', '#8c8ca0', 8, 58), { w: 3.4, line: 2.4 }); };
I.badge_dot = cv => { cv.paint(circle(32, 32, 29), solid(hex('#ffffff'))); bevel(cv, circle(32, 32, 24), { color: radial(26, 22, 38, '#ff7a5a', '#cc1022'), w: 8, h: 1.1, spec: 0.6 }); shine(cv, circle(32, 32, 24), 26, 20, 9, 5, 0.6); };
I.arrow_head = cv => { const s = blob([[6, 6, 1], [59, 32, 1], [6, 58, 1], [17, 32, 1]], 2); b(cv, s, GOLD, { w: 9, h: 1.3, spec: 0.7 }); };

// ---- большие
function star(on) {
  return cv => {
    const s = at(A.starForm(43, 22), 48, 51);
    if (on) glow(cv, s, '#ffc83c', 9, 0.75);
    cv.paint(grow(s, 3), solid(hex(on ? '#4a2206' : '#120e1a')));
    bevel(cv, grow(s, 0.4), { color: on ? grad3('#fff6c0', '#ffbe30', '#c0700e', 8, 88) : grad('#5c5672', '#2e2a3e', 8, 88), w: 4, h: 1.6, spec: 0.7 });
    const n = at(A.starForm(33, 17), 48, 51);
    for (let i = 0; i < 10; i++) { // грани
      const a = -PI / 2 + i * PI / 5, c = a + PI / 5, r1 = i % 2 ? 17 : 33, r2 = i % 2 ? 33 : 17;
      const v = [0.92, 0.72, 0.8, 0.62, 0.7, 0.95, 1.12, 1.3, 1.42, 1.55][i], q = hex(on ? '#ffb428' : '#3c3650');
      cv.paint(grow(poly([[48, 51], [48 + Math.cos(a) * r1, 51 + Math.sin(a) * r1], [48 + Math.cos(c) * r2, 51 + Math.sin(c) * r2]]), 0.3), solid(v > 1 ? tint(q, v - 1) : shade(q, v)));
    }
    if (on) { shine(cv, n, 38, 36, 9, 7, 0.5); A.sparkle(cv, 30, 34, 11, '#fff4c0', 0.95); }
  };
}
function node(kind) {
  const P = {
    done: { r: ['#fff0b4', '#dca03a', '#7c4a12'], f: ['#a4ea5c', '#3c9c30', '#175a20'] },
    current: { r: ['#ffffff', '#ffd454', '#c07818'], f: ['#ffe88a', '#f0a024', '#a8560c'] },
    locked: { r: ['#9a96aa', '#5c586c', '#322f3e'], f: ['#5a566a', '#3a3648', '#22202c'] },
    boss: { r: ['#ffd0a0', '#c8502c', '#5e1410'], f: ['#e84c40', '#981c2a', '#480a18'] },
    boss_done: { r: ['#fff0b4', '#dca03a', '#7c4a12'], f: ['#8c7a9c', '#54466c', '#2c2240'] },
  }[kind];
  return cv => {
    const boss = kind.startsWith('boss');
    if (kind === 'current') glow(cv, circle(48, 48, 34), '#ffd24a', 13, 1);
    if (kind === 'boss') glow(cv, circle(48, 48, 34), '#ff5a2a', 13, 0.7);
    softPaint(cv, ellipse(48, 53, 37, 36), [0, 0, 0], 4, 0.5);
    if (boss) for (let i = 0; i < 8; i++) bevel(cv, at(poly([[-6.5, -33], [0, -46], [6.5, -33]]), 48, 47, i * 45), { color: P.r[1], w: 4, h: 1.5, line: 2, lineC: INK, spec: 0.6 });
    cv.paint(circle(48, 47, 38), solid(hex(INK)));
    bevel(cv, circle(48, 47, 35.6), { color: grad3(...P.r, 12, 84), w: 5, h: 1.6, spec: 0.8, gloss: 14 });
    cv.paint(circle(48, 47, 28.6), solid(hex(INK)));
    bevel(cv, circle(48, 47, 27), { color: radial(40, 34, 46, P.f[0], P.f[2], 0.9), w: 7, h: 0.8, spec: 0.35 });
    shine(cv, circle(48, 47, 26), 46, 29, 15, 6, 0.35);
    const o = { w: 5, h: 1.2, line: 2.6, lineC: INK, spec: 0.5 };
    if (kind === 'done') bevel(cv, stroke([[35, 48, 4.6], [45, 58, 4.6], [62, 37, 4.6]]), { color: '#ffffff', ...o });
    else if (kind === 'current') { A.sword(cv, 60, 58, -45, 0.4, { line: 2, width: 11 }); A.sword(cv, 36, 58, 45, 0.4, { line: 2, width: 11 }); }
    else if (kind === 'locked') { const p = new A.Canvas(64, 64, 1); I.lock(p); for (let i = 0; i < p.px.length; i += 4) { const g = (p.px[i] * 0.3 + p.px[i + 1] * 0.6 + p.px[i + 2] * 0.1) * 0.9; p.px[i] = g; p.px[i + 1] = g; p.px[i + 2] = g * 1.12; } cv.draw(p, 48, 46, 0.56); }
    else { const p = new A.Canvas(64, 64, 1.2); I.skull(p); cv.draw(p, 48, 46, 0.66); if (kind === 'boss_done') bevel(cv, stroke([[54, 66, 3.6], [61, 73, 3.6], [75, 57, 3.6]]), { color: '#8cec48', ...o, w: 3.6 }); }
  };
}
function chest(big, open) {
  // вид спереди чуть сверху; общий — дуб и железо, большой — багрянец и золото
  const w1 = big ? ['#d8483c', '#a02430', '#5c0e1e'] : ['#c88a48', '#96602c', '#5a3214'], mt = big ? ['#fff2b0', '#f0b23c', '#a4640e'] : ['#dfe4f0', '#98a2b8', '#525c74'];
  const bandC = (y0, y1) => grad3(...mt, y0, y1);
  const wood = (y0, y1) => (x, y) => { const g = A.fbm(x * 0.03, y * 0.22, 3, 7), t = clamp((y - y0) / (y1 - y0), 0, 1); let c = t < 0.5 ? mix(hex(w1[0]), hex(w1[1]), t * 2) : mix(hex(w1[1]), hex(w1[2]), t * 2 - 1); c = shade(c, 0.86 + 0.28 * (0.5 + 0.5 * Math.sin(g * 22))); return c; };
  return cv => {
    const L = { line: 3.4, lineC: INK };
    softPaint(cv, ellipse(90, 154, 64, 8), [0, 0, 0], 6, 0.6);
    const X0 = big ? 14 : 22, X1 = 180 - X0, top = open ? 84 : 84;
    const body = blob([[X0 + 3, top, 1], [X1 - 3, top, 1], [X1 - 7, 150], [X1 - 14, 156, 1], [X0 + 14, 156, 1], [X0 + 7, 150]], 3);
    if (open) {
      glow(cv, circle(90, 76, 20), big ? '#ffb030' : '#ffd86a', 66, 1);
      glow(cv, rrect(90, 76, 116, 10, 5), big ? '#ffb030' : '#ffd86a', 30, 0.8);
      A.rays(cv, 90, 84, 16, '#ffe9a0', 0.8, { r: 84, seed: 4, sharp: 2 });
      const lid = blob([[X0 + 6, 58, 1], [X0 + 2, 26], [X0 + 24, 7], [90, 2], [X1 - 24, 7], [X1 - 2, 26], [X1 - 6, 58, 1]], 5);
      bevel(cv, lid, { color: wood(2, 60), w: 9, h: 1.2, spec: 0.3, ...L });
      const inn = blob([[X0 + 17, 58, 1], [X0 + 14, 32], [X0 + 32, 17], [90, 13], [X1 - 32, 17], [X1 - 14, 32], [X1 - 17, 58, 1]], 5);
      cv.paint(grow(inn, 2.4), solid(hex(INK))); cv.paint(inn, grad(big ? '#3a0814' : '#2c1608', big ? '#a8481c' : '#a86a24', 14, 60));
      for (const x of [X0 + 9, X1 - 9]) bevel(cv, both(grow(lid, 1), rrect(x, 32, 13, 70, 0)), { color: bandC(4, 58), w: 4, h: 1.5, spec: 0.8, line: 2, lineC: INK });
      const hole = ellipse(90, 82, X1 - 90 - 6, 25); cv.paint(grow(both(hole, rrect(90, 70, 180, 36, 0)), 3), solid(hex(INK))); cv.paint(both(hole, rrect(90, 70, 180, 40, 0)), solid(hex('#4a2008')));
      // содержимое
      const r = A.rng(big ? 5 : 9), n = big ? 26 : 18, c = [];
      for (let i = 0; i < n; i++) c.push([90 + (r() - 0.5) * (X1 - X0 - 42), 0, r()]);
      c.forEach(q => { const u = (q[0] - 90) / (X1 - 90); q[1] = 82 - (1 - u * u) * 20 * q[2]; }); c.sort((p, q) => p[1] - q[1]);
      for (const [x, y] of c) A.coin(cv, x, y, 12, { squash: 0.5, depth: 4, plain: true, line: 0 });
      if (big) { A.crystal(cv, 58, 57, 22, 33, '#3aa0ff', { line: 2.4 }); A.crystal(cv, 122, 59, 20, 30, '#4cd860', { line: 2.4 }); A.crown(cv, 90, 52, 0.72, { deg: -7, line: 2.6 }); }
      else { A.coin(cv, 78, 62, 14); A.crystal(cv, 108, 62, 17, 26, '#e84a5a', { line: 2.4 }); }
    }
    bevel(cv, body, { color: wood(top, 156), w: 8, h: 1.2, spec: 0.3, ...L });
    for (let i = 1; i < 3; i++) cv.paint(both(grow(body, -4), rrect(90, top + i * 24, 180, 1.8, 0)), withAlpha(hex(INK), 0.6));
    const bx = big ? [X0 + 12, 54, 126, X1 - 12] : [X0 + 11, X1 - 11];
    for (const x of bx) { const s = both(grow(body, 1), rrect(x, 120, 15, 90, 0)); bevel(cv, s, { color: bandC(top, 156), w: 4, h: 1.5, spec: 0.8, line: 2.2, lineC: INK }); for (const y of [100, 124, 147]) bevel(cv, circle(x, y, 2.8), { color: mt[0], w: 2.6, h: 1.6, line: 1.2, lineC: INK }); }
    bevel(cv, both(grow(body, 1.5), rrect(90, 150, 180, 12, 0)), { color: bandC(144, 156), w: 3.6, h: 1.5, spec: 0.8, line: 2.2, lineC: INK });
    if (!open) {
      const lid = blob([[X0, 86, 1], [X0 - 1, 56], [X0 + 16, 28], [90, 17], [X1 - 16, 28], [X1 + 1, 56], [X1, 86, 1]], 6);
      bevel(cv, lid, { color: wood(17, 88), w: 11, h: 1.2, spec: 0.4, ...L });
      for (const [x, k] of (big ? [[X0 + 12, 1], [54, 1], [126, 1], [X1 - 12, 1]] : [[X0 + 11, 1], [X1 - 11, 1]])) {
        const s = both(grow(lid, 1.5), rrect(x, 50, 15, 90, 0)); bevel(cv, s, { color: bandC(20, 88), w: 4, h: 1.5, spec: 0.8, line: 2.2, lineC: INK });
        for (const y of [48, 68]) bevel(cv, circle(x, y, 2.8), { color: mt[0], w: 2.6, h: 1.6, line: 1.2, lineC: INK });
      }
      bevel(cv, rrect(90, 85, X1 - X0 + 5, 13, 3), { color: bandC(78, 92), w: 4, h: 1.5, spec: 0.8, line: 2.4, lineC: INK });
      if (big) { A.crown(cv, 90, 46, 0.62, { line: 2.4 }); }
    } else bevel(cv, rrect(90, 87, X1 - X0 + 3, 12, 3), { color: bandC(80, 93), w: 4, h: 1.5, spec: 0.8, line: 2.4, lineC: INK });
    // замок
    const ly = open ? 101 : 96, lk = big ? blob([[72, ly - 13, 1], [108, ly - 13, 1], [111, ly + 4], [90, ly + 24, 1], [69, ly + 4]]) : rrect(90, ly + 2, 32, 32, 7);
    bevel(cv, lk, { color: grad3('#fff2b0', '#f0b23c', '#a4640e', ly - 14, ly + 22), w: 6, h: 1.5, spec: 0.9, gloss: 14, line: 2.8, lineC: INK });
    if (big) A.crystal(cv, 90, ly + 2, 14, 20, '#4ac0ff', { line: 1.8 });
    else cv.paint(union(circle(90, ly - 1, 4.6), poly([[88, ly], [92, ly], [94, ly + 11], [86, ly + 11]])), solid(hex('#3a1e08')));
    if (!open) A.sparkle(cv, X0 + 26, 38, 12, '#ffffff', 0.85);
  };
}
function decoCoins(cv) {
  softPaint(cv, ellipse(90, 110, 66, 9), [0, 0, 0], 6, 0.55);
  const st = [[42, 98, 5], [138, 99, 4], [72, 86, 9], [110, 90, 11], [90, 104, 6], [60, 108, 2], [124, 109, 2]];
  for (const [x, y, n] of st) for (let i = 0; i < n; i++) A.coin(cv, x + (A.hash2(i, x, 2) - 0.5) * 3, y - i * 7, 20, { squash: 0.45, depth: 6, plain: true, line: 0 });
  A.coin(cv, 30, 94, 16); A.sparkle(cv, 112, 18, 13, '#fff2b0'); A.sparkle(cv, 66, 24, 9, '#fff2b0'); A.sparkle(cv, 152, 74, 9, '#fff2b0');
}

function decoBarrel(cv) {
  softPaint(cv, ellipse(100, 206, 66, 7), [0, 0, 0], 6, 0.6);
  const s = blob([[34, 48, 1], [166, 48, 1], [178, 90], [180, 128], [174, 172], [162, 208, 1], [38, 208, 1], [26, 172], [20, 128], [22, 90]]);
  bevel(cv, s, { w: 26, h: 0.9, spec: 0.3, line: 3.6, lineC: INK, color: (x, y) => { const u = (x - 100) / (1 + 0.18 * Math.sin((y - 48) / 160 * PI)), i = Math.floor((u + 90) / 22), f = (u + 90) / 22 - i, g = A.fbm(x * 0.1 + i * 7, y * 0.012, 3, 5); return shade(mix(hex('#b87a40'), hex('#7a4820'), A.hash2(i, 2, 3)), (0.75 + 0.5 * (0.5 + 0.5 * Math.sin(g * 24))) * (f < 0.07 ? 0.4 : 1)); } });
  for (const y of [78, 178]) { const q = both(grow(s, 2), rrect(100, y, 200, 17, 0)); bevel(cv, q, { color: grad3('#dfe4f0', '#98a2b8', '#525c74', y - 9, y + 9), w: 5, h: 1.5, spec: 0.8, line: 2.4, lineC: INK }); for (const x of [44, 82, 120, 156]) bevel(cv, circle(x, y, 3), { color: '#eef2fa', w: 3, h: 1.6, line: 1.3, lineC: INK }); }
  bevel(cv, ellipse(100, 48, 69, 23), { color: '#a86c38', w: 7, h: 1.4, line: 3.4, lineC: INK, spec: 0.4 }); cv.paint(ellipse(100, 50, 57, 16), grad('#ffd86a', '#d8841e', 34, 66));
  for (const [x, y, r] of [[58, 48, 10], [72, 40, 12], [90, 38, 13], [110, 38, 13], [128, 41, 12], [142, 49, 10], [122, 53, 11], [100, 54, 12], [78, 53, 11]]) bevel(cv, circle(x, y, r), { color: '#fff8e4', w: r, h: 0.9, spec: 0.3, line: 1, lineC: '#c89a5a' });
}
function decoRune(cv) {
  const s = blob([[22, 32, 1], [44, 14], [70, 8, 1], [104, 14], [120, 34, 1], [128, 74], [120, 118, 1], [104, 142], [72, 152, 1], [36, 142], [18, 112, 1], [12, 70]], 3);
  glow(cv, grow(s, -14), '#5ad8ff', 26, 0.6);
  bevel(cv, s, { color: (x, y) => shade(mix(hex('#9a98ac'), hex('#565466'), y / 160), 0.7 + A.fbm(x * 0.05, y * 0.05, 4, 8) * 0.6), w: 13, h: 1.3, spec: 0.3, line: 3.4, lineC: INK });
  const q = union(capsule(54, 44, 54, 118, 4.4), stroke([[54, 46, 4.4], [90, 64, 4.4], [54, 84, 4.4], [92, 116, 4.4]]));
  cv.paint(grow(q, 3), solid(hex('#1c2434'))); glow(cv, q, '#4ad4ff', 18, 0.9); cv.paint(q, solid(hex('#9af0ff'))); cv.paint(grow(q, -2.4), solid([1, 1, 1, 1]));
  for (const p of [[[28, 104, 0.5], [36, 114, 1.8], [32, 128, 1.4], [40, 138, 0.5]], [[112, 28, 0.5], [104, 42, 1.8], [110, 54, 0.5]]]) { cv.paint(at(stroke(p), 1, 1.2), withAlpha([1, 1, 1], 0.3)); cv.paint(stroke(p), solid(hex('#221f2c'))); }
}

module.exports = function register(make) {
  make('ui', 'deco_barrel', 200, 220, decoBarrel);
  make('ui', 'deco_rune', 140, 160, decoRune);
  for (const n in I) make('ui', n, 64, 64, I[n], { raw: true });
  make('ui', 'arrow_seg', 32, 32, cv => bevel(cv, rrect(16, 16, 25, 12, 5), { color: grad('#fff0a8', '#d08c1e', 10, 22), w: 4, h: 1.3, line: 2.4, lineC: INK, spec: 0.6 }), { raw: true });
  make('ui', 'star_on', 96, 96, star(true), { raw: true });
  make('ui', 'star_off', 96, 96, star(false), { raw: true });
  for (const k of ['done', 'current', 'locked', 'boss', 'boss_done']) make('ui', 'node_' + k, 96, 96, node(k), { raw: true });
  make('ui', 'chest_common', 180, 170, chest(false, false), { raw: true });
  make('ui', 'chest_common_open', 180, 170, chest(false, true), { raw: true });
  make('ui', 'chest_big', 180, 170, chest(true, false), { raw: true });
  make('ui', 'chest_big_open', 180, 170, chest(true, true), { raw: true });
  make('ui', 'deco_coins', 180, 130, decoCoins);
};
module.exports.icons = I;
