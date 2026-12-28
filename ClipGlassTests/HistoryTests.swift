import XCTest
import Defaults
import SwiftData
@testable import ClipGlass

@MainActor
class HistoryTests: XCTestCase {
  let savedSize = Defaults[.size]
  let savedHistoryRetention = Defaults[.historyRetention]
  let savedSortBy = Defaults[.sortBy]
  let history = History.shared

  override func setUp() {
    super.setUp()
    history.clearAll()
    Defaults[.size] = 10
    Defaults[.historyRetention] = .forever
    Defaults[.sortBy] = .firstCopiedAt
  }

  override func tearDown() {
    super.tearDown()
    Defaults[.size] = savedSize
    Defaults[.historyRetention] = savedHistoryRetention
    Defaults[.sortBy] = savedSortBy
  }

  func testDefaultIsEmpty() {
    XCTAssertEqual(history.items, [])
  }

  func testAdding() {
    let first = history.add(historyItem("foo"))
    let second = history.add(historyItem("bar"))
    XCTAssertEqual(history.items, [second, first])
  }

  func testAddingSame() {
    let first = historyItem("foo")
    first.title = "xyz"
    first.application = "iTerm.app"
    let firstDecorator = history.add(first)
    first.pin = "f"

    let secondDecorator = history.add(historyItem("bar"))

    let third = historyItem("foo")
    third.application = "Xcode.app"
    history.add(third)

    XCTAssertEqual(history.items, [firstDecorator, secondDecorator])
    XCTAssertTrue(history.items[0].item.lastCopiedAt > history.items[0].item.firstCopiedAt)
    // TODO: This works in reality but fails in tests?!
    // XCTAssertEqual(history.items[0].item.numberOfCopies, 2)
    XCTAssertEqual(history.items[0].item.pin, "f")
    XCTAssertEqual(history.items[0].item.title, "xyz")
    XCTAssertEqual(history.items[0].item.application, "iTerm.app")
  }

