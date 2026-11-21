# 交互式元素周期表 · Interactive Periodic Table

一款轻量、离线可用、适配 **macOS** 与 **Windows** 的交互式 118 号元素周期表桌面应用（同时支持直接用浏览器打开网页版）。

## 主要特性

- **光标悬停就地展开二级详情菜单**：鼠标移至任意元素，自动在其旁展开带指向箭头的二级浮层菜单；具备视口边界自动翻转、悬停过渡桥与点击固定面板功能。
- **三个二级子视图**：
  - **概览信息**：中文全称与拼音、英文全称、分类与物态标签、动态旋转玻尔原子模型、相对原子质量、周期/族、熔沸点（°C / K）、电负性、密度、发现年份、核外电子排布式与中文简介。
  - **电子层结构**：放大版动态玻尔原子模型、`K / L / M / N / O / P / Q` 各层填充进度条及最外层电子统计。
  - **同族与邻近**：快速查看相邻原子序数及同族元素，支持一键高亮跳转。
- **即时搜索与分类筛选**：支持中文名、英文名、化学符号、无声调拼音（如 `tie` → `铁`）、原子序数及分类实时检索；周期表中央鞍部集成 10 大元素分类交互图例。
- **物态温度模拟**：`0 K – 6000 K` 连续滑动条，实时联动全表 118 种元素的固态 / 液态 / 气态标记。
- **浅色 / 深色双主题 & 跨平台桌面体验**：
  - macOS：原生沉浸式标题栏（红黄绿交通灯 + 可拖拽顶栏）、Dock 生命周期与原生应用菜单。
  - Windows：原生窗口图标、单实例锁、NSIS 安装版与便携版（Portable）双构建目标。

## 快捷键

| 快捷键 | 功能 |
| --- | --- |
| `/` 或 `Cmd/Ctrl + F` | 聚焦搜索框 |
| `Cmd/Ctrl + Shift + T` | 切换浅色 / 深色主题 |
| `Cmd/Ctrl + Shift + R` | 重置常温（298 K）与全部筛选 |
| `↑` `↓` `←` `→` | 在元素间移动浏览 |
| `Esc` | 关闭已固定菜单或清除搜索 |

## 快速开始

### 1. 网页版直接体验
无需安装任何依赖，直接在浏览器中打开根目录下的 `index.html` 即可使用。

### 2. 本地运行桌面版（macOS / Windows）

```bash
npm install
npm start
```

### 3. 本地打包安装包

```bash
# 打包 macOS（Apple Silicon + Intel：.dmg 与 .zip）
npm run build:mac

# 打包 Windows（x64：NSIS 安装程序与 Portable 便携版 .exe）
npm run build:win
```

打包产物会输出到 `dist/` 目录中。

## GitHub Actions 自动构建（macOS + Windows）

仓库已内置 [.github/workflows/release.yml](.github/workflows/release.yml)：
- 推送 `v*` 标签（例如 `git tag v1.0.0 && git push origin v1.0.0`）后，会自动在云端分别编译 **macOS（arm64 / x64）** 与 **Windows（x64）** 安装包并发布到 GitHub Releases。
- 也可以在仓库 **Actions** 页面手动触发 `Build & Release Desktop App` 工作流下载构建产物。

## 目录结构

```text
periodic-table/
├── index.html                    # 主页面（网页版 & 桌面版共享）
├── styles.css                    # 浅色/深色主题与周期表/二级菜单样式
├── data.js                       # 完整 118 号元素科学数据集
├── app.js                        # 交互逻辑、二级菜单定位与玻尔模型渲染
├── electron/
│   ├── main.js                   # Electron 主进程（适配 macOS / Windows）
│   └── preload.js                # 安全上下文桥接脚本
├── assets/
│   ├── icon.png                  # 应用主图标 (1024x1024)
│   ├── icon.icns                 # macOS 应用图标
│   └── icon.ico                  # Windows 应用图标
├── .github/workflows/release.yml # macOS & Windows 自动化构建发布流程
└── package.json                  # Electron 与 electron-builder 配置
```

## License

MIT
