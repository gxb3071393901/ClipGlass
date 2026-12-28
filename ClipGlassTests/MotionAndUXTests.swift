import AppKit
import Defaults
import SwiftUI
import XCTest
@testable import ClipGlass

@MainActor
final class MotionAndUXTests: XCTestCase {
  func testMotionReduceMotionDegradation() {
    XCTAssertNil(Motion.instant)
    XCTAssertEqual(Motion.effectiveDuration(Motion.layoutSlideoutDuration, reduceMotion: true), 0)
    XCTAssertEqual(Motion.effectiveDuration(Motion.layoutResizeDuration, reduceMotion: true), 0)
    XCTAssertEqual(Motion.effectiveDuration(Motion.panelOpenDuration, reduceMotion: true), 0)
    XCTAssertEqual(Motion.effectiveDuration(Motion.panelCloseDuration, reduceMotion: true), 0)

    XCTAssertEqual(
      Motion.effectiveDuration(Motion.layoutSlideoutDuration, reduceMotion: false),
      Motion.layoutSlideoutDuration
    )
    XCTAssertNil(Motion.microHover(reduceMotion: true))
    XCTAssertNil(Motion.snappy(reduceMotion: true))
    XCTAssertNil(Motion.layoutSlideout(reduceMotion: true))
    XCTAssertNotNil(Motion.microHover(reduceMotion: false))
    XCTAssertNotNil(Motion.snappy(reduceMotion: false))
    XCTAssertNotNil(Motion.layoutSlideout(reduceMotion: false))
  }

  func testThrottlerExecutesImmediatelyAfterIdleAndCoalescesBurst() {
    let throttler = Throttler(minimumDelay: 0.08)
    var callValues: [Int] = []

    let start = CFAbsoluteTimeGetCurrent()
    throttler.throttle {
      callValues.append(1)
    }
    let firstElapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1_000
    XCTAssertEqual(callValues, [1], "First call after idle should execute synchronously without delay")
    XCTAssertLessThan(firstElapsedMs, 10.0)

    let burstExpectation = expectation(description: "Burst coalesced")
    throttler.throttle { callValues.append(2) }
    throttler.throttle { callValues.append(3) }
    throttler.throttle {
      callValues.append(4)
      burstExpectation.fulfill()
    }

    wait(for: [burstExpectation], timeout: 0.5)
    XCTAssertEqual(callValues, [1, 4], "Rapid follow-up calls should coalesce to the latest call")
  }

  func testCollectionNearestDoesNotCrashWithArraySliceIndices() {
    let items = ["a", "b", "c", "d", "e"]

    // Leading items filtered out (forces `.some(let index), .none` branch with currentIndex > 0)
    let afterFirst = items.nearest(to: "c") { $0 == "d" || $0 == "e" }
    XCTAssertEqual(afterFirst, "d")

    // Both forward and backward matches exist
    let closest = items.nearest(to: "c") { $0 == "a" || $0 == "d" }
    XCTAssertEqual(closest, "d")

    // Closer backward match
    let closerBack = items.nearest(to: "c") { $0 == "b" || $0 == "e" }
    XCTAssertEqual(closerBack, "b")

    // Only backward match
    let onlyBack = items.nearest(to: "e") { $0 == "a" }
    XCTAssertEqual(onlyBack, "a")

    // No match
    XCTAssertNil(items.nearest(to: "c") { _ in false })
  }

  func testSlideoutDragDoesNotPersistPerFrameAndCommitsOnce() {
    var contentWrites = 0
    var slideoutWrites = 0
    let controller = SlideoutController(
      onContentResize: { _ in contentWrites += 1 },
      onSlideoutResize: { _ in slideoutWrites += 1 }
    )
    controller.updateWidthsDuringDrag(contentWidth: 420, slideoutWidth: 360)
    XCTAssertEqual(contentWrites, 0)
    XCTAssertEqual(slideoutWrites, 0)

    // Simulate 60 frames of live divider dragging
    for step in 1...60 {
      controller.updateWidthsDuringDrag(
        contentWidth: CGFloat(420 - step),
        slideoutWidth: CGFloat(360 + step)
      )
    }
    XCTAssertEqual(contentWrites, 0, "Dragging must not persist contentWidth per frame")
    XCTAssertEqual(slideoutWrites, 0, "Dragging must not persist slideoutWidth per frame")

    controller.commitWidths()
    XCTAssertEqual(contentWrites, 1)
    XCTAssertEqual(slideoutWrites, 1)
    XCTAssertEqual(controller.contentWidth, 360)
    XCTAssertEqual(controller.slideoutWidth, 420)
  }