  func testAddingItemThatIsSupersededByExisting() {
    let firstContents = [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "one".data(using: .utf8)!
      ),
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.rtf.rawValue,
        value: "two".data(using: .utf8)!
      )
    ]
    let firstItem = HistoryItem()
    Storage.shared.context.insert(firstItem)
    firstItem.application = "ClipGlass.app"
    firstItem.contents = firstContents
    firstItem.title = firstItem.generateTitle()
    history.add(firstItem)

    let secondContents = [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "one".data(using: .utf8)!
      )
    ]
    let secondItem = HistoryItem()
    Storage.shared.context.insert(secondItem)
    secondItem.application = "ClipGlass.app"
    secondItem.contents = secondContents
    secondItem.title = secondItem.generateTitle()
    let second = history.add(secondItem)

    XCTAssertEqual(history.items, [second])
    XCTAssertEqual(Set(history.items[0].item.contents), Set(firstContents))
  }

  func testAddingItemWithDifferentModifiedType() {
    let firstContents = [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "one".data(using: .utf8)!
      ),
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.modified.rawValue,
        value: "1".data(using: .utf8)!
      )
    ]
    let firstItem = HistoryItem()
    Storage.shared.context.insert(firstItem)
    firstItem.contents = firstContents
    history.add(firstItem)

    let secondContents = [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "one".data(using: .utf8)!
      ),
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.modified.rawValue,
        value: "2".data(using: .utf8)!
      )
    ]
    let secondItem = HistoryItem()
    Storage.shared.context.insert(secondItem)
    secondItem.contents = secondContents
    let second = history.add(secondItem)

    XCTAssertEqual(history.items, [second])
    XCTAssertEqual(Set(history.items[0].item.contents), Set(firstContents))
  }

  func testAddingItemFromClipGlass() {
    let firstContents = [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "one".data(using: .utf8)
      )
    ]
    let first = HistoryItem()
    Storage.shared.context.insert(first)
    first.application = "Xcode.app"
    first.contents = firstContents
    history.add(first)

    let secondContents = [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "one".data(using: .utf8)
      ),
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.fromApp.rawValue,
        value: "".data(using: .utf8)
      )
    ]
    let second = HistoryItem()
    Storage.shared.context.insert(second)
    second.application = "ClipGlass.app"
    second.contents = secondContents
    let secondDecorator = history.add(second)

    XCTAssertEqual(history.items, [secondDecorator])
    XCTAssertEqual(history.items[0].item.application, "Xcode.app")
    XCTAssertEqual(Set(history.items[0].item.contents), Set(firstContents))
  }

  func testModifiedAfterCopying() {
    history.add(historyItem("foo"))

    let modifiedItem = historyItem("bar")
    modifiedItem.contents.append(HistoryItemContent(
      type: NSPasteboard.PasteboardType.modified.rawValue,
      value: String(Clipboard.shared.changeCount).data(using: .utf8)
    ))
    let modifiedItemDecorator = history.add(modifiedItem)

    XCTAssertEqual(history.items, [modifiedItemDecorator])
    XCTAssertEqual(history.items[0].text, "bar")
  }

  func testClearingUnpinned() {
    let pinned = history.add(historyItem("foo"))
    pinned.togglePin()
    history.add(historyItem("bar"))
    history.clear()
    XCTAssertEqual(history.items, [pinned])
  }

  func testClearingAll() {
    history.add(historyItem("foo"))
    history.clear()
    XCTAssertEqual(history.items, [])
  }

  func testMaxSize() {
    var items: [HistoryItemDecorator] = []
    for index in 0...10 {
      items.append(history.add(historyItem(String(index))))
    }

    XCTAssertEqual(history.items.count, 10)
    XCTAssertTrue(history.items.contains(items[10]))
    XCTAssertFalse(history.items.contains(items[0]))
  }

  func testMaxSizeIgnoresPinned() {
    var items: [HistoryItemDecorator] = []

    let item = history.add(historyItem("0"))
    items.append(item)
    item.togglePin()

    for index in 1...11 {
      items.append(history.add(historyItem(String(index))))
    }

    XCTAssertEqual(history.items.count, 11)
    XCTAssertTrue(history.items.contains(items[10]))
    XCTAssertTrue(history.items.contains(items[0]))
    XCTAssertFalse(history.items.contains(items[1]))
  }

  func testMaxSizeIsChanged() {
    var items: [HistoryItemDecorator] = []
    for index in 0...10 {
      items.append(history.add(historyItem(String(index))))
    }
    Defaults[.size] = 5
    history.add(historyItem("11"))

    XCTAssertEqual(history.items.count, 5)
    XCTAssertTrue(history.items.contains(items[10]))
    XCTAssertFalse(history.items.contains(items[5]))
  }

  func testRemoving() {
    let foo = history.add(historyItem("foo"))
    let bar = history.add(historyItem("bar"))
    history.delete(foo)
    XCTAssertEqual(history.items, [bar])
  }

  private func historyItem(_ value: String) -> HistoryItem {
    let contents = [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: value.data(using: .utf8)
      )
    ]
    let item = HistoryItem()
    Storage.shared.context.insert(item)
    item.contents = contents
    item.numberOfCopies = 1
    item.title = item.generateTitle()

    return item
  }
}

@MainActor
class HistoryStoragePolicyTests: XCTestCase {
  private let history = History.shared
  private var savedSize: Int?
  private var savedHistoryRetention: HistoryRetention?
  private var savedClearSystemClipboard: Bool?
  private var isUsingInMemoryStorage = false

  override func setUpWithError() throws {
    try super.setUpWithError()

    #if !DEBUG
    throw XCTSkip("Storage policy tests require a Debug in-memory database.")
    #else
    guard CommandLine.arguments.contains("enable-testing") else {
      throw XCTSkip("Storage policy tests require the in-memory test database.")
    }
    #endif

    isUsingInMemoryStorage = true
    savedSize = Defaults[.size]
    savedHistoryRetention = Defaults[.historyRetention]
    savedClearSystemClipboard = Defaults[.clearSystemClipboard]
    Defaults[.size] = 10
    Defaults[.historyRetention] = .forever
    Defaults[.clearSystemClipboard] = false
    history.searchQuery = ""
    history.clearAll()
  }

  override func tearDownWithError() throws {
    guard isUsingInMemoryStorage else {
      try super.tearDownWithError()
      return
    }

    history.clearAll()
    if let savedSize {
      Defaults[.size] = savedSize
    }
    if let savedHistoryRetention {
      Defaults[.historyRetention] = savedHistoryRetention
    }
    if let savedClearSystemClipboard {
      Defaults[.clearSystemClipboard] = savedClearSystemClipboard
    }
    try super.tearDownWithError()
  }

