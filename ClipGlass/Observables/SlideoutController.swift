import Defaults
import Logging
import Observation
import SwiftUI

enum SlideoutState {
  case opening
  case closing
  case open
  case closed

  var isAnimating: Bool {
    switch self {
    case .closed, .open:
      return false
    case .opening, .closing:
      return true
    }
  }

  var isOpen: Bool {
    switch self {
    case .open, .opening:
      return true
    case .closed, .closing:
      return false
    }
  }

  fileprivate func toggleWithAnimation() -> SlideoutState {
    switch self {
    case .open, .opening:
      return .closing
    case .closed, .closing:
      return .opening
    }
  }

  func animationDone() -> SlideoutState {
    switch self {
    case .open, .opening:
      return .open
    case .closed, .closing:
      return .closed
    }
  }
}

enum SlideoutPlacement {
  case left
  case right
}

enum SlideoutToggleTrigger {
  case autoOpen
  case autoClose
  case manual
}

enum ResizingMode {
  case none
  case content
  case slideout
}

@Observable
class SlideoutController {
  let logger = Logger(label: AppBrand.bundleIdentifier)

  let onContentResize: (CGFloat) -> Void
  let onSlideoutResize: (CGFloat) -> Void

  let minimumContentWidth: CGFloat = 200
  var contentResizeWidth: CGFloat = 0

  let minimumSlideoutWidth: CGFloat = 200
  var slideoutResizeWidth: CGFloat = 0

  private var _contentWidth: CGFloat = 0
  var contentWidth: CGFloat {
    get { return _contentWidth }
    set {
      _contentWidth = max(minimumContentWidth, newValue).rounded()
      onContentResize(_contentWidth)
    }
  }

  private var _slideoutWidth: CGFloat = 400
  var slideoutWidth: CGFloat {
    get { return _slideoutWidth }
    set {
      _slideoutWidth = max(minimumSlideoutWidth, newValue).rounded()
      onSlideoutResize(_slideoutWidth)
    }
  }

  var placement: SlideoutPlacement = .right
  var state: SlideoutState = .closed
  var resizingMode: ResizingMode = .none

  var nswindow: NSWindow? {
    return windowOverride ?? AppState.shared.appDelegate?.panel
  }

  @ObservationIgnored
  var windowOverride: NSWindow?

  @ObservationIgnored
  var reduceMotionOverride: Bool?

  @ObservationIgnored
  var autoCloseDelayMilliseconds: Int = 280

  @ObservationIgnored
  var mouseLocationProvider: () -> NSPoint = { NSEvent.mouseLocation }

  @ObservationIgnored
  var hasVisiblePopupMenuProvider: () -> Bool = {
    NSApp.windows.contains { $0.isVisible && $0.level == .popUpMenu }
  }

  private var anchorMaxY: CGFloat?
  private var anchorContentMinX: CGFloat?
  private var anchorContentMaxX: CGFloat?
  private var animationGeneration: UInt64 = 0

  private var autoOpenTask: Task<Void, Never>?
  private var autoCloseTask: Task<Void, Never>?
  private var isPointerInsidePanel = false
  private var autoOpenSuppressed = false
  private var autoOpenEnabled = true

  init(onContentResize: @escaping (CGFloat) -> Void, onSlideoutResize: @escaping (CGFloat) -> Void) {
    self.onContentResize = onContentResize
    self.onSlideoutResize = onSlideoutResize
  }

  /// Updates widths purely in memory during interactive dragging so 120Hz drags
  /// never write to UserDefaults per frame.
  func updateWidthsDuringDrag(contentWidth: CGFloat, slideoutWidth: CGFloat) {
    _contentWidth = max(minimumContentWidth, contentWidth).rounded()
    _slideoutWidth = max(minimumSlideoutWidth, slideoutWidth).rounded()
  }

  /// Persists the current in-memory widths once after an interactive drag ends.
  func commitWidths() {
    onContentResize(_contentWidth)
    onSlideoutResize(_slideoutWidth)
  }

  func resetForPanelClose() {
    cancelAutoOpen()
    cancelAutoClose()
    isPointerInsidePanel = false
    animationGeneration &+= 1
    state = .closed
    resizingMode = .none
    clearAnimationAnchors()
  }

