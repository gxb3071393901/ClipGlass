import Defaults
import SwiftUI

/// Shared context-aware action items used by both right-click context menus
/// on history rows and the `⌘K` Quick Actions menu in the preview toolbar.
struct HistoryItemActionsMenuContent: View {
  @Environment(AppState.self) private var appState
  let item: HistoryItemDecorator

  private var extractedImageText: String? {
    guard item.hasImage else { return nil }
    let trimmed = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : item.title
  }

  var body: some View {
    Button {
      appState.history.select(item)
    } label: {
      Label(
        NSLocalizedString(
          Defaults[.pasteByDefault] ? "action_paste" : "action_copy",
          bundle: .main,
          value: Defaults[.pasteByDefault] ? "Paste" : "Copy",
          comment: "Primary clipboard action"
        ),
        systemImage: "doc.on.clipboard"
      )
    }

    if item.canEditText {
      Button {
        appState.history.selectPlainText(item)
      } label: {
        Label(
          NSLocalizedString(
            "action_paste_plain_text",
            bundle: .main,
            value: "Paste as Plain Text",
            comment: "Paste plain text without formatting"
          ),
          systemImage: "doc.plaintext"
        )
      }

      Button {
        appState.navigator.select(item: item)
        appState.startEditingSelectedItem()
      } label: {
        Label(
          NSLocalizedString(
            "action_edit_item",
            bundle: .main,
            value: "Edit…",
            comment: "Edit text item inline"
          ),
          systemImage: "pencil"
        )
      }
    }

    if let url = item.primaryURL {
      Divider()

      Button {
        appState.openURL(url)
      } label: {
        Label(
          NSLocalizedString(
            "action_open_url",
            bundle: .main,
            value: "Open in Browser",
            comment: "Open URL in default browser"
          ),
          systemImage: "safari"
        )
      }

      if ContentClassifier.hasTrackingParameters(in: url) {
        Button {
          let cleaned = ContentClassifier.stripTrackingParameters(from: url).absoluteString
          appState.history.copyText(cleaned, paste: false)
        } label: {
          Label(
            NSLocalizedString(
              "action_copy_clean_url",
              bundle: .main,
              value: "Copy Clean URL",
              comment: "Copy URL with tracking parameters removed"
            ),
            systemImage: "sparkles"
          )
        }
      }
    }

    if item.isJSON {
      Divider()

      if let formatted = ContentClassifier.prettyPrintedJSON(from: item.previewText) {
        Button {
          appState.history.copyText(formatted, paste: false)
        } label: {
          Label(
            NSLocalizedString(
              "action_copy_formatted_json",
              bundle: .main,
              value: "Copy Formatted JSON",
              comment: "Copy pretty-printed JSON"
            ),
            systemImage: "curlybraces"
          )
        }
      }

      if let minified = ContentClassifier.minifiedJSON(from: item.previewText) {
        Button {
          appState.history.copyText(minified, paste: false)
        } label: {
          Label(
            NSLocalizedString(
              "action_copy_minified_json",
              bundle: .main,
              value: "Copy Minified JSON",
              comment: "Copy single-line minified JSON"
            ),
            systemImage: "arrow.down.right.and.arrow.up.left"
          )
        }
      }
    }

    if item.hasImage {
      Divider()

      if let text = extractedImageText {
        Button {
          appState.history.copyText(text, paste: false)
        } label: {
          Label(
            NSLocalizedString(
              "CopyExtractedText",
              tableName: "PreviewItemView",
              bundle: .main,
              value: "Copy extracted text",
              comment: "Copy OCR extracted text"
            ),
            systemImage: "text.viewfinder"
          )
        }
      }

      Button {
        appState.saveImageAsPNG(item)
      } label: {
        Label(
          NSLocalizedString(
            "action_save_image_png",
            bundle: .main,
            value: "Save Image as PNG…",
            comment: "Save clipboard image to PNG file"
          ),
          systemImage: "square.and.arrow.down"
        )
      }
    }

    if item.hasFiles {
      Divider()

      Button {
        appState.revealInFinder(item)
      } label: {
        Label(
          NSLocalizedString(
            "action_reveal_in_finder",
            bundle: .main,
            value: "Reveal in Finder",
            comment: "Reveal copied file in Finder"
          ),
          systemImage: "folder"
        )
      }

      Button {
        let paths = item.item.fileURLs.map(\.path).joined(separator: "\n")
        appState.history.copyText(paths, paste: false)
      } label: {
        Label(
          NSLocalizedString(
            "action_copy_file_path",
            bundle: .main,
            value: "Copy Path",
            comment: "Copy file path string"
          ),
          systemImage: "doc.on.doc"
        )
      }
    }

    Divider()

    Button {
      Motion.withSnappyAnimation {
        appState.history.togglePin(item)
      }
    } label: {
      Label(
        NSLocalizedString(
          item.isPinned ? "unpin_action" : "pin_action",
          bundle: .main,
          value: item.isPinned ? "Unpin" : "Pin",
          comment: "Pin or unpin item"
        ),
        systemImage: item.isPinned ? "pin.slash" : "pin"
      )
    }

    Button(role: .destructive) {
      Motion.withSnappyAnimation {
        appState.history.delete(item)
      }
    } label: {
      Label(
        NSLocalizedString(
          "delete_action",
          bundle: .main,
          value: "Delete",
          comment: "Delete item"
        ),
        systemImage: "trash"
      )
    }
  }
}

