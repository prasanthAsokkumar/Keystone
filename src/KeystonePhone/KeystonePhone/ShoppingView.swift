import SwiftUI
import KeystoneKit

/// The household's shopping list (S-087): everybody sees it whole, adds to it and ticks what is bought.
struct ShoppingView: View {
    @Environment(PhoneStore.self) private var store
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        let all = store.data.shopping ?? [], open = all.filter { $0.boughtOn == nil }, bought = all.filter { $0.boughtOn != nil }
        let canEdit = store.data.shopping != nil
        NavigationStack {
            List {
                if canEdit {
                    HStack {
                        TextField("New Item", text: $text, prompt: Text("Add an item, like 2 l milk"))
                            .focused($typing).submitLabel(.done).onSubmit(add)
                        Button("Add", systemImage: "plus.circle.fill", action: add)
                            .labelStyle(.iconOnly).font(.title2).buttonStyle(.borderless).disabled(name.isEmpty)
                    }
                }
                ForEach(ShoppingGroup.allCases, id: \.self) { group in
                    let rows = open.filter { (ShoppingGroup(rawValue: $0.group) ?? .other) == group }
                    if !rows.isEmpty { Section { ForEach(rows) { WishRow(wish: $0) } } header: { Label(group.title, systemImage: group.symbol) } }
                }
                if !bought.isEmpty { Section("Bought") { ForEach(bought) { WishRow(wish: $0) } } }
            }
            .overlay {
                if all.isEmpty {
                    ContentUnavailableView("Nothing to Buy", systemImage: "cart",
                                           description: canEdit ? Text("Everyone in the household sees what you add here.") : Text("For the shopping list, update Keystone on the Mac."))
                        .allowsHitTesting(false)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Shopping")
            .refreshable { await store.sync() }
            .phoneToolbar()
        }
    }

    private var name: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The keyboard stays for the next item; an empty line closes it.
    private func add() {
        guard !name.isEmpty else { return }
        withAnimation { store.add(PhoneChange(kind: .shopping, title: name)) }
        text = ""
        typing = true
    }
}

private struct WishRow: View {
    @Environment(PhoneStore.self) private var store
    let wish: PhoneSnapshot.Wish

    var body: some View {
        let isBought = wish.boughtOn != nil
        HStack(spacing: 12) {
            Button(isBought ? "Put Back on the List" : "Mark as Bought", systemImage: isBought ? "checkmark.circle.fill" : "circle") {
                withAnimation { store.add(PhoneChange(kind: .shoppingBought, day: isBought ? nil : .today, target: wish.id)) }
            }
            .labelStyle(.iconOnly).font(.title2).buttonStyle(.borderless)
            Button { store.adding = .shopping(wish) } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(wish.name).strikethrough(isBought).foregroundStyle(isBought ? .secondary : .primary)
                        let detail = [wish.notes, wish.addedBy].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                        if !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 8)
                    if let price = wish.price { Text(Money.exact(price)).monospacedDigit().foregroundStyle(.secondary) }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { store.add(PhoneChange(kind: .shoppingDeleted, target: wish.id)) } }
        }
    }
}

/// Add to Shopping List, or change an item: with a group, a price and a note, for the sofa more than for the milk.
struct ShoppingForm: View {
    @Environment(PhoneStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let editing: PhoneSnapshot.Wish?
    @State private var name: String
    @State private var group: ShoppingGroup?
    @State private var priceText: String
    @State private var notes: String
    @FocusState private var nameFocused: Bool

    init(editing: PhoneSnapshot.Wish?) {
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _group = State(initialValue: editing.map { ShoppingGroup(rawValue: $0.group) ?? .other })
        _priceText = State(initialValue: editing?.price.map { "\($0)" } ?? "")
        _notes = State(initialValue: editing?.notes ?? "")
    }

    private var title: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var price: Decimal? { Money.parse(priceText).flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What", text: $name, prompt: Text("What, like New sofa")).focused($nameFocused)
                    Picker("Group", selection: $group) {
                        Text("Group by Name").tag(ShoppingGroup?.none)
                        ForEach(ShoppingGroup.allCases, id: \.self) { Text($0.title).tag(ShoppingGroup?.some($0)) }
                    }
                }
                Section {
                    HStack {
                        Text("CHF").foregroundStyle(.secondary)
                        TextField("Price", text: $priceText, prompt: Text("About, if you know")).keyboardType(.decimalPad)
                    }
                    TextField("Notes", text: $notes, prompt: Text("Brand, size, where"), axis: .vertical).lineLimit(2...6)
                }
                if let editing {
                    Button("Delete Item", role: .destructive) { store.add(PhoneChange(kind: .shoppingDeleted, target: editing.id)); dismiss() }
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle(editing == nil ? "Shopping List" : "Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editing == nil ? "Add" : "Save", action: save)
                        .disabled(title.isEmpty || (price == nil && !priceText.trimmingCharacters(in: .whitespaces).isEmpty))
                }
            }
            .onAppear { if editing == nil { nameFocused = true } }
        }
    }

    private func save() {
        var change = PhoneChange(kind: editing == nil ? .shopping : .shoppingChanged, target: editing?.id, title: title, amount: price, category: group?.rawValue)
        change.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        store.add(change)
        if editing == nil { store.tab = .shopping }
        dismiss()
    }
}
