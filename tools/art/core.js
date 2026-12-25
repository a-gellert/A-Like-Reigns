'use strict';
// Ядро генератора: PNG, холст, формы (SDF), градиенты, свет.
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');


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
  // адаптивные фильтры строк: плавные градиенты сжимаются в разы лучше
  const stride = w * 4;
  const raw = Buffer.alloc((stride + 1) * h);
  const cand = [0, 1, 2, 3, 4].map(() => new Uint8Array(stride));
  for (let y = 0; y < h; y++) {
    const o = y * stride;
    let best = 0, bestSum = Infinity;
    for (let f = 0; f < 5; f++) {
      const row = cand[f];
      let sum = 0;
      for (let i = 0; i < stride; i++) {
        const x = rgba[o + i];
        const l = i >= 4 ? rgba[o + i - 4] : 0;
        const u = y ? rgba[o + i - stride] : 0;
        const ul = i >= 4 && y ? rgba[o + i - stride - 4] : 0;
        let v;
        if (f === 0) v = x;
        else if (f === 1) v = x - l;
        else if (f === 2) v = x - u;
        else if (f === 3) v = x - ((l + u) >> 1);
        else {
          const q = l + u - ul, pa = Math.abs(q - l), pb = Math.abs(q - u), pc = Math.abs(q - ul);
          v = x - (pa <= pb && pa <= pc ? l : pb <= pc ? u : ul);
        }
        v &= 255;
        row[i] = v;
        sum += v < 128 ? v : 256 - v;
      }
      if (sum < bestSum) { bestSum = sum; best = f; }
    }
    raw[y * (stride + 1)] = best;
    raw.set(cand[best], y * (stride + 1) + 1);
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

// Холст с логическими координатами: рисуем в w×h, пиксели — W×H (= w·s × h·s).
// Сглаживание считается по расстоянию до формы, поэтому любой масштаб s рисуется начисто.
class Canvas {
  constructor(w, h, s = 1) {
    this.w = w;
    this.h = h;
    this.s = s;
    this.W = Math.max(1, Math.round(w * s));
    this.H = Math.max(1, Math.round(h * s));
    this.px = new Float32Array(this.W * this.H * 4);
  }

  // пиксель устройства, обычное наложение
  blend(x, y, r, g, b, a) {
    if (a <= 0.0005) return;
    const p = this.px, i = (y * this.W + x) * 4;
    const da = p[i + 3];
    const oa = a + da * (1 - a);
    if (oa <= 0) return;
    const k = da * (1 - a);
    p[i] = (r * a + p[i] * k) / oa;
    p[i + 1] = (g * a + p[i + 1] * k) / oa;
    p[i + 2] = (b * a + p[i + 2] * k) / oa;
    p[i + 3] = oa;
  }

  // режимы: over | atop (только по уже нарисованному) | add | screen | mul (все три — тоже по нарисованному)
  put(x, y, r, g, b, a, mode) {
    if (a <= 0.0005) return;
    if (!mode || mode === 'over') { this.blend(x, y, r, g, b, a); return; }
    const p = this.px, i = (y * this.W + x) * 4;
    if (p[i + 3] <= 0) return;
    if (mode === 'atop') {
      p[i] += (r - p[i]) * a; p[i + 1] += (g - p[i + 1]) * a; p[i + 2] += (b - p[i + 2]) * a;
    } else if (mode === 'add') {
      p[i] = Math.min(1, p[i] + r * a); p[i + 1] = Math.min(1, p[i + 1] + g * a); p[i + 2] = Math.min(1, p[i + 2] + b * a);
    } else if (mode === 'screen') {
      p[i] = 1 - (1 - p[i]) * (1 - r * a); p[i + 1] = 1 - (1 - p[i + 1]) * (1 - g * a); p[i + 2] = 1 - (1 - p[i + 2]) * (1 - b * a);
    } else if (mode === 'mul') {
      p[i] *= 1 + (r - 1) * a; p[i + 1] *= 1 + (g - 1) * a; p[i + 2] *= 1 + (b - 1) * a;
    }
  }

  // обойти пиксели прямоугольника логических координат: fn(x, y, dx, dy)
  each(bbox, fn) {
    const s = this.s;
    const x0 = Math.max(0, Math.floor(bbox[0] * s)), y0 = Math.max(0, Math.floor(bbox[1] * s));
    const x1 = Math.min(this.W - 1, Math.ceil(bbox[2] * s)), y1 = Math.min(this.H - 1, Math.ceil(bbox[3] * s));
    for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) fn((x + 0.5) / s, (y + 0.5) / s, x, y);
  }

  paint(shape, colorFn, mul = 1, mode) {
    const s = this.s;
    this.each(shape.bbox, (x, y, dx, dy) => {
      const cov = clamp(0.5 - shape.d(x, y) * s, 0, 1);
      if (cov <= 0.002) return;
      const c = colorFn(x, y);
      this.put(dx, dy, c[0], c[1], c[2], (c[3] === undefined ? 1 : c[3]) * cov * mul, mode);
    });
  }

  // залить весь холст функцией цвета
  fill(colorFn, mul = 1, mode) {
    this.each([0, 0, this.w, this.h], (x, y, dx, dy) => {
      const c = colorFn(x, y);
      this.put(dx, dy, c[0], c[1], c[2], (c[3] === undefined ? 1 : c[3]) * mul, mode);
    });
  }

  toRGBA() {
    const out = new Uint8Array(this.W * this.H * 4);
    for (let i = 0; i < out.length; i++) out[i] = Math.round(clamp(this.px[i], 0, 1) * 255);
    return out;
  }

  // вырезать форму из холста (альфа → 0 внутри)
  cut(shape) {
    const s = this.s;
    this.each(shape.bbox, (x, y, dx, dy) => {
      this.px[(dy * this.W + dx) * 4 + 3] *= 1 - clamp(0.5 - shape.d(x, y) * s, 0, 1);
    });
  }

  // оставить только то, что внутри формы
  keep(shape) {
    const s = this.s;
    this.each([0, 0, this.w, this.h], (x, y, dx, dy) => {
      this.px[(dy * this.W + dx) * 4 + 3] *= clamp(0.5 - shape.d(x, y) * s, 0, 1);
    });
  }

  clipRounded(radius) { this.keep(rrect(this.w / 2, this.h / 2, this.w, this.h, radius)); }

  // цвет в логической точке, премультиплицированный (билинейно)
  sample(x, y) {
    const sx = x * this.s - 0.5, sy = y * this.s - 0.5;
    const x0 = Math.floor(sx), y0 = Math.floor(sy), fx = sx - x0, fy = sy - y0;
    let r = 0, g = 0, b = 0, a = 0;
    for (let j = 0; j < 2; j++) for (let i = 0; i < 2; i++) {
      const px = x0 + i, py = y0 + j;
      if (px < 0 || py < 0 || px >= this.W || py >= this.H) continue;
      const w = (i ? fx : 1 - fx) * (j ? fy : 1 - fy);
      const k = (py * this.W + px) * 4, al = this.px[k + 3] * w;
      r += this.px[k] * al; g += this.px[k + 1] * al; b += this.px[k + 2] * al; a += al;
    }
    return [r, g, b, a];
  }

  // нарисовать другой холст: центр (cx, cy), масштаб, поворот (рад), прозрачность; o.tint(c) — перекраска
  draw(src, cx, cy, scale = 1, rot = 0, alpha = 1, mode, o = {}) {
    const co = Math.cos(-rot), si = Math.sin(-rot);
    const flip = o.flip ? -1 : 1;
    const R = Math.hypot(src.w, src.h) * scale / 2 + 2;
    this.each([cx - R, cy - R, cx + R, cy + R], (x, y, dx, dy) => {
      const u = x - cx, v = y - cy;
      const c = src.sample((u * co - v * si) * flip / scale + src.w / 2, (u * si + v * co) / scale + src.h / 2);
      if (c[3] <= 0.002) return;
      let rgb = [c[0] / c[3], c[1] / c[3], c[2] / c[3]];
      if (o.tint) rgb = o.tint(rgb, x, y);
      this.put(dx, dy, rgb[0], rgb[1], rgb[2], c[3] * alpha, mode);
    });
  }

  // размытие (три прохода квадратом ≈ гаусс), r — в логических единицах
  blur(r) {
    const R = Math.max(1, Math.round(r * this.s * 0.6)), W = this.W, H = this.H, p = this.px;
    for (let i = 0; i < p.length; i += 4) { p[i] *= p[i + 3]; p[i + 1] *= p[i + 3]; p[i + 2] *= p[i + 3]; }
    const pass = (n, m, at) => {
      const buf = new Float32Array(n * 4);
      for (let j = 0; j < m; j++) {
        const acc = [0, 0, 0, 0];
        for (let k = -R; k <= R; k++) { const q = at(clamp(k, 0, n - 1), j); for (let c = 0; c < 4; c++) acc[c] += p[q + c]; }
        for (let i = 0; i < n; i++) {
          for (let c = 0; c < 4; c++) buf[i * 4 + c] = acc[c] / (2 * R + 1);
          const q1 = at(Math.min(n - 1, i + R + 1), j), q0 = at(Math.max(0, i - R), j);
          for (let c = 0; c < 4; c++) acc[c] += p[q1 + c] - p[q0 + c];
        }
        for (let i = 0; i < n; i++) { const q = at(i, j); for (let c = 0; c < 4; c++) p[q + c] = buf[i * 4 + c]; }
      }
    };
    for (let t = 0; t < 3; t++) {
      pass(W, H, (i, j) => (j * W + i) * 4);
      pass(H, W, (i, j) => (i * W + j) * 4);
    }
    for (let i = 0; i < p.length; i += 4) {
      const a = p[i + 3];
      if (a > 1e-5) { p[i] /= a; p[i + 1] /= a; p[i + 2] /= a; }
    }
    return this;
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
  const cx = cv.w / 2, cy = cv.h / 2, r = Math.hypot(cx, cy), p = power || 2.2;
  const c = color || [0, 0, 0];
  cv.fill((x, y) => [c[0], c[1], c[2], Math.pow(clamp(Math.hypot(x - cx, y - cy) / r, 0, 1), p) * strength]);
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

const GOLD = {
  hi: hex('#ffe9a8'), mid: hex('#e8b64a'), dark: hex('#8a5a14'), edge: hex('#5a3608'),
};

// Металлическая окантовка: тёмный контур, цветной кант, золотая жила, тёмное окно.

// мягкая форма: край размыт на blur внутрь и наружу
function softPaint(cv, shape, color, blur, alpha, mode) {
  const b = shape.bbox;
  cv.each([b[0] - blur, b[1] - blur, b[2] + blur, b[3] + blur], (x, y, dx, dy) => {
    const t = clamp((shape.d(x, y) + blur) / (2 * blur), 0, 1);
    const a = alpha * (1 - t * t * (3 - 2 * t));
    if (a > 0.002) cv.put(dx, dy, color[0], color[1], color[2], a, mode);
  });
}
function arc(cv, cx, cy, r, a0, a1, w, fill) {
  const steps = Math.max(6, Math.ceil(Math.abs(a1 - a0) * r / 6));
  for (let i = 0; i < steps; i++) {
    const t0 = a0 + (a1 - a0) * i / steps, t1 = a0 + (a1 - a0) * (i + 1) / steps;
    cv.paint(capsule(cx + Math.cos(t0) * r, cy + Math.sin(t0) * r, cx + Math.cos(t1) * r, cy + Math.sin(t1) * r, w), fill);
  }
}

function clipRect(shape, x0, y0, x1, y1) {
  const rect = rrect((x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0, 0);
  return {
    bbox: [x0, y0, x1, y1],
    d: (x, y) => Math.max(shape.d(x, y), rect.d(x, y)),
  };
}

module.exports = {
  savePNG, clamp, lerp, hex, Canvas, OUTLINE, WHITE, CLEAR, C, ROLE_COLOR, solid, vgrad, withAlpha, mix, shade, tint, vgrad3, rgrad, glassHi, vignette, circle, ellipse, rrect, capsule, ring, poly, starShape, offsetShape, outlined, heartShape, shieldShape, diamond, flameShape, dropletShape, boltShape, textWidth, drawText, GOLD, softPaint, arc, clipRect,
};
