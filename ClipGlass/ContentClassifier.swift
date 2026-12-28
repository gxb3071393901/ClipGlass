import AppKit
import Foundation

enum ContentCategory: String, CaseIterable, Identifiable {
  case all
  case text
  case links
  case images
  case files

  var id: Self { self }

  var title: String {
    switch self {
    case .all:
      return NSLocalizedString("category_all", bundle: .main, value: "All", comment: "All clipboard items filter")
    case .text:
      return NSLocalizedString("category_text", bundle: .main, value: "Text", comment: "Text clipboard items filter")
    case .links:
      return NSLocalizedString("category_links", bundle: .main, value: "Links", comment: "Links clipboard items filter")
    case .images:
      return NSLocalizedString("category_images", bundle: .main, value: "Images", comment: "Images clipboard items filter")
    case .files:
      return NSLocalizedString("category_files", bundle: .main, value: "Files", comment: "Files clipboard items filter")
    }
  }

  var systemImage: String {
    switch self {
    case .all:
      return "tray.full"
    case .text:
      return "text.alignleft"
    case .links:
      return "link"
    case .images:
      return "photo"
    case .files:
      return "doc"
    }
  }

  func matches(_ item: HistoryItemDecorator) -> Bool {
    switch self {
    case .all:
      return true
    case .images:
      return item.hasImage
    case .files:
      return !item.hasImage && item.hasFiles
    case .links:
      return !item.hasImage && !item.hasFiles && item.primaryURL != nil
    case .text:
      return !item.hasImage && !item.hasFiles && item.primaryURL == nil
    }
  }

  func next() -> ContentCategory {
    let all = Self.allCases
    guard let idx = all.firstIndex(of: self) else { return .all }
    return all[(idx + 1) % all.count]
  }

  func previous() -> ContentCategory {
    let all = Self.allCases
    guard let idx = all.firstIndex(of: self) else { return .all }
    return all[(idx - 1 + all.count) % all.count]
  }
}

enum ContentClassifier {
  private static let maxJSONByteCount = 2_000_000

  private static let trackingQueryPrefixes = [
    "utm_", "mtm_", "pk_", "hsa_", "oly_"
  ]

  private static let trackingQueryKeys: Set<String> = [
    "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "yclid",
    "mc_cid", "mc_eid", "spm", "spm_id_from", "ref", "ref_src", "ref_url",
    "igshid", "si", "_hsenc", "_hsmi", "mkt_tok", "from_source", "vd_source"
  ]

  private static let sqlPrefixRegex = try? NSRegularExpression(
    pattern: #"^\s*(?:SELECT|WITH|INSERT\s+INTO|UPDATE|DELETE\s+FROM|CREATE\s+(?:OR\s+REPLACE\s+)?(?:TABLE|VIEW)|ALTER\s+TABLE|DROP\s+TABLE)\b"#,
    options: [.caseInsensitive]
  )

  private static let codeSignalRegex = try? NSRegularExpression(
    pattern: #"(?:^|\n)\s*(?:import\s+\w+|from\s+\w+\s+import|func\s+\w+|def\s+\w+|class\s+\w+|struct\s+\w+|enum\s+\w+|const\s+\w+|let\s+\w+|var\s+\w+|export\s+|function\s+\w+|#!/|curl\s+-|git\s+\w+|SELECT\s+.+\s+FROM\s+)"#,
    options: [.caseInsensitive]
  )

  private static let sensitiveRegexes: [NSRegularExpression] = {
    let patterns = [
      #"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----"#,
      #"\bsk-(?:proj-|ant-|live-|test-)?[A-Za-z0-9_-]{20,}\b"#,
      #"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b"#,
      #"\bgithub_pat_[A-Za-z0-9_]{20,}\b"#,
      #"\bAKIA[0-9A-Z]{16}\b"#,
      #"(?i)\bBearer\s+[A-Za-z0-9\-._~+/]{20,}=*"#,
      #"\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b"#,
      #"(?i)\b(?:password|passwd|api[_-]?key|secret[_-]?key|access[_-]?token)\s*[:=]\s*["']?[^\s"']{8,}["']?"#
    ]
    return patterns.compactMap { try? NSRegularExpression(pattern: $0) }
  }()

  // MARK: - URL Detection & Cleaning

