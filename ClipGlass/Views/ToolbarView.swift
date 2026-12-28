import Defaults
import KeyboardShortcuts
import SwiftUI

private struct ToolbarSurfaceAppearance: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Default(.windowMaterial) private var windowMaterial
  @Default(.glassFrostIntensity) private var frostIntensity

  let isHovered: Bool
  let isPressed: Bool
  let isActive: Bool

  private var surface: GlassSurface {
    GlassSurface(
      colorScheme: colorScheme,
      reduceTransparency: reduceTransparency,
      material: windowMaterial,
      frostIntensity: frostIntensity
    )
  }

  func body(content: Content) -> some View {
    content
      .foregroundStyle(isActive ? Color.accentColor : Color.primary)
      .background(
        surface.controlFill(isHovered: isHovered, isPressed: isPressed, isActive: isActive),
        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .strokeBorder(surface.controlStroke(isHovered: isHovered, isActive: isActive), lineWidth: 0.75)
      }
      .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
      .scaleEffect(isPressed && !reduceMotion ? 0.95 : 1)
      .opacity(isEnabled ? 1 : 0.42)
      .animation(Motion.microHover(reduceMotion: reduceMotion), value: isHovered)
      .animation(Motion.microPress(reduceMotion: reduceMotion), value: isPressed)
      .animation(Motion.microFade(reduceMotion: reduceMotion), value: isActive)
      .animation(Motion.microFade(reduceMotion: reduceMotion), value: isEnabled)
  }
}

private struct ToolbarSurfaceButtonStyle: ButtonStyle {
  let isHovered: Bool
  let isActive: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .modifier(
        ToolbarSurfaceAppearance(
          isHovered: isHovered,
          isPressed: configuration.isPressed,
          isActive: isActive
        )
      )
  }
}

private struct KeyboardShortcutHelpModifier: ViewModifier {
  let name: KeyboardShortcuts.Name
  let key: String
  let tableName: String
  let comment: String = ""
  let replacementKey: String
  let fallbackKey: String
  let fallbackValue: String

  func body(content: Content) -> some View {
    let fallback = NSLocalizedString(
      fallbackKey,
      bundle: .main,
      value: fallbackValue,
      comment: "Toolbar action help"
    )
    if let shortcut = KeyboardShortcuts.Shortcut(name: name) {
      let localized = NSLocalizedString(key, tableName: tableName, comment: comment)
      content
        .help(
          Text(
            (localized.isEmpty ? fallback : localized)
              .replacingOccurrences(
                of: "{\(replacementKey)}",
                with: shortcut.description
              )
          )
        )
    } else {
      content.help(Text(fallback))
    }
  }
}

private struct QuickActionRowButton: View {
  let title: String
  let systemImage: String
  var shortcutHint: String? = nil
  var isDestructive: Bool = false
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: systemImage)
          .font(.system(size: 12, weight: .medium))
          .frame(width: 16, alignment: .center)
        Text(verbatim: title)
          .font(.system(size: 12.5))
          .lineLimit(1)
        Spacer(minLength: 12)
        if let shortcutHint {
          Text(verbatim: shortcutHint)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
        }
      }
      .foregroundStyle(isDestructive ? Color.red : Color.primary)
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        isHovered ? Color.primary.opacity(0.08) : Color.clear,
        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
      )
      .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
  }
}

private struct QuickActionsPopoverView: View {
  @Environment(AppState.self) private var appState
  let item: HistoryItemDecorator
  let dismiss: () -> Void

