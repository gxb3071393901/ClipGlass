import AppKit
import QuartzCore
import SwiftUI

/// Unified motion language for ClipGlass across AppKit and SwiftUI.
///
/// Curves are intentionally fast-out, zero-overshoot, and interruptible so
/// high-frequency clipboard actions stay crisp while structural changes remain
/// legible. AppKit window frame transitions and SwiftUI layout transitions
/// share identical cubic-bezier control points and durations.
enum Motion {
  // MARK: - Shared Curve Parameters (Fast-Out, Quiet Landing)

  static let easeOutP1X: Double = 0.22
  static let easeOutP1Y: Double = 1.0
  static let easeOutP2X: Double = 0.36
  static let easeOutP2Y: Double = 1.0

  // MARK: - Duration Ladder

  static let microHoverDuration: Double = 0.10
  static let microFadeDuration: Double = 0.12
  static let microPressDuration: Double = 0.14
  static let snappyDuration: Double = 0.18
  static let layoutResizeDuration: Double = 0.16
  static let layoutSlideoutDuration: Double = 0.22
  static let panelOpenDuration: Double = 0.11
  static let panelCloseDuration: Double = 0.09

  static let reducedOpacityDuration: Double = 0.09
  static let panelOpenOffset: CGFloat = 4
  static let slideoutContentOffset: CGFloat = 6
  static let imagePlaceholderDelayMilliseconds: UInt64 = 120
  static let confirmationFeedbackDurationSeconds: Double = 1.2

  // MARK: - Reduce Motion

  static var prefersReducedMotion: Bool {
    NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  }

  static func effectiveDuration(
    _ duration: Double,
    reduceMotion: Bool = prefersReducedMotion
  ) -> Double {
    reduceMotion ? 0 : duration
  }

  // MARK: - AppKit Timing Function

  static var easeOutTimingFunction: CAMediaTimingFunction {
    CAMediaTimingFunction(
      controlPoints: Float(easeOutP1X),
      Float(easeOutP1Y),
      Float(easeOutP2X),
      Float(easeOutP2Y)
    )
  }

  // MARK: - SwiftUI Tokens

  /// Direct manipulation (dragging, live resize, rapid keyboard stepping,
  /// and paste-on-select dismissal): always 0s.
  static let instant: Animation? = nil

  /// Color/hover/focus/shortcut badge transitions.
  static func microHover(reduceMotion: Bool) -> Animation? {
    reduceMotion
      ? nil
      : .timingCurve(easeOutP1X, easeOutP1Y, easeOutP2X, easeOutP2Y, duration: microHoverDuration)
  }

  /// Button press response and symbol replacements.
  static func microPress(reduceMotion: Bool) -> Animation? {
    reduceMotion
      ? .easeOut(duration: reducedOpacityDuration)
      : .snappy(duration: microPressDuration, extraBounce: 0)
  }

  /// Thumbnail/preview image reveal and subtle opacity cross-fades.
  static func microFade(reduceMotion: Bool) -> Animation {
    reduceMotion
      ? .easeOut(duration: reducedOpacityDuration)
      : .timingCurve(easeOutP1X, easeOutP1Y, easeOutP2X, easeOutP2Y, duration: microFadeDuration)
  }

  /// Local structural transitions (search bar expand/collapse, pin/unpin,
  /// row deletion, settings banners).
  static func snappy(reduceMotion: Bool) -> Animation? {
    reduceMotion
      ? nil
      : .snappy(duration: snappyDuration, extraBounce: 0)
  }

  /// Opacity-only fallback for semantic states (empty states, error banners)
  /// that still benefit from a gentle dissolve under Reduce Motion.
  static func snappyOpacity(reduceMotion: Bool) -> Animation {
    reduceMotion
      ? .easeOut(duration: reducedOpacityDuration)
      : .timingCurve(easeOutP1X, easeOutP1Y, easeOutP2X, easeOutP2Y, duration: snappyDuration)
  }

  /// Synchronized SwiftUI counterpart for AppKit slideout frame animation.
  static func layoutSlideout(reduceMotion: Bool) -> Animation? {
    reduceMotion
      ? nil
      : .timingCurve(easeOutP1X, easeOutP1Y, easeOutP2X, easeOutP2Y, duration: layoutSlideoutDuration)
  }

  /// Runs a SwiftUI state mutation with the unified snappy token, falling back
  /// to an immediate transaction when Reduce Motion is enabled.
  @MainActor
  static func withSnappyAnimation(
    reduceMotion: Bool = prefersReducedMotion,
    _ body: () -> Void
  ) {
    if let animation = snappy(reduceMotion: reduceMotion) {
      withAnimation(animation, body)
    } else {
      withTransaction(Transaction(animation: nil), body)
    }
  }

  // MARK: - Accessibility Feedback

  @MainActor
  static func announce(_ message: String) {
    guard !message.isEmpty, let app = NSApp else { return }
    NSAccessibility.post(
      element: app,
      notification: .announcementRequested,
      userInfo: [
        .announcement: message,
        .priority: NSAccessibilityPriorityLevel.high.rawValue
      ]
    )
  }
}
