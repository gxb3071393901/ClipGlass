import SwiftUI

struct CollapsedStackItem<Content: View>: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  let maxItems: Int
  let index: Int
  let open: Bool

  @State private var height: CGFloat = 0
  var content: () -> Content

  private var offset: Double {
    if open || index == 0 || height <= 0 {
      return 0
    }
    if index + 1 > maxItems {
      return -height
    }
    return -height * 0.75
  }

  private var scale: Double {
    if open || reduceMotion {
      return 1
    }
    return pow(0.98, Double(index))
  }

  private var opacity: Double {
    if open {
      return 1
    }
    if index + 1 > maxItems {
      return 0
    }
    return pow(0.95, Double(index))
  }

  var body: some View {
    content()
      .onGeometryChange(for: CGFloat.self) { proxy in
        proxy.size.height
      } action: { newHeight in
        if abs(height - newHeight) >= 0.5 {
          height = newHeight
        }
      }
      .offset(y: offset)
      .padding(.bottom, offset)
      .opacity(opacity)
      .scaleEffect(scale, anchor: .center)
      .animation(Motion.snappy(reduceMotion: reduceMotion), value: open)
      .zIndex(Double(-index))
  }
}

struct PasteStackView: View {
  var stack: PasteStack
  var open: Bool = false

  @Environment(AppState.self) private var appState

  private func indexTagFor(_ index: Int) -> Int? {
    if open {
      return index
    }
    if index == 0 {
      return stack.items.count - 1
    }
    return nil
  }

  var body: some View {
    let maxItems = min(3, stack.items.count)
    LazyVStack(spacing: 0) {
      ForEach(Array(stack.items[..<maxItems].enumerated()), id: \.element.id) { (index, element) in
        CollapsedStackItem(maxItems: maxItems, index: index, open: open) {
          PasteStackItemView(
            stack: self.stack,
            item: element,
            index: indexTagFor(index),
            isSelected: appState.navigator.pasteStackSelected
          )
          .opacity(index > 0 ? 0 : 1)
          .accessibilityHidden(!open && index > 0)
          .background(
            appState.navigator.pasteStackSelected
              ? Color(nsColor: .selectedContentBackgroundColor).opacity(0.2)
              : Color(nsColor: .controlBackgroundColor).opacity(0.72)
          )
          .overlay {
            RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous)
              .stroke(
                appState.navigator.pasteStackSelected
                  ? Color(nsColor: .selectedContentBackgroundColor).opacity(0.72)
                  : Color.primary.opacity(0.1),
                lineWidth: appState.navigator.pasteStackSelected ? 1.25 : 0.75
              )
          }
          .clipShape(
            RoundedRectangle(cornerRadius: Popup.cornerRadius, style: .continuous)
          )
          .shadow(
            color: Color(.sRGBLinear, white: 0, opacity: open ? 0 : 0.1),
            radius: 4,
            y: 2
          )
        }
      }
    }
    .hoverSelectionId(stack.id)
  }
}
