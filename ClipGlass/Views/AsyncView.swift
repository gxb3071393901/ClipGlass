import SwiftUI

enum AsyncViewState<T> {
  case loading(showSpinner: Bool)
  case failed
  case loaded(T)

  var phaseKey: Int {
    switch self {
    case .loading(let showSpinner): showSpinner ? 1 : 0
    case .failed: 2
    case .loaded: 3
    }
  }
}

struct AsyncView<Value, Content: View, Placeholder: View, Failure: View>: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  let id: AnyHashable?
  let initialValue: (() -> Value?)?
  let operation: () async throws -> Value
  @ViewBuilder var content: (Value) -> Content
  @ViewBuilder var placeholder: (Bool) -> Placeholder
  @ViewBuilder var failure: () -> Failure

  @State private var viewState: AsyncViewState<Value>

  init(
    id: AnyHashable? = nil,
    initialValue: (() -> Value?)? = nil,
    operation: @escaping () async throws -> Value,
    @ViewBuilder content: @escaping (Value) -> Content,
    @ViewBuilder placeholder: @escaping (Bool) -> Placeholder,
    @ViewBuilder failure: @escaping () -> Failure
  ) {
    self.id = id
    self.initialValue = initialValue
    self.operation = operation
    self.content = content
    self.placeholder = placeholder
    self.failure = failure
    if let cached = initialValue?() {
      self._viewState = State(initialValue: .loaded(cached))
    } else {
      self._viewState = State(initialValue: .loading(showSpinner: false))
    }
  }

  var body: some View {
    Group {
      switch viewState {
      case .loading(let showSpinner):
        placeholder(showSpinner)
          .transition(.opacity)
      case .failed:
        failure()
          .transition(.opacity)
      case .loaded(let value):
        content(value)
          .transition(.opacity)
      }
    }
    .animation(Motion.microFade(reduceMotion: reduceMotion), value: viewState.phaseKey)
    .id(id)
    .task(id: id) {
      if let cached = initialValue?() {
        viewState = .loaded(cached)
        return
      }

      viewState = .loading(showSpinner: false)
      let spinnerTask = Task {
        try? await Task.sleep(for: .milliseconds(Motion.imagePlaceholderDelayMilliseconds))
        guard !Task.isCancelled else { return }
        if case .loading = viewState {
          viewState = .loading(showSpinner: true)
        }
      }
      defer { spinnerTask.cancel() }

      do {
        let result = try await operation()
        try Task.checkCancellation()
        spinnerTask.cancel()
        viewState = .loaded(result)
      } catch is CancellationError {
      } catch {
        spinnerTask.cancel()
        viewState = .failed
      }
    }
  }
}

extension AsyncView where Failure == Placeholder {
  init(
    id: AnyHashable? = nil,
    initialValue: (() -> Value?)? = nil,
    operation: @escaping () async throws -> Value,
    @ViewBuilder content: @escaping (Value) -> Content,
    @ViewBuilder placeholder: @escaping () -> Placeholder
  ) {
    self.init(
      id: id,
      initialValue: initialValue,
      operation: operation,
      content: content,
      placeholder: { _ in placeholder() },
      failure: placeholder
    )
  }
}
