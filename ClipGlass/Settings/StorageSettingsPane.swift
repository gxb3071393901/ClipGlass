import AppKit
import SwiftUI
import Defaults
import Settings
import UniformTypeIdentifiers

struct StorageSettingsPane: View {
  private enum PendingStorageChange {
    case size(Int, deleting: Int)
    case retention(HistoryRetention, deleting: Int)

    var deletingCount: Int {
      switch self {
      case .size(_, let count), .retention(_, let count): count
      }
    }
  }

  @Observable
  class ViewModel {
    var saveFiles = false {
      didSet {
        Defaults.withoutPropagation {
          if saveFiles {
            Defaults[.enabledPasteboardTypes].formUnion(StorageType.files.types)
          } else {
            Defaults[.enabledPasteboardTypes].subtract(StorageType.files.types)
          }
        }
      }
    }

    var saveImages = false {
      didSet {
        Defaults.withoutPropagation {
          if saveImages {
            Defaults[.enabledPasteboardTypes].formUnion(StorageType.images.types)
          } else {
            Defaults[.enabledPasteboardTypes].subtract(StorageType.images.types)
          }
        }
      }
    }

    var saveText = false {
      didSet {
        Defaults.withoutPropagation {
          if saveText {
            Defaults[.enabledPasteboardTypes].formUnion(StorageType.text.types)
          } else {
            Defaults[.enabledPasteboardTypes].subtract(StorageType.text.types)
          }
        }
      }
    }

    private var observer: Defaults.Observation?

    init() {
      observer = Defaults.observe(.enabledPasteboardTypes) { change in
        self.saveFiles = change.newValue.isSuperset(of: StorageType.files.types)
        self.saveImages = change.newValue.isSuperset(of: StorageType.images.types)
        self.saveText = change.newValue.isSuperset(of: StorageType.text.types)
      }
    }

    deinit {
      observer?.invalidate()
    }
  }

  @Default(.size) private var size
  @Default(.historyRetention) private var historyRetention
  @Default(.sortBy) private var sortBy
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var viewModel = ViewModel()
  @State private var storageSize = Storage.shared.size
  @State private var pendingStorageChange: PendingStorageChange?
  @State private var backupStatusMessage: String?
  @State private var backupStatusIsError = false

