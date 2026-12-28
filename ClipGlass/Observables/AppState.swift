import AppKit
import Defaults
import Foundation
import Settings
import SwiftUI

enum HistoryClearScope: Equatable {
  case unpinned
  case all
}

@Observable
class AppState: Sendable {
  static let shared = AppState(history: History.shared)

  let multiSelectionEnabled = true

  var appDelegate: AppDelegate?
  var popup: Popup
  var history: History
  var navigator: NavigationManager
  var preview: SlideoutController
  var pendingHistoryClear: HistoryClearScope? = nil

  // Timed pause state
  var pauseUntil: Date? = nil
  var pauseRemainingSeconds: Int = 0

  // Accessibility trust status for automatic paste
  var accessibilityAllowed: Bool = Accessibility.allowed

  // Preview inline editing & quick actions state
  var editingPreviewItemID: UUID? = nil
  var isQuickActionsPresented: Bool = false

  var isEditingPreview: Bool {
    editingPreviewItemID != nil
  }

  var isRecordingPaused: Bool {
    Defaults[.ignoreEvents] || pauseUntil != nil
  }

  var formattedPauseRemaining: String? {
    guard pauseUntil != nil, pauseRemainingSeconds > 0 else { return nil }
    let minutes = pauseRemainingSeconds / 60
    let seconds = pauseRemainingSeconds % 60
    return String(format: "%d:%02d", minutes, seconds)
  }

  @ObservationIgnored
  private var pauseCountdownTask: Task<Void, Never>?

  @ObservationIgnored
  private var ignoreEventsObserverTask: Task<Void, Never>?

  @ObservationIgnored
  private var accessibilityPollTask: Task<Void, Never>?

  @ObservationIgnored
  var isRelaunching: Bool = false

  var searchVisible: Bool {
    if !Defaults[.showSearch] { return false }
    switch Defaults[.searchVisibility] {
    case .always: return true
    case .duringSearch: return !history.searchQuery.isEmpty
    }
  }

  var menuIconText: String {
    var title = history.unpinnedItems.first?.text.shortened(to: 100)
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    title.unicodeScalars.removeAll(where: CharacterSet.newlines.contains)
    return title.shortened(to: 20)
  }

  private let about = About()
  private var settingsWindowController: SettingsWindowController?

  init(history: History) {
    self.history = history
    popup = Popup()
    navigator = NavigationManager(history: history)
    preview = SlideoutController(
      onContentResize: { contentWidth in
        Defaults[.windowSize].width = contentWidth
      },
      onSlideoutResize: { previewWidth in
        Defaults[.previewWidth] = previewWidth
      })
    preview.contentWidth = Defaults[.windowSize].width
    preview.slideoutWidth = Defaults[.previewWidth]

    ignoreEventsObserverTask = Task { @MainActor [weak self] in
      for await ignored in Defaults.updates(.ignoreEvents, initial: false) {
        if !ignored {
          self?.clearPauseTimerState()
        }
      }
    }
  }

  deinit {
    pauseCountdownTask?.cancel()
    ignoreEventsObserverTask?.cancel()
    accessibilityPollTask?.cancel()
  }

  @MainActor
  func refreshAccessibilityStatus() {
    let allowed = Accessibility.allowed
    if accessibilityAllowed != allowed {
      accessibilityAllowed = allowed
    }
  }

  @MainActor
  func requestAccessibilityAccess() {
    _ = Accessibility.check(prompt: true)
    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
      NSWorkspace.shared.open(url)
    }

