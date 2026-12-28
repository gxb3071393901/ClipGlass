import AppKit
import CoreGraphics
import Defaults
import SwiftUI

enum PanelAppearance: String, CaseIterable, Identifiable, Defaults.Serializable, CustomStringConvertible {
  case system
  case light
  case dark

  var id: Self { self }

  var nsAppearance: NSAppearance? {
    switch self {
    case .system:
      return nil
    case .light:
      return NSAppearance(named: .aqua)
    case .dark:
      return NSAppearance(named: .darkAqua)
    }
  }

  var description: String {
    switch self {
    case .system:
      return NSLocalizedString(
        "PanelAppearanceSystem",
        tableName: "AppearanceSettings",
        bundle: .main,
        value: "System",
        comment: "Match macOS system appearance"
      )
    case .light:
      return NSLocalizedString(
        "PanelAppearanceLight",
        tableName: "AppearanceSettings",
        bundle: .main,
        value: "Light",
        comment: "Force light frosted glass appearance"
      )
    case .dark:
      return NSLocalizedString(
        "PanelAppearanceDark",
        tableName: "AppearanceSettings",
        bundle: .main,
        value: "Dark",
        comment: "Force dark frosted glass appearance"
      )
    }
  }
}

enum WindowMaterial: String, CaseIterable, Identifiable, Defaults.Serializable, CustomStringConvertible {
  case frosted
  case liquidGlass
  case classicFrost

  var id: Self { self }

  static var availableCases: [WindowMaterial] {
    if #available(macOS 26.0, *) {
      return [.frosted, .liquidGlass, .classicFrost]
    }
    return [.frosted, .classicFrost]
  }

  var effectiveMaterial: WindowMaterial {
    if self == .liquidGlass {
      if #available(macOS 26.0, *) {
        return .liquidGlass
      }
      return .frosted
    }
    return self
  }

  /// Whether AppKit hosts this material with macOS 26 `NSGlassEffectView`.
  var usesNativeGlassHost: Bool {
    guard #available(macOS 26.0, *) else { return false }
    switch effectiveMaterial {
    case .frosted, .liquidGlass:
      return true
    case .classicFrost:
      return false
    }
  }

  /// Dynamic frosted tint for `NSGlassEffectView` so behind-window colors and text
  /// softly bloom through while keeping an unmistakable etched frosted-glass tone
  /// even over bright white windows.
  static var frostedGlassTintColor: NSColor {
    frostedGlassTintColor(intensity: Defaults[.glassFrostIntensity])
  }

  static func frostedGlassTintColor(intensity: Double) -> NSColor {
    let clamped = min(max(intensity, 0), 1)
    let darkAlpha = 0.10 + clamped * 0.46
    let lightAlpha = 0.08 + clamped * 0.44
    return NSColor(name: nil) { appearance in
      let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      if isDark {
        return NSColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: darkAlpha)
      }
      return NSColor(srgbRed: 0.90, green: 0.92, blue: 0.95, alpha: lightAlpha)
    }
  }

  /// Subtle stabilizing tint for ultra-clear glass so foreground text remains legible.
  static var clearGlassTintColor: NSColor {
    clearGlassTintColor(intensity: Defaults[.glassFrostIntensity])
  }

  static func clearGlassTintColor(intensity: Double) -> NSColor {
    let clamped = min(max(intensity, 0), 1)
    let darkAlpha = 0.05 + clamped * 0.22
    let lightAlpha = 0.04 + clamped * 0.18
    return NSColor(name: nil) { appearance in
      let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      if isDark {
        return NSColor(srgbRed: 0.08, green: 0.09, blue: 0.11, alpha: darkAlpha)
      }
      return NSColor(srgbRed: 0.95, green: 0.96, blue: 0.98, alpha: lightAlpha)
    }
  }

  /// Stretchable rounded-rect mask image for `NSVisualEffectView` (Apple's documented
  /// mechanism for rounded vibrancy windows and matching window shadows).
  static func roundedMaskImage(cornerRadius: CGFloat) -> NSImage {
    let edge = ceil(cornerRadius * 2 + 2)
    let size = NSSize(width: edge, height: edge)
    let image = NSImage(size: size, flipped: false) { rect in
      NSColor.black.setFill()
      NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
      return true
    }
    let inset = cornerRadius + 1
    image.capInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
    image.resizingMode = .stretch
    return image
  }

  var description: String {
    switch self {
    case .frosted:
      return NSLocalizedString(
        "WindowMaterialFrosted",
        tableName: "AppearanceSettings",
        bundle: .main,
        value: "Frosted glass",
        comment: "Apple frosted glass window material"
      )
    case .liquidGlass:
      return NSLocalizedString(
        "WindowMaterialLiquidGlass",
        tableName: "AppearanceSettings",
        bundle: .main,
        value: "Clear glass",
        comment: "Ultra-translucent macOS 26 clear glass material"
      )
    case .classicFrost:
      return NSLocalizedString(
        "WindowMaterialClassicFrost",
        tableName: "AppearanceSettings",
        bundle: .main,
        value: "Classic vibrancy",
        comment: "Classic macOS NSVisualEffectView vibrancy material"
      )
    }
  }
}

