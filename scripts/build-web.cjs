'use strict';

// Bundle only the assets referenced by index.html. Keep scripts restricted to
// these exact bytes even when the page is opened directly from disk.
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const root = path.resolve(__dirname, '..');
const read = name => fs.readFileSync(path.join(root, name), 'utf8').replace(/\r\n?/g, '\n');
const hashes = [];
let html = read('index.html')
  .replace('href="assets/icon.png"', () => 'href="data:image/svg+xml;base64,' +
    Buffer.from(read('assets/atom-icon.svg')).toString('base64') + '"')
  .replace('type="image/png"', 'type="image/svg+xml"')
  .replace('<link rel="stylesheet" href="styles.css">', () => '<style>' + read('styles.css') + '</style>')
  .replace(/<script src="([\w.-]+\.js)"><\/script>/g, (_, name) => {
    const source = read(name);
    if (/<\/script/i.test(source)) throw new Error('Unexpected script terminator in ' + name);
    hashes.push("'sha256-" + createHash('sha256').update(source).digest('base64') + "'");
    return '<script>' + source + '</script>';
  });
if (!hashes.length || !html.includes("default-src 'self';") || /\b(?:src|href)="(?!#|data:)/i.test(html)) {
  throw new Error('Check the standalone page for unbundled resources or a changed CSP');
}
html = html.replace("default-src 'self';", "default-src 'none'; script-src " + hashes.join(' ') + ';');
const output = path.join(root, 'dist', 'PeriodicTable.html');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, html);
console.log('Built ' + output);
