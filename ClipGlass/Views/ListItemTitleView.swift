import SwiftUI

struct ListItemTitleView<Title: View>: View {
  var attributedTitle: AttributedString?
  @ViewBuilder var title: () -> Title

  var body: some View {
    Group {
      if let attributedTitle {
        Text(attributedTitle)
      } else {
        title()
      }
    }
    .accessibilityIdentifier("copy-history-item")
    .lineLimit(1)
    .truncationMode(.middle)
    .foregroundStyle(.primary)
    .frame(maxWidth: .infinity, alignment: .leading)
    .layoutPriority(1)
  }
}
