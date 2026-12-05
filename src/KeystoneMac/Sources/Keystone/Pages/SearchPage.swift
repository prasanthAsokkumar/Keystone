import SwiftUI
import KeystoneKit

/// Search everything (S-046): while the toolbar's field has text, the page gives way to these results, best first.
/// No animation: speed wins.
struct SearchPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let _ = model.dataVersion
        let results = model.searchResults()
        Group {
            if results.isEmpty {
                ContentUnavailableView {
                    Label("No Results for “\(model.searchText)”", systemImage: "magnifyingglass")
                } description: {
                    Text("Check the spelling, or try fewer words.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(results.enumerated()), id: \.offset) { index, result in
                            if index > 0 { Divider() }
                            SearchRow(result: result, isFirst: index == 0)
                        }
                    }
                    .padding(.horizontal, Space.margin - Space.sm)
                    .padding(.vertical, Space.md)
                }
            }
        }
        .navigationTitle("Search")
        .navigationSubtitle(results.isEmpty ? Text("")
            : Text(Formats.inflected(AttributedString(localized: "^[\(results.count) result](inflect: true)"))))
    }
}

private struct SearchRow: View {
    @Environment(AppModel.self) private var model
    let result: SearchItem<AttentionTarget>
    let isFirst: Bool

    var body: some View {
        Button { model.open(result) } label: {
            HStack(spacing: Space.md) {
                Image(systemName: result.kind.symbol)
                    .foregroundStyle(.secondary)
                    .frame(width: Layout.rowIconWidth)
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(result.title.isEmpty ? String(localized: "Untitled") : result.title)
                        .font(.headline).lineLimit(1)
                    if !result.detail.isEmpty {
                        Text(result.detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: Space.sm)
                if isFirst {
                    Text("Return to open").font(.caption).foregroundStyle(.tertiary)
                }
                Chip(text: result.kind.title)
            }
            .padding(.vertical, Space.sm)
            .padding(.horizontal, Space.sm)
            .contentShape(Rectangle())
            .hoverFill()
        }
        .buttonStyle(.plain)
        .help("Open \(result.kind.title.lowercased()) “\(result.title)”")
    }
}
