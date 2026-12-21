import SwiftData
import SwiftUI
import KeystoneKit

/// Shopping (S-087): one list for the whole household, from milk to a new sofa. Return in the row above it adds an item and keeps
/// the cursor there; a tick means bought.
struct ShoppingPage: View {
    @Environment(AppModel.self) private var model
    @Query private var items: [ShoppingItem]
    @FocusState private var fieldFocused: Bool

    var body: some View {
        let all = AppModel.ordered(items), open = all.filter { !$0.isBought }, bought = all.filter(\.isBought)
        let total = open.reduce(Decimal(0)) { $0 + ($1.price ?? 0) }
        VStack(alignment: .leading, spacing: 0) {
            quickAdd
                .padding(Space.margin)
                .gridArea("shopping")
            Divider()
            if all.isEmpty {
                ContentUnavailableView {
                    Label("Nothing to Buy", systemImage: "cart")
                } description: {
                    Text("Type what you need above and press Return: milk, a new sofa, a baby stroller. Everyone in the household sees the same list, also on their phone.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(ShoppingGroup.allCases, id: \.self) { group in
                        let rows = open.filter { $0.group == group }
                        if !rows.isEmpty {
                            Section { ForEach(rows) { ShoppingRow(item: $0) } } header: { Label(group.title, systemImage: group.symbol) }
                        }
                    }
                    if !bought.isEmpty {
                        Section {
                            ForEach(bought) { ShoppingRow(item: $0) }
                        } header: {
                            HStack {
                                Label("Bought", systemImage: "checkmark.circle")
                                Spacer()
                                Button("Remove All") { model.removeBoughtItems() }
                                    .buttonStyle(.link)
                                    .help("Take everything bought off the list")
                            }
                        }
                    }
                }
                .listStyle(.inset)
                .alternatingRowBackgrounds(.disabled)
            }
        }
        .navigationTitle("Shopping")
        .navigationSubtitle(total > 0 ? Text("\(open.count) to buy · about \(Money.text(total)) where a price is set") : Text("\(open.count) to buy"))
        .toolbar {
            ToolbarItem {
                Button("New Shopping Item", systemImage: "plus") { model.newShoppingItem() }
                    .help("Type a new item in the row above the list")
            }
        }
        .task(id: model.wantsShoppingFocus) {
            guard model.wantsShoppingFocus else { return }
            // While the page is still appearing, the field may not take the cursor yet.
            for _ in 0..<10 where !fieldFocused {
                fieldFocused = true
                try? await Task.sleep(for: .milliseconds(150))
            }
            model.wantsShoppingFocus = false
        }
    }

    private var quickAdd: some View {
        @Bindable var model = model
        return HStack(spacing: Space.sm) {
            TextField("New Shopping Item", text: $model.shoppingText, prompt: Text("Add an item, like 2 l milk or New sofa"))
                .textFieldStyle(.roundedBorder)
                .focused($fieldFocused)
                .onSubmit { model.addShoppingItem() }
            Picker("Group", selection: $model.shoppingGroup) {
                Text("Group by Name").tag(ShoppingGroup?.none)
                Divider()
                ForEach(ShoppingGroup.allCases, id: \.self) { Text($0.title).tag(ShoppingGroup?.some($0)) }
            }
            .labelsHidden()
            .fixedSize()
            .help("Where the item goes. Group by Name lets Keystone choose.")
            Button("Add Item", systemImage: "plus") { model.addShoppingItem() }
                .disabled(model.shoppingText.trimmingCharacters(in: .whitespaces).isEmpty)
                .help("Add the item (Return)")
        }
        .gridProbe("quick-add", area: "shopping")
    }
}

private struct ShoppingRow: View {
    @Environment(AppModel.self) private var model
    let item: ShoppingItem

    var body: some View {
        @Bindable var model = model
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Toggle("Bought", isOn: Binding { item.isBought } set: { _ in model.toggle(item) })
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help(item.isBought ? "Put back on the list" : "Mark as bought")
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(item.name)
                    .strikethrough(item.isBought)
                    .foregroundStyle(item.isBought ? .secondary : .primary)
                if !item.notes.isEmpty {
                    Text(item.notes).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            if !item.addedBy.isEmpty { Chip(text: item.addedBy).help("Added by \(item.addedBy)") }
            Group {
                if let day = item.boughtOn { Text("Bought \(Formats.date(day))") } else if let price = item.price { Text("about \(Money.exact(price))") }
            }
            .font(.callout).foregroundStyle(.secondary).monospacedDigit()
            .frame(minWidth: Layout.deadlineColumnWidth, alignment: .trailing)
        }
        .padding(.vertical, Space.xs)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .contentShape(.rect)
        .onTapGesture(count: 2) { model.shoppingEditing = item.persistentModelID }
        .contextMenu {
            Button("Edit") { model.shoppingEditing = item.persistentModelID }
            Button(item.isBought ? "Put Back on the List" : "Mark as Bought") { model.toggle(item) }
            Divider()
            Button("Delete", role: .destructive) { model.delete(item) }
        }
        .listRowBackground(model.highlighted == item.persistentModelID ? Palette.accent.opacity(0.12) : nil)
        .popover(isPresented: Binding { model.shoppingEditing == item.persistentModelID } set: { if !$0 { model.shoppingEditing = nil } }) {
            ShoppingForm(item: item)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.shoppingEditing = item.persistentModelID }
    }
}

/// An item's name, group, price and note, beside its row.
struct ShoppingForm: View {
    @Environment(AppModel.self) private var model
    let item: ShoppingItem
    @State private var draft: ShoppingDraft

    init(item: ShoppingItem) {
        self.item = item
        _draft = State(initialValue: ShoppingDraft(item))
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: Space.md) {
            Form {
                TextField("Name", text: $draft.name)
                Picker("Group", selection: $draft.group) {
                    ForEach(ShoppingGroup.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                TextField("Price", text: $draft.priceText, prompt: Text("CHF, about"))
                if let error = draft.priceError { Text(error).font(.callout).foregroundStyle(Tone.negative) }
                TextField("Notes", text: $draft.notes, prompt: Text("Brand, size, where"), axis: .vertical)
                    .lineLimit(1...4)
            }
            HStack {
                Button("Cancel", role: .cancel) { model.shoppingEditing = nil }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    model.save(draft, to: item)
                    model.shoppingEditing = nil
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.isValid)
            }
        }
        .padding(Space.lg)
        .frame(width: Layout.popoverWidth)
        .noInitialFocus()
    }
}
