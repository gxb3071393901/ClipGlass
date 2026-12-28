import AppIntents
import Defaults

struct Clear: AppIntent {
  static var title: LocalizedStringResource = "Clear Clipboard History"
  static var description = IntentDescription("Clears all clipboard history except for pinned items.")

  static var parameterSummary: some ParameterSummary {
    Summary("Clear Clipboard History")
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    if !Defaults[.suppressClearUnpinnedAlert] && !Defaults[.suppressClearAlert] {
      try await requestConfirmation()
    }

    AppState.shared.history.clear()
    return .result()
  }
}
