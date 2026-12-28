import AppKit
import Defaults
import SwiftUI

private struct PreviewActionPill: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Default(.windowMaterial) private var windowMaterial
  @Default(.glassFrostIntensity) private var frostIntensity

  let title: String
  let systemImage: String
  var isActive: Bool = false
  var tint: Color? = nil
  let action: () -> Void

  @State private var isHovered = false

  private var surface: GlassSurface {
    GlassSurface(
      colorScheme: colorScheme,
      reduceTransparency: reduceTransparency,
      material: windowMaterial,
      frostIntensity: frostIntensity
    )
  }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 4) {
        Image(systemName: systemImage)
          .font(.system(size: 10.5, weight: .semibold))
          .contentTransition(.symbolEffect(.replace))
        Text(verbatim: title)
          .font(.system(size: 11, weight: .medium))
          .lineLimit(1)
      }
      .foregroundStyle(tint ?? (isActive ? Color.accentColor : Color.primary))
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .background(
        surface.pillFill(isSelected: isActive, isHovered: isHovered),
        in: Capsule()
      )
      .overlay {
        Capsule()
          .strokeBorder(surface.pillStroke(isSelected: isActive, isHovered: isHovered), lineWidth: 0.75)
      }
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .animation(Motion.microHover(reduceMotion: reduceMotion), value: isHovered)
    .animation(Motion.microPress(reduceMotion: reduceMotion), value: isActive)
  }
}

struct PreviewItemView: View {
  enum JSONDisplayMode: Equatable {
    case formatted
    case raw
    case minified
  }

  static var largeTextThreshold = 1_000
  private static let maxAutoPrettyJSONLength = 250_000

  @Environment(AppState.self) private var appState
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Default(.windowMaterial) private var windowMaterial
  @Default(.glassFrostIntensity) private var frostIntensity

  @State private var observedItemID: UUID?
  @State private var jsonMode: JSONDisplayMode = .raw
  @State private var showOCRTextPanel = false
  @State private var isImageZoomed = false
  @State private var draftText = ""
  @State private var copiedActionKey: String?
  @State private var copiedBadgeTask: Task<Void, Never>?

  var item: HistoryItemDecorator

  private var surface: GlassSurface {
    GlassSurface(
      colorScheme: colorScheme,
      reduceTransparency: reduceTransparency,
      material: windowMaterial,
      frostIntensity: frostIntensity
    )
  }

  private var isEditingCurrentItem: Bool {
    appState.editingPreviewItemID == item.id && item.canEditText
  }

  private var extractedImageText: String? {
    guard item.hasImage else { return nil }
    let trimmed = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : item.title
  }

  private var displayedText: String {
    let raw = item.previewText
    guard item.isJSON else { return raw }
    switch jsonMode {
    case .formatted:
      return ContentClassifier.prettyPrintedJSON(from: raw) ?? raw
    case .minified:
      return ContentClassifier.minifiedJSON(from: raw) ?? raw
    case .raw:
      return raw
    }
  }

  private var usesMonospacedFont: Bool {
    item.isJSON || item.isCodeLike
  }

  private var hasContextActionBar: Bool {
    !isEditingCurrentItem && (item.isJSON || item.primaryURL != nil || item.hasImage || item.hasFiles)
  }

