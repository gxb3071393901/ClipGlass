import AppKit
import Defaults

enum MenuIcon: String, CaseIterable, Identifiable, Defaults.Serializable {
  case clipglass
  case clipboard
  case scissors
  case paperclip

  var id: Self { self }

  var image: NSImage {
    let symbolName: String
    switch self {
    case .clipglass:
      symbolName = "clipboard"
    case .clipboard:
      symbolName = "clipboard.fill"
    case .scissors:
      symbolName = "scissors"
    case .paperclip:
      symbolName = "paperclip"
    }

    return NSImage(
      systemSymbolName: symbolName,
      accessibilityDescription: AppBrand.displayName
    )!
  }
}
