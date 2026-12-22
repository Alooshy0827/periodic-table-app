'use strict';

// Use the same offline dataset as the browser and Electron builds.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const data = fs.readFileSync(path.join(__dirname, '..', 'data.js'), 'utf8');
const manifest = vm.runInNewContext(data +
  '\n;({elements: ELEMENTS, categories: Object.values(CATEGORIES), groups: GROUP_LABELS.map(g=>g.cas)})', {}, { timeout: 1000 });
if (manifest.elements.length !== 118 || manifest.elements.some((e, i) =>
  e.number !== i+1 || e.shells.reduce((a,b)=>a+b,0) !== i+1 ||
  !manifest.categories.some(c => c.id === e.category))) throw Error('Invalid element data');
fs.writeFileSync(process.argv[2], JSON.stringify(manifest) + '\n');
