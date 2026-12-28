import Defaults
import SwiftUI

struct HistoryListView: View {
  @Binding var searchQuery: String
  @FocusState.Binding var searchFocused: Bool

  @Environment(AppState.self) private var appState
  @Environment(ModifierFlags.self) private var modifierFlags
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @Default(.pinTo) private var pinTo
  @State private var measuredScrollContentHeight: CGFloat = 0

  private var pinnedItems: [HistoryItemDecorator] {
    appState.history.pinnedItems
  }
  private var unpinnedItems: [HistoryItemDecorator] {
    appState.history.unpinnedItems
  }

  private var pinsVisible: Bool {
    return !pinnedItems.isEmpty
  }

  private var pasteStackVisible: Bool {
    if let stack = appState.history.pasteStack,
       !stack.items.isEmpty {
      return true
    }
    return false
  }

  private var emptyStateVisible: Bool {
    pinnedItems.isEmpty && unpinnedItems.isEmpty && !pasteStackVisible
  }

  private var isFiltered: Bool {
    !searchQuery.isEmpty || appState.history.activeCategory != .all
  }

  private var emptyStateTitle: String {
    if !isFiltered {
      return NSLocalizedString(
        "history_empty_title",
        bundle: .main,
        value: "Clipboard history is empty",
        comment: "Empty clipboard history title"
      )
    }
    return NSLocalizedString(
      "search_empty_title",
      bundle: .main,
      value: "No matching items",
      comment: "Empty search result title"
    )
  }

  private var emptyStateComment: String {
    if !isFiltered {
      return NSLocalizedString(
        "history_empty_comment",
        bundle: .main,
        value: "Copy something and it will appear here.",
        comment: "Empty clipboard history help"
      )
    }
    if searchQuery.isEmpty && appState.history.activeCategory != .all {
      return NSLocalizedString(
        "category_empty_comment",
        bundle: .main,
        value: "No items in this category yet.",
        comment: "Empty category filter help"
      )
    }
    return NSLocalizedString(
      "search_empty_comment",
      bundle: .main,
      value: "Try another search term.",
      comment: "Empty search result help"
    )
  }

  private var topPadding: CGFloat {
    return Popup.verticalSeparatorPadding
  }

  private var bottomPadding: CGFloat {
    return Popup.verticalSeparatorPadding
  }

  private func topSeparator() -> some View {
    Divider()
      .padding(.horizontal, Popup.horizontalSeparatorPadding)
      .padding(.top, Popup.verticalSeparatorPadding)
  }

  @ViewBuilder
  private func bottomSeparator() -> some View {
    Divider()
      .padding(.horizontal, Popup.horizontalSeparatorPadding)
      .padding(.bottom, Popup.verticalSeparatorPadding)
  }

  @ViewBuilder
  private func separator() -> some View {
    Divider()
      .padding(.horizontal, Popup.horizontalSeparatorPadding)
      .padding(.vertical, Popup.verticalSeparatorPadding)
  }