/// Procedural micro-grain tile cached once at app lifetime (<16 KB) to give
/// frosted glass an authentic etched/sandblasted tactile texture with zero
/// per-frame drawing cost.
enum FrostedGrainTexture {
  static let tileImage: CGImage? = makeTile(size: 128)

  private static func makeTile(size: Int) -> CGImage? {
    var pixels = [UInt8](repeating: 0, count: size * size * 4)
    // Deterministic xorshift32 for crisp, fine monochrome sandblasted grain.
    var state: UInt32 = 0x5EED_C119
    for idx in 0..<(size * size) {
      state ^= state << 13
      state ^= state >> 17
      state ^= state << 5
      let value = UInt8(state & 0xFF)
      let base = idx * 4
      pixels[base] = value
      pixels[base + 1] = value
      pixels[base + 2] = value
      pixels[base + 3] = 255
    }

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
    guard let data = CFDataCreate(nil, pixels, pixels.count),
          let provider = CGDataProvider(data: data) else {
      return nil
    }
    return CGImage(
      width: size,
      height: size,
      bitsPerComponent: 8,
      bitsPerPixel: 32,
      bytesPerRow: size * 4,
      space: colorSpace,
      bitmapInfo: bitmapInfo,
      provider: provider,
      decode: nil,
      shouldInterpolate: false,
      intent: .defaultIntent
    )
  }
}

struct FrostedGrainOverlay: View {
  let opacity: Double

  var body: some View {
    if let tile = FrostedGrainTexture.tileImage, opacity > 0 {
      Image(decorative: tile, scale: 2)
        .resizable(resizingMode: .tile)
        .opacity(opacity)
        .blendMode(.overlay)
        .allowsHitTesting(false)
    }
  }
}

/// Unified Apple frosted-glass surface palette tuned for both Light and Dark
/// modes. In Light Mode, inner surfaces intentionally avoid stacking opaque white
/// layers over light glass so behind-window vibrancy stays visibly alive even
/// over bright white webpages.
struct GlassSurface {
  let colorScheme: ColorScheme
  let reduceTransparency: Bool
  let material: WindowMaterial
  var frostIntensity: Double = 0.5

  private var isDark: Bool { colorScheme == .dark }
  private var resolvedMaterial: WindowMaterial { material.effectiveMaterial }
  private var clampedFrostIntensity: Double { min(max(frostIntensity, 0), 1) }
  private var sheenScale: Double { 0.45 + clampedFrostIntensity * 1.1 }
  private var grainScale: Double { 0.35 + clampedFrostIntensity * 1.3 }

  // MARK: - Outer Window Optics

