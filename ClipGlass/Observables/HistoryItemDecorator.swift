import AppKit.NSWorkspace
import Defaults
import Foundation
import Observation
import UniformTypeIdentifiers

@Observable
class HistoryItemDecorator: Identifiable, Hashable {
  static func == (lhs: HistoryItemDecorator, rhs: HistoryItemDecorator) -> Bool {
    return lhs.id == rhs.id
  }

  static var previewImageSize: NSSize { NSScreen.forPopup?.visibleFrame.size ?? NSSize(width: 2048, height: 1536) }
  static var thumbnailImageSize: NSSize { NSSize(width: 340, height: Defaults[.imageMaxHeight]) }

  let id = UUID()

  var title: String = ""
  var attributedTitle: AttributedString?

  private(set) var hasFiles: Bool = false
  private(set) var primaryURL: URL?
  private(set) var isJSON: Bool = false
  private(set) var isCodeLike: Bool = false
  private(set) var badgeSystemImage: String?

  var category: ContentCategory {
    if hasImage { return .images }
    if hasFiles { return .files }
    if primaryURL != nil { return .links }
    return .text
  }

  var canEditText: Bool {
    !hasImage && !hasFiles
  }

  var searchableApplicationName: String? {
    application ?? item.application
  }

  var imageSummaryTitle: String {
    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmed.isEmpty {
      return trimmed
        .components(separatedBy: .newlines)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .first(where: { !$0.isEmpty }) ?? trimmed
    }
    return NSLocalizedString(
      "image_history_item",
      bundle: .main,
      value: "Image",
      comment: "Fallback label for image item without OCR text"
    )
  }

  func imageMetadataSubtitle(relativeTo now: Date = .now) -> String {
    var parts: [String] = []
    if let size = imagePixelSize {
      parts.append("\(Int(size.width))×\(Int(size.height))")
    }
    if let application, !application.isEmpty {
      parts.append(application)
    }
    parts.append(relativeTimeText(relativeTo: now))
    return parts.joined(separator: " · ")
  }

  func relativeTimeText(relativeTo now: Date = .now) -> String {
    ContentClassifier.relativeTimeString(from: item.lastCopiedAt, relativeTo: now)
  }

  var selectionIndex: Int = -1
  var isSelected: Bool {
    return selectionIndex != -1
  }
  var shortcuts: [KeyShortcut] = []

  var application: String? {
    if item.universalClipboard {
      return "iCloud"
    }

    guard let bundle = item.application,
      let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
    else {
      return nil
    }

    return url.deletingPathExtension().lastPathComponent
  }

  var hasImage: Bool { item.imageData != nil }

  var imagePixelSize: NSSize? {
    if let data = item.imageData, let size = NSImage.pixelSize(from: data) {
      return size
    }
    return item.image?.pixelSize
  }

  var previewImageGenerationTask: Task<(), Error>?
  var thumbnailImageGenerationTask: Task<(), Error>?
  var previewImage: NSImage?
  var imageRevision: Int = 0
  var previewText: String {
    item.previewableText
  }
  var thumbnailImage: NSImage?
  var applicationImage: ApplicationImage

  // 10k characters seems to be more than enough on large displays
  var text: String { previewText.shortened(to: 10_000) }

  var isPinned: Bool { item.pin != nil }
  var isUnpinned: Bool { item.pin == nil }

  func hash(into hasher: inout Hasher) {
    // We need to hash title and attributedTitle, so SwiftUI knows it needs to update the view if they chage
    hasher.combine(id)
    hasher.combine(title)
    hasher.combine(attributedTitle)
  }

  private(set) var item: HistoryItem

  init(_ item: HistoryItem, shortcuts: [KeyShortcut] = []) {
    self.item = item
    self.shortcuts = shortcuts
    self.title = item.title
    self.applicationImage = ApplicationImageCache.shared.getImage(item: item)

    refreshMetadata()
    synchronizeItemPin()
    synchronizeItemTitle()
  }

