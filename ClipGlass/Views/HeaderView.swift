import Defaults
import SwiftUI

private struct CategoryPillButton: View {
  @Environment(AppState.self) private var appState
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Default(.windowMaterial) private var windowMaterial
  @Default(.glassFrostIntensity) private var frostIntensity

  let category: ContentCategory
  let isSelected: Bool
  let action: () -> Void

  @State private var isHovered = false
  @State private var dragLockToken = UUID()

  private var surface: GlassSurface {
    GlassSurface(
      colorScheme: colorScheme,
      reduceTransparency: reduceTransparency,
      material: windowMaterial,
      frostIntensity: frostIntensity
    )
  }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 4) {
        Image(systemName: category.systemImage)
          .font(.system(size: 10, weight: .semibold))
        Text(verbatim: category.title)
          .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
          .lineLimit(1)
      }
      .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .background(
        surface.pillFill(isSelected: isSelected, isHovered: isHovered),
        in: Capsule()
      )
      .overlay {
        Capsule()
          .strokeBorder(surface.pillStroke(isSelected: isSelected, isHovered: isHovered), lineWidth: 0.75)
      }
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .animation(Motion.microHover(reduceMotion: reduceMotion), value: isHovered)
    .animation(Motion.microPress(reduceMotion: reduceMotion), value: isSelected)
    .onHover { inside in
      isHovered = inside
      appState.appDelegate?.panel.setDragBlocked(inside, token: dragLockToken)
    }
    .onDisappear {
      isHovered = false
      appState.appDelegate?.panel.setDragBlocked(false, token: dragLockToken)
    }
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

struct HeaderView: View {
  @Environment(AppState.self) private var appState
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Default(.showTitle) private var showTitle
  @Default(.showSearch) private var showSearch
  @Default(.ignoreEvents) private var ignoreEvents
  @Default(.pasteByDefault) private var pasteByDefault

  let controller: SlideoutController
  @FocusState.Binding var searchFocused: Bool

  private var previewPlacement: SlideoutPlacement {
    controller.placement
  }

  private var previewIsOpen: Bool {
    controller.state.isOpen
  }

  private var canTogglePreview: Bool {
    previewIsOpen || appState.navigator.leadHistoryItem != nil || appState.navigator.pasteStackSelected
  }

  private var isPaused: Bool {
    ignoreEvents || appState.pauseUntil != nil
  }

  private var showsAccessibilityBanner: Bool {
    pasteByDefault && !appState.accessibilityAllowed
  }

  private var showCategoryPills: Bool {
    !appState.history.all.isEmpty || appState.history.activeCategory != .all
  }

  var body: some View {
    @Bindable var history = appState.history

    VStack(spacing: 7) {
      HStack(spacing: 7) {
        if showTitle {
          Image(systemName: isPaused ? "pause.circle.fill" : "clipboard")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isPaused ? Color.orange : Color.accentColor)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)

          Text(verbatim: AppBrand.displayName)
            .font(.system(size: 14, weight: .semibold))
            .lineLimit(1)
            .truncationMode(.tail)
        }

        Spacer(minLength: 8)

        ToolbarMenu {
          Button {
            appState.requestHistoryClear(.unpinned)
          } label: {
            Label("clear", systemImage: "trash")
          }
          .keyboardShortcut(.delete, modifiers: [.command, .option])

          Button(role: .destructive) {
            appState.requestHistoryClear(.all)
          } label: {
            Label("clear_all", systemImage: "trash.slash")
          }
          .keyboardShortcut(.delete, modifiers: [.command, .option, .shift])
        } label: {
          Image(systemName: "trash")
        }
        .disabled(appState.history.all.isEmpty)
        .help(Text("clear"))

        ToolbarButton(isActive: previewIsOpen) {
          controller.togglePreview()
        } label: {
          Image(
            systemName: previewPlacement == .right
              ? "sidebar.left" : "sidebar.right"
          )
          .contentTransition(.symbolEffect(.replace))
        }
        .shortcutKeyHelp(
          name: .togglePreview,
          key: "PreviewKey",
          tableName: "PreviewItemView",
          replacementKey: "previewKey",
          fallbackKey: "toggle_preview_action",
          fallbackValue: "Toggle preview"
        )
        .disabled(!canTogglePreview)
        .accessibilityLabel(Text(verbatim: NSLocalizedString(
          "toggle_preview_action",
          bundle: .main,
          value: "Toggle preview",
          comment: "Toolbar action"
        )))

        ToolbarMenu(isActive: isPaused) {
          if isPaused {
            Button {
              appState.resumeRecording()
            } label: {
              Label(
                NSLocalizedString("resume_recording", bundle: .main, value: "Resume recording", comment: "Resume clipboard recording"),
                systemImage: "play.circle.fill"
              )
            }
          } else {
            Menu {
              Button {
                appState.pauseRecording(for: 5 * 60)
              } label: {
                Text(verbatim: NSLocalizedString("pause_5_min", bundle: .main, value: "For 5 minutes", comment: "Pause for 5 minutes"))
              }

              Button {
                appState.pauseRecording(for: 15 * 60)
              } label: {
                Text(verbatim: NSLocalizedString("pause_15_min", bundle: .main, value: "For 15 minutes", comment: "Pause for 15 minutes"))
              }

              Button {
                appState.pauseRecording(for: nil)
              } label: {
                Text(verbatim: NSLocalizedString("pause_indefinitely", bundle: .main, value: "Until resumed", comment: "Pause until resumed"))
              }
            } label: {
              Label(
                NSLocalizedString("pause_recording", bundle: .main, value: "Pause recording", comment: "Pause recording menu"),
                systemImage: "pause.circle"
              )
            }
          }

          Divider()

          Button {
            appState.openPreferences()
          } label: {
            Label("preferences", systemImage: "gearshape")
          }
          .keyboardShortcut(",", modifiers: .command)

          Divider()

          Button {
            appState.openAbout()
          } label: {
            Label("about", systemImage: "info.circle")
          }

          Button(role: .destructive) {
            appState.quit()
          } label: {
            Label("quit", systemImage: "power")
          }
          .keyboardShortcut("q", modifiers: .command)
        } label: {
          Image(systemName: "gearshape")
        }
        .help(Text("preferences"))
      }

