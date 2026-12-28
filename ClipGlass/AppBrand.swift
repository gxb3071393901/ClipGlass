import Foundation

enum AppBrand {
  static var displayName: String {
    return Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
      ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
      ?? "Clipboard"
  }

  static var bundleIdentifier: String {
    return Bundle.main.bundleIdentifier ?? "local.personal.clipglass"
  }

  static var dataDirectoryName: String {
    return Bundle.main.object(forInfoDictionaryKey: "AppDataDirectory") as? String
      ?? displayName
  }
}
