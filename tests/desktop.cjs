'use strict';

// Runs inside the project's Electron version, using an isolated, temporary
// profile. The test window never replaces or changes the user's app window.
const {app, BrowserWindow} = require('electron');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
app.setPath('userData', fs.mkdtempSync(path.join(os.tmpdir(), 'periodic-test-')));
if (process.platform === 'darwin') app.dock.hide();

function checkLayout() {
  function check(value, label) {
    if (!value) throw new Error(label);
  }
  const buttons = [...document.querySelectorAll('.el-tile')];
  const at = id => document.getElementById(id);
  const detail = at('inspector').getBoundingClientRect();
  check(buttons.length === 118, 'Missing cells');
  check(!document.querySelector('[role="dialog"],.el-tile [title],.el-tile[title]'), 'Floating UI returned');
  check(document.documentElement.scrollWidth <= innerWidth, 'Page is wider than window');
  check(document.documentElement.scrollHeight <= innerHeight, 'Page is taller than window');
  const original = buttons.map(button => button.getBoundingClientRect());
  const headerY = at('structure-link').getBoundingClientRect().y;
  for (const [i,button] of buttons.entries()) {
    button.click();
    const n = button.dataset.number;
    check(at('number').textContent === n, 'Wrong selection ' + n);
    check(at('pin').getAttribute('aria-pressed') === 'true', 'Click did not pin ' + n);
    const rect = button.getBoundingClientRect();
    check(rect.top === original[i].top && rect.left === original[i].left, 'Cell moved ' + n);
    check(rect.right < detail.left, 'Details overlap ' + n);
    check(Math.abs(at('structure-link').getBoundingClientRect().y - headerY) < 1, 'Details moved ' + n);
    for (const fraction of [.2,.5,.8]) {
      const target = document.elementFromPoint(rect.x+fraction*rect.width,rect.y+fraction*rect.height);
      check(button.contains(target), 'Pointer blocked ' + n);
    }
  }
  for (const view of ['mass','phase','electronegativity','category']) {
    document.querySelector('.views [data-view="' + view + '"]').click();
    for (const button of buttons) {
      check(button.lastElementChild.scrollWidth <= button.clientWidth + 1, 'Clipped label ' + view + button.dataset.number);
    }
  }
  at('pin').click();
  return [innerWidth,innerHeight].join(' × ');
}

async function checkInteraction() {
  function check(value, label) {
    if (!value) throw new Error(label);
  }
  const at = id => document.getElementById(id);
  const button = n => document.querySelector('.el-tile[data-number="' + n + '"]');
  const selected = n => check(at('number').textContent === String(n),'Expected ' + n);
  const hover = async n => {
    button(n).dispatchEvent(new PointerEvent('pointerenter',{pointerType:'mouse'}));
    await new Promise(done => setTimeout(done,105));
  };
  await hover(26);
  selected(26);
  button(26).click();
  await hover(27);
  selected(26);
  at('tab-shells').click();
  check(document.querySelectorAll('.diagram g circle:not(.orbit)').length===26,'Wrong shell count');
  document.querySelector('.shell-row[data-shell="2"]').click();
  check(document.querySelectorAll('g.lit circle:not(.orbit)').length===14,'Wrong highlighted shell');
  at('tab-related').click();
  document.querySelector('.family-row[data-jump="44"]').click();
  selected(44);
  at('tab-overview').click();
  document.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape'}));
  await hover(27);
  selected(27);
  const input = at('search-input');
  input.focus();
  input.value = 'tie';
  input.dispatchEvent(new Event('input'));
  selected(26);
  input.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true}));
  check(at('pin').getAttribute('aria-pressed') === 'true','Enter did not pin');
  at('clear-filters').click();
  document.querySelector('.views [data-view=phase]').click();
  for (const [k,state] of [[1811,'liquid'],[3134,'gas']]) {
    document.querySelector('[data-temperature="' + k +'"]').click();
    check(at('phase').dataset.phase === state, 'Wrong phase at '+k);
    check(at('temp-slider').value === String(k), 'Wrong slider position');
  }
  // A range control emits input followed by change on each keyboard step.
  // The committed value, phase and counts must agree before the next frame.
  const slider = at('temp-slider');
  for (const [k,phase] of [[1810,'solid'],[1811,'liquid'],[3134,'gas'],[298,'solid']]) {
    slider.value = k;
    slider.dispatchEvent(new Event('input', {bubbles:true}));
    slider.dispatchEvent(new Event('change', {bubbles:true}));
    check(at('temp-k').textContent === k + ' K', 'Delayed slider value ' + k);
    check(at('phase').dataset.phase === phase, 'Delayed phase change ' + k);
    const count = document.querySelector('.phase-key [data-phase="' + phase + '"] .phase-count');
    check(Number(count.textContent) === document.querySelectorAll('.el-tile[data-phase="' + phase + '"]').length, 'Phase count mismatch');
  }
  slider.value = 4000;
  slider.dispatchEvent(new Event('input', {bubbles:true}));
  at('temp-reset').click();
  await new Promise(done => requestAnimationFrame(done));
  check(at('temp-k').textContent === '298 K' && at('phase').dataset.phase === 'solid', 'Room temperature');
  selected(26);
  document.querySelector('.phase-key [data-phase="liquid"]').click();
  check(document.querySelectorAll('.el-tile:not(.dim)').length === 2,'Liquid filter');
  at('clear-filters').click();
  check(document.querySelectorAll('.el-tile:not(.dim)').length === 118,'Filter reset');
  const mode = document.documentElement.dataset.theme;
  at('theme-toggle').click();
  check(document.documentElement.dataset.theme !== mode, 'Theme did not change');
}

app.whenReady().then(async () => {
  const offline = process.argv.includes('--offline');
  const win = new BrowserWindow({
    show: false, frame: false, width: 960, height: 680, enableLargerThanScreen: true,
    webPreferences: {
      preload:offline ? undefined : path.resolve(__dirname,'../electron/preload.js'),
      backgroundThrottling:false, nodeIntegration:false, sandbox:true, contextIsolation:true
    }
  });
  const run = fn => win.webContents.executeJavaScript('('+fn.toString()+')()');
  await win.loadFile(path.resolve(__dirname, offline ? '../dist/PeriodicTable.html' : '../index.html'));
  for (const [w,h] of [[960,680],[1024,768],[1280,800],[1440,891]]) {
    win.setContentSize(w,h);
    await new Promise(done => setTimeout(done,120));
    console.log('✓ 118 cells, all views, stable detail layout at',await run(checkLayout));
  }
  await run(checkInteraction);
  console.log('✓ preview, pin, search, tabs, related elements, temperature, filters, theme');
  win.destroy();
  app.quit();
}).catch(error => {
  console.error(error);
  app.exit(1);
});
