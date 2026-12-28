import Foundation
import AppKit
import Sauce

@Observable
class PasteStack: Identifiable, Hashable {
  private static var listener: Any?

  static var isMonitoring: Bool {
    listener != nil
  }

  static func initializeIfNeeded() {
    guard listener == nil else { return }
    // Paste-stack setup must not repeatedly prompt for Accessibility access.
    // The user can grant it explicitly from Settings > General.
    guard Accessibility.check(prompt: false) else { return }

    var pasteDown: Bool = false
    listener = NSEvent.addGlobalMonitorForEvents(matching: [.keyUp, .keyDown]) { event in
      let expectedModifiers = KeyChord.pasteKeyModifiers.intersection(.deviceIndependentFlagsMask)
      let eventModifiers = event.modifierFlags
        .intersection(.deviceIndependentFlagsMask)
        .subtracting([.capsLock, .numericPad, .function])
      let expectedKeyCode = KeyboardLayout.current.commandSwitchesToQWERTY && expectedModifiers.contains(.command)
        ? KeyChord.pasteKey.QWERTYKeyCode
        : Sauce.shared.keyCode(for: KeyChord.pasteKey)

      switch event.type {
      case .keyDown:
        if event.keyCode == expectedKeyCode && eventModifiers == expectedModifiers {
          pasteDown = true
        }
      case .keyUp:
        if pasteDown && event.keyCode == expectedKeyCode {
          pasteDown = false
          AppState.shared.history.handlePasteStack()
        }
      default:
        break
      }
    }
  }

  static func stopMonitoring() {
    if let listener {
      NSEvent.removeMonitor(listener)
      self.listener = nil
    }
  }

  var id: UUID = UUID()
  var items: [HistoryItemDecorator] = []
  var modifierFlags: NSEvent.ModifierFlags

  init(items: [HistoryItemDecorator], modifierFlags: NSEvent.ModifierFlags) {
    self.items = items
    self.modifierFlags = modifierFlags
  }

  static func == (lhs: PasteStack, rhs: PasteStack) -> Bool {
    return lhs.id == rhs.id
      && lhs.items == rhs.items
      && lhs.modifierFlags.rawValue == rhs.modifierFlags.rawValue
  }

  func hash(into hasher: inout Hasher) {
    hasher.combine(id)
    hasher.combine(items)
    hasher.combine(modifierFlags.rawValue)
  }

}
