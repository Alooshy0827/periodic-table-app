'use strict';

const PeriodicModel = (() => {
  const phaseLabels = { solid: '固态', liquid: '液态', gas: '气态', unknown: '未知' };
  const shellNames = ['K', 'L', 'M', 'N', 'O', 'P', 'Q'];
  const fold = text => text.trim().toLowerCase().normalize('NFD')
    .replace(/u\u0308/g, 'v').replace(/[\u0300-\u036f]/g, '');

  function phaseAt(el, kelvin) {
    // Use the dataset's room-temperature state. Missing measurements should not
    // turn into fictitious phase changes on the first step of the slider.
    if (kelvin === 298 || el.phase === 'unknown') return el.phase;
    if (el.boilK != null && kelvin >= el.boilK) return 'gas';
    if (el.meltK == null) return 'unknown';
    if (kelvin < el.meltK) return 'solid';
    return el.boilK == null ? 'unknown' : 'liquid';
  }

  function create(elements, categories) {
    const byNumber = new Map(elements.map(el => [el.number, el]));
    const terms = elements.map(el => {
      const category = categories[el.category];
      return {
        el,
        symbol: fold(el.symbol),
        names: [el.nameZh, fold(el.nameEn), fold(el.pinyin)],
        family: [category.nameZh, fold(category.nameEn)]
      };
    });

    // Exact symbols and numeric IDs win over substrings ("S" should find sulfur).
    // Keep homophones and equally good matches in atomic number order.
    function search(query) {
      const q = fold(query);
      if (!q) return elements;
      if (/^\d+$/.test(q)) return [byNumber.get(Number(q))].filter(Boolean);
      const raw = query.trim().normalize('NFC');
      const spoken = terms.filter(t => t.el.pinyin === raw.toLowerCase());
      if (spoken.length && raw.toLowerCase() !== q) return spoken.map(t => t.el);
      const symbol = terms.find(t => t.symbol === q);
      if (symbol && raw !== raw.toLowerCase()) return [symbol.el];
      const exact = terms.filter(t => t !== symbol && t.names.includes(q));
      if (symbol) exact.unshift(symbol);
      if (exact.length) return exact.map(t => t.el);
      const category = terms.filter(t => t.family.includes(q));
      if (category.length) return category.map(t => t.el);
      const rank = t => {
        if (t.symbol.startsWith(q) || t.names.some(s => s.startsWith(q))) return 0;
        if (t.names.some(s => s.includes(q))) return 1;
        if (t.family.some(s => s.includes(q))) return 2;
        return 3;
      };
      return terms.map(t => ({ el: t.el, score: rank(t) }))
        .filter(item => item.score < 3)
        .sort((a, b) => a.score - b.score)
        .map(item => item.el);
    }

    function move(el, key, allowed = elements) {
      const sign = key === 'ArrowRight' || key === 'ArrowDown' ? 1 : -1;
      const horizontal = key === 'ArrowLeft' || key === 'ArrowRight';
      if (!horizontal && key !== 'ArrowUp' && key !== 'ArrowDown') return el;
      const distance = other => sign * (horizontal ? other.number - el.number : other.row - el.row);
      const candidates = allowed.filter(other => (horizontal || other.col === el.col) && distance(other) > 0);
      return candidates.sort((a, b) => distance(a) - distance(b))[0] || el;
    }

    const family = el => elements.filter(other =>
      el.group == null ? other.category === el.category : other.group === el.group
    );

    return { byNumber, search, move, family };
  }

  return { create, phaseAt, phaseLabels, shellNames };
})();

if (typeof module !== 'undefined') module.exports = PeriodicModel;
