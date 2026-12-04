#!/usr/bin/env node
// tools/gen_placeholders.js — процедурные заглушки для Duel 4x4.
// Без npm-зависимостей (только встроенный zlib). Детерминирован: повторный запуск
// даёт побайтно те же PNG.
//
//   node tools/gen_placeholders.js
//
// Выход:
//   assets/gen/ui/*.png      → assets/atlas/ui.atlas
//   assets/gen/heroes/*.png  → assets/atlas/heroes.atlas
//   assets/gen/bg/table.png
//   assets/icon.png
//   captures/placeholders.png (контактный лист) + captures/placeholders.txt
'use strict';

const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const ROOT = path.resolve(__dirname, '..');
const UI_DIR = path.join(ROOT, 'assets', 'gen', 'ui');
const HERO_DIR = path.join(ROOT, 'assets', 'gen', 'heroes');
const BG_DIR = path.join(ROOT, 'assets', 'gen', 'bg');
const UI_ATLAS = path.join(ROOT, 'assets', 'atlas', 'ui.atlas');
const HERO_ATLAS = path.join(ROOT, 'assets', 'atlas', 'heroes.atlas');
const SHEET = path.join(ROOT, 'captures', 'placeholders.png');
const SHEET_TXT = path.join(ROOT, 'captures', 'placeholders.txt');

// ---------------------------------------------------------------- PNG writer
const CRC_TABLE = (() => {
  const t = new Int32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    t[n] = c;
  }
  return t;
})();

function crc32(buf) {
  let c = -1;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ -1) >>> 0;
}

function pngChunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const t = Buffer.from(type, 'ascii');
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([t, data])), 0);
  return Buffer.concat([len, t, data, crc]);
}

function savePNG(file, w, h, rgba) {
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  const stride = w * 4;
  const raw = Buffer.alloc((stride + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (stride + 1)] = 0;
    Buffer.from(rgba.buffer, rgba.byteOffset + y * stride, stride).copy(raw, y * (stride + 1) + 1);
  }
  const idat = zlib.deflateSync(raw, { level: 9 });
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.concat([
    sig,
    pngChunk('IHDR', ihdr),
    pngChunk('IDAT', idat),
    pngChunk('IEND', Buffer.alloc(0)),
  ]));
}

// ---------------------------------------------------------------- canvas
const clamp = (v, a, b) => v < a ? a : (v > b ? b : v);
const lerp = (a, b, t) => a + (b - a) * t;
const hex = (h) => {
  const n = parseInt(h.replace('#', ''), 16);
  return [((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255];
};

class Canvas {
  constructor(w, h) {
    this.w = w;
    this.h = h;
    this.px = new Float32Array(w * h * 4);
  }

  blend(x, y, r, g, b, a) {
    if (a <= 0.0005) return;
    const i = (y * this.w + x) * 4;
    const da = this.px[i + 3];
    const oa = a + da * (1 - a);
    if (oa <= 0) return;
    this.px[i] = (r * a + this.px[i] * da * (1 - a)) / oa;
    this.px[i + 1] = (g * a + this.px[i + 1] * da * (1 - a)) / oa;
    this.px[i + 2] = (b * a + this.px[i + 2] * da * (1 - a)) / oa;
    this.px[i + 3] = oa;
  }

  paint(shape, colorFn, mul = 1) {
    const b = shape.bbox;
    const x0 = Math.max(0, Math.floor(b[0]));
    const y0 = Math.max(0, Math.floor(b[1]));
    const x1 = Math.min(this.w - 1, Math.ceil(b[2]));
    const y1 = Math.min(this.h - 1, Math.ceil(b[3]));
    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        const d = shape.d(x + 0.5, y + 0.5);
        const cov = clamp(0.5 - d, 0, 1);
        if (cov <= 0.002) continue;
        const c = colorFn(x + 0.5, y + 0.5);
        this.blend(x, y, c[0], c[1], c[2], (c[3] === undefined ? 1 : c[3]) * cov * mul);
      }
    }
  }

  toRGBA() {
    const out = new Uint8Array(this.w * this.h * 4);
    for (let i = 0; i < out.length; i++) out[i] = Math.round(clamp(this.px[i], 0, 1) * 255);
    return out;
  }

  // Обрезать всё за пределами скруглённого прямоугольника (портреты, арт карт).
  clipRounded(radius) {
    const w = this.w, h = this.h, r = Math.min(radius, w / 2, h / 2);
    const cx = w / 2, cy = h / 2, hw = w / 2, hh = h / 2;
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const qx = Math.abs(x + 0.5 - cx) - (hw - r);
        const qy = Math.abs(y + 0.5 - cy) - (hh - r);
        const d = Math.hypot(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) - r;
        if (d > 0.5) this.px[(y * w + x) * 4 + 3] = 0;
      }
    }
  }

  // Билинейное уменьшение (премультиплицированная альфа, без каймы по краям).
  resized(w2, h2) {
    const out = new Canvas(w2, h2);
    for (let y = 0; y < h2; y++) {
      const sy = (y + 0.5) * this.h / h2 - 0.5;
      const y0 = Math.max(0, Math.floor(sy)), y1 = Math.min(this.h - 1, y0 + 1);
      const fy = clamp(sy - y0, 0, 1);
      for (let x = 0; x < w2; x++) {
        const sx = (x + 0.5) * this.w / w2 - 0.5;
        const x0 = Math.max(0, Math.floor(sx)), x1 = Math.min(this.w - 1, x0 + 1);
        const fx = clamp(sx - x0, 0, 1);
        let r = 0, g = 0, b = 0, a = 0;
        for (const [px, py, wgt] of [
          [x0, y0, (1 - fx) * (1 - fy)], [x1, y0, fx * (1 - fy)],
          [x0, y1, (1 - fx) * fy], [x1, y1, fx * fy],
        ]) {
          const i = (py * this.w + px) * 4;
          const al = this.px[i + 3];
          r += this.px[i] * al * wgt;
          g += this.px[i + 1] * al * wgt;
          b += this.px[i + 2] * al * wgt;
          a += al * wgt;
        }
        if (a > 1e-5) {
          const o = (y * w2 + x) * 4;
          out.px[o] = r / a;
          out.px[o + 1] = g / a;
          out.px[o + 2] = b / a;
          out.px[o + 3] = a;
        }
      }
    }
    return out;
  }
}

// ---------------------------------------------------------------- colors
const OUTLINE = hex('#14121c');
const WHITE = [1, 1, 1, 1];
const CLEAR = [0, 0, 0, 0];

const C = {
  enemy: hex('#7a2430'), enemyEdge: hex('#3b1016'),
  ally: hex('#2f5fb3'), allyEdge: hex('#d9a441'),
  stone: hex('#6b6a78'), stoneDark: hex('#3f3e4a'),
  steel: hex('#4f7fbf'), magic: hex('#d9542b'), support: hex('#e3b23c'), spell: hex('#7b3fb8'),
  gold: hex('#e3b23c'), goldDark: hex('#9a6a18'),
  green: hex('#3fa64c'), greenDark: hex('#1d6a2a'),
  red: hex('#d63b3b'), redDark: hex('#7a1c1c'),
  blue: hex('#3b6fd6'), blueDark: hex('#1d3a7a'),
  cyan: hex('#3fd0d8'), cyanDark: hex('#1a7c86'),
  purple: hex('#7b3fb8'), purpleDark: hex('#45206b'),
  orange: hex('#e87a2a'), orangeDark: hex('#9a4714'),
  bone: hex('#e8e0cf'), boneDark: hex('#a49a86'),
  wood: hex('#8a5a34'), woodDark: hex('#5a3820'), woodLight: hex('#a87448'),
  parchment: hex('#e8d4a8'), parchmentDark: hex('#c9ad78'),
  ink: hex('#33230f'),
  panel: hex('#d9c39b'),
  reward: hex('#7b3fb8'),
};

const ROLE_COLOR = {
  tank: hex('#2f6fb3'),
  fighter: hex('#7a2430'),
  mage: hex('#7b3fb8'),
  support: hex('#c09a2e'),
};

function solid(color) {
  const c = [color[0], color[1], color[2], color[3] === undefined ? 1 : color[3]];
  return () => c;
}
function vgrad(top, bottom, h) {
  return (x, y) => {
    const t = clamp(y / Math.max(1, h - 1), 0, 1);
    return [lerp(top[0], bottom[0], t), lerp(top[1], bottom[1], t), lerp(top[2], bottom[2], t), 1];
  };
}
function withAlpha(color, a) { return () => [color[0], color[1], color[2], a]; }
function mix(a, b, t) {
  return [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t), 1];
}
function shade(c, k) { return [clamp(c[0] * k, 0, 1), clamp(c[1] * k, 0, 1), clamp(c[2] * k, 0, 1), 1]; }
function tint(c, k) { return [lerp(c[0], 1, k), lerp(c[1], 1, k), lerp(c[2], 1, k), 1]; }
// вертикальный градиент из трёх цветов (объём металла, рамок)
function vgrad3(top, mid, bottom, h) {
  return (x, y) => {
    const t = clamp(y / Math.max(1, h - 1), 0, 1);
    return t < 0.5 ? mix(top, mid, t * 2) : mix(mid, bottom, (t - 0.5) * 2);
  };
}
// радиальный градиент (фон портретов, самоцветы, металл)
function rgrad(cx, cy, r, inner, outer, power) {
  const p = power || 1;
  return (x, y) => {
    const t = clamp(Math.hypot(x - cx, y - cy) / Math.max(1, r), 0, 1);
    return mix(inner, outer, Math.pow(t, p));
  };
}
// блик «на стекле»: полупрозрачная дуга в верхней части формы
function glassHi(cv, cx, cy, rx, ry, alpha) {
  softPaint(cv, ellipse(cx, cy, rx, ry), WHITE, Math.min(rx, ry) * 0.7, alpha);
}
// Затемнение краёв (виньетка) для прямоугольной текстуры.
function vignette(cv, color, strength, power) {
  const cx = cv.w / 2, cy = cv.h / 2;
  const r = Math.hypot(cx, cy);
  const p = power || 2.2;
  const c = color || hex('#000000');
  const b = [0, 0, cv.w, cv.h];
  for (let y = 0; y < cv.h; y++) {
    for (let x = 0; x < cv.w; x++) {
      const t = Math.pow(clamp(Math.hypot(x - cx, y - cy) / r, 0, 1), p);
      const a = t * strength;
      if (a > 0.003) cv.blend(x, y, c[0], c[1], c[2], a);
    }
  }
}

// ---------------------------------------------------------------- shapes
function circle(cx, cy, r) {
  return { bbox: [cx - r - 2, cy - r - 2, cx + r + 2, cy + r + 2], d: (x, y) => Math.hypot(x - cx, y - cy) - r };
}
function ellipse(cx, cy, rx, ry) {
  const k = Math.min(rx, ry);
  return {
    bbox: [cx - rx - 2, cy - ry - 2, cx + rx + 2, cy + ry + 2],
    d: (x, y) => (Math.hypot((x - cx) / rx, (y - cy) / ry) - 1) * k,
  };
}
function rrect(cx, cy, w, h, r) {
  const hw = w / 2, hh = h / 2;
  const rr = Math.min(r, hw, hh);
  return {
    bbox: [cx - hw - 2, cy - hh - 2, cx + hw + 2, cy + hh + 2],
    d: (x, y) => {
      const qx = Math.abs(x - cx) - (hw - rr);
      const qy = Math.abs(y - cy) - (hh - rr);
      return Math.hypot(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) - rr;
    },
  };
}
function capsule(x1, y1, x2, y2, r) {
  const dx = x2 - x1, dy = y2 - y1;
  const len2 = Math.max(1e-6, dx * dx + dy * dy);
  return {
    bbox: [Math.min(x1, x2) - r - 2, Math.min(y1, y2) - r - 2, Math.max(x1, x2) + r + 2, Math.max(y1, y2) + r + 2],
    d: (x, y) => {
      const t = clamp(((x - x1) * dx + (y - y1) * dy) / len2, 0, 1);
      return Math.hypot(x - (x1 + dx * t), y - (y1 + dy * t)) - r;
    },
  };
}
function ring(cx, cy, r, thickness) {
  return {
    bbox: [cx - r - thickness - 2, cy - r - thickness - 2, cx + r + thickness + 2, cy + r + thickness + 2],
    d: (x, y) => Math.abs(Math.hypot(x - cx, y - cy) - r) - thickness / 2,
  };
}
function poly(points) {
  let minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
  for (const p of points) {
    minX = Math.min(minX, p[0]); maxX = Math.max(maxX, p[0]);
    minY = Math.min(minY, p[1]); maxY = Math.max(maxY, p[1]);
  }
  return {
    bbox: [minX - 2, minY - 2, maxX + 2, maxY + 2],
    d: (x, y) => {
      let d = 1e9, s = 1;
      for (let i = 0, j = points.length - 1; i < points.length; j = i++) {
        const vix = points[i][0], viy = points[i][1];
        const vjx = points[j][0], vjy = points[j][1];
        const ex = vjx - vix, ey = vjy - viy;
        const wx = x - vix, wy = y - viy;
        const t = clamp((wx * ex + wy * ey) / Math.max(1e-6, ex * ex + ey * ey), 0, 1);
        const bx = wx - ex * t, by = wy - ey * t;
        d = Math.min(d, bx * bx + by * by);
        const c1 = y >= viy, c2 = y < vjy, c3 = ex * wy > ey * wx;
        if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) s = -s;
      }
      return s * Math.sqrt(d);
    },
  };
}
function starShape(cx, cy, ro, ri, points, rot = -Math.PI / 2) {
  const pts = [];
  for (let i = 0; i < points * 2; i++) {
    const a = rot + i * Math.PI / points;
    const r = i % 2 === 0 ? ro : ri;
    pts.push([cx + Math.cos(a) * r, cy + Math.sin(a) * r]);
  }
  return poly(pts);
}
function offsetShape(shape, by) { return { bbox: shape.bbox, d: (x, y) => shape.d(x, y) + by }; }
function outlined(cv, shape, fill, lw = 3, outline = OUTLINE) {
  cv.paint(shape, solid(outline));
  cv.paint(offsetShape(shape, lw), fill);
}
function heartShape(cx, cy, size) {
  const pts = [];
  for (let i = 0; i < 60; i++) {
    const t = (i / 60) * Math.PI * 2;
    const x = 16 * Math.pow(Math.sin(t), 3);
    const y = -(13 * Math.cos(t) - 5 * Math.cos(2 * t) - 2 * Math.cos(3 * t) - Math.cos(4 * t));
    pts.push([cx + x * size / 16, cy + y * size / 16]);
  }
  return poly(pts);
}
function shieldShape(cx, cy, w, h) {
  const hw = w / 2, hh = h / 2;
  return poly([
    [cx - hw, cy - hh],
    [cx - hw * 0.72, cy - hh],
    [cx + hw * 0.72, cy - hh],
    [cx + hw, cy - hh],
    [cx + hw, cy + hh * 0.05],
    [cx + hw * 0.82, cy + hh * 0.48],
    [cx + hw * 0.45, cy + hh * 0.82],
    [cx, cy + hh],
    [cx - hw * 0.45, cy + hh * 0.82],
    [cx - hw * 0.82, cy + hh * 0.48],
    [cx - hw, cy + hh * 0.05],
  ]);
}
function diamond(cx, cy, w, h) {
  return poly([[cx, cy - h / 2], [cx + w / 2, cy], [cx, cy + h / 2], [cx - w / 2, cy]]);
}
function flameShape(cx, cy, w, h) {
  return poly([
    [cx, cy - h / 2],
    [cx + w * 0.22, cy - h * 0.16],
    [cx + w * 0.42, cy + h * 0.02],
    [cx + w * 0.34, cy + h * 0.26],
    [cx + w * 0.12, cy + h * 0.5],
    [cx - w * 0.16, cy + h * 0.46],
    [cx - w * 0.4, cy + h * 0.2],
    [cx - w * 0.3, cy - h * 0.06],
    [cx - w * 0.1, cy - h * 0.22],
  ]);
}
function dropletShape(cx, cy, w, h) {
  return poly([
    [cx, cy - h / 2],
    [cx + w * 0.38, cy + h * 0.04],
    [cx + w * 0.3, cy + h * 0.3],
    [cx, cy + h * 0.5],
    [cx - w * 0.3, cy + h * 0.3],
    [cx - w * 0.38, cy + h * 0.04],
  ]);
}
function boltShape(cx, cy, w, h) {
  return poly([
    [cx + w * 0.1, cy - h / 2],
    [cx - w * 0.4, cy + h * 0.08],
    [cx - w * 0.02, cy + h * 0.08],
    [cx - w * 0.16, cy + h / 2],
    [cx + w * 0.4, cy - h * 0.12],
    [cx + w * 0.02, cy - h * 0.12],
  ]);
}

// ---------------------------------------------------------------- 5x7 labels
const FONT = {
  A: ['01110', '10001', '10001', '11111', '10001', '10001', '10001'],
  B: ['11110', '10001', '10001', '11110', '10001', '10001', '11110'],
  C: ['01111', '10000', '10000', '10000', '10000', '10000', '01111'],
  D: ['11110', '10001', '10001', '10001', '10001', '10001', '11110'],
  E: ['11111', '10000', '10000', '11110', '10000', '10000', '11111'],
  F: ['11111', '10000', '10000', '11110', '10000', '10000', '10000'],
  G: ['01111', '10000', '10000', '10111', '10001', '10001', '01111'],
  H: ['10001', '10001', '10001', '11111', '10001', '10001', '10001'],
  I: ['11111', '00100', '00100', '00100', '00100', '00100', '11111'],
  J: ['00111', '00010', '00010', '00010', '00010', '10010', '01100'],
  K: ['10001', '10010', '10100', '11000', '10100', '10010', '10001'],
  L: ['10000', '10000', '10000', '10000', '10000', '10000', '11111'],
  M: ['10001', '11011', '10101', '10101', '10001', '10001', '10001'],
  N: ['10001', '11001', '10101', '10011', '10001', '10001', '10001'],
  O: ['01110', '10001', '10001', '10001', '10001', '10001', '01110'],
  P: ['11110', '10001', '10001', '11110', '10000', '10000', '10000'],
  Q: ['01110', '10001', '10001', '10001', '10101', '10010', '01101'],
  R: ['11110', '10001', '10001', '11110', '10100', '10010', '10001'],
  S: ['01111', '10000', '10000', '01110', '00001', '00001', '11110'],
  T: ['11111', '00100', '00100', '00100', '00100', '00100', '00100'],
  U: ['10001', '10001', '10001', '10001', '10001', '10001', '01110'],
  V: ['10001', '10001', '10001', '10001', '10001', '01010', '00100'],
  W: ['10001', '10001', '10001', '10101', '10101', '11011', '10001'],
  X: ['10001', '10001', '01010', '00100', '01010', '10001', '10001'],
  Y: ['10001', '10001', '01010', '00100', '00100', '00100', '00100'],
  Z: ['11111', '00001', '00010', '00100', '01000', '10000', '11111'],
  0: ['01110', '10011', '10101', '10101', '10101', '11001', '01110'],
  1: ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  2: ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
  3: ['11110', '00001', '00001', '01110', '00001', '00001', '11110'],
  4: ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
  5: ['11111', '10000', '11110', '00001', '00001', '10001', '01110'],
  6: ['01110', '10000', '10000', '11110', '10001', '10001', '01110'],
  7: ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  8: ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
  9: ['01110', '10001', '10001', '01111', '00001', '00001', '01110'],
  '_': ['00000', '00000', '00000', '00000', '00000', '00000', '11111'],
  '-': ['00000', '00000', '00000', '11111', '00000', '00000', '00000'],
  '.': ['00000', '00000', '00000', '00000', '00000', '01100', '01100'],
  ' ': ['00000', '00000', '00000', '00000', '00000', '00000', '00000'],
};