struct HistoryItemView: View {
  @Bindable var item: HistoryItemDecorator
  var previous: HistoryItemDecorator?
  var next: HistoryItemDecorator?
  var index: Int

  private var visualIndex: Int? {
    if appState.navigator.isMultiSelectInProgress && item.selectionIndex >= 0 {
      return item.selectionIndex
    }
    return nil
  }

  private var selectionAppearance: SelectionAppearance {
    if #available(macOS 26.0, *) {
      // Tahoe's card layout keeps each selected item visually distinct.
      return .none
    }

    let previousSelected = previous?.isSelected ?? false
    let nextSelected = next?.isSelected ?? false
    switch (previousSelected, nextSelected) {
    case (true, false):
      return .topConnection
    case (false, true):
      return .bottomConnection
    case (true, true):
      return .topBottomConnection
    default:
      return .none
    }
  }

  @Default(.showHexColorSwatch) private var showHexColorSwatch
  @Environment(AppState.self) private var appState

  private var colorSwatchImage: NSImage? {
    guard showHexColorSwatch else { return nil }
    return ColorImage.from(item.title)
  }

  var body: some View {
    ListItemView(
      id: item.id,
      selectionId: item.id,
      appIcon: item.applicationImage,
      image: item.thumbnailImage,
      showsImagePlaceholder: item.hasImage,
      imageSummaryTitle: item.hasImage ? item.imageSummaryTitle : nil,
      imageSubtitle: item.hasImage ? item.imageMetadataSubtitle() : nil,
      accessoryImage: item.thumbnailImage != nil ? nil : colorSwatchImage,
      typeBadgeSystemImage: item.badgeSystemImage,
      relativeTime: item.hasImage ? nil : item.relativeTimeText(),
      attributedTitle: item.attributedTitle,
      shortcuts: item.shortcuts,
      isPinned: item.isPinned,
      isSelected: item.isSelected,
      selectionIndex: visualIndex,
      selectionAppearance: selectionAppearance
    ) {
      Text(verbatim: item.title)
    }
    .task(id: item.imageRevision) {
      if item.hasImage {
        item.ensureThumbnailImage()
      }
    }
    .onTapGesture {
      activateItem()
    }
    .onDrag {
      item.makeDragItemProvider()
    }
    .contextMenu {
      HistoryItemActionsMenuContent(item: item)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(Text(verbatim: accessibilityTitle))
    .accessibilityHint(Text(verbatim: NSLocalizedString(
      "history_item_action_hint",
      bundle: .main,
      value: "Copies this item and pastes it when automatic paste is enabled.",
      comment: "Accessibility hint for a clipboard history item"
    )))
    .accessibilityAddTraits(.isButton)
    .accessibilityAction { activateItem() }
  }

  private var accessibilityTitle: String {
    let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !title.isEmpty { return title }
    return NSLocalizedString(
      item.hasImage ? "image_history_item" : "clipboard_history_item",
      bundle: .main,
      value: item.hasImage ? "Image" : "Clipboard item",
      comment: "Accessibility label for clipboard history item"
    )
  }

  private func activateItem() {
    if NSEvent.modifierFlags.contains(.command) && appState.multiSelectionEnabled {
      appState.navigator.addToSelection(item: item)
    } else {
      Task { @MainActor in
        appState.history.select(item)
      }
    }
  }
}