  /// Subtle cool frosted veil + top specular light for non-native-glass hosts,
  /// and an ultra-delicate frost veil on native glass.
  var windowSheen: LinearGradient? {
    guard !reduceTransparency else { return nil }
    let scale = sheenScale
    switch resolvedMaterial {
    case .frosted:
      if isDark {
        return LinearGradient(
          stops: [
            .init(color: Color.white.opacity(0.055 * scale), location: 0),
            .init(color: Color.white.opacity(0.012 * scale), location: 0.32),
            .init(color: .clear, location: 0.70)
          ],
          startPoint: .top,
          endPoint: .bottom
        )
      }
      // Cool frosted depth veil in Light Mode so glass feels distinct even on pure white pages.
      return LinearGradient(
        stops: [
          .init(color: Color.white.opacity(min(0.45, 0.16 * scale)), location: 0),
          .init(color: Color(red: 0.86, green: 0.89, blue: 0.94).opacity(min(0.32, 0.10 * scale)), location: 0.45),
          .init(color: Color(red: 0.82, green: 0.85, blue: 0.91).opacity(min(0.38, 0.14 * scale)), location: 1)
        ],
        startPoint: .top,
        endPoint: .bottom
      )
    case .liquidGlass:
      return nil
    case .classicFrost:
      if isDark {
        return LinearGradient(
          stops: [
            .init(color: Color.white.opacity(0.05 * scale), location: 0),
            .init(color: .clear, location: 0.55)
          ],
          startPoint: .top,
          endPoint: .bottom
        )
      }
      return LinearGradient(
        stops: [
          .init(color: Color.white.opacity(min(0.35, 0.12 * scale)), location: 0),
          .init(color: Color.black.opacity(0.03 * scale), location: 1)
        ],
        startPoint: .top,
        endPoint: .bottom
      )
    }
  }

  /// Tactile etched micro-grain opacity for frosted glass surfaces.
  var grainOpacity: Double {
    guard !reduceTransparency else { return 0 }
    switch resolvedMaterial {
    case .frosted:
      return (isDark ? 0.04 : 0.032) * grainScale
    case .classicFrost:
      return (isDark ? 0.03 : 0.024) * grainScale
    case .liquidGlass:
      return 0
    }
  }

  /// Only draw custom outer rim borders when AppKit isn't already rendering the
  /// native macOS 26 `NSGlassEffectView` refractive bezel.
  var showsCustomWindowRim: Bool {
    reduceTransparency || !resolvedMaterial.usesNativeGlassHost
  }

  var windowInnerRim: LinearGradient {
    if reduceTransparency {
      return LinearGradient(
        colors: [Color.primary.opacity(isDark ? 0.16 : 0.10)],
        startPoint: .top,
        endPoint: .bottom
      )
    }
    if isDark {
      return LinearGradient(
        stops: [
          .init(color: Color.white.opacity(0.24), location: 0),
          .init(color: Color.white.opacity(0.09), location: 0.45),
          .init(color: Color.white.opacity(0.04), location: 1)
        ],
        startPoint: .top,
        endPoint: .bottom
      )
    }
    return LinearGradient(
      stops: [
        .init(color: Color.white.opacity(0.75), location: 0),
        .init(color: Color.white.opacity(0.30), location: 0.45),
        .init(color: Color.white.opacity(0.14), location: 1)
      ],
      startPoint: .top,
      endPoint: .bottom
    )
  }

  var windowOuterHairline: Color {
    isDark ? Color.black.opacity(0.45) : Color.black.opacity(0.12)
  }

  // MARK: - Search Well (Recessed Frosted Surface)

  func searchFill(isFocused: Bool) -> Color {
    if reduceTransparency {
      return Color(nsColor: .textBackgroundColor).opacity(isFocused ? 0.96 : 0.85)
    }
    if isDark {
      return Color.white.opacity(isFocused ? 0.11 : 0.065)
    }
    return isFocused
      ? Color.white.opacity(0.34)
      : Color.black.opacity(0.055)
  }

  func searchStroke(isFocused: Bool) -> Color {
    if isFocused {
      return Color.accentColor.opacity(isDark ? 0.58 : 0.45)
    }
    return isDark
      ? Color.white.opacity(0.12)
      : Color.black.opacity(0.09)
  }

  // MARK: - Toolbar Pill Buttons (Translucent Glass Controls)

  func controlFill(isHovered: Bool, isPressed: Bool, isActive: Bool) -> Color {
    if isActive {
      if isDark {
        return Color.accentColor.opacity(isPressed ? 0.34 : isHovered ? 0.28 : 0.22)
      }
      return Color.accentColor.opacity(isPressed ? 0.26 : isHovered ? 0.20 : 0.15)
    }
    if reduceTransparency {
      return Color(nsColor: .controlBackgroundColor)
        .opacity(isPressed ? 0.95 : isHovered ? 0.88 : 0.72)
    }
    if isDark {
      return Color.white.opacity(isPressed ? 0.22 : isHovered ? 0.14 : 0.08)
    }
    return Color.black.opacity(isPressed ? 0.12 : isHovered ? 0.075 : 0.04)
  }

