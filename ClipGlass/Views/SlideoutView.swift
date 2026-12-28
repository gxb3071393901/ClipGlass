import Defaults
import SwiftUI

private struct ConditionalWidthModifier: ViewModifier {
  var width: CGFloat
  var condition: Bool

  func body(content: Content) -> some View {
    if condition {
      content
        .frame(width: width)
    } else {
      content
    }
  }
}

extension View {
  fileprivate func conditionalWidth(_ width: CGFloat, condition: Bool)
    -> some View {
    self.modifier(
      ConditionalWidthModifier(width: width, condition: condition)
    )
  }
}

struct SlideoutView<Content, Slideout>: View
where Content: View, Slideout: View {
  @Environment(AppState.self) private var appState
  @Environment(\.layoutDirection) private var interfaceLayoutDirection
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

  @State private var isDividerHovered = false
  @State private var isDividerDragging = false
  @State private var isResizeCursorPushed = false
  @State private var dragStartSlideoutWidth: CGFloat?
  @State private var dragLockToken = UUID()

  let controller: SlideoutController

  @ViewBuilder var content: () -> Content
  @ViewBuilder var slideout: () -> Slideout

  var leftToRight: Bool {
    return controller.placement == .right
  }
  var isAnimating: Bool {
    return controller.state.isAnimating
  }

  var isContentResizing: Bool {
    return controller.resizingMode == .content
  }
  var isSlideoutResizing: Bool {
    return controller.resizingMode == .slideout
  }

  private func updateResizeCursor(active: Bool) {
    if active {
      guard !isResizeCursorPushed else { return }
      if #available(macOS 15.0, *) {
        NSCursor.columnResize.push()
      } else {
        NSCursor.resizeLeftRight.push()
      }
      isResizeCursorPushed = true
    } else {
      guard isResizeCursorPushed else { return }
      NSCursor.pop()
      isResizeCursorPushed = false
    }
  }

  @ViewBuilder
  private func resizeDivider() -> some View {
    let showHandle = (isDividerHovered || isDividerDragging) && controller.state == .open

    ZStack {
      Rectangle()
        .fill(surface.subtleSeparator)
        .frame(width: 1)
        .padding(.vertical, Popup.verticalPadding + 6)

      Capsule()
        .fill(
          isDividerDragging
            ? Color.accentColor.opacity(0.75)
            : Color.secondary.opacity(0.45)
        )
        .frame(
          width: isDividerDragging ? 3 : 2.5,
          height: isDividerDragging ? 36 : 26
        )
        .opacity(showHandle ? 1 : 0)
        .animation(Motion.microHover(reduceMotion: reduceMotion), value: showHandle)
        .animation(Motion.microHover(reduceMotion: reduceMotion), value: isDividerDragging)
        .allowsHitTesting(false)
    }
    .padding(.horizontal, Popup.horizontalPadding)
    // macOS 26 broke gestures if no background is present.
    // The slight opacity white background is a workaround.
    .background(Color.white.opacity(0.001))
    .onHover { inside in
      isDividerHovered = inside
      let block = inside || isDividerDragging
      appState.appDelegate?.panel.setDragBlocked(block, token: dragLockToken)
      updateResizeCursor(active: block && controller.state == .open)
    }
    .gesture(
      DragGesture(minimumDistance: 1)
        .onChanged { value in
          guard controller.state == .open, let window = controller.nswindow else { return }
          if !isDividerDragging {
            isDividerDragging = true
            dragStartSlideoutWidth = controller.slideoutResizeWidth > 0
              ? controller.slideoutResizeWidth
              : controller.slideoutWidth
            appState.appDelegate?.panel.setDragBlocked(true, token: dragLockToken)
            updateResizeCursor(active: true)
          }

          let baseSlideout = dragStartSlideoutWidth ?? controller.slideoutWidth
          let delta = (leftToRight ? -1 : 1) * value.translation.width
          let maxSlideout = max(
            controller.minimumSlideoutWidth,
            window.frame.width - controller.minimumContentWidth
          )
          let clampedSlideout = min(
            max(controller.minimumSlideoutWidth, baseSlideout + delta),
            maxSlideout
          )
          let updatedContent = window.frame.width - clampedSlideout
          controller.updateWidthsDuringDrag(
            contentWidth: updatedContent,
            slideoutWidth: clampedSlideout
          )
        }
        .onEnded { _ in
          isDividerDragging = false
          dragStartSlideoutWidth = nil
          controller.commitWidths()
          let keepBlocked = isDividerHovered && controller.state == .open
          appState.appDelegate?.panel.setDragBlocked(keepBlocked, token: dragLockToken)
          updateResizeCursor(active: keepBlocked)
        }
    )
    .disabled(controller.state != .open)
    .frame(maxWidth: 0)
    .opacity(controller.state.isOpen ? 1 : 0)
    .animation(Motion.layoutSlideout(reduceMotion: reduceMotion), value: controller.state.isOpen)
    .onChange(of: controller.state) { _, newState in
      if newState != .open {
        isDividerDragging = false
        dragStartSlideoutWidth = nil
        appState.appDelegate?.panel.setDragBlocked(false, token: dragLockToken)
        updateResizeCursor(active: false)
      }
    }
    .onDisappear {
      isDividerHovered = false
      isDividerDragging = false
      dragStartSlideoutWidth = nil
      appState.appDelegate?.panel.setDragBlocked(false, token: dragLockToken)
      updateResizeCursor(active: false)
    }
  }

  var body: some View {
    HStack(spacing: 0) {
      VStack(spacing: 0) {
        content()
      }
      .environment(\.layoutDirection, interfaceLayoutDirection)
      .frame(
        minWidth: controller.minimumContentWidth,
        idealWidth: !isContentResizing ? controller.contentWidth.rounded() : nil,
        alignment: .leading
      )
      .frame(
        width: !isContentResizing ? controller.contentWidth.rounded() : nil
      )
      .fixedSize(
        horizontal: isAnimating || isSlideoutResizing,
        vertical: false
      )
      .readWidth(controller, into: \.contentResizeWidth)

      resizeDivider()

      VStack(spacing: 0) {
        slideout()
          .frame(
            minWidth: controller.minimumSlideoutWidth,
            idealWidth: !isSlideoutResizing ? controller.slideoutWidth.rounded() : nil,
            maxWidth: !isSlideoutResizing ? controller.slideoutWidth.rounded() : nil,
            alignment: .leading
          )
          .conditionalWidth(
            controller.slideoutWidth.rounded(),
            condition: isAnimating
          )
          .transition(.identity)
      }
      .environment(\.layoutDirection, interfaceLayoutDirection)
      .fixedSize(
        horizontal: isAnimating || isContentResizing,
        vertical: false
      )
      .frame(
        minWidth: controller.state != .open ? 0 : nil,
        maxWidth: controller.state == .closed ? 0 : nil
      )
      .clipped()
      .readWidth(controller, into: \.slideoutResizeWidth)
    }
    .environment(\.layoutDirection, leftToRight ? .leftToRight : .rightToLeft)
  }
}
