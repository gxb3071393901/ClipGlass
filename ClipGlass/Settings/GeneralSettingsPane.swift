import SwiftUI
import Defaults
import KeyboardShortcuts
import LaunchAtLogin
import Settings

struct GeneralSettingsPane: View {
  private let notificationsURL = URL(
    string: "x-apple.systempreferences:com.apple.preference.notifications?id=\(Bundle.main.bundleIdentifier ?? "")"
  )

  @Default(.searchMode) private var searchMode
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var copyModifier = HistoryItemAction.copy.modifierFlags.description
  @State private var pasteModifier = HistoryItemAction.paste.modifierFlags.description
  @State private var pasteWithoutFormatting = HistoryItemAction.pasteWithoutFormatting.modifierFlags.description
  @State private var shortcutConflict: String?
  @State private var appState = AppState.shared

  private var accessibilityAllowed: Bool {
    appState.accessibilityAllowed
  }

  var body: some View {
    Settings.Container(contentWidth: 450) {
      Settings.Section(title: "", bottomDivider: true) {
        LaunchAtLogin.Toggle {
          Text("LaunchAtLogin", tableName: "GeneralSettings")
        }
      }

      Settings.Section(label: { Text("Open", tableName: "GeneralSettings") }) {
        KeyboardShortcuts.Recorder(for: .popup, onChange: { newShortcut in
          guard validateShortcut(newShortcut, for: .popup) else { return }
          if newShortcut == nil {
            // No shortcut is recorded. Remove keys monitor
            AppState.shared.popup.deinitEventsMonitor()
            // A menu-bar-only app must always keep at least one entry point.
            if !Defaults[.showInStatusBar] {
              Defaults[.showInStatusBar] = true
            }
          } else {
            // User is using shortcut. Ensure keys monitor is initialized
            AppState.shared.popup.initEventsMonitor()
          }
        })
          .help(Text("OpenTooltip", tableName: "GeneralSettings"))
      }

      Settings.Section(label: { Text("Pin", tableName: "GeneralSettings") }) {
        KeyboardShortcuts.Recorder(for: .pin, onChange: { newShortcut in
          _ = validateShortcut(newShortcut, for: .pin)
        })
          .help(Text("PinTooltip", tableName: "GeneralSettings"))
      }
      Settings.Section(label: { Text("Delete", tableName: "GeneralSettings") }
      ) {
        KeyboardShortcuts.Recorder(for: .delete, onChange: { newShortcut in
          _ = validateShortcut(newShortcut, for: .delete)
        })
          .help(Text("DeleteTooltip", tableName: "GeneralSettings"))
      }
      Settings.Section(
        bottomDivider: true,
        label: { Text("ShowPreview", tableName: "GeneralSettings") }
      ) {
        VStack(alignment: .leading, spacing: 4) {
          KeyboardShortcuts.Recorder(for: .togglePreview, onChange: { newShortcut in
            _ = validateShortcut(newShortcut, for: .togglePreview)
          })
          .help(Text("ShowPreviewTooltip", tableName: "GeneralSettings"))

          if let shortcutConflict {
            Label(shortcutConflict, systemImage: "exclamationmark.triangle.fill")
              .font(.caption)
              .foregroundStyle(.orange)
              .fixedSize(horizontal: false, vertical: true)
              .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
          }
        }
        .animation(Motion.snappy(reduceMotion: reduceMotion), value: shortcutConflict)
      }

      Settings.Section(
        bottomDivider: true,
        label: { Text("Search", tableName: "GeneralSettings") }
      ) {
        Picker("", selection: $searchMode) {
          ForEach(Search.Mode.allCases) { mode in
            Text(mode.description)
          }
        }
        .labelsHidden()
        .frame(width: 180, alignment: .leading)
      }

      Settings.Section(
        bottomDivider: true,
        label: { Text("Behavior", tableName: "GeneralSettings") }
      ) {
        Defaults.Toggle(key: .pasteByDefault) {
          Text("PasteAutomatically", tableName: "GeneralSettings")
        }
        .onChange(refreshModifiers)
        .fixedSize()

        HStack(spacing: 6) {
          Image(systemName: accessibilityAllowed ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
            .foregroundStyle(accessibilityAllowed ? .green : .orange)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)

          Text(
            accessibilityAllowed ? "AccessibilityGranted" : "AccessibilityRequired",
            tableName: "GeneralSettings"
          )
          .font(.caption)
          .foregroundStyle(.secondary)

          if !accessibilityAllowed {
            Button {
              appState.requestAccessibilityAccess()
            } label: {
              Label {
                Text("GrantAccessibility", tableName: "GeneralSettings")
              } icon: {
                Image(systemName: "hand.raised.fill")
              }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.94)))
          }
        }
        .animation(Motion.snappy(reduceMotion: reduceMotion), value: accessibilityAllowed)

        if !accessibilityAllowed {
          Text(verbatim: NSLocalizedString(
            "AccessibilityReaddHint",
            tableName: "GeneralSettings",
            bundle: .main,
            value: "After a local rebuild, remove any stale ClipGlass entry with “−” and re-add it with “+”.",
            comment: "Hint for refreshing local build Accessibility permission"
          ))
          .fixedSize(horizontal: false, vertical: true)
          .foregroundStyle(.secondary)
          .controlSize(.small)
        }

        Defaults.Toggle(key: .removeFormattingByDefault) {
          Text("PasteWithoutFormatting", tableName: "GeneralSettings")
        }
        .onChange(refreshModifiers)
        .fixedSize()

        Text(String(
          format: NSLocalizedString("Modifiers", tableName: "GeneralSettings", comment: ""),
          copyModifier, pasteModifier, pasteWithoutFormatting
        ))
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .controlSize(.small)
        .animation(Motion.microFade(reduceMotion: reduceMotion), value: "\(copyModifier)|\(pasteModifier)|\(pasteWithoutFormatting)")
      }