  @ViewBuilder
  func previewImage(content: () -> some View) -> some View {
    content()
      .aspectRatio(contentMode: .fit)
      .clipShape(
        RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous)
      )
      .overlay {
        RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous)
          .stroke(Color.primary.opacity(0.08), lineWidth: 0.75)
      }
  }

  @ViewBuilder
  private func imageFailurePlaceholder() -> some View {
    let failureMessage = NSLocalizedString(
      "PreviewImageLoadFailed",
      tableName: "PreviewItemView",
      bundle: .main,
      value: "Unable to load image preview",
      comment: "Shown when an image preview cannot be decoded"
    )
    previewImage {
      ZStack {
        Color.primary.opacity(0.06)
          .frame(
            idealWidth: HistoryItemDecorator.previewImageSize.width,
            idealHeight: HistoryItemDecorator.previewImageSize.height
          )
        VStack(spacing: 8) {
          Image(systemName: "photo.badge.exclamationmark")
            .font(.system(size: 20, weight: .medium))
            .symbolRenderingMode(.multicolor)
            .accessibilityHidden(true)

          Text(verbatim: failureMessage)
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
        }
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(Text(verbatim: failureMessage))
  }

  @ViewBuilder
  private func contextActionBar() -> some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 6) {
        if item.isJSON {
          PreviewActionPill(
            title: NSLocalizedString("preview_json_formatted", tableName: "PreviewItemView", bundle: .main, value: "Pretty", comment: "Pretty print JSON toggle"),
            systemImage: "curlybraces",
            isActive: jsonMode == .formatted
          ) {
            jsonMode = .formatted
          }

          PreviewActionPill(
            title: NSLocalizedString("preview_json_minified", tableName: "PreviewItemView", bundle: .main, value: "Minify", comment: "Minify JSON toggle"),
            systemImage: "arrow.down.right.and.arrow.up.left",
            isActive: jsonMode == .minified
          ) {
            jsonMode = .minified
          }

          PreviewActionPill(
            title: NSLocalizedString("preview_json_raw", tableName: "PreviewItemView", bundle: .main, value: "Raw", comment: "Raw JSON toggle"),
            systemImage: "doc.text",
            isActive: jsonMode == .raw
          ) {
            jsonMode = .raw
          }

          let isCopied = copiedActionKey == "json"
          PreviewActionPill(
            title: NSLocalizedString(
              isCopied ? "preview_copied_short" : "preview_copy_short",
              tableName: "PreviewItemView",
              bundle: .main,
              value: isCopied ? "Copied" : "Copy",
              comment: "Copy active JSON text"
            ),
            systemImage: isCopied ? "checkmark" : "doc.on.doc",
            tint: isCopied ? .green : nil
          ) {
            appState.history.copyText(displayedText, paste: false)
            flashCopiedBadge("json")
          }
        }

        if let url = item.primaryURL {
          PreviewActionPill(
            title: NSLocalizedString("action_open_url", bundle: .main, value: "Open in Browser", comment: "Open URL action"),
            systemImage: "safari"
          ) {
            appState.openURL(url)
          }

          if ContentClassifier.hasTrackingParameters(in: url) {
            let isCopied = copiedActionKey == "clean-url"
            PreviewActionPill(
              title: NSLocalizedString(
                isCopied ? "preview_copied_short" : "action_copy_clean_url",
                tableName: isCopied ? "PreviewItemView" : nil,
                bundle: .main,
                value: isCopied ? "Copied" : "Copy Clean URL",
                comment: "Copy URL without tracking params"
              ),
              systemImage: isCopied ? "checkmark" : "sparkles",
              tint: isCopied ? .green : nil
            ) {
              let cleaned = ContentClassifier.stripTrackingParameters(from: url).absoluteString
              appState.history.copyText(cleaned, paste: false)
              flashCopiedBadge("clean-url")
            }
          }
        }

        if item.hasImage {
          if extractedImageText != nil {
            PreviewActionPill(
              title: NSLocalizedString("preview_ocr_text_toggle", tableName: "PreviewItemView", bundle: .main, value: "OCR Text", comment: "Toggle visible OCR text"),
              systemImage: "text.viewfinder",
              isActive: showOCRTextPanel
            ) {
              Motion.withSnappyAnimation {
                showOCRTextPanel.toggle()
              }
            }
          }

          PreviewActionPill(
            title: NSLocalizedString("preview_save_png", tableName: "PreviewItemView", bundle: .main, value: "Save PNG", comment: "Save image as PNG"),
            systemImage: "square.and.arrow.down"
          ) {
            appState.saveImageAsPNG(item)
          }

          PreviewActionPill(
            title: NSLocalizedString(
              isImageZoomed ? "preview_zoom_fit" : "preview_zoom_actual",
              tableName: "PreviewItemView",
              bundle: .main,
              value: isImageZoomed ? "Fit" : "100%",
              comment: "Toggle image zoom level"
            ),
            systemImage: isImageZoomed ? "minus.magnifyingglass" : "plus.magnifyingglass",
            isActive: isImageZoomed
          ) {
            Motion.withSnappyAnimation {
              isImageZoomed.toggle()
            }
          }
        }

        if item.hasFiles {
          PreviewActionPill(
            title: NSLocalizedString("action_reveal_in_finder", bundle: .main, value: "Reveal in Finder", comment: "Reveal file in Finder"),
            systemImage: "folder"
          ) {
            appState.revealInFinder(item)
          }

          let isCopied = copiedActionKey == "file-path"
          PreviewActionPill(
            title: NSLocalizedString(
              isCopied ? "preview_copied_short" : "action_copy_file_path",
              tableName: isCopied ? "PreviewItemView" : nil,
              bundle: .main,
              value: isCopied ? "Copied" : "Copy Path",
              comment: "Copy file path"
            ),
            systemImage: isCopied ? "checkmark" : "doc.on.doc",
            tint: isCopied ? .green : nil
          ) {
            let paths = item.item.fileURLs.map(\.path).joined(separator: "\n")
            appState.history.copyText(paths, paste: false)
            flashCopiedBadge("file-path")
          }
        }
      }
      .padding(.vertical, 1)
    }
    .padding(.bottom, 8)
  }

  @ViewBuilder
  private func inlineEditorView() -> some View {
    VStack(alignment: .leading, spacing: 8) {
      TextEditor(text: $draftText)
        .font(usesMonospacedFont ? .system(size: 12.5, design: .monospaced) : .body)
        .scrollContentBackground(.hidden)
        .padding(8)
        .background(
          surface.searchFill(isFocused: true),
          in: RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous)
        )
        .overlay {
          RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous)
            .strokeBorder(surface.searchStroke(isFocused: true), lineWidth: 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)

      HStack(spacing: 8) {
        Button {
          appState.stopEditingPreview()
        } label: {
          Text(verbatim: NSLocalizedString("clear_alert_cancel", bundle: .main, value: "Cancel", comment: "Cancel editing"))
        }
        .keyboardShortcut(.cancelAction)

        Spacer()

        Button {
          saveDraft(andPaste: false)
        } label: {
          Text(verbatim: NSLocalizedString("preview_save_edit", tableName: "PreviewItemView", bundle: .main, value: "Save", comment: "Save edited item"))
        }
        .keyboardShortcut("s", modifiers: .command)

        Button {
          saveDraft(andPaste: true)
        } label: {
          Text(verbatim: NSLocalizedString("preview_save_and_paste", tableName: "PreviewItemView", bundle: .main, value: "Save & Paste", comment: "Save edited item and paste"))
        }
        .buttonStyle(.borderedProminent)
        .keyboardShortcut(.return, modifiers: .command)
      }
    }
    .padding(.bottom, 8)
  }

  var body: some View {
    let animateNumericUpdates = observedItemID == item.id

    VStack(alignment: .leading, spacing: 0) {
      if hasContextActionBar {
        contextActionBar()
      }

      if isEditingCurrentItem {
        inlineEditorView()
      } else if item.hasImage {
        VStack(alignment: .leading, spacing: 8) {
          AsyncView<NSImage?, _, _, _>(
            id: "\(item.id.uuidString)-\(item.imageRevision)",
            initialValue: { item.previewImage.map { Optional($0) } }
          ) {
            return try await item.asyncGetPreviewImage()
          } content: { image in
            if let image {
              Group {
                if isImageZoomed {
                  ScrollView([.horizontal, .vertical]) {
                    Image(nsImage: image)
                      .frame(width: image.size.width, height: image.size.height)
                  }
                  .clipShape(RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous))
                  .overlay {
                    RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous)
                      .stroke(Color.primary.opacity(0.08), lineWidth: 0.75)
                  }
                } else {
                  previewImage {
                    Image(nsImage: image)
                      .resizable()
                  }
                }
              }
              .onDrag {
                item.makeDragItemProvider()
              }
            } else {
              imageFailurePlaceholder()
            }
          } placeholder: { showSpinner in
            previewImage {
              ZStack {
                Color.primary.opacity(0.06)
                  .frame(
                    idealWidth: HistoryItemDecorator.previewImageSize.width,
                    idealHeight: HistoryItemDecorator.previewImageSize.height
                  )
                if showSpinner {
                  ProgressView()
                    .controlSize(.small)
                    .transition(.opacity)
                }
              }
            }
          } failure: {
            imageFailurePlaceholder()
          }

          if showOCRTextPanel, let ocrText = extractedImageText {
            VStack(alignment: .leading, spacing: 4) {
              HStack {
                Text(verbatim: NSLocalizedString(
                  "preview_ocr_text_header",
                  tableName: "PreviewItemView",
                  bundle: .main,
                  value: "Extracted Text",
                  comment: "OCR text panel header"
                ))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

                Spacer()

                let isCopied = copiedActionKey == "ocr-inline"
                Button {
                  appState.history.copyText(ocrText, paste: false)
                  flashCopiedBadge("ocr-inline")
                } label: {
                  Label(
                    NSLocalizedString(
                      isCopied ? "preview_copied_short" : "preview_copy_short",
                      tableName: "PreviewItemView",
                      bundle: .main,
                      value: isCopied ? "Copied" : "Copy",
                      comment: "Copy OCR text"
                    ),
                    systemImage: isCopied ? "checkmark" : "doc.on.doc"
                  )
                  .font(.caption.weight(.medium))
                  .foregroundStyle(isCopied ? Color.green : Color.accentColor)
                }
                .buttonStyle(.plain)
              }

              ScrollView {
                Text(verbatim: ocrText)
                  .font(.system(size: 12))
                  .textSelection(.enabled)
                  .frame(maxWidth: .infinity, alignment: .topLeading)
              }
              .frame(minHeight: 56, maxHeight: 118)
            }
            .padding(8)
            .background(
              surface.searchFill(isFocused: false),
              in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay {
              RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(surface.subtleSeparator, lineWidth: 0.75)
            }
            .transition(.opacity)
          }
        }
      } else {
        let text = displayedText
        if text.count >= Self.largeTextThreshold {
          LargeTextPreviewView(itemID: item.id, text: text, isMonospaced: usesMonospacedFont)
        } else {
          ScrollView {
            Text(verbatim: text)
              .font(usesMonospacedFont ? .system(size: 12.5, design: .monospaced) : .body)
              .textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .topLeading)
          }
        }
      }

      Spacer(minLength: 0)

      Divider()
        .padding(.bottom)

      if let application = item.application {
        HStack(spacing: 4) {
          Text("Application", tableName: "PreviewItemView")
            .foregroundStyle(.secondary)
          AppImageView(
            appImage: item.applicationImage,
            size: NSSize(width: 11, height: 11)
          )
          Text(application)
            .lineLimit(1)
            .truncationMode(.tail)
        }
      }

      if item.hasImage, let pixelSize = item.imagePixelSize {
        HStack(spacing: 4) {
          Text("Dimensions", tableName: "PreviewItemView")
            .foregroundStyle(.secondary)
          Text("\(Int(pixelSize.width))×\(Int(pixelSize.height))")
            .monospacedDigit()
        }
      }

      HStack(spacing: 4) {
        Text("FirstCopyTime", tableName: "PreviewItemView")
          .foregroundStyle(.secondary)
        Text(item.item.firstCopiedAt, style: .date)
          .monospacedDigit()
        Text(item.item.firstCopiedAt, style: .time)
          .monospacedDigit()
      }

      HStack(spacing: 4) {
        Text("LastCopyTime", tableName: "PreviewItemView")
          .foregroundStyle(.secondary)
        Text(item.item.lastCopiedAt, style: .date)
          .monospacedDigit()
        Text(item.item.lastCopiedAt, style: .time)
          .monospacedDigit()
      }

      HStack(spacing: 4) {
        Text("NumberOfCopies", tableName: "PreviewItemView")
          .foregroundStyle(.secondary)
        Text(String(item.item.numberOfCopies))
          .monospacedDigit()
          .contentTransition(.numericText())
          .animation(
            animateNumericUpdates ? Motion.microPress(reduceMotion: reduceMotion) : nil,
            value: item.item.numberOfCopies
          )
      }
    }
    .controlSize(.small)
    .onAppear {
      observedItemID = item.id
      configureStateForCurrentItem()
    }
    .onChange(of: item.id) { _, newID in
      observedItemID = newID
      if appState.editingPreviewItemID != nil && appState.editingPreviewItemID != newID {
        appState.stopEditingPreview()
      }
      configureStateForCurrentItem()
    }
    .onChange(of: appState.editingPreviewItemID) { _, editingID in
      if editingID == item.id {
        draftText = item.previewText
      }
    }
    .onDisappear {
      copiedBadgeTask?.cancel()
    }
  }

  private func configureStateForCurrentItem() {
    showOCRTextPanel = false
    isImageZoomed = false
    copiedActionKey = nil
    copiedBadgeTask?.cancel()
    if item.isJSON && item.previewText.count <= Self.maxAutoPrettyJSONLength {
      jsonMode = .formatted
    } else {
      jsonMode = .raw
    }
    if appState.editingPreviewItemID == item.id {
      draftText = item.previewText
    }
  }

  private func saveDraft(andPaste: Bool) {
    item.updateTextContent(draftText)
    appState.stopEditingPreview()
    configureStateForCurrentItem()
    if andPaste {
      appState.history.select(item)
    }
  }

  private func flashCopiedBadge(_ key: String) {
    copiedBadgeTask?.cancel()
    copiedActionKey = key
    copiedBadgeTask = Task { @MainActor in
      try? await Task.sleep(for: .seconds(Motion.confirmationFeedbackDurationSeconds))
      guard !Task.isCancelled, copiedActionKey == key else { return }
      copiedActionKey = nil
    }
  }
}