  private func clearAnimationAnchors() {
    anchorMaxY = nil
    anchorContentMinX = nil
    anchorContentMaxX = nil
  }

  private func captureAnimationAnchorsIfNeeded(windowFrame: NSRect) {
    guard anchorMaxY == nil else { return }
    anchorMaxY = windowFrame.maxY
    switch placement {
    case .right:
      anchorContentMinX = windowFrame.minX
      anchorContentMaxX = windowFrame.minX + contentWidth
    case .left:
      // The main content region sits on the right side when placement == .left.
      anchorContentMaxX = windowFrame.maxX
      anchorContentMinX = windowFrame.maxX - contentWidth
    }
  }

  func computePlacement(window: NSWindow, for size: NSSize) -> SlideoutPlacement {
    guard let screen = window.screen?.frame else { return placement }
    let windowFrame = window.frame
    if windowFrame.minX + size.width > screen.maxX {
      return .left
    } else {
      return .right
    }
  }

  func computeSizeWithPreview(_ size: NSSize, state newState: SlideoutState) -> NSSize {
    var newSize = size
    if newState.isOpen {
      newSize.width += slideoutWidth
    }
    let popup = AppState.shared.popup
    if popup.height > 0 {
      newSize.height = popup.preferredHeight(for: popup.height)
    } else {
      newSize.height = max(size.height, newState.isOpen ? Popup.minimumPreviewHeight : size.height)
    }
    return newSize
  }

  func targetFrame(
    for windowFrame: NSRect,
    targetState: SlideoutState,
    placement: SlideoutPlacement
  ) -> NSRect {
    let baseSize = NSSize(width: contentWidth, height: windowFrame.height)
    let newSize = computeSizeWithPreview(baseSize, state: targetState)

    let maxY = anchorMaxY ?? windowFrame.maxY
    let originY = maxY - newSize.height

    let originX: CGFloat
    switch placement {
    case .right:
      originX = anchorContentMinX ?? windowFrame.minX
    case .left:
      let maxX = anchorContentMaxX ?? windowFrame.maxX
      originX = maxX - newSize.width
    }

    return NSRect(origin: NSPoint(x: originX, y: originY), size: newSize)
  }

  @MainActor
  func togglePreview(trigger: SlideoutToggleTrigger = .manual) {
    if !state.isOpen {
      let navigator = AppState.shared.navigator
      guard navigator.leadHistoryItem != nil || navigator.pasteStackSelected else { return }
    }

    if trigger == .manual {
      autoOpenSuppressed = state.isOpen
    }

    cancelAutoOpen()
    cancelAutoClose()

    guard let window = nswindow else {
      state = state.isOpen ? .closed : .open
      return
    }

    let reduceMotion = reduceMotionOverride ?? Motion.prefersReducedMotion
    let duration = Motion.effectiveDuration(Motion.layoutSlideoutDuration, reduceMotion: reduceMotion)

    let nextAnimatingState = state.toggleWithAnimation()
    if nextAnimatingState.isOpen && !state.isAnimating {
      let openSize = computeSizeWithPreview(
        NSSize(width: contentWidth, height: window.frame.height),
        state: .open
      )
      placement = computePlacement(window: window, for: openSize)
    }

    captureAnimationAnchorsIfNeeded(windowFrame: window.frame)

    animationGeneration &+= 1
    let currentGeneration = animationGeneration
    let resolvedFrame = targetFrame(
      for: window.frame,
      targetState: nextAnimatingState,
      placement: placement
    )

    if duration <= 0 {
      withTransaction(Transaction(animation: nil)) {
        state = nextAnimatingState.animationDone()
      }
      window.setFrame(resolvedFrame, display: true, animate: false)
      clearAnimationAnchors()
      if trigger == .manual {
        announcePreviewState(isOpen: state.isOpen)
      }
      AppState.shared.appDelegate?.panel.applyPendingHeightResizeIfNeeded()
      return
    }

    withAnimation(Motion.layoutSlideout(reduceMotion: false)) {
      state = nextAnimatingState
    }

    NSAnimationContext.runAnimationGroup { context in
      context.duration = duration
      context.timingFunction = Motion.easeOutTimingFunction
      context.allowsImplicitAnimation = true
      window.animator().setFrame(resolvedFrame, display: true)
    } completionHandler: { [weak self] in
      DispatchQueue.main.async {
        guard let self, self.animationGeneration == currentGeneration else { return }
        self.state = nextAnimatingState.animationDone()
        self.clearAnimationAnchors()
        if trigger == .manual {
          self.announcePreviewState(isOpen: self.state.isOpen)
        }
        AppState.shared.appDelegate?.panel.applyPendingHeightResizeIfNeeded()
      }
    }
  }