function textWidth(str, scale) { return str.length * 6 * scale - scale; }

function drawText(cv, str, x, y, scale, color, align = 'left') {
  str = String(str).toUpperCase();
  let cx = align === 'center' ? x - textWidth(str, scale) / 2 : align === 'right' ? x - textWidth(str, scale) : x;
  for (const ch of str) {
    const rows = FONT[ch] || FONT[' '];
    for (let ry = 0; ry < 7; ry++) {
      for (let rx = 0; rx < 5; rx++) {
        if (rows[ry][rx] === '1') {
          cv.paint(rrect(cx + rx * scale + scale / 2, y + ry * scale + scale / 2, scale, scale, 0), solid(color));
        }
      }
    }
    cx += 6 * scale;
  }
}

// ---------------------------------------------------------------- registry
const groups = { ui: [], heroes: [], bg: [] };

function make(group, name, w, h, fn) {
  const cv = new Canvas(w, h);
  fn(cv);
  groups[group].push({ name, w, h, cv });
}

// ---------------------------------------------------------------- ui: slots
const GOLD = {
  hi: hex('#ffe9a8'), mid: hex('#e8b64a'), dark: hex('#8a5a14'), edge: hex('#5a3608'),
};

// Металлическая окантовка: тёмный контур, цветной кант, золотая жила, тёмное окно.
function slotBase(cv, pal, w = 190, h = 220, shield = false) {
  const cx = w / 2, cy = h / 2;
  const shape = shield ? shieldShape(cx, cy, w - 10, h - 8) : rrect(cx, cy, w - 10, h - 10, 24);
  cv.paint(offsetShape(shape, 8), solid(hex('#120d13')));
  cv.paint(offsetShape(shape, 5), solid(pal.edge));
  cv.paint(shape, vgrad3(pal.top, pal.mid, pal.bottom, h));
  // блик по верхней кромке
  cv.paint(offsetShape(shape, 2), (x, y) => [pal.hi[0], pal.hi[1], pal.hi[2], clamp(1 - y / (h * 0.45), 0, 1) * 0.5]);
  // золотая жила
  const goldLine = shield ? shieldShape(cx, cy, w - 22, h - 20) : rrect(cx, cy, w - 22, h - 22, 19);
  cv.paint(goldLine, vgrad3(GOLD.hi, GOLD.mid, GOLD.dark, h));
  const goldCut = shield ? shieldShape(cx, cy, w - 30, h - 30) : rrect(cx, cy, w - 30, h - 30, 16);
  cv.paint(goldCut, vgrad3(pal.top, pal.mid, pal.bottom, h));
  // тёмное окно под портрет
  const win = shield ? shieldShape(cx, cy + 2, w - 42, h - 46) : rrect(cx, cy + 2, w - 42, h - 46, 13);
  cv.paint(win, solid(hex('#16101a')));
  cv.paint(offsetShape(win, 4), rgrad(cx, cy - 20, w * 0.75, hex('#2c2438'), hex('#0d0a11'), 1.4));
  // фаска окна
  cv.paint(offsetShape(win, 1), (x, y) => [0, 0, 0, clamp(0.55 - y / h, 0.05, 0.5)]);
  // уголки-накладки
  if (!shield) {
    for (const p of [[15, 15], [w - 15, 15], [15, h - 15], [w - 15, h - 15]]) {
      cv.paint(circle(p[0] + 1, p[1] + 2, 7), withAlpha(hex('#000000'), 0.4));
      cv.paint(circle(p[0], p[1], 6), rgrad(p[0] - 2, p[1] - 2, 8, GOLD.hi, GOLD.dark, 1.2));
      cv.paint(circle(p[0], p[1], 3), solid(GOLD.edge));
    }
  }
  // самоцвет по центру верхней кромки
  const gy = shield ? 16 : 13;
  cv.paint(diamond(cx, gy + 2, 26, 26), solid(hex('#1a1012')));
  cv.paint(diamond(cx, gy, 22, 24), vgrad3(pal.gemHi, pal.gem, pal.gemDark, 24));
  cv.paint(diamond(cx - 3, gy - 3, 9, 10), withAlpha(WHITE, 0.5));
  // боковые заклёпки
  for (const side of [-1, 1]) {
    for (const yy of [h * 0.4, h * 0.62]) {
      cv.paint(circle(cx + side * (w / 2 - 9), yy, 3.2), solid(GOLD.edge));
      cv.paint(circle(cx + side * (w / 2 - 9) - 0.8, yy - 0.8, 1.6), solid(GOLD.hi));
    }
  }
}

function slotShield(cv, pal, w = 190, h = 220) {
  // бирюзовое свечение вокруг щита-Танка (Провокация) — одинаковое для обеих сторон
  softPaint(cv, shieldShape(w / 2, h / 2, w - 2, h), hex('#66c8ff'), 22, 1.0);
  slotBase(cv, pal, w, h, true);
  // гравировка-молния на нижней части щита
  const cx = w / 2, cy = h / 2;
  cv.paint(poly([[cx - 18, cy + 30], [cx - 4, cy + 46], [cx - 2, cy + 62], [cx + 16, cy + 44],
    [cx + 4, cy + 42], [cx + 8, cy + 30]]), withAlpha(GOLD.hi, 0.55));
}

const SLOT_PAL = {
  enemy: { top: hex('#8a3540'), mid: hex('#5f1f2b'), bottom: hex('#35101a'), edge: hex('#240a10'), hi: hex('#c06064'),
    gem: hex('#c8323c'), gemHi: hex('#ff7a72'), gemDark: hex('#5a0f16'), glow: hex('#ff8a6a') },
  ally: { top: hex('#3f6cb8'), mid: hex('#274a8c'), bottom: hex('#152a55'), edge: hex('#0c1730'), hi: hex('#7aa4e8'),
    gem: hex('#3f8ae0'), gemHi: hex('#8fd0ff'), gemDark: hex('#12305a'), glow: hex('#66c8ff') },
  empty: { top: hex('#5a5764'), mid: hex('#3b3945'), bottom: hex('#23222b'), edge: hex('#141319'), hi: hex('#8a8796'),
    gem: hex('#5f5c6a'), gemHi: hex('#9a97a6'), gemDark: hex('#2a2833'), glow: hex('#8a8796') },
};

make('ui', 'slot_enemy', 190, 220, cv => slotBase(cv, SLOT_PAL.enemy));
make('ui', 'slot_ally', 190, 220, cv => slotBase(cv, SLOT_PAL.ally));
make('ui', 'slot_tank_enemy', 190, 220, cv => slotShield(cv, SLOT_PAL.enemy));
make('ui', 'slot_tank_ally', 190, 220, cv => slotShield(cv, SLOT_PAL.ally));
make('ui', 'slot_empty', 190, 220, cv => {
  cv.paint(rrect(95, 112, 186, 216, 24), solid(hex('#151319')));
  cv.paint(rrect(95, 110, 176, 208, 20), vgrad3(hex('#8a8796'), hex('#5a5764'), hex('#33313c'), 220));
  cv.paint(rrect(95, 114, 152, 178, 12), rgrad(95, 96, 130, hex('#2e2b36'), hex('#121016'), 1.5));
  // фаска и трещины
  cv.paint(offsetShape(rrect(95, 110, 168, 200, 18), 2), withAlpha(hex('#000000'), 0.25));
  cv.paint(capsule(52, 60, 76, 92, 2.4), withAlpha(hex('#b8b5c4'), 0.55));
  cv.paint(capsule(76, 92, 68, 120, 1.8), withAlpha(hex('#b8b5c4'), 0.55));
  cv.paint(capsule(130, 150, 148, 174, 2), withAlpha(hex('#b8b5c4'), 0.5));
  // каменные уголки
  for (const p of [[16, 16], [174, 16], [16, 204], [174, 204]]) {
    cv.paint(circle(p[0], p[1], 7), solid(hex('#2a2832')));
    cv.paint(circle(p[0] - 1, p[1] - 1, 4.5), solid(hex('#8a8796')));
  }
  cv.paint(diamond(95, 13, 26, 20), solid(hex('#22212a')));
  cv.paint(diamond(95, 13, 18, 14), solid(hex('#6a6776')));
});

// ---------------------------------------------------------------- ui: cards
const CARD_PAL = {
  strike: { top: hex('#4a7ec8'), mid: hex('#2c56a0'), bottom: hex('#152e60'), edge: hex('#0b1730'),
    gem: hex('#3f8ae0'), gemHi: hex('#8fd0ff'), gemDark: hex('#12305a'), art: [hex('#2a4c8f'), hex('#8fd0ff')] },
  magic: { top: hex('#e0662e'), mid: hex('#a83a1a'), bottom: hex('#5e1a0c'), edge: hex('#2a0a04'),
    gem: hex('#e05a2a'), gemHi: hex('#ffb060'), gemDark: hex('#6a1a08'), art: [hex('#a8341a'), hex('#ffcf6a')] },
  support: { top: hex('#e8b44a'), mid: hex('#b07a1c'), bottom: hex('#64430c'), edge: hex('#2c1c04'),
    gem: hex('#e8b44a'), gemHi: hex('#ffe9a8'), gemDark: hex('#6a4a10'), art: [hex('#a87a20'), hex('#ffe9a8')] },
  spell: { top: hex('#9a5fd8'), mid: hex('#6a32a8'), bottom: hex('#361660'), edge: hex('#160828'),
    gem: hex('#8f55cc'), gemHi: hex('#d8b0ff'), gemDark: hex('#3a1a6b'), art: [hex('#5a2a8f'), hex('#d8a0ff')] },
};

function cardFrame(cv, pal, w = 170, h = 235) {
  const cx = w / 2, cy = h / 2;
  cv.paint(rrect(cx, cy, w - 2, h - 2, 19), solid(hex('#120d13')));
  cv.paint(rrect(cx, cy, w - 8, h - 8, 16), vgrad3(pal.top, pal.mid, pal.bottom, h));
  // верхний блик и нижнее затемнение
  cv.paint(rrect(cx, cy, w - 10, h - 10, 15), (x, y) => [0, 0, 0, clamp((y - h * 0.62) / (h * 0.5), 0, 1) * 0.35]);
  // золотая жила
  cv.paint(rrect(cx, cy, w - 14, h - 14, 13), vgrad3(GOLD.hi, GOLD.mid, GOLD.dark, h));
  cv.paint(rrect(cx, cy, w - 20, h - 20, 11), vgrad3(pal.top, pal.mid, pal.bottom, h));
  // окно арта
  const artH = h - 96;
  cv.paint(rrect(cx, 112, w - 30, artH, 10), solid(hex('#1c1520')));
  cv.paint(rrect(cx, 112, w - 34, artH - 4, 9), (x, y) => {
    const t = clamp(Math.hypot(x - cx, y - 112) / (w * 0.62), 0, 1);
    return mix(hex('#332a40'), hex('#0f0b14'), t);
  });
  // нижняя плашка под название
  cv.paint(rrect(cx, h - 28, w - 28, 40, 8), solid(hex('#140e16')));
  cv.paint(rrect(cx, h - 30, w - 32, 34, 7), vgrad3(shade(pal.mid, 0.8), shade(pal.mid, 0.55), shade(pal.bottom, 0.8), 34));
  cv.paint(rrect(cx, h - 44, w - 30, 3, 1.5), withAlpha(GOLD.mid, 0.9));
  // гнёзда под цену и владельца
  cv.paint(circle(27, 27, 18), solid(hex('#1a1218')));
  cv.paint(circle(27, 27, 15), rgrad(24, 23, 20, hex('#4a4050'), hex('#221a26'), 1.2));
  cv.paint(circle(w - 28, 28, 18), solid(hex('#1a1218')));
  cv.paint(circle(w - 28, 28, 15), rgrad(w - 31, 24, 20, hex('#4a4050'), hex('#221a26'), 1.2));
  // верхний самоцвет
  cv.paint(diamond(cx, 11, 16, 15), solid(hex('#1a1012')));
  cv.paint(diamond(cx, 10, 12, 12), vgrad3(pal.gemHi, pal.gem, pal.gemDark, 12));
  // блики по углам
  cv.paint(capsule(8, 16, 14, 10, 2), withAlpha(WHITE, 0.35));
  cv.paint(capsule(w - 8, h - 16, w - 14, h - 10, 2), withAlpha(GOLD.hi, 0.4));
}

for (const k of ['strike', 'magic', 'support', 'spell']) {
  make('ui', 'card_' + k, 170, 235, cv => cardFrame(cv, CARD_PAL[k]));
}

make('ui', 'card_back', 170, 235, cv => {
  const cx = 85, cy = 117;
  cv.paint(rrect(cx, cy, 168, 233, 18), solid(hex('#120d13')));
  cv.paint(rrect(cx, cy, 160, 225, 15), vgrad3(hex('#3f74c8'), hex('#234a8a'), hex('#10224a'), 235));
  cv.paint(rrect(cx, cy, 148, 213, 12), vgrad3(GOLD.hi, GOLD.mid, GOLD.dark, 235));
  cv.paint(rrect(cx, cy, 140, 205, 10), rgrad(cx, cy - 20, 140, hex('#2c5aa8'), hex('#0e1c3c'), 1.4));
  cv.paint(diamond(cx, cy, 100, 132), withAlpha(GOLD.mid, 0.22));
  cv.paint(diamond(cx, cy, 82, 110), withAlpha(GOLD.hi, 0.30));
  cv.paint(ring(cx, cy, 34, 4), solid(GOLD.mid));
  cv.paint(ring(cx, cy, 24, 3), solid(hex('#8fd0ff')));
  let prev = null;
  for (let i = 0; i <= 46; i++) {
    const a = i * 0.32, r = 2 + i * 0.7;
    const px = cx + Math.cos(a) * r, py = cy + Math.sin(a) * r;
    if (prev) cv.paint(capsule(prev[0], prev[1], px, py, 2.6), solid(GOLD.hi));
    prev = [px, py];
  }
  for (const p of [[14, 14], [156, 14], [14, 221], [156, 221]]) {
    cv.paint(circle(p[0], p[1], 5), solid(GOLD.mid));
    cv.paint(circle(p[0], p[1], 2.2), solid(GOLD.dark));
  }
});

make('ui', 'card_back_enemy', 170, 235, cv => {
  // рубашка врага: бордовая с золотым орнаментом (своя — синяя)
  const cx = 85, cy = 117;
  cv.paint(rrect(cx, cy, 168, 233, 18), solid(hex('#160d10')));
  cv.paint(rrect(cx, cy, 160, 225, 15), vgrad3(hex('#8a3540'), hex('#5f1f2b'), hex('#35101a'), 235));
  cv.paint(rrect(cx, cy, 148, 213, 12), vgrad3(GOLD.hi, GOLD.mid, GOLD.dark, 235));
  cv.paint(rrect(cx, cy, 140, 205, 10), rgrad(cx, cy - 20, 140, hex('#6a2432'), hex('#200810'), 1.4));
  cv.paint(diamond(cx, cy, 100, 132), withAlpha(GOLD.mid, 0.22));
  cv.paint(diamond(cx, cy, 82, 110), withAlpha(GOLD.hi, 0.30));
  cv.paint(ring(cx, cy, 34, 4), solid(GOLD.mid));
  cv.paint(ring(cx, cy, 24, 3), solid(hex('#e8a0a8')));
  let prev = null;
  for (let i = 0; i <= 46; i++) {
    const a = i * 0.32, r = 2 + i * 0.7;
    const px = cx + Math.cos(a) * r, py = cy + Math.sin(a) * r;
    if (prev) cv.paint(capsule(prev[0], prev[1], px, py, 2.6), solid(GOLD.hi));
    prev = [px, py];
  }
  for (const p of [[14, 14], [156, 14], [14, 221], [156, 221]]) {
    cv.paint(circle(p[0], p[1], 5), solid(GOLD.mid));
    cv.paint(circle(p[0], p[1], 2.2), solid(GOLD.dark));
  }
});