  func testSlideoutRapidInterruptsMaintainAnchorZeroDrift() {
    let window = NSWindow(
      contentRect: NSRect(x: 200, y: 300, width: 400, height: 500),
      styleMask: [.titled],
      backing: .buffered,
      defer: false
    )
    let controller = SlideoutController(onContentResize: { _ in }, onSlideoutResize: { _ in })
    controller.windowOverride = window
    controller.reduceMotionOverride = true
    controller.updateWidthsDuringDrag(contentWidth: 400, slideoutWidth: 320)

    // Seed a selected history item so togglePreview allows opening.
    let history = History.shared
    let previousItems = history.all
    let item = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "anchor-test".data(using: .utf8)
      )
    ])
    Storage.shared.context.insert(item)
    let decorator = history.add(item)
    AppState.shared.navigator.select(item: decorator)
    defer {
      history.delete(decorator)
      _ = previousItems
    }

    let initialMaxY = window.frame.maxY
    let initialMinX = window.frame.minX

    // Rapid 10 toggles under right placement (even count -> back to closed)
    controller.placement = .right
    for _ in 0..<10 {
      controller.togglePreview(trigger: .manual)
    }
    XCTAssertEqual(controller.state, .closed)
    XCTAssertEqual(window.frame.maxY, initialMaxY, accuracy: 0.5)
    XCTAssertEqual(window.frame.minX, initialMinX, accuracy: 0.5)
    XCTAssertEqual(window.frame.width, 400, accuracy: 0.5)

    // Odd toggle leaves it open on the right without drifting top-left anchor
    controller.togglePreview(trigger: .manual)
    XCTAssertEqual(controller.state, .open)
    XCTAssertEqual(window.frame.maxY, initialMaxY, accuracy: 0.5)
    XCTAssertEqual(window.frame.minX, initialMinX, accuracy: 0.5)
    XCTAssertEqual(window.frame.width, 720, accuracy: 0.5)

    // Verify targetFrame anchor math for left placement (main content stays pinned on right edge)
    controller.resetForPanelClose()
    window.setFrame(NSRect(x: 600, y: 300, width: 400, height: 500), display: false)
    let leftOpenFrame = controller.targetFrame(
      for: window.frame,
      targetState: .opening,
      placement: .left
    )
    XCTAssertEqual(leftOpenFrame.maxX, 1000, accuracy: 0.5)
    XCTAssertEqual(leftOpenFrame.minX, 280, accuracy: 0.5)
    XCTAssertEqual(leftOpenFrame.maxY, 800, accuracy: 0.5)
  }

  func testFloatingPanelDragBlockingRefCount() {
    let panel = FloatingPanel(
      contentRect: NSRect(x: 0, y: 0, width: 400, height: 500),
      identifier: "test.panel.draglock",
      onClose: {}
    ) {
      EmptyView()
    }

    XCTAssertTrue(panel.isMovableByWindowBackground)
    panel.setDragBlocked(true, token: "btn-a")
    XCTAssertFalse(panel.isMovableByWindowBackground)

    panel.setDragBlocked(true, token: "btn-b")
    panel.setDragBlocked(false, token: "btn-a")
    XCTAssertFalse(panel.isMovableByWindowBackground, "Second active hover token must keep drag blocked")

    panel.setDragBlocked(false, token: "btn-b")
    XCTAssertTrue(panel.isMovableByWindowBackground)

    panel.setDragBlocked(true, token: "divider")
    panel.resetDragBlocks()
    XCTAssertTrue(panel.isMovableByWindowBackground)
  }

  func testFloatingPanelInstantCloseAndInterruptibleAnimatedClose() {
    var closeCallbackCount = 0
    let panel = FloatingPanel(
      contentRect: NSRect(x: 100, y: 100, width: 400, height: 420),
      identifier: "test.panel.lifecycle",
      onClose: { closeCallbackCount += 1 }
    ) {
      EmptyView()
    }

    // Open then instant close (paste-on-select path must be 0ms synchronous)
    panel.open(height: 420, at: .center)
    XCTAssertTrue(panel.isPresented)

    let closeStart = CFAbsoluteTimeGetCurrent()
    panel.close(animated: false)
    let closeMs = (CFAbsoluteTimeGetCurrent() - closeStart) * 1_000
    XCTAssertFalse(panel.isPresented)
    XCTAssertFalse(panel.isVisible)
    XCTAssertLessThan(closeMs, 25.0)
    XCTAssertEqual(closeCallbackCount, 1)

    // Animated close interrupted immediately by reopen must not dismiss the reopened panel
    panel.open(height: 420, at: .center)
    panel.close(animated: true)
    panel.open(height: 420, at: .center)

    let settle = expectation(description: "Wait past close animation duration")
    DispatchQueue.main.asyncAfter(deadline: .now() + Motion.panelCloseDuration + 0.12) {
      settle.fulfill()
    }
    wait(for: [settle], timeout: 1.0)

    XCTAssertTrue(panel.isPresented)
    XCTAssertTrue(panel.isVisible)
    XCTAssertEqual(panel.alphaValue, 1, accuracy: 0.01)
    XCTAssertFalse(panel.ignoresMouseEvents)

    panel.close(animated: false)
  }

  func testPerformance200ItemsNavigationSearchAndLongTextReuse() {
    let history = History.shared
    let savedSize = Defaults[.size]
    let savedRetention = Defaults[.historyRetention]
    Defaults[.size] = 250
    Defaults[.historyRetention] = .forever
    history.clearAll()

    defer {
      history.searchQuery = ""
      history.clearAll()
      Defaults[.size] = savedSize
      Defaults[.historyRetention] = savedRetention
    }

    // Seed 200 items including hex color codes and normal snippets
    for idx in 0..<200 {
      let text = idx % 10 == 0
        ? String(format: "#%06X", (idx * 9973) & 0xFFFFFF)
        : "Clipboard history benchmark entry number \(idx) — swift motion quality check"
      let content = HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: text.data(using: .utf8)
      )
      let item = HistoryItem(contents: [content])
      Storage.shared.context.insert(item)
      item.title = item.generateTitle()
      history.add(item)
    }
    XCTAssertEqual(history.items.count, 200)

    // 1. Measure 50 rapid keyboard steps
    let navigator = AppState.shared.navigator
    navigator.highlightFirst()
    var stepDurationsMs: [Double] = []
    for _ in 0..<50 {
      let t0 = CFAbsoluteTimeGetCurrent()
      navigator.highlightNext()
      stepDurationsMs.append((CFAbsoluteTimeGetCurrent() - t0) * 1_000)
    }
    stepDurationsMs.sort()
    let stepP95Ms = stepDurationsMs[Int(Double(stepDurationsMs.count) * 0.95)]

    // 2. Measure search first-keystroke response & 0ms synchronous clear
    let searchStart = CFAbsoluteTimeGetCurrent()
    history.searchQuery = "entry number 19"
    let searchFirstMs = (CFAbsoluteTimeGetCurrent() - searchStart) * 1_000
    XCTAssertFalse(history.items.isEmpty)

    let clearStart = CFAbsoluteTimeGetCurrent()
    history.searchQuery = ""
    let searchClearMs = (CFAbsoluteTimeGetCurrent() - clearStart) * 1_000
    XCTAssertEqual(history.items.count, 200)

    // 3. Measure ColorImage cache hit throughput (100 calls)
    _ = ColorImage.from("#ff8942")
    let colorStart = CFAbsoluteTimeGetCurrent()
    for _ in 0..<100 {
      XCTAssertNotNil(ColorImage.from("#ff8942"))
    }
    let color100Ms = (CFAbsoluteTimeGetCurrent() - colorStart) * 1_000

    // 4. Measure 100KB LargeTextPreviewView reuse across 20 switches
    let longTextA = String(repeating: "ClipGlass fluid motion performance payload A. ", count: 2_300)
    let longTextB = String(repeating: "ClipGlass fluid motion performance payload B. ", count: 2_300)
    let scrollView = LargeTextPreviewView.makeScrollView(text: longTextA)
    let textView = scrollView.documentView as! NSTextView
    var textSwitchMs: [Double] = []
    for idx in 0..<20 {
      let payload = idx % 2 == 0 ? longTextB : longTextA
      let t0 = CFAbsoluteTimeGetCurrent()
      LargeTextPreviewView.apply(text: payload, to: textView, in: scrollView, resetScroll: true)
      textSwitchMs.append((CFAbsoluteTimeGetCurrent() - t0) * 1_000)
    }
    textSwitchMs.sort()
    let textP95Ms = textSwitchMs[Int(Double(textSwitchMs.count) * 0.95)]

    print(
      String(
        format: "[BENCHMARK] stepP95=%.3fms searchFirst=%.3fms searchClear=%.3fms color100=%.3fms longText100KB_P95=%.3fms",
        stepP95Ms,
        searchFirstMs,
        searchClearMs,
        color100Ms,
        textP95Ms
      )
    )

    // 120Hz frame budget is 8.33ms
    XCTAssertLessThan(stepP95Ms, 8.33)
    XCTAssertLessThan(searchFirstMs, 35.0)
    XCTAssertLessThan(searchClearMs, 35.0)
    XCTAssertLessThan(color100Ms, 5.0)
    XCTAssertLessThan(textP95Ms, 15.0)
  }

  func testLocalizationIntegrityForSupportedLanguages() throws {
    let languages = ["en", "zh-Hans", "zh-Hant"]
    let requiredLocalizableKeys = [
      "search_placeholder",
      "preferences",
      "ok_action",
      "clear_search",
      "stop_paste_stack",
      "preview_shown_announcement",
      "preview_hidden_announcement",
      "pin_limit_reached",
      "search_results_count",
      "category_all",
      "category_text",
      "category_links",
      "category_images",
      "category_files",
      "category_filter_hint",
      "category_empty_comment",
      "category_show_all",
      "time_just_now",
      "time_minutes_short",
      "time_hours_short",
      "time_days_short",
      "pause_recording",
      "pause_5_min",
      "pause_15_min",
      "pause_indefinitely",
      "resume_recording",
      "recording_paused_remaining",
      "recording_paused_banner",
      "action_paste",
      "action_paste_plain_text",
      "action_edit_item",
      "action_open_url",
      "action_copy_clean_url",
      "action_copy_formatted_json",
      "action_copy_minified_json",
      "action_save_image_png",
      "action_reveal_in_finder",
      "action_copy_file_path"
    ]
    let requiredPreviewKeys = [
      "CopyExtractedText",
      "CopyExtractedTextDone",
      "PreviewImageLoadFailed",
      "PinKey",
      "UnpinKey",
      "preview_json_formatted",
      "preview_json_minified",
      "preview_json_raw",
      "preview_ocr_text_toggle",
      "preview_save_png",
      "preview_save_edit",
      "preview_save_and_paste"
    ]
    let requiredAppearanceKeys = [
      "WindowMaterial",
      "WindowMaterialFrosted",
      "WindowMaterialLiquidGlass",
      "WindowMaterialClassicFrost",
      "GlassFrostIntensity",
      "PanelAppearance",
      "PanelAppearanceSystem",
      "PanelAppearanceLight",
      "PanelAppearanceDark"
    ]
    let requiredStorageKeys = [
      "Backup",
      "BackupExport",
      "BackupImport",
      "BackupDescription",
      "BackupExportSuccess",
      "BackupImportSuccess"
    ]
    let requiredAdvancedKeys = [
      "IgnoreSensitiveContent",
      "IgnoreSensitiveContentDescription"
    ]
    let requiredGeneralKeys = [
      "OpenTooltip",
      "PinTooltip",
      "DeleteTooltip",
      "ShowPreviewTooltip",
      "GrantAccessibility"
    ]

    for lang in languages {
      guard let lprojURL = Bundle.main.url(forResource: lang, withExtension: "lproj"),
            let langBundle = Bundle(url: lprojURL) else {
        XCTFail("Missing \(lang).lproj bundle")
        continue
      }

      for key in requiredLocalizableKeys {
        let value = langBundle.localizedString(forKey: key, value: "__MISSING__", table: "Localizable")
        XCTAssertNotEqual(value, "__MISSING__", "Missing Localizable.\(key) in \(lang)")
        XCTAssertFalse(value.isEmpty, "Empty Localizable.\(key) in \(lang)")
      }

      for key in requiredPreviewKeys {
        let value = langBundle.localizedString(forKey: key, value: "__MISSING__", table: "PreviewItemView")
        XCTAssertNotEqual(value, "__MISSING__", "Missing PreviewItemView.\(key) in \(lang)")
        XCTAssertFalse(value.isEmpty, "Empty PreviewItemView.\(key) in \(lang)")
      }

      for key in requiredAppearanceKeys {
        let value = langBundle.localizedString(forKey: key, value: "__MISSING__", table: "AppearanceSettings")
        XCTAssertNotEqual(value, "__MISSING__", "Missing AppearanceSettings.\(key) in \(lang)")
        XCTAssertFalse(value.isEmpty, "Empty AppearanceSettings.\(key) in \(lang)")
      }

      for key in requiredStorageKeys {
        let value = langBundle.localizedString(forKey: key, value: "__MISSING__", table: "StorageSettings")
        XCTAssertNotEqual(value, "__MISSING__", "Missing StorageSettings.\(key) in \(lang)")
        XCTAssertFalse(value.isEmpty, "Empty StorageSettings.\(key) in \(lang)")
      }

      for key in requiredAdvancedKeys {
        let value = langBundle.localizedString(forKey: key, value: "__MISSING__", table: "AdvancedSettings")
        XCTAssertNotEqual(value, "__MISSING__", "Missing AdvancedSettings.\(key) in \(lang)")
        XCTAssertFalse(value.isEmpty, "Empty AdvancedSettings.\(key) in \(lang)")
      }

      for key in requiredGeneralKeys {
        let value = langBundle.localizedString(forKey: key, value: "__MISSING__", table: "GeneralSettings")
        XCTAssertNotEqual(value, "__MISSING__", "Missing GeneralSettings.\(key) in \(lang)")
        XCTAssertFalse(value.contains("%@"), "Unformatted placeholder in GeneralSettings.\(key) (\(lang)): \(value)")
      }

      let openTooltip = langBundle.localizedString(forKey: "OpenTooltip", value: "", table: "GeneralSettings")
      XCTAssertTrue(openTooltip.contains("⌥V"), "GeneralSettings.OpenTooltip in \(lang) should mention ⌥V")
    }
  }

  func testApplicationNameFallbackUsesAppStemInsteadOfParentDirectory() {
    let fakeAppURL = URL(fileURLWithPath: "/Applications/NonExistentSample.app")
    XCTAssertEqual(
      NSWorkspace.shared.applicationName(url: fakeAppURL),
      "NonExistentSample"
    )
  }

  func testAllMenuIconsResolveValidSystemSymbols() {
    for icon in MenuIcon.allCases {
      let image = icon.image
      XCTAssertGreaterThan(image.size.width, 0)
      XCTAssertGreaterThan(image.size.height, 0)
    }
  }

  func testWindowMaterialDefaultsToFrostedGlassAndSwitchesCleanly() {
    let savedMaterial = Defaults[.windowMaterial]
    Defaults[.windowMaterial] = .frosted
    defer { Defaults[.windowMaterial] = savedMaterial }

    let panel = FloatingPanel(
      contentRect: NSRect(x: 0, y: 0, width: 420, height: 480),
      identifier: "test.panel.material",
      onClose: {}
    ) {
      EmptyView()
    }

    if #available(macOS 26.0, *) {
      let glassView = panel.contentView as? NSGlassEffectView
      XCTAssertNotNil(glassView, "macOS 26+ frosted glass should host tinted NSGlassEffectView")
      XCTAssertEqual(glassView?.style, .regular)
      XCTAssertNotNil(glassView?.tintColor)
    } else {
      let frostedView = panel.contentView as? NSVisualEffectView
      XCTAssertNotNil(frostedView)
      XCTAssertEqual(frostedView?.material, .fullScreenUI)
      XCTAssertNotNil(frostedView?.maskImage)
    }

    // Verify micro-grain tile and optical sheen respect Reduce Transparency
    XCTAssertNotNil(FrostedGrainTexture.tileImage)
    let lightFrosted = GlassSurface(colorScheme: .light, reduceTransparency: false, material: .frosted)
    let reducedFrosted = GlassSurface(colorScheme: .dark, reduceTransparency: true, material: .frosted)
    XCTAssertNotNil(lightFrosted.windowSheen)
    XCTAssertGreaterThan(lightFrosted.grainOpacity, 0)
    XCTAssertNil(reducedFrosted.windowSheen)
    XCTAssertEqual(reducedFrosted.grainOpacity, 0)

    // Verify switching across all 3 materials works cleanly
    panel.applyWindowMaterial(.liquidGlass)
    if #available(macOS 26.0, *) {
      let clearGlass = panel.contentView as? NSGlassEffectView
      XCTAssertNotNil(clearGlass)
      XCTAssertEqual(clearGlass?.style, .clear)
    }

    panel.applyWindowMaterial(.classicFrost)
    let classicView = panel.contentView as? NSVisualEffectView
    XCTAssertNotNil(classicView)
    XCTAssertEqual(classicView?.material, .underWindowBackground)
    XCTAssertNotNil(classicView?.maskImage)

    panel.applyWindowMaterial(.frosted)
    if #available(macOS 26.0, *) {
      XCTAssertTrue(panel.contentView is NSGlassEffectView)
    }
  }

  func testContentClassifierURLJSONCodeTimeAndSensitiveDetection() throws {
    // URL detection & tracking parameter stripping
    let dirtyURLText = "https://analytics.example.com/pages/dashboard/2270267?appId=1004337&sheetId=3272128&utm_source=newsletter&fbclid=abc123&spm=top"
    let parsedURL = try XCTUnwrap(ContentClassifier.primaryURL(in: dirtyURLText))
    XCTAssertEqual(ContentClassifier.displayHost(for: parsedURL), "analytics.example.com")
    XCTAssertTrue(ContentClassifier.hasTrackingParameters(in: parsedURL))
    let cleanedURL = ContentClassifier.stripTrackingParameters(from: parsedURL)
    XCTAssertEqual(
      cleanedURL.absoluteString,
      "https://analytics.example.com/pages/dashboard/2270267?appId=1004337&sheetId=3272128"
    )
    XCTAssertFalse(ContentClassifier.hasTrackingParameters(in: cleanedURL))
    XCTAssertNil(ContentClassifier.primaryURL(in: "visit https://example.com today"))

    // JSON formatting & minifying
    let compactJSON = #"{"account_id":7412469683,"status":"ok"}"#
    XCTAssertTrue(ContentClassifier.isValidJSON(compactJSON))
    let pretty = try XCTUnwrap(ContentClassifier.prettyPrintedJSON(from: compactJSON))
    XCTAssertTrue(pretty.contains("\n"))
    let minified = try XCTUnwrap(ContentClassifier.minifiedJSON(from: pretty))
    XCTAssertFalse(minified.contains("\n"))
    XCTAssertFalse(ContentClassifier.isValidJSON("not json at all"))

    // SQL / Code detection
    XCTAssertTrue(ContentClassifier.isCodeLike("SELECT * FROM sample_order_summary_180d LIMIT 10"))
    XCTAssertTrue(ContentClassifier.isCodeLike("func greet() -> String {\n  return \"hi\"\n}"))
    XCTAssertFalse(ContentClassifier.isCodeLike("Meeting notes for Friday afternoon"))

    // Relative time formatting
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    XCTAssertFalse(ContentClassifier.relativeTimeString(from: now.addingTimeInterval(-10), relativeTo: now).isEmpty)
    XCTAssertTrue(ContentClassifier.relativeTimeString(from: now.addingTimeInterval(-300), relativeTo: now).contains("5"))
    XCTAssertTrue(ContentClassifier.relativeTimeString(from: now.addingTimeInterval(-7200), relativeTo: now).contains("2"))
    XCTAssertTrue(ContentClassifier.relativeTimeString(from: now.addingTimeInterval(-3 * 86_400), relativeTo: now).contains("3"))

    // Sensitive content detection
    XCTAssertTrue(ContentClassifier.isLikelySensitive("-----BEGIN OPENSSH PRIVATE KEY-----\nabc"))
    XCTAssertTrue(ContentClassifier.isLikelySensitive("Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9"))
    XCTAssertTrue(ContentClassifier.isLikelySensitive("sk-proj-1234567890abcdefghijklmno"))
    XCTAssertTrue(ContentClassifier.isLikelySensitive("ghp_1234567890abcdefghijklmnop"))
    XCTAssertTrue(ContentClassifier.isLikelySensitive("AKIAIOSFODNN7EXAMPLE"))
    XCTAssertFalse(ContentClassifier.isLikelySensitive(compactJSON))
    XCTAssertFalse(ContentClassifier.isLikelySensitive("sample_order_summary_180d"))
  }

  func testCategoryFilteringAndFullTextAndAppNameSearch() {
    let history = History.shared
    let savedSearchMode = Defaults[.searchMode]
    let savedSize = Defaults[.size]
    Defaults[.searchMode] = .exact
    Defaults[.size] = 50
    history.activeCategory = .all
    history.searchQuery = ""
    history.clearAll()

    defer {
      history.activeCategory = .all
      history.searchQuery = ""
      history.clearAll()
      Defaults[.searchMode] = savedSearchMode
      Defaults[.size] = savedSize
    }

    func makeTextItem(_ text: String, app: String? = nil) -> HistoryItemDecorator {
      let item = HistoryItem(contents: [
        HistoryItemContent(
          type: NSPasteboard.PasteboardType.string.rawValue,
          value: text.data(using: .utf8)
        )
      ])
      Storage.shared.context.insert(item)
      item.application = app
      item.title = item.generateTitle()
      return history.add(item)
    }

    let longPayload = String(repeating: "x", count: 1_200) + "BEYOND_ONE_THOUSAND_NEEDLE"
    let longItem = makeTextItem(longPayload, app: "com.apple.TextEdit")
    let linkItem = makeTextItem("https://analytics.example.com/pages/dashboard/2270267", app: "Google Chrome")
    let jsonItem = makeTextItem(#"{"account_id":123}"#, app: "Cursor")

    let fileURL = URL(fileURLWithPath: "/tmp/clipglass-sample.txt")
    let fileItemModel = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.fileURL.rawValue,
        value: fileURL.dataRepresentation
      )
    ])
    Storage.shared.context.insert(fileItemModel)
    fileItemModel.title = fileItemModel.generateTitle()
    let fileItem = history.add(fileItemModel)

    // Category filters
    XCTAssertEqual(ContentCategory.all.next(), .text)
    XCTAssertEqual(ContentCategory.all.previous(), .files)

    history.activeCategory = .links
    XCTAssertEqual(history.items, [linkItem])
    XCTAssertEqual(linkItem.badgeSystemImage, "link")

    history.activeCategory = .files
    XCTAssertEqual(history.items, [fileItem])
    XCTAssertEqual(fileItem.badgeSystemImage, "doc")

    history.activeCategory = .text
    XCTAssertEqual(Set(history.items.map(\.id)), Set([longItem.id, jsonItem.id]))
    XCTAssertEqual(jsonItem.badgeSystemImage, "curlybraces")

    // Full-text search beyond 1,000-character title truncation
    history.activeCategory = .all
    let beyondResults = Search().search(string: "BEYOND_ONE_THOUSAND_NEEDLE", within: history.all)
    XCTAssertEqual(beyondResults.map(\.object), [longItem])
    XCTAssertTrue(beyondResults.first?.ranges.isEmpty == true)

    // Source-app search
    let appResults = Search().search(string: "chrome", within: history.all)
    XCTAssertEqual(appResults.map(\.object), [linkItem])
  }

  func testDragProvidersAndInlineTextEditing() throws {
    let history = History.shared
    history.clearAll()
    defer { history.clearAll() }

    let itemModel = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "initial plain text".data(using: .utf8)
      )
    ])
    Storage.shared.context.insert(itemModel)
    itemModel.title = itemModel.generateTitle()
    let decorator = history.add(itemModel)

    XCTAssertTrue(decorator.canEditText)
    XCTAssertFalse(decorator.isJSON)
    XCTAssertFalse(decorator.makeDragItemProvider().registeredTypeIdentifiers.isEmpty)

    // Inline edit transforms plain text into valid JSON and updates metadata cleanly
    decorator.updateTextContent(#"{"edited":true}"#)
    XCTAssertEqual(decorator.previewText, #"{"edited":true}"#)
    XCTAssertTrue(decorator.isJSON)
    XCTAssertEqual(decorator.badgeSystemImage, "curlybraces")
    XCTAssertEqual(try Storage.shared.removeOrphanedContents(), 0)

    // Image drag provider registers PNG representation
    let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
      NSColor.systemBlue.setFill()
      rect.fill()
      return true
    }
    let pngData = try XCTUnwrap(image.tiffRepresentation)
    let imageModel = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.tiff.rawValue,
        value: pngData
      )
    ])
    Storage.shared.context.insert(imageModel)
    let imageDecorator = history.add(imageModel)
    let dragProvider = imageDecorator.makeDragItemProvider()
    XCTAssertTrue(dragProvider.hasItemConformingToTypeIdentifier("public.png"))
    XCTAssertNotNil(imageDecorator.exportImagePNGData())
    XCTAssertFalse(imageDecorator.imageSummaryTitle.isEmpty)
    XCTAssertTrue(imageDecorator.imageMetadataSubtitle().contains("16×16"))
  }

  func testPasteStackUnlockedTimedPauseAndPanelAppearanceOverride() {
    XCTAssertTrue(AppState.shared.multiSelectionEnabled)
    AppState.shared.history.interruptPasteStack()
    XCTAssertFalse(PasteStack.isMonitoring)

    // Timed pause & resume
    let savedIgnoreEvents = Defaults[.ignoreEvents]
    defer {
      AppState.shared.resumeRecording()
      Defaults[.ignoreEvents] = savedIgnoreEvents
    }

    AppState.shared.pauseRecording(for: 300)
    XCTAssertTrue(Defaults[.ignoreEvents])
    XCTAssertTrue(AppState.shared.isRecordingPaused)
    XCTAssertNotNil(AppState.shared.pauseUntil)
    XCTAssertNotNil(AppState.shared.formattedPauseRemaining)

    AppState.shared.resumeRecording()
    XCTAssertFalse(Defaults[.ignoreEvents])
    XCTAssertFalse(AppState.shared.isRecordingPaused)
    XCTAssertNil(AppState.shared.pauseUntil)
    XCTAssertNil(AppState.shared.formattedPauseRemaining)

    AppState.shared.pauseRecording(for: nil)
    XCTAssertTrue(Defaults[.ignoreEvents])
    XCTAssertNil(AppState.shared.pauseUntil)
    AppState.shared.resumeRecording()

    // Panel appearance override & frost intensity scaling
    let savedAppearance = Defaults[.panelAppearance]
    let savedIntensity = Defaults[.glassFrostIntensity]
    defer {
      Defaults[.panelAppearance] = savedAppearance
      Defaults[.glassFrostIntensity] = savedIntensity
    }

    let panel = FloatingPanel(
      contentRect: NSRect(x: 0, y: 0, width: 400, height: 420),
      identifier: "test.panel.appearance",
      onClose: {}
    ) {
      EmptyView()
    }

    panel.applyPanelAppearance(.dark)
    XCTAssertEqual(panel.appearance?.name, .darkAqua)
    panel.applyPanelAppearance(.light)
    XCTAssertEqual(panel.appearance?.name, .aqua)
    panel.applyPanelAppearance(.system)
    XCTAssertNil(panel.appearance)

    let lowFrost = GlassSurface(colorScheme: .light, reduceTransparency: false, material: .frosted, frostIntensity: 0.0)
    let highFrost = GlassSurface(colorScheme: .light, reduceTransparency: false, material: .frosted, frostIntensity: 1.0)
    XCTAssertLessThan(lowFrost.grainOpacity, highFrost.grainOpacity)
  }

  func testHistoryBackupRoundTripAndDeduplication() throws {
    let history = History.shared
    let savedSize = Defaults[.size]
    Defaults[.size] = 50
    history.clearAll()
    defer {
      history.clearAll()
      Defaults[.size] = savedSize
    }

    let firstModel = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "Pinned SQL query".data(using: .utf8)
      )
    ])
    Storage.shared.context.insert(firstModel)
    firstModel.pin = "b"
    firstModel.title = firstModel.generateTitle()
    _ = history.add(firstModel)

    let secondModel = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "https://clipglass.local/docs".data(using: .utf8)
      )
    ])
    Storage.shared.context.insert(secondModel)
    secondModel.title = secondModel.generateTitle()
    _ = history.add(secondModel)

    let exportedData = try HistoryBackup.exportData(from: history.all)
    history.clearAll()
    XCTAssertTrue(history.all.isEmpty)

    let firstImport = try HistoryBackup.importData(exportedData, into: history)
    XCTAssertEqual(firstImport, HistoryBackupImportResult(importedCount: 2, skippedDuplicates: 0))
    XCTAssertEqual(history.all.count, 2)
    XCTAssertTrue(history.all.contains { $0.item.pin == "b" && $0.previewText == "Pinned SQL query" })

    // Re-importing the same backup must skip all duplicates cleanly
    let secondImport = try HistoryBackup.importData(exportedData, into: history)
    XCTAssertEqual(secondImport, HistoryBackupImportResult(importedCount: 0, skippedDuplicates: 2))
    XCTAssertEqual(history.all.count, 2)
  }

  func testImageThumbnailAndPreviewSurviveDuplicatePasteAndReloadAfterInvalidation() async throws {
    let history = History.shared
    let savedSize = Defaults[.size]
    Defaults[.size] = 50
    history.clearAll()
    defer {
      history.clearAll()
      Defaults[.size] = savedSize
    }

    let sourceImage = NSImage(size: NSSize(width: 64, height: 48), flipped: false) { rect in
      NSColor.systemIndigo.setFill()
      rect.fill()
      return true
    }
    let tiffData = try XCTUnwrap(sourceImage.tiffRepresentation)
    let firstModel = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.tiff.rawValue,
        value: tiffData
      )
    ])
    Storage.shared.context.insert(firstModel)
    let decorator = history.add(firstModel)

    // Decode thumbnail and preview initially
    decorator.ensureThumbnailImage()
    _ = await decorator.thumbnailImageGenerationTask?.result
    let initialPreview = try await decorator.asyncGetPreviewImage()
    XCTAssertNotNil(decorator.thumbnailImage)
    XCTAssertNotNil(initialPreview)
    let revisionBeforePaste = decorator.imageRevision

    // Simulate pasting/re-copying the exact same image back through Clipboard -> History.add
    let duplicateModel = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.tiff.rawValue,
        value: tiffData
      ),
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.fromApp.rawValue,
        value: "".data(using: .utf8)
      )
    ])
    Storage.shared.context.insert(duplicateModel)
    let returned = history.add(duplicateModel)

    XCTAssertTrue(returned === decorator)
    XCTAssertNotNil(decorator.thumbnailImage, "Pasting an image must not wipe its cached thumbnail")
    XCTAssertNotNil(decorator.previewImage, "Pasting an image must not wipe its cached preview")
    XCTAssertEqual(decorator.imageRevision, revisionBeforePaste)

    // Explicit invalidation (e.g. imageMaxHeight change or modified copy) bumps revision and cleanly reloads
    decorator.cleanupImages()
    XCTAssertNil(decorator.thumbnailImage)
    XCTAssertNil(decorator.previewImage)
    XCTAssertEqual(decorator.imageRevision, revisionBeforePaste + 1)

    decorator.ensureThumbnailImage()
    _ = await decorator.thumbnailImageGenerationTask?.result
    let reloadedPreview = try await decorator.asyncGetPreviewImage()
    XCTAssertNotNil(decorator.thumbnailImage)
    XCTAssertNotNil(reloadedPreview)
  }

  func testLiveResizePreservesHeightOnWidthOnlyDragAndNeverSnapsBackAfterVerticalDrag() {
    let savedWindowSize = Defaults[.windowSize]
    let savedPopupHeight = AppState.shared.popup.height
    let savedHeaderHeight = AppState.shared.popup.headerHeight
    defer {
      Defaults[.windowSize] = savedWindowSize
      AppState.shared.popup.height = savedPopupHeight
      AppState.shared.popup.headerHeight = savedHeaderHeight
    }

    // Seed a tall list (total content height 2400pt) while windowSize starts at 450x244
    Defaults[.windowSize] = NSSize(width: 450, height: 244)
    AppState.shared.popup.headerHeight = 110
    AppState.shared.popup.height = 2_400

    let panel = FloatingPanel(
      contentRect: NSRect(x: 100, y: 300, width: 450, height: 244),
      identifier: "test.panel.resize.stability",
      onClose: {}
    ) {
      EmptyView()
    }
    panel.isPresented = true
    AppState.shared.preview.updateWidthsDuringDrag(contentWidth: 450, slideoutWidth: 400)

    // 1. User drags bottom edge taller from 244 -> 620.
    //    Simulate a stale verticallyResize(to: 244) arriving while dragging.
    panel.windowWillStartLiveResize(Notification(name: NSWindow.willStartLiveResizeNotification, object: panel))
    panel.setFrame(NSRect(x: 100, y: 100, width: 450, height: 620), display: false)
    panel.verticallyResize(to: 244, animated: true)
    panel.windowDidEndLiveResize(Notification(name: NSWindow.didEndLiveResizeNotification, object: panel))

    XCTAssertEqual(Defaults[.windowSize].height, 620, accuracy: 1.0)
    XCTAssertEqual(panel.frame.height, 620, accuracy: 1.0, "Releasing a vertical drag must not snap back to stale height")

    // 2. Now list shrinks temporarily to 300pt (e.g. search) and user drags width ONLY (450 -> 520).
    //    Saved max height (620) must NOT be clobbered down to 300!
    panel.setFrame(NSRect(x: 100, y: 300, width: 450, height: 300), display: false)
    AppState.shared.popup.height = 300
    panel.windowWillStartLiveResize(Notification(name: NSWindow.willStartLiveResizeNotification, object: panel))
    AppState.shared.preview.updateWidthsDuringDrag(contentWidth: 520, slideoutWidth: 400)
    panel.setFrame(NSRect(x: 100, y: 300, width: 520, height: 300), display: false)
    panel.windowDidEndLiveResize(Notification(name: NSWindow.didEndLiveResizeNotification, object: panel))

    XCTAssertEqual(Defaults[.windowSize].width, 520, accuracy: 1.0)
    XCTAssertEqual(Defaults[.windowSize].height, 620, accuracy: 1.0, "Width-only resize must not overwrite max window height")

    // 3. LazyVStack estimation jitter above max height must produce identical clamped preferredHeight
    let clampedA = AppState.shared.popup.preferredHeight(for: 2_400)
    let clampedB = AppState.shared.popup.preferredHeight(for: 2_580)
    let clampedC = AppState.shared.popup.preferredHeight(for: 2_210)
    XCTAssertEqual(clampedA, 620, accuracy: 0.5)
    XCTAssertEqual(clampedB, 620, accuracy: 0.5)
    XCTAssertEqual(clampedC, 620, accuracy: 0.5)
  }

  func testOpenSourceLicenseAndThirdPartyNoticesBundled() throws {
    let licenseURL = try XCTUnwrap(Bundle.main.url(forResource: "LICENSE", withExtension: nil))
    let licenseText = try String(contentsOf: licenseURL, encoding: .utf8)
    XCTAssertTrue(licenseText.contains("The MIT License"))
    XCTAssertTrue(licenseText.contains("Alex Rodionov"))

    let noticesURL = try XCTUnwrap(
      Bundle.main.url(forResource: "THIRD_PARTY_LICENSES", withExtension: "txt")
    )
    let noticesText = try String(contentsOf: noticesURL, encoding: .utf8)
    let requiredEntries = [
      "Maccy",
      "Defaults",
      "fuse-swift",
      "KeyboardShortcuts",
      "LaunchAtLogin-Modern",
      "Sauce",
      "Settings",
      "SwiftHEXColors",
      "swift-log",
      "Apache License",
      "The SwiftLog Project"
    ]
    for entry in requiredEntries {
      XCTAssertTrue(noticesText.contains(entry), "THIRD_PARTY_LICENSES.txt missing \(entry)")
    }

    let credits = About.creditsAttributedString().string
    XCTAssertTrue(credits.contains("Maccy"))
    XCTAssertTrue(credits.contains("The SwiftLog Project"))
  }

  func testAppLanguageResolutionPersistenceAndRelaunchSafety() throws {
    // 1. Resolution handles nil, system variants, and non-listed locales.
    XCTAssertEqual(AppLanguage.resolve(from: nil), .system)
    XCTAssertEqual(AppLanguage.resolve(from: []), .system)
    XCTAssertEqual(AppLanguage.resolve(from: ["zh-Hans"]), .simplifiedChinese)
    XCTAssertEqual(AppLanguage.resolve(from: ["zh-Hans-CN", "en-CN"]), .simplifiedChinese)
    XCTAssertEqual(AppLanguage.resolve(from: ["zh_CN"]), .simplifiedChinese)
    XCTAssertEqual(AppLanguage.resolve(from: ["en"]), .english)
    XCTAssertEqual(AppLanguage.resolve(from: ["en-US", "zh-Hans-CN"]), .english)
    XCTAssertEqual(AppLanguage.resolve(from: ["ja"]), .system)
    XCTAssertEqual(AppLanguage.resolve(from: ["zh-Hant"]), .system)

    // 2. Persistence uses app-specific domain only (never leaks NSGlobalDomain as override).
    let suiteName = "local.personal.clipglass.tests.language.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    XCTAssertEqual(
      AppLanguage.current(userDefaults: defaults, domainName: suiteName),
      .system,
      "Unset per-app AppleLanguages must resolve to .system instead of falling through to NSGlobalDomain"
    )

    AppLanguage.english.apply(to: defaults)
    XCTAssertEqual(
      defaults.persistentDomain(forName: suiteName)?[AppLanguage.appleLanguagesKey] as? [String],
      ["en"]
    )
    XCTAssertEqual(AppLanguage.current(userDefaults: defaults, domainName: suiteName), .english)

    AppLanguage.simplifiedChinese.apply(to: defaults)
    XCTAssertEqual(
      defaults.persistentDomain(forName: suiteName)?[AppLanguage.appleLanguagesKey] as? [String],
      ["zh-Hans"]
    )
    XCTAssertEqual(AppLanguage.current(userDefaults: defaults, domainName: suiteName), .simplifiedChinese)

    AppLanguage.system.apply(to: defaults)
    XCTAssertNil(defaults.persistentDomain(forName: suiteName)?[AppLanguage.appleLanguagesKey])
    XCTAssertEqual(AppLanguage.current(userDefaults: defaults, domainName: suiteName), .system)

    // 3. Endonyms remain fixed regardless of current locale.
    XCTAssertEqual(AppLanguage.simplifiedChinese.displayName, "简体中文")
    XCTAssertEqual(AppLanguage.english.displayName, "English")

    // 4. Relaunch for language change must not trigger clearOnQuit data loss.
    XCTAssertFalse(AppLanguage.shouldClearHistoryOnTerminate(clearOnQuit: true, isRelaunching: true))
    XCTAssertTrue(AppLanguage.shouldClearHistoryOnTerminate(clearOnQuit: true, isRelaunching: false))
    XCTAssertFalse(AppLanguage.shouldClearHistoryOnTerminate(clearOnQuit: false, isRelaunching: false))

    // 5. English & Simplified Chinese GeneralSettings tables both contain all language keys.
    let requiredKeys = [
      "Language",
      "LanguageSystem",
      "LanguageTooltip",
      "LanguageRestartNotice",
      "LanguageRestartButton",
      "LanguageRestartFailed"
    ]
    for lproj in ["en", "zh-Hans"] {
      let lprojURL = try XCTUnwrap(Bundle.main.url(forResource: lproj, withExtension: "lproj"))
      let lprojBundle = try XCTUnwrap(Bundle(url: lprojURL))
      for key in requiredKeys {
        let sentinel = "__MISSING__"
        let localized = lprojBundle.localizedString(forKey: key, value: sentinel, table: "GeneralSettings")
        XCTAssertNotEqual(localized, sentinel, "Missing \(key) in \(lproj).lproj/GeneralSettings.strings")
        XCTAssertFalse(localized.isEmpty)
      }
    }
  }

  @MainActor
  func testVerticalResizeSkipsHiddenPanelAndDampsOscillation() {
    let panel = FloatingPanel(
      contentRect: NSRect(x: 100, y: 300, width: 450, height: 498),
      identifier: "test.panel.hidden.and.damping",
      onClose: {}
    ) {
      EmptyView()
    }

    // 1. Off-screen panel must ignore vertical resize requests to prevent launch-time layout loops.
    XCTAssertFalse(panel.isPresented)
    panel.verticallyResize(to: 415, animated: false, isAutomatic: true)
    XCTAssertEqual(panel.frame.height, 498, accuracy: 0.5)

    // 2. Once presented, a single shrink + expand round-trip (like switching to an
    //    empty category and back) is allowed, while repeated rapid ping-pong is damped.
    panel.isPresented = true
    panel.verticallyResize(to: 415, animated: false, isAutomatic: true)
    XCTAssertEqual(panel.frame.height, 415, accuracy: 0.5)

    panel.verticallyResize(to: 430, animated: false, isAutomatic: true)
    XCTAssertEqual(
      panel.frame.height,
      430,
      accuracy: 0.5,
      "Single round-trip expansion after shrinking must not be blocked"
    )

    panel.verticallyResize(to: 415, animated: false, isAutomatic: true)
    XCTAssertEqual(
      panel.frame.height,
      430,
      accuracy: 0.5,
      "Repeated rapid opposite-direction automatic resize must be damped to prevent layout oscillation"
    )

    // 3. Explicit user-driven resize (isAutomatic == false) resets damping and applies immediately.
    panel.verticallyResize(to: 460, animated: false, isAutomatic: false)
    XCTAssertEqual(panel.frame.height, 460, accuracy: 0.5)
  }

  @MainActor
  func testProgrammaticVerticalResizeAnimationNeverOverwritesSavedWindowSize() {
    let originalWindowSize = Defaults[.windowSize]
    defer { Defaults[.windowSize] = originalWindowSize }

    Defaults[.windowSize] = NSSize(width: 450, height: 600)

    let panel = FloatingPanel(
      contentRect: NSRect(x: 100, y: 100, width: 450, height: 600),
      identifier: "test.panel.category.switch.windowsize",
      onClose: {}
    ) {
      EmptyView()
    }
    panel.isPresented = true

    // Complete initial height sync so subsequent resize uses NSAnimationContext `animator().setFrame`.
    panel.verticallyResize(to: 590, animated: false)
    XCTAssertEqual(panel.frame.height, 590, accuracy: 1.0)

    // Simulate switching to an empty category ("Files" -> 244pt) with animation.
    // AppKit fires windowWillStartLiveResize/windowDidEndLiveResize for `animator().setFrame`,
    // which MUST NOT overwrite Defaults[.windowSize].height!
    panel.verticallyResize(to: 244, animated: true)

    let shrinkExpectation = expectation(description: "Animated shrink completes")
    DispatchQueue.main.asyncAfter(deadline: .now() + Motion.layoutResizeDuration + 0.15) {
      shrinkExpectation.fulfill()
    }
    wait(for: [shrinkExpectation], timeout: 2.0)

    XCTAssertEqual(panel.frame.height, 244, accuracy: 1.0)
    XCTAssertEqual(
      Defaults[.windowSize].height,
      600,
      accuracy: 1.0,
      "Programmatic shrink animation must never overwrite user's saved max window height"
    )

    // Switching back to "All" must expand back to full 600pt instead of staying clamped at 244pt.
    panel.verticallyResize(to: 600, animated: true)

    let expandExpectation = expectation(description: "Animated expand completes")
    DispatchQueue.main.asyncAfter(deadline: .now() + Motion.layoutResizeDuration + 0.15) {
      expandExpectation.fulfill()
    }
    wait(for: [expandExpectation], timeout: 2.0)

    XCTAssertEqual(panel.frame.height, 600, accuracy: 1.0)
    XCTAssertEqual(Defaults[.windowSize].height, 600, accuracy: 1.0)
  }

  @MainActor
  func testSlideoutAutoClosesOnPointerExitAndRespectsGuards() {
    let originalEditingID = AppState.shared.editingPreviewItemID
    let originalQuickActions = AppState.shared.isQuickActionsPresented
    defer {
      AppState.shared.editingPreviewItemID = originalEditingID
      AppState.shared.isQuickActionsPresented = originalQuickActions
    }

    let window = NSWindow(
      contentRect: NSRect(x: 200, y: 200, width: 800, height: 500),
      styleMask: [.borderless],
      backing: .buffered,
      defer: false
    )
    let controller = SlideoutController(onContentResize: { _ in }, onSlideoutResize: { _ in })
    controller.windowOverride = window
    controller.reduceMotionOverride = true
    controller.autoCloseDelayMilliseconds = 25
    controller.hasVisiblePopupMenuProvider = { false }
    controller.contentWidth = 400
    controller.slideoutWidth = 400
    controller.state = .open

    // 1. Moving into the preview area (still inside window.frame) must NOT close the slideout.
    controller.mouseLocationProvider = { NSPoint(x: 650, y: 350) }
    controller.handlePointerHoverChanged(isInsidePanel: false)
    let insideWait = expectation(description: "Pointer still inside panel")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { insideWait.fulfill() }
    wait(for: [insideWait], timeout: 1.0)
    XCTAssertTrue(controller.state.isOpen, "Moving pointer inside preview area must keep preview open")

    // 2. While inline-editing preview, pointer exit must NOT collapse the preview.
    AppState.shared.editingPreviewItemID = UUID()
    controller.mouseLocationProvider = { NSPoint(x: 20, y: 20) }
    controller.handlePointerHoverChanged(isInsidePanel: false)
    let editingWait = expectation(description: "Inline editing suppresses auto-close")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { editingWait.fulfill() }
    wait(for: [editingWait], timeout: 1.0)
    XCTAssertTrue(controller.state.isOpen, "Inline editing must prevent auto-collapse on mouse exit")
    AppState.shared.editingPreviewItemID = nil

    // 3. When pointer truly exits window with no active guard, preview collapses smoothly.
    controller.mouseLocationProvider = { NSPoint(x: 20, y: 20) }
    controller.handlePointerHoverChanged(isInsidePanel: false)
    let exitWait = expectation(description: "Pointer exit collapses preview")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { exitWait.fulfill() }
    wait(for: [exitWait], timeout: 1.0)
    XCTAssertEqual(controller.state, .closed, "Preview should collapse after pointer leaves window")
  }

  func testImageOCRRecognizesChineseAndEnglishText() throws {
    let size = NSSize(width: 640, height: 180)
    let rep = try XCTUnwrap(NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: Int(size.width),
      pixelsHigh: Int(size.height),
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    ))

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.white.setFill()
    NSRect(origin: .zero, size: size).fill()

    let attrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 44, weight: .semibold),
      .foregroundColor: NSColor.black
    ]
    NSAttributedString(string: "ClipGlass 剪贴板测试", attributes: attrs)
      .draw(at: NSPoint(x: 40, y: 65))
    NSGraphicsContext.restoreGraphicsState()

    let pngData = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
    let recognized = HistoryItem.recognizeText(from: pngData)
    XCTAssertTrue(
      recognized.contains("ClipGlass"),
      "Expected English text in OCR result, got: \(recognized)"
    )
    XCTAssertTrue(
      recognized.contains("剪贴板"),
      "Expected Simplified Chinese text in OCR result, got: \(recognized)"
    )
  }
}
