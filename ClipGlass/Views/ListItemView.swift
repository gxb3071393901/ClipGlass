import Defaults
import SwiftUI

enum SelectionAppearance {
  case none
  case topConnection
  case bottomConnection
  case topBottomConnection

  func rect(cornerRadius: CGFloat) -> some Shape {
    var cornerRadii = RectangleCornerRadii()
    switch self {
    case .none:
      cornerRadii.topLeading = cornerRadius
      cornerRadii.topTrailing = cornerRadius
      cornerRadii.bottomLeading = cornerRadius
      cornerRadii.bottomTrailing = cornerRadius
    case .topConnection:
      cornerRadii.bottomLeading = cornerRadius
      cornerRadii.bottomTrailing = cornerRadius
    case .bottomConnection:
      cornerRadii.topLeading = cornerRadius
      cornerRadii.topTrailing = cornerRadius
    case .topBottomConnection:
      break
    }
    return .rect(cornerRadii: cornerRadii)
  }
}

struct ListItemView<Title: View, ID: Hashable>: View {
  var id: ID
  var selectionId: UUID
  var appIcon: ApplicationImage?
  var image: NSImage?
  var showsImagePlaceholder: Bool = false
  var imageSummaryTitle: String? = nil
  var imageSubtitle: String? = nil
  var accessoryImage: NSImage?
  var typeBadgeSystemImage: String? = nil
  var relativeTime: String? = nil
  var attributedTitle: AttributedString?
  var shortcuts: [KeyShortcut]
  var isPinned: Bool = false
  var isSelected: Bool
  var selectionIndex: Int?
  var selectionAppearance: SelectionAppearance = .none
  @ViewBuilder var title: () -> Title

  @Default(.showApplicationIcons) private var showIcons
  @Environment(AppState.self) private var appState
  @Environment(ModifierFlags.self) private var modifierFlags
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Default(.windowMaterial) private var windowMaterial
  @Default(.glassFrostIntensity) private var frostIntensity
  @Default(.imageMaxHeight) private var imageMaxHeight
  @State private var isHovered = false

  private var surface: GlassSurface {
    GlassSurface(
      colorScheme: colorScheme,
      reduceTransparency: reduceTransparency,
      material: windowMaterial,
      frostIntensity: frostIntensity
    )
  }

  private var visibleShortcut: KeyShortcut? {
    return shortcuts.first { $0.isVisible(shortcuts, modifierFlags.flags) }
  }

  /// Suppress hover chrome during keyboard navigation so the screen never
  /// shows two competing highlights at once.
  private var showsHoverHighlight: Bool {
    isHovered && !isSelected && !appState.navigator.isKeyboardNavigating
  }

  /// Keyboard stepping is 0ms instant (no blue smear across rows); pointer
  /// transitions use the subtle 100ms microHover curve.
  private var highlightAnimation: Animation? {
    appState.navigator.isKeyboardNavigating
      ? Motion.instant
      : Motion.microHover(reduceMotion: reduceMotion)
  }

  private var pinTransition: AnyTransition {
    reduceMotion
      ? .opacity
      : .opacity.combined(with: .scale(scale: 0.8))
  }

  private var thumbnailHeight: CGFloat {
    max(32, min(CGFloat(imageMaxHeight), 56))
  }

  private var thumbnailWidth: CGFloat {
    min(72, max(44, thumbnailHeight * 1.35))
  }

  private var isImageRow: Bool {
    image != nil || showsImagePlaceholder
  }