// ---------------------------------------------------------------- ui: icons
function iconBase(cv, tint) {
  cv.paint(circle(33, 34, 29), withAlpha(hex('#000000'), 0.45));
  cv.paint(circle(32, 32, 28), solid(hex('#1a1520')));
  cv.paint(circle(32, 31, 25), rgrad(24, 22, 34, tint, shade(tint, 0.45), 1.3));
}
function iconHeart(cv, color) {
  cv.paint(heartShape(32, 34, 46), solid(hex('#1a1014')));
  cv.paint(heartShape(32, 32, 42), vgrad3(tint(color, 0.45), color, shade(color, 0.55), 64));
  // глянцевый блик
  cv.paint(ellipse(23, 21, 8, 5), withAlpha(WHITE, 0.55));
  cv.paint(ellipse(41, 20, 4, 3), withAlpha(WHITE, 0.25));
  cv.paint(ellipse(32, 43, 12, 6), withAlpha(hex('#000000'), 0.12));
}
make('ui', 'heart_red', 64, 64, cv => iconHeart(cv, C.red));
make('ui', 'heart_green', 64, 64, cv => iconHeart(cv, C.green));
make('ui', 'shield_chip', 64, 64, cv => {
  cv.paint(shieldShape(32, 34, 50, 56), solid(hex('#121826')));
  cv.paint(shieldShape(32, 33, 46, 52), vgrad3(hex('#9fd8ff'), hex('#3f8ae0'), hex('#1c3f78'), 64));
  cv.paint(shieldShape(32, 33, 32, 38), withAlpha(hex('#0d1a30'), 0.35));
  cv.paint(capsule(20, 26, 22, 44, 2.6), withAlpha(WHITE, 0.55));
  cv.paint(circle(26, 20, 3), withAlpha(WHITE, 0.5));
});
make('ui', 'crystal_on', 64, 64, cv => {
  // гранёный кристалл маны
  softPaint(cv, ellipse(32, 34, 24, 28), hex('#7fe7ff'), 10, 0.55);
  cv.paint(poly([[32, 4], [48, 24], [44, 48], [32, 60], [20, 48], [16, 24]]), solid(hex('#0d2430')));
  cv.paint(poly([[32, 7], [45, 25], [41, 46], [32, 56], [23, 46], [19, 25]]),
    vgrad3(hex('#c8f8ff'), hex('#5fd8ea'), hex('#1a8aa8'), 60));
  cv.paint(poly([[32, 7], [32, 56], [23, 46], [19, 25]]), withAlpha(WHITE, 0.22));
  cv.paint(poly([[32, 9], [39, 24], [32, 26]]), withAlpha(WHITE, 0.8));
  cv.paint(poly([[26, 30], [32, 34], [26, 50]]), withAlpha(hex('#0a4a5a'), 0.35));
});
make('ui', 'crystal_off', 64, 64, cv => {
  cv.paint(poly([[32, 4], [48, 24], [44, 48], [32, 60], [20, 48], [16, 24]]), solid(hex('#15131b')));
  cv.paint(poly([[32, 7], [45, 25], [41, 46], [32, 56], [23, 46], [19, 25]]),
    vgrad3(hex('#6a6878'), hex('#45434f'), hex('#2a2833'), 60));
  cv.paint(poly([[32, 7], [32, 56], [23, 46], [19, 25]]), withAlpha(hex('#000000'), 0.15));
  cv.paint(poly([[32, 9], [39, 24], [32, 26]]), withAlpha(WHITE, 0.18));
});
make('ui', 'cost_gem', 64, 64, cv => {
  cv.paint(circle(32, 34, 29), withAlpha(hex('#000000'), 0.45));
  cv.paint(circle(32, 32, 28), solid(hex('#0e1a30')));
  cv.paint(circle(32, 31, 25), rgrad(24, 21, 32, hex('#a8e0ff'), hex('#2c6ac8'), 1.1));
  cv.paint(circle(32, 31, 19), rgrad(26, 23, 26, hex('#5f9fe8'), hex('#1d4380'), 1.2));
  cv.paint(circle(32, 31, 19), withAlpha(hex('#0a1630'), 0.18));
  cv.paint(ellipse(23, 20, 8, 5), withAlpha(WHITE, 0.7));
  cv.paint(circle(40, 40, 3), withAlpha(WHITE, 0.25));
});
make('ui', 'skull', 64, 64, cv => {
  cv.paint(circle(32, 31, 25), withAlpha(hex('#000000'), 0.35));
  cv.paint(circle(33, 29, 24), solid(hex('#1a1418')));
  cv.paint(circle(32, 28, 21), vgrad3(hex('#f4ecd8'), hex('#d8cdb2'), hex('#8f8570'), 60));
  cv.paint(rrect(32, 45, 26, 16, 6), solid(hex('#d8cdb2')));
  // скулы
  cv.paint(ellipse(32, 46, 13, 7), solid(hex('#cfc3a6')));
  // глазницы
  cv.paint(ellipse(23, 28, 8, 9), solid(hex('#231a20')));
  cv.paint(ellipse(41, 28, 8, 9), solid(hex('#231a20')));
  cv.paint(circle(24, 27, 2), withAlpha(hex('#8a1a24'), 0.9));
  cv.paint(circle(40, 27, 2), withAlpha(hex('#8a1a24'), 0.9));
  // нос
  cv.paint(poly([[32, 34], [37, 42], [27, 42]]), solid(hex('#33262c')));
  // зубы
  for (let i = 0; i < 4; i++) cv.paint(rrect(23 + i * 6, 48, 4, 9, 1.5), solid(hex('#6a6050')));
  cv.paint(capsule(20, 16, 26, 24, 2), withAlpha(WHITE, 0.35));
});
make('ui', 'lock', 64, 64, cv => {
  cv.paint(ring(32, 24, 14, 6), solid(hex('#b9b3c9')));
  outlined(cv, rrect(32, 40, 34, 26, 6), solid(C.gold), 3);
  cv.paint(circle(32, 38, 4), solid(hex('#3a2a10')));
  cv.paint(rrect(32, 45, 4, 10, 2), solid(hex('#3a2a10')));
});
function iconSword(cv) {
  cv.paint(capsule(18, 46, 44, 20, 6), solid(C.steel));
  cv.paint(poly([[44, 20], [52, 12], [48, 24]]), solid(hex('#c9d6e8')));
  cv.paint(capsule(16, 48, 26, 38, 5), solid(C.gold));
  cv.paint(capsule(38, 26, 48, 36, 4), solid(C.gold));
  cv.paint(circle(16, 48, 5), solid(C.goldDark));
}
make('ui', 'ic_sword', 64, 64, cv => { iconBase(cv, hex('#22304a')); iconSword(cv); });
make('ui', 'ic_fire', 64, 64, cv => {
  outlined(cv, flameShape(32, 34, 34, 46), solid(C.orange), 3);
  cv.paint(flameShape(32, 38, 18, 26), solid(hex('#ffd24a')));
});
make('ui', 'ic_shield', 64, 64, cv => {
  outlined(cv, shieldShape(32, 33, 42, 48), solid(C.blue), 3);
  cv.paint(rrect(32, 22, 5, 18, 2), withAlpha(WHITE, 0.55));
});
make('ui', 'ic_heart', 64, 64, cv => iconHeart(cv, C.green));
make('ui', 'ic_poison', 64, 64, cv => {
  outlined(cv, dropletShape(32, 34, 34, 46), solid(C.green), 3);
  cv.paint(circle(25, 30, 5), withAlpha(WHITE, 0.45));
});
make('ui', 'ic_ice', 64, 64, cv => {
  const col = solid(hex('#9fe8ff'));
  for (let i = 0; i < 3; i++) {
    const a = i * Math.PI / 3;
    const dx = Math.cos(a) * 22, dy = Math.sin(a) * 22;
    cv.paint(capsule(32 - dx, 32 - dy, 32 + dx, 32 + dy, 3), col);
    for (const s of [-1, 1]) {
      const bx = 32 + dx * 0.55 * s, by = 32 + dy * 0.55 * s;
      cv.paint(capsule(bx, by, bx + Math.cos(a + 1.2) * 8, by + Math.sin(a + 1.2) * 8, 2), col);
      cv.paint(capsule(bx, by, bx + Math.cos(a - 1.2) * 8, by + Math.sin(a - 1.2) * 8, 2), col);
    }
  }
});
make('ui', 'ic_pierce', 64, 64, cv => {
  cv.paint(shieldShape(28, 32, 32, 40), solid(hex('#2a4c8f')));
  cv.paint(capsule(10, 42, 46, 18, 3), solid(C.gold));
  cv.paint(poly([[46, 18], [58, 12], [54, 26]]), solid(C.gold));
});
make('ui', 'ic_aoe', 64, 64, cv => {
  for (const p of [[20, 20], [44, 20], [32, 42]]) {
    cv.paint(ring(p[0], p[1], 8, 4), solid(C.magic));
    cv.paint(circle(p[0], p[1], 3), solid(C.magic));
  }
  cv.paint(circle(32, 28, 2), solid(WHITE));
});
make('ui', 'ic_draw', 64, 64, cv => {
  outlined(cv, rrect(26, 32, 28, 38, 5), solid(hex('#d9d3c4')), 3);
  cv.paint(capsule(34, 22, 50, 22, 3), solid(C.green));
  cv.paint(capsule(42, 14, 42, 30, 3), solid(C.green));
});
make('ui', 'ic_energy', 64, 64, cv => {
  cv.paint(circle(32, 32, 27), withAlpha(hex('#7fe7ff'), 0.18));
  outlined(cv, boltShape(32, 32, 40, 52), solid(hex('#9ff0ff')), 4);
  cv.paint(boltShape(32, 32, 22, 34), solid(WHITE));
});
make('ui', 'ic_fist', 64, 64, cv => {
  outlined(cv, rrect(32, 38, 38, 28, 8), solid(hex('#e0a878')), 3);
  for (let i = 0; i < 4; i++) cv.paint(rrect(18 + i * 9, 20, 8, 10, 4), solid(hex('#e0a878')));
  cv.paint(rrect(32, 46, 20, 4, 2), withAlpha(hex('#8a5a34'), 0.7));
});
make('ui', 'ic_break', 64, 64, cv => {
  cv.paint(shieldShape(32, 33, 44, 50), solid(hex('#2a4c8f')));
  cv.paint(poly([[32, 10], [26, 28], [36, 30], [28, 50], [34, 46], [36, 30], [26, 28]]), solid(hex('#1d1a26')));
  cv.paint(poly([[32, 14], [28, 28], [34, 30], [30, 46]]), solid(C.gold));
});
make('ui', 'ic_burn', 64, 64, cv => {
  outlined(cv, rrect(32, 36, 30, 34, 4), solid(hex('#c9b48a')), 2);
  cv.paint(flameShape(32, 36, 26, 34), solid(C.orange));
  cv.paint(flameShape(32, 40, 12, 18), solid(hex('#ffd24a')));
});
make('ui', 'ic_star', 64, 64, cv => {
  cv.paint(starShape(32, 35, 28, 12, 5), solid(hex('#5a3608')));
  cv.paint(starShape(32, 32, 26, 11, 5), vgrad3(hex('#fff0b0'), C.gold, hex('#a06a12'), 64));
  cv.paint(starShape(30, 28, 12, 5, 5), withAlpha(WHITE, 0.45));
});
make('ui', 'ic_check', 64, 64, cv => {
  outlined(cv, circle(32, 32, 28), solid(C.green), 3);
  cv.paint(capsule(18, 33, 28, 43, 5), solid(WHITE));
  cv.paint(capsule(28, 43, 46, 22, 5), solid(WHITE));
});
make('ui', 'ic_hand', 64, 64, cv => {
  outlined(cv, rrect(32, 40, 26, 24, 9), solid(hex('#f2c9a0')), 3);
  outlined(cv, capsule(36, 32, 44, 12, 7), solid(hex('#f2c9a0')), 3);
  outlined(cv, capsule(27, 40, 21, 20, 6), solid(hex('#f2c9a0')), 3);
  outlined(cv, capsule(32, 46, 33, 28, 6), solid(hex('#e8b888')), 2);
  cv.paint(rrect(26, 34, 8, 4, 2), withAlpha(WHITE, 0.4));
});
make('ui', 'ic_video', 64, 64, cv => {
  outlined(cv, rrect(32, 32, 50, 36, 8), solid(hex('#2a2140')), 3);
  cv.paint(poly([[26, 18], [26, 46], [46, 32]]), solid(WHITE));
});

// ---------------------------------------------------------------- ui: мягкие формы и иконки кнопок
// Мягкая заливка: альфа плавно спадает от границы формы на ±blur пикселей (тени, блики).
function softPaint(cv, shape, color, blur, alpha) {
  const b = shape.bbox;
  const x0 = Math.max(0, Math.floor(b[0] - blur)), y0 = Math.max(0, Math.floor(b[1] - blur));
  const x1 = Math.min(cv.w - 1, Math.ceil(b[2] + blur)), y1 = Math.min(cv.h - 1, Math.ceil(b[3] + blur));
  for (let y = y0; y <= y1; y++) {
    for (let x = x0; x <= x1; x++) {
      const d = shape.d(x + 0.5, y + 0.5);
      const t = clamp((d + blur) / (2 * blur), 0, 1);
      const a = alpha * (1 - t * t * (3 - 2 * t));
      if (a > 0.002) cv.blend(x, y, color[0], color[1], color[2], a);
    }
  }
}
function arc(cv, cx, cy, r, a0, a1, w, fill) {
  const steps = Math.max(6, Math.ceil(Math.abs(a1 - a0) * r / 6));
  for (let i = 0; i < steps; i++) {
    const t0 = a0 + (a1 - a0) * i / steps, t1 = a0 + (a1 - a0) * (i + 1) / steps;
    cv.paint(capsule(cx + Math.cos(t0) * r, cy + Math.sin(t0) * r, cx + Math.cos(t1) * r, cy + Math.sin(t1) * r, w), fill);
  }
}
// тень карты: тёмный мягкий прямоугольник, под картой смещается при подъёме
make('ui', 'card_shadow', 220, 290, cv => softPaint(cv, rrect(110, 145, 168, 232, 18), hex('#000000'), 20, 0.62));
// блик: мягкое белое пятно, ездит по карте вслед за курсором
make('ui', 'fx_glow', 128, 128, cv => softPaint(cv, circle(64, 64, 6), WHITE, 56, 1));
// подсветка под картой/слотом
make('ui', 'fx_halo', 128, 128, cv => softPaint(cv, rrect(64, 64, 84, 84, 18), WHITE, 20, 0.9));

make('ui', 'ic_swords', 64, 64, cv => {
  for (const m of [1, -1]) {
    const X = (x) => 32 + (x - 32) * m;
    cv.paint(capsule(X(14), 50, X(46), 16, 5), solid(hex('#dfe8f5')));
    cv.paint(poly([[X(46), 16], [X(54), 8], [X(50), 20]]), solid(WHITE));
    cv.paint(capsule(X(12), 44, X(22), 54, 4), solid(C.gold));
    cv.paint(circle(X(12), 54, 4), solid(C.goldDark));
  }
});
make('ui', 'ic_next', 64, 64, cv => {
  outlined(cv, poly([[14, 24], [34, 24], [34, 12], [54, 32], [34, 52], [34, 40], [14, 40]]), solid(WHITE), 3);
});
make('ui', 'ic_retry', 64, 64, cv => {
  arc(cv, 32, 33, 18, -0.6, 4.3, 5, solid(OUTLINE));
  arc(cv, 32, 33, 18, -0.6, 4.3, 3, solid(WHITE));
  outlined(cv, poly([[44, 6], [56, 24], [36, 24]]), solid(WHITE), 2);
});
make('ui', 'ic_refresh', 64, 64, cv => {
  arc(cv, 32, 32, 18, 0.3, 2.7, 4, solid(WHITE));
  arc(cv, 32, 32, 18, 3.4, 5.8, 4, solid(WHITE));
  cv.paint(poly([[10, 26], [22, 26], [14, 38]]), solid(WHITE));
  cv.paint(poly([[54, 38], [42, 38], [50, 26]]), solid(WHITE));
});
make('ui', 'ic_crown', 64, 64, cv => {
  outlined(cv, poly([[10, 46], [10, 18], [22, 30], [32, 12], [42, 30], [54, 18], [54, 46]]), solid(C.gold), 3);
  cv.paint(rrect(32, 46, 44, 8, 3), solid(C.goldDark));
  cv.paint(circle(32, 32, 4), solid(C.red));
});
make('ui', 'ic_coin', 64, 64, cv => {
  cv.paint(circle(32, 35, 26), withAlpha(hex('#000000'), 0.35));
  cv.paint(circle(32, 32, 25), solid(hex('#5a3608')));
  cv.paint(circle(32, 31, 23), vgrad3(hex('#fff0b0'), C.gold, hex('#b07a1c'), 64));
  cv.paint(circle(32, 31, 18), solid(hex('#c8952c')));
  cv.paint(circle(32, 31, 17), rgrad(27, 26, 22, hex('#ffe9a8'), hex('#b07a1c'), 1.1));
  // звезда на монете
  cv.paint(starShape(32, 31, 11, 4.5, 5), solid(hex('#8a5a14')));
  cv.paint(starShape(32, 30, 10, 4, 5), solid(hex('#ffe9a8')));
  cv.paint(ellipse(24, 20, 7, 4), withAlpha(WHITE, 0.55));
});
// меню и настройки
make('ui', 'ic_gear', 64, 64, cv => {
  const teeth = [];
  for (let i = 0; i < 8; i++) {
    const a = i * Math.PI / 4;
    teeth.push(capsule(32 + Math.cos(a) * 16, 32 + Math.sin(a) * 16, 32 + Math.cos(a) * 25, 32 + Math.sin(a) * 25, 5));
  }
  for (const t of teeth) cv.paint(offsetShape(t, -2.5), solid(OUTLINE));
  cv.paint(circle(32, 32, 21), solid(OUTLINE));
  for (const t of teeth) cv.paint(t, solid(hex('#d8d6e2')));
  cv.paint(circle(32, 32, 18), solid(hex('#d8d6e2')));
  cv.paint(circle(32, 32, 8), solid(hex('#464455')));
});
function speaker(cv) {
  outlined(cv, poly([[10, 24], [20, 24], [32, 12], [32, 52], [20, 40], [10, 40]]), solid(WHITE), 3);
}
make('ui', 'ic_sound_on', 64, 64, cv => {
  speaker(cv);
  arc(cv, 34, 32, 10, -0.9, 0.9, 2.5, solid(WHITE));
  arc(cv, 34, 32, 18, -0.9, 0.9, 2.5, solid(WHITE));
});
make('ui', 'ic_sound_off', 64, 64, cv => {
  speaker(cv);
  cv.paint(capsule(40, 22, 56, 42, 3), solid(C.red));
  cv.paint(capsule(56, 22, 40, 42, 3), solid(C.red));
});
function waves(cv, col) {
  for (let k = 0; k < 3; k++) {
    let prev = null;
    for (let x = 10; x <= 54; x += 3) {
      const y = 20 + k * 12 + Math.sin(x * 0.25) * 4;
      if (prev) cv.paint(capsule(prev[0], prev[1], x, y, 2.5), solid(col));
      prev = [x, y];
    }
  }
}
make('ui', 'ic_motion', 64, 64, cv => waves(cv, WHITE));
make('ui', 'ic_motion_off', 64, 64, cv => {
  for (let k = 0; k < 3; k++) cv.paint(capsule(10, 20 + k * 12, 54, 20 + k * 12, 2.5), solid(hex('#b9b6c4')));
});
make('ui', 'ic_globe', 64, 64, cv => {
  outlined(cv, circle(32, 32, 24), solid(hex('#3b8fd6')), 3);
  cv.paint(ellipse(32, 32, 10, 22), withAlpha(WHITE, 0));
  arc(cv, 32, 32, 22, 0, Math.PI * 2, 1.5, withAlpha(WHITE, 0.8));
  cv.paint(capsule(10, 32, 54, 32, 1.5), withAlpha(WHITE, 0.8));
  cv.paint(capsule(32, 9, 32, 55, 1.5), withAlpha(WHITE, 0.8));
  cv.paint(ring(32, 32, 11, 1.5), withAlpha(WHITE, 0.6));
});
make('ui', 'ic_trash', 64, 64, cv => {
  outlined(cv, poly([[16, 20], [48, 20], [44, 56], [20, 56]]), solid(hex('#c9c4d6')), 3);
  outlined(cv, rrect(32, 15, 40, 7, 3), solid(hex('#c9c4d6')), 2);
  for (const x of [25, 32, 39]) cv.paint(capsule(x, 27, x, 49, 1.8), solid(hex('#5a5668')));
});
make('ui', 'ic_close', 64, 64, cv => {
  outlined(cv, circle(32, 32, 24), solid(hex('#5a3a48')), 3);
  cv.paint(capsule(23, 23, 41, 41, 3.5), solid(WHITE));
  cv.paint(capsule(41, 23, 23, 41, 3.5), solid(WHITE));
});
// цели эффектов (просмотр карты)
function crosshair(cv, col) {
  cv.paint(ring(32, 32, 17, 4), solid(col));
  for (const [x1, y1, x2, y2] of [[32, 6, 32, 20], [32, 44, 32, 58], [6, 32, 20, 32], [44, 32, 58, 32]]) {
    cv.paint(capsule(x1, y1, x2, y2, 2.5), solid(col));
  }
  cv.paint(circle(32, 32, 4), solid(col));
}
make('ui', 'ic_target', 64, 64, cv => crosshair(cv, hex('#ff6a5a')));
make('ui', 'ic_target_ally', 64, 64, cv => crosshair(cv, hex('#6ae07a')));
make('ui', 'ic_dice', 64, 64, cv => {
  outlined(cv, rrect(32, 32, 40, 40, 8), solid(WHITE), 3);
  for (const [x, y] of [[22, 22], [42, 22], [32, 32], [22, 42], [42, 42]]) cv.paint(circle(x, y, 3.5), solid(OUTLINE));
});
make('ui', 'ic_self', 64, 64, cv => {
  outlined(cv, circle(32, 22, 10), solid(hex('#ffd9a8')), 3);
  outlined(cv, rrect(32, 48, 32, 20, 9), solid(hex('#ffd9a8')), 3);
});
make('ui', 'ic_hourglass', 64, 64, cv => {
  outlined(cv, poly([[16, 10], [48, 10], [34, 32], [48, 54], [16, 54], [30, 32]]), solid(hex('#e8d4a8')), 3);
  cv.paint(poly([[22, 46], [42, 46], [32, 38]]), solid(C.gold));
  cv.paint(rrect(32, 9, 38, 5, 2), solid(C.woodDark));
  cv.paint(rrect(32, 55, 38, 5, 2), solid(C.woodDark));
});