  func testForeverKeepsOldItems() {
    let now = Date.now
    let old = add("old", copiedAt: now.addingTimeInterval(-31 * 86_400))

    history.enforceStoragePolicy(now: now)

    XCTAssertTrue(history.all.contains(old))
  }

  func testOneDayRemovesExpiredItems() {
    let now = Date.now
    let expired = add("expired", copiedAt: now.addingTimeInterval(-86_401))
    let recent = add("recent", copiedAt: now.addingTimeInterval(-60))
    Defaults[.historyRetention] = .oneDay

    history.enforceStoragePolicy(now: now)

    XCTAssertFalse(history.all.contains(expired))
    XCTAssertTrue(history.all.contains(recent))
  }

  func testPinnedItemsNeverExpire() {
    let now = Date.now
    let pinned = add("pinned", copiedAt: now.addingTimeInterval(-31 * 86_400))
    history.togglePin(pinned)
    Defaults[.historyRetention] = .oneDay

    history.enforceStoragePolicy(now: now)

    XCTAssertTrue(history.all.contains(pinned))
  }

  func testRetentionBoundaryIsKept() {
    // Keep the observer's real-time cleanup just inside the boundary, then verify
    // the exact injected boundary remains inclusive.
    let now = Date.now.addingTimeInterval(1)
    let boundary = add("boundary", copiedAt: now.addingTimeInterval(-86_400))
    Defaults[.historyRetention] = .oneDay

    history.enforceStoragePolicy(now: now)

    XCTAssertTrue(history.all.contains(boundary))
  }

  func testMaximumCountCanBeAppliedImmediately() {
    let first = add("first")
    _ = add("second")
    _ = add("third")
    Defaults[.size] = 2

    history.enforceStoragePolicy()

    XCTAssertEqual(history.unpinnedItems.count, 2)
    XCTAssertFalse(history.all.contains(first))
  }

  func testRecopyingPinnedItemDoesNotConsumeAnUnpinnedSlot() {
    Defaults[.size] = 3
    let first = add("first")
    let second = add("second")
    let pinned = add("pinned")
    history.togglePin(pinned)
    Defaults[.size] = 2
    history.enforceStoragePolicy()

    _ = add("pinned")

    XCTAssertEqual(history.unpinnedItems.count, 2)
    XCTAssertTrue(history.all.contains(first))
    XCTAssertTrue(history.all.contains(second))
  }

  func testDuplicateDoesNotLeaveOrphanedContents() throws {
    let first = add("duplicate")
    let duplicate = add("duplicate")

    XCTAssertTrue(first === duplicate)
    XCTAssertEqual(try storedItemCount(), 1)
    XCTAssertEqual(try storedContentCount(), 1)
    XCTAssertEqual(try orphanedContentCount(), 0)
    XCTAssertEqual(first.item.numberOfCopies, 2)
  }

  func testModifiedCopiesUpdateTheSameStoredItem() throws {
    let original = add("original")
    let modifiedChangeCount = Clipboard.shared.changeCount

    let firstModification = modifiedItem("first edit", changeCount: modifiedChangeCount)
    let firstResult = history.add(firstModification)
    let secondModification = modifiedItem("second edit", changeCount: modifiedChangeCount)
    let secondResult = history.add(secondModification)

    XCTAssertTrue(firstResult === original)
    XCTAssertTrue(secondResult === original)
    XCTAssertEqual(original.item.text, "second edit")
    XCTAssertEqual(try storedItemCount(), 1)
    XCTAssertEqual(try storedContentCount(), 2)
    XCTAssertEqual(try orphanedContentCount(), 0)
  }

  func testRecopyingPinnedItemKeepsCollectionsInSync() throws {
    let pinned = add("pinned")
    history.togglePin(pinned)
    let pin = try XCTUnwrap(pinned.item.pin)

    let duplicate = add("pinned")
    let itemInAll = try XCTUnwrap(history.all.first(where: { $0.item.pin == pin }))
    let visibleItem = try XCTUnwrap(history.items.first(where: { $0.item.pin == pin }))

    XCTAssertTrue(duplicate === pinned)
    XCTAssertTrue(itemInAll === pinned)
    XCTAssertTrue(visibleItem === pinned)
    XCTAssertEqual(history.all.filter(\.isPinned).count, 1)
    XCTAssertEqual(try storedItemCount(), 1)
    XCTAssertEqual(try storedContentCount(), 1)
  }

