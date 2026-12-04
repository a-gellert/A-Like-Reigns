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
function slotBase(cv, fill, edge, w = 190, h = 220) {
  outlined(cv, rrect(w / 2, h / 2, w - 14, h - 14, 18), solid(fill), 7, edge);
  cv.paint(rrect(w / 2, h / 2 + 6, w - 40, h - 46, 10), solid(hex('#171320')));
  cv.paint(rrect(w / 2, h / 2 + 6, w - 44, h - 50, 9), withAlpha(hex('#000000'), 0.35));
  // верхний вырез-замок
  cv.paint(rrect(w / 2, 14, 44, 12, 6), solid(edge));
}

function slotShield(cv, fill, edge, w = 190, h = 220) {
  const cx = w / 2, cy = h / 2;
  outlined(cv, shieldShape(cx, cy, w - 16, h - 16), solid(fill), 7, edge);
  cv.paint(shieldShape(cx, cy + 4, w - 46, h - 52), solid(hex('#171320')));
  cv.paint(shieldShape(cx, cy + 4, w - 50, h - 56), withAlpha(hex('#000000'), 0.35));
  cv.paint(rrect(cx, 20, 46, 12, 6), solid(edge));
}

make('ui', 'slot_enemy', 190, 220, cv => slotBase(cv, C.enemy, C.enemyEdge));
make('ui', 'slot_ally', 190, 220, cv => slotBase(cv, C.ally, C.allyEdge));
make('ui', 'slot_tank_enemy', 190, 220, cv => slotShield(cv, C.enemy, C.enemyEdge));
make('ui', 'slot_tank_ally', 190, 220, cv => slotShield(cv, C.ally, C.allyEdge));
make('ui', 'slot_empty', 190, 220, cv => {
  outlined(cv, rrect(95, 110, 176, 206, 18), solid(C.stoneDark), 6);
  cv.paint(rrect(95, 112, 144, 170, 10), solid(hex('#2a2933')));
  // трещины
  cv.paint(capsule(52, 60, 76, 92, 2), withAlpha(hex('#8f8d9c'), 0.7));
  cv.paint(capsule(76, 92, 68, 120, 1.6), withAlpha(hex('#8f8d9c'), 0.7));
  cv.paint(capsule(130, 150, 148, 174, 1.8), withAlpha(hex('#8f8d9c'), 0.6));
  cv.paint(rrect(95, 14, 46, 12, 6), solid(C.stone));
});

// ---------------------------------------------------------------- ui: cards
function cardFrame(cv, fill, dark, w = 170, h = 235) {
  outlined(cv, rrect(w / 2, h / 2, w - 10, h - 10, 16), solid(fill), 5);
  cv.paint(rrect(w / 2, h / 2 + 12, w - 34, h - 64, 10), solid(dark));
  cv.paint(rrect(w / 2, h / 2 + 12, w - 38, h - 68, 9), withAlpha(hex('#0d0b12'), 0.35));
  // верхняя плашка под цену и владельца
  cv.paint(rrect(24, 26, 34, 34, 17), solid(hex('#20283a')));
  cv.paint(rrect(w - 28, 26, 36, 36, 18), solid(hex('#20283a')));
}
make('ui', 'card_strike', 170, 235, cv => cardFrame(cv, C.steel, hex('#27476e')));
make('ui', 'card_magic', 170, 235, cv => cardFrame(cv, C.magic, hex('#7a2a12')));
make('ui', 'card_support', 170, 235, cv => cardFrame(cv, C.support, hex('#8a6414')));
make('ui', 'card_spell', 170, 235, cv => cardFrame(cv, C.spell, hex('#3f1f63')));
make('ui', 'card_back', 170, 235, cv => {
  outlined(cv, rrect(85, 117, 160, 225, 16), solid(hex('#2a2140')), 5);
  cv.paint(rrect(85, 117, 132, 195, 10), solid(hex('#3a2d5a')));
  cv.paint(diamond(85, 105, 64, 84), withAlpha(C.gold, 0.85));
  cv.paint(diamond(85, 105, 40, 54), solid(hex('#2a2140')));
  cv.paint(diamond(85, 105, 20, 28), withAlpha(C.gold, 0.9));
  for (let i = 0; i < 5; i++) {
    const y = 30 + i * 16;
    cv.paint(rrect(85, y, 120, 3, 1.5), withAlpha(C.gold, 0.18));
  }
});

