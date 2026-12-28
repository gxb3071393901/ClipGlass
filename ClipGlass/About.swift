import Cocoa

final class About {
  static func creditsAttributedString(bundle: Bundle = .main) -> NSAttributedString {
    let bodyFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
    let monoFont = NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize - 1, weight: .regular)
    let result = NSMutableAttributedString()

    let summaryParagraph = NSMutableParagraphStyle()
    summaryParagraph.alignment = .center
    summaryParagraph.paragraphSpacing = 6

    result.append(NSAttributedString(
      string: "Derived from Maccy (MIT License).\nIncludes open-source components under MIT and Apache 2.0 licenses.\n\n",
      attributes: [
        .font: bodyFont,
        .foregroundColor: NSColor.secondaryLabelColor,
        .paragraphStyle: summaryParagraph
      ]
    ))

    if let noticesURL = bundle.url(forResource: "THIRD_PARTY_LICENSES", withExtension: "txt"),
       let noticesText = try? String(contentsOf: noticesURL, encoding: .utf8) {
      let noticeParagraph = NSMutableParagraphStyle()
      noticeParagraph.alignment = .left
      noticeParagraph.lineBreakMode = .byWordWrapping

      result.append(NSAttributedString(
        string: noticesText,
        attributes: [
          .font: monoFont,
          .foregroundColor: NSColor.secondaryLabelColor,
          .paragraphStyle: noticeParagraph
        ]
      ))
    }

    return result
  }

  func openAbout() {
    NSApp.activate(ignoringOtherApps: true)
    NSApp.orderFrontStandardAboutPanel(options: [
      .applicationName: AppBrand.displayName,
      .credits: Self.creditsAttributedString()
    ])
  }
}