      if isPaused {
        HStack(spacing: 6) {
          Image(systemName: "pause.circle.fill")
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.orange)

          if let remaining = appState.formattedPauseRemaining {
            let format = NSLocalizedString(
              "recording_paused_remaining",
              bundle: .main,
              value: "Paused · %@",
              comment: "Timed pause countdown banner"
            )
            Text(verbatim: String(format: format, remaining))
              .font(.system(size: 11.5, weight: .medium).monospacedDigit())
              .foregroundStyle(.primary)
              .contentTransition(.numericText())
          } else {
            Text(verbatim: NSLocalizedString(
              "recording_paused_banner",
              bundle: .main,
              value: "Recording paused",
              comment: "Indefinite pause banner"
            ))
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.primary)
          }

          Spacer(minLength: 4)

          Button {
            Motion.withSnappyAnimation {
              appState.resumeRecording()
            }
          } label: {
            Text(verbatim: NSLocalizedString(
              "resume_short",
              bundle: .main,
              value: "Resume",
              comment: "Short resume button label"
            ))
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.orange.opacity(0.20), in: Capsule())
            .foregroundStyle(.orange)
          }
          .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
          RoundedRectangle(cornerRadius: 9, style: .continuous)
            .strokeBorder(Color.orange.opacity(0.28), lineWidth: 0.75)
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
      }

      if showsAccessibilityBanner {
        HStack(spacing: 6) {
          Image(systemName: "hand.raised.fill")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.orange)

          Text(verbatim: NSLocalizedString(
            "accessibility_banner_text",
            bundle: .main,
            value: "Auto-paste needs Accessibility access",
            comment: "Banner when pasteByDefault is enabled without Accessibility trust"
          ))
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(.primary)
          .lineLimit(1)
          .truncationMode(.tail)

          Spacer(minLength: 4)

          Button {
            appState.requestAccessibilityAccess()
          } label: {
            Text(verbatim: NSLocalizedString(
              "accessibility_banner_action",
              bundle: .main,
              value: "Grant",
              comment: "Short button to open Accessibility settings"
            ))
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.orange.opacity(0.20), in: Capsule())
            .foregroundStyle(.orange)
          }
          .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
          RoundedRectangle(cornerRadius: 9, style: .continuous)
            .strokeBorder(Color.orange.opacity(0.28), lineWidth: 0.75)
        }
        .help(Text(verbatim: NSLocalizedString(
          "accessibility_readd_hint",
          bundle: .main,
          value: "If ClipGlass is already listed in System Settings > Privacy & Security > Accessibility, remove it with “−” and re-add it with “+”.",
          comment: "Tooltip explaining how to refresh ad-hoc Accessibility trust"
        )))
        .transition(.opacity.combined(with: .move(edge: .top)))
      }

      // Keep the field alive while using "during search" mode. It remains the
      // focused keyboard target while collapsed and expands after the first
      // character is entered.
      if showSearch {
        HStack(alignment: .center, spacing: 0) {
          SearchFieldView(
            placeholder: "search_placeholder",
            query: $history.searchQuery,
            isFocused: searchFocused
          )
          .focused($searchFocused)
          .frame(maxWidth: .infinity)
          // Only reliable way to disable the cursor. allowsHitTesting() does not work.
          .offset(y: appState.searchVisible ? 0 : -Popup.itemHeight)
        }
        .frame(height: appState.searchVisible ? 32 : 0, alignment: .top)
        .opacity(appState.searchVisible ? 1 : 0)
        .clipped()
        .allowsHitTesting(appState.searchVisible)
        .layoutPriority(1)
      }

      if showCategoryPills {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 5) {
            ForEach(ContentCategory.allCases) { category in
              CategoryPillButton(
                category: category,
                isSelected: history.activeCategory == category
              ) {
                Motion.withSnappyAnimation {
                  history.activeCategory = category
                }
              }
            }
          }
          .padding(.vertical, 1)
        }
        .help(Text(verbatim: NSLocalizedString(
          "category_filter_hint",
          bundle: .main,
          value: "Press Tab to switch category",
          comment: "Tooltip for category filter pills"
        )))
      }
    }
    .animation(Motion.snappy(reduceMotion: reduceMotion), value: appState.searchVisible)
    .animation(Motion.snappy(reduceMotion: reduceMotion), value: isPaused)
    .animation(Motion.snappy(reduceMotion: reduceMotion), value: showsAccessibilityBanner)
    .animation(Motion.microPress(reduceMotion: reduceMotion), value: previewPlacement)
    .onAppear {
      appState.refreshAccessibilityStatus()
    }
    .onChange(of: scenePhase) {
      if scenePhase == .active {
        appState.refreshAccessibilityStatus()
      } else if scenePhase == .background {
        if !history.searchQuery.isEmpty {
          history.searchQuery = ""
        }
        if history.activeCategory != .all {
          history.activeCategory = .all
        }
      }
    }
    .padding(.top, Popup.verticalPadding)
    .padding(.horizontal, Popup.horizontalPadding + 2)
    .background(.clear)
    .readHeight(appState, into: \.popup.headerHeight)
  }
}