      Settings.Section(title: "") {
        HStack(spacing: 10) {
          Button {
            Notifier.authorize()
          } label: {
            Text("EnableNotifications", tableName: "GeneralSettings")
          }

          if let notificationsURL = notificationsURL {
            Link(destination: notificationsURL, label: {
              Text("NotificationsAndSounds", tableName: "GeneralSettings")
            })
          }
        }
      }
    }
    .onAppear {
      appState.refreshAccessibilityStatus()
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      appState.refreshAccessibilityStatus()
    }
  }

  private func refreshModifiers(_ sender: Sendable) {
    copyModifier = HistoryItemAction.copy.modifierFlags.description
    pasteModifier = HistoryItemAction.paste.modifierFlags.description
    pasteWithoutFormatting = HistoryItemAction.pasteWithoutFormatting.modifierFlags.description
  }

  @discardableResult
  private func validateShortcut(
    _ shortcut: KeyboardShortcuts.Shortcut?,
    for name: KeyboardShortcuts.Name
  ) -> Bool {
    guard let shortcut else {
      shortcutConflict = nil
      return true
    }

    let names: [KeyboardShortcuts.Name] = [.popup, .pin, .delete, .togglePreview]
    guard !names.contains(where: { $0 != name && $0.shortcut == shortcut }) else {
      name.shortcut = nil
      shortcutConflict = NSLocalizedString(
        "key_used_error",
        bundle: .main,
        value: "This shortcut is already used by another ClipGlass action.",
        comment: "Duplicate shortcut error"
      )
      if name == .popup {
        AppState.shared.popup.deinitEventsMonitor()
        Defaults[.showInStatusBar] = true
      }
      NSSound.beep()
      return false
    }

    shortcutConflict = nil
    return true
  }
}

#Preview {
  GeneralSettingsPane()
    .environment(\.locale, .init(identifier: "en"))
}