  var body: some View {
    HStack(spacing: 0) {
      if showIcons, let appIcon {
        AppImageView(appImage: appIcon, size: NSSize(width: 20, height: 20))
          .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
          .padding(.leading, 7)
      }

      Spacer()
        .frame(width: showIcons ? 8 : 11)

      if let accessoryImage {
        Image(nsImage: accessoryImage)
          .accessibilityIdentifier("copy-history-item")
          .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
          .padding(.trailing, 8)
          .padding(.vertical, 6)
      } else if !isImageRow, let badgeName = typeBadgeSystemImage {
        Image(systemName: badgeName)
          .font(.system(size: 11, weight: .medium))
          .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
          .frame(width: 15, alignment: .center)
          .padding(.trailing, 6)
          .accessibilityHidden(true)
      }

      if isImageRow {
        HStack(spacing: 9) {
          Group {
            if let image {
              Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: thumbnailWidth, height: thumbnailHeight)
                .clipped()
                .accessibilityIdentifier("copy-history-item")
                .accessibilityLabel(Text(verbatim: NSLocalizedString(
                  "image_history_item",
                  bundle: .main,
                  value: "Image",
                  comment: "Accessibility label for image clipboard item"
                )))
                .transition(.opacity)
            } else {
              Color.primary.opacity(0.06)
                .frame(width: thumbnailWidth, height: thumbnailHeight)
                .overlay {
                  Image(systemName: "photo")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                }
                .accessibilityLabel(Text(verbatim: NSLocalizedString(
                  "image_loading",
                  bundle: .main,
                  value: "Loading image preview",
                  comment: "Accessibility label for loading image preview"
                )))
                .transition(.opacity)
            }
          }
          .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
          .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
              .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
          }

          VStack(alignment: .leading, spacing: 2) {
            if let attributedTitle {
              Text(attributedTitle)
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(.primary)
            } else {
              Text(verbatim: imageSummaryTitle ?? NSLocalizedString(
                "image_history_item",
                bundle: .main,
                value: "Image",
                comment: "Fallback image row label"
              ))
              .lineLimit(1)
              .truncationMode(.tail)
              .foregroundStyle(.primary)
            }

            if let imageSubtitle, !imageSubtitle.isEmpty {
              Text(verbatim: imageSubtitle)
                .font(.system(size: 10.5).monospacedDigit())
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(.secondary)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 5)
        .padding(.trailing, 8)
      } else {
        ListItemTitleView(attributedTitle: attributedTitle, title: title)
          .padding(.trailing, 8)
      }

      Spacer(minLength: 6)

      HStack(spacing: 5) {
        if !isImageRow, let relativeTime, !relativeTime.isEmpty {
          Text(verbatim: relativeTime)
            .font(.system(size: 10.5).monospacedDigit())
            .foregroundStyle(isSelected ? .secondary : .tertiary)
            .lineLimit(1)
            .fixedSize()
        }

        if isPinned {
          Image(systemName: "pin.fill")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityLabel(Text("preferences_pins"))
            .transition(pinTransition)
        }

        if let index = selectionIndex {
          Text("\(index + 1)")
            .font(.caption2.monospacedDigit().weight(.semibold))
            .frame(minWidth: 12, alignment: .center)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(
              Color.accentColor.opacity(isSelected ? 0.24 : 0.14),
              in: RoundedRectangle(cornerRadius: 5, style: .continuous)
            )
            .foregroundStyle(Color.accentColor)
            .fixedSize()
        }

        if let visibleShortcut {
          KeyboardShortcutView(shortcut: visibleShortcut, isSelected: isSelected)
            .transition(.opacity)
        }
      }
      .animation(Motion.microPress(reduceMotion: reduceMotion), value: isPinned)
      .animation(Motion.microHover(reduceMotion: reduceMotion), value: visibleShortcut?.description)
      .padding(.trailing, 10)
    }
    .animation(Motion.microFade(reduceMotion: reduceMotion), value: image != nil)
    .frame(minHeight: Popup.itemHeight)
    .id(id)
    .frame(maxWidth: .infinity, alignment: .leading)
    .foregroundStyle(.primary)
    // macOS 26 broke hovering if no background is present.
    // The slight opacity white background is a workaround.
    .background(.white.opacity(0.001))
    .background {
      selectionAppearance.rect(cornerRadius: Popup.cornerRadius)
        .fill(surface.rowFill(isSelected: isSelected, isHovered: showsHoverHighlight))
        .animation(highlightAnimation, value: isSelected)
        .animation(Motion.microHover(reduceMotion: reduceMotion), value: showsHoverHighlight)
    }
    .overlay {
      selectionAppearance.rect(cornerRadius: Popup.cornerRadius)
        .stroke(
          surface.rowStroke(isSelected: isSelected, isHovered: showsHoverHighlight),
          lineWidth: 0.75
        )
        .animation(highlightAnimation, value: isSelected)
        .animation(Motion.microHover(reduceMotion: reduceMotion), value: showsHoverHighlight)
    }
    .overlay(alignment: .leading) {
      Capsule()
        .fill(Color(nsColor: .selectedContentBackgroundColor))
        .frame(width: 3, height: 18)
        .scaleEffect(y: (isSelected || reduceMotion) ? 1 : 0.4, anchor: .center)
        .opacity(isSelected ? 1 : 0)
        .padding(.leading, 4)
        .animation(highlightAnimation, value: isSelected)
        .accessibilityHidden(true)
    }
    .clipShape(selectionAppearance.rect(cornerRadius: Popup.cornerRadius))
    .contentShape(selectionAppearance.rect(cornerRadius: Popup.cornerRadius))
    .padding(.vertical, Popup.itemSpacing / 2)
    .onHover { isHovered = $0 }
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .hoverSelectionId(selectionId)
  }
}
