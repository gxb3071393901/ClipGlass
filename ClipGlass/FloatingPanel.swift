import Defaults
import SwiftUI

// An NSPanel subclass that implements floating panel traits.
// https://stackoverflow.com/questions/46023769/how-to-show-a-window-without-stealing-focus-on-macos
class FloatingPanel<Content: View>: NSPanel, NSWindowDelegate {
  var isPresented: Bool = false
  var statusBarButton: NSStatusBarButton?
  let onClose: () -> Void

  private let hostingView: NSHostingView<AnyView>
  private var appliedWindowMaterial: WindowMaterial?
  private var materialObserverTask: Task<Void, Never>?
  private var appearanceObserverTask: Task<Void, Never>?
  private var frostIntensityObserverTask: Task<Void, Never>?
  private var visibilityGeneration: UInt64 = 0
  private var isOpeningTransitionInProgress = false
  private var isUserLiveResizing = false
  private var hasCompletedInitialHeightSync = false
  private var pendingHeightAfterInteractiveTransition: CGFloat?
  private var liveResizeStartHeight: CGFloat?
  private var targetVerticalResizeHeight: CGFloat?
  private var verticalResizeGeneration: UInt64 = 0
  private var programmaticFrameAnimationCount: Int = 0
  private var isApplyingVerticalResize = false
  private var scheduledVerticalResizeWorkItem: DispatchWorkItem?
  private var scheduledVerticalResizeHeight: CGFloat?
  private var scheduledVerticalResizeAnimated = true
  private var scheduledVerticalResizeForce = false
  private var lastAutoResizeTimestamp: CFTimeInterval = 0
  private var lastAutoResizeDelta: CGFloat = 0
  private var consecutiveAutoReversals: Int = 0
  private var dragBlockingTokens: Set<AnyHashable> = []
  private var moveSaveWorkItem: DispatchWorkItem?
  private var pointerTrackingArea: NSTrackingArea?

  override var isMovable: Bool {
    get { Defaults[.popupPosition] != .statusItem }
    set {}
  }

  init(
    contentRect: NSRect,
    identifier: String = "",
    statusBarButton: NSStatusBarButton? = nil,
    onClose: @escaping () -> Void,
    view: () -> Content
  ) {
    self.onClose = onClose

    self.hostingView = NSHostingView(
      rootView: AnyView(
        view()
          // The safe area is ignored because the title bar still interferes with the geometry
          .ignoresSafeArea()
      )
    )
    self.hostingView.wantsLayer = true
    self.hostingView.layer?.backgroundColor = NSColor.clear.cgColor

    super.init(
      contentRect: contentRect,
      styleMask: [.nonactivatingPanel, .resizable, .closable, .fullSizeContentView],
      backing: .buffered,
      defer: false
    )

    self.statusBarButton = statusBarButton
    self.identifier = NSUserInterfaceItemIdentifier(identifier)

    delegate = self

    animationBehavior = .none
    isFloatingPanel = true
    // Chrome autofill uses window layer 999; screenSaver (1000) sits just above it
    // while still covering status items / Spotlight. See #1403.
    level = .screenSaver
    collectionBehavior = [.auxiliary, .stationary, .moveToActiveSpace, .fullScreenAuxiliary]
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    isMovableByWindowBackground = true
    hidesOnDeactivate = false
    isOpaque = false
    hasShadow = true
    backgroundColor = .clear
    titlebarSeparatorStyle = .none

    // Hide all traffic light buttons
    standardWindowButton(.closeButton)?.isHidden = true
    standardWindowButton(.miniaturizeButton)?.isHidden = true
    standardWindowButton(.zoomButton)?.isHidden = true

    applyPanelAppearance(Defaults[.panelAppearance])
    applyWindowMaterial(Defaults[.windowMaterial])

    materialObserverTask = Task { @MainActor [weak self] in
      for await material in Defaults.updates(.windowMaterial, initial: false) {
        self?.applyWindowMaterial(material)
      }
    }

    appearanceObserverTask = Task { @MainActor [weak self] in
      for await panelAppearance in Defaults.updates(.panelAppearance, initial: false) {
        self?.applyPanelAppearance(panelAppearance)
      }
    }

    frostIntensityObserverTask = Task { @MainActor [weak self] in
      for await intensity in Defaults.updates(.glassFrostIntensity, initial: false) {
        self?.updateGlassTintColor(intensity: intensity)
      }
    }
  }

