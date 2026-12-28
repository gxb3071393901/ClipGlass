# ClipGlass

A private, native clipboard manager for macOS 14 and later. ClipGlass uses the macOS 26 Liquid Glass material when available and keeps compatibility with older supported systems.

## Features

- Fast clipboard history with search, pinning, previews, and keyboard navigation
- Customizable global and in-window shortcuts
- Configurable maximum history size
- Automatic retention periods from one hour to thirty days
- Pinned items are exempt from automatic cleanup
- No automatic updater, update feed, analytics, telemetry, or store-review prompts
- Clipboard titles are not written to the local application log

## Build and run

Open `ClipGlass.xcodeproj` in Xcode 26 or later, select the `ClipGlass` scheme, and run the macOS target.

From Terminal:

```sh
xcodebuild \
  -project ClipGlass.xcodeproj \
  -scheme ClipGlass \
  -configuration Debug \
  -derivedDataPath /tmp/PersonalClipboardDerivedData \
  build

open "/tmp/PersonalClipboardDerivedData/Build/Products/Debug/ClipGlass.app"
```

The Debug configuration uses macOS "Sign to Run Locally", so it does not require an Apple Developer team.

## Personal identity

The user-facing identity is centralized in `Brand.xcconfig`:

```text
APP_DISPLAY_NAME = ClipGlass
APP_PRODUCT_NAME = ClipGlass
APP_BUNDLE_IDENTIFIER = local.personal.clipglass
APP_COPYRIGHT = Copyright © 2026 ClipGlass
APP_DATA_DIRECTORY = ClipGlass
APP_MARKETING_VERSION = 1.0.0
APP_BUILD_NUMBER = 1
```

The Xcode project, application target, scheme, and Swift module are all named `ClipGlass`.

Accessibility authorization and login-item registration remain system-owned permissions tied to `local.personal.clipglass`.

## Interface

The top-right toolbar contains history cleanup, preview, and a settings menu. Preferences, About, and Quit are available from the settings menu. The former footer navigation has been removed.

Keyboard shortcuts remain available:

- `⌘⌥Delete`: clear unpinned history
- `⌘⌥⇧Delete`: clear all history, including pinned items
- `⌘,`: open preferences
- `⌘Q`: quit

## Privacy

Clipboard history remains local. The application has no runtime update check or telemetry client. Swift package dependencies are fetched only while resolving or building the project.

## License and attribution

This personal project is derived from Maccy and remains available under the MIT license. The original copyright and license notice are preserved in [LICENSE](./LICENSE), and full third-party open-source licenses and notices (including MIT and Apache 2.0 components) are bundled in [THIRD_PARTY_LICENSES.txt](./THIRD_PARTY_LICENSES.txt).
