// swiftlint:disable file_length
import AppKit.NSRunningApplication
import Defaults
import Foundation
import Logging
import Observation
import Sauce
import SwiftData

@Observable
class History { // swiftlint:disable:this type_body_length
  static let shared = History()
  let logger = Logger(label: AppBrand.bundleIdentifier)

  var items: [HistoryItemDecorator] = []
  var pasteStack: PasteStack?

  var activeCategory: ContentCategory = .all {
    didSet {
      guard activeCategory != oldValue else { return }
      throttler.cancel()
      applySearchResults()
    }
  }

  private var categoryFilteredAll: [HistoryItemDecorator] {
    activeCategory == .all ? all : all.filter { activeCategory.matches($0) }
  }

  func count(for category: ContentCategory) -> Int {
    category == .all ? all.count : all.filter { category.matches($0) }.count
  }

  var visibleItems: [HistoryItemDecorator] { items }
  var firstVisibleItem: HistoryItemDecorator? { items.first }
  var lastVisibleItem: HistoryItemDecorator? { items.last }

  func firstVisibleItem(where predicate: (HistoryItemDecorator) -> Bool) -> HistoryItemDecorator? {
    items.first(where: predicate)
  }

  func visibleItem(before item: HistoryItemDecorator) -> HistoryItemDecorator? {
    items.item(before: item) { _ in true }
  }

  func visibleItem(after item: HistoryItemDecorator) -> HistoryItemDecorator? {
    items.item(after: item) { _ in true }
  }

  var pinnedItems: [HistoryItemDecorator] { items.filter(\.isPinned) }
  var unpinnedItems: [HistoryItemDecorator] { items.filter(\.isUnpinned) }

  var searchQuery: String = "" {
    didSet {
      guard searchQuery != oldValue else { return }
      if searchQuery.isEmpty {
        throttler.cancel()
        applySearchResults()
      } else {
        throttler.throttle { [self] in
          applySearchResults()
        }
      }
    }
  }

  private func applySearchResults() {
    let source = categoryFilteredAll
    updateItems(search.search(string: searchQuery, within: source))

    if searchQuery.isEmpty && activeCategory == .all {
      AppState.shared.navigator.select(item: unpinnedItems.first ?? pinnedItems.first)
    } else {
      AppState.shared.navigator.highlightFirst()
    }

    AppState.shared.popup.needsResize = true
  }

  var pressedShortcutItem: HistoryItemDecorator? {
    guard let event = NSApp.currentEvent else {
      return nil
    }

    let modifierFlags = event.modifierFlags
      .intersection(.deviceIndependentFlagsMask)
      .subtracting(.capsLock)

    guard HistoryItemAction(modifierFlags) != .unknown else {
      return nil
    }

    let key = Sauce.shared.key(for: Int(event.keyCode))
    return items.first { $0.shortcuts.contains(where: { $0.key == key }) }
  }

  private let search = Search()
  private let sorter = Sorter()
  private let throttler = Throttler(minimumDelay: 0.07)

  @ObservationIgnored
  private var sessionLog: [Int: HistoryItem] = [:]

  @ObservationIgnored
  private var storagePolicyTask: Task<Void, Never>?

  // The distinction between `all` and `items` is the following:
  // - `all` stores all history items, even the ones that are currently hidden by a search
  // - `items` stores only visible history items, updated during a search
  @ObservationIgnored
  var all: [HistoryItemDecorator] = []