struct LargeTextPreviewView: NSViewRepresentable {
  let itemID: UUID
  let text: String
  var isMonospaced: Bool = false

  private static func textAttributes(isMonospaced: Bool) -> [NSAttributedString.Key: Any] {
    let font = isMonospaced
      ? NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize + 1, weight: .regular)
      : NSFont.systemFont(ofSize: NSFont.systemFontSize)
    return [
      .font: font,
      .foregroundColor: NSColor.labelColor
    ]
  }

  final class Coordinator {
    var lastItemID: UUID?
    var lastText: String = ""
    var lastIsMonospaced: Bool = false
  }

  func makeCoordinator() -> Coordinator {
    Coordinator()
  }

  func makeNSView(context: Context) -> NSScrollView {
    context.coordinator.lastItemID = itemID
    context.coordinator.lastText = text
    context.coordinator.lastIsMonospaced = isMonospaced
    return Self.makeScrollView(text: text, isMonospaced: isMonospaced)
  }

  func updateNSView(_ scrollView: NSScrollView, context: Context) {
    guard let textView = scrollView.documentView as? NSTextView else {
      return
    }

    let itemChanged = context.coordinator.lastItemID != itemID
    if itemChanged || context.coordinator.lastText != text || context.coordinator.lastIsMonospaced != isMonospaced {
      Self.apply(
        text: text,
        to: textView,
        in: scrollView,
        resetScroll: itemChanged,
        isMonospaced: isMonospaced
      )
      context.coordinator.lastItemID = itemID
      context.coordinator.lastText = text
      context.coordinator.lastIsMonospaced = isMonospaced
    }
  }

  static func apply(
    text: String,
    to textView: NSTextView,
    in scrollView: NSScrollView? = nil,
    resetScroll: Bool,
    isMonospaced: Bool = false
  ) {
    let attributes = textAttributes(isMonospaced: isMonospaced)
    if let storage = textView.textStorage {
      storage.beginEditing()
      storage.replaceCharacters(
        in: NSRange(location: 0, length: storage.length),
        with: NSAttributedString(string: text, attributes: attributes)
      )
      storage.endEditing()
    } else {
      textView.string = text
    }

    if resetScroll {
      if let clipView = scrollView?.contentView ?? textView.enclosingScrollView?.contentView {
        clipView.scroll(to: .zero)
        scrollView?.reflectScrolledClipView(clipView)
      } else {
        textView.scroll(NSPoint.zero)
      }
    }
  }

  static func makeScrollView(text: String, isMonospaced: Bool = false) -> NSScrollView {
    let initialFrame = NSRect(x: 0, y: 0, width: 380, height: 420)
    let textView = NSTextView(usingTextLayoutManager: true)
    textView.frame = initialFrame
    textView.isEditable = false
    textView.isSelectable = true
    textView.isRichText = false
    textView.allowsUndo = false
    textView.drawsBackground = false
    textView.isAutomaticQuoteSubstitutionEnabled = false
    textView.isAutomaticDashSubstitutionEnabled = false
    textView.isAutomaticTextReplacementEnabled = false
    textView.isAutomaticSpellingCorrectionEnabled = false
    textView.isAutomaticLinkDetectionEnabled = false
    textView.isAutomaticDataDetectionEnabled = false
    textView.isContinuousSpellCheckingEnabled = false
    textView.isGrammarCheckingEnabled = false
    textView.font = isMonospaced
      ? NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize + 1, weight: .regular)
      : NSFont.systemFont(ofSize: NSFont.systemFontSize)
    textView.textColor = .labelColor
    textView.textContainerInset = .zero
    textView.minSize = .zero
    textView.maxSize = NSSize(
      width: CGFloat.greatestFiniteMagnitude,
      height: CGFloat.greatestFiniteMagnitude
    )
    textView.isVerticallyResizable = true
    textView.isHorizontallyResizable = false
    textView.autoresizingMask = [.width]
    textView.textContainer?.containerSize = NSSize(
      width: initialFrame.width,
      height: CGFloat.greatestFiniteMagnitude
    )
    textView.textContainer?.lineFragmentPadding = 0
    textView.textContainer?.widthTracksTextView = true
    textView.textContainer?.heightTracksTextView = false

    let scrollView = NSScrollView(frame: initialFrame)
    scrollView.documentView = textView
    scrollView.hasVerticalScroller = true
    scrollView.hasHorizontalScroller = false
    scrollView.autohidesScrollers = true
    scrollView.borderType = .noBorder
    scrollView.drawsBackground = false

    apply(text: text, to: textView, in: scrollView, resetScroll: true, isMonospaced: isMonospaced)
    return scrollView
  }
}