  @MainActor
  private func announcePreviewState(isOpen: Bool) {
    let key = isOpen ? "preview_shown_announcement" : "preview_hidden_announcement"
    let fallback = isOpen ? "Preview shown" : "Preview hidden"
    Motion.announce(NSLocalizedString(
      key,
      bundle: .main,
      value: fallback,
      comment: "VoiceOver announcement for preview toggle"
    ))
  }

  func startResize(mode: ResizingMode) {
    logger.info("Starting resize with mode \(mode)")
    resizingMode = mode
    updateWidthsDuringDrag(
      contentWidth: contentResizeWidth > 0 ? contentResizeWidth : _contentWidth,
      slideoutWidth: slideoutResizeWidth > 0 ? slideoutResizeWidth : _slideoutWidth
    )
  }

  func endResize() {
    logger.info("Ended resize. Mode was \(resizingMode)")
    switch resizingMode {
    case .none:
      return
    case .content:
      if contentResizeWidth > 0 {
        contentWidth = contentResizeWidth
      } else {
        onContentResize(_contentWidth)
      }
    case .slideout:
      if slideoutResizeWidth > 0 {
        slideoutWidth = slideoutResizeWidth
      } else {
        onSlideoutResize(_slideoutWidth)
      }
    }
    resizingMode = .none
  }

  func startAutoOpen() {
    cancelAutoOpen()

    guard Defaults[.openPreviewAutomatically] else { return }
    guard autoOpenEnabled else { return }
    guard !autoOpenSuppressed else { return }
    guard !state.isOpen else { return }

    autoOpenTask = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(Defaults[.previewDelay]))
      guard !Task.isCancelled else { return }
      guard Defaults[.openPreviewAutomatically] else { return }

      if !state.isOpen {
        togglePreview(trigger: .autoOpen)
      }
    }
  }

  func cancelAutoOpen() {
    autoOpenTask?.cancel()
    autoOpenTask = nil
  }

  @MainActor
  func handlePointerHoverChanged(isInsidePanel: Bool) {
    isPointerInsidePanel = isInsidePanel
    if isInsidePanel {
      cancelAutoClose()
      if !state.isOpen && AppState.shared.navigator.leadHistoryItem != nil {
        startAutoOpen()
      }
      return
    }

    cancelAutoOpen()
    scheduleAutoClose()
  }

  @MainActor
  func scheduleAutoClose() {
    cancelAutoClose()
    guard state.isOpen else { return }
    guard shouldAutoCloseOnPointerExit() else { return }

    let delay = max(0, autoCloseDelayMilliseconds)
    autoCloseTask = Task { @MainActor [weak self] in
      if delay > 0 {
        try? await Task.sleep(for: .milliseconds(delay))
      }
      guard !Task.isCancelled, let self else { return }
      guard !self.isPointerInsidePanel, self.state.isOpen else { return }
      guard self.shouldAutoCloseOnPointerExit() else { return }
      // Verify against the full panel frame so moving from the list into the
      // slideout preview pane never triggers an accidental collapse.
      if let window = self.nswindow, window.frame.contains(self.mouseLocationProvider()) {
        self.isPointerInsidePanel = true
        return
      }
      self.togglePreview(trigger: .autoClose)
    }
  }

  func cancelAutoClose() {
    autoCloseTask?.cancel()
    autoCloseTask = nil
  }

  @MainActor
  private func shouldAutoCloseOnPointerExit() -> Bool {
    guard resizingMode == .none else { return false }
    guard !AppState.shared.isEditingPreview else { return false }
    guard !AppState.shared.isQuickActionsPresented else { return false }
    guard !hasVisiblePopupMenuProvider() else { return false }
    return true
  }

  func enableAutoOpen() {
    autoOpenEnabled = true
  }

  func disableAutoOpen() {
    autoOpenEnabled = false
    cancelAutoOpen()
  }

  func resetAutoOpenSuppression() {
    autoOpenSuppressed = false
  }
}
