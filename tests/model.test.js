'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const {create, phaseAt, phaseLabels} = require('../model.js');

const data = fs.readFileSync(path.join(__dirname, '..', 'data.js'), 'utf8');
const {elements, categories} = vm.runInNewContext(data + '\n;({elements: ELEMENTS, categories: CATEGORIES})');
const {byNumber, search, move, family} = create(elements, categories);
const symbols = q => Array.from(search(q), e => e.symbol);

test('each of the 118 elements occupies exactly one cell, with one electron marker per electron', () => {
  assert.equal(byNumber.size,118);
  assert.equal(new Set(elements.map(e => e.row*100 + e.col)).size,118);
  for (let n=1; n<=118; n++) {
    const el = byNumber.get(n);
    assert.ok(el && categories[el.category]);
    assert.equal(el.shells.reduce((sum,count) => sum+count,0),n);
  }
});

test('canonical symbols, names, numbers, pinyin and English names find the right element', () => {
  for (const el of elements) {
    for (const key of [el.symbol, el.nameZh, el.nameEn, String(el.number)]) {
      assert.deepEqual(symbols(key),[el.symbol],key);
    }
    assert.equal(search(el.symbol.toLowerCase())[0],el);
    assert.ok(search(el.pinyin).includes(el));
  }
});

test('pinyin and chemical symbol collisions do not steal a search', () => {
  assert.deepEqual(symbols('Ge'),['Ge']);
  assert.equal(symbols('  ge ')[0],'Ge');
  assert.deepEqual(symbols('Lu'),['Lu']);
  assert.deepEqual(symbols('lǚ'),['Al']);
  assert.ok(symbols('lv').includes('Al'));
  assert.deepEqual(symbols('tie'),['Fe']);
  assert.deepEqual(symbols('OXYGEN'),['O']);
  assert.deepEqual(symbols('001'),['H']);
  assert.deepEqual(symbols('119'),[]);
  assert.deepEqual(symbols('不存在的元素'),[]);
  assert.equal(symbols(' ').length,118);
  assert.ok(search('过渡金属').every(el => el.category === 'transition-metal'));
});

test('horizontal navigation respects atomic number, vertical navigation follows visible columns', () => {
  const next = (n,k,allowed) => move(byNumber.get(n),k,allowed).number;
  assert.equal(next(1,'ArrowLeft'),1);
  assert.equal(next(118,'ArrowRight'),118);
  assert.equal(next(56,'ArrowRight'),57);
  assert.equal(next(103,'ArrowRight'),104);
  assert.equal(next(26,'ArrowDown'),44);
  assert.equal(next(44,'ArrowUp'),26);
  assert.equal(next(2,'ArrowDown'),10);
  assert.equal(next(9,'ArrowRight',search('卤素')),17);
  assert.equal(next(4,'ArrowRight',[]),4);
  assert.equal(family(byNumber.get(57)).length,15);
  assert.ok(family(byNumber.get(92)).every(e => e.category === 'actinide'));
});

test('phase labels preserve recorded states and account for missing data', () => {
  for (const el of elements) {
    assert.equal(phaseAt(el,298),el.phase);
    for (const temp of [0,1,297,298,299,1000,3500,6000]) assert.ok(phaseLabels[phaseAt(el,temp)]);
  }
  const iron = byNumber.get(26);
  assert.equal(phaseAt(iron,iron.meltK-1),'solid');
  assert.equal(phaseAt(iron,iron.meltK),'liquid');
  assert.equal(phaseAt(iron,iron.boilK),'gas');
  assert.equal(phaseAt(byNumber.get(100),4000),'unknown');
  assert.equal(phaseAt(byNumber.get(108),5000),'unknown');
  assert.equal(phaseAt(byNumber.get(118),299),'unknown');
  assert.deepEqual(Array.from(elements.filter(e => phaseAt(e,298)==='liquid'),e => e.symbol),['Br','Hg']);
});
