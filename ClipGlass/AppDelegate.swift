import Defaults
import KeyboardShortcuts
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
  var panel: FloatingPanel<ContentView>!

  @objc
  private lazy var statusItem: NSStatusItem = {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    statusItem.behavior = .removalAllowed
    statusItem.button?.action = #selector(performStatusItemClick)
    statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    statusItem.button?.image = Defaults[.menuIcon].image
    statusItem.button?.imagePosition = .imageLeft
    statusItem.button?.target = self
    return statusItem
  }()

  private var isStatusItemDisabled: Bool {
    Defaults[.ignoreEvents] || Defaults[.enabledPasteboardTypes].isEmpty
  }

  private var statusItemVisibilityObserver: NSKeyValueObservation?

  func applicationWillFinishLaunching(_ notification: Notification) { // swiftlint:disable:this function_body_length
    // Snapshot the initial language override before any settings view can mutate UserDefaults.
    _ = AppLanguage.launchedLanguage

    if let storageError = Storage.shared.initializationError,
       !presentStorageFailure(storageError) {
      NSApp.terminate(nil)
      return
    }

    // Bridge FloatingPanel via AppDelegate.
    AppState.shared.appDelegate = self

    Clipboard.shared.onNewCopy { History.shared.add($0) }
    Clipboard.shared.start()

    Task {
      for await _ in Defaults.updates(.clipboardCheckInterval, initial: false) {
        Clipboard.shared.restart()
      }
    }

    // Create and configure the menu bar item synchronously during launch so it
    // never waits on an async Task turn to appear.
    statusItem.isVisible = Defaults[.showInStatusBar]

    statusItemVisibilityObserver = observe(\.statusItem.isVisible, options: .new) { _, change in
      if let newValue = change.newValue, Defaults[.showInStatusBar] != newValue {
        Defaults[.showInStatusBar] = newValue
      }
    }

    Task { @MainActor in
      for await value in Defaults.updates(.showInStatusBar, initial: false) {
        statusItem.isVisible = value
      }
    }

    Task {
      for await value in Defaults.updates(.menuIcon, initial: false) {
        statusItem.button?.image = value.image
      }
    }

    synchronizeMenuIconText()
    Task {
      for await value in Defaults.updates(.showRecentCopyInMenuBar) {
        if value {
          statusItem.button?.title = AppState.shared.menuIconText
        } else {
          statusItem.button?.title = ""
        }
      }
    }

    Task {
      for await _ in Defaults.updates(.ignoreEvents) {
        statusItem.button?.appearsDisabled = isStatusItemDisabled
      }
    }

    Task {
      for await _ in Defaults.updates(.enabledPasteboardTypes) {
        statusItem.button?.appearsDisabled = isStatusItemDisabled
      }
    }
  }

  func applicationDidFinishLaunching(_ aNotification: Notification) {
    migrateUserDefaults()
    disableUnusedGlobalHotkeys()

    panel = FloatingPanel(
      contentRect: NSRect(origin: .zero, size: Defaults[.windowSize]),
      identifier: AppBrand.bundleIdentifier,
      statusBarButton: statusItem.button,
      onClose: { AppState.shared.popup.reset() }
    ) {
      ContentView()
    }

    if UserDefaults.standard.bool(forKey: AppLanguage.reopenGeneralSettingsOnLaunchKey) {
      UserDefaults.standard.removeObject(forKey: AppLanguage.reopenGeneralSettingsOnLaunchKey)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
        NSApp.activate(ignoringOtherApps: true)
        AppState.shared.openPreferences(pane: .general)
      }
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    panel.toggle(height: AppState.shared.popup.height)
    return true
  }

  func applicationWillTerminate(_ notification: Notification) {
    if AppLanguage.shouldClearHistoryOnTerminate(
      clearOnQuit: Defaults[.clearOnQuit],
      isRelaunching: AppState.shared.isRelaunching
    ) {
      AppState.shared.history.clear()
    }
  }
  
  private func ensureMigration(key: String, _ action: () -> ()) {
    if Defaults[.migrations][key] != true {
      action()
      Defaults[.migrations][key] = true
    }
  }

  private func migrateUserDefaults() {
    ensureMigration(key: "2026-09-21-popup-option-v") {
      KeyboardShortcuts.Name.popup.shortcut = KeyboardShortcuts.Shortcut(.v, modifiers: [.option])
    }
  }

  @objc
  @MainActor
  private func performStatusItemClick() {
    if let event = NSApp.currentEvent {
      let modifierFlags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

      if event.type == .rightMouseUp || modifierFlags.contains(.control) {
        presentStatusItemContextMenu()
        return
      }

      if modifierFlags.contains(.option) {
        if Defaults[.ignoreEvents] {
          AppState.shared.resumeRecording()
        } else {
          Defaults[.ignoreEvents] = true
          if modifierFlags.contains(.shift) {
            Defaults[.ignoreOnlyNextEvent] = true
          }
        }
        return
      }
    }

    panel.toggle(height: AppState.shared.popup.height, at: .statusItem)
  }

  @MainActor
  private func presentStatusItemContextMenu() {
    guard let button = statusItem.button else { return }

    let menu = NSMenu()
    if AppState.shared.isRecordingPaused {
      let resumeTitle: String
      if let remaining = AppState.shared.formattedPauseRemaining {
        let format = NSLocalizedString("resume_recording_remaining", bundle: .main, value: "Resume recording (%@)", comment: "Status menu resume with countdown")
        resumeTitle = String(format: format, remaining)
      } else {
        resumeTitle = NSLocalizedString("resume_recording", bundle: .main, value: "Resume recording", comment: "Status menu resume")
      }
      let resumeItem = NSMenuItem(title: resumeTitle, action: #selector(resumeRecordingFromMenu), keyEquivalent: "")
      resumeItem.target = self
      menu.addItem(resumeItem)
    } else {
      let pause5 = NSMenuItem(
        title: NSLocalizedString("pause_5_min_menu", bundle: .main, value: "Pause for 5 minutes", comment: "Pause 5 minutes"),
        action: #selector(pauseFor5Minutes),
        keyEquivalent: ""
      )
      pause5.target = self
      menu.addItem(pause5)

      let pause15 = NSMenuItem(
        title: NSLocalizedString("pause_15_min_menu", bundle: .main, value: "Pause for 15 minutes", comment: "Pause 15 minutes"),
        action: #selector(pauseFor15Minutes),
        keyEquivalent: ""
      )
      pause15.target = self
      menu.addItem(pause15)

      let pauseIndefinite = NSMenuItem(
        title: NSLocalizedString("pause_indefinitely_menu", bundle: .main, value: "Pause until resumed", comment: "Pause indefinitely"),
        action: #selector(pauseIndefinitely),
        keyEquivalent: ""
      )
      pauseIndefinite.target = self
      menu.addItem(pauseIndefinite)
    }

    menu.addItem(.separator())

    let prefsItem = NSMenuItem(
      title: NSLocalizedString("preferences", bundle: .main, value: "Settings…", comment: "Settings menu item"),
      action: #selector(openPreferencesFromMenu),
      keyEquivalent: ","
    )
    prefsItem.target = self
    menu.addItem(prefsItem)

    let quitItem = NSMenuItem(
      title: NSLocalizedString("quit", bundle: .main, value: "Quit", comment: "Quit menu item"),
      action: #selector(quitFromMenu),
      keyEquivalent: "q"
    )
    quitItem.target = self
    menu.addItem(quitItem)

    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
  }

  @objc @MainActor private func pauseFor5Minutes() {
    AppState.shared.pauseRecording(for: 5 * 60)
  }

  @objc @MainActor private func pauseFor15Minutes() {
    AppState.shared.pauseRecording(for: 15 * 60)
  }

  @objc @MainActor private func pauseIndefinitely() {
    AppState.shared.pauseRecording(for: nil)
  }

  @objc @MainActor private func resumeRecordingFromMenu() {
    AppState.shared.resumeRecording()
  }

  @objc @MainActor private func openPreferencesFromMenu() {
    AppState.shared.openPreferences()
  }

  @objc private func quitFromMenu() {
    AppState.shared.quit()
  }

  private func synchronizeMenuIconText() {
    _ = withObservationTracking {
      AppState.shared.menuIconText
    } onChange: {
      DispatchQueue.main.async {
        if Defaults[.showRecentCopyInMenuBar] {
          self.statusItem.button?.title = AppState.shared.menuIconText
        }
        self.synchronizeMenuIconText()
      }
    }
  }

  private func disableUnusedGlobalHotkeys() {
    let names: [KeyboardShortcuts.Name] = [.delete, .pin, .togglePreview]
    KeyboardShortcuts.disable(names)

    NotificationCenter.default.addObserver(
      forName: Notification.Name("KeyboardShortcuts_shortcutByNameDidChange"),
      object: nil,
      queue: nil
    ) { notification in
      if let name = notification.userInfo?["name"] as? KeyboardShortcuts.Name, names.contains(name) {
        KeyboardShortcuts.disable(name)
      }
    }
  }

  private func presentStorageFailure(_ error: Error) -> Bool {
    let alert = NSAlert()
    alert.alertStyle = .critical
    alert.messageText = NSLocalizedString(
      "storage_open_failure_title",
      bundle: .main,
      value: "Clipboard history could not be opened",
      comment: "Storage failure title"
    )
    let format = NSLocalizedString(
      "storage_open_failure_message",
      bundle: .main,
      value: "Your existing database was not changed. You can quit and repair it, or continue with a temporary history that will not be saved.\n\n%@",
      comment: "Storage failure message"
    )
    alert.informativeText = String(format: format, error.localizedDescription)
    alert.addButton(withTitle: NSLocalizedString(
      "storage_open_failure_quit",
      bundle: .main,
      value: "Quit",
      comment: "Storage failure quit button"
    ))
    alert.addButton(withTitle: NSLocalizedString(
      "storage_open_failure_continue",
      bundle: .main,
      value: "Continue Temporarily",
      comment: "Storage failure continue button"
    ))
    return alert.runModal() == .alertSecondButtonReturn
  }
}
