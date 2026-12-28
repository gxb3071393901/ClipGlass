import Foundation
import SwiftData

@MainActor
class Storage {
  static let shared = Storage()

  static var databaseURL: URL {
    return URL.applicationSupportDirectory
      .appending(path: AppBrand.dataDirectoryName, directoryHint: .isDirectory)
      .appending(path: "Storage.sqlite", directoryHint: .notDirectory)
  }

  var container: ModelContainer
  private(set) var initializationError: Error?
  var context: ModelContext { container.mainContext }
  var size: String {
    let size = databaseFileURLs.reduce(Int64.zero) { result, fileURL in
      let fileSize = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize
      return result + Int64(fileSize ?? 0)
    }

    guard size > 1 else {
      return ""
    }

    return ByteCountFormatter().string(fromByteCount: size)
  }

  private let url = Storage.databaseURL
  private var databaseFileURLs: [URL] {
    return [
      url,
      URL(fileURLWithPath: url.path + "-wal"),
      URL(fileURLWithPath: url.path + "-shm")
    ]
  }

  init() {
    var config = ModelConfiguration(url: url)

    #if DEBUG
    if CommandLine.arguments.contains("enable-testing") {
      config = ModelConfiguration(isStoredInMemoryOnly: true)
    }
    #endif

    do {
      container = try ModelContainer(for: HistoryItem.self, configurations: config)
    } catch let error {
      // Keep the original database untouched. A temporary in-memory container
      // lets the app present a recovery choice instead of crashing at launch.
      initializationError = error
      do {
        container = try ModelContainer(
          for: HistoryItem.self,
          configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
      } catch {
        fatalError("Cannot create a temporary history database: \(error.localizedDescription).")
      }
    }
  }

  /// Deletes content rows which are no longer reachable from a history item.
  /// Valid history items and their contents are never included in this cleanup.
  @discardableResult
  func removeOrphanedContents() throws -> Int {
    let descriptor = FetchDescriptor<HistoryItemContent>(
      predicate: #Predicate { content in
        content.item == nil
      }
    )
    let orphanedContents = try context.fetch(descriptor)
    guard !orphanedContents.isEmpty else { return 0 }

    orphanedContents.forEach(context.delete)
    context.processPendingChanges()
    try context.save()
    return orphanedContents.count
  }
}
