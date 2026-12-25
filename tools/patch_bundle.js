#!/usr/bin/env node
// tools/patch_bundle.js — после сборки: иконка и эмблема заставки в папку игры, проверка состава.
//   node tools/patch_bundle.js "bundle/web/duel4x4"
'use strict';
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const app = path.resolve(process.argv[2] || '');
const index = path.join(app, 'index.html');
if (!process.argv[2] || !fs.existsSync(index)) {
  console.error('usage: node tools/patch_bundle.js <папка с index.html>');
  process.exit(2);
}
fs.rmSync(path.join(app, '.gitattributes'), { force: true });
fs.copyFileSync(path.join(ROOT, 'assets', 'icon.png'), path.join(app, 'icon.png'));
fs.copyFileSync(path.join(ROOT, 'assets', 'gen', 'ui', 'emblem.png'), path.join(app, 'emblem.png'));

// Требования площадки: index.html в корне, рядом конфиг и локальная копия Bridge, имена без пробелов и кириллицы.
const bad = [];
let bytes = 0;
(function walk(dir) {
  for (const f of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, f.name);
    if (!/^[\w.\-]+$/.test(f.name)) bad.push('имя файла: ' + p);
    if (f.isDirectory()) walk(p); else bytes += fs.statSync(p).size;
  }
})(app);
for (const f of ['playgama-bridge.js', 'playgama-bridge-config.json', 'dmloader.js', 'icon.png', 'emblem.png']) {
  if (!fs.existsSync(path.join(app, f))) bad.push('нет файла ' + f);
}
try { JSON.parse(fs.readFileSync(path.join(app, 'playgama-bridge-config.json'), 'utf8')); } catch (e) { bad.push('конфиг Bridge: ' + e.message); }
if (/\{\{/.test(fs.readFileSync(index, 'utf8'))) bad.push('в index.html остались незаполненные {{поля}}');
if (bytes > 100 * 1024 * 1024) bad.push('больше 100 МБ');
if (bad.length) {
  console.error('ПРОВЕРКА СБОРКИ НЕ ПРОШЛА\n  ' + bad.join('\n  '));
  process.exit(1);
}
console.log(`сборка в порядке: ${(bytes / 1048576).toFixed(2)} МБ`);
