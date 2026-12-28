import Defaults
import SwiftData
import SwiftUI

struct ContentView: View {
  @State private var appState = AppState.shared
  @State private var modifierFlags = ModifierFlags()
  @State private var scenePhase: ScenePhase = .background
  @State private var historyLoadError: String?

  @FocusState private var searchFocused: Bool
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Default(.windowMaterial) private var windowMaterial
  @Default(.glassFrostIntensity) private var frostIntensity
  @Default(.suppressClearUnpinnedAlert) private var suppressClearUnpinnedAlert
  @Default(.suppressClearAllAlert) private var suppressClearAllAlert

  private var surface: GlassSurface {
    GlassSurface(
      colorScheme: colorScheme,
      reduceTransparency: reduceTransparency,
      material: windowMaterial,
      frostIntensity: frostIntensity
    )
  }

  private var clearConfirmationPresented: Binding<Bool> {
    Binding(
      get: { appState.pendingHistoryClear != nil },
      set: { isPresented in
        if !isPresented {
          appState.cancelHistoryClear()
        }
      }
    )
  }

  private var clearSuppression: Binding<Bool> {
    Binding(
      get: {
        switch appState.pendingHistoryClear {
        case .unpinned: suppressClearUnpinnedAlert
        case .all: suppressClearAllAlert
        case nil: false
        }
      },
      set: { newValue in
        switch appState.pendingHistoryClear {
        case .unpinned: suppressClearUnpinnedAlert = newValue
        case .all: suppressClearAllAlert = newValue
        case nil: break
        }
      }
    )
  }

  private var clearDialogTitle: LocalizedStringKey {
    appState.pendingHistoryClear == .all
      ? "clear_all_alert_message"
      : "clear_unpinned_alert_message"
  }

  private var clearDialogComment: LocalizedStringKey {
    appState.pendingHistoryClear == .all
      ? "clear_all_alert_comment"
      : "clear_unpinned_alert_comment"
  }

  var body: some View {
    ZStack {
      if reduceTransparency {
        Color(nsColor: .windowBackgroundColor)
      } else {
        if let sheen = surface.windowSheen {
          sheen
            .allowsHitTesting(false)
        }
        FrostedGrainOverlay(opacity: surface.grainOpacity)
      }

      KeyHandlingView(searchQuery: $appState.history.searchQuery, searchFocused: $searchFocused) {
        VStack(spacing: 0) {
          SlideoutView(controller: appState.preview) {
            HeaderView(
              controller: appState.preview,
              searchFocused: $searchFocused
            )

            HistoryListView(
              searchQuery: $appState.history.searchQuery,
              searchFocused: $searchFocused
            )
            .padding(.horizontal, Popup.horizontalPadding)
            .onAppear {
              searchFocused = true
            }
            .onMouseMove {
              appState.navigator.isKeyboardNavigating = false
            }
          } slideout: {
            SlideoutContentView()
          }
          .frame(minHeight: 0)
          .layoutPriority(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .task {
        do {
          try await appState.history.load()
        } catch {
          historyLoadError = error.localizedDescription
        }
      }
    }
    .clipShape(
      RoundedRectangle(
        cornerRadius: Popup.windowCornerRadius,
        style: .continuous
      )
    )
    .overlay {
      if surface.showsCustomWindowRim {
        RoundedRectangle(
          cornerRadius: Popup.windowCornerRadius - 0.5,
          style: .continuous
        )
        .inset(by: 0.5)
        .strokeBorder(surface.windowInnerRim, lineWidth: 1)
        .allowsHitTesting(false)
      }
    }
    .overlay {
      if surface.showsCustomWindowRim {
        RoundedRectangle(
          cornerRadius: Popup.windowCornerRadius,
          style: .continuous
        )
        .strokeBorder(surface.windowOuterHairline, lineWidth: 0.5)
        .allowsHitTesting(false)
      }
    }
    .confirmationDialog(
      clearDialogTitle,
      isPresented: clearConfirmationPresented,
      titleVisibility: .visible
    ) {
      Button(
        appState.pendingHistoryClear == .all
          ? "clear_all_alert_confirm"
          : "clear_unpinned_alert_confirm",
        role: .destructive
      ) {
        appState.confirmHistoryClear()
      }
      Button("clear_alert_cancel", role: .cancel) {
        appState.cancelHistoryClear()
      }
    } message: {
      Text(clearDialogComment)
    }
    .dialogSuppressionToggle(isSuppressed: clearSuppression)
    .alert(
      NSLocalizedString(
        "history_load_failure_title",
        bundle: .main,
        value: "History could not be loaded",
        comment: "History loading failure title"
      ),
      isPresented: Binding(
        get: { historyLoadError != nil },
        set: { if !$0 { historyLoadError = nil } }
      )
    ) {
      Button("ok_action", role: .cancel) {
        historyLoadError = nil
      }
    } message: {
      Text(verbatim: historyLoadError ?? "")
    }
    .environment(appState)
    .environment(modifierFlags)
    .environment(\.scenePhase, scenePhase)
    .onHover { isInside in
      appState.preview.handlePointerHoverChanged(isInsidePanel: isInside)
    }
    // FloatingPanel is not a scene, so let's implement custom scenePhase..
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) {
      if let window = $0.object as? NSWindow,
         window.identifier == NSUserInterfaceItemIdentifier(AppBrand.bundleIdentifier) {
        scenePhase = .active
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) {
      if let window = $0.object as? NSWindow,
         window.identifier == NSUserInterfaceItemIdentifier(AppBrand.bundleIdentifier) {
        scenePhase = .background
      }
    }
  }
}

#Preview {
  ContentView()
    .environment(\.locale, .init(identifier: "en"))
    .modelContainer(Storage.shared.container)
}
