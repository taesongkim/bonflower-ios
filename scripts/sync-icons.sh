#!/bin/sh
# Regenerates Widget/Icons.xcassets from the web app's commitment icons (bonflower-2 public/app/icons.js), so the
# widget draws exactly the icons the board does. Usage: scripts/sync-icons.sh ../bonflower-2
set -e
WEB="${1:-../bonflower-2}"
node -e "
import('$(cd "$WEB" && pwd)/public/app/icons.js').then(m => {
  const fs = require('fs'), base = 'Widget/Icons.xcassets';
  fs.mkdirSync(base, { recursive: true });
  fs.writeFileSync(base + '/Contents.json', JSON.stringify({ info: { author: 'xcode', version: 1 } }, null, 2));
  for (const [id, , , inner] of m.ICONS) {
    const d = base + '/ic-' + id + '.imageset';
    fs.mkdirSync(d, { recursive: true });
    fs.writeFileSync(d + '/ic-' + id + '.svg', '<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"16\" height=\"16\" viewBox=\"0 0 16 16\" fill=\"#000000\">' + inner.replaceAll('currentColor', '#000000') + '</svg>');
    fs.writeFileSync(d + '/Contents.json', JSON.stringify({ images: [{ filename: 'ic-' + id + '.svg', idiom: 'universal' }], info: { author: 'xcode', version: 1 }, properties: { 'preserves-vector-representation': true, 'template-rendering-intent': 'template' } }, null, 2));
  }
  console.log(m.ICONS.length + ' icons');
});"
