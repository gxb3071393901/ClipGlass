# ClipGlass

**English** | [简体中文](./README.zh-CN.md)

[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-007AFF?style=flat-square&logo=apple&logoColor=white)](https://github.com/gxb3071393901/ClipGlass/releases/latest)
[![Release](https://img.shields.io/github/v/release/gxb3071393901/ClipGlass?style=flat-square&color=34C759)](https://github.com/gxb3071393901/ClipGlass/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-5856D6?style=flat-square)](./LICENSE)

A private, native macOS frosted-glass clipboard manager built with Swift, SwiftUI, AppKit, and SwiftData — fast, local-only, and designed for keyboard-first workflows.

<p align="center">
  <img src="./docs/images/hero-dark.png" alt="ClipGlass Dark Frosted Glass & Smart JSON Preview" width="100%" />
</p>

> Derived from [Maccy](https://github.com/p0deje/Maccy) (MIT License), re-engineered with macOS 26 native frosted glass, 120Hz-tuned motion, smart content previews, category filtering, inline editing, drag-out support, and PasteStack.

---

## Visual Overview

<p align="center">
  <img src="./docs/images/features-light.png" alt="ClipGlass Light Frosted Glass, Vision OCR, PasteStack & Quick Actions" width="100%" />
</p>

---

## Download

Grab the latest pre-built `ClipGlass.app` archive from [**GitHub Releases**](https://github.com/gxb3071393901/ClipGlass/releases/latest), unzip it, and move `ClipGlass.app` into `/Applications`.

> **First launch note (ad-hoc signed build)**: Because this community build is not Apple-notarized, macOS Gatekeeper may block the first launch. Right-click `ClipGlass.app` → **Open**, or run:
> ```sh
> xattr -dr com.apple.quarantine /Applications/ClipGlass.app
> ```

---

## Why ClipGlass?

ClipGlass builds on [Maccy](https://github.com/p0deje/Maccy)'s MIT foundation with modern macOS 26 frosted-glass visuals and developer-focused daily workflow upgrades — while staying 100% free, local-only, and open source:

| Feature | **ClipGlass** | Maccy | Paste | CleanClip | Raycast (Clipboard) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Pricing** | **Free** | Free (GitHub/Brew) · Paid MAS | Subscription / Lifetime | Freemium / Paid Lifetime | Free (3 mo) / Pro |
| **Open Source** | **MIT** | MIT | Closed | Closed | Closed |
| **100% Local-Only (No Cloud / Account)** | **✅** | ✅ | Optional iCloud | Optional iCloud | Local history (App has cloud) |
| **macOS 26 `NSGlassEffectView` & Frost Slider** | **✅** | — | Card UI | Native UI | Launcher UI |
| **Independent Light / Dark Panel & Max Height** | **✅** | — | — | — | Custom Themes (Pro) |
| **Category Filter Pills (`All/Text/Links/Images/Files`)** | **✅** | — | ✅ | ✅ (Smart Lists) | ✅ |
| **JSON Pretty / Minify / Raw & Large SQL Preview** | **✅** | Basic preview | Basic preview | Basic preview | Basic preview |
| **One-Click Clean URL (`utm_*` / `fbclid` / `spm`)** | **✅** | — | — | — | — |
| **Vision OCR (Search + Selectable Text Panel)** | **✅** | Search title | — | — | ✅ (Search) |
| **Save Image as PNG & `100% / Fit` Zoom** | **✅** | — | — | — | Save / Quick Look |
| **Inline Text Editing (`⌘E`) & Quick Actions (`⌘K`)** | **✅** | — | ✅ (Edit) | ✅ | Actions (`⌘K`) |
| **Native Drag-Out (Files / PNG / Links / Text)** | **✅** | — | ✅ | ✅ | — |
| **PasteStack (Sequential Paste Queue)** | **✅** | ✅ | Multi-select | ✅ | — |
| **Timed Recording Pause + Countdown Banner** | **✅** | Manual toggle | Manual / rules | Manual / rules | — |
| **Secret & Token Guard (`sk-` / JWT / Private Keys)** | **✅** | Password apps | Password apps | Password apps | Password apps |
| **Local JSON Export / Import Backup** | **✅** | — | iCloud | iCloud | — |
| **In-App Language Switcher** | **✅** | Follow macOS | Follow macOS | Follow macOS | English |
| **iCloud / iOS Cross-Device Sync** | — *(Local by design)* | — | ✅ | ✅ | — *(Snippets only in Pro)* |

<sub>Comparison reflects publicly documented capabilities; if anything has changed or looks inaccurate, feel free to open an issue or PR.</sub>

---

## Features

### Native Frosted Glass & 120Hz Motion
- **Customizable Glass Surface**: Uses native macOS 26 `NSGlassEffectView` frosted glass (with Clear Glass and Classic Vibrancy options, plus macOS 14–15 compatibility), a live **Frost Intensity** slider (`0%–100%`), and independent **System / Light / Dark** panel appearance overrides.
- **Smooth, Respectful Motion**: Shared ease-out curves across AppKit and SwiftUI, interruptible slideout preview & panel transitions, 0ms keyboard stepping, and full support for **Reduce Motion** and **Reduce Transparency**.
- **Flexible Sizing**: Drag any window edge or preview divider directly, or configure exact **Max Height** (`240–1600 pt`) in **Settings → Appearance**.
- **In-App Language Switcher**: Switch between **Follow System**, **简体中文**, and **English** directly in **Settings → General** with one-click restart (31 bundled macOS localizations supported).

### Fast Search & Category Filters
- **Category Filter Pills**: Filter instantly across **All / Text / Links / Images / Files** by clicking or pressing `Tab` / `⇧Tab`.
- **Deep Search**: Searches full text beyond the 1,000-character title truncation as well as source application names (e.g., `Chrome`, `Xcode`), across **Exact**, **Fuzzy**, **Regex**, and **Mixed** modes.

### Smart Preview, Inline Editing & Quick Actions
- **JSON**: Auto-detects valid JSON with monospaced **Pretty**, **Minify**, and **Raw** views plus one-click copy.
- **SQL & Code**: Automatic monospaced rendering, including a reused `NSTextView` pipeline for large text payloads (`100 KB+`).
- **Links**: Open directly in your default browser or **Copy Clean URL** with tracking parameters (`utm_*`, `fbclid`, `gclid`, `spm`, etc.) stripped.
- **Images**: Left-aligned thumbnail rows with OCR snippet, pixel dimensions, source app, and compact relative time; in preview, toggle selectable **Vision OCR text**, **Save as PNG…**, or switch **100% / Fit** zoom.
- **Files**: **Reveal in Finder** and **Copy Path**.
- **Inline Editing (`⌘E`)**: Edit any text, URL, or JSON item directly in the preview pane (`⌘S` to save, `⌘↵` to save & paste, `Esc` to exit edit mode).
- **Quick Actions (`⌘K`) & Drag-Out**: Right-click any row or press `⌘K` for context-aware actions; drag files, PNG images, links, or text straight out of the list or preview into other apps.

### PasteStack & Recording Controls
- **PasteStack (Sequential Paste Queue)**: Multi-select items with `⌘`-click or `⇧↑` / `⇧↓`, press `↵`, and paste them sequentially with `⌘V`.
- **Timed Pause**: Pause clipboard recording for **5 minutes**, **15 minutes**, or **until resumed** from the panel menu or by right-clicking the menu bar icon, with a live countdown banner.

### Local-Only Privacy & Backup
- **100% On-Device**: No cloud sync, no accounts, no analytics, no telemetry, and no network update checks.
- **Privacy Guards**: Optional automatic skipping of private keys (`-----BEGIN ... PRIVATE KEY-----`), Bearer tokens, JWTs, and common API keys (`sk-` / `ghp_` / `AKIA`), plus per-app, regex, and pasteboard-type ignore rules and automatic retention policies.
- **Local JSON Backup**: Export and restore your history (including pins and deduplication) via local JSON files in **Settings → Storage**.

---

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌥V` | Open / close ClipGlass (hold modifier and press `V` repeatedly to cycle) |
| `Tab` / `⇧Tab` | Switch content category filter |
| `↑` / `↓` | Move selection |
| `⇧↑` / `⇧↓` or `⌘`-click | Multi-select items for PasteStack |
| `↵` | Copy (or copy & paste when automatic paste is enabled) |
| `⌃Space` | Toggle slideout preview pane |
| `⌘E` | Inline edit selected text (`⌘S` Save, `⌘↵` Save & Paste, `Esc` Cancel) |
| `⌘K` | Open Quick Actions menu |
| `⌥P` | Pin / unpin item |
| `⌥⌫` | Delete selected item |
| `⌘⌥⌫` / `⌘⌥⇧⌫` | Clear unpinned / clear all history |
| `⌘,` / `⌘Q` | Open Settings / Quit |

---

## Build from Source

### Requirements
- macOS 14.0 or later (macOS 26+ recommended for native `NSGlassEffectView`)
- Xcode 16 or later (Xcode 26+ recommended)

### Build & Run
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

### Run Tests
```sh
xcodebuild \
  -project ClipGlass.xcodeproj \
  -scheme ClipGlass \
  -configuration Debug \
  -derivedDataPath /tmp/ClipGlassDerivedData \
  -only-testing:ClipGlassTests \
  test
```

### Automatic Paste & Accessibility Permission
To enable automatic pasting (`Settings → General → Paste automatically`), grant Accessibility access in **System Settings → Privacy & Security → Accessibility**.

> **Local rebuild note**: Debug builds use ad-hoc signing (`Sign to Run Locally`). After rebuilding locally, macOS binds Accessibility trust to the previous binary hash — remove the old ClipGlass entry with `−` and re-add the new `ClipGlass.app` with `+` (or drag it into the list).

---

## Brand Identity

Product identity is centralized in [`Brand.xcconfig`](./Brand.xcconfig):

```text
APP_DISPLAY_NAME = ClipGlass
APP_PRODUCT_NAME = ClipGlass
APP_BUNDLE_IDENTIFIER = local.personal.clipglass
APP_DATA_DIRECTORY = ClipGlass
```

---

## License & Attribution

ClipGlass is derived from [Maccy](https://github.com/p0deje/Maccy) and is licensed under the **MIT License**.
The original copyright and license notice are preserved in [`LICENSE`](./LICENSE), and full third-party open-source licenses and notices (MIT & Apache 2.0) are bundled in [`THIRD_PARTY_LICENSES.txt`](./THIRD_PARTY_LICENSES.txt).