make('ui', 'ic_up', 64, 64, cv => {
  outlined(cv, poly([[32, 8], [54, 32], [40, 32], [40, 54], [24, 54], [24, 32], [10, 32]]), solid(C.green), 3);
});
make('ui', 'ic_flag', 64, 64, cv => {
  cv.paint(capsule(18, 8, 18, 58, 3), solid(hex('#d8cdb4')));
  outlined(cv, poly([[20, 10], [54, 18], [20, 30]]), solid(C.red), 2);
});
make('ui', 'role_tank', 64, 64, cv => {
  outlined(cv, shieldShape(32, 33, 42, 48), solid(hex('#cfe4ff')), 3);
});
make('ui', 'role_fighter', 64, 64, cv => {
  cv.paint(capsule(18, 46, 44, 20, 5), solid(hex('#ffe4d6')));
  cv.paint(capsule(16, 48, 26, 38, 4), solid(hex('#ffe4d6')));
  cv.paint(poly([[44, 20], [52, 12], [48, 24]]), solid(hex('#ffe4d6')));
});
make('ui', 'role_mage', 64, 64, cv => {
  cv.paint(capsule(22, 50, 40, 16, 4), solid(hex('#e8d9ff')));
  outlined(cv, starShape(42, 18, 12, 5, 4), solid(hex('#e8d9ff')), 2);
});
make('ui', 'role_support', 64, 64, cv => iconHeart(cv, hex('#ffe9b0')));

// ---------------------------------------------------------------- ui: buttons
make('ui', 'btn_end_turn', 170, 170, cv => {
  // зелёная стеклянная кнопка в стальном ободе, стрелки сверху, текст снизу
  cv.paint(circle(85, 90, 78), withAlpha(hex('#000000'), 0.42));
  cv.paint(circle(85, 84, 77), solid(hex('#1a2418')));
  cv.paint(circle(85, 84, 73), vgrad3(hex('#a8b8a0'), hex('#6a7a62'), hex('#3a4636'), 170));
  for (let i = 0; i < 12; i++) {
    const a = i * Math.PI / 6;
    cv.paint(circle(85 + Math.cos(a) * 69, 83 + Math.sin(a) * 69, 2.6), withAlpha(hex('#d8e0d0'), 0.55));
  }
  cv.paint(circle(85, 83, 65), solid(hex('#0e1a0c')));
  cv.paint(circle(85, 82, 61), rgrad(70, 60, 74, hex('#8fe05a'), hex('#2a8a2a'), 1.2));
  cv.paint(circle(85, 78, 56), withAlpha(hex('#a8f070'), 0.28));
  cv.paint(ellipse(66, 46, 26, 14), withAlpha(WHITE, 0.30));
  // двойная стрелка
  cv.paint(poly([[52, 42], [80, 66], [52, 90], [52, 74], [66, 66], [52, 58]]), solid(hex('#12300e')));
  cv.paint(poly([[74, 42], [102, 66], [74, 90], [74, 74], [88, 66], [74, 58]]), solid(hex('#12300e')));
  cv.paint(poly([[50, 40], [78, 64], [50, 88], [50, 72], [64, 64], [50, 56]]), solid(hex('#f4fff0')));
  cv.paint(poly([[72, 40], [100, 64], [72, 88], [72, 72], [86, 64], [72, 56]]), solid(hex('#f4fff0')));
});
make('ui', 'btn_mulligan', 128, 128, cv => {
  outlined(cv, rrect(64, 64, 118, 118, 22), solid(C.stone), 5);
  cv.paint(ring(64, 64, 34, 9), solid(hex('#d8d6e2')));
  // стрелки
  cv.paint(poly([[28, 44], [40, 34], [42, 52]]), solid(hex('#d8d6e2')));
  cv.paint(poly([[100, 84], [88, 94], [86, 76]]), solid(hex('#d8d6e2')));
  cv.paint(rrect(64, 64, 20, 20, 6), solid(hex('#464455')));
});
make('ui', 'btn_wide', 64, 64, cv => {
  outlined(cv, rrect(32, 32, 62, 62, 16), solid(hex('#3a4c72')), 4);
  cv.paint(rrect(32, 32, 52, 52, 12), solid(hex('#4a6090')));
  cv.paint(rrect(32, 18, 36, 6, 3), withAlpha(WHITE, 0.22));
});
make('ui', 'btn_rewarded', 64, 64, cv => {
  outlined(cv, rrect(32, 32, 62, 62, 16), solid(C.reward), 4);
  cv.paint(rrect(32, 32, 52, 52, 12), solid(hex('#8f55cc')));
  cv.paint(rrect(32, 18, 36, 6, 3), withAlpha(WHITE, 0.22));
});
make('ui', 'panel', 96, 96, cv => {
  // пергаментно-деревянная панель: тёплый центр, тёмная кромка, золотые гвозди
  cv.paint(rrect(48, 50, 94, 94, 15), solid(hex('#140e14')));
  cv.paint(rrect(48, 48, 90, 90, 13), vgrad3(hex('#e8d4a8'), hex('#cdb483'), hex('#8f7448'), 96));
  cv.paint(rrect(48, 48, 82, 82, 10), vgrad3(hex('#f4e6c4'), hex('#e2cda0'), hex('#b89a68'), 96));
  cv.paint(rrect(48, 14, 52, 4, 2), withAlpha(hex('#8a6a38'), 0.5));
  cv.paint(rrect(48, 82, 52, 4, 2), withAlpha(hex('#8a6a38'), 0.5));
  for (const p of [[14, 14], [82, 14], [14, 82], [82, 82]]) {
    cv.paint(circle(p[0], p[1], 4), solid(hex('#6a4a20')));
    cv.paint(circle(p[0] - 0.8, p[1] - 0.8, 2), solid(GOLD.hi));
  }
});

// ---------------------------------------------------------------- hud
// Лента этапов: тёмное дерево с золотым кантом и ромбами-заклёпками.
make('ui', 'hud_ribbon', 340, 66, cv => {
  const cx = 170, cy = 33;
  const sh = poly([[8, 8], [cx, 2], [332, 8], [332, 56], [cx, 62], [8, 56]]);
  cv.paint(offsetShape(sh, 5), solid(hex('#120c0f')));
  cv.paint(sh, vgrad3(hex('#6a4a2c'), hex('#4a301c'), hex('#2a1a10'), 66));
  cv.paint(poly([[16, 14], [cx, 9], [324, 14], [324, 52], [cx, 57], [16, 52]]),
    vgrad3(hex('#7a5534'), hex('#5a3a22'), hex('#3a2414'), 66));
  cv.paint(rrect(cx, 12, 316, 3, 1.5), withAlpha(GOLD.mid, 0.8));
  cv.paint(rrect(cx, 54, 316, 3, 1.5), withAlpha(GOLD.dark, 0.8));
  for (let i = 0; i < 6; i++) {
    const x = 34 + i * 55;
    cv.paint(diamond(x, 33, 7, 9), withAlpha(GOLD.mid, 0.35));
  }
});

// Пилюля-плашка (золото/счётчик).
make('ui', 'hud_pill', 180, 56, cv => {
  const cx = 90, cy = 28;
  cv.paint(rrect(cx, cy + 3, 176, 52, 24), withAlpha(hex('#000000'), 0.45));
  cv.paint(rrect(cx, cy, 174, 50, 23), solid(hex('#1a1012')));
  cv.paint(rrect(cx, cy, 166, 42, 20), vgrad3(hex('#8a5e33'), hex('#5f3c1e'), hex('#3a2410'), 56));
  cv.paint(rrect(cx, cy, 160, 36, 17), vgrad3(hex('#3a2412'), hex('#24160a'), hex('#160d06'), 56));
  cv.paint(capsule(cx - 62, 16, cx - 30, 16, 2), withAlpha(GOLD.hi, 0.45));
});

// Круглый бейдж-счётчик (колода, число).
make('ui', 'badge_round', 64, 64, cv => {
  cv.paint(circle(32, 34, 27), withAlpha(hex('#000000'), 0.4));
  cv.paint(circle(32, 32, 26), solid(hex('#140e14')));
  cv.paint(circle(32, 31, 23), vgrad3(GOLD.hi, GOLD.mid, GOLD.dark, 64));
  cv.paint(circle(32, 31, 19), vgrad3(hex('#4a2418'), hex('#2e140c'), hex('#1a0a06'), 64));
  cv.paint(ellipse(24, 20, 7, 4), withAlpha(WHITE, 0.22));
});
// Ромб-подложка текущего этапа.
make('ui', 'hud_stage_gem', 52, 52, cv => {
  cv.paint(diamond(26, 28, 46, 46), withAlpha(hex('#000000'), 0.4));
  cv.paint(diamond(26, 26, 44, 44), solid(hex('#3a2008')));
  cv.paint(diamond(26, 26, 38, 38), vgrad3(GOLD.hi, GOLD.mid, GOLD.dark, 52));
  cv.paint(diamond(26, 25, 30, 30), solid(hex('#241406')));
  cv.paint(diamond(22, 20, 10, 10), withAlpha(WHITE, 0.35));
});
make('ui', 'btn_stone', 96, 96, cv => {
  cv.paint(circle(48, 52, 44), withAlpha(hex('#000000'), 0.4));
  cv.paint(circle(48, 48, 43), solid(hex('#161219')));
  cv.paint(circle(48, 48, 39), vgrad3(hex('#8a8796'), hex('#5a5764'), hex('#33313c'), 96));
  cv.paint(circle(48, 46, 34), vgrad3(hex('#6a6776'), hex('#4a4755'), hex('#2a2833'), 96));
  cv.paint(circle(48, 46, 34), rgrad(34, 30, 44, hex('#a8a5b4'), hex('#3a3844'), 1.4));
  cv.paint(ring(48, 48, 38, 2), withAlpha(GOLD.mid, 0.55));
  for (let i = 0; i < 8; i++) {
    const a = i * Math.PI / 4;
    cv.paint(circle(48 + Math.cos(a) * 34, 48 + Math.sin(a) * 34, 2.4), withAlpha(hex('#d8d5e2'), 0.7));
  }
  cv.paint(ellipse(36, 28, 12, 6), withAlpha(WHITE, 0.22));
});
make('ui', 'ic_pause', 64, 64, cv => {
  cv.paint(rrect(24, 33, 12, 36, 4), solid(hex('#1a1418')));
  cv.paint(rrect(40, 33, 12, 36, 4), solid(hex('#1a1418')));
  cv.paint(rrect(24, 32, 9, 33, 3.5), vgrad3(WHITE, hex('#e8e4f0'), hex('#b0acbc'), 64));
  cv.paint(rrect(40, 32, 9, 33, 3.5), vgrad3(WHITE, hex('#e8e4f0'), hex('#b0acbc'), 64));
});

// Золотое кольцо вокруг мини-портрета владельца карты.
make('ui', 'portrait_ring', 64, 64, cv => {
  cv.paint(circle(32, 33, 30), solid(hex('#1a1014')));
  cv.paint(circle(32, 31, 28), vgrad3(GOLD.hi, GOLD.mid, GOLD.dark, 64));
  cv.paint(circle(32, 31, 23), solid(hex('#2a1a1c')));
  cv.paint(ring(32, 31, 25.5, 1.5), withAlpha(WHITE, 0.25));
  for (let i = 0; i < 8; i++) {
    const a = -Math.PI / 2 + i * Math.PI / 4;
    cv.paint(circle(32 + Math.cos(a) * 25, 31 + Math.sin(a) * 25, 1.8), solid(GOLD.hi));
  }
});

// ---------------------------------------------------------------- card art
function artAura(cv, outer, inner, rays) {
  const cx = 80, cy = 80;
  cv.paint(circle(cx, cy, 76), rgrad(cx, cy, 78, inner, outer, 1.8));
  softPaint(cv, circle(cx, cy, 34), WHITE, 40, 0.22);
  if (rays) {
    for (let i = 0; i < 10; i++) {
      const a = i * Math.PI / 5 + 0.2;
      cv.paint(capsule(cx + Math.cos(a) * 28, cy + Math.sin(a) * 28, cx + Math.cos(a) * 70, cy + Math.sin(a) * 70, 2.4),
        withAlpha(rays, 0.18));
    }
  }
}
make('ui', 'art_strike', 160, 160, cv => {
  artAura(cv, hex('#0e1c38'), hex('#2c5aa8'), hex('#9fd8ff'));
  // вихрь-подложка
  for (let i = 0; i < 3; i++) {
    arc(cv, 80, 80, 48 - i * 12, Math.PI * 0.2, Math.PI * 1.1, 4, withAlpha(hex('#8fd0ff'), 0.35));
  }
  // большой меч по диагонали
  cv.paint(capsule(36, 122, 118, 34, 13), solid(hex('#0e1520')));
  cv.paint(capsule(36, 122, 118, 34, 10), vgrad3(hex('#ffffff'), hex('#c0d0e8'), hex('#6a86a8'), 160));
  cv.paint(poly([[118, 34], [142, 10], [136, 44], [132, 42]]), solid(hex('#e8eef8')));
  cv.paint(poly([[118, 34], [136, 44], [122, 48]]), solid(hex('#9fb6d8')));
  // гарда и рукоять
  cv.paint(capsule(26, 108, 56, 138, 9), solid(hex('#3a2a10')));
  cv.paint(capsule(28, 106, 54, 134, 6), vgrad3(GOLD.hi, GOLD.mid, GOLD.dark, 160));
  cv.paint(capsule(24, 134, 42, 152, 7), solid(hex('#5a3a16')));
  cv.paint(circle(22, 154, 8), solid(GOLD.mid));
  cv.paint(ellipse(52, 100, 4, 10), withAlpha(WHITE, 0.55));
  // искры
  for (let i = 0; i < 7; i++) {
    const a = i * 0.9, r = 30 + (i % 3) * 18;
    cv.paint(starShape(80 + Math.cos(a) * r, 80 + Math.sin(a) * r, 6, 2.5, 4), solid(hex('#bfe8ff')));
  }
});
make('ui', 'art_magic', 160, 160, cv => {
  artAura(cv, hex('#2a0804'), hex('#a8341a'), hex('#ffcf6a'));
  // хвост пламени
  for (let i = 0; i < 3; i++) {
    cv.paint(flameShape(56 - i * 10, 92 + i * 4, 52 - i * 8, 104 - i * 12), withAlpha([1, 0.45 + i * 0.1, 0.1, 1], 0.25 + i * 0.18));
  }
  // ядро
  cv.paint(circle(84, 78, 40), rgrad(80, 72, 46, hex('#fff0a0'), hex('#e0501a'), 1.2));
  cv.paint(circle(84, 78, 30), rgrad(80, 72, 34, hex('#fffce0'), hex('#ffb030'), 1.4));
  cv.paint(flameShape(92, 70, 34, 50), solid(hex('#ffd24a')));
  // искры
  for (let i = 0; i < 9; i++) {
    const a = i * 0.75, r = 42 + (i % 4) * 12;
    cv.paint(circle(84 + Math.cos(a) * r, 78 + Math.sin(a) * r, 3 + (i % 2)), solid(hex('#ffcf6a')));
  }
  cv.paint(ellipse(72, 58, 10, 6), withAlpha(WHITE, 0.7));
});
make('ui', 'art_support', 160, 160, cv => {
  artAura(cv, hex('#3a2404'), hex('#a87a20'), hex('#ffe9a8'));
  // золотой щит
  cv.paint(shieldShape(80, 86, 104, 124), solid(hex('#3a2408')));
  cv.paint(shieldShape(80, 84, 98, 118), vgrad3(hex('#fff0b0'), hex('#e8b44a'), hex('#8a5a14'), 160));
  cv.paint(shieldShape(80, 84, 78, 96), vgrad3(hex('#f4e6c4'), hex('#d8b060'), hex('#8a6420'), 160));
  cv.paint(shieldShape(80, 84, 64, 80), solid(hex('#b0842c')));
  // зелёный крест
  cv.paint(rrect(80, 86, 14, 58, 6), solid(hex('#3a7a2a')));
  cv.paint(rrect(80, 86, 48, 14, 6), solid(hex('#3a7a2a')));
  cv.paint(rrect(80, 88, 9, 52, 4), solid(hex('#7ade5a')));
  cv.paint(rrect(80, 88, 42, 9, 4), solid(hex('#7ade5a')));
  // блики
  cv.paint(capsule(46, 56, 54, 100, 4), withAlpha(WHITE, 0.35));
  for (let i = 0; i < 6; i++) {
    const a = i * 1.1, r = 54 + (i % 2) * 12;
    cv.paint(starShape(80 + Math.cos(a) * r, 80 + Math.sin(a) * r, 7, 3, 4), solid(hex('#fff0b0')));
  }
});
make('ui', 'art_spell', 160, 160, cv => {
  artAura(cv, hex('#1a0630'), hex('#5a2a8f'), hex('#d8a0ff'));
  // тёмная сфера
  cv.paint(circle(80, 82, 44), solid(hex('#1a0828')));
  cv.paint(circle(80, 80, 42), rgrad(72, 68, 50, hex('#8f55cc'), hex('#2a0c4a'), 1.2));
  cv.paint(ring(80, 80, 34, 3), withAlpha(hex('#d8b0ff'), 0.55));
  // молния
  cv.paint(boltShape(86, 80, 56, 108), solid(hex('#1a0828')));
  cv.paint(boltShape(86, 80, 48, 100), vgrad3(hex('#ffffff'), hex('#e0b0ff'), hex('#8f55cc'), 160));
  cv.paint(boltShape(84, 78, 26, 64), solid(hex('#ffffff')));
  // искры
  for (let i = 0; i < 8; i++) {
    const a = i * 0.9 + 0.3, r = 46 + (i % 3) * 10;
    cv.paint(starShape(80 + Math.cos(a) * r, 80 + Math.sin(a) * r, 6, 2.5, 4), solid(hex('#e0b0ff')));
  }
  cv.paint(ellipse(64, 60, 8, 5), withAlpha(WHITE, 0.5));
});
make('ui', 'arrow_seg', 32, 32, cv => {
  cv.paint(capsule(2, 16, 30, 16, 6), solid(C.gold));
  cv.paint(capsule(2, 16, 30, 16, 3), solid(hex('#ffe9a8')));
});
make('ui', 'arrow_head', 64, 64, cv => {
  cv.paint(poly([[8, 8], [56, 32], [8, 56]]), solid(C.gold));
  cv.paint(poly([[14, 18], [44, 32], [14, 46]]), solid(hex('#ffe9a8')));
});