  func controlStroke(isHovered: Bool, isActive: Bool) -> LinearGradient {
    if isActive {
      let color = Color.accentColor.opacity(isHovered ? 0.52 : 0.35)
      return LinearGradient(colors: [color, color.opacity(0.7)], startPoint: .top, endPoint: .bottom)
    }
    if isDark {
      return LinearGradient(
        colors: [
          Color.white.opacity(isHovered ? 0.24 : 0.16),
          Color.white.opacity(isHovered ? 0.08 : 0.04)
        ],
        startPoint: .top,
        endPoint: .bottom
      )
    }
    return LinearGradient(
      colors: [
        Color.white.opacity(isHovered ? 0.72 : 0.55),
        Color.black.opacity(isHovered ? 0.13 : 0.08)
      ],
      startPoint: .top,
      endPoint: .bottom
    )
  }

  // MARK: - Inset Frosted Well (Slideout Preview Container)

  var insetCardFill: Color {
    if reduceTransparency {
      return Color(nsColor: .controlBackgroundColor).opacity(0.92)
    }
    // In Light Mode, use a very gentle recessed dark tint instead of opaque white
    // so behind-window frosted light remains alive across the entire panel.
    return isDark
      ? Color.white.opacity(0.055)
      : Color.black.opacity(0.032)
  }

  var insetCardStroke: LinearGradient {
    if isDark {
      return LinearGradient(
        colors: [Color.white.opacity(0.15), Color.white.opacity(0.045)],
        startPoint: .top,
        endPoint: .bottom
      )
    }
    return LinearGradient(
      colors: [Color.white.opacity(0.62), Color.black.opacity(0.075)],
      startPoint: .top,
      endPoint: .bottom
    )
  }

  // MARK: - List Rows & Keycaps

  func rowFill(isSelected: Bool, isHovered: Bool) -> Color {
    if isSelected {
      return Color(nsColor: .selectedContentBackgroundColor)
        .opacity(isDark ? 0.24 : 0.14)
    }
    if isHovered {
      return isDark
        ? Color.white.opacity(0.075)
        : Color.black.opacity(0.05)
    }
    return .clear
  }

  func rowStroke(isSelected: Bool, isHovered: Bool) -> Color {
    if isSelected {
      return Color(nsColor: .selectedContentBackgroundColor)
        .opacity(isDark ? 0.42 : 0.30)
    }
    if isHovered {
      return isDark
        ? Color.white.opacity(0.10)
        : Color.black.opacity(0.065)
    }
    return .clear
  }

  func keycapFill(isSelected: Bool) -> Color {
    if isDark {
      return Color.white.opacity(isSelected ? 0.15 : 0.09)
    }
    return Color.black.opacity(isSelected ? 0.085 : 0.055)
  }

  func keycapStroke(isSelected: Bool) -> Color {
    if isDark {
      return Color.white.opacity(isSelected ? 0.20 : 0.11)
    }
    return Color.black.opacity(isSelected ? 0.11 : 0.08)
  }

  var subtleSeparator: Color {
    isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.10)
  }

  // MARK: - Filter & Action Pills

  func pillFill(isSelected: Bool, isHovered: Bool) -> Color {
    if isSelected {
      return Color.accentColor.opacity(isDark ? 0.28 : 0.16)
    }
    if reduceTransparency {
      return Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 0.9 : 0.65)
    }
    if isDark {
      return Color.white.opacity(isHovered ? 0.13 : 0.065)
    }
    return Color.black.opacity(isHovered ? 0.08 : 0.04)
  }

  func pillStroke(isSelected: Bool, isHovered: Bool) -> Color {
    if isSelected {
      return Color.accentColor.opacity(isDark ? 0.55 : 0.38)
    }
    if isDark {
      return Color.white.opacity(isHovered ? 0.20 : 0.10)
    }
    return Color.black.opacity(isHovered ? 0.12 : 0.07)
  }
}