    accessibilityPollTask?.cancel()
    accessibilityPollTask = Task { @MainActor [weak self] in
      for _ in 0..<60 {
        guard !Task.isCancelled, let self else { return }
        self.refreshAccessibilityStatus()
        if self.accessibilityAllowed { return }
        try? await Task.sleep(for: .seconds(1))
      }
    }
  }

  private func clearPauseTimerState() {
    pauseCountdownTask?.cancel()
    pauseCountdownTask = nil
    pauseUntil = nil
    pauseRemainingSeconds = 0
  }

  @MainActor
  func pauseRecording(for duration: TimeInterval?) {
    clearPauseTimerState()
    Defaults[.ignoreOnlyNextEvent] = false
    Defaults[.ignoreEvents] = true

    guard let duration, duration > 0 else {
      return
    }

    let deadline = Date.now.addingTimeInterval(duration)
    pauseUntil = deadline
    pauseRemainingSeconds = max(1, Int(ceil(duration)))

    pauseCountdownTask = Task { @MainActor [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1))
        guard !Task.isCancelled, let self, let target = self.pauseUntil else { return }
        let remaining = Int(ceil(target.timeIntervalSinceNow))
        if remaining <= 0 {
          self.resumeRecording()
          return
        }
        self.pauseRemainingSeconds = remaining
      }
    }
  }

  @MainActor
  func resumeRecording() {
    clearPauseTimerState()
    Defaults[.ignoreOnlyNextEvent] = false
    Defaults[.ignoreEvents] = false
  }

  @MainActor
  func startEditingSelectedItem() {
    guard let item = navigator.leadHistoryItem, item.canEditText else { return }
    if !preview.state.isOpen {
      preview.togglePreview(trigger: .manual)
    }
    editingPreviewItemID = item.id
  }

  @MainActor
  func stopEditingPreview() {
    editingPreviewItemID = nil
  }

  @MainActor
  func openQuickActions() {
    guard navigator.leadHistoryItem != nil else { return }
    if !preview.state.isOpen {
      preview.togglePreview(trigger: .manual)
    }
    isQuickActionsPresented = true
  }

  @MainActor
  func openURL(_ url: URL) {
    popup.close(animated: false)
    NSWorkspace.shared.open(url)
  }

  @MainActor
  func revealInFinder(_ item: HistoryItemDecorator) {
    let urls = item.item.fileURLs
    guard !urls.isEmpty else { return }
    popup.close(animated: false)
    NSWorkspace.shared.activateFileViewerSelecting(urls)
  }

  @MainActor
  func saveImageAsPNG(_ item: HistoryItemDecorator) {
    guard let pngData = item.exportImagePNGData() else {
      NSSound.beep()
      return
    }
    popup.close(animated: false)

    let savePanel = NSSavePanel()
    savePanel.allowedContentTypes = [.png]
    savePanel.canCreateDirectories = true
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyyMMdd-HHmmss"
    savePanel.nameFieldStringValue = "ClipGlass-\(formatter.string(from: .now)).png"

    NSApp.activate(ignoringOtherApps: true)
    if savePanel.runModal() == .OK, let url = savePanel.url {
      do {
        try pngData.write(to: url, options: .atomic)
      } catch {
        NSSound.beep()
      }
    }
  }

  @MainActor
  func select() {
    if !navigator.selection.isEmpty {
      if navigator.isMultiSelectInProgress {
        navigator.isManualMultiSelect = false
        history.startPasteStack(selection: &navigator.selection)
      } else {
        history.select(navigator.selection.first)
      }
    } else {
      guard !history.searchQuery.isEmpty else { return }
      Clipboard.shared.copyInApp(history.searchQuery)
      history.searchQuery = ""
    }
  }

  @MainActor
  func requestHistoryClear(_ scope: HistoryClearScope) {
    let isSuppressed = switch scope {
    case .unpinned:
      Defaults[.suppressClearUnpinnedAlert] || Defaults[.suppressClearAlert]
    case .all:
      Defaults[.suppressClearAllAlert]
    }

    if isSuppressed {
      clearHistory(scope)
    } else {
      pendingHistoryClear = scope
    }
  }

  @MainActor
  func confirmHistoryClear() {
    guard let pendingHistoryClear else { return }
    self.pendingHistoryClear = nil
    clearHistory(pendingHistoryClear)
  }

  func cancelHistoryClear() {
    pendingHistoryClear = nil
  }

  @MainActor
  private func clearHistory(_ scope: HistoryClearScope) {
    switch scope {
    case .unpinned:
      history.clear()
    case .all:
      history.clearAll()
    }
  }

  @MainActor
  func togglePin() {
    Motion.withSnappyAnimation {
      navigator.selection.forEach { _, item in
        history.togglePin(item)
      }
    }
  }

  @MainActor
  func removePasteStack() {
    Motion.withSnappyAnimation {
      history.interruptPasteStack()
      navigator.highlightFirst()
    }
  }

  @MainActor
  func deleteSelection() {
    guard let leadItem = navigator.leadHistoryItem else { return }
    let nextUnselectedItem = history.visibleItems.nearest(to: leadItem) { !$0.isSelected }

    Motion.withSnappyAnimation {
      navigator.selection.forEach { _, item in
        history.delete(item)
      }
      navigator.select(item: nextUnselectedItem)
    }
  }

  func openAbout() {
    about.openAbout()
  }

  @MainActor
  func openPreferences(pane: SettingsPaneIdentifier? = nil) { // swiftlint:disable:this function_body_length
    if settingsWindowController == nil {
      settingsWindowController = SettingsWindowController(
        panes: [
          Settings.Pane(
            identifier: Settings.PaneIdentifier.general,
            title: NSLocalizedString("Title", tableName: "GeneralSettings", comment: ""),
            toolbarIcon: NSImage.gearshape!
          ) {
            GeneralSettingsPane()
          },
          Settings.Pane(
            identifier: Settings.PaneIdentifier.storage,
            title: NSLocalizedString("Title", tableName: "StorageSettings", comment: ""),
            toolbarIcon: NSImage.externaldrive!
          ) {
            StorageSettingsPane()
          },
          Settings.Pane(
            identifier: Settings.PaneIdentifier.appearance,
            title: NSLocalizedString("Title", tableName: "AppearanceSettings", comment: ""),
            toolbarIcon: NSImage.paintpalette!
          ) {
            AppearanceSettingsPane()
          },
          Settings.Pane(
            identifier: Settings.PaneIdentifier.pins,
            title: NSLocalizedString("Title", tableName: "PinsSettings", comment: ""),
            toolbarIcon: NSImage.pincircle!
          ) {
            PinsSettingsPane()
              .environment(self)
              .modelContainer(Storage.shared.container)
          },
          Settings.Pane(
            identifier: Settings.PaneIdentifier.ignore,
            title: NSLocalizedString("Title", tableName: "IgnoreSettings", comment: ""),
            toolbarIcon: NSImage.nosign!
          ) {
            IgnoreSettingsPane()
          },
          Settings.Pane(
            identifier: Settings.PaneIdentifier.advanced,
            title: NSLocalizedString("Title", tableName: "AdvancedSettings", comment: ""),
            toolbarIcon: NSImage.gearshape2!
          ) {
            AdvancedSettingsPane()
          }
        ]
      )
    }
    settingsWindowController?.show(pane: pane)
    settingsWindowController?.window?.orderFrontRegardless()
  }

  @MainActor
  func relaunch(reopeningGeneralSettings: Bool = false, completion: ((Bool) -> Void)? = nil) {
    guard !isRelaunching else { return }
    isRelaunching = true

    if reopeningGeneralSettings {
      UserDefaults.standard.set(true, forKey: AppLanguage.reopenGeneralSettingsOnLaunchKey)
      UserDefaults.standard.synchronize()
    }

    popup.close(animated: false)

    let configuration = NSWorkspace.OpenConfiguration()
    configuration.createsNewApplicationInstance = true
    configuration.activates = true

    NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { [weak self] _, error in
      DispatchQueue.main.async {
        guard let self else { return }
        if error == nil {
          Clipboard.shared.stop()
          self.popup.deinitEventsMonitor()
          self.settingsWindowController?.close()
          completion?(true)
          NSApp.terminate(nil)
        } else {
          self.isRelaunching = false
          if reopeningGeneralSettings {
            UserDefaults.standard.removeObject(forKey: AppLanguage.reopenGeneralSettingsOnLaunchKey)
          }
          completion?(false)
        }
      }
    }
  }

  func quit() {
    NSApp.terminate(self)
  }
}