// ---------------------------------------------------------------- ui: fx
make('ui', 'fx_spark', 64, 64, cv => {
  cv.paint(starShape(32, 32, 26, 6, 4), solid(hex('#ffe9a8')));
  cv.paint(circle(32, 32, 7), solid(WHITE));
});
make('ui', 'fx_flame', 64, 64, cv => {
  cv.paint(flameShape(32, 34, 38, 50), withAlpha(C.orange, 0.95));
  cv.paint(flameShape(32, 38, 20, 28), solid(hex('#ffd24a')));
});
make('ui', 'fx_crack', 64, 64, cv => {
  const pts = [[12, 6], [24, 20], [18, 28], [34, 38], [26, 46], [40, 58]];
  for (let i = 0; i < pts.length - 1; i++) {
    cv.paint(capsule(pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], 3), solid(hex('#1d1a26')));
  }
  for (let i = 0; i < pts.length - 1; i++) {
    cv.paint(capsule(pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], 1.4), solid(hex('#f0e6d2')));
  }
});
make('ui', 'fx_ring', 64, 64, cv => {
  cv.paint(ring(32, 32, 24, 6), solid(hex('#ffe9a8')));
  cv.paint(ring(32, 32, 24, 2), solid(WHITE));
});
// Огненный снаряд: голова справа, хвост влево (поворачивается по направлению полёта).
make('ui', 'fx_comet', 128, 64, cv => {
  for (let i = 0; i < 4; i++) {
    const w = 34 - i * 5, h = 30 - i * 4;
    cv.paint(flameShape(74 - i * 14, 32 + (i % 2 ? 3 : -3), w, h),
      withAlpha(mix(hex('#ff5a1a'), hex('#ffd24a'), i / 3), 0.35 + i * 0.16));
  }
  cv.paint(circle(96, 32, 27), rgrad(92, 27, 32, hex('#fff0a0'), hex('#e0501a'), 1.2));
  cv.paint(circle(96, 32, 20), rgrad(92, 27, 24, hex('#fffce0'), hex('#ffb030'), 1.3));
  cv.paint(flameShape(104, 28, 22, 34), solid(hex('#ffd24a')));
  for (let i = 0; i < 6; i++) {
    const a = i * 1.05;
    cv.paint(circle(98 + Math.cos(a) * 30, 32 + Math.sin(a) * 22, 2.5), solid(hex('#ffcf6a')));
  }
});
// Вспышка удара: звезда с лучами (накладывается в точке попадания).
make('ui', 'fx_burst', 128, 128, cv => {
  softPaint(cv, circle(64, 64, 18), WHITE, 46, 0.85);
  cv.paint(starShape(64, 64, 62, 16, 8, -Math.PI / 2), withAlpha(hex('#ffb030'), 0.85));
  cv.paint(starShape(64, 64, 44, 10, 8, -Math.PI / 2 + 0.2), solid(hex('#ffe9a8')));
  cv.paint(circle(64, 64, 24), rgrad(60, 58, 28, WHITE, hex('#ffd24a'), 1.2));
});
// Белый росчерк-дуга для физического удара.
make('ui', 'fx_slash', 128, 128, cv => {
  const cx = 64, cy = 64, r = 48;
  for (let i = 0; i < 18; i++) {
    const a0 = -0.9 + i * 0.1;
    const a1 = a0 + 0.12;
    const w = 10 * Math.sin((i / 17) * Math.PI) + 3;
    cv.paint(capsule(cx + Math.cos(a0) * r, cy + Math.sin(a0) * r,
      cx + Math.cos(a1) * r, cy + Math.sin(a1) * r, w), withAlpha(hex('#fff4c0'), 0.9));
  }
  for (let i = 0; i < 12; i++) {
    const a0 = -0.7 + i * 0.12;
    const a1 = a0 + 0.1;
    const w = 5 * Math.sin((i / 11) * Math.PI) + 1.5;
    cv.paint(capsule(cx + Math.cos(a0) * (r - 4), cy + Math.sin(a0) * (r - 4),
      cx + Math.cos(a1) * (r - 4), cy + Math.sin(a1) * (r - 4), w), solid(WHITE));
  }
});
make('ui', 'fx_burst_blue', 128, 128, cv => {
  softPaint(cv, circle(64, 64, 18), WHITE, 46, 0.85);
  cv.paint(starShape(64, 64, 62, 16, 8, -Math.PI / 2), withAlpha(hex('#6a9aff'), 0.85));
  cv.paint(starShape(64, 64, 44, 10, 8, -Math.PI / 2 + 0.2), solid(hex('#c8e0ff')));
  cv.paint(circle(64, 64, 24), rgrad(60, 58, 28, WHITE, hex('#7fb0ff'), 1.2));
});
// Магическая сфера (заклинания Командира).
make('ui', 'fx_orb', 96, 96, cv => {
  softPaint(cv, circle(48, 48, 24), hex('#b080ff'), 30, 0.8);
  cv.paint(circle(48, 48, 26), solid(hex('#2a0c4a')));
  cv.paint(circle(48, 48, 23), rgrad(40, 40, 28, hex('#e0c0ff'), hex('#6a2ab0'), 1.2));
  cv.paint(ring(48, 48, 30, 3), withAlpha(hex('#c8a0ff'), 0.7));
  cv.paint(ring(48, 48, 34, 1.6), withAlpha(hex('#e8d0ff'), 0.5));
  cv.paint(ellipse(38, 36, 8, 5), withAlpha(WHITE, 0.8));
  for (let i = 0; i < 6; i++) {
    const a = i * Math.PI / 3;
    cv.paint(starShape(48 + Math.cos(a) * 36, 48 + Math.sin(a) * 36, 6, 2.2, 4), solid(hex('#d8b0ff')));
  }
});

// ---------------------------------------------------------------- heroes
// Мультяшный бюст в стиле референса: тёплый фон, крупная голова, крупные глаза,
// cel-shading (свет сверху-слева), тёмный контур, доспехи/робы и оружие по роли.
const OUT = hex('#241820');
const SKIN_WHITE = hex('#f8f4ee');

function portraitBG(cv, cfg) {
  const c1 = hex(cfg.bg[0]), c2 = hex(cfg.bg[1]);
  cv.paint(rrect(128, 128, 256, 256, 0), rgrad(128, 118, 190, c1, c2, 1.25));
  // лучи света из-за головы
  for (let i = 0; i < 12; i++) {
    const a = i * Math.PI / 6 + 0.1;
    const x1 = 128 + Math.cos(a) * 40, y1 = 118 + Math.sin(a) * 40;
    const x2 = 128 + Math.cos(a) * 210, y2 = 118 + Math.sin(a) * 210;
    cv.paint(capsule(x1, y1, x2, y2, 12), withAlpha(tint(c1, 0.35), 0.055));
  }
  softPaint(cv, circle(128, 100, 66), WHITE, 46, 0.16);
  // тёмный низ — плечи читаются
  cv.paint(ellipse(128, 258, 150, 96), withAlpha(hex('#000000'), 0.30));
}

function clipRect(shape, x0, y0, x1, y1) {
  const rect = rrect((x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0, 0);
  return {
    bbox: [x0, y0, x1, y1],
    d: (x, y) => Math.max(shape.d(x, y), rect.d(x, y)),
  };
}

function drawBody(cv, cfg) {
  const a = hex(cfg.robe || cfg.armor || '#7a4a3a');
  const ad = hex(cfg.armorDark || '#3a2018');
  const al = tint(a, 0.22);
  // плащ/силуэт плеч
  cv.paint(ellipse(128, 258, 138, 94), solid(OUT));
  cv.paint(ellipse(128, 252, 130, 88), vgrad3(al, a, ad, 256));
  if (cfg.cape) {
    cv.paint(ellipse(128, 250, 136, 90), withAlpha(hex(cfg.cape), 0.9));
    cv.paint(ellipse(128, 258, 124, 80), withAlpha(hex('#000000'), 0.18));
  }
  // нагрудная пластина
  const chest = poly([[58, 256], [74, 202], [112, 190], [144, 190], [182, 202], [198, 256]]);
  cv.paint(offsetShape(chest, 3), solid(OUT));
  cv.paint(chest, vgrad3(tint(a, 0.35), a, shade(a, 0.72), 256));
  cv.paint(capsule(86, 214, 170, 214, 2.2), withAlpha(hex('#000000'), 0.22));
  cv.paint(capsule(82, 230, 174, 230, 1.6), withAlpha(WHITE, 0.12));
  // воротник
  cv.paint(rrect(128, 200, 74, 22, 9), solid(shade(ad, 0.8)));
  cv.paint(rrect(128, 193, 82, 10, 5), solid(cfg.metal || GOLD.mid));
  if (cfg.fur) {
    for (let i = 0; i < 12; i++) {
      const x = 70 + i * 10;
      cv.paint(ellipse(x, 206 + (i % 3) * 3, 9, 8), solid(hex(cfg.fur)));
      cv.paint(ellipse(x - 2, 203 + (i % 3) * 3, 4, 3), withAlpha(WHITE, 0.25));
    }
  }
  // наплечники в два слоя
  for (const s of [-1, 1]) {
    const px = 128 + s * 96;
    cv.paint(ellipse(px, 228, 48, 42), solid(OUT));
    cv.paint(ellipse(px, 225, 44, 38), vgrad3(tint(a, 0.38), a, ad, 256));
    cv.paint(ellipse(px + s * 4, 236, 36, 26), withAlpha(shade(a, 0.55), 0.55));
    cv.paint(capsule(px - s * 26, 204, px + s * 26, 204, 3.4), withAlpha(WHITE, 0.22));
    cv.paint(capsule(px - s * 28, 218, px + s * 28, 218, 2), withAlpha(hex('#000000'), 0.18));
    if (cfg.metal || cfg.metalRim) {
      cv.paint(circle(px, 228, 8), solid(GOLD.dark));
      cv.paint(circle(px - 1, 226, 4.5), solid(GOLD.hi));
      cv.paint(ring(px, 226, 32, 1.6), withAlpha(GOLD.mid, 0.45));
    }
  }
  // нагрудная эмблема
  if (cfg.emblem === 'star') {
    cv.paint(starShape(128, 240, 20, 9, 5), solid(hex('#3a2408')));
    cv.paint(starShape(128, 238, 17, 7, 5), solid(GOLD.mid));
    cv.paint(starShape(128, 236, 11, 4.5, 5), solid(GOLD.hi));
  } else if (cfg.emblem === 'gem') {
    cv.paint(diamond(128, 240, 28, 34), solid(OUT));
    cv.paint(diamond(128, 240, 22, 28), vgrad3(tint(hex(cfg.accent), 0.4), hex(cfg.accent), shade(hex(cfg.accent), 0.5), 32));
    cv.paint(diamond(124, 232, 8, 10), withAlpha(WHITE, 0.5));
  } else if (cfg.emblem === 'skull') {
    cv.paint(circle(128, 240, 13), solid(hex('#d8d2c2')));
    cv.paint(circle(123, 238, 3.2), solid(OUT));
    cv.paint(circle(133, 238, 3.2), solid(OUT));
    cv.paint(rrect(128, 251, 15, 8, 2), solid(hex('#d8d2c2')));
  }
  // ремень через грудь
  if (cfg.strap) {
    cv.paint(capsule(84, 212, 172, 258, 9), solid(hex('#3a2414')));
    cv.paint(capsule(84, 212, 172, 258, 5), solid(hex('#6a4a2a')));
    cv.paint(circle(126, 231, 6), solid(GOLD.mid));
  }
}

function drawNeck(cv, cfg, cx, cy) {
  const skin = hex(cfg.skin), sd = hex(cfg.skinShade || cfg.skin);
  cv.paint(rrect(cx, cy + 62, 46, 44, 12), solid(OUT));
  cv.paint(rrect(cx, cy + 62, 39, 39, 10), vgrad3(tint(skin, 0.15), skin, sd, 256));
  cv.paint(ellipse(cx, cy + 72, 24, 9), withAlpha(hex('#000000'), 0.16));
}

function drawEar(cv, cfg, cx, cy, s) {
  const skin = hex(cfg.skin), sd = hex(cfg.skinShade || cfg.skin);
  const ex = cx + s * 56, ey = cy + 8;
  cv.paint(ellipse(ex, ey, 11, 17), solid(OUT));
  cv.paint(ellipse(ex, ey, 8, 14), vgrad3(tint(skin, 0.15), skin, sd, 256));
  cv.paint(ellipse(ex + s * 2, ey + 1, 4, 8), withAlpha(shade(sd, 0.8), 0.55));
}

function drawFaces(cv, cfg, cx, cy, big) {
  const eyeY = cy + (big ? 4 : 2);
  const dx = cfg.eye_dx || (big ? 27 : 23);
  const erx = cfg.eye_rx || (big ? 17 : 14);
  const ery = cfg.eye_ry || (big ? 14 : 10.5);
  const eyeCol = hex(cfg.eyes || '#3a6aa8');
  for (const s of [-1, 1]) {
    const ex = cx + s * dx;
    // тень под бровью
    cv.paint(ellipse(ex, eyeY + 1, erx + 3, ery + 3), withAlpha(hex('#3a2020'), 0.16));
    // белок
    cv.paint(ellipse(ex, eyeY, erx + 1.5, ery + 1.5), solid(OUT));
    cv.paint(ellipse(ex, eyeY, erx, ery), solid(SKIN_WHITE));
    // радужка
    const ix = ex + (cfg.look || 0), iy = eyeY + ery * 0.1;
    const ir = ery * 0.72;
    cv.paint(circle(ix, iy, ir + 1), solid(OUT));
    cv.paint(circle(ix, iy, ir), solid(eyeCol));
    cv.paint(circle(ix, iy, ir * 0.52), solid(hex('#141018')));
    cv.paint(circle(ix - ir * 0.35, iy - ir * 0.4, ir * 0.3), solid(WHITE));
    cv.paint(circle(ix + ir * 0.3, iy + ir * 0.35, ir * 0.14), withAlpha(WHITE, 0.8));
    // верхнее веко
    cv.paint(capsule(ex - erx + 1, eyeY - ery + 1, ex + erx - 1, eyeY - ery + 1, 2.2), solid(hex('#3a2028')));
    // бровь
    const by = eyeY - ery - (big ? 12 : 10);
    const drop = big ? 5 : (cfg.stern ? 4 : 1);
    cv.paint(capsule(ex - s * (erx - 2), by + drop, ex + s * (erx + 1), by - 2, cfg.browW || 4),
      solid(hex(cfg.brow || cfg.hair || '#4a3020')));
  }
  // нос
  cv.paint(poly([[cx, cy + 8], [cx - 7, cy + 24], [cx + 6, cy + 24]]), withAlpha(hex(cfg.skinShade || '#b07a58'), 0.5));
  cv.paint(ellipse(cx - 5, cy + 22, 5, 3), withAlpha(WHITE, 0.22));
  // рот — лёгкая улыбка
  const my = cy + (big ? 40 : 38);
  cv.paint(capsule(cx - 15, my - 1, cx, my + 3, 2.4), solid(hex('#5a2228')));
  cv.paint(capsule(cx, my + 3, cx + 15, my - 1, 2.4), solid(hex('#5a2228')));
  cv.paint(capsule(cx - 9, my + 5, cx + 9, my + 5, 1.6), withAlpha(hex('#ff8a7a'), 0.30));
  // щёки
  cv.paint(ellipse(cx - 38, cy + 26, 10, 6), withAlpha(hex('#e86060'), 0.10));
  cv.paint(ellipse(cx + 38, cy + 26, 10, 6), withAlpha(hex('#e86060'), 0.10));
}

function drawHumanHead(cv, cfg, cx, cy) {
  const skin = hex(cfg.skin), sd = hex(cfg.skinShade || cfg.skin);
  drawEar(cv, cfg, cx, cy, -1);
  drawEar(cv, cfg, cx, cy, 1);
  cv.paint(ellipse(cx, cy, 60, 68), solid(OUT));
  cv.paint(ellipse(cx, cy, 57, 65), vgrad3(tint(skin, 0.3), skin, sd, 256));
  // объём: тень справа, свет слева
  cv.paint(ellipse(cx + 30, cy + 6, 27, 52), withAlpha(shade(sd, 0.72), 0.28));
  softPaint(cv, ellipse(cx - 22, cy - 24, 24, 22), tint(skin, 0.55), 20, 0.25);
  // подбородок
  cv.paint(ellipse(cx, cy + 48, 28, 15), withAlpha(shade(sd, 0.85), 0.18));
  drawFaces(cv, cfg, cx, cy, false);
}

function drawLongHairBack(cv, cfg, cx, cy) {
  const h = hex(cfg.hair), hd = shade(h, 0.55), hl = tint(h, 0.25);
  const shape = poly([
    [cx - 78, cy + 120], [cx - 90, cy + 20], [cx - 78, cy - 40], [cx - 50, cy - 74],
    [cx, cy - 86], [cx + 50, cy - 74], [cx + 78, cy - 40], [cx + 90, cy + 20], [cx + 78, cy + 120],
  ]);
  cv.paint(offsetShape(shape, 4), solid(OUT));
  cv.paint(shape, vgrad3(hl, h, hd, 256));
  for (let i = 0; i < 7; i++) {
    const x0 = cx - 68 + i * 22;
    cv.paint(capsule(x0, cy - 20 + (i % 2) * 8, x0 + (i < 3 ? -14 : 12), cy + 108, 5),
      withAlpha(shade(hd, 0.8), 0.55));
  }
  for (let i = 0; i < 5; i++) {
    const x0 = cx - 52 + i * 26;
    cv.paint(capsule(x0, cy - 30, x0 + 4, cy + 70, 2.5), withAlpha(tint(h, 0.5), 0.35));
  }
}

function drawHairFront(cv, cfg, cx, cy) {
  const h = hex(cfg.hair), hd = shade(h, 0.5), hl = tint(h, 0.4);
  const messy = cfg.hairStyle === 'messy';
  // шапка волос
  const scalp = clipRect(ellipse(cx, cy - 8, 61, 60), cx - 68, 14, cx + 68, cy - 24);
  cv.paint(offsetShape(scalp, 3), solid(OUT));
  cv.paint(scalp, vgrad3(hl, h, hd, 256));
  // чёлка с зубцами
  const pts = [
    [cx - 60, cy - 22], [cx - 58, cy - 46], [cx - 46, cy - 34], [cx - 38, cy - 56],
    [cx - 22, cy - 36], [cx - 8, cy - 58], [cx + 8, cy - 36], [cx + 22, cy - 56],
    [cx + 38, cy - 34], [cx + 52, cy - 48], [cx + 60, cy - 22],
    [cx + 40, cy - 16], [cx + 22, cy - 24], [cx + 4, cy - 14], [cx - 18, cy - 24], [cx - 40, cy - 15],
  ];
  if (messy) {
    pts[3] = [cx - 40, cy - 62];
    pts[5] = [cx - 10, cy - 66];
    pts[7] = [cx + 20, cy - 62];
    pts[9] = [cx + 50, cy - 58];
    pts[12] = [cx + 26, cy - 30];
    pts[14] = [cx - 14, cy - 30];
  }
  const fringe = poly(pts.map(p => [p[0], p[1]]));
  cv.paint(offsetShape(fringe, 3), solid(OUT));
  cv.paint(fringe, vgrad3(hl, h, hd, 256));
  // пряди в чёлке
  for (let i = 0; i < 5; i++) {
    const x = cx - 44 + i * 22;
    cv.paint(capsule(x, cy - 44 + (i % 2) * 4, x + (i < 2 ? -4 : 4), cy - 22, 2), withAlpha(shade(hd, 0.8), 0.6));
  }
  // боковые пряди у висков (короткая стрижка; длинные волосы уже обрамляют лицо сзади)
  if (cfg.hairStyle !== 'long') {
    for (const s of [-1, 1]) {
      cv.paint(capsule(cx + s * 60, cy - 24, cx + s * 66, cy + 28, 9), solid(OUT));
      cv.paint(capsule(cx + s * 60, cy - 24, cx + s * 66, cy + 26, 6), solid(h));
      cv.paint(capsule(cx + s * 60 - 2, cy - 20, cx + s * 63, cy + 16, 2), withAlpha(hl, 0.4));
    }
  }
}

function drawBeard(cv, cfg, cx, cy) {
  const h = hex(cfg.beard), hd = shade(h, 0.55);
  const big = cfg.beardStyle === 'full';
  const sh = big
    ? poly([[cx - 46, cy + 18], [cx - 50, cy + 60], [cx - 26, cy + 88], [cx, cy + 96],
      [cx + 26, cy + 88], [cx + 50, cy + 60], [cx + 46, cy + 18], [cx + 20, cy + 44],
      [cx, cy + 50], [cx - 20, cy + 44]])
    : poly([[cx - 38, cy + 26], [cx - 30, cy + 56], [cx, cy + 68], [cx + 30, cy + 56],
      [cx + 38, cy + 26], [cx + 18, cy + 40], [cx, cy + 44], [cx - 18, cy + 40]]);
  cv.paint(offsetShape(sh, 3), solid(OUT));
  cv.paint(sh, vgrad3(tint(h, 0.25), h, hd, 256));
  // усы
  cv.paint(capsule(cx - 22, cy + 35, cx - 3, cy + 40, 7), solid(h));
  cv.paint(capsule(cx + 22, cy + 35, cx + 3, cy + 40, 7), solid(h));
  cv.paint(capsule(cx - 22, cy + 33, cx - 5, cy + 37, 2.5), withAlpha(tint(h, 0.5), 0.4));
}

function drawHelmet(cv, cfg, cx, cy) {
  const m = hex(cfg.helmetColor || '#b8c4d4'), md = shade(m, 0.48), ml = tint(m, 0.5);
  const dome = clipRect(ellipse(cx, cy - 16, 63, 66), cx - 70, 12, cx + 70, cy - 14);
  cv.paint(offsetShape(dome, 3), solid(OUT));
  cv.paint(dome, vgrad3(ml, m, md, 256));
  // гребень
  cv.paint(rrect(cx, cy - 56, 10, 34, 5), solid(md));
  cv.paint(rrect(cx, cy - 58, 5, 28, 2.5), solid(ml));
  // обод над бровями
  cv.paint(rrect(cx, cy - 22, 128, 17, 6), solid(OUT));
  cv.paint(rrect(cx, cy - 22, 122, 12, 5), vgrad3(ml, m, md, 256));
  cv.paint(rrect(cx, cy - 25, 100, 3, 1.5), withAlpha(GOLD.mid, 0.75));
  // нащёчники
  for (const s of [-1, 1]) {
    const g = poly([[cx + s * 50, cy - 18], [cx + s * 70, cy - 10], [cx + s * 62, cy + 46], [cx + s * 44, cy + 38]]);
    cv.paint(offsetShape(g, 3), solid(OUT));
    cv.paint(g, vgrad3(ml, m, md, 256));
    cv.paint(circle(cx + s * 56, cy + 2, 3.5), solid(GOLD.mid));
  }
  // короткий наносник
  cv.paint(rrect(cx, cy - 6, 10, 22, 3), solid(OUT));
  cv.paint(rrect(cx, cy - 8, 6, 18, 2), solid(ml));
  // плюмаж-гребень, зачёсанный назад
  if (cfg.plume) {
    const pc = hex(cfg.plume);
    const crest = poly([
      [cx + 4, cy - 58], [cx - 10, cy - 80], [cx - 34, cy - 96], [cx - 54, cy - 92],
      [cx - 38, cy - 80], [cx - 22, cy - 70], [cx - 10, cy - 56],
    ]);
    cv.paint(offsetShape(crest, 3), solid(OUT));
    cv.paint(crest, vgrad3(tint(pc, 0.45), pc, shade(pc, 0.55), 256));
    for (let i = 0; i < 3; i++) {
      cv.paint(capsule(cx - 4 - i * 10, cy - 64 - i * 4, cx - 34 - i * 8, cy - 88, 2.2),
        withAlpha(shade(pc, 0.7), 0.6));
    }
    cv.paint(capsule(cx - 12, cy - 78, cx - 26, cy - 86, 3), withAlpha(WHITE, 0.3));
    // золотое крепление
    cv.paint(circle(cx + 2, cy - 58, 6), solid(GOLD.dark));
    cv.paint(circle(cx + 1, cy - 60, 3.2), solid(GOLD.hi));
  }
  // заклёпки на ободе
  for (const s of [-1, 1]) {
    cv.paint(circle(cx + s * 34, cy - 22, 3), solid(GOLD.mid));
    cv.paint(circle(cx + s * 34 - 0.8, cy - 23, 1.5), solid(GOLD.hi));
  }
}

function drawHood(cv, cfg, cx, cy, back) {
  const h = hex(cfg.hood), hd = shade(h, 0.5), hl = tint(h, 0.25);
  if (back) {
    const sh = poly([
      [cx - 86, cy + 120], [cx - 92, cy - 10], [cx - 62, cy - 64], [cx - 24, cy - 86],
      [cx, cy - 92], [cx + 24, cy - 86], [cx + 62, cy - 64], [cx + 92, cy - 10], [cx + 86, cy + 120],
    ]);
    cv.paint(offsetShape(sh, 4), solid(OUT));
    cv.paint(sh, vgrad3(hl, h, hd, 256));
    cv.paint(ellipse(cx, cy - 4, 66, 76), withAlpha(hex('#000000'), 0.45));
    return;
  }
  // рамка капюшона вокруг лица
  const arcs = [
    [[cx - 66, cy + 34], [cx - 72, cy - 20], [cx - 44, cy - 62]],
    [[cx + 66, cy + 34], [cx + 72, cy - 20], [cx + 44, cy - 62]],
    [[cx - 48, cy - 64], [cx, cy - 74], [cx + 48, cy - 64]],
  ];
  for (const pts of arcs) {
    for (let i = 0; i < pts.length - 1; i++) {
      cv.paint(capsule(pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], 17), solid(OUT));
    }
  }
  for (const pts of arcs) {
    for (let i = 0; i < pts.length - 1; i++) {
      cv.paint(capsule(pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], 12), solid(h));
    }
  }
  cv.paint(capsule(cx - 58, cy - 30, cx - 40, cy - 56, 4), withAlpha(hl, 0.4));
}

