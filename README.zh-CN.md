# ClipGlass

[English](./README.md) | **简体中文**

[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-007AFF?style=flat-square&logo=apple&logoColor=white)](https://github.com/gxb3071393901/ClipGlass/releases/latest)
[![Release](https://img.shields.io/github/v/release/gxb3071393901/ClipGlass?style=flat-square&color=34C759)](https://github.com/gxb3071393901/ClipGlass/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-5856D6?style=flat-square)](./LICENSE)

一款纯本地、原生的 macOS 磨砂玻璃剪贴板管理工具，基于 Swift、SwiftUI、AppKit 与 SwiftData 构建——轻量、隐私优先、全键盘高效流转。

<p align="center">
  <img src="./docs/images/hero-dark-zh.png" alt="ClipGlass 深色磨砂玻璃主界面与智能 JSON 预览" width="100%" />
</p>

> 基于 [Maccy](https://github.com/p0deje/Maccy)（MIT 协议）深度改造，加入 macOS 26 原生磨砂玻璃材质、120Hz 细腻动效、内容分类筛选、智能预览、行内编辑、原生拖出与顺次粘贴队列（PasteStack）。

---

## 界面与功能一览

<p align="center">
  <img src="./docs/images/features-light-zh.png" alt="ClipGlass 浅色磨砂玻璃、图片 OCR 预览、PasteStack 队列与快捷操作" width="100%" />
</p>

---

## 下载安装

前往 [**GitHub Releases**](https://github.com/gxb3071393901/ClipGlass/releases/latest) 下载最新的 `ClipGlass-v*-macOS.zip` 安装包，解压后将 `ClipGlass.app` 拖入「应用程序（`/Applications`）」即可使用。

> **首次打开说明**：由于本开源构建采用本地签名（未经过 Apple 公证），首次打开若遇到系统拦截提示，可右键点击 `ClipGlass.app` 选择「打开」，或在终端执行：
> ```sh
> xattr -dr com.apple.quarantine /Applications/ClipGlass.app
> ```

---

## 为什么选择 ClipGlass？

ClipGlass 继承了 [Maccy](https://github.com/p0deje/Maccy) 轻量稳定的开源内核，并针对现代 macOS 视觉与高频开发办公场景做了系统化增强：

| 能力项 | 原版 Maccy | ClipGlass |
| :--- | :---: | :---: |
| macOS 26 原生 `NSGlassEffectView` 磨砂玻璃 & 磨砂浓度实时滑块 | — | ✅ |
| 独立「跟随系统 / 浅色 / 深色」浮窗外观 & 自定义最大高度 | — | ✅ |
| 5 类内容胶囊筛选（全部 / 文本 / 链接 / 图片 / 文件，`Tab` 轮切） | — | ✅ |
| 智能 JSON 格式化/压缩/原文切换 & SQL/超长文本零卡顿预览 | — | ✅ |
| 链接一键 **复制纯净链接**（自动清除 `utm_*`、`fbclid`、`gclid`、`spm` 等参数） | — | ✅ |
| 图片预览支持可划词 **Vision OCR 识别文本** & **另存为 PNG…** | — | ✅ |
| 行内编辑（`⌘E`）、快捷操作（`⌘K`）与列表/预览原生拖出 | — | ✅ |
| 敏感密钥/Token 防误录 & 本地 JSON 导出/导入备份 | — | ✅ |
| 定时暂停记录（5 分钟 / 15 分钟 / 直到恢复）与实时倒计时横幅 | — | ✅ |
| 应用内一键切换界面语言（跟随系统 / 简体中文 / English） | — | ✅ |
| 100% 纯本地存储、零联网、零遥测、永久 MIT 开源 | ✅ | ✅ |

---

## 核心特性

### 原生磨砂玻璃 & 120Hz 顺滑体验
- **可定制玻璃质感**：在 macOS 26+ 上采用原生 `NSGlassEffectView` 磨砂玻璃（支持「磨砂玻璃 / 通透玻璃 / 经典毛玻璃」切换，并兼容 macOS 14–15），提供实时 **磨砂浓度滑块（0%–100%）** 与 **跟随系统 / 始终浅色 / 始终深色** 独立浮窗外观。
- **细腻克制的动效体系**：AppKit 与 SwiftUI 统一缓动曲线，预览展开与窗口显隐支持随时打断，键盘上下步进 0ms 零拖影，完整尊重系统的 **减少动态效果** 与 **降低透明度**。
- **自由调尺寸**：支持直接拖动浮窗任意边框与预览分割线，也可在 **设置 → 外观 → 最大高度**（`240–1600 pt`）精确设定或一键重置。
- **应用内界面语言切换**：在 **设置 → 通用 → 界面语言** 支持一键切换 **跟随系统 / 简体中文 / English** 并自动重启生效（内置 31 种系统语言资源）。

### 高效检索与分类筛选
- **5 类内容胶囊筛选**：支持 **全部 / 文本 / 链接 / 图片 / 文件** 一键切换或 `Tab` / `⇧Tab` 轮切。
- **全文与来源应用检索**：搜索突破 1,000 字符标题截断，自动检索完整文本内容及来源应用名（如 `Chrome`、`Xcode`），支持 **精确 / 模糊 / 正则 / 混合** 4 种模式。

### 智能预览、行内编辑与快捷操作
- **JSON**：自动识别并以等宽字体展示，支持 **格式化 / 压缩 / 原文** 切换与一键复制。
- **SQL 与代码**：自动等宽字体渲染，超长文本（`100 KB+`）复用底层 `NSTextView` 流畅切换。
- **链接**：一键在默认浏览器中打开，自动识别并一键 **复制纯净链接**（清除 `utm_*`、`fbclid`、`gclid`、`spm` 等追踪参数）。
- **图片**：列表采用左图右文清晰排版（缩略图 + OCR 摘要 + 尺寸 · 来源应用 · 相对时间）；预览支持展开可划词复制的 **Vision OCR 识别文本**、**另存为 PNG…** 以及 **100% / 适应** 缩放切换。
- **文件**：支持 **在访达中显示** 与 **复制文件路径**。
- **行内编辑（`⌘E`）**：在预览区直接修改任意文本、链接或 JSON（`⌘S` 保存、`⌘↵` 保存并粘贴、`Esc` 退出编辑）。
- **快捷操作（`⌘K`）与原生拖出**：支持 `⌘K` 弹层与行右键上下文菜单；列表行与预览图片均可直接拖出文件、PNG 图片、链接或文本到其他应用。

### 顺次粘贴队列与定时暂停
- **PasteStack（顺次粘贴队列）**：按住 `⌘` 点选或 `⇧↑` / `⇧↓` 多选条目，回车启动后每按一次 `⌘V` 自动按顺序粘贴下一条。
- **定时暂停记录**：在顶栏设置菜单或右键点击菜单栏图标，可选择暂停 **5 分钟 / 15 分钟 / 直到手动恢复**，暂停期间顶部显示实时倒计时横幅，到期自动恢复。

### 纯本地隐私保护与备份
- **零云端、零遥测**：不联网、无账号、无统计埋点、无自动更新弹窗，全部历史数据仅保存在本机 SwiftData 数据库。
- **隐私防护**：提供可选的 **自动跳过密钥与 Token**（私钥 `PRIVATE KEY`、Bearer Token、JWT、`sk-` / `ghp_` / `AKIA` 等常见密钥），支持忽略指定应用、正则与剪贴板类型，以及按时间自动清理策略。
- **本地 JSON 备份**：在 **设置 → 存储** 支持导出/导入本地 JSON 文件（自动去重并保留可用固定快捷键）。

---

## 常用快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| `⌥V` | 打开 / 关闭 ClipGlass（按住修饰键连按 `V` 可顺次轮选） |
| `Tab` / `⇧Tab` | 切换内容分类筛选 |
| `↑` / `↓` | 上下选择项目 |
| `⇧↑` / `⇧↓` 或 `⌘` + 点击 | 多选条目以启动 PasteStack 顺次粘贴队列 |
| `↵` | 复制（开启「自动粘贴」时直接粘贴） |
| `⌃空格` | 展开 / 收起侧边预览栏 |
| `⌘E` | 行内编辑当前文本（`⌘S` 保存、`⌘↵` 保存并粘贴、`Esc` 取消） |
| `⌘K` | 打开当前条目的快捷操作面板 |
| `⌥P` | 固定 / 取消固定项目 |
| `⌥⌫` | 删除选中项目 |
| `⌘⌥⌫` / `⌘⌥⇧⌫` | 清除未固定历史 / 清除全部历史 |
| `⌘,` / `⌘Q` | 打开设置 / 退出 |

---

## 从源码编译

### 环境要求
- macOS 14.0 及以上（推荐 macOS 26+ 以体验原生 `NSGlassEffectView` 磨砂玻璃）
- Xcode 16 及以上（推荐 Xcode 26+）

### 编译与运行
```sh
git clone https://github.com/gxb3071393901/ClipGlass.git
cd ClipGlass

xcodebuild \
  -project ClipGlass.xcodeproj \
  -scheme ClipGlass \
  -configuration Debug \
  -derivedDataPath /tmp/ClipGlassDerivedData \
  build

open "/tmp/ClipGlassDerivedData/Build/Products/Debug/ClipGlass.app"
```

### 运行单元测试
```sh
xcodebuild \
  -project ClipGlass.xcodeproj \
  -scheme ClipGlass \
  -configuration Debug \
  -derivedDataPath /tmp/ClipGlassDerivedData \
  -only-testing:ClipGlassTests \
  test
```

### 自动粘贴与辅助功能权限说明
开启「自动粘贴」（**设置 → 通用 → 自动粘贴**）需要在 **系统设置 → 隐私与安全性 → 辅助功能** 中授权 ClipGlass。

> **本地重编提示**：Debug 构建默认使用本机临时签名（Sign to Run Locally），每次重新编译后二进制哈希会变化；如果权限失效，请在系统设置「辅助功能」列表中先点 `−` 删除旧条目，再点 `+`（或直接拖入）重新添加新的 `ClipGlass.app`。

---

## 标识配置

应用品牌与标识集中在 [`Brand.xcconfig`](./Brand.xcconfig) 中管理：

```text
APP_DISPLAY_NAME = ClipGlass
APP_PRODUCT_NAME = ClipGlass
APP_BUNDLE_IDENTIFIER = local.personal.clipglass
APP_DATA_DIRECTORY = ClipGlass
```

---

## 开源协议与致谢

本项目基于 [Maccy](https://github.com/p0deje/Maccy) 衍生开发，采用 **MIT License** 开源。
原作者版权与 MIT 协议全文保留于 [`LICENSE`](./LICENSE)，所有第三方开源依赖的完整许可与声明（MIT 及 Apache 2.0）均收录于 [`THIRD_PARTY_LICENSES.txt`](./THIRD_PARTY_LICENSES.txt) 并内置于应用「关于」页面中。