  static func primaryURL(in text: String) -> URL? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.count <= 4_096 else { return nil }
    guard trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }

    let lowercased = trimmed.lowercased()
    guard lowercased.hasPrefix("http://") || lowercased.hasPrefix("https://") else {
      return nil
    }

    guard let url = URL(string: trimmed),
          let host = url.host,
          !host.isEmpty else {
      return nil
    }
    return url
  }

  static func displayHost(for url: URL) -> String {
    guard let host = url.host else { return url.absoluteString }
    if host.lowercased().hasPrefix("www.") {
      return String(host.dropFirst(4))
    }
    return host
  }

  static func stripTrackingParameters(from url: URL) -> URL {
    guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let queryItems = components.queryItems,
          !queryItems.isEmpty else {
      return url
    }

    let cleaned = queryItems.filter { item in
      let name = item.name.lowercased()
      if trackingQueryKeys.contains(name) {
        return false
      }
      for prefix in trackingQueryPrefixes where name.hasPrefix(prefix) {
        return false
      }
      return true
    }

    components.queryItems = cleaned.isEmpty ? nil : cleaned
    return components.url ?? url
  }

  static func hasTrackingParameters(in url: URL) -> Bool {
    stripTrackingParameters(from: url).absoluteString != url.absoluteString
  }

  // MARK: - JSON & Code Detection

  static func isValidJSON(_ text: String) -> Bool {
    guard let data = jsonCandidateData(from: text) else { return false }
    return (try? JSONSerialization.jsonObject(with: data, options: [])) != nil
  }

  static func prettyPrintedJSON(from text: String) -> String? {
    guard let data = jsonCandidateData(from: text),
          let object = try? JSONSerialization.jsonObject(with: data, options: []),
          let formatted = try? JSONSerialization.data(
            withJSONObject: object,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
          ) else {
      return nil
    }
    return String(data: formatted, encoding: .utf8)
  }

  static func minifiedJSON(from text: String) -> String? {
    guard let data = jsonCandidateData(from: text),
          let object = try? JSONSerialization.jsonObject(with: data, options: []),
          let minified = try? JSONSerialization.data(
            withJSONObject: object,
            options: [.withoutEscapingSlashes]
          ) else {
      return nil
    }
    return String(data: minified, encoding: .utf8)
  }

  private static func jsonCandidateData(from text: String) -> Data? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.count >= 2, trimmed.utf8.count <= maxJSONByteCount else { return nil }
    let first = trimmed.first
    let last = trimmed.last
    guard (first == "{" && last == "}") || (first == "[" && last == "]") else {
      return nil
    }
    return trimmed.data(using: .utf8)
  }

  static func isCodeLike(_ text: String) -> Bool {
    if isValidJSON(text) {
      return true
    }

    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, primaryURL(in: trimmed) == nil else { return false }

    let sample = trimmed.count > 4_000 ? String(trimmed.prefix(4_000)) : trimmed
    let nsRange = NSRange(sample.startIndex..., in: sample)

    if let sqlPrefixRegex, sqlPrefixRegex.firstMatch(in: sample, range: nsRange) != nil {
      return true
    }
    if let codeSignalRegex, codeSignalRegex.firstMatch(in: sample, range: nsRange) != nil {
      return true
    }

    // Multi-line brace/arrow blocks are typically source code or structured configs.
    if sample.contains("\n") {
      let hasBraces = sample.contains("{") && sample.contains("}")
      let hasArrowsOrSemicolons = sample.contains("=>") || sample.contains("->") || sample.contains(";\n")
      if hasBraces && hasArrowsOrSemicolons {
        return true
      }
    }

    return false
  }

  // MARK: - Relative Time

  static func relativeTimeString(from date: Date, relativeTo now: Date = .now) -> String {
    let elapsed = max(0, Int(now.timeIntervalSince(date)))
    if elapsed < 60 {
      return NSLocalizedString(
        "time_just_now",
        bundle: .main,
        value: "now",
        comment: "Compact relative time under one minute"
      )
    }

    let minutes = elapsed / 60
    if minutes < 60 {
      let format = NSLocalizedString(
        "time_minutes_short",
        bundle: .main,
        value: "%dm",
        comment: "Compact relative minutes format"
      )
      return String(format: format, minutes)
    }

    let hours = minutes / 60
    if hours < 24 {
      let format = NSLocalizedString(
        "time_hours_short",
        bundle: .main,
        value: "%dh",
        comment: "Compact relative hours format"
      )
      return String(format: format, hours)
    }

    let days = hours / 24
    let format = NSLocalizedString(
      "time_days_short",
      bundle: .main,
      value: "%dd",
      comment: "Compact relative days format"
    )
    return String(format: format, days)
  }

  // MARK: - Sensitive Content Detection

  static func isLikelySensitive(_ text: String) -> Bool {
    guard !text.isEmpty else { return false }
    let sample = text.count > 16_000 ? String(text.prefix(16_000)) : text
    let range = NSRange(sample.startIndex..., in: sample)
    for regex in sensitiveRegexes {
      if regex.firstMatch(in: sample, range: range) != nil {
        return true
      }
    }
    return false
  }
}