function drawHat(cv, cfg, cx, cy) {
  if (cfg.hat === 'wizard') {
    const c = hex(cfg.hatColor || '#4a2a6a'), cd = shade(c, 0.55), cl = tint(c, 0.25);
    cv.paint(ellipse(cx, cy - 32, 88, 22), solid(OUT));
    cv.paint(ellipse(cx, cy - 34, 82, 18), vgrad3(cl, c, cd, 40));
    const cone = poly([[cx - 46, cy - 34], [cx - 24, cy - 102], [cx - 4, cy - 156], [cx + 30, cy - 92], [cx + 46, cy - 34]]);
    cv.paint(offsetShape(cone, 4), solid(OUT));
    cv.paint(cone, vgrad3(cl, c, cd, 256));
    cv.paint(capsule(cx - 18, cy - 100, cx + 6, cy - 108, 4), withAlpha(GOLD.mid, 0.8));
    cv.paint(starShape(cx - 12, cy - 70, 8, 3.5, 5), solid(GOLD.hi));
  } else if (cfg.hat === 'bard') {
    const c = hex(cfg.hatColor || '#5a2a6a'), cd = shade(c, 0.55), cl = tint(c, 0.25);
    cv.paint(ellipse(cx, cy - 28, 82, 18), solid(OUT));
    cv.paint(ellipse(cx, cy - 30, 76, 15), vgrad3(cl, c, cd, 40));
    const cap = poly([[cx - 46, cy - 30], [cx - 42, cy - 68], [cx - 10, cy - 78], [cx + 18, cy - 56], [cx + 40, cy - 30]]);
    cv.paint(offsetShape(cap, 4), solid(OUT));
    cv.paint(cap, vgrad3(cl, c, cd, 256));
    cv.paint(rrect(cx, cy - 30, 76, 9, 3), solid(GOLD.dark));
    // перо
    cv.paint(capsule(cx + 38, cy - 46, cx + 78, cy - 92, 5), solid(hex('#e8d4a8')));
    for (let i = 0; i < 4; i++) {
      cv.paint(ellipse(cx + 46 + i * 9, cy - 55 - i * 10, 8, 4), solid(hex('#c83a3a')));
    }
  }
}

function drawCrown(cv, cfg, cx, cy) {
  const g = GOLD;
  cv.paint(poly([[cx - 48, cy - 44], [cx - 48, cy - 76], [cx - 26, cy - 58], [cx, cy - 86],
    [cx + 26, cy - 58], [cx + 48, cy - 76], [cx + 48, cy - 44]]), solid(hex('#5a3608')));
  cv.paint(poly([[cx - 44, cy - 46], [cx - 44, cy - 72], [cx - 24, cy - 56], [cx, cy - 82],
    [cx + 24, cy - 56], [cx + 44, cy - 72], [cx + 44, cy - 46]]), vgrad3(g.hi, g.mid, g.dark, 256));
  cv.paint(rrect(cx, cy - 48, 92, 10, 4), solid(g.dark));
  cv.paint(circle(cx, cy - 62, 5), solid(C.red));
  cv.paint(circle(cx - 28, cy - 60, 4), solid(C.blue));
  cv.paint(circle(cx + 28, cy - 60, 4), solid(C.green));
}

function drawGoblinHelmet(cv, cfg, cx, cy) {
  const m = hex(cfg.helmetColor || '#7a7a88'), md = shade(m, 0.45), ml = tint(m, 0.4);
  // рога
  for (const s of [-1, 1]) {
    const horn = poly([[cx + s * 46, cy - 26], [cx + s * 88, cy - 84], [cx + s * 96, cy - 56], [cx + s * 64, cy - 16]]);
    cv.paint(offsetShape(horn, 4), solid(OUT));
    cv.paint(horn, vgrad3(hex('#f4ecd8'), hex('#c8b48a'), hex('#7a6440'), 256));
    for (let i = 0; i < 3; i++) cv.paint(capsule(cx + s * (54 + i * 10), cy - 34 - i * 12, cx + s * (64 + i * 10), cy - 30 - i * 12, 3), withAlpha(hex('#8a7448'), 0.5));
  }
  const dome = clipRect(ellipse(cx, cy - 18, 70, 62), cx - 76, 10, cx + 76, cy - 20);
  cv.paint(offsetShape(dome, 3), solid(OUT));
  cv.paint(dome, vgrad3(ml, m, md, 256));
  // обод и шипы
  cv.paint(rrect(cx, cy - 26, 140, 15, 5), solid(OUT));
  cv.paint(rrect(cx, cy - 26, 134, 10, 4), vgrad3(ml, m, md, 256));
  for (let i = 0; i < 5; i++) {
    const x = cx - 48 + i * 24;
    cv.paint(poly([[x - 5, cy - 30], [x + 5, cy - 30], [x, cy - 44]]), solid(hex('#d8d2c2')));
  }
  cv.paint(circle(cx, cy - 48, 8), solid(GOLD.dark));
  cv.paint(circle(cx - 1, cy - 50, 4.5), solid(GOLD.hi));
  // плюмаж
  if (cfg.plume) {
    const pc = hex(cfg.plume);
    for (let i = 0; i < 4; i++) cv.paint(capsule(cx - 6 + i * 8, cy - 58, cx + 18 + i * 10, cy - 92, 9), solid(i % 2 ? shade(pc, 0.8) : pc));
  }
}

function drawGoblinHead(cv, cfg, cx, cy) {
  const skin = hex(cfg.skin), sd = hex(cfg.skinShade || cfg.skin);
  // уши
  for (const s of [-1, 1]) {
    const ear = poly([[cx + s * 40, cy - 10], [cx + s * 124, cy - 44], [cx + s * 106, cy + 8], [cx + s * 64, cy + 26]]);
    cv.paint(offsetShape(ear, 4), solid(OUT));
    cv.paint(ear, vgrad3(tint(skin, 0.2), skin, sd, 256));
    cv.paint(capsule(cx + s * 58, cy - 4, cx + s * 100, cy - 26, 3), withAlpha(shade(sd, 0.8), 0.5));
  }
  // голова + челюсть
  cv.paint(ellipse(cx, cy + 6, 68, 64), solid(OUT));
  cv.paint(ellipse(cx, cy + 6, 64, 60), vgrad3(tint(skin, 0.28), skin, sd, 256));
  cv.paint(ellipse(cx, cy + 40, 54, 32), solid(skin));
  cv.paint(ellipse(cx + 30, cy + 12, 30, 46), withAlpha(shade(sd, 0.7), 0.22));
  // глаза большие, жёлтые
  for (const s of [-1, 1]) {
    const ex = cx + s * 28, ey = cy - 2;
    cv.paint(ellipse(ex, ey, 20, 17), solid(OUT));
    cv.paint(ellipse(ex, ey, 17, 14), solid(hex('#f8f4e8')));
    cv.paint(circle(ex + s * 2, ey + 1, 9), solid(hex('#e8c23a')));
    cv.paint(circle(ex + s * 2, ey + 1, 4.5), solid(hex('#1a1410')));
    cv.paint(circle(ex + s * 2 - 3, ey - 3, 3), solid(WHITE));
    cv.paint(capsule(ex - 16, ey - 13, ex + 16, ey - 15, 2.5), solid(hex('#2a1a14')));
    // бровь-складка
    cv.paint(capsule(ex - s * 12, ey - 22, ex + s * 16, ey - 26, 4), solid(sd));
  }
  // нос
  cv.paint(poly([[cx, cy + 8], [cx - 9, cy + 26], [cx + 10, cy + 26]]), solid(sd));
  cv.paint(circle(cx - 2, cy + 22, 4), withAlpha(WHITE, 0.2));
  // рот с зубами
  const my = cy + 34;
  cv.paint(rrect(cx, my, 56, 20, 9), solid(hex('#2a1418')));
  for (let i = 0; i < 4; i++) {
    const tx = cx - 21 + i * 14;
    cv.paint(poly([[tx - 6, my - 9], [tx + 6, my - 9], [tx, my + 6]]), solid(hex('#f4ecd8')));
  }
  cv.paint(capsule(cx - 28, my - 13, cx + 28, my - 13, 2), solid(sd));
  drawBeardlessGoblinCheeks(cv, cfg, cx, cy);
}
function drawBeardlessGoblinCheeks(cv, cfg, cx, cy) {
  const sd = hex(cfg.skinShade || cfg.skin);
  cv.paint(ellipse(cx - 44, cy + 24, 10, 6), withAlpha(hex('#c85a5a'), 0.10));
  cv.paint(ellipse(cx + 44, cy + 24, 10, 6), withAlpha(hex('#c85a5a'), 0.10));
  // морщинки
  cv.paint(capsule(cx - 44, cy - 30, cx - 56, cy - 24, 1.6), withAlpha(sd, 0.6));
  cv.paint(capsule(cx + 44, cy - 30, cx + 56, cy - 24, 1.6), withAlpha(sd, 0.6));
}

function drawOrcHead(cv, cfg, cx, cy) {
  const skin = hex(cfg.skin), sd = hex(cfg.skinShade || cfg.skin);
  for (const s of [-1, 1]) {
    const ear = poly([[cx + s * 46, cy - 6], [cx + s * 96, cy - 30], [cx + s * 92, cy + 12], [cx + s * 60, cy + 20]]);
    cv.paint(offsetShape(ear, 4), solid(OUT));
    cv.paint(ear, vgrad3(tint(skin, 0.2), skin, sd, 256));
  }
  cv.paint(ellipse(cx, cy + 4, 70, 66), solid(OUT));
  cv.paint(ellipse(cx, cy + 4, 66, 62), vgrad3(tint(skin, 0.25), skin, sd, 256));
  // тяжёлая челюсть
  cv.paint(ellipse(cx, cy + 38, 60, 38), solid(skin));
  cv.paint(ellipse(cx + 30, cy + 10, 32, 48), withAlpha(shade(sd, 0.7), 0.25));
  for (const s of [-1, 1]) {
    const ex = cx + s * 26, ey = cy - 4;
    cv.paint(ellipse(ex, ey, 17, 14), solid(OUT));
    cv.paint(ellipse(ex, ey, 14, 11), solid(hex('#f4ecd8')));
    cv.paint(circle(ex + s * 2, ey + 1, 7), solid(hex('#c8a02a')));
    cv.paint(circle(ex + s * 2, ey + 1, 3.5), solid(hex('#140f0c')));
    cv.paint(circle(ex + s * 2 - 2.4, ey - 2.4, 2.4), solid(WHITE));
    cv.paint(capsule(ex - s * 14, ey - 18, ex + s * 18, ey - 22, 5), solid(hex('#3a2a1a')));
  }
  cv.paint(poly([[cx, cy + 8], [cx - 9, cy + 26], [cx + 10, cy + 26]]), solid(sd));
  // пасть
  cv.paint(rrect(cx, cy + 40, 58, 16, 7), solid(hex('#2a1214')));
  // клыки
  for (const s of [-1, 1]) {
    cv.paint(poly([[cx + s * 22, cy + 32], [cx + s * 34, cy + 32], [cx + s * 28, cy + 12]]), solid(hex('#f0e8d4')));
  }
  cv.paint(capsule(cx - 26, cy + 34, cx + 26, cy + 34, 2), solid(sd));
  drawBeardlessGoblinCheeks(cv, cfg, cx, cy);
}

function drawSkullHead(cv, cfg, cx, cy) {
  const bone = hex(cfg.skin || '#d8d2c2'), bd = shade(bone, 0.72), bl = tint(bone, 0.5);
  // череп
  cv.paint(ellipse(cx, cy - 2, 56, 60), solid(OUT));
  cv.paint(ellipse(cx, cy - 2, 53, 57), vgrad3(bl, bone, bd, 256));
  cv.paint(rrect(cx, cy + 44, 56, 34, 11), solid(OUT));
  cv.paint(rrect(cx, cy + 42, 50, 30, 9), vgrad3(bl, bone, bd, 256));
  // скулы
  cv.paint(ellipse(cx - 34, cy + 28, 12, 9), solid(bone));
  cv.paint(ellipse(cx + 34, cy + 28, 12, 9), solid(bone));
  // глазницы
  for (const s of [-1, 1]) {
    const ex = cx + s * 23;
    cv.paint(ellipse(ex, cy + 2, 17, 19), solid(hex('#161018')));
    cv.paint(circle(ex + s * 2, cy + 4, 5), solid(hex('#6ae0ff')));
    cv.paint(circle(ex + s * 2, cy + 4, 2.4), solid(hex('#e8ffff')));
    cv.paint(capsule(ex - 14, cy - 14, ex + 14, cy - 16, 2), solid(hex('#6a6050')));
  }
  // нос
  cv.paint(poly([[cx, cy + 18], [cx - 7, cy + 32], [cx + 7, cy + 32]]), solid(hex('#2a2024')));
  // зубы
  cv.paint(rrect(cx, cy + 42, 42, 18, 5), solid(hex('#3a302e')));
  for (let i = 0; i < 5; i++) {
    cv.paint(rrect(cx - 16 + i * 8, cy + 42, 5, 16, 1.5), solid(hex('#e8e0cc')));
  }
  // трещины
  cv.paint(capsule(cx - 16, cy - 40, cx - 8, cy - 24, 1.6), withAlpha(hex('#6a6050'), 0.8));
  cv.paint(capsule(cx - 8, cy - 24, cx - 14, cy - 10, 1.4), withAlpha(hex('#6a6050'), 0.7));
  cv.paint(capsule(cx + 28, cy - 30, cx + 20, cy - 14, 1.4), withAlpha(hex('#6a6050'), 0.6));
  cv.paint(capsule(cx, cy - 52, cx + 4, cy - 44, 1.2), withAlpha(hex('#6a6050'), 0.6));
}

