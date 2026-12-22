# 交互式元素周期表

离线查阅 118 种元素，旋转原子模型，拖动温度滑块观察物态变化。

**[下载离线网页版](https://github.com/Alooshy0827/periodic-table-app/releases/download/v1.3.2/PeriodicTable.html)** · [Windows 安装版](https://github.com/Alooshy0827/periodic-table-app/releases/download/v1.3.2/PeriodicTable-Setup-1.3.2-win-x64.exe) · [Windows 便携版](https://github.com/Alooshy0827/periodic-table-app/releases/download/v1.3.2/PeriodicTable-Portable-1.3.2-win-x64.exe) · [全部版本](https://github.com/Alooshy0827/periodic-table-app/releases)

Mac、Windows 和 Linux 都可以下载 `PeriodicTable.html`，双击用浏览器打开，无需安装。Windows x64 用户也可以运行安装程序，或直接打开便携版。

![元素周期表中固定了铁，右侧显示原子质量、熔点、沸点和电子排布](docs/preview.jpg)

## 试着查一次铁

1. 按 `/` 搜索，输入 `铁`、`Fe`、`26` 或 `tie`，按回车固定结果。
2. 打开右侧「电子层」，选中一层查看对应的电子。拖动原子模型旋转，双击复位。
3. 切到「物态」，点击「熔点」或拖动下方滑块，观察铁从固态变为液态。点「常温」回到 298 K。

平时把鼠标移到元素上就能预览，单击固定，按 `Esc` 解除。点击下方分类或物态可筛选，点「清除筛选」恢复全表。

原子图为分层示意。物态根据常温记录、熔点和沸点估算，缺失数据标为未知。

<details>
<summary>Mac 原生版与本地构建</summary>

Mac 原生版支持 Liquid Glass、跟随系统外观和放大观察原子（`⌘ E`）。本次提供源码，未提供经 Apple 签名和公证的安装包。

在 macOS 26 或更高版本安装对应的开发工具、Node.js 和 npm，下载并解压 [源码](https://github.com/Alooshy0827/periodic-table-app/archive/refs/tags/v1.3.2.zip)，在项目目录运行 `npm run build:mac:glass`。解压 `dist` 中生成的 ZIP 即可在本机使用。

- 运行 `npm run build:web` 生成离线网页。
- 运行 `npm ci` 后执行 `npm start` 启动桌面版。
- 测试命令包括 `npm test`、`npm run test:ui` 和 `npm run test:mac:glass`。

</details>

MIT