  private let sizeFormatter: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.minimum = 1
    formatter.maximum = 999
    return formatter
  }()

  private var sizeBinding: Binding<Int> {
    Binding(get: { size }, set: requestSizeChange)
  }

  private var retentionBinding: Binding<HistoryRetention> {
    Binding(get: { historyRetention }, set: requestRetentionChange)
  }

  private var storageChangeConfirmationPresented: Binding<Bool> {
    Binding(
      get: { pendingStorageChange != nil },
      set: { if !$0 { pendingStorageChange = nil } }
    )
  }

  var body: some View {
    Settings.Container(contentWidth: 450) {
      Settings.Section(
        bottomDivider: true,
        label: { Text("Save", tableName: "StorageSettings") }
      ) {
        Toggle(
          isOn: $viewModel.saveFiles,
          label: { Text("Files", tableName: "StorageSettings") }
        )
        Toggle(
          isOn: $viewModel.saveImages,
          label: { Text("Images", tableName: "StorageSettings") }
        )
        Toggle(
          isOn: $viewModel.saveText,
          label: { Text("Text", tableName: "StorageSettings") }
        )
        Text("SaveDescription", tableName: "StorageSettings")
          .controlSize(.small)
          .foregroundStyle(.gray)
      }

      Settings.Section(label: { Text("Size", tableName: "StorageSettings") }) {
        HStack {
          TextField("", value: sizeBinding, formatter: sizeFormatter)
            .frame(width: 80)
            .help(Text("SizeTooltip", tableName: "StorageSettings"))
          Stepper("", value: sizeBinding, in: 1...999)
            .labelsHidden()
          Text(storageSize)
            .monospacedDigit()
            .contentTransition(.numericText())
            .controlSize(.small)
            .foregroundStyle(.gray)
            .animation(Motion.snappy(reduceMotion: reduceMotion), value: storageSize)
            .help(Text("CurrentSizeTooltip", tableName: "StorageSettings"))
            .onAppear {
              storageSize = Storage.shared.size
            }
        }
      }

      Settings.Section(label: {
        Text(verbatim: NSLocalizedString(
          "Retention",
          tableName: "StorageSettings",
          bundle: .main,
          value: "Keep for:",
          comment: "Clipboard history retention setting"
        ))
      }) {
        Picker("", selection: retentionBinding) {
          ForEach(HistoryRetention.allCases) { retention in
            Text(verbatim: retention.description)
          }
        }
        .labelsHidden()
        .frame(width: 160, alignment: .leading)
        .help(Text(verbatim: NSLocalizedString(
          "RetentionTooltip",
          tableName: "StorageSettings",
          bundle: .main,
          value: "Automatically removes expired items. Pinned items are always kept.",
          comment: "Clipboard history retention help"
        )))
      }

      Settings.Section(
        bottomDivider: true,
        label: { Text("SortBy", tableName: "StorageSettings") }
      ) {
        Picker("", selection: $sortBy) {
          ForEach(Sorter.By.allCases) { mode in
            Text(mode.description)
          }
        }
        .labelsHidden()
        .frame(width: 160, alignment: .leading)
        .help(Text("SortByTooltip", tableName: "StorageSettings"))
      }

      Settings.Section(label: {
        Text(verbatim: NSLocalizedString(
          "Backup",
          tableName: "StorageSettings",
          bundle: .main,
          value: "Local backup:",
          comment: "Local JSON backup section label"
        ))
      }) {
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 8) {
            Button {
              exportHistoryBackup()
            } label: {
              Text(verbatim: NSLocalizedString(
                "BackupExport",
                tableName: "StorageSettings",
                bundle: .main,
                value: "Export JSON…",
                comment: "Export local JSON backup button"
              ))
            }
            .disabled(History.shared.all.isEmpty)

            Button {
              importHistoryBackup()
            } label: {
              Text(verbatim: NSLocalizedString(
                "BackupImport",
                tableName: "StorageSettings",
                bundle: .main,
                value: "Import JSON…",
                comment: "Import local JSON backup button"
              ))
            }
          }

          if let backupStatusMessage {
            Text(verbatim: backupStatusMessage)
              .controlSize(.small)
              .foregroundStyle(backupStatusIsError ? Color.red : Color.secondary)
          } else {
            Text(verbatim: NSLocalizedString(
              "BackupDescription",
              tableName: "StorageSettings",
              bundle: .main,
              value: "Export or restore history as a local JSON file. Data never leaves this Mac.",
              comment: "Local backup privacy explanation"
            ))
            .controlSize(.small)
            .foregroundStyle(.gray)
          }
        }
      }
    }
    .alert(
      Text(verbatim: NSLocalizedString(
        "StorageDeletionTitle",
        tableName: "StorageSettings",
        bundle: .main,
        value: "Delete clipboard history?",
        comment: "Storage setting destructive change title"
      )),
      isPresented: storageChangeConfirmationPresented
    ) {
      Button(
        NSLocalizedString(
          "StorageDeletionConfirm",
          tableName: "StorageSettings",
          bundle: .main,
          value: "Delete and apply",
          comment: "Storage setting destructive change confirmation"
        ),
        role: .destructive,
        action: applyPendingStorageChange
      )
      Button(
        NSLocalizedString(
          "StorageDeletionCancel",
          tableName: "StorageSettings",
          bundle: .main,
          value: "Cancel",
          comment: "Storage setting destructive change cancellation"
        ),
        role: .cancel
      ) {
        pendingStorageChange = nil
      }
    } message: {
      Text(verbatim: storageDeletionMessage)
    }
    .task(id: size) {
      try? await Task.sleep(for: .milliseconds(250))
      storageSize = Storage.shared.size
    }
    .task(id: historyRetention) {
      try? await Task.sleep(for: .milliseconds(250))
      storageSize = Storage.shared.size
    }
  }

  private var storageDeletionMessage: String {
    let format = NSLocalizedString(
      "StorageDeletionMessage",
      tableName: "StorageSettings",
      bundle: .main,
      value: "This change will immediately delete %d unpinned item(s). This cannot be undone.",
      comment: "Storage setting destructive change message"
    )
    return String(format: format, pendingStorageChange?.deletingCount ?? 0)
  }

  private func requestSizeChange(_ newValue: Int) {
    let clampedValue = min(max(newValue, 1), 999)
    let count = max(History.shared.all.filter(\.isUnpinned).count - clampedValue, 0)
    if clampedValue < size, count > 0 {
      pendingStorageChange = .size(clampedValue, deleting: count)
    } else {
      size = clampedValue
    }
  }

  private func requestRetentionChange(_ newValue: HistoryRetention) {
    guard let interval = newValue.interval else {
      historyRetention = newValue
      return
    }

    let cutoff = Date.now.addingTimeInterval(-interval)
    let count = History.shared.all.filter {
      $0.isUnpinned && $0.item.lastCopiedAt < cutoff
    }.count
    if count > 0 {
      pendingStorageChange = .retention(newValue, deleting: count)
    } else {
      historyRetention = newValue
    }
  }

  private func applyPendingStorageChange() {
    guard let pendingStorageChange else { return }
    switch pendingStorageChange {
    case .size(let newValue, _):
      size = newValue
    case .retention(let newValue, _):
      historyRetention = newValue
    }
    self.pendingStorageChange = nil
  }

  @MainActor
  private func exportHistoryBackup() {
    let savePanel = NSSavePanel()
    savePanel.allowedContentTypes = [.json]
    savePanel.canCreateDirectories = true
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyyMMdd"
    savePanel.nameFieldStringValue = "ClipGlass-Backup-\(formatter.string(from: .now)).json"

    guard savePanel.runModal() == .OK, let url = savePanel.url else { return }
    do {
      let items = History.shared.all
      let data = try HistoryBackup.exportData(from: items)
      try data.write(to: url, options: .atomic)
      let format = NSLocalizedString(
        "BackupExportSuccess",
        tableName: "StorageSettings",
        bundle: .main,
        value: "Exported %d items.",
        comment: "Backup export success status"
      )
      backupStatusIsError = false
      backupStatusMessage = String(format: format, items.count)
    } catch {
      backupStatusIsError = true
      backupStatusMessage = error.localizedDescription
    }
  }

  @MainActor
  private func importHistoryBackup() {
    let openPanel = NSOpenPanel()
    openPanel.allowedContentTypes = [.json]
    openPanel.allowsMultipleSelection = false
    openPanel.canChooseDirectories = false

    guard openPanel.runModal() == .OK, let url = openPanel.url else { return }
    do {
      let data = try Data(contentsOf: url)
      let result = try HistoryBackup.importData(data, into: History.shared)
      storageSize = Storage.shared.size
      let format = NSLocalizedString(
        "BackupImportSuccess",
        tableName: "StorageSettings",
        bundle: .main,
        value: "Imported %d items (%d skipped).",
        comment: "Backup import success status"
      )
      backupStatusIsError = false
      backupStatusMessage = String(format: format, result.importedCount, result.skippedDuplicates)
    } catch {
      backupStatusIsError = true
      backupStatusMessage = error.localizedDescription
    }
  }
}

#Preview {
  StorageSettingsPane()
    .environment(\.locale, .init(identifier: "en"))
}