function drawStoneHead(cv, cfg, cx, cy) {
  const m = hex(cfg.skin || '#8a96a8'), md = shade(m, 0.55), ml = tint(m, 0.35);
  const head = rrect(cx, cy + 2, 112, 124, 30);
  cv.paint(offsetShape(head, 4), solid(OUT));
  cv.paint(head, vgrad3(ml, m, md, 256));
  // грани
  cv.paint(poly([[cx - 54, cy - 40], [cx - 8, cy - 56], [cx + 10, cy - 20], [cx - 34, cy - 8]]), withAlpha(ml, 0.35));
  cv.paint(poly([[cx + 34, cy + 10], [cx + 54, cy - 20], [cx + 50, cy + 46], [cx + 26, cy + 40]]), withAlpha(hex('#000000'), 0.15));
  // трещины
  cv.paint(capsule(cx - 30, cy - 50, cx - 22, cy - 26, 2.4), solid(hex('#2a3038')));
  cv.paint(capsule(cx - 22, cy - 26, cx - 34, cy - 10, 2), solid(hex('#2a3038')));
  cv.paint(capsule(cx + 22, cy + 44, cx + 34, cy + 26, 2), solid(hex('#2a3038')));
  // глаза-щели с магическим светом
  for (const s of [-1, 1]) {
    cv.paint(rrect(cx + s * 24, cy - 6, 30, 12, 5), solid(hex('#1a1e26')));
    cv.paint(rrect(cx + s * 24, cy - 6, 24, 7, 3.5), solid(hex('#6ae0ff')));
    cv.paint(circle(cx + s * 24, cy - 6, 4), solid(hex('#e8ffff')));
  }
  // рот — щель с камнями
  cv.paint(rrect(cx, cy + 40, 50, 9, 4), solid(hex('#2a3038')));
  for (let i = 0; i < 5; i++) cv.paint(rrect(cx - 20 + i * 10, cy + 40, 5, 7, 1.5), solid(md));
  // магические прожилки
  cv.paint(capsule(cx - 46, cy + 16, cx - 36, cy + 4, 1.6), solid(hex('#6ae0ff')));
  cv.paint(capsule(cx + 42, cy - 30, cx + 30, cy - 40, 1.4), solid(hex('#6ae0ff')));
}

// --- оружие и аксессуары ----------------------------------------------------
function weaponSword(cv, cfg, cx, cy) {
  const x1 = cx + 64, y1 = cy + 90, x2 = cx + 116, y2 = cy - 52;
  cv.paint(capsule(x1, y1, x2, y2, 13), solid(OUT));
  cv.paint(capsule(x1, y1, x2, y2, 10), vgrad3(hex('#f4f8ff'), hex('#c0d0e8'), hex('#6a86a8'), 256));
  cv.paint(poly([[x2, y2], [x2 + 22, y2 - 26], [x2 + 14, y2 + 6]]), solid(hex('#e8eef8')));
  cv.paint(capsule(x1 - 15, y1 - 10, x1 + 10, y1 + 15, 8), solid(GOLD.dark));
  cv.paint(capsule(x1 - 12, y1 - 9, x1 + 8, y1 + 11, 5), solid(GOLD.mid));
  cv.paint(capsule(x1 + 6, y1 + 14, x1 + 24, y1 + 34, 6), solid(hex('#5a3a16')));
}
function weaponAxe(cv, cfg, cx, cy, mirrored) {
  const s = mirrored ? -1 : 1;
  const x1 = cx + s * 80, y1 = cy + 150, x2 = cx + s * 108, y2 = cy - 64;
  cv.paint(capsule(x1, y1, x2, y2, 8), solid(OUT));
  cv.paint(capsule(x1, y1, x2, y2, 5.5), solid(hex('#6a4a2a')));
  const blade = poly([
    [x2 - s * 4, y2 - 4], [x2 + s * 46, y2 - 34], [x2 + s * 60, y2 + 2],
    [x2 + s * 38, y2 + 30], [x2 - s * 2, y2 + 26],
  ]);
  cv.paint(offsetShape(blade, 4), solid(OUT));
  cv.paint(blade, vgrad3(hex('#e8eef8'), hex('#a8b8cc'), hex('#5a6a7a'), 256));
  cv.paint(capsule(x2 + s * 4, y2 - 10, x2 + s * 34, y2 - 12, 2), withAlpha(WHITE, 0.5));
}
function weaponClub(cv, cfg, cx, cy) {
  const x1 = cx + 78, y1 = cy + 110, x2 = cx + 108, y2 = cy - 40;
  cv.paint(capsule(x1, y1, x2, y2, 16), solid(OUT));
  cv.paint(capsule(x1, y1, x2, y2, 12), vgrad3(hex('#9a7448'), hex('#6a4a28'), hex('#3a2414'), 256));
  for (let i = 0; i < 4; i++) {
    cv.paint(circle(x1 + (x2 - x1) * (0.35 + i * 0.17) + (i % 2 ? 6 : -4), y1 + (y2 - y1) * (0.35 + i * 0.17), 4),
      solid(hex('#c8c0b0')));
  }
}
function weaponDagger(cv, cfg, cx, cy) {
  const x1 = cx + 58, y1 = cy + 58, x2 = cx + 96, y2 = cy + 10;
  cv.paint(capsule(x1, y1, x2, y2, 7), solid(OUT));
  cv.paint(capsule(x1, y1, x2, y2, 4.5), solid(hex('#dfe8f5')));
  cv.paint(capsule(x1 - 9, y1 + 9, x1 + 5, y1 - 5, 5), solid(GOLD.dark));
}
function weaponBow(cv, cfg, cx, cy) {
  const bx = cx - 98, by = cy + 30;
  cv.paint(ring(bx, by, 62, 8), solid(OUT));
  cv.paint(ring(bx, by, 62, 5), solid(hex('#6a4a2a')));
  // тетива
  cv.paint(capsule(bx + 30, by - 54, bx + 30, by + 54, 1.6), solid(hex('#e8dcc0')));
  // стрела
  cv.paint(capsule(bx + 18, by, bx + 86, by, 2.2), solid(hex('#c8b898')));
  cv.paint(poly([[bx + 86, by], [bx + 70, by - 5], [bx + 70, by + 5]]), solid(hex('#dfe8f5')));
}
function weaponStaff(cv, cfg, cx, cy) {
  const x = cx + 94;
  cv.paint(capsule(x, cy + 160, x, cy - 62, 6), solid(OUT));
  cv.paint(capsule(x, cy + 160, x, cy - 62, 3.5), solid(hex('#6a4a2a')));
  const glow = hex(cfg.accent || '#9fe8ff');
  softPaint(cv, circle(x, cy - 82, 30), glow, 24, 0.8);
  cv.paint(circle(x, cy - 82, 22), solid(OUT));
  cv.paint(circle(x, cy - 82, 18), rgrad(x - 5, cy - 88, 22, tint(glow, 0.6), shade(glow, 0.5), 1.2));
  cv.paint(starShape(x, cy - 82, 16, 6, 6), withAlpha(WHITE, 0.75));
}
function weaponFire(cv, cfg, cx, cy) {
  const x = cx - 88, y = cy + 96;
  softPaint(cv, circle(x, y, 42), hex('#ffb030'), 28, 0.7);
  cv.paint(flameShape(x, y, 46, 64), solid(hex('#e0501a')));
  cv.paint(flameShape(x, y + 6, 26, 40), solid(hex('#ffd24a')));
  cv.paint(circle(x, y + 12, 9), solid(hex('#fffce0')));
}
function weaponBanner(cv, cfg, cx, cy) {
  const x = cx + 92;
  cv.paint(capsule(x, cy + 170, x, cy - 70, 5), solid(OUT));
  cv.paint(capsule(x, cy + 170, x, cy - 70, 3), solid(hex('#6a4a2a')));
  const flag = poly([[x, cy - 66], [x + 74, cy - 52], [x + 46, cy - 24], [x + 74, cy + 4], [x, cy - 10]]);
  cv.paint(offsetShape(flag, 3), solid(OUT));
  cv.paint(flag, vgrad3(hex('#e0603a'), hex('#b03a22'), hex('#6a1a10'), 256));
  cv.paint(starShape(x + 30, cy - 32, 12, 5, 5), solid(GOLD.hi));
}
function weaponLute(cv, cfg, cx, cy) {
  const x = cx - 76, y = cy + 118;
  cv.paint(ellipse(x, y, 36, 30), solid(OUT));
  cv.paint(ellipse(x, y, 32, 26), vgrad3(hex('#c88a4a'), hex('#9a5a2a'), hex('#5a3014'), 256));
  cv.paint(circle(x, y, 10), solid(hex('#3a2014')));
  cv.paint(capsule(x, y, x + 34, y - 74, 6), solid(OUT));
  cv.paint(capsule(x, y, x + 34, y - 74, 3.5), solid(hex('#6a4a2a')));
  for (let i = 0; i < 3; i++) cv.paint(capsule(x - 10 + i * 8, y - 4, x + 26 + i * 8, y - 70, 0.9), solid(hex('#e8dcc0')));
}
function weaponFlask(cv, cfg, cx, cy) {
  const x = cx + 80, y = cy + 108;
  cv.paint(rrect(x, y - 34, 12, 24, 3), solid(hex('#d8d2c2')));
  cv.paint(poly([[x - 12, y - 22], [x + 12, y - 22], [x + 24, y + 18], [x - 24, y + 18]]), solid(OUT));
  cv.paint(poly([[x - 9, y - 20], [x + 9, y - 20], [x + 19, y + 15], [x - 19, y + 15]]), solid(hex('#7fe08a')));
  cv.paint(ellipse(x, y + 2, 12, 8), withAlpha(WHITE, 0.35));
  cv.paint(circle(x + 6, y + 8, 2), solid(WHITE));
}
function weaponShield(cv, cfg, cx, cy) {
  const accent = hex(cfg.accent || '#3f8ae0');
  cv.paint(shieldShape(cx - 82, cy + 140, 86, 104), solid(OUT));
  cv.paint(shieldShape(cx - 82, cy + 138, 80, 98), vgrad3(tint(accent, 0.5), accent, shade(accent, 0.45), 256));
  cv.paint(shieldShape(cx - 82, cy + 136, 58, 72), vgrad3(hex('#e8eef8'), hex('#9fb6d8'), hex('#5a7090'), 256));
  cv.paint(starShape(cx - 82, cy + 138, 20, 8, 5), solid(GOLD.hi));
}
function drawWeapon(cv, cfg, cx, cy, front) {
  const w = cfg.weapon;
  if (!w) return;
  const back = ['sword', 'axe', 'club', 'bow', 'staff', 'banner', 'lute', 'dagger'];
  const isBack = back.indexOf(w) >= 0;
  if (front === isBack) return;
  if (w === 'sword') weaponSword(cv, cfg, cx, cy);
  else if (w === 'axe') { weaponAxe(cv, cfg, cx, cy, false); if (cfg.dual) weaponAxe(cv, cfg, cx, cy, true); }
  else if (w === 'club') weaponClub(cv, cfg, cx, cy);
  else if (w === 'dagger') weaponDagger(cv, cfg, cx, cy);
  else if (w === 'bow') weaponBow(cv, cfg, cx, cy);
  else if (w === 'staff') weaponStaff(cv, cfg, cx, cy);
  else if (w === 'fire') weaponFire(cv, cfg, cx, cy);
  else if (w === 'banner') weaponBanner(cv, cfg, cx, cy);
  else if (w === 'lute') weaponLute(cv, cfg, cx, cy);
  else if (w === 'flask') weaponFlask(cv, cfg, cx, cy);
  else if (w === 'shield') weaponShield(cv, cfg, cx, cy);
}

function drawHalo(cv, cfg, cx, cy) {
  const c = hex(cfg.halo || '#ffe9a8');
  softPaint(cv, ring(cx, cy - 66, 54, 10), c, 14, 0.55);
  cv.paint(ring(cx, cy - 66, 54, 5), solid(c));
  cv.paint(ring(cx, cy - 66, 54, 2), withAlpha(WHITE, 0.8));
}

function drawGoggles(cv, cfg, cx, cy) {
  for (const s of [-1, 1]) {
    const x = cx + s * 26, y = cy - 2;
    cv.paint(circle(x, y, 21), solid(hex('#3a2a14')));
    cv.paint(circle(x, y, 17), solid(hex('#7fd8e8')));
    cv.paint(circle(x, y, 12), rgrad(x - 4, y - 4, 14, hex('#e8ffff'), hex('#3a8ab0'), 1.2));
    cv.paint(circle(x - 5, y - 5, 4), solid(WHITE));
  }
  cv.paint(capsule(cx - 10, cy - 2, cx + 10, cy - 2, 4), solid(hex('#3a2a14')));
  cv.paint(capsule(cx - 46, cy - 2, cx - 64, cy + 6, 4), solid(hex('#3a2a14')));
  cv.paint(capsule(cx + 46, cy - 2, cx + 64, cy + 6, 4), solid(hex('#3a2a14')));
}

function drawBust(cv, cfg) {
  const cx = 128;
  const cy = cfg.headY || 112;
  portraitBG(cv, cfg);
  if (cfg.halo) drawHalo(cv, cfg, cx, cy);
  drawWeapon(cv, cfg, cx, cy, false);
  if (cfg.hairStyle === 'long') drawLongHairBack(cv, cfg, cx, cy);
  if (cfg.hood && cfg.head !== 'skeleton') drawHood(cv, cfg, cx, cy, true);
  if (cfg.hood && cfg.head === 'skeleton') drawHood(cv, cfg, cx, cy, true);
  drawBody(cv, cfg);
  drawNeck(cv, cfg, cx, cy);

  if (cfg.head === 'goblin') {
    drawGoblinHead(cv, cfg, cx, cy);
    if (cfg.helmet) drawGoblinHelmet(cv, cfg, cx, cy);
  } else if (cfg.head === 'orc') {
    drawOrcHead(cv, cfg, cx, cy);
  } else if (cfg.head === 'skeleton') {
    drawSkullHead(cv, cfg, cx, cy);
  } else if (cfg.head === 'stone') {
    drawStoneHead(cv, cfg, cx, cy);
  } else {
    drawHumanHead(cv, cfg, cx, cy);
    if (cfg.beard) drawBeard(cv, cfg, cx, cy);
    if (cfg.helmet) drawHelmet(cv, cfg, cx, cy);
    else if (cfg.hood) drawHood(cv, cfg, cx, cy, false);
    else if (cfg.hat) drawHat(cv, cfg, cx, cy);
    else drawHairFront(cv, cfg, cx, cy);
    if (cfg.crown) drawCrown(cv, cfg, cx, cy);
  }
  if (cfg.hood && (cfg.head === 'goblin' || cfg.head === 'skeleton')) drawHood(cv, cfg, cx, cy, false);
  if (cfg.goggles) drawGoggles(cv, cfg, cx, cy);

  drawWeapon(cv, cfg, cx, cy, true);

  // кайма-свет по левому краю и лёгкая виньетка
  softPaint(cv, ellipse(cx - 88, cy + 10, 18, 90), WHITE, 26, 0.10);
  vignette(cv, hex('#000000'), 0.22, 2.1);
  cv.clipRounded(30);
}

const HEROES = [
  { id: 'paladin', role: 'tank', bg: ['#2f5596', '#101d3c'], skin: '#f2c49b', skinShade: '#c98a5f',
    hair: '#e8b64c', hairStyle: 'short', armor: '#b8c4d4', armorDark: '#5a6678', accent: '#3f8ae0',
    helmet: true, helmetColor: '#c8d4e4', plume: '#3f8ae0', metal: true, weapon: 'shield', eyes: '#3a6aa8', emblem: 'star' },
  { id: 'golem', role: 'tank', bg: ['#3f6f96', '#122430'], head: 'stone', skin: '#8a96a8', skinShade: '#5a6678',
    armor: '#6a7688', armorDark: '#3a4452', accent: '#6ae0ff', metal: true, eyes: '#6ae0ff', emblem: 'gem' },
  { id: 'berserker', role: 'tank', bg: ['#7a3a24', '#2a1008'], skin: '#e0a878', skinShade: '#b07a50',
    hair: '#a8441e', hairStyle: 'mohawk', beard: '#a8441e', beardStyle: 'full', armor: '#7a5a3a', armorDark: '#3a2414',
    accent: '#e0602a', weapon: 'axe', dual: true, eyes: '#5a8a3a', strap: true, metal: true, stern: true },
  { id: 'warrior', role: 'fighter', bg: ['#5a2a24', '#240c0a'], skin: '#eec49b', skinShade: '#c08a60',
    hair: '#7a4a26', hairStyle: 'short', armor: '#9aa4b4', armorDark: '#4a5464', accent: '#c83a2a',
    weapon: 'sword', eyes: '#5a7a3a', metal: true, strap: true },
  { id: 'rogue', role: 'fighter', bg: ['#3f2a5a', '#140c20'], skin: '#e8b48c', skinShade: '#b8825e',
    hair: '#3a2a3e', hairStyle: 'short', hood: '#3f2a5a', armor: '#32243e', armorDark: '#1a1022',
    accent: '#8a5fd8', weapon: 'dagger', eyes: '#6ae07a', strap: true, stern: true },
  { id: 'bannerman', role: 'fighter', bg: ['#7a4a1e', '#2a1608'], skin: '#d99a6a', skinShade: '#a86a3e',
    hair: '#c86a2a', hairStyle: 'short', beard: '#c86a2a', armor: '#a86a2a', armorDark: '#5a3a14',
    accent: '#e8b44a', weapon: 'banner', eyes: '#5a3a1a', metal: true, strap: true },
  { id: 'pyromancer', role: 'mage', bg: ['#8a2a10', '#2a0804'], skin: '#f0b98e', skinShade: '#c08a60',
    hair: '#c8401e', hairStyle: 'long', robe: '#b23424', armorDark: '#5e1a10', accent: '#ffb43a',
    weapon: 'fire', eyes: '#4aa04a', emblem: 'gem' },
  { id: 'archer', role: 'mage', bg: ['#2a5a34', '#0e2412'], skin: '#e8b48c', skinShade: '#b8825e',
    hair: '#5a3a1e', hairStyle: 'short', hood: '#2a5a34', armor: '#3a6a3a', armorDark: '#1a301a',
    accent: '#8ade5a', weapon: 'bow', eyes: '#5a8a3a', strap: true },
  { id: 'ice_mage', role: 'mage', bg: ['#2a5a8a', '#081a30'], skin: '#f2d0b4', skinShade: '#c8a080',
    hair: '#e8eef8', hairStyle: 'long', robe: '#3a6a9a', armorDark: '#1a3a5a', accent: '#9fe8ff',
    weapon: 'staff', eyes: '#3a8ac8', emblem: 'gem', hat: 'wizard', hatColor: '#2a3a7a' },
  { id: 'priestess', role: 'support', bg: ['#7a6a2a', '#2a2410'], skin: '#e8b48c', skinShade: '#b8825e',
    hair: '#3a2a3e', hairStyle: 'long', robe: '#f0e6cc', armorDark: '#b8a880', accent: '#e8c35a',
    eyes: '#8a5a2a', halo: '#ffe9a8', metal: true, emblem: 'star' },
  { id: 'bard', role: 'support', bg: ['#5a3a7a', '#1e102a'], skin: '#f0c49b', skinShade: '#c08a60',
    hair: '#a86a2a', hairStyle: 'short', hat: 'bard', hatColor: '#5a2a6a', armor: '#7a4a8a', armorDark: '#3a204a',
    accent: '#e8c35a', weapon: 'lute', eyes: '#3a6a8a', strap: true },
  { id: 'alchemist', role: 'support', bg: ['#3a5a2a', '#14240e'], skin: '#e8d0a8', skinShade: '#b8a078',
    hair: '#6a5a3a', hairStyle: 'messy', armor: '#5a7a3a', armorDark: '#2a3a1a', accent: '#7fe08a',
    weapon: 'flask', eyes: '#5a8a2a', goggles: true, strap: true },
];

