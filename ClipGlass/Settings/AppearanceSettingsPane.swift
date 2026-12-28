import AppKit
import SwiftUI
import Defaults
import KeyboardShortcuts
import Settings

struct AppearanceSettingsPane: View {
  @Default(.popupPosition) private var popupAt
  @Default(.popupScreen) private var popupScreen
  @Default(.pinTo) private var pinTo
  @Default(.imageMaxHeight) private var imageHeight
  @Default(.openPreviewAutomatically) private var openPreviewAutomatically
  @Default(.previewDelay) private var previewDelay
  @Default(.highlightMatch) private var highlightMatch
  @Default(.menuIcon) private var menuIcon
  @Default(.showInStatusBar) private var showInStatusBar
  @Default(.showRecentCopyInMenuBar) private var showRecentCopyInMenuBar
  @Default(.showSearch) private var showSearch
  @Default(.searchVisibility) private var searchVisibility
  @Default(.windowPosition) private var windowPosition
  @Default(.windowSize) private var windowSize
  @Default(.windowMaterial) private var windowMaterial
  @Default(.panelAppearance) private var panelAppearance
  @Default(.glassFrostIntensity) private var glassFrostIntensity
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  @State private var screens = NSScreen.screens

  private let imageHeightFormatter: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.minimum = 1
    formatter.maximum = 200
    return formatter
  }()

  private let previewDelayFormatter: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.minimum = 200
    formatter.maximum = 100_000
    return formatter
  }()

  private let windowMaxHeightFormatter: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.minimum = 240
    formatter.maximum = 1_600
    return formatter
  }()

  private var windowMaxHeightBinding: Binding<Int> {
    Binding(
      get: { Int(windowSize.height.rounded()) },
      set: { newValue in
        let clamped = CGFloat(min(max(newValue, 240), 1_600))
        windowSize = NSSize(width: windowSize.width, height: clamped)
        AppState.shared.popup.needsResize = true
      }
    )
  }

  var body: some View {
    Settings.Container(contentWidth: 500) {
      Settings.Section(label: { Text("WindowMaterial", tableName: "AppearanceSettings") }) {
        VStack(alignment: .leading, spacing: 8) {
          Picker("", selection: $windowMaterial) {
            ForEach(WindowMaterial.availableCases) { material in
              Text(verbatim: material.description)
            }
          }
          .labelsHidden()
          .frame(width: 141, alignment: .leading)
          .disabled(WindowMaterial.availableCases.count <= 1)
          .help(Text("WindowMaterialTooltip", tableName: "AppearanceSettings"))

          HStack(spacing: 8) {
            Text(verbatim: NSLocalizedString(
              "GlassFrostIntensity",
              tableName: "AppearanceSettings",
              bundle: .main,
              value: "Frost intensity",
              comment: "Frosted glass intensity slider label"
            ))
            .controlSize(.small)
            .foregroundStyle(.secondary)

            Slider(value: $glassFrostIntensity, in: 0...1)
              .frame(width: 130)
              .disabled(reduceTransparency)
              .help(Text(verbatim: NSLocalizedString(
                "GlassFrostIntensityTooltip",
                tableName: "AppearanceSettings",
                bundle: .main,
                value: "Adjust how opaque and matte the frosted glass surface appears.",
                comment: "Frosted glass intensity slider tooltip"
              )))

            Text("\(Int((glassFrostIntensity * 100).rounded()))%")
              .monospacedDigit()
              .controlSize(.small)
              .foregroundStyle(.secondary)
              .frame(width: 34, alignment: .trailing)
          }
        }
      }

      Settings.Section(
        bottomDivider: true,
        label: {
          Text(verbatim: NSLocalizedString(
            "PanelAppearance",
            tableName: "AppearanceSettings",
            bundle: .main,
            value: "Panel appearance:",
            comment: "Panel appearance override picker label"
          ))
        }
      ) {
        Picker("", selection: $panelAppearance) {
          ForEach(PanelAppearance.allCases) { mode in
            Text(verbatim: mode.description)
          }
        }
        .labelsHidden()
        .frame(width: 141, alignment: .leading)
        .help(Text(verbatim: NSLocalizedString(
          "PanelAppearanceTooltip",
          tableName: "AppearanceSettings",
          bundle: .main,
          value: "Follow macOS appearance, or lock the panel to Light or Dark frosted glass for stronger contrast over bright pages.",
          comment: "Panel appearance override tooltip"
        )))
      }

      Settings.Section(label: { Text("PopupAt", tableName: "AppearanceSettings") }) {
        VStack(alignment: .leading, spacing: 8) {
          HStack {
            Picker("", selection: $popupAt) {
              ForEach(PopupPosition.allCases) { position in
                if position == .center || position == .lastPosition, screens.count > 1 {
                  screenPicker(for: position)
                } else {
                  Text(position.description)
                    .disabled(position == .statusItem && !showInStatusBar)
                }
              }
            }
            .labelsHidden()
            .frame(width: 141, alignment: .leading)
            .help(Text("PopupAtTooltip", tableName: "AppearanceSettings"))

            if popupAt == .lastPosition {
              Button {
                _windowPosition.reset()
              } label: {
                Image(systemName: "arrow.uturn.backward.circle.fill")
                  .imageScale(.large)
              }
              .buttonStyle(.borderless)
              .help(Text("PopupAtLastLocationReset", tableName: "AppearanceSettings"))
              .disabled(windowPosition == _windowPosition.defaultValue)
              .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.85)))
            }
          }
          .animation(Motion.snappy(reduceMotion: reduceMotion), value: popupAt == .lastPosition)

          HStack(spacing: 8) {
            Text(verbatim: NSLocalizedString(
              "WindowMaxHeight",
              tableName: "AppearanceSettings",
              bundle: .main,
              value: "Max height",
              comment: "Maximum popup window height label"
            ))
            .controlSize(.small)
            .foregroundStyle(.secondary)

            TextField("", value: windowMaxHeightBinding, formatter: windowMaxHeightFormatter)
              .frame(width: 68)
              .help(Text(verbatim: NSLocalizedString(
                "WindowMaxHeightTooltip",
                tableName: "AppearanceSettings",
                bundle: .main,
                value: "Maximum height of the floating panel in points (240–1600). You can also drag the bottom edge directly.",
                comment: "Maximum popup window height tooltip"
              )))

            Stepper("", value: windowMaxHeightBinding, in: 240...1_600, step: 40)
              .labelsHidden()

            Text("pt")
              .controlSize(.small)
              .foregroundStyle(.secondary)

            Button {
              _windowSize.reset()
              AppState.shared.popup.needsResize = true
            } label: {
              Image(systemName: "arrow.uturn.backward.circle.fill")
                .imageScale(.medium)
            }
            .buttonStyle(.borderless)
            .help(Text(verbatim: NSLocalizedString(
              "WindowSizeReset",
              tableName: "AppearanceSettings",
              bundle: .main,
              value: "Reset window size",
              comment: "Reset window size button tooltip"
            )))
            .disabled(windowSize == _windowSize.defaultValue)
          }
        }
      }

      Settings.Section(label: { Text("PinTo", tableName: "AppearanceSettings") }) {
        Picker("", selection: $pinTo) {
          ForEach(PinsPosition.allCases) { position in
            Text(position.description)
          }
        }
        .labelsHidden()
        .frame(width: 141, alignment: .leading)
        .help(Text("PinToTooltip", tableName: "AppearanceSettings"))
      }

      Settings.Section(label: { Text("ImageHeight", tableName: "AppearanceSettings") }) {
        HStack {
          TextField("", value: $imageHeight, formatter: imageHeightFormatter)
            .frame(width: 120)
            .help(Text("ImageHeightTooltip", tableName: "AppearanceSettings"))
          Stepper("", value: $imageHeight, in: 1...200)
            .labelsHidden()
        }
      }

      Settings.Section(title: "") {
        Defaults.Toggle(key: .openPreviewAutomatically) {
          Text("OpenPreviewAutomatically", tableName: "AppearanceSettings")
        }
      }

      Settings.Section(label: { Text("PreviewDelay", tableName: "AppearanceSettings") }) {
        HStack {
          TextField("", value: $previewDelay, formatter: previewDelayFormatter)
            .frame(width: 120)
            .help(Text("PreviewDelayTooltip", tableName: "AppearanceSettings"))
          Stepper("", value: $previewDelay, in: 200...100_000)
            .labelsHidden()
        }
        .disabled(!openPreviewAutomatically)
      }

      Settings.Section(
        bottomDivider: true,
        label: { Text("HighlightMatches", tableName: "AppearanceSettings") }
      ) {
        Picker("", selection: $highlightMatch) {
          ForEach(HighlightMatch.allCases) { match in
            Text(match.description)
          }
        }
        .labelsHidden()
        .frame(width: 141, alignment: .leading)
        .help(Text("HighlightMatchesTooltip", tableName: "AppearanceSettings"))
      }

      Settings.Section(title: "") {
        Defaults.Toggle(key: .showSpecialSymbols) {
          Text("ShowSpecialSymbols", tableName: "AppearanceSettings")
        }
        .help(Text("ShowSpecialSymbolsTooltip", tableName: "AppearanceSettings"))

        HStack {
          Defaults.Toggle(key: .showInStatusBar) {
            Text("ShowMenuIcon", tableName: "AppearanceSettings")
          }

          Picker("", selection: $menuIcon) {
            ForEach(MenuIcon.allCases) { icon in
              Image(nsImage: icon.image)
            }
          }
          .labelsHidden()
          .scaledToFit()
          .disabled(!showInStatusBar)
          .controlSize(.small)
        }

        Defaults.Toggle(key: .showRecentCopyInMenuBar) {
          Text("ShowRecentCopyInMenuBar", tableName: "AppearanceSettings")
        }
        .disabled(!showInStatusBar)
        HStack {
          Defaults.Toggle(key: .showSearch) {
            Text("ShowSearchField", tableName: "AppearanceSettings")
          }

          Picker("", selection: $searchVisibility) {
            ForEach(SearchVisibility.allCases) { type in
              Text(type.description)
            }
          }
          .labelsHidden()
          .scaledToFit()
          .disabled(!showSearch)
          .controlSize(.small)
        }
        Defaults.Toggle(key: .showTitle) {
          Text("ShowWindowTitle", tableName: "AppearanceSettings")
        }
        Defaults.Toggle(key: .showApplicationIcons) {
          Text("ShowApplicationIcons", tableName: "AppearanceSettings")
        }
        Defaults.Toggle(key: .showHexColorSwatch) {
          Text("ShowHexColorSwatch", tableName: "AppearanceSettings")
        }
        .help(Text("ShowHexColorSwatchTooltip", tableName: "AppearanceSettings"))

      }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
      screens = NSScreen.screens
    }
    .onChange(of: showInStatusBar) { _, isVisible in
      guard !isVisible else { return }

      // ClipGlass has no Dock icon, so never allow the last regular entry
      // point to disappear.
      if KeyboardShortcuts.Name.popup.shortcut == nil {
        showInStatusBar = true
        NSSound.beep()
        return
      }

      showRecentCopyInMenuBar = false
      if popupAt == .statusItem {
        popupAt = .cursor
      }
    }
  }

  @ViewBuilder
  private func screenPicker(for position: PopupPosition) -> some View {
    let screenBinding: Binding<Int> = Binding {
      return popupScreen
    } set: {
      popupScreen = $0
      popupAt = position
    }

    Picker(selection: screenBinding) {
      Text(labelForScreen(index: 0))
        .tag(0)

      ForEach(screens.indices, id: \.self) { index in
        Text(labelForScreen(index: index + 1))
          .tag(index + 1)
      }
    } label: {
      if popupAt == position {
        Text("\(position.description) (\(labelForScreen(index: popupScreen)))")
      } else {
        Text(position.description)
      }
    }
  }

  private func labelForScreen(index screenIndex: Int) -> String {
    switch screenIndex {
    case 0:
      return String(localized: "ActiveScreen", table: "AppearanceSettings")
    case _:
      return screens[screenIndex - 1].localizedName
    }
  }
}

#Preview {
  AppearanceSettingsPane()
    .environment(\.locale, .init(identifier: "en"))
}
