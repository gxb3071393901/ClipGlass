import Foundation

enum AppIntentError: Swift.Error, CustomLocalizedStringResourceConvertible {
  case notFound

  var localizedStringResource: LocalizedStringResource {
    switch self {
    case .notFound: return "Clipboard item not found"
    }
  }
}

enum ClipboardItemPosition {
  static func index(for number: Int, itemCount: Int) throws -> Int {
    guard number > 0 else {
      throw AppIntentError.notFound
    }

    let index = number - 1
    guard index < itemCount else {
      throw AppIntentError.notFound
    }

    return index
  }
}
