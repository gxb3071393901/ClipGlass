import SwiftUI
import Defaults

struct AdvancedSettingsPane: View {
  private var ignoreEventsCommand: String {
    return """
    defaults write \(AppBrand.bundleIdentifier) ignoreEvents -bool true
    # copy sensitive data
    defaults write \(AppBrand.bundleIdentifier) ignoreEvents -bool false
    """
  }

  private var ignoreNextEventCommand: String {
    return """
    defaults write \(AppBrand.bundleIdentifier) ignoreEvents -bool true
    defaults write \(AppBrand.bundleIdentifier) ignoreOnlyNextEvent -bool true
    """
  }

  var body: some View {
    VStack(alignment: .leading) {
      Defaults.Toggle(key: .ignoreEvents) {
        Text("TurnOff", tableName: "AdvancedSettings")
      }
      Text("TurnOffDescription", tableName: "AdvancedSettings")
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .controlSize(.small)
      Text(verbatim: ignoreEventsCommand)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .font(.system(size: 11, design: .monospaced))
        .controlSize(.small)
        .padding(.vertical, 2)
      Text("TurnOffViaMenuIconDescription", tableName: "AdvancedSettings")
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .controlSize(.small)
      Text(verbatim: ignoreNextEventCommand)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .font(.system(size: 11, design: .monospaced))
        .controlSize(.small)
        .padding(.vertical, 2)

      Divider()

      Defaults.Toggle(key: .ignoreSensitiveContent) {
        Text(verbatim: NSLocalizedString(
          "IgnoreSensitiveContent",
          tableName: "AdvancedSettings",
          bundle: .main,
          value: "Skip tokens and private keys",
          comment: "Toggle to skip sensitive tokens and private keys"
        ))
      }
      Text(verbatim: NSLocalizedString(
        "IgnoreSensitiveContentDescription",
        tableName: "AdvancedSettings",
        bundle: .main,
        value: "Automatically skips private keys, Bearer tokens, JWTs, and common API keys (sk- / ghp_ / AKIA) when copying.",
        comment: "Description for sensitive content guard"
      ))
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .controlSize(.small)

      Divider()

      Defaults.Toggle(key: .clearOnQuit) {
        Text("ClearHistoryOnQuit", tableName: "AdvancedSettings")
      }.help(Text("ClearHistoryOnQuitTooltip", tableName: "AdvancedSettings"))

      Defaults.Toggle(key: .clearSystemClipboard) {
        Text("ClearSystemClipboard", tableName: "AdvancedSettings")
      }.help(Text("ClearSystemClipboardTooltip", tableName: "AdvancedSettings"))
    }
    .frame(minWidth: 350, maxWidth: 450)
    .padding()
  }
}

#Preview {
  AdvancedSettingsPane()
    .environment(\.locale, .init(identifier: "en"))
}