for (const h of HEROES) {
  make('heroes', h.id, 256, 256, cv => drawBust(cv, h));
}

const SKINS = [
  { id: 'goblin_brute', role: 'fighter', head: 'goblin', bg: ['#3f6f3a', '#14240e'], skin: '#7fb04a', skinShade: '#4f7a2a',
    armor: '#6a4a2a', armorDark: '#3a2414', accent: '#e8b44a', weapon: 'club', eyes: '#e8c23a', metal: true, strap: true },
  { id: 'goblin_stabber', role: 'fighter', head: 'goblin', bg: ['#4a5a2a', '#1a240e'], skin: '#9ab85a', skinShade: '#5a7a2a',
    armor: '#4a5a2a', armorDark: '#243014', accent: '#8ade5a', weapon: 'dagger', eyes: '#e8c23a', strap: true },
  { id: 'goblin_shaman', role: 'mage', head: 'goblin', bg: ['#5a3a6a', '#1e102a'], skin: '#7ab06a', skinShade: '#4a7a3a',
    hood: '#5a3a6a', robe: '#4a2a6a', armorDark: '#2a123a', accent: '#d8a0ff', weapon: 'staff', eyes: '#e8c23a' },
  { id: 'orc_guard', role: 'tank', head: 'orc', bg: ['#2f4a3a', '#0e1a14'], skin: '#4f7a5a', skinShade: '#2f4a3a',
    armor: '#5a5a6a', armorDark: '#2a2a38', accent: '#8a9aaa', weapon: 'shield', eyes: '#c8a02a', metal: true, strap: true },
  { id: 'skeleton_archer', role: 'mage', head: 'skeleton', bg: ['#4a4a55', '#1a1a22'], skin: '#d8d2c2', skinShade: '#a49a86',
    hood: '#2a4a3a', robe: '#2a4a3a', armorDark: '#14241e', accent: '#8ade5a', weapon: 'bow', eyes: '#6ae0ff' },
];
for (const s of SKINS) {
  make('heroes', s.id, 256, 256, cv => drawBust(cv, s));
}

make('heroes', 'cmdr_player', 256, 256, cv => drawBust(cv, {
  bg: ['#2a4a8a', '#0c1730'], skin: '#f2c49b', skinShade: '#c98a5f',
  hair: '#e8b64c', hairStyle: 'short', armor: '#c8b06a', armorDark: '#6a5424', accent: '#3f8ae0',
  metal: true, crown: true, cape: '#2a4a8a', weapon: 'shield', eyes: '#3a6aa8', emblem: 'star', strap: true,
}));

make('heroes', 'cmdr_goblin', 256, 256, cv => drawBust(cv, {
  bg: ['#5a2230', '#20080e'], head: 'goblin', skin: '#6a9a4a', skinShade: '#3f6a2a',
  armor: '#5a4a2a', armorDark: '#2a1e10', accent: '#c83a2a',
  helmet: true, helmetColor: '#7a7a88', plume: '#c83a2a', metal: true, weapon: 'axe', eyes: '#e8c23a', emblem: 'skull',
}));

// ---------------------------------------------------------------- background
// Детерминированный «шум» для дерева.
let seed = 1234567;
function rnd() {
  seed = (seed * 1103515245 + 12345) & 0x7fffffff;
  return seed / 0x7fffffff;
}

// Столешница крупным планом: тёплое дерево, фаски досок, прожилки, сучки, свет слева-сверху.
make('bg', 'table', 1600, 1600, cv => {
  cv.paint(rrect(800, 800, 1600, 1600, 0), vgrad3(hex('#a86e34'), hex('#8a5826'), hex('#5a3416'), 1600));
  const plankH = 160;
  for (let i = 0; i < 10; i++) {
    const y = i * plankH;
    const base = i % 3 === 0 ? hex('#a8703a') : (i % 3 === 1 ? hex('#94602e') : hex('#9c682f'));
    cv.paint(rrect(800, y + plankH / 2, 1600, plankH - 4, 0), vgrad3(tint(base, 0.12), base, shade(base, 0.78), 1600));
    // фаска
    cv.paint(rrect(800, y + 3, 1600, 4, 0), withAlpha(hex('#e0a860'), 0.38));
    cv.paint(rrect(800, y + plankH - 2, 1600, 5, 0), withAlpha(hex('#2a1408'), 0.5));
    // стыки досок
    for (let j = 0; j < 4; j++) {
      const x = ((i * 593 + j * 397) % 1600);
      cv.paint(rrect(x, y + plankH / 2, 4, plankH - 6, 0), withAlpha(hex('#3a1e0c'), 0.45));
      cv.paint(rrect(x + 3, y + plankH / 2, 2, plankH - 6, 0), withAlpha(hex('#c88a4a'), 0.28));
    }
  }
  // прожилки
  for (let i = 0; i < 420; i++) {
    const x = rnd() * 1600, y = rnd() * 1600;
    const len = 30 + rnd() * 160;
    const bend = (rnd() * 2 - 1) * 8;
    cv.paint(capsule(x, y, x + len, y + bend, 1.2 + rnd() * 1.6),
      withAlpha(rnd() < 0.5 ? hex('#6a3c18') : hex('#c0864a'), 0.09 + rnd() * 0.14));
  }
  // длинные тёмные волокна
  for (let i = 0; i < 70; i++) {
    const x = rnd() * 1600, y = rnd() * 1600;
    cv.paint(capsule(x, y, x + 120 + rnd() * 300, y + (rnd() * 2 - 1) * 10, 2.4), withAlpha(hex('#5a3214'), 0.12));
  }
  // сучки
  for (const k of [[260, 300], [1320, 1240], [1450, 260], [180, 1420], [900, 1500], [1100, 80]]) {
    cv.paint(ellipse(k[0], k[1], 40, 22), withAlpha(hex('#3a1e0c'), 0.5));
    cv.paint(ellipse(k[0], k[1], 28, 15), solid(hex('#5a3214')));
    cv.paint(ellipse(k[0], k[1], 16, 8), solid(hex('#3a1e0c')));
    cv.paint(ellipse(k[0] - 4, k[1] - 2, 7, 3.5), solid(hex('#8a5628')));
  }
  // свет из верхнего левого угла
  softPaint(cv, ellipse(420, 320, 500, 420), hex('#ffd9a0'), 260, 0.28);
  softPaint(cv, ellipse(1050, 900, 700, 560), hex('#ffb060'), 300, 0.10);
  vignette(cv, hex('#180c04'), 0.36, 2.2);
});

// Лист пергамента (9-slice): тёплый центр, потёртые края, волокна, пятна.
make('ui', 'parchment', 512, 512, cv => {
  cv.paint(rrect(256, 260, 510, 510, 26), withAlpha(hex('#2a1608'), 0.55));
  cv.paint(rrect(256, 256, 500, 500, 24), solid(hex('#7a5a30')));
  cv.paint(rrect(256, 256, 490, 490, 21), vgrad3(hex('#f2e2bc'), hex('#e8d4a8'), hex('#c9ad78'), 512));
  cv.paint(rrect(256, 256, 470, 470, 18), vgrad3(hex('#f8eccb'), hex('#f0dfb8'), hex('#dcc295'), 512));
  // волокна
  for (let i = 0; i < 300; i++) {
    const x = 30 + rnd() * 452, y = 30 + rnd() * 452;
    cv.paint(capsule(x, y, x + 8 + rnd() * 26, y + (rnd() * 2 - 1) * 4, 0.8), withAlpha(hex('#b8925a'), 0.10 + rnd() * 0.12));
  }
  // пятна
  for (let i = 0; i < 16; i++) {
    const x = 50 + rnd() * 412, y = 50 + rnd() * 412;
    softPaint(cv, circle(x, y, 8 + rnd() * 22), hex('#b8925a'), 18, 0.06 + rnd() * 0.06);
  }
  // потёртые уголки (в 9-slice не тиражируются)
  for (const p of [[26, 26], [486, 24], [28, 486], [484, 484]]) {
    cv.paint(circle(p[0], p[1], 9 + rnd() * 5), withAlpha(hex('#a8845a'), 0.35));
    cv.paint(circle(p[0] + 4, p[1] + 4, 4 + rnd() * 3), withAlpha(hex('#f8eccb'), 0.4));
  }
  // лёгкая рамка-тиснение
  cv.paint(rrect(256, 256, 462, 462, 16), withAlpha(hex('#b8925a'), 0.22));
  cv.paint(rrect(256, 256, 456, 456, 15), withAlpha(hex('#fff4d8'), 0.18));
});

// ---------------------------------------------------------------- декор
make('ui', 'deco_barrel', 200, 220, cv => {
  // бочка с элем, вид спереди
  cv.paint(rrect(100, 128, 164, 154, 42), solid(hex('#2a1608')));
  cv.paint(rrect(100, 124, 156, 148, 38), vgrad3(hex('#a8703c'), hex('#7a4a20'), hex('#4a2a10'), 220));
  for (let i = 0; i < 6; i++) {
    const x = 34 + i * 26;
    cv.paint(capsule(x, 54, x + (i % 2 ? 4 : -2), 196, 1.6), withAlpha(hex('#3a1e0c'), 0.55));
    cv.paint(capsule(x + 4, 54, x + 8, 196, 1.2), withAlpha(hex('#c88a4a'), 0.25));
  }
  // обручи
  for (const y of [78, 170]) {
    cv.paint(rrect(100, y, 170, 15, 6), solid(hex('#2a2630')));
    cv.paint(rrect(100, y, 164, 10, 4), vgrad3(hex('#8a8796'), hex('#5a5668'), hex('#33313c'), 220));
    for (let i = 0; i < 5; i++) cv.paint(circle(36 + i * 32, y - 1, 2), withAlpha(hex('#c8c5d2'), 0.6));
  }
  // верхний срез и пиво
  cv.paint(ellipse(100, 54, 80, 30), solid(hex('#2a1608')));
  cv.paint(ellipse(100, 54, 74, 25), vgrad3(hex('#b07a44'), hex('#8a5a2c'), hex('#5a3614'), 80));
  cv.paint(ellipse(100, 56, 64, 19), solid(hex('#4a2a10')));
  cv.paint(ellipse(100, 54, 60, 17), solid(hex('#c88a3a')));
  cv.paint(ellipse(100, 54, 56, 14), solid(hex('#e8b45a')));
  // пена
  for (let i = 0; i < 12; i++) {
    cv.paint(circle(52 + rnd() * 96, 50 + rnd() * 12, 6 + rnd() * 8), withAlpha(hex('#fff4d8'), 0.65));
  }
  // блик
  cv.paint(capsule(42, 100, 46, 150, 3), withAlpha(WHITE, 0.18));
});

make('ui', 'deco_coins', 180, 130, cv => {
  // каменная плита
  cv.paint(rrect(92, 100, 168, 42, 14), withAlpha(hex('#000000'), 0.35));
  cv.paint(poly([[16, 84], [60, 70], [148, 74], [170, 94], [142, 118], [38, 112]]), solid(hex('#4a4652')));
  cv.paint(poly([[24, 84], [64, 74], [142, 78], [160, 94], [136, 110], [42, 104]]), vgrad3(hex('#8a8796'), hex('#6a6776'), hex('#4a4755'), 130));
  // три стопки монет
  const stacks = [[52, 58, 7], [92, 50, 9], [132, 62, 5]];
  for (const st of stacks) {
    for (let i = 0; i < st[2]; i++) {
      const y = st[1] + i * 7;
      cv.paint(ellipse(st[0], y + 2, 20, 8), solid(hex('#5a3608')));
      cv.paint(ellipse(st[0], y, 20, 8), solid(hex('#8a5a14')));
      cv.paint(ellipse(st[0], y - 1, 17, 6), vgrad3(hex('#ffe9a8'), hex('#e8b44a'), hex('#b07a1c'), 20));
      cv.paint(ellipse(st[0] - 5, y - 3, 7, 2.5), withAlpha(WHITE, 0.5));
    }
  }
  // отдельные монеты
  for (const c of [[34, 92], [158, 88], [112, 106]]) {
    cv.paint(ellipse(c[0], c[1] + 1, 15, 9), solid(hex('#5a3608')));
    cv.paint(ellipse(c[0], c[1], 15, 9), solid(hex('#8a5a14')));
    cv.paint(ellipse(c[0], c[1] - 1, 12, 7), vgrad3(hex('#ffe9a8'), hex('#e8b44a'), hex('#b07a1c'), 20));
  }
  // блеск
  cv.paint(starShape(120, 30, 9, 3, 4), solid(hex('#fff4c0')));
  cv.paint(starShape(36, 40, 6, 2, 4), solid(hex('#fff4c0')));
});

make('ui', 'deco_rune', 140, 160, cv => {
  softPaint(cv, circle(70, 84, 52), hex('#6ae0ff'), 34, 0.35);
  const sh = poly([[22, 20], [62, 10], [108, 18], [126, 62], [116, 126], [76, 152], [34, 140], [12, 96], [14, 52]]);
  cv.paint(offsetShape(sh, 5), solid(hex('#1a1c24')));
  cv.paint(sh, vgrad3(hex('#9a98a8'), hex('#6a6878'), hex('#3a3846'), 160));
  cv.paint(poly([[30, 30], [64, 22], [100, 30], [112, 66], [100, 112], [72, 132], [42, 122], [26, 86], [26, 52]]),
    withAlpha(hex('#c8c5d2'), 0.18));
  // руна
  const rc = hex('#9fe8ff');
  softPaint(cv, capsule(58, 44, 58, 116, 10), rc, 18, 0.8);
  cv.paint(capsule(58, 44, 58, 116, 6), solid(rc));
  cv.paint(capsule(58, 44, 92, 64, 6), solid(rc));
  cv.paint(capsule(92, 64, 58, 84, 6), solid(rc));
  cv.paint(capsule(58, 84, 96, 110, 6), solid(rc));
  cv.paint(capsule(56, 46, 56, 114, 2), solid(WHITE));
  // трещины
  cv.paint(capsule(30, 112, 46, 96, 1.4), withAlpha(hex('#2a2832'), 0.7));
  cv.paint(capsule(104, 34, 96, 52, 1.2), withAlpha(hex('#2a2832'), 0.7));
});

// ---------------------------------------------------------------- icon
make('bg', 'icon', 512, 512, cv => {
  cv.paint(rrect(256, 256, 512, 512, 0), solid(hex('#171320')));
  cv.paint(circle(256, 256, 236), solid(hex('#2a2140')));
  cv.paint(shieldShape(256, 250, 300, 340), solid(hex('#2f5fb3')));
  cv.paint(shieldShape(256, 250, 260, 300), solid(hex('#d9a441')));
  cv.paint(shieldShape(256, 250, 220, 260), solid(hex('#171320')));
  // меч
  cv.paint(capsule(210, 330, 300, 180, 18), solid(hex('#dfe8f5')));
  cv.paint(capsule(210, 330, 240, 280, 18), solid(hex('#9fb6d8')));
  cv.paint(capsule(190, 350, 230, 310, 14), solid(C.gold));
  cv.paint(poly([[300, 180], [322, 158], [314, 194]]), solid(hex('#dfe8f5')));
  drawText(cv, '4X4', 256, 380, 12, C.gold, 'center');
});

// ---------------------------------------------------------------- write atlases
function writeAtlas(file, list) {
  const lines = [];
  for (const name of list.sort()) {
    lines.push('images {');
    lines.push(`  image: "/assets/gen/${file.includes('heroes') ? 'heroes' : 'ui'}/${name}.png"`);
    lines.push('}');
  }
  lines.push('extrude_borders: 2');
  fs.writeFileSync(file, lines.join('\n') + '\n');
}

// ---------------------------------------------------------------- write sprites
for (const g of Object.values(groups)) {
  const dir = g === groups.ui ? UI_DIR : g === groups.heroes ? HERO_DIR : BG_DIR;
  fs.mkdirSync(dir, { recursive: true });
  for (const s of g) {
    if (s.name === 'icon') {
      savePNG(path.join(ROOT, 'assets', 'icon.png'), s.w, s.h, s.cv.toRGBA());
      continue;
    }
    if (g === groups.heroes && s.w === 256) {
      // портреты в игре не крупнее 150 px: 200 px достаточно, атлас влезает в 1024²
      s.cv = s.cv.resized(200, 200);
      s.w = 200;
      s.h = 200;
    } else if (g === groups.ui && s.name !== 'hud_ribbon') {
      // UI-атлас в 1024²: 0.8 достаточно, чтобы все рамки, карты и иконки влезли
      const nw = Math.max(8, Math.round(s.w * 0.8));
      const nh = Math.max(8, Math.round(s.h * 0.8));
      s.cv = s.cv.resized(nw, nh);
      s.w = nw;
      s.h = nh;
    }
    savePNG(path.join(dir, `${s.name}.png`), s.w, s.h, s.cv.toRGBA());
  }
}
fs.mkdirSync(path.dirname(UI_ATLAS), { recursive: true });
writeAtlas(UI_ATLAS, groups.ui.map(s => s.name));
writeAtlas(HERO_ATLAS, groups.heroes.map(s => s.name));

// ---------------------------------------------------------------- contact sheet
const all = [
  ...groups.ui.map(s => ({ group: 'ui', ...s })),
  ...groups.heroes.map(s => ({ group: 'heroes', ...s })),
  ...groups.bg.map(s => ({ group: 'bg', ...s })),
];
const COLS = 8, CELL_W = 190, CELL_H = 200;
const rows = Math.ceil(all.length / COLS);
const sheet = new Canvas(COLS * CELL_W, rows * CELL_H);
sheet.paint(rrect(COLS * CELL_W / 2, rows * CELL_H / 2, COLS * CELL_W, rows * CELL_H, 0), solid(hex('#101018')));
let idx = 0;
const manifest = [];
for (const item of all) {
  const col = idx % COLS, row = Math.floor(idx / COLS);
  const cx = col * CELL_W + CELL_W / 2;
  const cy = row * CELL_H + CELL_H / 2;
  sheet.paint(rrect(cx, cy, CELL_W - 12, CELL_H - 12, 10), solid(hex('#1b1a24')));
  const scale = Math.min(1, (CELL_W - 36) / item.w, (CELL_H - 56) / item.h);
  const ox = cx - item.w * scale / 2;
  const oy = cy - item.h * scale / 2 - 10;
  // nearest-neighbour blit
  for (let y = 0; y < item.h * scale; y++) {
    for (let x = 0; x < item.w * scale; x++) {
      const sx = Math.floor(x / scale), sy = Math.floor(y / scale);
      const i = (sy * item.w + sx) * 4;
      const a = item.cv.px[i + 3];
      if (a > 0.01) {
        sheet.blend(Math.round(ox + x), Math.round(oy + y), item.cv.px[i], item.cv.px[i + 1], item.cv.px[i + 2], a);
      }
    }
  }
  drawText(sheet, item.name, cx, cy + CELL_H / 2 - 34, 2, withAlpha(WHITE, 0.8), 'center');
  manifest.push(`${String(idx + 1).padStart(2, '0')}  ${item.group.padEnd(6)} ${item.name}  ${item.w}x${item.h}`);
  idx++;
}
fs.mkdirSync(path.dirname(SHEET), { recursive: true });
savePNG(SHEET, sheet.w, sheet.h, sheet.toRGBA());
fs.writeFileSync(SHEET_TXT, manifest.join('\n') + '\n');

console.log(`placeholders: ${groups.ui.length} ui, ${groups.heroes.length} heroes, ${groups.bg.length} bg`);
console.log(`sheet: ${SHEET} (${all.length} images)`);