  private var extractedImageText: String? {
    guard item.hasImage else { return nil }
    let trimmed = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : item.title
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      QuickActionRowButton(
        title: NSLocalizedString(
          Defaults[.pasteByDefault] ? "action_paste" : "action_copy",
          bundle: .main,
          value: Defaults[.pasteByDefault] ? "Paste" : "Copy",
          comment: "Primary action"
        ),
        systemImage: "doc.on.clipboard",
        shortcutHint: "↵"
      ) {
        dismiss()
        appState.history.select(item)
      }

      if item.canEditText {
        QuickActionRowButton(
          title: NSLocalizedString("action_paste_plain_text", bundle: .main, value: "Paste as Plain Text", comment: "Paste plain text"),
          systemImage: "doc.plaintext"
        ) {
          dismiss()
          appState.history.selectPlainText(item)
        }

        QuickActionRowButton(
          title: NSLocalizedString("action_edit_item", bundle: .main, value: "Edit…", comment: "Edit item"),
          systemImage: "pencil",
          shortcutHint: "⌘E"
        ) {
          dismiss()
          appState.startEditingSelectedItem()
        }
      }

      if let url = item.primaryURL {
        Divider().padding(.vertical, 3)

        QuickActionRowButton(
          title: NSLocalizedString("action_open_url", bundle: .main, value: "Open in Browser", comment: "Open URL"),
          systemImage: "safari"
        ) {
          dismiss()
          appState.openURL(url)
        }

        if ContentClassifier.hasTrackingParameters(in: url) {
          QuickActionRowButton(
            title: NSLocalizedString("action_copy_clean_url", bundle: .main, value: "Copy Clean URL", comment: "Copy clean URL"),
            systemImage: "sparkles"
          ) {
            dismiss()
            let cleaned = ContentClassifier.stripTrackingParameters(from: url).absoluteString
            appState.history.copyText(cleaned, paste: false)
          }
        }
      }

      if item.isJSON {
        Divider().padding(.vertical, 3)

        if let formatted = ContentClassifier.prettyPrintedJSON(from: item.previewText) {
          QuickActionRowButton(
            title: NSLocalizedString("action_copy_formatted_json", bundle: .main, value: "Copy Formatted JSON", comment: "Copy formatted JSON"),
            systemImage: "curlybraces"
          ) {
            dismiss()
            appState.history.copyText(formatted, paste: false)
          }
        }

        if let minified = ContentClassifier.minifiedJSON(from: item.previewText) {
          QuickActionRowButton(
            title: NSLocalizedString("action_copy_minified_json", bundle: .main, value: "Copy Minified JSON", comment: "Copy minified JSON"),
            systemImage: "arrow.down.right.and.arrow.up.left"
          ) {
            dismiss()
            appState.history.copyText(minified, paste: false)
          }
        }
      }

      if item.hasImage {
        Divider().padding(.vertical, 3)

        if let text = extractedImageText {
          QuickActionRowButton(
            title: NSLocalizedString("CopyExtractedText", tableName: "PreviewItemView", bundle: .main, value: "Copy extracted text", comment: "Copy OCR text"),
            systemImage: "text.viewfinder"
          ) {
            dismiss()
            appState.history.copyText(text, paste: false)
          }
        }

        QuickActionRowButton(
          title: NSLocalizedString("action_save_image_png", bundle: .main, value: "Save Image as PNG…", comment: "Save image"),
          systemImage: "square.and.arrow.down"
        ) {
          dismiss()
          appState.saveImageAsPNG(item)
        }
      }

      if item.hasFiles {
        Divider().padding(.vertical, 3)

        QuickActionRowButton(
          title: NSLocalizedString("action_reveal_in_finder", bundle: .main, value: "Reveal in Finder", comment: "Reveal in Finder"),
          systemImage: "folder"
        ) {
          dismiss()
          appState.revealInFinder(item)
        }

        QuickActionRowButton(
          title: NSLocalizedString("action_copy_file_path", bundle: .main, value: "Copy Path", comment: "Copy path"),
          systemImage: "doc.on.doc"
        ) {
          dismiss()
          let paths = item.item.fileURLs.map(\.path).joined(separator: "\n")
          appState.history.copyText(paths, paste: false)
        }
      }

      Divider().padding(.vertical, 3)

      QuickActionRowButton(
        title: NSLocalizedString(item.isPinned ? "unpin_action" : "pin_action", bundle: .main, value: item.isPinned ? "Unpin" : "Pin", comment: "Toggle pin"),
        systemImage: item.isPinned ? "pin.slash" : "pin"
      ) {
        dismiss()
        Motion.withSnappyAnimation {
          appState.history.togglePin(item)
        }
      }

      QuickActionRowButton(
        title: NSLocalizedString("delete_action", bundle: .main, value: "Delete", comment: "Delete item"),
        systemImage: "trash",
        isDestructive: true
      ) {
        dismiss()
        Motion.withSnappyAnimation {
          appState.history.delete(item)
        }
      }
    }
    .padding(6)
    .frame(minWidth: 210)
  }
}

struct ToolbarButton<Label: View>: View {
  @Environment(AppState.self) private var appState
  @State private var isHovered = false
  @State private var dragLockToken = UUID()

  var isActive: Bool = false
  let action: @MainActor () -> Void
  let label: () -> Label

  var body: some View {
    Button(action: action) {
      label()
        .font(.system(size: 13, weight: .medium))
        .frame(width: 28, height: 28)
    }
    .buttonStyle(ToolbarSurfaceButtonStyle(isHovered: isHovered, isActive: isActive))
    .onHover { inside in
      isHovered = inside
      appState.appDelegate?.panel.setDragBlocked(inside, token: dragLockToken)
    }
    .onDisappear {
      isHovered = false
      appState.appDelegate?.panel.setDragBlocked(false, token: dragLockToken)
    }
  }

