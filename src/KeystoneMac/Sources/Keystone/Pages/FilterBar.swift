import SwiftUI
import KeystoneKit

/// Search, Member, Account, Category and How Often for the entries table, with Clear Filters.
struct FilterBar: View {
    @Binding var filter: EntryFilter
    let rows: [EntryRow]
    let showsMember: Bool
    var showsAccount = true

    var body: some View {
        HStack(spacing: Space.sm) {
            TextField("Search", text: $filter.text)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: Layout.filterSearchWidth)
            if showsMember {
                menu("Member", "Any Member", values: unique(\.member), selection: $filter.member)
            }
            if showsAccount {
                menu("Account", "Any Account", values: unique(\.account), selection: $filter.account)
            }
            if showsMember {
                menu("Category", "Any Category", values: unique(\.category), selection: $filter.category,
                     title: Categories.display)
            }
            Picker("How Often", selection: $filter.recurrence) {
                Text("How Often").tag(Recurrence?.none)
                Divider()
                ForEach(Recurrence.allCases, id: \.self) { Text($0.title).tag(Recurrence?.some($0)) }
            }
            .labelsHidden()
            .fixedSize()
            if filter.isActive {
                Button("Clear Filters") { filter = EntryFilter() }
                    .buttonStyle(.link)
            }
            Spacer(minLength: 0)
        }
        .controlSize(.regular)
    }

    private func unique(_ path: KeyPath<EntryRow, String>) -> [String] {
        Array(Set(rows.map { $0[keyPath: path] }).filter { !$0.isEmpty }).sorted()
    }

    private func menu(_ label: LocalizedStringKey, _ any: LocalizedStringKey, values: [String],
                      selection: Binding<String?>, title: @escaping (String) -> String = { $0 }) -> some View {
        Picker(label, selection: selection) {
            Text(any).tag(String?.none)
            Divider()
            ForEach(values, id: \.self) { Text(title($0)).tag(String?.some($0)) }
        }
        .labelsHidden()
        .fixedSize()
        .accessibilityLabel(Text(label))
    }
}