// ---------------------------------------------------------------- ui: icons
function iconBase(cv, tint) {
  outlined(cv, circle(32, 32, 28), solid(hex('#1d1a26')), 3);
  cv.paint(circle(32, 32, 24), solid(tint));
}
function iconHeart(cv, color) {
  outlined(cv, heartShape(32, 32, 44), solid(color), 3);
  cv.paint(circle(24, 24, 5), withAlpha(WHITE, 0.55));
}
make('ui', 'heart_red', 64, 64, cv => iconHeart(cv, C.red));
make('ui', 'heart_green', 64, 64, cv => iconHeart(cv, C.green));
make('ui', 'shield_chip', 64, 64, cv => {
  outlined(cv, shieldShape(32, 33, 46, 52), solid(C.blue), 3);
  cv.paint(shieldShape(32, 33, 30, 36), solid(hex('#2a4c8f')));
  cv.paint(rrect(32, 22, 4, 16, 2), withAlpha(WHITE, 0.6));
});
make('ui', 'crystal_on', 64, 64, cv => {
  outlined(cv, diamond(32, 32, 38, 48), solid(C.cyan), 3);
  cv.paint(diamond(32, 30, 22, 28), solid(hex('#7ff0f4')));
  cv.paint(poly([[32, 8], [38, 26], [32, 22]]), withAlpha(WHITE, 0.7));
});
make('ui', 'crystal_off', 64, 64, cv => {
  outlined(cv, diamond(32, 32, 38, 48), solid(C.stone), 3);
  cv.paint(diamond(32, 32, 22, 28), solid(hex('#4a4956')));
});
make('ui', 'cost_gem', 64, 64, cv => {
  outlined(cv, circle(32, 32, 26), solid(C.blue), 3);
  cv.paint(circle(32, 32, 20), solid(hex('#5f8fe8')));
  cv.paint(circle(24, 22, 6), withAlpha(WHITE, 0.6));
});
make('ui', 'skull', 64, 64, cv => {
  outlined(cv, circle(32, 28, 22), solid(C.bone), 3);
  cv.paint(rrect(32, 46, 24, 18, 6), solid(C.bone));
  cv.paint(circle(24, 27, 7), solid(hex('#2a2632')));
  cv.paint(circle(40, 27, 7), solid(hex('#2a2632')));
  cv.paint(poly([[32, 34], [37, 42], [27, 42]]), solid(hex('#2a2632')));
  cv.paint(rrect(26, 50, 3, 8, 1), solid(hex('#2a2632')));
  cv.paint(rrect(32, 50, 3, 8, 1), solid(hex('#2a2632')));
  cv.paint(rrect(38, 50, 3, 8, 1), solid(hex('#2a2632')));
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
  outlined(cv, starShape(32, 33, 24, 11, 5), solid(C.gold), 3);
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
  outlined(cv, circle(32, 32, 24), solid(C.gold), 3);
  cv.paint(ring(32, 32, 16, 3), solid(C.goldDark));
  cv.paint(rrect(32, 32, 6, 16, 2), solid(C.goldDark));
  cv.paint(circle(24, 23, 5), withAlpha(WHITE, 0.55));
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
  cv.paint(circle(85, 88, 76), withAlpha(hex('#000000'), 0.3));
  outlined(cv, circle(85, 82, 74), solid(C.green), 5);
  cv.paint(circle(85, 74, 62), withAlpha(WHITE, 0.18));
  cv.paint(poly([[62, 44], [96, 82], [62, 120]]), solid(WHITE));
  cv.paint(poly([[86, 44], [120, 82], [86, 120]]), solid(WHITE));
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
  outlined(cv, rrect(48, 48, 92, 92, 14), solid(C.parchment), 4, hex('#6b4a20'));
  cv.paint(rrect(48, 48, 80, 80, 10), solid(C.panel));
  cv.paint(rrect(48, 14, 52, 4, 2), withAlpha(hex('#8a6a38'), 0.5));
  cv.paint(rrect(48, 82, 52, 4, 2), withAlpha(hex('#8a6a38'), 0.5));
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

// ---------------------------------------------------------------- heroes
const HEROES = [
  { id: 'paladin', role: 'tank', color: '#2f6fb3' },
  { id: 'golem', role: 'tank', color: '#3f6f96' },
  { id: 'berserker', role: 'tank', color: '#6b3a2a' },
  { id: 'warrior', role: 'fighter', color: '#8a2a2a' },
  { id: 'rogue', role: 'fighter', color: '#4a3a5a' },
  { id: 'bannerman', role: 'fighter', color: '#a85a24' },
  { id: 'pyromancer', role: 'mage', color: '#a63a1a' },
  { id: 'archer', role: 'mage', color: '#3a7a4a' },
  { id: 'ice_mage', role: 'mage', color: '#3a6a9a' },
  { id: 'priestess', role: 'support', color: '#b08a2a' },
  { id: 'bard', role: 'support', color: '#7a4a8a' },
  { id: 'alchemist', role: 'support', color: '#5a7a3a' },
];

function roleGlyph(cv, role, cx, cy, size, color) {
  if (role === 'tank') {
    cv.paint(shieldShape(cx, cy, size, size * 1.12), color);
  } else if (role === 'fighter') {
    cv.paint(capsule(cx - size * 0.32, cy + size * 0.34, cx + size * 0.26, cy - size * 0.3, size * 0.1), color);
    cv.paint(capsule(cx - size * 0.4, cy + size * 0.42, cx - size * 0.1, cy + size * 0.12, size * 0.08), color);
    cv.paint(poly([[cx + size * 0.26, cy - size * 0.3], [cx + size * 0.46, cy - size * 0.48], [cx + size * 0.36, cy - size * 0.18]]), color);
  } else if (role === 'mage') {
    cv.paint(capsule(cx - size * 0.2, cy + size * 0.42, cx + size * 0.16, cy - size * 0.3, size * 0.07), color);
    cv.paint(starShape(cx + size * 0.26, cy - size * 0.38, size * 0.28, size * 0.11, 4), color);
  } else {
    cv.paint(heartShape(cx, cy + size * 0.04, size * 0.9), color);
  }
}

// Символ героя вместо подписи: по силуэту героя узнают без текста.
function heroGlyph(cv, id, cx, cy, s, col) {
  const f = solid(col), dark = solid(hex('#1d1a26'));
  const P = (x, y) => [cx + x * s, cy + y * s];
  switch (id) {
    case 'paladin':
      cv.paint(shieldShape(cx, cy, s * 1.0, s * 1.15), f);
      cv.paint(rrect(cx, cy, s * 0.14, s * 0.62, 3), dark);
      cv.paint(rrect(cx, cy - s * 0.08, s * 0.46, s * 0.14, 3), dark);
      break;
    case 'golem':
      cv.paint(rrect(cx, cy - s * 0.18, s * 0.66, s * 0.5, s * 0.1), f);
      cv.paint(rrect(cx, cy + s * 0.32, s * 0.9, s * 0.42, s * 0.12), f);
      cv.paint(rrect(cx - s * 0.16, cy - s * 0.22, s * 0.12, s * 0.08, 2), dark);
      cv.paint(rrect(cx + s * 0.16, cy - s * 0.22, s * 0.12, s * 0.08, 2), dark);
      break;
    case 'berserker':
      cv.paint(capsule(...P(0, -0.5), ...P(0, 0.55), s * 0.06), f);
      cv.paint(poly([P(-0.05, -0.42), P(-0.5, -0.6), P(-0.42, -0.05), P(-0.05, -0.15)]), f);
      cv.paint(poly([P(0.05, -0.42), P(0.5, -0.6), P(0.42, -0.05), P(0.05, -0.15)]), f);
      break;
    case 'warrior':
      cv.paint(capsule(...P(0, 0.2), ...P(0, -0.55), s * 0.09), f);
      cv.paint(poly([P(-0.09, -0.55), P(0, -0.72), P(0.09, -0.55)]), f);
      cv.paint(capsule(...P(-0.3, 0.22), ...P(0.3, 0.22), s * 0.07), f);
      cv.paint(capsule(...P(0, 0.22), ...P(0, 0.5), s * 0.07), f);
      break;
    case 'rogue':
      cv.paint(ellipse(cx, cy - s * 0.18, s * 0.5, s * 0.17), f);
      cv.paint(ellipse(cx - s * 0.2, cy - s * 0.18, s * 0.1, s * 0.06), dark);
      cv.paint(ellipse(cx + s * 0.2, cy - s * 0.18, s * 0.1, s * 0.06), dark);
      cv.paint(capsule(...P(-0.28, 0.6), ...P(0.22, 0.12), s * 0.06), f);
      cv.paint(poly([P(0.18, 0.08), P(0.34, 0.02), P(0.28, 0.18)]), f);
      break;
    case 'bannerman':
      cv.paint(capsule(...P(-0.32, -0.62), ...P(-0.32, 0.62), s * 0.05), f);
      cv.paint(poly([P(-0.28, -0.6), P(0.5, -0.45), P(0.3, -0.25), P(0.5, -0.05), P(-0.28, -0.1)]), f);
      break;
    case 'pyromancer':
      cv.paint(flameShape(cx, cy, s * 0.8, s * 1.1), f);
      cv.paint(flameShape(cx, cy + s * 0.14, s * 0.36, s * 0.52), dark);
      break;
    case 'archer':
      arc(cv, cx + s * 0.12, cy, s * 0.55, Math.PI * 0.55, Math.PI * 1.45, s * 0.06, f);
      cv.paint(capsule(...P(-0.05, -0.52), ...P(-0.05, 0.52), s * 0.02), f);
      cv.paint(capsule(...P(-0.5, 0), ...P(0.55, 0), s * 0.04), f);
      cv.paint(poly([P(0.55, -0.1), P(0.72, 0), P(0.55, 0.1)]), f);
      break;
    case 'ice_mage':
      for (let i = 0; i < 3; i++) {
        const a = i * Math.PI / 3, dx = Math.cos(a) * s * 0.6, dy = Math.sin(a) * s * 0.6;
        cv.paint(capsule(cx - dx, cy - dy, cx + dx, cy + dy, s * 0.06), f);
        for (const k of [-1, 1]) {
          const bx = cx + dx * 0.6 * k, by = cy + dy * 0.6 * k;
          cv.paint(capsule(bx, by, bx + Math.cos(a + 1.1 * k) * s * 0.2, by + Math.sin(a + 1.1 * k) * s * 0.2, s * 0.04), f);
          cv.paint(capsule(bx, by, bx + Math.cos(a - 1.1 * k + Math.PI) * s * -0.2, by + Math.sin(a - 1.1 * k + Math.PI) * s * -0.2, s * 0.04), f);
        }
      }
      break;
    case 'priestess':
      cv.paint(ring(cx, cy - s * 0.46, s * 0.26, s * 0.07), f);
      cv.paint(rrect(cx, cy + s * 0.12, s * 0.16, s * 0.8, 4), f);
      cv.paint(rrect(cx, cy - s * 0.02, s * 0.56, s * 0.16, 4), f);
      break;
    case 'bard':
      cv.paint(ellipse(cx - s * 0.22, cy + s * 0.42, s * 0.2, s * 0.15), f);
      cv.paint(ellipse(cx + s * 0.32, cy + s * 0.3, s * 0.2, s * 0.15), f);
      cv.paint(capsule(...P(-0.04, 0.42), ...P(-0.04, -0.5), s * 0.05), f);
      cv.paint(capsule(...P(0.5, 0.3), ...P(0.5, -0.62), s * 0.05), f);
      cv.paint(poly([P(-0.08, -0.56), P(0.55, -0.7), P(0.55, -0.48), P(-0.08, -0.34)]), f);
      break;
    case 'alchemist':
      cv.paint(rrect(cx, cy - s * 0.45, s * 0.24, s * 0.3, 4), f);
      cv.paint(poly([P(-0.12, -0.32), P(0.12, -0.32), P(0.48, 0.5), P(-0.48, 0.5)]), f);
      cv.paint(poly([P(-0.3, 0.16), P(0.3, 0.16), P(0.42, 0.44), P(-0.42, 0.44)]), solid(hex('#7fe08a')));
      cv.paint(circle(cx + s * 0.08, cy + s * 0.04, s * 0.06), solid(hex('#7fe08a')));
      break;
    default:
      cv.paint(circle(cx, cy, s * 0.4), f);
  }
}

function portrait(cv, opts) {
  const { id, role, color } = opts;
  const skin = opts.head ? opts : null;
  const bg = hex(color);
  cv.paint(rrect(128, 128, 256, 256, 0), solid(bg));
  // мягкая виньетка и «плечи»
  cv.paint(circle(128, 150, 108), withAlpha(hex('#ffffff'), 0.07));
  cv.paint(ellipse(128, 236, 116, 64), withAlpha(hex('#000000'), 0.18));
  if (skin) {
    // silhouette головы врага: уши/челюсть/глаза
    const head = hex(skin.head);
    cv.paint(ellipse(128, 112, 62, 70), solid(head));
    cv.paint(poly([[70, 86], [36, 76], [66, 120]]), solid(head));
    cv.paint(poly([[186, 86], [220, 76], [190, 120]]), solid(head));
    cv.paint(circle(106, 104, 9), solid(hex('#1a1410')));
    cv.paint(circle(150, 104, 9), solid(hex('#1a1410')));
    cv.paint(circle(103, 101, 3), solid(WHITE));
    cv.paint(circle(147, 101, 3), solid(WHITE));
    if (skin.teeth) {
      cv.paint(rrect(128, 150, 46, 20, 6), solid(hex('#2a1a14')));
      for (let i = 0; i < 4; i++) cv.paint(poly([[110 + i * 12, 144], [116 + i * 12, 144], [113 + i * 12, 158]]), solid(WHITE));
    }
    // у врагов — силуэт оружия роли на плече
    roleGlyph(cv, role, 200, 200, 52, withAlpha(hex('#ffffff'), 0.5));
  } else {
    softPaint(cv, circle(128, 120, 70), hex('#ffffff'), 40, 0.16);
    heroGlyph(cv, id, 128, 124, 150, [1, 1, 1, 0.92]);
  }
}

for (const h of HEROES) {
  make('heroes', h.id, 256, 256, cv => portrait(cv, h));
}

const SKINS = [
  { id: 'goblin_brute', color: '#3f6f3a', head: '#7fb04a', role: 'fighter', teeth: true },
  { id: 'goblin_stabber', color: '#4a5a2a', head: '#9ab85a', role: 'fighter', teeth: true },
  { id: 'goblin_shaman', color: '#5a3a6a', head: '#7ab06a', role: 'mage', teeth: true },
  { id: 'orc_guard', color: '#2f4a3a', head: '#4f7a5a', role: 'tank', teeth: true },
  { id: 'skeleton_archer', color: '#4a4a55', head: '#d8d2c2', role: 'mage', teeth: false },
];
for (const s of SKINS) {
  make('heroes', s.id, 256, 256, cv => portrait(cv, s));
}

make('heroes', 'cmdr_player', 256, 256, cv => {
  cv.paint(rrect(128, 128, 256, 256, 0), solid(hex('#26406e')));
  cv.paint(circle(128, 140, 110), withAlpha(hex('#ffffff'), 0.06));
  // корона
  cv.paint(poly([[76, 118], [76, 64], [104, 90], [128, 52], [152, 90], [180, 64], [180, 118]]), solid(C.gold));
  cv.paint(rrect(128, 118, 104, 14, 6), solid(C.goldDark));
  cv.paint(circle(128, 92, 8), solid(C.red));
  cv.paint(circle(100, 102, 6), solid(C.blue));
  cv.paint(circle(156, 102, 6), solid(C.green));
  // щит-эмблема
  cv.paint(shieldShape(128, 180, 72, 80), solid(hex('#9fb6d8')));
  cv.paint(shieldShape(128, 180, 52, 58), solid(hex('#26406e')));
  cv.paint(starShape(128, 182, 24, 10, 5), solid(C.gold));
});

make('heroes', 'cmdr_goblin', 256, 256, cv => {
  cv.paint(rrect(128, 128, 256, 256, 0), solid(hex('#4a2a34')));
  cv.paint(circle(128, 140, 110), withAlpha(hex('#ffffff'), 0.06));
  cv.paint(ellipse(128, 118, 64, 66), solid(hex('#6a9a4a')));
  cv.paint(poly([[70, 92], [34, 76], [64, 126]]), solid(hex('#6a9a4a')));
  cv.paint(poly([[186, 92], [222, 76], [192, 126]]), solid(hex('#6a9a4a')));
  cv.paint(circle(106, 110, 10), solid(hex('#1a1410')));
  cv.paint(circle(150, 110, 10), solid(hex('#1a1410')));
  cv.paint(circle(103, 107, 3), solid(WHITE));
  cv.paint(circle(147, 107, 3), solid(WHITE));
  cv.paint(poly([[84, 56], [84, 26], [102, 44], [128, 18], [154, 44], [172, 26], [172, 56]]), solid(C.red));
  cv.paint(rrect(128, 56, 96, 12, 5), solid(C.redDark));
  cv.paint(rrect(128, 150, 52, 22, 6), solid(hex('#2a1a14')));
  for (let i = 0; i < 4; i++) cv.paint(poly([[108 + i * 14, 144], [116 + i * 14, 144], [112 + i * 14, 160]]), solid(WHITE));
  cv.paint(ellipse(128, 236, 116, 50), withAlpha(hex('#000000'), 0.22));
});

// ---------------------------------------------------------------- background
// Детерминированный «шум» для дерева.
let seed = 1234567;
function rnd() {
  seed = (seed * 1103515245 + 12345) & 0x7fffffff;
  return seed / 0x7fffffff;
}

make('bg', 'table', 1600, 1600, cv => {
  cv.paint(rrect(800, 800, 1600, 1600, 0), solid(C.wood));
  // доски
  for (let i = 0; i < 8; i++) {
    const y = i * 200;
    cv.paint(rrect(800, y + 100, 1600, 196, 0), solid(i % 2 ? hex('#8f5f38') : hex('#845430')));
    cv.paint(rrect(800, y + 200, 1600, 6, 0), solid(hex('#5a3820')));
  }
  // прожилки
  for (let i = 0; i < 260; i++) {
    const x = Math.floor(rnd() * 1600);
    const y = Math.floor(rnd() * 1600);
    const len = 20 + Math.floor(rnd() * 90);
    cv.paint(rrect(x + len / 2, y, len, 2, 1), withAlpha(hex('#6a4024'), 0.25 + rnd() * 0.25));
  }
  // сучки
  for (const k of [[260, 300], [1320, 1240], [1450, 260], [180, 1420]]) {
    cv.paint(ellipse(k[0], k[1], 34, 20), solid(hex('#6a4024')));
    cv.paint(ellipse(k[0], k[1], 20, 11), solid(hex('#4a2a18')));
    cv.paint(ellipse(k[0], k[1], 9, 5), solid(hex('#7a5030')));
  }
  // пергамент в центре
  const [px, py, pw, ph] = [800, 800, 1220, 1220];
  cv.paint(rrect(px + 10, py + 14, pw, ph, 26), withAlpha(hex('#000000'), 0.35));
  cv.paint(rrect(px, py, pw, ph, 24), solid(hex('#4a3018')));
  cv.paint(rrect(px, py, pw - 18, ph - 18, 20), solid(C.parchment));
  cv.paint(rrect(px, py, pw - 46, ph - 46, 16), solid(hex('#f0dfb8')));
  // рамка-орнамент
  cv.paint(rrect(px, py, pw - 84, ph - 84, 10), withAlpha(hex('#b8925a'), 0.55));
  cv.paint(rrect(px, py, pw - 96, ph - 96, 10), solid(hex('#f0dfb8')));
  for (let i = 0; i < 4; i++) {
    const a = Math.PI / 4 + i * Math.PI / 2;
    const cx = px + Math.cos(a) * (pw / 2 - 62);
    const cy = py + Math.sin(a) * (ph / 2 - 62);
    cv.paint(diamond(cx, cy, 44, 44), withAlpha(hex('#b8925a'), 0.7));
    cv.paint(diamond(cx, cy, 24, 24), solid(hex('#f0dfb8')));
  }
  // лёгкие пятна на пергаменте
  for (let i = 0; i < 40; i++) {
    const x = px - pw / 2 + 60 + rnd() * (pw - 120);
    const y = py - ph / 2 + 60 + rnd() * (ph - 120);
    cv.paint(circle(x, y, 6 + rnd() * 18), withAlpha(hex('#c9ad78'), 0.08));
  }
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
    } else {
      savePNG(path.join(dir, `${s.name}.png`), s.w, s.h, s.cv.toRGBA());
    }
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
