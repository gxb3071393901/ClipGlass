import Defaults
import SwiftUI

struct SlideoutContentView: View {
  @Environment(AppState.self) var appState
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Default(.windowMaterial) private var windowMaterial
  @Default(.glassFrostIntensity) private var frostIntensity

  private var surface: GlassSurface {
    GlassSurface(
      colorScheme: colorScheme,
      reduceTransparency: reduceTransparency,
      material: windowMaterial,
      frostIntensity: frostIntensity
    )
  }

  private var isOpen: Bool {
    appState.preview.state.isOpen
  }

  private var contentSlideOffset: CGFloat {
    guard !reduceMotion, !isOpen else { return 0 }
    return appState.preview.placement == .right
      ? -Motion.slideoutContentOffset
      : Motion.slideoutContentOffset
  }

  var body: some View {
    VStack(spacing: 10) {
      ToolbarView()

      if let item = appState.navigator.leadHistoryItem {
        PreviewItemView(item: item)
      } else if let pasteStack = appState.history.pasteStack,
        appState.navigator.pasteStackSelected {
        PasteStackPreviewView(pasteStack: pasteStack)
      } else {
        EmptyView()
      }
    }
    .padding(12)
    .background(
      surface.insetCardFill,
      in: RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous)
    )
    .overlay {
      RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous)
        .strokeBorder(surface.insetCardStroke, lineWidth: 0.75)
    }
    .padding(.horizontal, Popup.horizontalPadding)
    .padding(.bottom, Popup.verticalPadding)
    .padding(.top, Popup.verticalPadding + 2)
    .opacity(isOpen ? 1 : 0)
    .offset(x: contentSlideOffset)
    .animation(Motion.layoutSlideout(reduceMotion: reduceMotion), value: isOpen)
  }
}
