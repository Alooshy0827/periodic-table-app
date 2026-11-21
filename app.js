(function () {
  'use strict';

  const SHELL_NAMES = ['K', 'L', 'M', 'N', 'O', 'P', 'Q'];
  const SHELL_MAX = [2, 8, 18, 32, 32, 18, 8];
  const PHASE_LABEL_ZH = {
    solid: '固态',
    liquid: '液态',
    gas: '气态',
    unknown: '未知态'
  };

  // State
  const state = {
    tempK: 298,
    searchQuery: '',
    lockedCategory: null,
    hoverCategory: null,
    activeNumber: null,
    pinnedNumber: null,
    activeTab: 'overview',
    theme: 'light'
  };

  // Lookup maps
  const elementByNumber = new Map(ELEMENTS.map(el => [el.number, el]));
  const tileByNumber = new Map();

  // DOM refs
  const gridEl = document.getElementById('periodic-grid');
  const tableScrollEl = document.querySelector('.table-scroll');
  const popoverEl = document.getElementById('element-popover');
  const popoverInnerEl = document.getElementById('popover-inner');
  const popoverArrowEl = document.getElementById('popover-arrow');
  const searchInput = document.getElementById('search-input');
  const searchKbd = document.getElementById('search-kbd');
  const btnClearSearch = document.getElementById('btn-clear-search');
  const tempSlider = document.getElementById('temp-slider');
  const tempKEl = document.getElementById('temp-k');
  const tempCEl = document.getElementById('temp-c');
  const tempResetBtn = document.getElementById('temp-reset');
  const themeToggleBtn = document.getElementById('theme-toggle');

  let hideTimer = null;
  let switchTimer = null;
  let saddleStatusEl = null;
  let btnResetFilterEl = null;
  const legendChipMap = new Map();

  // =========================================================================
  // Helpers
  // =========================================================================

  function stripTone(str) {
    return (str || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  }

  function formatTempK(k) {
    if (k == null) return '—';
    const c = (k - 273.15).toFixed(k < 100 ? 1 : 0);
    return `${c} °C <span class="metric-sub">(${k} K)</span>`;
  }

  function getPhaseAtTemp(el, tempK) {
    if (tempK === 298 && el.phase) return el.phase;
    if (el.boilK != null && tempK >= el.boilK) return 'gas';
    if (el.meltK != null && tempK >= el.meltK) return 'liquid';
    if (el.meltK != null && tempK < el.meltK) return 'solid';
    if (el.boilK != null && tempK < el.boilK) return 'solid';
    return 'unknown';
  }

  function getGroupText(el) {
    if (el.category === 'lanthanide') return '镧系 (第3族副系)';
    if (el.category === 'actinide') return '锕系 (第3族副系)';
    const g = GROUP_LABELS[el.group - 1];
    return g ? `第 ${g.num} 族 (${g.cas})` : '—';
  }

  function escapeHtml(str) {
    return String(str)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  // =========================================================================
  // Build Periodic Table Grid
  // =========================================================================

  function buildGrid() {
    const frag = document.createDocumentFragment();

    // 1. Group Headers (row 1, cols 2..19)
    GROUP_LABELS.forEach((g, idx) => {
      const div = document.createElement('div');
      div.className = 'group-label';
      div.style.gridColumn = String(idx + 2);
      div.style.gridRow = '1';
      div.innerHTML = `<span class="g-num">${g.num}</span><span class="g-cas">${g.cas}</span>`;
      frag.appendChild(div);
    });

    // 2. Period Labels (rows 2..8, col 1)
    for (let p = 1; p <= 7; p++) {
      const div = document.createElement('div');
      div.className = 'period-label';
      div.style.gridColumn = '1';
      div.style.gridRow = String(p + 1);
      div.textContent = String(p);
      frag.appendChild(div);
    }

    // 3. Saddle Panel (Category Legend & Status)
    const saddle = document.createElement('section');
    saddle.className = 'saddle-panel';
    saddle.setAttribute('aria-label', '元素分类筛选图例');

    const legendButtonsHtml = Object.values(CATEGORIES).map(cat => `
      <button type="button" class="legend-chip cat-${cat.id}" data-cat="${cat.id}" title="${escapeHtml(cat.desc)}">
        <i class="swatch" aria-hidden="true"></i>
        <span>${cat.nameZh}</span>
      </button>
    `).join('');

    saddle.innerHTML = `
      <div class="saddle-head">
        <div class="saddle-title">
          <span>元素分类筛选</span>
          <span class="saddle-status" id="saddle-status">共 118 种元素 · 悬停图例高亮分类</span>
        </div>
        <button type="button" class="btn-reset-filter" id="btn-reset-filter" hidden>清除筛选</button>
      </div>
      <div class="legend-grid">${legendButtonsHtml}</div>
      <div class="saddle-tip">
        <span class="tip-pill"><i class="pulse-dot" aria-hidden="true"></i>光标移至任意元素，自动在其旁展开二级详情菜单</span>
        <span>支持点击固定 · 切换电子层与同族视图</span>
      </div>
    `;
    frag.appendChild(saddle);

    // 4. Placeholder Tiles for 57-71 & 89-103 (row 7 col 4, row 8 col 4 in grid coords)
    const phLan = document.createElement('button');
    phLan.type = 'button';
    phLan.className = 'el-placeholder cat-lanthanide';
    phLan.style.gridColumn = '4';
    phLan.style.gridRow = '7';
    phLan.dataset.series = 'lanthanide';
    phLan.innerHTML = `<span class="ph-range">57–71</span><span class="ph-label">镧系</span>`;
    phLan.addEventListener('mouseenter', () => setHoverCategory('lanthanide'));
    phLan.addEventListener('mouseleave', () => setHoverCategory(null));
    phLan.addEventListener('click', () => toggleLockedCategory('lanthanide'));
    frag.appendChild(phLan);

    const phAct = document.createElement('button');
    phAct.type = 'button';
    phAct.className = 'el-placeholder cat-actinide';
    phAct.style.gridColumn = '4';
    phAct.style.gridRow = '8';
    phAct.dataset.series = 'actinide';
    phAct.innerHTML = `<span class="ph-range">89–103</span><span class="ph-label">锕系</span>`;
    phAct.addEventListener('mouseenter', () => setHoverCategory('actinide'));
    phAct.addEventListener('mouseleave', () => setHoverCategory(null));
    phAct.addEventListener('click', () => toggleLockedCategory('actinide'));
    frag.appendChild(phAct);

    // 5. Series Labels beside f-block rows (grid rows 10 and 11)
    const lanLabel = document.createElement('div');
    lanLabel.className = 'series-label';
    lanLabel.style.gridRow = '10';
    lanLabel.innerHTML = `<span>镧系元素</span><span class="series-range">57–71</span>`;
    lanLabel.addEventListener('mouseenter', () => setHoverCategory('lanthanide'));
    lanLabel.addEventListener('mouseleave', () => setHoverCategory(null));
    lanLabel.addEventListener('click', () => toggleLockedCategory('lanthanide'));
    frag.appendChild(lanLabel);

    const actLabel = document.createElement('div');
    actLabel.className = 'series-label';
    actLabel.style.gridRow = '11';
    actLabel.innerHTML = `<span>锕系元素</span><span class="series-range">89–103</span>`;
    actLabel.addEventListener('mouseenter', () => setHoverCategory('actinide'));
    actLabel.addEventListener('mouseleave', () => setHoverCategory(null));
    actLabel.addEventListener('click', () => toggleLockedCategory('actinide'));
    frag.appendChild(actLabel);

    // 6. All 118 Element Tiles
    ELEMENTS.forEach(el => {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = `el-tile cat-${el.category}`;
      btn.dataset.number = String(el.number);
      btn.dataset.category = el.category;
      btn.style.gridColumn = String(el.col + 1);
      btn.style.gridRow = String(el.row + 1);
      btn.setAttribute('aria-label', `${el.number}号元素 ${el.nameZh} ${el.nameEn} (${el.symbol})`);

      const phase = getPhaseAtTemp(el, state.tempK);
      btn.innerHTML = `
        <div class="el-top">
          <span class="el-num">${el.number}</span>
          <i class="el-phase-dot" data-phase="${phase}" title="${PHASE_LABEL_ZH[phase]}"></i>
        </div>
        <div class="el-symbol">${el.symbol}</div>
        <div class="el-bottom">
          <span class="el-name-zh">${el.nameZh}</span>
          <span class="el-mass">${el.mass}</span>
        </div>
      `;

      // Hover opens secondary popover right beside this tile
      btn.addEventListener('mouseenter', () => handleTileEnter(el, btn));
      btn.addEventListener('mouseleave', () => handleTileLeave());
      btn.addEventListener('focus', () => {
        if (!state.pinnedNumber) {
          openPopover(el, btn);
        }
      });
      btn.addEventListener('click', (e) => {
        e.stopPropagation();
        handleTileClick(el, btn);
      });

      tileByNumber.set(el.number, btn);
      frag.appendChild(btn);
    });

    gridEl.appendChild(frag);

    // Wire saddle controls
    saddleStatusEl = document.getElementById('saddle-status');
    btnResetFilterEl = document.getElementById('btn-reset-filter');

    saddle.querySelectorAll('.legend-chip').forEach(chip => {
      const catId = chip.dataset.cat;
      legendChipMap.set(catId, chip);
      chip.addEventListener('mouseenter', () => setHoverCategory(catId));
      chip.addEventListener('mouseleave', () => setHoverCategory(null));
      chip.addEventListener('click', () => toggleLockedCategory(catId));
    });

    btnResetFilterEl.addEventListener('click', () => {
      state.lockedCategory = null;
      state.searchQuery = '';
      searchInput.value = '';
      updateSearchUI();
      applyFilters();
    });
  }

  // =========================================================================
  // Bohr Atom SVG Renderer
  // =========================================================================

  function renderBohrSvg(el, isLarge) {
    const shells = el.shells;
    const count = shells.length;
    const cx = 50;
    const cy = 50;
    const minR = count > 5 ? 11 : 14;
    const maxR = 44;
    const step = count > 1 ? (maxR - minR) / (count - 1) : 0;

    let ringsMarkup = '';
    let electronsMarkup = '';

    shells.forEach((eCount, idx) => {
      const r = count === 1 ? 26 : (minR + idx * step);
      ringsMarkup += `<circle class="bohr-ring" cx="${cx}" cy="${cy}" r="${r.toFixed(2)}" />`;

      const dur = (12 + idx * 5.5).toFixed(1);
      const dir = idx % 2 === 0 ? 'normal' : 'reverse';
      const dotR = isLarge ? (count > 5 ? 1.75 : 2.1) : (count > 5 ? 1.55 : 1.9);

      let dots = '';
      for (let i = 0; i < eCount; i++) {
        const angle = (2 * Math.PI * i) / eCount - Math.PI / 2;
        const x = cx + r * Math.cos(angle);
        const y = cy + r * Math.sin(angle);
        dots += `<circle class="bohr-electron" cx="${x.toFixed(2)}" cy="${y.toFixed(2)}" r="${dotR}" />`;
      }

      electronsMarkup += `
        <g class="bohr-orbit-group" style="--spin-dur:${dur}s; animation-direction:${dir};">
          ${dots}
        </g>
      `;
    });

    const nucR = isLarge ? 7.2 : 6.4;
    return `
      <svg class="bohr-svg" viewBox="0 0 100 100" aria-label="${el.nameZh}原子电子层结构示意图">
        ${ringsMarkup}
        ${electronsMarkup}
        <circle class="bohr-nucleus" cx="${cx}" cy="${cy}" r="${nucR}" />
        <text x="${cx}" y="${cy + 2.3}" text-anchor="middle" fill="#fff" font-size="6.4" font-weight="700" font-family="Inter, sans-serif">${el.symbol}</text>
      </svg>
    `;
  }

  // =========================================================================
  // Secondary Popover Rendering & Smart Positioning
  // =========================================================================

  function renderPopoverContent(el) {
    const cat = CATEGORIES[el.category];
    const phase = getPhaseAtTemp(el, state.tempK);
    const isPinned = state.pinnedNumber === el.number;
    const tempSuffix = state.tempK === 298 ? '常温' : `${state.tempK} K `;

    // Update category color class on popover container
    popoverEl.className = `popover cat-${el.category}` + (popoverEl.classList.contains('is-open') ? ' is-open' : '');

    let bodyHtml = '';

    if (state.activeTab === 'overview') {
      const densityStr = el.density != null ? `${el.density} <span class="metric-sub">${el.densityUnit}</span>` : '—';
      const enStr = el.electronegativity != null ? el.electronegativity.toFixed(2) : '—';

      bodyHtml = `
        <div class="overview-top">
          <div class="metrics-grid">
            <div class="metric-box">
              <div class="metric-label">相对原子质量</div>
              <div class="metric-value">${el.mass} <span class="metric-sub">u</span></div>
            </div>
            <div class="metric-box">
              <div class="metric-label">周期 / 族</div>
              <div class="metric-value">第${el.period}周期 · ${el.group ? el.group + '族' : (el.category === 'lanthanide' ? '镧系' : '锕系')}</div>
            </div>
            <div class="metric-box">
              <div class="metric-label">熔点</div>
              <div class="metric-value">${formatTempK(el.meltK)}</div>
            </div>
            <div class="metric-box">
              <div class="metric-label">沸点</div>
              <div class="metric-value">${formatTempK(el.boilK)}</div>
            </div>
          </div>
          <div class="bohr-mini-wrap" title="电子层分布: ${el.shells.join(' · ')}">
            ${renderBohrSvg(el, false)}
          </div>
        </div>

        <div class="metrics-row-3">
          <div class="metric-box">
            <div class="metric-label">电负性 (Pauling)</div>
            <div class="metric-value">${enStr}</div>
          </div>
          <div class="metric-box">
            <div class="metric-label">密度</div>
            <div class="metric-value">${densityStr}</div>
          </div>
          <div class="metric-box">
            <div class="metric-label">发现年份</div>
            <div class="metric-value">${el.year}</div>
          </div>
        </div>

        <div class="config-strip">
          <span class="cfg-label">电子排布</span>
          <code>${escapeHtml(el.config)}</code>
        </div>

        <p class="pop-summary">${escapeHtml(el.summary)}</p>
      `;
    } else if (state.activeTab === 'shells') {
      const barsHtml = el.shells.map((cnt, i) => {
        const cap = SHELL_MAX[i] || 32;
        const pct = Math.min(100, Math.round((cnt / cap) * 100));
        return `
          <div class="shell-row">
            <span class="shell-name">${SHELL_NAMES[i]}层</span>
            <div class="shell-track"><div class="shell-fill" style="width:${pct}%"></div></div>
            <span class="shell-count">${cnt}/${cap}</span>
          </div>
        `;
      }).join('');

      bodyHtml = `
        <div class="shells-layout">
          <div class="bohr-large-wrap">
            ${renderBohrSvg(el, true)}
          </div>
          <div class="shells-bars">
            ${barsHtml}
          </div>
        </div>
        <div class="config-strip" style="margin-top:10px; margin-bottom:0;">
          <span class="cfg-label">核外电子排布式</span>
          <code>${escapeHtml(el.config)}</code>
        </div>
        <div class="shells-note">
          <span>电子层数：<strong>${el.shells.length} 层</strong></span>
          <span>最外层电子：<strong>${el.shells[el.shells.length - 1]} e⁻</strong></span>
          <span>总电子数：<strong>${el.number}</strong></span>
        </div>
      `;
    } else {
      // Tab 3: Related & Same Group
      const neighbors = [];
      if (elementByNumber.has(el.number - 1)) neighbors.push(elementByNumber.get(el.number - 1));
      neighbors.push(el);
      if (elementByNumber.has(el.number + 1)) neighbors.push(elementByNumber.get(el.number + 1));

      const sameGroup = el.group != null
        ? ELEMENTS.filter(item => item.group === el.group)
        : ELEMENTS.filter(item => item.category === el.category);

      const makeChip = (item) => `
        <button type="button" class="rel-chip cat-${item.category} ${item.number === el.number ? 'is-current' : ''}" data-jump="${item.number}">
          <span class="rc-num">${item.number}</span>
          <span class="rc-sym">${item.symbol}</span>
          <span>${item.nameZh}</span>
        </button>
      `;

      bodyHtml = `
        <div class="related-section">
          <div class="related-heading">相邻原子序数</div>
          <div class="related-chips">${neighbors.map(makeChip).join('')}</div>
        </div>
        <div class="related-section">
          <div class="related-heading">${getGroupText(el)} · 共 ${sameGroup.length} 种元素</div>
          <div class="related-chips">${sameGroup.map(makeChip).join('')}</div>
        </div>
      `;
    }

    popoverInnerEl.innerHTML = `
      <div class="pop-header">
        <div class="pop-badge">
          <span class="pop-badge-num">${el.number}</span>
          <span class="pop-badge-sym">${el.symbol}</span>
        </div>
        <div class="pop-title-block">
          <div class="pop-name-row">
            <span class="pop-name-zh">${el.nameZh}</span>
            <span class="pop-pinyin">${el.pinyin}</span>
          </div>
          <div class="pop-name-en">${el.nameEn} · 第 ${el.number} 号元素</div>
          <div class="pop-pills">
            <span class="pop-cat-pill">${cat.nameZh}</span>
            <span class="pop-phase-pill">
              <i class="phase-dot phase-${phase}"></i>
              ${tempSuffix}${PHASE_LABEL_ZH[phase]}
            </span>
          </div>
        </div>
        <div class="pop-actions">
          <button type="button" class="pop-btn-icon ${isPinned ? 'is-pinned' : ''}" data-action="pin" title="${isPinned ? '取消固定面板' : '固定此二级菜单'}">
            <svg viewBox="0 0 24 24" fill="${isPinned ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
              <path d="M12 17v5"></path>
              <path d="M9 10.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24V16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V7a1 1 0 0 1 1-1 2 2 0 0 0 0-4H8a2 2 0 0 0 0 4 1 1 0 0 1 1 1z"></path>
            </svg>
          </button>
          <button type="button" class="pop-btn-icon" data-action="close" title="关闭 (Esc)">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">
              <line x1="18" y1="6" x2="6" y2="18"></line>
              <line x1="6" y1="6" x2="18" y2="18"></line>
            </svg>
          </button>
        </div>
      </div>

      <div class="pop-tabs" role="tablist">
        <button type="button" role="tab" aria-selected="${state.activeTab === 'overview'}" class="pop-tab ${state.activeTab === 'overview' ? 'is-active' : ''}" data-tab="overview">概览信息</button>
        <button type="button" role="tab" aria-selected="${state.activeTab === 'shells'}" class="pop-tab ${state.activeTab === 'shells' ? 'is-active' : ''}" data-tab="shells">电子层结构</button>
        <button type="button" role="tab" aria-selected="${state.activeTab === 'related'}" class="pop-tab ${state.activeTab === 'related' ? 'is-active' : ''}" data-tab="related">同族与邻近</button>
      </div>

      <div class="pop-body">
        ${bodyHtml}
      </div>

      <div class="pop-footer">
        <button type="button" class="btn-copy" data-action="copy">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
            <rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect>
            <path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path>
          </svg>
          <span>复制元素摘要</span>
        </button>
        <span>${isPinned ? '已固定 · 点击空白处关闭' : '点击元素可固定此菜单'}</span>
      </div>
    `;
  }

  function positionPopover(tileEl) {
    if (!tileEl) return;
    const rawRect = tileEl.getBoundingClientRect();
    // Use unscaled dimensions centered on the tile so hover scale(1.09) never causes horizontal jitter
    const cx = (rawRect.left + rawRect.right) / 2;
    const cy = (rawRect.top + rawRect.bottom) / 2;
    const halfW = (tileEl.offsetWidth || rawRect.width) / 2;
    const halfH = (tileEl.offsetHeight || rawRect.height) / 2;
    const rect = {
      left: cx - halfW,
      right: cx + halfW,
      top: cy - halfH,
      bottom: cy + halfH,
      width: halfW * 2,
      height: halfH * 2
    };

    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const gap = 14;
    const margin = 12;

    // Measure popover size
    const popW = popoverEl.offsetWidth || 376;
    const popH = popoverEl.offsetHeight || 360;

    const spaceRight = vw - rect.right - margin;
    const spaceLeft = rect.left - margin;
    const spaceBottom = vh - rect.bottom - margin;
    const spaceTop = rect.top - margin;

    let side = 'right';
    let left = 0;
    let top = 0;

    if (spaceRight >= popW + gap) {
      side = 'right';
      left = rect.right + gap;
    } else if (spaceLeft >= popW + gap) {
      side = 'left';
      left = rect.left - popW - gap;
    } else if (spaceBottom >= popH + gap) {
      side = 'bottom';
      top = rect.bottom + gap;
    } else if (spaceTop >= popH + gap) {
      side = 'top';
      top = rect.top - popH - gap;
    } else {
      side = spaceRight >= spaceLeft ? 'right' : 'left';
      left = side === 'right'
        ? Math.min(vw - popW - margin, rect.right + gap)
        : Math.max(margin, rect.left - popW - gap);
    }

    if (side === 'right' || side === 'left') {
      const idealTop = cy - popH * 0.34;
      top = Math.max(margin, Math.min(vh - popH - margin, idealTop));

      const arrowY = Math.max(22, Math.min(popH - 22, cy - top - 6));
      popoverArrowEl.style.top = `${arrowY}px`;
      popoverArrowEl.style.left = '';
    } else {
      const idealLeft = cx - popW / 2;
      left = Math.max(margin, Math.min(vw - popW - margin, idealLeft));

      const arrowX = Math.max(22, Math.min(popW - 22, cx - left - 6));
      popoverArrowEl.style.left = `${arrowX}px`;
      popoverArrowEl.style.top = '';
    }

    popoverEl.dataset.side = side;
    popoverEl.style.left = `${Math.round(left)}px`;
    popoverEl.style.top = `${Math.round(top)}px`;
  }

  function updateActiveTileClasses() {
    tileByNumber.forEach((tile, num) => {
      tile.classList.toggle('is-active', num === state.activeNumber);
      tile.classList.toggle('is-pinned', num === state.pinnedNumber);
    });
  }

  function openPopover(el, tileEl, preserveTab) {
    clearTimeout(hideTimer);
    clearTimeout(switchTimer);

    const wasOpen = popoverEl.classList.contains('is-open');
    const isSame = state.activeNumber === el.number && wasOpen;
    if (!wasOpen && !preserveTab) {
      state.activeTab = 'overview';
    }
    state.activeNumber = el.number;
    renderPopoverContent(el);
    updateActiveTileClasses();

    popoverEl.setAttribute('aria-hidden', 'false');
    positionPopover(tileEl);

    if (!isSame) {
      popoverEl.classList.add('is-open');
    }
  }

  function closePopover(force) {
    if (state.pinnedNumber && !force) return;
    clearTimeout(hideTimer);
    clearTimeout(switchTimer);
    state.activeNumber = null;
    if (force) state.pinnedNumber = null;
    popoverEl.classList.remove('is-open');
    popoverEl.setAttribute('aria-hidden', 'true');
    updateActiveTileClasses();
  }

  function scheduleHide() {
    if (state.pinnedNumber) return;
    clearTimeout(hideTimer);
    hideTimer = setTimeout(() => {
      closePopover(false);
    }, 170);
  }

  function handleTileEnter(el, tileEl) {
    if (state.pinnedNumber) return; // Don't hijack pinned card on stray hover
    clearTimeout(hideTimer);
    clearTimeout(switchTimer);

    // Short hover-intent delay prevents accidental popovers while sweeping across tiles
    const delay = popoverEl.classList.contains('is-open') ? 75 : 110;
    switchTimer = setTimeout(() => {
      openPopover(el, tileEl, false);
    }, delay);
  }

  function handleTileLeave() {
    clearTimeout(switchTimer);
    scheduleHide();
  }

  function handleTileClick(el, tileEl) {
    if (state.pinnedNumber === el.number) {
      closePopover(true);
    } else {
      state.pinnedNumber = el.number;
      openPopover(el, tileEl);
    }
  }

  function jumpToElement(num, shouldPin) {
    const el = elementByNumber.get(num);
    const tile = tileByNumber.get(num);
    if (!el || !tile) return;

    tile.scrollIntoView({ behavior: 'smooth', block: 'nearest', inline: 'nearest' });
    tile.classList.remove('is-jumping');
    void tile.offsetWidth;
    tile.classList.add('is-jumping');

    if (shouldPin) {
      state.pinnedNumber = num;
    }
    openPopover(el, tile);
  }

  // Popover interaction delegation
  popoverEl.addEventListener('mouseenter', () => {
    clearTimeout(hideTimer);
  });

  popoverEl.addEventListener('mouseleave', () => {
    scheduleHide();
  });

  popoverEl.addEventListener('click', (e) => {
    e.stopPropagation();

    const tabBtn = e.target.closest('[data-tab]');
    if (tabBtn) {
      state.activeTab = tabBtn.dataset.tab;
      const el = elementByNumber.get(state.activeNumber);
      const tile = tileByNumber.get(state.activeNumber);
      if (el && tile) {
        renderPopoverContent(el);
        positionPopover(tile);
      }
      return;
    }

    const jumpBtn = e.target.closest('[data-jump]');
    if (jumpBtn) {
      const targetNum = Number(jumpBtn.dataset.jump);
      jumpToElement(targetNum, Boolean(state.pinnedNumber));
      return;
    }

    const actionBtn = e.target.closest('[data-action]');
    if (!actionBtn) return;

    const action = actionBtn.dataset.action;
    if (action === 'close') {
      closePopover(true);
    } else if (action === 'pin') {
      const el = elementByNumber.get(state.activeNumber);
      const tile = tileByNumber.get(state.activeNumber);
      if (!el) return;
      state.pinnedNumber = state.pinnedNumber === el.number ? null : el.number;
      renderPopoverContent(el);
      updateActiveTileClasses();
      positionPopover(tile);
    } else if (action === 'copy') {
      const el = elementByNumber.get(state.activeNumber);
      if (!el) return;
      const cat = CATEGORIES[el.category];
      const text = `${el.number}. ${el.nameZh} (${el.pinyin}) ${el.nameEn} [${el.symbol}] | 分类: ${cat.nameZh} | 相对原子质量: ${el.mass} | 电子排布: ${el.config} | ${el.summary}`;
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).then(() => showCopiedFeedback(actionBtn)).catch(() => fallbackCopy(text, actionBtn));
      } else {
        fallbackCopy(text, actionBtn);
      }
    }
  });

  function fallbackCopy(text, btn) {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    try { document.execCommand('copy'); showCopiedFeedback(btn); } catch (_) {}
    document.body.removeChild(ta);
  }

  function showCopiedFeedback(btn) {
    btn.classList.add('is-copied');
    const span = btn.querySelector('span');
    if (span) span.textContent = '已复制到剪贴板';
    setTimeout(() => {
      btn.classList.remove('is-copied');
      if (span) span.textContent = '复制元素摘要';
    }, 1500);
  }

  // Click outside closes pinned popover
  document.addEventListener('click', (e) => {
    if (!popoverEl.contains(e.target) && !e.target.closest('.el-tile')) {
      if (state.pinnedNumber) {
        closePopover(true);
      }
    }
  });

  // Reposition on scroll / resize
  window.addEventListener('resize', () => {
    if (state.activeNumber && popoverEl.classList.contains('is-open')) {
      positionPopover(tileByNumber.get(state.activeNumber));
    }
  });

  tableScrollEl.addEventListener('scroll', () => {
    if (state.activeNumber && popoverEl.classList.contains('is-open')) {
      positionPopover(tileByNumber.get(state.activeNumber));
    }
  }, { passive: true });

  // =========================================================================
  // Category Filter & Search
  // =========================================================================

  function setHoverCategory(catId) {
    state.hoverCategory = catId;
    applyFilters();
  }

  function toggleLockedCategory(catId) {
    state.lockedCategory = state.lockedCategory === catId ? null : catId;
    applyFilters();
  }

  function matchesSearch(el, qRaw) {
    if (!qRaw) return true;
    const q = qRaw.trim().toLowerCase();
    const qPlain = stripTone(q);
    const cat = CATEGORIES[el.category];
    return (
      String(el.number) === q ||
      el.symbol.toLowerCase().includes(q) ||
      el.nameZh.includes(qRaw.trim()) ||
      el.nameEn.toLowerCase().includes(q) ||
      stripTone(el.pinyin).includes(qPlain) ||
      cat.nameZh.includes(qRaw.trim()) ||
      cat.nameEn.toLowerCase().includes(q)
    );
  }

  function applyFilters() {
    const activeCat = state.hoverCategory || state.lockedCategory;
    const q = state.searchQuery.trim();
    let matchCount = 0;

    ELEMENTS.forEach(el => {
      const tile = tileByNumber.get(el.number);
      const catOk = !activeCat || el.category === activeCat;
      const searchOk = matchesSearch(el, q);
      const visible = catOk && searchOk;

      tile.classList.toggle('is-dimmed', !visible);
      tile.classList.toggle('is-match', Boolean(q) && visible);
      if (visible) matchCount++;
    });

    // Update legend chip states
    legendChipMap.forEach((chip, catId) => {
      const active = state.lockedCategory === catId;
      chip.classList.toggle('is-active', active);
      chip.setAttribute('aria-pressed', String(active));
    });

    // Update placeholders
    document.querySelectorAll('.el-placeholder').forEach(ph => {
      const series = ph.dataset.series;
      ph.classList.toggle('is-active', activeCat === series);
    });

    // Update saddle status text
    if (saddleStatusEl) {
      if (q) {
        saddleStatusEl.textContent = `搜索 “${q}” 匹配 ${matchCount} 种元素`;
      } else if (activeCat) {
        const c = CATEGORIES[activeCat];
        saddleStatusEl.textContent = `${c.nameZh} (${matchCount} 种) · ${c.desc}`;
      } else {
        saddleStatusEl.textContent = '共 118 种元素 · 悬停图例高亮分类，点击锁定';
      }
    }

    if (btnResetFilterEl) {
      btnResetFilterEl.hidden = !(state.lockedCategory || q);
    }
  }

  function updateSearchUI() {
    const hasVal = searchInput.value.length > 0;
    searchKbd.hidden = hasVal;
    btnClearSearch.hidden = !hasVal;
  }

  searchInput.addEventListener('input', () => {
    state.searchQuery = searchInput.value;
    updateSearchUI();
    applyFilters();
  });

  searchInput.addEventListener('keydown', (e) => {
    if (e.key === 'Enter') {
      const firstMatch = ELEMENTS.find(el => matchesSearch(el, state.searchQuery));
      if (firstMatch) {
        jumpToElement(firstMatch.number, true);
      }
    } else if (e.key === 'Escape') {
      searchInput.value = '';
      state.searchQuery = '';
      updateSearchUI();
      applyFilters();
      searchInput.blur();
    }
  });

  btnClearSearch.addEventListener('click', () => {
    searchInput.value = '';
    state.searchQuery = '';
    updateSearchUI();
    applyFilters();
    searchInput.focus();
  });

  // =========================================================================
  // Temperature Phase Simulator
  // =========================================================================

  function updateTemperature(tempK) {
    state.tempK = tempK;
    tempSlider.value = String(tempK);
    tempKEl.textContent = `${tempK} K`;
    const c = Math.round(tempK - 273.15);
    tempCEl.textContent = `${c}°C`;

    ELEMENTS.forEach(el => {
      const tile = tileByNumber.get(el.number);
      const dot = tile.querySelector('.el-phase-dot');
      if (!dot) return;
      const phase = getPhaseAtTemp(el, tempK);
      dot.dataset.phase = phase;
      dot.title = `${tempK} K 时为${PHASE_LABEL_ZH[phase]}`;
    });

    if (state.activeNumber && popoverEl.classList.contains('is-open')) {
      const el = elementByNumber.get(state.activeNumber);
      if (el) renderPopoverContent(el);
    }
  }

  tempSlider.addEventListener('input', () => {
    updateTemperature(Number(tempSlider.value));
  });

  tempResetBtn.addEventListener('click', () => {
    updateTemperature(298);
  });

  // =========================================================================
  // Theme Toggle
  // =========================================================================

  function setTheme(theme) {
    state.theme = theme;
    document.documentElement.setAttribute('data-theme', theme);
    try { localStorage.setItem('pt-theme', theme); } catch (_) {}
  }

  themeToggleBtn.addEventListener('click', () => {
    setTheme(state.theme === 'light' ? 'dark' : 'light');
  });

  // =========================================================================
  // Keyboard Shortcuts & Navigation
  // =========================================================================

  document.addEventListener('keydown', (e) => {
    if (e.key === '/' && document.activeElement !== searchInput) {
      e.preventDefault();
      searchInput.focus();
      searchInput.select();
      return;
    }

    if (e.key === 'Escape') {
      if (popoverEl.classList.contains('is-open')) {
        closePopover(true);
      } else if (state.lockedCategory || state.searchQuery) {
        state.lockedCategory = null;
        state.searchQuery = '';
        searchInput.value = '';
        updateSearchUI();
        applyFilters();
      }
      return;
    }

    if (document.activeElement === searchInput) return;

    // Arrow key stepping when a popover is open or a tile is focused
    if (['ArrowRight', 'ArrowLeft', 'ArrowUp', 'ArrowDown'].includes(e.key)) {
      const focusedTile = document.activeElement && document.activeElement.classList.contains('el-tile')
        ? Number(document.activeElement.dataset.number)
        : null;
      const curNum = state.activeNumber || focusedTile;
      if (!curNum) return;

      e.preventDefault();
      const curEl = elementByNumber.get(curNum);
      let targetNum = null;

      if (e.key === 'ArrowRight') {
        targetNum = Math.min(118, curNum + 1);
      } else if (e.key === 'ArrowLeft') {
        targetNum = Math.max(1, curNum - 1);
      } else if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
        const dir = e.key === 'ArrowDown' ? 1 : -1;
        // Find element in same column on adjacent row
        let r = curEl.row + dir;
        while (r >= 1 && r <= 10) {
          const found = ELEMENTS.find(x => x.row === r && x.col === curEl.col);
          if (found) {
            targetNum = found.number;
            break;
          }
          r += dir;
        }
      }

      if (targetNum && targetNum !== curNum) {
        const nextTile = tileByNumber.get(targetNum);
        if (nextTile) nextTile.focus({ preventScroll: true });
        jumpToElement(targetNum, Boolean(state.pinnedNumber));
      }
    }
  });

  // =========================================================================
  // Initialize
  // =========================================================================

  function init() {
    try {
      const saved = localStorage.getItem('pt-theme');
      if (saved === 'dark' || saved === 'light') {
        setTheme(saved);
      }
    } catch (_) {}

    if (window.desktopAPI && window.desktopAPI.isDesktop) {
      document.body.classList.add('is-desktop-app');
      if (window.desktopAPI.platform === 'darwin') {
        document.body.classList.add('is-mac-desktop');
      }
      if (typeof window.desktopAPI.onAction === 'function') {
        window.desktopAPI.onAction((action) => {
          if (action === 'focus-search') {
            searchInput.focus();
            searchInput.select();
          } else if (action === 'toggle-theme') {
            setTheme(state.theme === 'light' ? 'dark' : 'light');
          } else if (action === 'reset-all') {
            state.lockedCategory = null;
            state.searchQuery = '';
            searchInput.value = '';
            updateSearchUI();
            updateTemperature(298);
            applyFilters();
            closePopover(true);
          }
        });
      }
    }

    buildGrid();
    applyFilters();
  }

  init();
})();
