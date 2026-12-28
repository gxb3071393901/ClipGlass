import AppIntents

struct Delete: AppIntent {
  static var title: LocalizedStringResource = "Delete Item from Clipboard History"
  static var description = IntentDescription("Deletes an item from clipboard history.")

  @Parameter(title: "Number", default: 1)
  var number: Int

  static var parameterSummary: some ParameterSummary {
    Summary("Delete \(\.$number) Item from Clipboard History")
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    let items = AppState.shared.history.items
    let index = try ClipboardItemPosition.index(for: number, itemCount: items.count)

    AppState.shared.history.delete(items[index])

    return .result()
  }
}
