import Defaults
import SwiftUI

struct KeyboardShortcutView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Default(.windowMaterial) private var windowMaterial
  @Default(.glassFrostIntensity) private var frostIntensity

  var shortcut: KeyShortcut?
  var isSelected = false

  private var surface: GlassSurface {
    GlassSurface(
      colorScheme: colorScheme,
      reduceTransparency: reduceTransparency,
      material: windowMaterial,
      frostIntensity: frostIntensity
    )
  }

  var body: some View {
    if let shortcut, !shortcut.keyDescription.isEmpty {
      HStack(spacing: 2) {
        if !shortcut.modifiersDescription.isEmpty {
          Text(verbatim: shortcut.modifiersDescription)
        }
        Text(verbatim: shortcut.keyDescription)
          .monospacedDigit()
      }
      .lineLimit(1)
      .fixedSize()
      .font(.system(size: 11, weight: .semibold, design: .rounded))
      .padding(.horizontal, 6)
      .frame(minWidth: 28)
      .frame(height: 21)
      .background(
        surface.keycapFill(isSelected: isSelected),
        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .strokeBorder(surface.keycapStroke(isSelected: isSelected), lineWidth: 0.5)
      }
      .foregroundStyle(isSelected ? .primary : .secondary)
      .animation(Motion.microHover(reduceMotion: reduceMotion), value: isSelected)
    }
  }
}

#Preview {
  List {
    KeyboardShortcutView(shortcut: KeyShortcut(key: .a, modifierFlags: [.command]))
    KeyboardShortcutView(shortcut: KeyShortcut(key: .w))
    KeyboardShortcutView(shortcut: KeyShortcut(key: .one, modifierFlags: [.command]))
    KeyboardShortcutView(shortcut: KeyShortcut(key: .two, modifierFlags: [.command]))
    KeyboardShortcutView()

    KeyboardShortcutView(shortcut: KeyShortcut(key: .delete, modifierFlags: [.command, .option, .control, .shift]))
    KeyboardShortcutView(shortcut: KeyShortcut(key: .c, modifierFlags: [.command, .option]))
  }
}
