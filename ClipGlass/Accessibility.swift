import AppKit

struct Accessibility {
  static var allowed: Bool { AXIsProcessTrusted() }

  @discardableResult
  static func check(prompt: Bool = false) -> Bool {
    guard !allowed else {
      return true
    }

    guard prompt else {
      return false
    }

    let options = [
      kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
    ] as CFDictionary
    return AXIsProcessTrustedWithOptions(options)
  }
}
