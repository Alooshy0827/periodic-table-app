const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('desktopAPI', {
  isDesktop: true,
  platform: process.platform,
  onAction: (callback) => {
    ipcRenderer.on('desktop-action', (_event, action) => {
      if (typeof callback === 'function') callback(action);
    });
  }
});