  func shortcutKeyHelp(
    name: KeyboardShortcuts.Name,
    key: String,
    tableName: String,
    replacementKey: String,
    fallbackKey: String,
    fallbackValue: String
  ) -> some View {
    self.modifier(
      KeyboardShortcutHelpModifier(
        name: name,
        key: key,
        tableName: tableName,
        replacementKey: replacementKey,
        fallbackKey: fallbackKey,
        fallbackValue: fallbackValue
      )
    )
  }
}

struct ToolbarView: View {
  @Environment(AppState.self) private var appState
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var copiedOCRItemID: UUID?
  @State private var ocrFeedbackTask: Task<Void, Never>?

  private var shouldUnpin: Bool {
    return appState.navigator.selection.items.allSatisfy { $0.isPinned }
  }

  private var pinActionDisabled: Bool {
    return appState.navigator.selection.items.contains { $0.isPinned }
      && appState.navigator.selection.items.contains { !$0.isPinned }
  }

  private var singleSelectedItem: HistoryItemDecorator? {
    guard appState.navigator.selection.count == 1 else { return nil }
    return appState.navigator.selection.first
  }

  private var selectedImageItem: HistoryItemDecorator? {
    guard let item = singleSelectedItem, item.hasImage else {
      return nil
    }

    return item
  }

  private var selectedImageText: String? {
    guard let item = selectedImageItem else {
      return nil
    }

    let text = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? nil : item.title
  }

  private var isOCRCopiedForSelection: Bool {
    guard let id = selectedImageItem?.id else { return false }
    return copiedOCRItemID == id
  }

  private var conditionalButtonTransition: AnyTransition {
    reduceMotion
      ? .opacity
      : .opacity.combined(with: .scale(scale: 0.92))
  }

  private var ocrHelpText: String {
    if isOCRCopiedForSelection {
      return NSLocalizedString(
        "CopyExtractedTextDone",
        tableName: "PreviewItemView",
        bundle: .main,
        value: "Extracted text copied",
        comment: "OCR text copied confirmation"
      )
    }
    return NSLocalizedString(
      "CopyExtractedText",
      tableName: "PreviewItemView",
      bundle: .main,
      value: "Copy extracted text",
      comment: "Copy OCR extracted text action"
    )
  }