  func refreshMetadata() {
    if hasImage {
      hasFiles = false
      primaryURL = nil
      isJSON = false
      isCodeLike = false
      badgeSystemImage = nil
      return
    }

    hasFiles = !item.fileURLs.isEmpty
    if hasFiles {
      primaryURL = nil
      isJSON = false
      isCodeLike = false
      badgeSystemImage = "doc"
      return
    }

    let text = previewText
    let url = ContentClassifier.primaryURL(in: text)
    primaryURL = url
    if url != nil {
      isJSON = false
      isCodeLike = false
      badgeSystemImage = "link"
      return
    }

    let json = ContentClassifier.isValidJSON(text)
    isJSON = json
    if json {
      isCodeLike = true
      badgeSystemImage = "curlybraces"
      return
    }

    let code = ContentClassifier.isCodeLike(text)
    isCodeLike = code
    badgeSystemImage = code ? "chevron.left.forwardslash.chevron.right" : nil
  }

  @MainActor
  func exportImagePNGData() -> Data? {
    if let rawPNG = item.contents.first(where: {
      NSPasteboard.PasteboardType($0.type) == .png
    })?.value, !rawPNG.isEmpty {
      return rawPNG
    }
    guard let data = item.imageData,
          let image = NSImage(data: data),
          let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
      return nil
    }
    let bitmap = NSBitmapImageRep(cgImage: cgImage)
    return bitmap.representation(using: .png, properties: [:])
  }

  @MainActor
  func makeDragItemProvider() -> NSItemProvider {
    if hasFiles, let fileURL = item.fileURLs.first {
      if let provider = NSItemProvider(contentsOf: fileURL) {
        return provider
      }
      return NSItemProvider(object: fileURL as NSURL)
    }

    if hasImage {
      let provider = NSItemProvider()
      provider.suggestedName = "ClipGlass-Image.png"
      let pngData = exportImagePNGData()
      let rawImageData = item.imageData
      if let pngData {
        provider.registerDataRepresentation(
          forTypeIdentifier: UTType.png.identifier,
          visibility: .all
        ) { completion in
          completion(pngData, nil)
          return nil
        }
      } else if let rawImageData {
        provider.registerDataRepresentation(
          forTypeIdentifier: UTType.tiff.identifier,
          visibility: .all
        ) { completion in
          completion(rawImageData, nil)
          return nil
        }
      }
      if let image = item.image ?? previewImage ?? thumbnailImage {
        provider.registerObject(image, visibility: .all)
      }
      return provider
    }

    if let url = primaryURL {
      let provider = NSItemProvider(object: url as NSURL)
      provider.registerObject(previewText as NSString, visibility: .all)
      return provider
    }

    return NSItemProvider(object: previewText as NSString)
  }

  @MainActor
  func updateTextContent(_ newText: String) {
    guard canEditText else { return }
    let oldContents = item.contents
    let replacement = HistoryItemContent(
      type: NSPasteboard.PasteboardType.string.rawValue,
      value: newText.data(using: .utf8)
    )
    item.contents = [replacement]
    oldContents.forEach(Storage.shared.context.delete)
    item.lastCopiedAt = .now
    item.title = item.generateTitle()
    self.title = item.title
    self.attributedTitle = nil
    refreshMetadata()
    Storage.shared.context.processPendingChanges()
    try? Storage.shared.context.save()
  }

  @MainActor
  func ensureThumbnailImage() {
    guard thumbnailImage == nil,
          thumbnailImageGenerationTask == nil,
          let data = item.imageData else {
      return
    }
    let targetSize = HistoryItemDecorator.thumbnailImageSize
    let scale = NSScreen.forPopup?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
    thumbnailImageGenerationTask = Task { [weak self] in
      let resized = await Task.detached(priority: .userInitiated) {
        guard !Task.isCancelled else { return nil as NSImage? }
        return NSImage.decodedImage(from: data, fitting: targetSize, scale: scale)
      }.value
      guard !Task.isCancelled, let self else { return }
      self.thumbnailImage = resized
      self.thumbnailImageGenerationTask = nil
    }
  }

  @MainActor
  func ensurePreviewImage() {
    guard previewImage == nil,
          previewImageGenerationTask == nil,
          let data = item.imageData else {
      return
    }
    let targetSize = HistoryItemDecorator.previewImageSize
    let scale = NSScreen.forPopup?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
    previewImageGenerationTask = Task { [weak self] in
      let resized = await Task.detached(priority: .userInitiated) {
        guard !Task.isCancelled else { return nil as NSImage? }
        return NSImage.decodedImage(from: data, fitting: targetSize, scale: scale)
      }.value
      guard !Task.isCancelled, let self else { return }
      self.previewImage = resized
      self.previewImageGenerationTask = nil
    }
  }

  @MainActor
  func asyncGetPreviewImage() async throws -> NSImage? {
    if let image = previewImage {
      return image
    }
    ensurePreviewImage()
    if let task = previewImageGenerationTask {
      _ = try? await task.value
    }
    try Task.checkCancellation()
    if let image = previewImage {
      return image
    }
    // If an earlier generation task was cancelled right before returning,
    // restart decoding once while image data is still available.
    guard item.imageData != nil else { return nil }
    ensurePreviewImage()
    if let task = previewImageGenerationTask {
      _ = try? await task.value
    }
    try Task.checkCancellation()
    return previewImage
  }

  @MainActor
  func cleanupImages() {
    thumbnailImageGenerationTask?.cancel()
    thumbnailImageGenerationTask = nil
    previewImageGenerationTask?.cancel()
    previewImageGenerationTask = nil
    thumbnailImage = nil
    previewImage = nil
    item.clearDecodedImageCache()
    imageRevision &+= 1
  }

  @MainActor
  private func generateThumbnailImage() {
    guard let image = item.image else {
      return
    }
    thumbnailImage = image.resized(to: HistoryItemDecorator.thumbnailImageSize)
  }

  @MainActor
  private func generatePreviewImage() {
    guard let image = item.image else {
      return
    }
    previewImage = image.resized(to: HistoryItemDecorator.previewImageSize)
  }

  @MainActor
  func sizeImages() {
    generatePreviewImage()
    generateThumbnailImage()
  }

  func highlight(_ query: String, _ ranges: [Range<String.Index>]) {
    guard !query.isEmpty, !title.isEmpty else {
      attributedTitle = nil
      return
    }

    var attributedString = AttributedString(title.shortened(to: 500))
    for range in ranges {
      if let lowerBound = AttributedString.Index(range.lowerBound, within: attributedString),
         let upperBound = AttributedString.Index(range.upperBound, within: attributedString) {
        switch Defaults[.highlightMatch] {
        case .bold:
          attributedString[lowerBound..<upperBound].font = .bold(.body)()
        case .italic:
          attributedString[lowerBound..<upperBound].font = .italic(.body)()
        case .underline:
          attributedString[lowerBound..<upperBound].underlineStyle = .single
        default:
          attributedString[lowerBound..<upperBound].backgroundColor = .findHighlightColor
          attributedString[lowerBound..<upperBound].foregroundColor = .black
        }
      }
    }

    attributedTitle = attributedString
  }

  @MainActor
  func togglePin() {
    if item.pin != nil {
      item.pin = nil
    } else {
      guard let pin = HistoryItem.randomAvailablePin else {
        NSSound.beep()
        Motion.announce(NSLocalizedString(
          "pin_limit_reached",
          bundle: .main,
          value: "No pin shortcuts available.",
          comment: "Accessibility announcement when pin pool is exhausted"
        ))
        return
      }
      item.pin = pin
    }
  }

  private func synchronizeItemPin() {
    _ = withObservationTracking {
      item.pin
    } onChange: { [weak self] in
      DispatchQueue.main.async {
        guard let self else { return }
        if let pin = self.item.pin {
          self.shortcuts = KeyShortcut.create(character: pin)
        }
        self.synchronizeItemPin()
      }
    }
  }

  private func synchronizeItemTitle() {
    _ = withObservationTracking {
      item.title
    } onChange: { [weak self] in
      DispatchQueue.main.async {
        guard let self else { return }
        self.title = self.item.title
        self.refreshMetadata()
        self.synchronizeItemTitle()
      }
    }
  }
}