  deinit {
    materialObserverTask?.cancel()
    appearanceObserverTask?.cancel()
    frostIntensityObserverTask?.cancel()
    moveSaveWorkItem?.cancel()
    scheduledVerticalResizeWorkItem?.cancel()
  }

  // MARK: - Window Material & Appearance Host

  func applyPanelAppearance(_ panelAppearance: PanelAppearance) {
    self.appearance = panelAppearance.nsAppearance
    updateGlassTintColor(intensity: Defaults[.glassFrostIntensity])
    invalidateShadow()
  }

  func updateGlassTintColor(intensity: Double) {
    guard #available(macOS 26.0, *), let glassView = contentView as? NSGlassEffectView else {
      return
    }
    let resolved = (appliedWindowMaterial ?? Defaults[.windowMaterial]).effectiveMaterial
    switch resolved {
    case .frosted:
      glassView.tintColor = WindowMaterial.frostedGlassTintColor(intensity: intensity)
    case .liquidGlass:
      glassView.tintColor = WindowMaterial.clearGlassTintColor(intensity: intensity)
    case .classicFrost:
      break
    }
  }

  func applyWindowMaterial(_ material: WindowMaterial) {
    let resolved = material.effectiveMaterial
    guard appliedWindowMaterial != resolved else { return }
    appliedWindowMaterial = resolved

    // Detach hostingView from any previous container before re-hosting.
    removePointerTrackingArea()
    if #available(macOS 26.0, *), let existingGlass = contentView as? NSGlassEffectView {
      existingGlass.contentView = nil
    }
    hostingView.removeFromSuperview()

    if resolved.usesNativeGlassHost, #available(macOS 26.0, *) {
      hostingView.translatesAutoresizingMaskIntoConstraints = true
      hostingView.autoresizingMask = [.width, .height]
      let glassView = NSGlassEffectView()
      glassView.cornerRadius = Popup.windowCornerRadius
      let intensity = Defaults[.glassFrostIntensity]
      switch resolved {
      case .frosted:
        glassView.style = .regular
        glassView.tintColor = WindowMaterial.frostedGlassTintColor(intensity: intensity)
      case .liquidGlass:
        glassView.style = .clear
        glassView.tintColor = WindowMaterial.clearGlassTintColor(intensity: intensity)
      case .classicFrost:
        glassView.style = .regular
      }
      glassView.contentView = hostingView
      contentView = glassView
    } else {
      let frostedView = NSVisualEffectView()
      frostedView.material = resolved == .frosted ? .fullScreenUI : .underWindowBackground
      frostedView.blendingMode = .behindWindow
      frostedView.state = .active
      frostedView.maskImage = WindowMaterial.roundedMaskImage(cornerRadius: Popup.windowCornerRadius)

      hostingView.translatesAutoresizingMaskIntoConstraints = false
      frostedView.addSubview(hostingView)
      NSLayoutConstraint.activate([
        hostingView.leadingAnchor.constraint(equalTo: frostedView.leadingAnchor),
        hostingView.trailingAnchor.constraint(equalTo: frostedView.trailingAnchor),
        hostingView.topAnchor.constraint(equalTo: frostedView.topAnchor),
        hostingView.bottomAnchor.constraint(equalTo: frostedView.bottomAnchor)
      ])
      contentView = frostedView
    }

    installPointerTrackingArea()
    invalidateShadow()
  }

  private func removePointerTrackingArea() {
    if let existing = pointerTrackingArea {
      contentView?.removeTrackingArea(existing)
      pointerTrackingArea = nil
    }
  }

  private func installPointerTrackingArea() {
    removePointerTrackingArea()
    guard let contentView else { return }
    let trackingArea = NSTrackingArea(
      rect: .zero,
      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    contentView.addTrackingArea(trackingArea)
    pointerTrackingArea = trackingArea
  }

  override func mouseEntered(with event: NSEvent) {
    super.mouseEntered(with: event)
    guard isPresented else { return }
    AppState.shared.preview.handlePointerHoverChanged(isInsidePanel: true)
  }

  override func mouseExited(with event: NSEvent) {
    super.mouseExited(with: event)
    guard isPresented else { return }
    AppState.shared.preview.handlePointerHoverChanged(isInsidePanel: false)
  }

  // MARK: - Drag Lock Coordination

  func setDragBlocked(_ blocked: Bool, token: AnyHashable) {
    if blocked {
      dragBlockingTokens.insert(token)
    } else {
      dragBlockingTokens.remove(token)
    }
    isMovableByWindowBackground = dragBlockingTokens.isEmpty
  }

  func resetDragBlocks() {
    dragBlockingTokens.removeAll()
    isMovableByWindowBackground = true
  }

  // MARK: - Open / Close Lifecycle

  func toggle(height: CGFloat, at popupPosition: PopupPosition = Defaults[.popupPosition]) {
    if isPresented {
      close(animated: true)
    } else {
      open(height: height, at: popupPosition)
    }
  }

  func open(height: CGFloat, at popupPosition: PopupPosition = Defaults[.popupPosition]) {
    visibilityGeneration &+= 1
    let currentGeneration = visibilityGeneration
    let wasVisible = isVisible && alphaValue > 0.01

    resetDragBlocks()
    ignoresMouseEvents = false
    pendingHeightAfterInteractiveTransition = nil
    cancelScheduledVerticalResize()
    resetAutoResizeDamping()
    targetVerticalResizeHeight = nil
    verticalResizeGeneration &+= 1

    let savedSize = Defaults[.windowSize]
    let targetWidth = max(AppState.shared.preview.minimumContentWidth, savedSize.width)
    let resolvedHeight: CGFloat
    if height > 0 {
      resolvedHeight = AppState.shared.popup.preferredHeight(for: height)
      hasCompletedInitialHeightSync = true
    } else {
      resolvedHeight = savedSize.height
      hasCompletedInitialHeightSync = false
    }

    let targetSize = NSSize(width: targetWidth, height: resolvedHeight)
    let targetOrigin = popupPosition.origin(size: targetSize, statusBarButton: statusBarButton)
    let targetFrame = NSRect(origin: targetOrigin, size: targetSize)

    let reduceMotion = Motion.prefersReducedMotion
    let shouldAnimate = !reduceMotion && !wasVisible

    if shouldAnimate {
      let verticalOffset: CGFloat = popupPosition == .statusItem
        ? Motion.panelOpenOffset
        : -Motion.panelOpenOffset
      var startOrigin = targetOrigin
      startOrigin.y += verticalOffset

      setFrame(NSRect(origin: startOrigin, size: targetSize), display: false, animate: false)
      alphaValue = 0
      orderFrontRegardless()
      makeKey()
      isPresented = true
      isOpeningTransitionInProgress = true
      programmaticFrameAnimationCount += 1

      NSAnimationContext.runAnimationGroup { context in
        context.duration = Motion.panelOpenDuration
        context.timingFunction = Motion.easeOutTimingFunction
        context.allowsImplicitAnimation = true
        animator().alphaValue = 1
        animator().setFrame(targetFrame, display: true)
      } completionHandler: { [weak self] in
        guard let self else { return }
        self.programmaticFrameAnimationCount = max(0, self.programmaticFrameAnimationCount - 1)
        guard self.visibilityGeneration == currentGeneration else { return }
        self.isOpeningTransitionInProgress = false
        self.alphaValue = 1
        if let pendingHeight = self.pendingHeightAfterInteractiveTransition {
          self.pendingHeightAfterInteractiveTransition = nil
          self.verticallyResize(to: pendingHeight, animated: false)
        }
      }
    } else {
      setFrame(targetFrame, display: true, animate: false)
      alphaValue = 1
      orderFrontRegardless()
      makeKey()
      isPresented = true
      isOpeningTransitionInProgress = false
    }

    if popupPosition == .statusItem {
      DispatchQueue.main.async { [weak self] in
        guard let self, self.isPresented else { return }
        self.statusBarButton?.isHighlighted = true
      }
    }
  }

  /// Coalesces automatic height updates (e.g. from SwiftUI `.onGeometryChange`)
  /// onto the next main-queue turn so `NSWindow.setFrame` never re-enters SwiftUI's
  /// active `UpdateGroup.dispatchActions()` layout cycle.
  func scheduleVerticallyResize(to newHeight: CGFloat, animated: Bool = true, force: Bool = false) {
    guard isPresented else {
      pendingHeightAfterInteractiveTransition = nil
      cancelScheduledVerticalResize()
      return
    }

    let roundedHeight = newHeight.rounded()
    if isUserLiveResizing || (inLiveResize && programmaticFrameAnimationCount == 0) || AppState.shared.preview.state.isAnimating || isOpeningTransitionInProgress {
      pendingHeightAfterInteractiveTransition = roundedHeight
      return
    }

    if force {
      resetAutoResizeDamping()
    }

    scheduledVerticalResizeHeight = roundedHeight
    scheduledVerticalResizeAnimated = animated
    scheduledVerticalResizeForce = scheduledVerticalResizeForce || force

    guard scheduledVerticalResizeWorkItem == nil else { return }

    let workItem = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.scheduledVerticalResizeWorkItem = nil
      guard let targetHeight = self.scheduledVerticalResizeHeight else { return }
      let shouldAnimate = self.scheduledVerticalResizeAnimated
      let isForced = self.scheduledVerticalResizeForce
      self.scheduledVerticalResizeHeight = nil
      self.scheduledVerticalResizeForce = false
      self.verticallyResize(to: targetHeight, animated: shouldAnimate, isAutomatic: !isForced)
    }
    scheduledVerticalResizeWorkItem = workItem
    DispatchQueue.main.async(execute: workItem)
  }

  private func cancelScheduledVerticalResize() {
    scheduledVerticalResizeWorkItem?.cancel()
    scheduledVerticalResizeWorkItem = nil
    scheduledVerticalResizeHeight = nil
    scheduledVerticalResizeForce = false
  }

  private func resetAutoResizeDamping() {
    lastAutoResizeTimestamp = 0
    lastAutoResizeDelta = 0
    consecutiveAutoReversals = 0
  }

  func verticallyResize(to newHeight: CGFloat, animated: Bool = true, isAutomatic: Bool = false) {
    // Never mutate an off-screen panel's frame; `open(height:at:)` sizes it on presentation.
    guard isPresented else {
      pendingHeightAfterInteractiveTransition = nil
      cancelScheduledVerticalResize()
      return
    }

    // Break any synchronous re-entry triggered from inside `NSWindow.setFrame` -> `NSHostingView.layout`.
    guard !isApplyingVerticalResize else {
      return
    }

    let roundedHeight = newHeight.rounded()
    if let inFlightTarget = targetVerticalResizeHeight, abs(inFlightTarget - roundedHeight) < 1 {
      return
    }
    guard abs(frame.height - roundedHeight) >= 1 else {
      hasCompletedInitialHeightSync = true
      return
    }

    if isUserLiveResizing || (inLiveResize && programmaticFrameAnimationCount == 0) || AppState.shared.preview.state.isAnimating || isOpeningTransitionInProgress {
      pendingHeightAfterInteractiveTransition = roundedHeight
      return
    }

    if isAutomatic {
      let now = CACurrentMediaTime()
      let candidateDelta = roundedHeight - frame.height
      if now - lastAutoResizeTimestamp < 0.35, lastAutoResizeDelta * candidateDelta < 0 {
        consecutiveAutoReversals += 1
        // Allow a single direction change (e.g. shrink then expand back),
        // and only damp repeated rapid ping-pong oscillation from LazyVStack estimation jitter.
        if consecutiveAutoReversals >= 2 {
          return
        }
      } else if now - lastAutoResizeTimestamp >= 0.35 {
        consecutiveAutoReversals = 0
      }
      lastAutoResizeTimestamp = now
      lastAutoResizeDelta = candidateDelta
    } else {
      resetAutoResizeDamping()
    }

    var newSize = frame.size
    newSize.height = roundedHeight
    var newOrigin = frame.origin
    newOrigin.y += (frame.height - newSize.height)
    if let visibleFrame = screen?.visibleFrame {
      let maxAllowedHeight = max(200, visibleFrame.height)
      if newSize.height > maxAllowedHeight {
        newOrigin.y += (newSize.height - maxAllowedHeight)
        newSize.height = maxAllowedHeight
      }
      if newOrigin.y < visibleFrame.minY {
        newOrigin.y = visibleFrame.minY
      }
      if newOrigin.y + newSize.height > visibleFrame.maxY {
        newOrigin.y = visibleFrame.maxY - newSize.height
      }
    }
    let targetFrame = NSRect(origin: newOrigin, size: newSize)
    guard abs(frame.height - targetFrame.height) >= 1 || abs(frame.origin.y - targetFrame.origin.y) >= 1 else {
      hasCompletedInitialHeightSync = true
      return
    }

    let duration = Motion.effectiveDuration(Motion.layoutResizeDuration)
    let shouldAnimate = animated && isPresented && hasCompletedInitialHeightSync && duration > 0
    hasCompletedInitialHeightSync = true

    verticalResizeGeneration &+= 1
    let currentGeneration = verticalResizeGeneration

    isApplyingVerticalResize = true
    defer { isApplyingVerticalResize = false }

    if shouldAnimate {
      targetVerticalResizeHeight = targetFrame.height
      programmaticFrameAnimationCount += 1
      NSAnimationContext.runAnimationGroup { context in
        context.duration = duration
        context.timingFunction = Motion.easeOutTimingFunction
        context.allowsImplicitAnimation = true
        animator().setFrame(targetFrame, display: true)
      } completionHandler: { [weak self] in
        DispatchQueue.main.async {
          guard let self else { return }
          self.programmaticFrameAnimationCount = max(0, self.programmaticFrameAnimationCount - 1)
          guard self.verticalResizeGeneration == currentGeneration else { return }
          self.targetVerticalResizeHeight = nil
        }
      }
    } else {
      targetVerticalResizeHeight = nil
      setFrame(targetFrame, display: true, animate: false)
    }
  }

  func applyPendingHeightResizeIfNeeded() {
    guard let pendingHeight = pendingHeightAfterInteractiveTransition else { return }
    pendingHeightAfterInteractiveTransition = nil
    verticallyResize(to: pendingHeight, animated: true)
  }

  func determinePreviewPlacement() {
    let preview = AppState.shared.preview
    guard !preview.state.isOpen else { return }
    let newSize = preview.computeSizeWithPreview(frame.size, state: .open)
    preview.placement = preview.computePlacement(window: self, for: newSize)
  }

  func saveWindowPosition() {
    guard let screenFrame = screen?.visibleFrame else { return }
    let preview = AppState.shared.preview
    // Store the center of the main content region regardless of which side the preview sits on.
    let contentWidth = preview.contentWidth
    let contentMinX = (preview.placement == .left && preview.state.isOpen)
      ? frame.minX + preview.slideoutWidth
      : frame.minX

    let anchorX = contentMinX + contentWidth / 2 - screenFrame.minX
    let anchorY = frame.maxY - screenFrame.minY
    Defaults[.windowPosition] = NSPoint(
      x: anchorX / screenFrame.width,
      y: anchorY / screenFrame.height
    )
  }

  func saveWindowFrame(frame: NSRect) {
    Defaults[.windowSize] = frame.size
    saveWindowPosition()
  }

  func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
    let preview = AppState.shared.preview

    if isUserLiveResizing && preview.resizingMode == .none {
      let screenPoint = NSEvent.mouseLocation
      let windowPoint = convertPoint(fromScreen: screenPoint)
      let location: SlideoutPlacement = windowPoint.x <= frame.width / 2 ? .left : .right
      if (location == preview.placement) && preview.state == .open {
        preview.startResize(mode: .slideout)
      } else {
        preview.startResize(mode: .content)
      }
    }

    var finalFrameSize = frameSize
    var minContent = preview.minimumContentWidth
    var minPreview = 0.0

    if isUserLiveResizing && preview.resizingMode != .none {
      if preview.resizingMode == .content && preview.state == .open {
        minPreview = preview.slideoutWidth
      }
      if preview.resizingMode == .slideout {
        minPreview = preview.minimumSlideoutWidth
        minContent = preview.contentWidth
      }
    }
    finalFrameSize.width = max(finalFrameSize.width, minContent + minPreview)

    return finalFrameSize
  }

  func windowWillMove(_ notification: Notification) {
    determinePreviewPlacement()
  }

  func windowDidMove(_ notification: Notification) {
    determinePreviewPlacement()
    guard isPresented,
          programmaticFrameAnimationCount == 0,
          !isOpeningTransitionInProgress,
          !AppState.shared.preview.state.isAnimating else {
      return
    }
    scheduleWindowPositionSave()
  }

  private func scheduleWindowPositionSave() {
    moveSaveWorkItem?.cancel()
    let workItem = DispatchWorkItem { [weak self] in
      guard let self, self.isPresented else { return }
      self.saveWindowPosition()
    }
    moveSaveWorkItem = workItem
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: workItem)
  }

  func windowWillStartLiveResize(_ notification: Notification) {
    // AppKit fires live-resize delegate callbacks for programmatic `animator().setFrame`
    // animations too (such as category-switch height changes and slideout animations).
    // Never treat programmatic frame animations as a user border drag, or temporary short
    // heights (like an empty category) will overwrite `Defaults[.windowSize].height`.
    guard programmaticFrameAnimationCount == 0,
          !isOpeningTransitionInProgress,
          !AppState.shared.preview.state.isAnimating else {
      return
    }

    isUserLiveResizing = true
    liveResizeStartHeight = frame.height
    pendingHeightAfterInteractiveTransition = nil
    cancelScheduledVerticalResize()
    resetAutoResizeDamping()
    targetVerticalResizeHeight = nil
    verticalResizeGeneration &+= 1
    AppState.shared.preview.cancelAutoOpen()
  }

  func windowDidEndLiveResize(_ notification: Notification) {
    guard isUserLiveResizing else {
      return
    }

    let preview = AppState.shared.preview
    let startHeight = liveResizeStartHeight
    isUserLiveResizing = false
    liveResizeStartHeight = nil
    // Discard any stale height computed before the user's drag finished so
    // releasing the bottom edge never snaps back to the old windowSize.height.
    pendingHeightAfterInteractiveTransition = nil
    preview.endResize()

    if !preview.state.isAnimating {
      let didResizeVertically = startHeight.map { abs(frame.height - $0) >= 1 } ?? true
      var persistedSize = Defaults[.windowSize]
      persistedSize.width = preview.contentWidth
      if didResizeVertically {
        persistedSize.height = max(200, frame.height.rounded())
      }
      saveWindowFrame(frame: NSRect(origin: frame.origin, size: persistedSize))
    }

    preview.startAutoOpen()

    // Recompute target height against the freshly saved windowSize without
    // replaying stale pre-drag heights or fighting the user's manual drag.
    let popup = AppState.shared.popup
    if popup.height > 0 {
      let reconciledHeight = popup.preferredHeight(for: popup.height)
      if abs(frame.height - reconciledHeight) >= 1 {
        verticallyResize(to: reconciledHeight, animated: false)
      }
    }
  }

  func windowDidBecomeKey(_ notification: Notification) {
    AppState.shared.preview.enableAutoOpen()

    if AppState.shared.navigator.leadHistoryItem != nil {
      AppState.shared.preview.startAutoOpen()
    }
  }

  func windowDidResignKey(_ notification: Notification) {
    AppState.shared.preview.disableAutoOpen()
  }

  // Close automatically when out of focus, e.g. outside click.
  override func resignKey() {
    super.resignKey()
    // Don't hide if confirmation is shown.
    if NSApp.alertWindow == nil && isPresented {
      close(animated: true)
    }
  }

  func close(animated: Bool) {
    visibilityGeneration &+= 1
    let currentGeneration = visibilityGeneration

    moveSaveWorkItem?.cancel()
    moveSaveWorkItem = nil
    pendingHeightAfterInteractiveTransition = nil
    cancelScheduledVerticalResize()
    resetAutoResizeDamping()
    isUserLiveResizing = false
    liveResizeStartHeight = nil
    targetVerticalResizeHeight = nil
    verticalResizeGeneration &+= 1
    isOpeningTransitionInProgress = false
    resetDragBlocks()
    AppState.shared.preview.cancelAutoOpen()

    let wasPresented = isPresented
    isPresented = false
    statusBarButton?.isHighlighted = false
    onClose()

    let duration = animated ? Motion.effectiveDuration(Motion.panelCloseDuration) : 0
    guard duration > 0, wasVisibleForFadeOut(wasPresented: wasPresented) else {
      finalizeClose()
      return
    }

    ignoresMouseEvents = true
    NSAnimationContext.runAnimationGroup { context in
      context.duration = duration
      context.timingFunction = Motion.easeOutTimingFunction
      context.allowsImplicitAnimation = true
      animator().alphaValue = 0
    } completionHandler: { [weak self] in
      guard let self, self.visibilityGeneration == currentGeneration else { return }
      self.finalizeClose()
    }
  }

  private func wasVisibleForFadeOut(wasPresented: Bool) -> Bool {
    return wasPresented && isVisible && alphaValue > 0.01
  }

  private func finalizeClose() {
    super.orderOut(nil)
    alphaValue = 1
    ignoresMouseEvents = false
    AppState.shared.preview.resetForPanelClose()
  }

  override func close() {
    close(animated: false)
  }

  // Allow text inputs inside the panel can receive focus
  override var canBecomeKey: Bool {
    return true
  }
}