  var body: some View {
    @Bindable var appState = appState

    HStack(spacing: 6) {
      if !appState.navigator.selection.isEmpty {
        Spacer()

        if let textItem = singleSelectedItem, textItem.canEditText {
          let isEditing = appState.editingPreviewItemID == textItem.id
          ToolbarButton(isActive: isEditing) {
            if isEditing {
              appState.stopEditingPreview()
            } else {
              appState.startEditingSelectedItem()
            }
          } label: {
            Image(systemName: isEditing ? "pencil.slash" : "pencil")
              .contentTransition(.symbolEffect(.replace))
          }
          .help(Text(verbatim: NSLocalizedString(
            "action_edit_tooltip",
            bundle: .main,
            value: "Edit text (⌘E)",
            comment: "Edit text toolbar tooltip"
          )))
          .accessibilityLabel(Text(verbatim: NSLocalizedString(
            "action_edit_item",
            bundle: .main,
            value: "Edit…",
            comment: "Edit text accessibility label"
          )))
          .transition(conditionalButtonTransition)
        }

        if let imageItem = selectedImageItem {
          ToolbarButton {
            copyExtractedText(for: imageItem)
          } label: {
            Image(systemName: isOCRCopiedForSelection ? "checkmark" : "text.viewfinder")
              .foregroundStyle(isOCRCopiedForSelection ? Color.green : Color.primary)
              .contentTransition(.symbolEffect(.replace))
          }
          .help(Text(verbatim: ocrHelpText))
          .accessibilityLabel(Text(verbatim: ocrHelpText))
          .disabled(selectedImageText == nil)
          .transition(conditionalButtonTransition)
        }

        ToolbarButton(isActive: shouldUnpin) {
          appState.togglePin()
        } label: {
          Image(systemName: shouldUnpin ? "pin.slash" : "pin")
            .contentTransition(.symbolEffect(.replace))
        }
        .shortcutKeyHelp(
          name: .pin,
          key: shouldUnpin ? "UnpinKey" : "PinKey",
          tableName: "PreviewItemView",
          replacementKey: "pinKey",
          fallbackKey: shouldUnpin ? "unpin_action" : "pin_action",
          fallbackValue: shouldUnpin ? "Unpin" : "Pin"
        )
        .accessibilityLabel(Text(verbatim: NSLocalizedString(
          shouldUnpin ? "unpin_action" : "pin_action",
          bundle: .main,
          value: shouldUnpin ? "Unpin" : "Pin",
          comment: "Toolbar action"
        )))
        .disabled(pinActionDisabled)

        ToolbarButton {
          appState.deleteSelection()
        } label: {
          Image(systemName: "trash")
        }
        .shortcutKeyHelp(
          name: .delete,
          key: "DeleteKey",
          tableName: "PreviewItemView",
          replacementKey: "deleteKey",
          fallbackKey: "delete_action",
          fallbackValue: "Delete"
        )
        .accessibilityLabel(Text(verbatim: NSLocalizedString(
          "delete_action",
          bundle: .main,
          value: "Delete",
          comment: "Toolbar action"
        )))

        if let activeItem = singleSelectedItem {
          ToolbarButton(isActive: appState.isQuickActionsPresented) {
            appState.isQuickActionsPresented.toggle()
          } label: {
            Image(systemName: "ellipsis")
          }
          .help(Text(verbatim: NSLocalizedString(
            "action_quick_actions_tooltip",
            bundle: .main,
            value: "Quick Actions (⌘K)",
            comment: "Quick actions toolbar tooltip"
          )))
          .accessibilityLabel(Text(verbatim: NSLocalizedString(
            "action_quick_actions_tooltip",
            bundle: .main,
            value: "Quick Actions (⌘K)",
            comment: "Quick actions accessibility label"
          )))
          .popover(isPresented: $appState.isQuickActionsPresented, arrowEdge: .bottom) {
            QuickActionsPopoverView(item: activeItem) {
              appState.isQuickActionsPresented = false
            }
          }
          .transition(conditionalButtonTransition)
        }
      }

      if appState.navigator.pasteStackSelected {
        Spacer()
        ToolbarButton {
          appState.removePasteStack()
        } label: {
          Image(systemName: "stop")
        }
        .help(Text(verbatim: NSLocalizedString(
          "stop_paste_stack",
          bundle: .main,
          value: "Stop paste stack",
          comment: "Toolbar action to stop paste stack"
        )))
        .accessibilityLabel(Text(verbatim: NSLocalizedString(
          "stop_paste_stack",
          bundle: .main,
          value: "Stop paste stack",
          comment: "Toolbar action to stop paste stack"
        )))
        .transition(conditionalButtonTransition)
      }
    }
    .animation(Motion.microFade(reduceMotion: reduceMotion), value: selectedImageItem?.id != nil)
    .animation(Motion.microPress(reduceMotion: reduceMotion), value: shouldUnpin)
    .animation(Motion.microPress(reduceMotion: reduceMotion), value: isOCRCopiedForSelection)
    .onChange(of: selectedImageItem?.id) { _, _ in
      resetOCRFeedback()
    }
    .onDisappear {
      resetOCRFeedback()
    }
  }

  @MainActor
  private func copyExtractedText(for item: HistoryItemDecorator) {
    guard let selectedImageText else { return }
    Clipboard.shared.copyInApp(selectedImageText)

    ocrFeedbackTask?.cancel()
    copiedOCRItemID = item.id

    let announcement = NSLocalizedString(
      "CopyExtractedTextDone",
      tableName: "PreviewItemView",
      bundle: .main,
      value: "Extracted text copied",
      comment: "VoiceOver announcement after copying OCR text"
    )
    Motion.announce(announcement)

    let targetID = item.id
    ocrFeedbackTask = Task { @MainActor in
      try? await Task.sleep(for: .seconds(Motion.confirmationFeedbackDurationSeconds))
      guard !Task.isCancelled, copiedOCRItemID == targetID else { return }
      copiedOCRItemID = nil
    }
  }

  private func resetOCRFeedback() {
    ocrFeedbackTask?.cancel()
    ocrFeedbackTask = nil
    copiedOCRItemID = nil
  }
}

struct ToolbarMenu<Content: View, Label: View>: View {
  @Environment(AppState.self) private var appState
  @State private var isHovered = false
  @State private var dragLockToken = UUID()

  var isActive: Bool = false
  @ViewBuilder var content: () -> Content
  @ViewBuilder var label: () -> Label

  var body: some View {
    Menu(content: content) {
      label()
        .font(.system(size: 13, weight: .medium))
        .frame(width: 28, height: 28)
        .modifier(
          ToolbarSurfaceAppearance(
            isHovered: isHovered,
            isPressed: false,
            isActive: isActive
          )
        )
    }
    .menuStyle(.borderlessButton)
    .menuIndicator(.hidden)
    .fixedSize()
    .onHover { inside in
      isHovered = inside
      appState.appDelegate?.panel.setDragBlocked(inside, token: dragLockToken)
    }
    .onDisappear {
      isHovered = false
      appState.appDelegate?.panel.setDragBlocked(false, token: dragLockToken)
    }
  }
}