  func testAddingWhileSearchingDoesNotResetVisibleResults() async throws {
    _ = add("alpha")
    _ = add("beta")
    history.searchQuery = "alpha"
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(history.items.map(\.text), ["alpha"])

    _ = add("gamma")

    XCTAssertEqual(history.searchQuery, "alpha")
    XCTAssertEqual(history.items.map(\.text), ["alpha"])
  }

  func testClearDeletesOnlyUnpinnedContents() throws {
    let pinned = add("pinned")
    history.togglePin(pinned)
    _ = add("unpinned")

    history.clear()

    XCTAssertEqual(history.all, [pinned])
    XCTAssertEqual(try storedItemCount(), 1)
    XCTAssertEqual(try storedContentCount(), 1)
    XCTAssertEqual(try orphanedContentCount(), 0)
  }

  func testClearAllDeletesOrphanedContentsToo() throws {
    _ = add("reachable")
    let orphaned = HistoryItemContent(
      type: NSPasteboard.PasteboardType.string.rawValue,
      value: "orphaned".data(using: .utf8)
    )
    Storage.shared.context.insert(orphaned)
    try Storage.shared.context.save()

    history.clearAll()

    XCTAssertEqual(try storedItemCount(), 0)
    XCTAssertEqual(try storedContentCount(), 0)
  }

  func testOrphanCleanupPreservesReachableHistory() throws {
    let reachable = add("reachable")
    let orphaned = HistoryItemContent(
      type: NSPasteboard.PasteboardType.string.rawValue,
      value: "orphaned".data(using: .utf8)
    )
    Storage.shared.context.insert(orphaned)
    try Storage.shared.context.save()

    let removedCount = try Storage.shared.removeOrphanedContents()

    XCTAssertEqual(removedCount, 1)
    XCTAssertEqual(try storedItemCount(), 1)
    XCTAssertEqual(try storedContentCount(), 1)
    XCTAssertEqual(try orphanedContentCount(), 0)
    XCTAssertEqual(history.all, [reachable])
  }

  func testLimitDeletionRemovesAssociatedContents() throws {
    Defaults[.size] = 2
    _ = add("first")
    _ = add("second")
    _ = add("third")

    XCTAssertEqual(try storedItemCount(), 2)
    XCTAssertEqual(try storedContentCount(), 2)
    XCTAssertEqual(try orphanedContentCount(), 0)
  }

  func testRetentionDeletionRemovesAssociatedContents() throws {
    let now = Date.now
    _ = add("expired", copiedAt: now.addingTimeInterval(-86_401))
    _ = add("recent", copiedAt: now)
    Defaults[.historyRetention] = .oneDay

    history.enforceStoragePolicy(now: now)

    XCTAssertEqual(try storedItemCount(), 1)
    XCTAssertEqual(try storedContentCount(), 1)
    XCTAssertEqual(try orphanedContentCount(), 0)
  }

  @discardableResult
  private func add(_ value: String, copiedAt: Date = .now) -> HistoryItemDecorator {
    let content = HistoryItemContent(
      type: NSPasteboard.PasteboardType.string.rawValue,
      value: value.data(using: .utf8)
    )
    let item = HistoryItem(contents: [content])
    Storage.shared.context.insert(item)
    item.firstCopiedAt = copiedAt
    item.lastCopiedAt = copiedAt
    item.title = item.generateTitle()
    return history.add(item)
  }

  private func modifiedItem(_ value: String, changeCount: Int) -> HistoryItem {
    let contents = [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: value.data(using: .utf8)
      ),
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.modified.rawValue,
        value: String(changeCount).data(using: .utf8)
      )
    ]
    let item = HistoryItem(contents: contents)
    Storage.shared.context.insert(item)
    item.title = item.generateTitle()
    return item
  }

  private func storedItemCount() throws -> Int {
    return try Storage.shared.context.fetchCount(FetchDescriptor<HistoryItem>())
  }

  private func storedContentCount() throws -> Int {
    return try Storage.shared.context.fetchCount(FetchDescriptor<HistoryItemContent>())
  }

  private func orphanedContentCount() throws -> Int {
    let descriptor = FetchDescriptor<HistoryItemContent>(
      predicate: #Predicate { content in
        content.item == nil
      }
    )
    return try Storage.shared.context.fetchCount(descriptor)
  }
}