  init() {
    Task {
      for await _ in Defaults.updates(.pasteByDefault, initial: false) {
        updateShortcuts()
      }
    }

    Task {
      for await _ in Defaults.updates(.sortBy, initial: false) {
        try? await load()
      }
    }

    Task {
      for await _ in Defaults.updates(.pinTo, initial: false) {
        try? await load()
      }
    }

    Task {
      for await _ in Defaults.updates(.showSpecialSymbols, initial: false) {
        for item in items {
          await updateTitle(item: item, title: item.item.generateTitle())
        }
      }
    }

    Task {
      for await _ in Defaults.updates(.imageMaxHeight, initial: false) {
        for item in items {
          await item.cleanupImages()
        }
      }
    }

    Task { @MainActor [weak self] in
      for await _ in Defaults.updates(.size, initial: false) {
        self?.enforceStoragePolicy()
      }
    }

    Task { @MainActor [weak self] in
      for await _ in Defaults.updates(.historyRetention, initial: false) {
        self?.enforceStoragePolicy()
      }
    }

    storagePolicyTask = Task { @MainActor [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(60))
        guard !Task.isCancelled, let self else { return }

        // Avoid invalidating a visible selection or an active paste stack.
        if AppState.shared.popup.isClosed(), self.pasteStack == nil {
          self.enforceStoragePolicy()
        }
      }
    }
  }

  deinit {
    storagePolicyTask?.cancel()
  }

  @MainActor
  func load() async throws {
    do {
      let removedContentCount = try Storage.shared.removeOrphanedContents()
      if removedContentCount > 0 {
        logger.info("Removed \(removedContentCount) orphaned history content row(s)")
      }
    } catch {
      logger.error("Unable to remove orphaned history content: \(String(describing: error))")
      throw error
    }

    let descriptor = FetchDescriptor<HistoryItem>()
    let results = try Storage.shared.context.fetch(descriptor)
    all = sorter.sort(results).map { HistoryItemDecorator($0) }
    refreshVisibleItems()

    enforceStoragePolicy()

    updateShortcuts()
    // Ensure that panel size is proper *after* loading all items.
    Task {
      AppState.shared.popup.needsResize = true
    }
  }

  @MainActor
  func enforceStoragePolicy(
    now: Date = .now,
    reservingUnpinnedSlots: Int = 0
  ) {
    let unpinned = all.filter(\.isUnpinned)
    var itemsToRemove: [HistoryItemDecorator] = []

    if let interval = Defaults[.historyRetention].interval {
      let cutoff = now.addingTimeInterval(-interval)
      itemsToRemove.append(contentsOf: unpinned.filter { $0.item.lastCopiedAt < cutoff })
    }

    let expiredIDs = Set(itemsToRemove.map(\.id))
    let retained = unpinned.filter { !expiredIDs.contains($0.id) }
    let maximumCount = max(Defaults[.size] - reservingUnpinnedSlots, 0)
    if retained.count > maximumCount {
      itemsToRemove.append(contentsOf: retained.dropFirst(maximumCount))
    }

    deleteItems(itemsToRemove)
  }

  @MainActor
  func insertIntoStorage(_ item: HistoryItem) throws {
    logger.info("Inserting history item")
    Storage.shared.context.insert(item)
    Storage.shared.context.processPendingChanges()
    try Storage.shared.context.save()
  }

  @discardableResult
  @MainActor
  func add(_ item: HistoryItem) -> HistoryItemDecorator {
    removeExpiredItems()

    if #available(macOS 15.0, *) {
      do {
        try insertIntoStorage(item)
      } catch {
        logger.error("Unable to initially save a history item: \(String(describing: error))")
      }
    } else {
      // On macOS 14 the history item needs to be inserted into storage directly after creating it.
      // It was already inserted after creation in Clipboard.swift
    }

    if let existingHistoryItem = findSimilarItem(item),
       let existingDecorator = all.first(where: { $0.item == existingHistoryItem }) {
      let modifiedCopy = isModified(item) != nil
      if modifiedCopy {
        replaceContents(of: existingHistoryItem, with: item.contents)
        existingDecorator.refreshMetadata()
      }

      existingHistoryItem.lastCopiedAt = item.lastCopiedAt
      existingHistoryItem.numberOfCopies += item.numberOfCopies
        // Keep the application that first placed this value in history.
        // Re-copying a duplicate (including selecting it from ClipGlass)
        // should update recency and copy count, not rewrite its provenance.

      logger.info("Removing duplicate history item")
      if modifiedCopy {
        cleanup(existingDecorator)
      }
      deleteStoredItem(item)

      if existingDecorator.isUnpinned {
        reposition(existingDecorator)
      }

      sessionLog[Clipboard.shared.changeCount] = existingHistoryItem
      enforceStoragePolicy()
      refreshVisibleItems()
      saveChanges(reason: "updating a duplicate history item")
      return existingDecorator
    }

    Task {
      Notifier.notify(body: item.title, sound: .write)
    }

    // Remove exceeding items before inserting the new decorator so a new
    // unpinned item has exactly one reserved slot.
    enforceStoragePolicy(reservingUnpinnedSlots: item.pin == nil ? 1 : 0)

    sessionLog[Clipboard.shared.changeCount] = item

    let itemDecorator: HistoryItemDecorator
    if let pin = item.pin {
      itemDecorator = HistoryItemDecorator(item, shortcuts: KeyShortcut.create(character: pin))
    } else {
      itemDecorator = HistoryItemDecorator(item)
    }

    let sortedItems = sorter.sort(all.map(\.item) + [item])
    if let index = sortedItems.firstIndex(of: item) {
      all.insert(itemDecorator, at: index)
    } else {
      // The sorter always returns every input item, but keep the record
      // reachable if a future sorter implementation violates that contract.
      all.append(itemDecorator)
    }

    refreshVisibleItems()
    updateUnpinnedShortcuts()
    AppState.shared.popup.needsResize = true
    saveChanges(reason: "adding a history item")

    if let imageData = item.imageData {
      scheduleImageTextRecognition(for: itemDecorator, imageData: imageData)
    }

    return itemDecorator
  }

  @MainActor
  private func scheduleImageTextRecognition(for decorator: HistoryItemDecorator, imageData: Data) {
    Task { [weak self, weak decorator] in
      let recognized = await Task.detached(priority: .utility) {
        HistoryItem.recognizeText(from: imageData)
      }.value
      guard !Task.isCancelled,
            let self,
            let decorator,
            !recognized.isEmpty,
            self.all.contains(decorator) else {
        return
      }
      decorator.item.title = recognized
      decorator.title = recognized
      self.saveChanges(reason: "saving recognized image text")
    }
  }

  @MainActor
  private func replaceContents(of item: HistoryItem, with contents: [HistoryItemContent]) {
    let oldContents = item.contents
    let replacementContents = contents.map { content in
      HistoryItemContent(type: content.type, value: content.value)
    }

    item.contents = replacementContents
    oldContents.forEach(Storage.shared.context.delete)
  }

  @MainActor
  private func deleteStoredItem(_ item: HistoryItem) {
    let contents = item.contents
    contents.forEach(Storage.shared.context.delete)
    Storage.shared.context.delete(item)
  }

  @MainActor
  private func reposition(_ item: HistoryItemDecorator) {
    all.removeAll { $0 == item }
    let sortedItems = sorter.sort(all.map(\.item) + [item.item])
    if let index = sortedItems.firstIndex(of: item.item) {
      all.insert(item, at: index)
    } else {
      all.append(item)
    }
  }

  @MainActor
  private func refreshVisibleItems() {
    let source = categoryFilteredAll
    if searchQuery.isEmpty {
      items = source
      for item in items {
        item.attributedTitle = nil
      }
      updateUnpinnedShortcuts()
    } else {
      updateItems(search.search(string: searchQuery, within: source))
    }
  }

  @discardableResult
  @MainActor
  private func saveChanges(reason: String) -> Bool {
    Storage.shared.context.processPendingChanges()
    do {
      try Storage.shared.context.save()
      return true
    } catch {
      logger.error("Unable to save after \(reason): \(String(describing: error))")
      return false
    }
  }

  @discardableResult
  @MainActor
  private func removeOrphanedContents(reason: String) -> Bool {
    do {
      let removedContentCount = try Storage.shared.removeOrphanedContents()
      if removedContentCount > 0 {
        logger.info("Removed \(removedContentCount) orphaned history content row(s) after \(reason)")
      }
      return true
    } catch {
      logger.error("Unable to remove orphaned history content after \(reason): \(String(describing: error))")
      return false
    }
  }

  @MainActor
  private func withLogging(_ msg: String, _ block: () throws -> Void) {
    func dataCounts() -> String {
      let historyItemCount = try? Storage.shared.context.fetchCount(FetchDescriptor<HistoryItem>())
      let historyContentCount = try? Storage.shared.context.fetchCount(FetchDescriptor<HistoryItemContent>())
      return "HistoryItem=\(historyItemCount ?? 0) HistoryItemContent=\(historyContentCount ?? 0)"
    }

    logger.info("\(msg) Before: \(dataCounts())")
    do {
      try block()
    } catch {
      logger.error("\(msg) failed: \(String(describing: error))")
    }
    logger.info("\(msg) After: \(dataCounts())")
  }

  @MainActor
  func clear() {
    deleteItems(all.filter(\.isUnpinned))
    removeOrphanedContents(reason: "clearing unpinned history")

    Clipboard.shared.clear()
    AppState.shared.popup.close(animated: false)
    Task {
      AppState.shared.popup.needsResize = true
    }
  }

  @MainActor
  func clearAll() {
    all.forEach(cleanup)

    withLogging("Clearing all history") {
      let contents = try Storage.shared.context.fetch(FetchDescriptor<HistoryItemContent>())
      contents.forEach(Storage.shared.context.delete)
      let storedItems = try Storage.shared.context.fetch(FetchDescriptor<HistoryItem>())
      storedItems.forEach(Storage.shared.context.delete)
      Storage.shared.context.processPendingChanges()
      try Storage.shared.context.save()
    }

    all.removeAll()
    sessionLog.removeAll()
    items.removeAll()

    Clipboard.shared.clear()
    AppState.shared.popup.close(animated: false)
    Task {
      AppState.shared.popup.needsResize = true
    }
  }

  @MainActor
  func delete(_ item: HistoryItemDecorator?) {
    guard let item else { return }

    deleteItems([item])
  }

  @MainActor
  private func deleteItems(_ candidates: [HistoryItemDecorator]) {
    guard !candidates.isEmpty else { return }

    var encounteredIDs = Set<UUID>()
    let uniqueCandidates = candidates.filter { encounteredIDs.insert($0.id).inserted }
    let candidateIDs = Set(uniqueCandidates.map(\.id))
    let storedItemIDs = Set(uniqueCandidates.map { ObjectIdentifier($0.item) })
    uniqueCandidates.forEach(cleanup)

    withLogging("Removing \(uniqueCandidates.count) history item(s)") {
      uniqueCandidates.forEach { deleteStoredItem($0.item) }
      Storage.shared.context.processPendingChanges()
      try Storage.shared.context.save()
    }

    all.removeAll { candidateIDs.contains($0.id) }
    items.removeAll { candidateIDs.contains($0.id) }
    sessionLog.removeValues { item in
      storedItemIDs.contains(ObjectIdentifier(item))
    }

    updateUnpinnedShortcuts()
    Task {
      AppState.shared.popup.needsResize = true
    }
  }

  @MainActor
  private func removeExpiredItems(now: Date = .now) {
    guard let interval = Defaults[.historyRetention].interval else { return }

    let cutoff = now.addingTimeInterval(-interval)
    deleteItems(all.filter { $0.isUnpinned && $0.item.lastCopiedAt < cutoff })
  }

  @MainActor
  private func cleanup(_ item: HistoryItemDecorator) {
    item.cleanupImages()
  }

  private func currentModifierFlags() -> NSEvent.ModifierFlags {
    return NSApp.currentEvent?.modifierFlags
      .intersection(.deviceIndependentFlagsMask)
      .subtracting([.capsLock, .numericPad, .function]) ?? []
  }

  @MainActor
  private func pasteAfterPopupClose(wasPopupOpen: Bool) {
    if wasPopupOpen {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
        Clipboard.shared.paste()
      }
    } else {
      Clipboard.shared.paste()
    }
  }

  @MainActor
  func select(_ item: HistoryItemDecorator?) {
    guard let item else {
      return
    }

    let modifierFlags = currentModifierFlags()
    let wasPopupOpen = !AppState.shared.popup.isClosed()

    if modifierFlags.isEmpty {
      AppState.shared.popup.close(animated: false)
      Clipboard.shared.copy(item.item, removeFormatting: Defaults[.removeFormattingByDefault])
      if Defaults[.pasteByDefault] {
        pasteAfterPopupClose(wasPopupOpen: wasPopupOpen)
      }
    } else {
      switch HistoryItemAction(modifierFlags) {
      case .copy:
        AppState.shared.popup.close(animated: false)
        Clipboard.shared.copy(item.item)
      case .paste:
        AppState.shared.popup.close(animated: false)
        Clipboard.shared.copy(item.item)
        pasteAfterPopupClose(wasPopupOpen: wasPopupOpen)
      case .pasteWithoutFormatting:
        AppState.shared.popup.close(animated: false)
        Clipboard.shared.copy(item.item, removeFormatting: true)
        pasteAfterPopupClose(wasPopupOpen: wasPopupOpen)
      case .unknown:
        return
      }
    }

    Task {
      searchQuery = ""
    }
  }

  @MainActor
  func selectPlainText(_ item: HistoryItemDecorator?) {
    guard let item else { return }
    let wasPopupOpen = !AppState.shared.popup.isClosed()
    AppState.shared.popup.close(animated: false)
    Clipboard.shared.copy(item.item, removeFormatting: true)
    if Defaults[.pasteByDefault] {
      pasteAfterPopupClose(wasPopupOpen: wasPopupOpen)
    }
    Task {
      searchQuery = ""
    }
  }

  @MainActor
  func copyText(_ text: String, paste: Bool = false) {
    let wasPopupOpen = !AppState.shared.popup.isClosed()
    if paste {
      AppState.shared.popup.close(animated: false)
    }
    Clipboard.shared.copyInApp(text)
    if paste {
      pasteAfterPopupClose(wasPopupOpen: wasPopupOpen)
    }
  }

  @MainActor
  func startPasteStack(selection: inout Selection<HistoryItemDecorator>) {
    guard AppState.shared.multiSelectionEnabled else { return }
    guard let item = selection.first else { return }
    PasteStack.initializeIfNeeded()

    let modifierFlags = currentModifierFlags()

    let stack = PasteStack(items: selection.items, modifierFlags: modifierFlags)
    pasteStack = stack

    logger.info("Initialising PasteStack with \(stack.items.count) items")
    logger.info("Copying item from PasteStack")

    if modifierFlags.isEmpty {
      AppState.shared.popup.close(animated: false)
      Clipboard.shared.copy(item.item, removeFormatting: Defaults[.removeFormattingByDefault])
    } else {
      switch HistoryItemAction(modifierFlags) {
      case .copy:
        AppState.shared.popup.close(animated: false)
        Clipboard.shared.copy(item.item)
      case .paste:
        AppState.shared.popup.close(animated: false)
        Clipboard.shared.copy(item.item)
      case .pasteWithoutFormatting:
        AppState.shared.popup.close(animated: false)
        Clipboard.shared.copy(item.item, removeFormatting: true)
        Clipboard.shared.paste()
      case .unknown:
        return
      }
    }

    Task {
      searchQuery = ""
    }
  }

  func handlePasteStack() {
    guard let stack = pasteStack else {
      return
    }

    guard stack.items.first != nil else {
      pasteStack = nil
      PasteStack.stopMonitoring()
      logger.info("PasteStack is empty")
      return
    }

    logger.info("PasteStack pasted an item")

    stack.items.removeFirst()

    guard let item = stack.items.first else {
      pasteStack = nil
      PasteStack.stopMonitoring()
      logger.info("PasteStack is empty")
      return
    }

    logger.info("Copying item from PasteStack. \(stack.items.count) items remaining in stack.")

    Task {
      if stack.modifierFlags.isEmpty {
        await Clipboard.shared.copy(item.item, removeFormatting: Defaults[.removeFormattingByDefault])
      } else {
        switch HistoryItemAction(stack.modifierFlags) {
        case .copy:
          await Clipboard.shared.copy(item.item)
        case .paste:
          await Clipboard.shared.copy(item.item)
        case .pasteWithoutFormatting:
          await Clipboard.shared.copy(item.item, removeFormatting: true)
        case .unknown:
          return
        }
      }
    }
  }

  func interruptPasteStack() {
    guard pasteStack != nil else {
      PasteStack.stopMonitoring()
      return
    }
    logger.info("Interrupting PasteStack")
    pasteStack = nil
    PasteStack.stopMonitoring()
  }

  @MainActor
  func togglePin(_ item: HistoryItemDecorator?) {
    guard let item else { return }

    item.togglePin()

    let sortedItems = sorter.sort(all.map(\.item))
    if let currentIndex = all.firstIndex(of: item),
       let newIndex = sortedItems.firstIndex(of: item.item) {
      all.remove(at: currentIndex)
      all.insert(item, at: newIndex)
    }

    if !searchQuery.isEmpty {
      throttler.cancel()
      searchQuery = ""
    }
    refreshVisibleItems()
    if item.isUnpinned {
      enforceStoragePolicy()
      if all.contains(item) {
        AppState.shared.navigator.scrollTarget = item.id
      }
    }
    AppState.shared.popup.needsResize = true
  }

  @MainActor
  private func findSimilarItem(_ item: HistoryItem) -> HistoryItem? {
    if let duplicate = all.first(where: { $0.item != item && $0.item.supersedes(item) }) {
      return duplicate.item
    }

    return isModified(item)
  }

  private func isModified(_ item: HistoryItem) -> HistoryItem? {
    if let modified = item.modified, sessionLog.keys.contains(modified) {
      return sessionLog[modified]
    }

    return nil
  }

  private func updateItems(_ newItems: [Search.SearchResult]) {
    items = newItems.map { result in
      let item = result.object
      item.highlight(searchQuery, result.ranges)

      return item
    }

    updateUnpinnedShortcuts()
  }

  private func updateShortcuts() {
    for item in pinnedItems {
      if let pin = item.item.pin {
        item.shortcuts = KeyShortcut.create(character: pin)
      }
    }

    updateUnpinnedShortcuts()
  }

  @MainActor
  private func updateTitle(item: HistoryItemDecorator, title: String) {
    item.title = title
    item.item.title = title
  }

  private func updateUnpinnedShortcuts() {
    let visibleUnpinnedItems = unpinnedItems
    for item in visibleUnpinnedItems {
      item.shortcuts = []
    }

    var index = 1
    for item in visibleUnpinnedItems.prefix(9) {
      item.shortcuts = KeyShortcut.create(character: String(index))
      index += 1
    }
  }
}
