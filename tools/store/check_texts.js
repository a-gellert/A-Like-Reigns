#!/usr/bin/env node
// Длина текстов карточки (store/texts/*.md) против пределов консоли Яндекс Игр. Код выхода 1 — что-то не влезло.
'use strict';
const fs = require('fs');
const path = require('path');
const DIR = path.resolve(__dirname, '../../store/texts');
const LIMIT = [['название', 1, 50], ['коротко', 1, 70], ['SEO', 50, 160], ['описание', 100, 1000], ['как играть', 100, 1000], ['ключевые слова', 1, 100]];
for (const f of fs.readdirSync(DIR).filter(x => x.endsWith('.md'))) {
  const parts = fs.readFileSync(path.join(DIR, f), 'utf8').replace(/\r/g, '').split(/^## .*\n/m).slice(1).map(s => s.trim());
  const row = LIMIT.map(([name, lo, hi], i) => {
    const n = [...(parts[i] || '')].length, ok = n >= lo && n <= hi;
    if (!ok) process.exitCode = 1;
    return `${ok ? '' : '!! '}${name} ${n}/${hi}`;
  });
  console.log(f, '|', row.join(' | '));
}
