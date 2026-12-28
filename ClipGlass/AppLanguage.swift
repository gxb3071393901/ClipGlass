import Foundation

enum AppLanguage: String, CaseIterable, Identifiable, Equatable {
  case system
  case simplifiedChinese = "zh-Hans"
  case english = "en"

  static let appleLanguagesKey = "AppleLanguages"
  static let reopenGeneralSettingsOnLaunchKey = "ClipGlassReopenGeneralSettingsOnLaunch"

  /// Language preference captured when the current process launched.
  /// Used to detect whether the user selected a different language that requires a restart.
  static let launchedLanguage: AppLanguage = current()

  var id: Self { self }

  /// Label displayed in the language picker.
  /// Named languages always use their own endonym so users can easily switch back
  /// regardless of the active interface language.
  var displayName: String {
    switch self {
    case .system:
      return NSLocalizedString(
        "LanguageSystem",
        tableName: "GeneralSettings",
        bundle: .main,
        value: "Follow System",
        comment: "Follow macOS system language option"
      )
    case .simplifiedChinese:
      return "简体中文"
    case .english:
      return "English"
    }
  }

  /// Resolves the app-level language override without falling back to macOS NSGlobalDomain.
  static func current(
    userDefaults: UserDefaults = .standard,
    domainName: String? = Bundle.main.bundleIdentifier
  ) -> AppLanguage {
    let effectiveDomain = domainName ?? AppBrand.bundleIdentifier
    let persistedLanguages = userDefaults.persistentDomain(forName: effectiveDomain)?[appleLanguagesKey] as? [String]
    return resolve(from: persistedLanguages)
  }

  static func resolve(from languages: [String]?) -> AppLanguage {
    guard let first = languages?.first?.trimmingCharacters(in: .whitespacesAndNewlines),
          !first.isEmpty else {
      return .system
    }

    let normalized = first
      .lowercased()
      .replacingOccurrences(of: "_", with: "-")

    if normalized == "zh-hans" || normalized.hasPrefix("zh-hans-")
      || normalized == "zh-cn" || normalized.hasPrefix("zh-cn-") {
      return .simplifiedChinese
    }

    if normalized == "en" || normalized.hasPrefix("en-") {
      return .english
    }

    return .system
  }

  func apply(to userDefaults: UserDefaults = .standard) {
    switch self {
    case .system:
      userDefaults.removeObject(forKey: Self.appleLanguagesKey)
    case .simplifiedChinese:
      userDefaults.set([Self.simplifiedChinese.rawValue], forKey: Self.appleLanguagesKey)
    case .english:
      userDefaults.set([Self.english.rawValue], forKey: Self.appleLanguagesKey)
    }
    userDefaults.synchronize()
  }

  /// Prevents "Clear on quit" from wiping clipboard history during an intentional relaunch.
  static func shouldClearHistoryOnTerminate(clearOnQuit: Bool, isRelaunching: Bool) -> Bool {
    clearOnQuit && !isRelaunching
  }
}