  var body: some View {
    let topPinsVisible = pinTo == .top && pinsVisible
    let bottomPinsVisible = pinTo == .bottom && pinsVisible
    let topSeparatorVisible = topPinsVisible || pasteStackVisible
    let bottomSeparatorVisible = bottomPinsVisible
    let scrollTopPadding = topSeparatorVisible ? Popup.verticalSeparatorPadding : topPadding
    let scrollBottomPadding = bottomSeparatorVisible ? Popup.verticalSeparatorPadding : bottomPadding

    VStack(spacing: 0) {
      if let stack = appState.history.pasteStack,
         !stack.items.isEmpty {
        PasteStackView(stack: stack)
          .transition(.opacity)

        if topPinsVisible {
          separator()
        }
      }

      if topPinsVisible {
        PinsView(items: pinnedItems)
      }

      if topSeparatorVisible {
        topSeparator()
      }
    }
    .padding(.top, topSeparatorVisible ? topPadding : 0)
    .readHeight(appState, into: \.popup.extraTopHeight)

    ScrollView {
      ScrollViewReader { proxy in
        Group {
          if emptyStateVisible {
            VStack(spacing: 8) {
              Image(systemName: isFiltered ? "magnifyingglass" : "clipboard")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.secondary)
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)

              Text(verbatim: emptyStateTitle)
                .font(.headline)
                .multilineTextAlignment(.center)

              Text(verbatim: emptyStateComment)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

              if appState.history.activeCategory != .all {
                Button {
                  Motion.withSnappyAnimation {
                    appState.history.activeCategory = .all
                  }
                } label: {
                  Text(verbatim: NSLocalizedString(
                    "category_show_all",
                    bundle: .main,
                    value: "Show All",
                    comment: "Reset category filter button"
                  ))
                  .font(.caption.weight(.medium))
                  .padding(.horizontal, 10)
                  .padding(.vertical, 4)
                  .background(Color.accentColor.opacity(0.14), in: Capsule())
                  .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
              }
            }
            .frame(maxWidth: .infinity, minHeight: 120)
            .padding(.horizontal, 24)
            .transition(.opacity)
          } else {
            MultipleSelectionListView(items: unpinnedItems) { previous, item, next, index in
              HistoryItemView(item: item, previous: previous, next: next, index: index)
            }
          }
        }
        .animation(Motion.snappyOpacity(reduceMotion: reduceMotion), value: emptyStateVisible)
        .animation(Motion.microPress(reduceMotion: reduceMotion), value: searchQuery.isEmpty)
        .padding(.top, scrollTopPadding)
        .padding(.bottom, scrollBottomPadding)
        .onChange(of: appState.navigator.scrollTarget) { _, target in
          guard let target else { return }
          withTransaction(Transaction(animation: nil)) {
            proxy.scrollTo(target)
          }
          appState.navigator.scrollTarget = nil
        }
        .onChange(of: scenePhase) {
          if scenePhase == .active {
            searchFocused = true
            appState.navigator.isKeyboardNavigating = true
            appState.navigator.select(item: appState.history.unpinnedItems.first ?? appState.history.pinnedItems.first)
            appState.preview.enableAutoOpen()
            appState.preview.resetAutoOpenSuppression()
            appState.preview.startAutoOpen()
          } else {
            modifierFlags.flags = []
            appState.navigator.isKeyboardNavigating = true
            appState.preview.cancelAutoOpen()
          }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
          proxy.size.height
        } action: { newHeight in
          measuredScrollContentHeight = newHeight
          let candidateTotal = newHeight + appState.popup.headerHeight + appState.popup.extraTopHeight + appState.popup.extraBottomHeight
          let actualPanelHeight = appState.appDelegate?.panel.isPresented == true
            ? appState.appDelegate?.panel.frame.height
            : nil
          let currentTarget = actualPanelHeight ?? appState.popup.preferredHeight(for: appState.popup.height)
          let candidateTarget = appState.popup.preferredHeight(for: candidateTotal)
          let isExplicit = appState.popup.isExplicitResizeActive

          // Only resize the panel when an explicit layout change occurred
          // (search/filter/item delta) or when the clamped visible window height
          // actually differs from the real panel height. Ignore LazyVStack
          // total-height estimation jitter when content already exceeds max height.
          if isExplicit || abs(candidateTarget - currentTarget) >= 1 {
            appState.popup.resize(height: newHeight, force: isExplicit)
          } else {
            appState.popup.height = candidateTotal
          }
        }
        .onChange(of: appState.popup.headerHeight) { _, _ in
          guard measuredScrollContentHeight > 0 else { return }
          appState.popup.resize(height: measuredScrollContentHeight)
        }
        .onChange(of: appState.popup.needsResize) { _, needsResize in
          if needsResize, measuredScrollContentHeight > 0 {
            appState.popup.resize(height: measuredScrollContentHeight)
          }
        }
        .task(id: searchQuery) {
          guard !searchQuery.isEmpty else { return }
          try? await Task.sleep(for: .milliseconds(300))
          guard !Task.isCancelled else { return }
          let count = pinnedItems.count + unpinnedItems.count
          if count == 0 {
            Motion.announce(emptyStateTitle)
          } else {
            let format = NSLocalizedString(
              "search_results_count",
              bundle: .main,
              value: "%d matching items",
              comment: "VoiceOver announcement for search results count"
            )
            Motion.announce(String(format: format, count))
          }
        }
      }
      .contentMargins(.leading, 10, for: .scrollIndicators)
      .contentMargins(.top, scrollTopPadding, for: .scrollIndicators)
      .contentMargins(.bottom, scrollBottomPadding, for: .scrollIndicators)
    }

    VStack(spacing: 0) {
      if bottomSeparatorVisible {
        bottomSeparator()
      }

      if bottomPinsVisible {
        PinsView(items: pinnedItems)
      }
    }
    .padding(.bottom, bottomSeparatorVisible ? bottomPadding : 0)
    .readHeight(appState, into: \.popup.extraBottomHeight)
  }
}
