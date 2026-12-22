// Read the existing preference before the first paint. This also works offline.
(() => {
  try {
    const theme = localStorage.getItem('pt-theme');
    if (theme === 'light' || theme === 'dark') document.documentElement.dataset.theme = theme;
  } catch { /* File URLs can have storage disabled. */ }
  if (window.desktopAPI?.platform === 'darwin') document.documentElement.classList.add('mac');
})();
