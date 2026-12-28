import AppKit
import Foundation
import SwiftData

struct HistoryBackupDocument: Codable {
  var version: Int = 1
  var exportedAt: Date
  var appName: String
  var items: [HistoryBackupItem]
}

struct HistoryBackupItem: Codable {
  var title: String
  var text: String?
  var filePaths: [String]?
  var imagePNGDataBase64: String?
  var application: String?
  var pin: String?
  var firstCopiedAt: Date
  var lastCopiedAt: Date
  var numberOfCopies: Int
}

struct HistoryBackupImportResult: Equatable {
  var importedCount: Int
  var skippedDuplicates: Int
}

enum HistoryBackupError: LocalizedError {
  case unsupportedVersion(Int)
  case invalidData

  var errorDescription: String? {
    switch self {
    case .unsupportedVersion(let version):
      return "Unsupported backup format version \(version)."
    case .invalidData:
      return "The selected file is not a valid ClipGlass backup."
    }
  }
}

enum HistoryBackup {
  static let currentVersion = 1
  static let maxEmbeddedImageBytes = 5 * 1024 * 1024

  @MainActor
  static func exportData(from items: [HistoryItemDecorator]) throws -> Data {
    let records: [HistoryBackupItem] = items.compactMap { decorator in
      let historyItem = decorator.item
      var text: String?
      var filePaths: [String]?
      var imageBase64: String?

      if decorator.hasImage {
        if let pngData = decorator.exportImagePNGData(), pngData.count <= maxEmbeddedImageBytes {
          imageBase64 = pngData.base64EncodedString()
        } else {
          return nil
        }
      } else if !historyItem.fileURLs.isEmpty {
        filePaths = historyItem.fileURLs.map(\.path)
      } else {
        let preview = historyItem.previewableText
        guard !preview.isEmpty else { return nil }
        text = preview
      }

      return HistoryBackupItem(
        title: historyItem.title,
        text: text,
        filePaths: filePaths,
        imagePNGDataBase64: imageBase64,
        application: historyItem.application,
        pin: historyItem.pin,
        firstCopiedAt: historyItem.firstCopiedAt,
        lastCopiedAt: historyItem.lastCopiedAt,
        numberOfCopies: historyItem.numberOfCopies
      )
    }

    let document = HistoryBackupDocument(
      version: currentVersion,
      exportedAt: .now,
      appName: AppBrand.displayName,
      items: records
    )

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(document)
  }

  @MainActor
  static func importData(_ data: Data, into history: History) throws -> HistoryBackupImportResult {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let document: HistoryBackupDocument
    do {
      document = try decoder.decode(HistoryBackupDocument.self, from: data)
    } catch {
      throw HistoryBackupError.invalidData
    }

    guard document.version == currentVersion else {
      throw HistoryBackupError.unsupportedVersion(document.version)
    }

    var availablePins = Set(HistoryItem.availablePins)
    var importedCount = 0
    var skippedDuplicates = 0

    // Import oldest-first so recency order stays natural.
    let ordered = document.items.sorted { $0.lastCopiedAt < $1.lastCopiedAt }
    for record in ordered {
      var contents: [HistoryItemContent] = []
      if let base64 = record.imagePNGDataBase64, let imageData = Data(base64Encoded: base64) {
        contents.append(HistoryItemContent(
          type: NSPasteboard.PasteboardType.png.rawValue,
          value: imageData
        ))
      } else if let paths = record.filePaths, !paths.isEmpty {
        for path in paths {
          let url = URL(fileURLWithPath: path)
          contents.append(HistoryItemContent(
            type: NSPasteboard.PasteboardType.fileURL.rawValue,
            value: url.dataRepresentation
          ))
        }
      } else if let text = record.text, let textData = text.data(using: .utf8) {
        contents.append(HistoryItemContent(
          type: NSPasteboard.PasteboardType.string.rawValue,
          value: textData
        ))
      }

      guard !contents.isEmpty else { continue }

      let candidate = HistoryItem(contents: contents)
      let isDuplicate = history.all.contains { $0.item.supersedes(candidate) }
      if isDuplicate {
        skippedDuplicates += 1
        continue
      }

      if #unavailable(macOS 15.0) {
        try? history.insertIntoStorage(candidate)
      }

      candidate.application = record.application
      candidate.firstCopiedAt = record.firstCopiedAt
      candidate.lastCopiedAt = record.lastCopiedAt
      candidate.numberOfCopies = max(1, record.numberOfCopies)
      if let pin = record.pin, availablePins.contains(pin) {
        candidate.pin = pin
        availablePins.remove(pin)
      }
      candidate.title = record.title.isEmpty ? candidate.generateTitle() : record.title

      history.add(candidate)
      importedCount += 1
    }

    return HistoryBackupImportResult(
      importedCount: importedCount,
      skippedDuplicates: skippedDuplicates
    )
  }
}
