import AppKit
import Defaults

struct StorageType {
  static let files = StorageType(types: [.fileURL])
  static let images = StorageType(types: [.png, .tiff, .jpeg, .heic])
  static let text = StorageType(types: [.html, .rtf, .string])
  static let all = StorageType(types: files.types + images.types + text.types)

  var types: [NSPasteboard.PasteboardType]
}

enum HistoryRetention: Int, CaseIterable, Identifiable, CustomStringConvertible, Defaults.Serializable {
  case forever = 0
  case oneHour = 3_600
  case oneDay = 86_400
  case oneWeek = 604_800
  case oneMonth = 2_592_000

  var id: Self { self }

  var interval: TimeInterval? {
    return self == .forever ? nil : TimeInterval(rawValue)
  }

  var description: String {
    let key: String
    let fallback: String
    switch self {
    case .forever:
      key = "RetentionForever"
      fallback = "Forever"
    case .oneHour:
      key = "Retention1Hour"
      fallback = "1 hour"
    case .oneDay:
      key = "Retention24Hours"
      fallback = "24 hours"
    case .oneWeek:
      key = "Retention7Days"
      fallback = "7 days"
    case .oneMonth:
      key = "Retention30Days"
      fallback = "30 days"
    }

    return NSLocalizedString(
      key,
      tableName: "StorageSettings",
      bundle: .main,
      value: fallback,
      comment: "Clipboard history retention period"
    )
  }
}

extension Defaults.Keys {
  static let clearOnQuit = Key<Bool>("clearOnQuit", default: false)
  static let clearSystemClipboard = Key<Bool>("clearSystemClipboard", default: false)
  static let clipboardCheckInterval = Key<Double>("clipboardCheckInterval", default: 0.5)
  static let enabledPasteboardTypes = Key<Set<NSPasteboard.PasteboardType>>(
    "enabledPasteboardTypes", default: Set(StorageType.all.types)
  )
  static let highlightMatch = Key<HighlightMatch>("highlightMatch", default: .bold)
  static let historyRetention = Key<HistoryRetention>("historyRetention", default: .forever)
  static let ignoreAllAppsExceptListed = Key<Bool>("ignoreAllAppsExceptListed", default: false)
  static let ignoreEvents = Key<Bool>("ignoreEvents", default: false)
  static let ignoreOnlyNextEvent = Key<Bool>("ignoreOnlyNextEvent", default: false)
  static let ignoreSensitiveContent = Key<Bool>("ignoreSensitiveContent", default: false)
  static let ignoreRegexp = Key<[String]>("ignoreRegexp", default: [])
  static let ignoredApps = Key<[String]>("ignoredApps", default: [])
  static let ignoredPasteboardTypes = Key<Set<String>>(
    "ignoredPasteboardTypes",
    default: Set([
      "Pasteboard generator type",
      "com.agilebits.onepassword",
      "com.typeit4me.clipping",
      "de.petermaurer.TransientPasteboardType",
      "net.antelle.keeweb"
    ])
  )
  static let imageMaxHeight = Key<Int>("imageMaxHeight", default: 40)
  static let menuIcon = Key<MenuIcon>("menuIcon", default: .clipglass)
  static let migrations = Key<[String: Bool]>("migrations", default: [:])
  static let pasteByDefault = Key<Bool>("pasteByDefault", default: false)
  static let pinTo = Key<PinsPosition>("pinTo", default: .top)
  static let popupPosition = Key<PopupPosition>("popupPosition", default: .cursor)
  static let popupScreen = Key<Int>("popupScreen", default: 0)
  static let openPreviewAutomatically = Key<Bool>("openPreviewAutomatically", default: true)
  static let previewDelay = Key<Int>("previewDelay", default: 1500)
  static let removeFormattingByDefault = Key<Bool>("removeFormattingByDefault", default: false)
  static let searchMode = Key<Search.Mode>("searchMode", default: .exact)
  static let showInStatusBar = Key<Bool>("showInStatusBar", default: true)
  static let showRecentCopyInMenuBar = Key<Bool>("showRecentCopyInMenuBar", default: false)
  static let showSearch = Key<Bool>("showSearch", default: true)
  static let searchVisibility = Key<SearchVisibility>("searchVisibility", default: .always)
  static let showSpecialSymbols = Key<Bool>("showSpecialSymbols", default: true)
  static let showTitle = Key<Bool>("showTitle", default: true)
  static let size = Key<Int>("historySize", default: 200)
  static let sortBy = Key<Sorter.By>("sortBy", default: .lastCopiedAt)
  // Keep the two destructive actions independent. The legacy key is retained
  // below so existing users who hid the warning for unpinned items keep their
  // preference without accidentally suppressing the more destructive action.
  static let suppressClearUnpinnedAlert = Key<Bool>("suppressClearUnpinnedAlert", default: false)
  static let suppressClearAllAlert = Key<Bool>("suppressClearAllAlert", default: false)
  static let suppressClearAlert = Key<Bool>("suppressClearAlert", default: false)
  static let windowSize = Key<NSSize>("windowSize", default: NSSize(width: 450, height: 800))
  static let windowPosition = Key<NSPoint>("windowPosition", default: NSPoint(x: 0.5, y: 0.8))
  static let windowMaterial = Key<WindowMaterial>("windowMaterial", default: .frosted)
  static let panelAppearance = Key<PanelAppearance>("panelAppearance", default: .system)
  static let glassFrostIntensity = Key<Double>("glassFrostIntensity", default: 0.5)
  static let showApplicationIcons = Key<Bool>("showApplicationIcons", default: false)
  static let showHexColorSwatch = Key<Bool>("showHexColorSwatch", default: true)
  static let previewWidth = Key<CGFloat>("previewWidth", default: 400)
}
