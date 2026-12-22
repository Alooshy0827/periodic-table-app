(() => {
  'use strict';

  const { phaseAt, phaseLabels, shellNames } = PeriodicModel;
  const model = PeriodicModel.create(ELEMENTS, CATEGORIES);
  const root = document.documentElement;
  const get = id => document.getElementById(id);
  const all = selector => [...document.querySelectorAll(selector)];
  const grid = get('periodic-grid');
  const search = get('search-input');
  const slider = get('temp-slider');
  const inspector = get('inspector');
  const detailScroll = document.querySelector('.detail-scroll');
  const tiles = new Map();
  const reduce = matchMedia('(prefers-reduced-motion: reduce)');
  const atom = new AtomView(get('atom'), reduce);
  const state = {
    el: model.byNumber.get(26), pinned: false, tab: 'overview', view: 'category',
    temp: 298, category: null, phase: null, results: ELEMENTS, shell: null
  };
  const metricRanges = { mass: [1, 294], electronegativity: [.7, 3.98] };
  let hoverTimer, categoryTimer, copyTimer;
  let previewCategory = null;
  let copyStatus = '';
  let queuedTemperature = 0;
  const icon = id => `<svg aria-hidden="true"><use href="#i-${id}"/></svg>`;
  const phaseMark = '<i class="mark" aria-hidden="true"></i>';
  const unit = text => `<span class="unit">${text}</span>`;
  const phaseName = el => phaseLabels[phaseAt(el, state.temp)];
  const familyName = el => el.group ? `第 ${el.group} 族` : CATEGORIES[el.category].nameZh;
  const catName = el => CATEGORIES[el.category].nameZh;
  const tileLabel = el => `${el.number} 号，${el.nameZh} ${el.symbol}，${el.nameEn}，${catName(el)}，${phaseName(el)}，相对原子质量 ${el.mass}`;
  const announced = text => { get('announcement').textContent = text; };

  function buildTable() {
    const frag = document.createDocumentFragment();
    function add(tag, cls, row, col, content) {
      const node = document.createElement(tag);
      node.className = cls;
      if (tag === 'button') node.type = 'button';
      node.style.gridRow = row;
      if (col) node.style.gridColumn = col;
      node.innerHTML = content;
      frag.append(node);
      return node;
    }

    // Keep the group labels along the contour of the table, close to each column.
    for (const {num} of GROUP_LABELS) {
      const row = num === 1 || num === 18 ? 1 : num >= 3 && num <= 12 ? 4 : 2;
      add('div', 'axis group', row, num + 1, String(num)).dataset.group = num;
    }
    for (let p = 1; p <= 7; p++) {
      add('div', 'axis period', p + 1, 1, String(p)).dataset.period = p;
    }
    for (const [cat, row, name, range] of [['lanthanide',7,'镧系','57–71'], ['actinide',8,'锕系','89–103']]) {
      const small = add('button', `placeholder cat-${cat}`, row, 4, `<b>${range}</b>${name}`);
      const series = add('button', `series cat-${cat}`, row + 3, null, `${name}元素<span class="path"></span>`);
      for (const node of [small, series]) {
        node.dataset.cat = cat;
        node.setAttribute('aria-label', `筛选${name}元素 ${range}`);
      }
    }
    for (const el of ELEMENTS) {
      const node = add('button', `el-tile cat-${el.category}`, el.row + 1, el.col + 1,
        `<span class="el-top">${el.number}${phaseMark}</span>
         <span class="el-symbol">${el.symbol}</span>
         <span class="el-name">${el.nameZh}</span>`);
      node.dataset.number = el.number;
      node.style.setProperty('--delay', `${(el.col * 5 + el.row * 4)}ms`);
      node.tabIndex = -1;
      node.setAttribute('aria-pressed', 'false');
      node.setAttribute('aria-controls', 'inspector');
      tiles.set(el.number, node);
      node.addEventListener('pointerenter', event => preview(event, el));
      node.addEventListener('pointerleave', cancelHover);
      node.addEventListener('pointermove', event => {
        if (reduce.matches || event.pointerType === 'touch') return;
        node.style.setProperty('--x', `${event.offsetX}px`);
        node.style.setProperty('--y', `${event.offsetY}px`);
      });
      node.addEventListener('pointerdown', cancelHover);
      node.addEventListener('focus', () => {
        if (node.matches(':focus-visible') && !state.pinned && state.results.includes(el)) select(el, false);
      });
      node.addEventListener('click', () => {
        if (!state.results.includes(el)) clearFilters();
        select(el, state.el === el ? !state.pinned : true, true);
      });
    }
    grid.append(frag);
    function finishEffect(event) {
      if (event.animationName === 'phase-flash') event.target.classList.remove('phase-change');
      if (event.animationName === 'spectrum') event.target.classList.remove('spectrum');
    }
    grid.addEventListener('animationend', finishEffect);
    grid.addEventListener('animationcancel', finishEffect);
    grid.addEventListener('click', event => {
      if (state.pinned && (event.target === grid || event.target.classList.contains('axis'))) select(state.el, false);
    });

    get('categories').innerHTML = Object.values(CATEGORIES).map(c => `
      <button class="cat-${c.id}" type="button" data-cat="${c.id}" aria-label="筛选${c.nameZh}">
        <i class="swatch" aria-hidden="true"></i>${c.nameZh.replace('系元素', '系')}
      </button>`).join('');
    for (const button of all('[data-cat]')) {
      const category = button.dataset.cat;
      button.addEventListener('pointerenter', e => {
        if (e.pointerType === 'touch' || e.buttons) return;
        clearTimeout(categoryTimer);
        categoryTimer = setTimeout(() => {
          previewCategory = category;
          refreshHighlight();
        }, 95);
      });
      button.addEventListener('pointerleave', cancelCategoryPreview);
      button.addEventListener('click', () => {
        cancelCategoryPreview();
        state.category = state.category === category ? null : category;
        filter();
      });
    }
    get('phases').innerHTML = Object.entries(phaseLabels).map(([id,label]) => `
      <button type="button" data-phase="${id}" aria-label="筛选${label}">${phaseMark}${label}<span class="phase-count"></span></button>`).join('');
    for (const button of all('.phase-key button')) {
      button.addEventListener('click', () => {
        state.phase = button.dataset.phase === state.phase ? null : button.dataset.phase;
        filter();
      });
    }
  }

  function cancelHover() { clearTimeout(hoverTimer); }

  function preview(event, el) {
    cancelHover();
    if (state.pinned || event.pointerType === 'touch' || event.buttons || state.el === el) return;
    // Skip cells crossed en route to the inspector. Never hide the last preview.
    hoverTimer = setTimeout(() => {
      if (!state.pinned && state.results.includes(el)) select(el, false);
    }, 56);
  }

  function cancelCategoryPreview() {
    clearTimeout(categoryTimer);
    if (previewCategory) {
      previewCategory = null;
      refreshHighlight();
    }
  }

  function select(el, pinned, deliberate = false) {
    cancelHover();
    const changed = state.el !== el;
    if (changed) {
      const last = tiles.get(state.el.number);
      last.classList.remove('current', 'pinned');
      last.tabIndex = -1;
      last.removeAttribute('aria-current');
      last.setAttribute('aria-pressed','false');
      state.el = el;
      state.shell = null;
      resetCopy();
    }
    state.pinned = pinned;
    const tile = tiles.get(el.number);
    tile.classList.add('current');
    tile.classList.toggle('pinned', pinned);
    tile.setAttribute('aria-current', 'true');
    tile.setAttribute('aria-pressed', String(pinned));
    tile.tabIndex = 0;
    const pin = get('pin');
    pin.setAttribute('aria-pressed', String(pinned));
    pin.setAttribute('aria-label', pinned ? '取消固定，恢复悬停预览' : '固定当前元素');
    pin.querySelector('span').textContent = pinned ? '已固定' : '固定';

    if (changed || !get('symbol').textContent) {
      for (const group of all('.axis.group')) group.classList.toggle('marked', Number(group.dataset.group) === el.group);
      for (const period of all('.axis.period')) period.classList.toggle('marked', Number(period.dataset.period) === el.period);
      get('hero').className = `hero cat-${el.category}`;
      get('symbol').textContent = el.symbol;
      get('zh').textContent = el.nameZh;
      get('en').textContent = el.nameEn;
      get('pinyin').textContent = el.pinyin;
      get('number').textContent = el.number;
      get('category').textContent = catName(el);
      get('mass').textContent = el.mass;
      get('detail-title').innerHTML = `${el.nameZh}<span>${el.symbol}</span>`;
      inspector.setAttribute('aria-label', `${el.nameZh} ${el.symbol} 的详细信息`);
      get('atom').setAttribute('aria-label', `${el.nameZh}，各电子层 ${el.shells.join('、')}。拖动旋转立体示意图`);
      updateAccent();
      updatePhase();
      if (state.view === 'phase') renderScale();
      renderTab();
    }
    if (deliberate) {
      announced(`${el.nameZh} ${el.symbol}，${pinned ? '已固定' : '已取消固定'}`);
      if (!reduce.matches) {
        tile.querySelector('.el-symbol').animate(
          [{ transform: 'scale(.91)' }, { transform: 'scale(1.04)', offset: .56 }, { transform: 'none' }],
          { duration: 290, easing: 'cubic-bezier(.2,.65,.24,1)' }
        );
        if (pinned) {
          atom.pulse();
          for (const other of model.family(el)) {
            if (el !== other) tiles.get(other.number).classList.add('spectrum');
          }
        }
      }
    }
    if (search.value) updateQueryUI();
    updateContext();
  }

  function updateAccent() {
    const accent = getComputedStyle(get('hero')).getPropertyValue('--cat').trim();
    root.style.setProperty('--accent', accent);
    atom.setElement(state.el, accent, root.dataset.theme === 'light');
  }

  function updatePhase() {
    const phase = phaseAt(state.el, state.temp);
    const label = get('phase');
    label.dataset.phase = phase;
    label.innerHTML = phaseMark + phaseLabels[phase];
    label.setAttribute('aria-label', `${state.temp} K 下物态${phaseLabels[phase]}`);
    if (state.view === 'phase') updatePhaseScale();
  }

  function updateContext() {
    const node = get('context');
    if (copyStatus) {
      node.textContent = copyStatus;
    } else if (state.pinned) {
      node.innerHTML = `<b>已固定 ${state.el.nameZh}</b><span>·</span><kbd>Esc</kbd> 取消固定`;
    } else if (state.tab === 'shells') {
      node.textContent = '选择电子层，查看对应的电子';
    } else if (state.tab === 'related') {
      node.textContent = '点击元素跳转并固定';
    } else {
      node.innerHTML = '<span>悬停预览</span><span>·</span><span>点击固定</span><span>·</span><span>方向键切换</span>';
    }
  }

  // Only the chosen panel is populated. Temperature updates never recreate it.
  function renderTab() {
    if (state.tab === 'overview') renderOverview(state.el);
    if (state.tab === 'shells') renderShells(state.el);
    if (state.tab === 'related') renderRelated(state.el);
    detailScroll.scrollTop = 0;
  }

  function formatTemp(k) {
    if (k == null) return '—';
    const c = (k - 273.15).toFixed(k < 100 ? 1 : 0);
    return `${c} ${unit('°C')} <small class="kelvin">${k} K</small>`;
  }

  function renderOverview(el) {
    get('detail-mass').textContent = el.mass;
    get('neg').textContent = el.electronegativity?.toFixed(2) ?? '—';
    get('melt').innerHTML = formatTemp(el.meltK);
    get('boil').innerHTML = formatTemp(el.boilK);
    get('density').innerHTML = el.density == null ? '—' : `${el.density} ${unit(el.densityUnit)}`;
    get('position').textContent = `第 ${el.period} 周期 · ${familyName(el)}`;
    get('discovery').textContent = el.year;
    get('config').textContent = el.config;
    get('shell-sequence').innerHTML = el.shells.map(count => `<b>${count}</b>`).join('<i></i>');
    get('summary').textContent = el.summary;
  }

  function renderShells(el) {
    const rings = el.shells.map((count,i) => {
      const r = 25 + (i + 1) * (86 / el.shells.length);
      const dots = Array.from({length: count}, (_, j) => {
        const angle = (j / count) * 2 * Math.PI - Math.PI / 2 + i * .13;
        return `<circle cx="${(r * Math.cos(angle)).toFixed(2)}" cy="${(r * Math.sin(angle)).toFixed(2)}" r="3.3"/>`;
      }).join('');
      return `<g data-ring="${i}"><circle class="orbit" r="${r}"/>${dots}</g>`;
    }).join('');
    const max = Math.max(...el.shells);
    const rows = el.shells.map((count, i) => `
      <button class="shell-row" type="button" data-shell="${i}" aria-label="${shellNames[i]} 层，${count} 个电子" aria-pressed="false">
        <span>${shellNames[i]} 层</span>
        <span class="track"><i style="width:${count / max * 100}%"></i></span>
        <b>${count}</b>
      </button>`).join('');
    get('shells').innerHTML = `
      <svg class="diagram" role="img" viewBox="-118 -118 236 236" aria-label="${el.nameZh}的电子层分布，${el.shells.join('、')}">
        ${rings}<circle class="center" r="18"/><text y="4">${el.symbol}</text>
      </svg>
      <span class="configuration">${el.config}</span>
      <div class="shell-stats"><span>共 <b>${el.shells.length}</b> 层</span><span>电子总数 <b>${el.number}</b></span><span>最外层 <b>${el.shells.at(-1)}</b></span></div>
      <div class="shell-rows">${rows}</div>`;
    for (const row of all('.shell-row')) {
      const i = Number(row.dataset.shell);
      row.addEventListener('pointerenter', event => { if (event.pointerType !== 'touch') showShell(i); });
      row.addEventListener('pointerleave', () => showShell(state.shell));
      row.addEventListener('click', () => {
        state.shell = state.shell === i ? null : i;
        for (const button of all('.shell-row')) button.setAttribute('aria-pressed', String(Number(button.dataset.shell) === state.shell));
        showShell(state.shell);
      });
    }
  }

  function showShell(index) {
    get('shells').querySelector('.diagram').classList.toggle('focused', index != null);
    for (const ring of all('[data-ring]')) ring.classList.toggle('lit', Number(ring.dataset.ring) === index);
    atom.highlight(index);
  }

  function renderRelated(el) {
    const family = model.family(el);
    const nearby = ELEMENTS.filter(other => Math.abs(other.number - el.number) <= 1);
    const common = other => `type="button" data-jump="${other.number}" aria-current="${other === el}"`;
    const cas = el.group ? ` · ${GROUP_LABELS[el.group - 1].cas}` : '';
    get('related').innerHTML = `
      <h3>相邻原子序数</h3>
      <div class="neighbors">${nearby.map(other =>
        `<button ${common(other)} class="cat-${other.category}"><strong>${other.symbol}</strong>${other.number} · ${other.nameZh}</button>`
      ).join('')}</div>
      <h3>${familyName(el)}${cas}</h3>
      <div class="family">
        <div class="family-row labels"><span>序数</span><span>符号</span><span>名称</span><span>相对质量</span></div>
        ${family.map(other => `
          <button ${common(other)} class="family-row cat-${other.category}">
            <span>${other.number}</span><strong>${other.symbol}</strong><span>${other.nameZh}</span><span>${other.mass}</span>
          </button>`).join('')}
      </div>`;
  }

  function chooseTab(tab, focus = false) {
    if (state.tab === tab) return;
    state.tab = tab;
    state.shell = null;
    atom.highlight(null);
    const tabs = all('[role="tab"]');
    for (const [i,button] of tabs.entries()) {
      const selected = button.dataset.tab === tab;
      button.setAttribute('aria-selected', String(selected));
      button.tabIndex = selected ? 0 : -1;
      get(button.dataset.tab).hidden = !selected;
      if (selected) {
        button.parentElement.style.setProperty('--active', i);
        if (focus) button.focus({preventScroll:true});
      }
    }
    renderTab();
    if (!reduce.matches) get(tab).animate([{opacity:.58}, {opacity:1}], {duration:180});
    updateContext();
  }

  function updateQueryUI() {
    const active = Boolean(search.value);
    get('search-key').hidden = active;
    get('clear-search').hidden = !active;
    get('match-count').hidden = !active;
    const total = state.results.length;
    const index = state.results.indexOf(state.el);
    get('match-count').textContent = total ? (index >= 0 && total > 1 ? `${index + 1}/${total}` : `${total} 项`) : '无匹配';
  }

  function refreshHighlight() {
    const visible = previewCategory ?
      model.search(search.value).filter(el => el.category === previewCategory && (!state.phase || phaseAt(el, state.temp) === state.phase)) :
      state.results;
    const matches = new Set(visible);
    for (const el of ELEMENTS) tiles.get(el.number).classList.toggle('dim', !matches.has(el));
    for (const btn of all('[data-cat]')) {
      btn.setAttribute('aria-pressed', String(btn.dataset.cat === state.category));
      if (btn.classList.contains('placeholder')) btn.classList.toggle('dim', !visible.some(el => el.category === btn.dataset.cat));
    }
    for (const btn of all('.phase-key button')) btn.setAttribute('aria-pressed', String(btn.dataset.phase === state.phase));
    const filtered = Boolean(search.value.trim() || state.category || state.phase);
    const message = get('filter-message');
    message.hidden = !filtered && !previewCategory;
    get('clear-filters').hidden = !filtered;
    const category = CATEGORIES[previewCategory || state.category];
    const tags = [category?.nameZh, phaseLabels[state.phase]].filter(Boolean);
    if (!visible.length) tags.push('没有匹配的元素');
    else {
      tags.push(`${visible.length} 种元素`);
      if (previewCategory) tags.push(category.desc);
    }
    get('filter-status').textContent = tags.join('  ·  ');
    updateQueryUI();
  }

  function filter(preferFirst = false) {
    cancelHover();
    state.results = model.search(search.value).filter(el =>
      (!state.category || el.category === state.category) &&
      (!state.phase || phaseAt(el, state.temp) === state.phase)
    );
    if (state.results.length && !state.pinned && (preferFirst || !state.results.includes(state.el))) {
      select(state.results[0], false);
    }
    refreshHighlight();
  }

  function clearFilters() {
    search.value = '';
    state.phase = state.category = null;
    cancelCategoryPreview();
    filter();
  }

  function updateTemperature() {
    queuedTemperature = 0;
    const temp = Number(slider.value);
    state.temp = temp;
    get('temp-k').textContent = `${temp} K`;
    get('temp-c').textContent = `${Math.round(temp - 273.15)} °C`;
    slider.setAttribute('aria-valuetext', `${temp} 开尔文，约 ${Math.round(temp - 273.15)} 摄氏度`);
    const counts = { solid: 0, liquid: 0, gas: 0, unknown: 0 };
    for (const el of ELEMENTS) {
      const tile = tiles.get(el.number);
      const phase = phaseAt(el, temp);
      counts[phase]++;
      if (tile.dataset.phase === phase) continue;
      if (tile.dataset.phase && !reduce.matches) tile.classList.add('phase-change');
      tile.dataset.phase = phase;
      tile.firstElementChild.dataset.phase = phase;
      tile.setAttribute('aria-label', tileLabel(el));
    }
    for (const [phase, count] of Object.entries(counts)) {
      const button = document.querySelector(`.phase-key [data-phase="${phase}"]`);
      button.querySelector('.phase-count').textContent = count;
      button.setAttribute('aria-label', `筛选${phaseLabels[phase]}，${count} 种元素`);
    }
    if (state.phase) filter();
    updatePhase();
  }

  function setTemperature(k) {
    cancelAnimationFrame(queuedTemperature);
    slider.value = k;
    updateTemperature();
  }

  function metricColor(ratio) {
    const light = root.dataset.theme === 'light';
    const [first, last] = state.view === 'mass' ?
      (light ? ['#036f78','#892aa5'] : ['#60edda','#e19cff']) :
      (light ? ['#0058be','#bd3905'] : ['#70bcff','#ff9354']);
    return `color-mix(in oklab, ${first}, ${last} ${100 * ratio}%)`;
  }

  function updatePhaseScale() {
    const key = get('phase-key');
    if (!key) return;
    const phase = phaseAt(state.el, state.temp);
    key.dataset.phase = phase;
    key.innerHTML = phaseMark + state.el.nameZh + ' · ' + phaseLabels[phase];
    get('scale').style.setProperty('--now', `${state.temp/60}%`);
  }

  function renderPhaseScale(scale) {
    const {meltK, boilK, phase} = state.el;
    const known = phase !== 'unknown' && meltK != null && boilK != null && boilK >= meltK;
    if (!known) {
      scale.innerHTML = '<b id="phase-key"></b><span>没有完整的物态区间数据</span>';
    } else {
      // The slider uses whole kelvins. Choose the first step at or above a boundary.
      const step = (label, k) => `<button type="button" data-temperature="${Math.ceil(k)}" ${k > 6000 ? 'disabled' : ''}>${label} <strong>${k} K</strong></button>`;
      scale.innerHTML = `
        <b id="phase-key"></b>
        <span class="phase-band" aria-hidden="true" style="--melt:${meltK/60}%;--boil:${boilK/60}%"></span>
        ${step('熔点',meltK)}${step('沸点',boilK)}`;
    }
    updatePhaseScale();
  }

  function renderScale() {
    const view = state.view;
    get('categories').hidden = view !== 'category';
    const scale = get('scale');
    scale.hidden = view === 'category';
    if (view === 'phase') {
      renderPhaseScale(scale);
    } else if (metricRanges[view]) {
      const [min,max] = metricRanges[view];
      const label = view === 'mass' ? '相对原子质量' : '电负性 · Pauling';
      scale.innerHTML = `<b>${label}</b><span>${min}</span><i style="background:linear-gradient(90deg,${metricColor(0)},${metricColor(1)})"></i><span>${max}</span>`;
      if (view !== 'mass') scale.append(' — 未知');
    }
  }

  function setView(view) {
    const animate = view !== state.view && !reduce.matches;
    state.view = view;
    root.dataset.view = view;
    for (const [i,btn] of all('.views button').entries()) {
      btn.setAttribute('aria-pressed', String(btn.dataset.view === view));
      if (btn.dataset.view === view) btn.parentElement.style.setProperty('--active', i);
    }
    const range = metricRanges[view];
    for (const el of ELEMENTS) {
      const tile = tiles.get(el.number);
      if (animate) tile.classList.add('spectrum');
      const bottom = tile.lastElementChild;
      bottom.classList.toggle('numeric', Boolean(range));
      if (range) {
        const value = view === 'mass' ? Number(el.mass.replace(/[()]/g, '')) : el.electronegativity;
        const ratio = Math.max(0, Math.min(1, (value - range[0]) / (range[1] - range[0])));
        tile.style.setProperty('--metric', value == null ? 'var(--unknown)' : metricColor(ratio));
        bottom.textContent = view === 'mass' ? el.mass : value?.toFixed(2) ?? '—';
      } else bottom.textContent = el.nameZh;
    }
    renderScale();
    refreshHighlight();
  }

  function updateTheme() {
    const dark = root.dataset.theme === 'dark';
    get('theme-icon').setAttribute('href', dark ? '#i-sun' : '#i-moon');
    get('theme-toggle').setAttribute('aria-label', dark ? '切换浅色模式' : '切换深色模式');
    if (get('symbol').textContent) updateAccent();
    if (metricRanges[state.view]) setView(state.view);
  }

  function toggleTheme() {
    root.dataset.theme = root.dataset.theme === 'dark' ? 'light' : 'dark';
    try { localStorage.setItem('pt-theme', root.dataset.theme); } catch { /* Private browsing */ }
    updateTheme();
  }

  function resetCopy() {
    clearTimeout(copyTimer);
    copyStatus = '';
    get('copy').innerHTML = icon('copy');
    get('copy').classList.remove('done');
  }

  async function copySummary() {
    const el = state.el;
    const text = `${el.number}. ${el.nameZh}（${el.pinyin}）${el.nameEn} [${el.symbol}]\n${catName(el)} · 第 ${el.period} 周期 · ${familyName(el)} · ${state.temp} K ${phaseName(el)}\n相对原子质量 ${el.mass} · 电子排布 ${el.config}\n${el.summary}`;
    let ok = false;
    try {
      await navigator.clipboard.writeText(text);
      ok = true;
    } catch {
      const field = document.createElement('textarea');
      const previous = document.activeElement;
      field.className = 'sr';
      field.value = text;
      document.body.appendChild(field);
      field.select();
      try { ok = document.execCommand('copy'); } catch { /* Show failure below. */ }
      field.remove();
      previous?.focus({preventScroll:true});
    }
    if (state.el !== el) return;
    resetCopy();
    copyStatus = ok ? `已复制${el.nameZh}的摘要` : '无法复制，请检查剪贴板权限';
    get('copy').innerHTML = icon(ok ? 'check' : 'copy');
    get('copy').classList.toggle('done', ok);
    announced(copyStatus);
    updateContext();
    copyTimer = setTimeout(() => { resetCopy(); updateContext(); }, 1800);
  }

  function navigate(el, pin, focusTile = false) {
    if (!el) return;
    select(el, pin, pin);
    const button = tiles.get(el.number);
    if (focusTile) button.focus({ preventScroll: true });
    const scroll = document.querySelector('.table-scroll');
    if (scroll.scrollWidth > scroll.clientWidth) {
      const rect = button.getBoundingClientRect();
      const viewport = scroll.getBoundingClientRect();
      if (rect.left < viewport.left || rect.right > viewport.right) {
        scroll.scrollBy({left: rect.left - viewport.left - viewport.width / 2 + rect.width / 2, behavior:reduce.matches ? 'auto' : 'smooth'});
      }
    }
    updateQueryUI();
  }

  function focusSearch() { cancelHover(); search.focus(); search.select(); }
  function resetAll() {
    clearFilters();
    setTemperature(298);
    setView('category');
    chooseTab('overview');
    select(state.el, false);
  }

  function shortcuts(event) {
    if (event.isComposing || event.defaultPrevented || event.altKey) return;
    const key = event.key;
    const cmd = event.ctrlKey || event.metaKey;
    if ((cmd && key.toLowerCase() === 'f') || (key === '/' && event.target !== search)) {
      event.preventDefault();
      focusSearch();
      return;
    }
    if (cmd) {
      if (!window.desktopAPI && event.shiftKey && ['T','R'].includes(key.toUpperCase())) {
        event.preventDefault();
        if (key.toUpperCase() === 'T') toggleTheme(); else resetAll();
      }
      return;
    }
    if (key === 'Escape') {
      if (event.target === search) {
        search.value = '';
        filter();
        search.blur();
      } else if (state.pinned) select(state.el, false, true);
      else if (search.value || state.category || state.phase) clearFilters();
      else chooseTab('overview', true);
      return;
    }
    if (event.target === search) {
      const list = state.results;
      if (!list.length || !search.value.trim()) return;
      const index = list.indexOf(state.el);
      if (key === 'ArrowUp' || key === 'ArrowDown') {
        event.preventDefault();
        const next = key === 'ArrowUp' ? (index <= 0 ? list.length - 1 : index - 1) : (index + 1) % list.length;
        navigate(list[next], false);
        announced(`${next + 1} / ${list.length}，${list[next].nameZh}`);
      } else if (key === 'Enter') {
        event.preventDefault();
        navigate(list[Math.max(0,index)], true, true);
      }
      return;
    }
    if (event.code === 'Space' && event.target === document.body) {
      event.preventDefault();
      if (!event.repeat) select(state.el, !state.pinned, true);
      return;
    }
    if (event.target === slider || !['ArrowRight','ArrowLeft','ArrowDown','ArrowUp','Home','End'].includes(key)) return;
    if (event.target.matches('[role="tab"]')) {
      const tabs = all('[role="tab"]');
      const offset = key === 'ArrowRight' ? 1 : key === 'ArrowLeft' ? -1 : 0;
      if (offset || key === 'Home' || key === 'End') {
        event.preventDefault();
        const index = key === 'Home' ? 0 : key === 'End' ? tabs.length - 1 : (tabs.indexOf(event.target) + offset + tabs.length) % tabs.length;
        chooseTab(tabs[index].dataset.tab, true);
      }
      return;
    }
    if (event.target.closest('.detail-scroll, .views, .phase-key, .legend')) return;
    const choices = state.results;
    if (!choices.length) return;
    event.preventDefault();
    const next = key === 'Home' ? choices[0] : key === 'End' ? choices.at(-1) : model.move(state.el, key, choices);
    navigate(next, state.pinned, true);
  }

  function bind() {
    for (const btn of all('.views button')) btn.addEventListener('click', () => setView(btn.dataset.view));
    for (const btn of all('[role="tab"]')) btn.addEventListener('click', () => chooseTab(btn.dataset.tab));
    get('structure-link').addEventListener('click', () => chooseTab('shells', true));
    get('related').addEventListener('click', event => {
      const btn = event.target.closest('[data-jump]');
      if (!btn) return;
      const el = model.byNumber.get(Number(btn.dataset.jump));
      if (!state.results.includes(el)) clearFilters();
      const fromFamily = btn.classList.contains('family-row');
      const scrollTop = detailScroll.scrollTop;
      navigate(el, true);
      if (fromFamily) detailScroll.scrollTop = scrollTop;
      get('related').querySelector(`${fromFamily ? '.family' : '.neighbors'} [aria-current="true"]`)?.focus({preventScroll:true});
    });
    get('pin').addEventListener('click', () => select(state.el, !state.pinned, true));
    get('copy').addEventListener('click', copySummary);
    get('theme-toggle').addEventListener('click', toggleTheme);
    get('clear-filters').addEventListener('click', clearFilters);
    search.addEventListener('input', event => {
      if (!event.isComposing) filter(Boolean(search.value.trim()));
    });
    search.addEventListener('compositionend', () => filter(Boolean(search.value.trim())));
    get('clear-search').addEventListener('click', () => { search.value = ''; filter(); search.focus(); });
    get('temp-reset').addEventListener('click', () => setTemperature(298));
    get('scale').addEventListener('click', event => {
      const btn = event.target.closest('[data-temperature]');
      if (btn && !btn.disabled) setTemperature(Number(btn.dataset.temperature));
    });
    // Coalesce continuous dragging. On a key step or pointer release, immediately
    // commit the final value even when the next animation frame is delayed.
    slider.addEventListener('input', () => {
      if (!queuedTemperature) queuedTemperature = requestAnimationFrame(updateTemperature);
    });
    slider.addEventListener('change', () => {
      if (queuedTemperature || state.temp !== Number(slider.value)) setTemperature(slider.value);
    });
    document.addEventListener('keydown', shortcuts);
    window.addEventListener('blur', () => { cancelHover(); cancelCategoryPreview(); });
    for (const [id, hint] of [['atom','拖动旋转原子，双击复位'], ['copy','复制元素摘要'], ['temp-reset','恢复常温 298 K']]) {
      get(id).addEventListener('pointerenter', () => { if (!copyStatus) get('context').textContent = hint; });
      get(id).addEventListener('pointerleave', updateContext);
    }
    get('motion').addEventListener('click', () => atom.toggle());
    atom.onMotionChange = playing => {
      get('motion').innerHTML = icon(playing ? 'pause' : 'play');
      get('motion').setAttribute('aria-label', playing ? '暂停原子动画' : '播放原子动画');
    };
    atom.onMotionChange(atom.playing);
    const compact = matchMedia('(max-width: 655px)');
    const setPlaceholder = () => { search.placeholder = compact.matches ? '搜索元素' : '搜索名称、符号、拼音或序数'; };
    compact.addEventListener('change', setPlaceholder);
    setPlaceholder();
    if (window.desktopAPI?.platform === 'darwin') get('search-key').textContent = '⌘ F';
    window.desktopAPI?.onAction(action => {
      if (action === 'focus-search') focusSearch();
      else if (action === 'toggle-theme') toggleTheme();
      else if (action === 'reset-all') resetAll();
    });
  }

  buildTable();
  bind();
  updateTheme();
  setTemperature(298);
  select(state.el, false);
  setView('category');
})();
