import Defaults
import SwiftUI

struct SearchFieldView: View {
  var placeholder: LocalizedStringKey
  @Binding var query: String
  var isFocused: Bool = false

  @Environment(AppState.self) private var appState
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Default(.windowMaterial) private var windowMaterial
  @Default(.glassFrostIntensity) private var frostIntensity
  @State private var isClearHovered = false
  @State private var dragLockToken = UUID()

  private var surface: GlassSurface {
    GlassSurface(
      colorScheme: colorScheme,
      reduceTransparency: reduceTransparency,
      material: windowMaterial,
      frostIntensity: frostIntensity
    )
  }

  private var clearTransition: AnyTransition {
    reduceMotion
      ? .opacity
      : .opacity.combined(with: .scale(scale: 0.85))
  }

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(isFocused ? Color.accentColor : Color.secondary)
        .animation(Motion.microHover(reduceMotion: reduceMotion), value: isFocused)

      TextField(placeholder, text: $query)
        .disableAutocorrection(true)
        .lineLimit(1)
        .textFieldStyle(.plain)
        .onSubmit {
          appState.select()
        }

      if !query.isEmpty {
        Button {
          query = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(isClearHovered ? Color.primary.opacity(0.78) : Color.secondary)
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isClearHovered = $0 }
        .animation(Motion.microHover(reduceMotion: reduceMotion), value: isClearHovered)
        .transition(clearTransition)
        .help(Text(verbatim: NSLocalizedString(
          "clear_search",
          bundle: .main,
          value: "Clear search",
          comment: "Search field clear button tooltip"
        )))
        .accessibilityLabel(Text(verbatim: NSLocalizedString(
          "clear_search",
          bundle: .main,
          value: "Clear search",
          comment: "Search field clear button accessibility label"
        )))
      }
    }
    .animation(Motion.microPress(reduceMotion: reduceMotion), value: query.isEmpty)
    .padding(.horizontal, 10)
    .frame(height: 32)
    .background(
      surface.searchFill(isFocused: isFocused),
      in: RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous)
    )
    .overlay {
      RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous)
        .strokeBorder(
          surface.searchStroke(isFocused: isFocused),
          lineWidth: isFocused ? 1 : 0.75
        )
    }
    .animation(Motion.microHover(reduceMotion: reduceMotion), value: isFocused)
    .onHover { inside in
      appState.appDelegate?.panel.setDragBlocked(inside, token: dragLockToken)
    }
    .onDisappear {
      appState.appDelegate?.panel.setDragBlocked(false, token: dragLockToken)
    }
  }
}

#Preview {
  return List {
    SearchFieldView(placeholder: "search_placeholder", query: .constant(""), isFocused: false)
    SearchFieldView(placeholder: "search_placeholder", query: .constant("search"), isFocused: true)
  }
  .frame(width: 300)
  .environment(\.locale, .init(identifier: "en"))
}
