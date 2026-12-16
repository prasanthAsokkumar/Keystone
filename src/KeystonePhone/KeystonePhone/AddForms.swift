import SwiftUI
import KeystoneKit

/// Add Expense: the amount first, since that is what's on the receipt.
struct ExpenseForm: View {
    @Environment(PhoneStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""
    @State private var title = ""
    @State private var category = "Groceries"
    @State private var date = Date.now
    @State private var person: String?
    @FocusState private var amountFocused: Bool

    private var amount: Decimal? { Money.parse(amountText).flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        let data = store.data
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("CHF").foregroundStyle(.secondary)
                        TextField("Amount", text: $amountText, prompt: Text("0.00")).keyboardType(.decimalPad).focused($amountFocused).font(.title2)
                    }
                    TextField("What For", text: $title, prompt: Text("What for, like Migros"))
                }
                Section {
                    Picker("Category", selection: $category) {
                        ForEach(data.categories.isEmpty ? Categories.expense : data.categories, id: \.self) { Text(Categories.display($0)).tag($0) }
                    }
                    DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                    if data.isAdmin { PersonPicker(people: data.people, person: $person) }
                }
            }
            .navigationTitle("Add Expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add", action: save).disabled(amount == nil) }
            }
            .onAppear { amountFocused = true }
        }
    }

    private func save() {
        guard let amount else { return }
        let name = title.trimmingCharacters(in: .whitespaces)
        store.add(PhoneChange(kind: .expense, day: Day(date), title: name.isEmpty ? Categories.display(category) : name, amount: amount, category: category, person: person))
        dismiss()
    }
}

struct TaskForm: View {
    @Environment(PhoneStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var hasDue = false
    @State private var due = Date.now
    @State private var person: String?
    @FocusState private var titleFocused: Bool

    private var name: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let data = store.data
        NavigationStack {
            Form {
                TextField("Task", text: $title, prompt: Text("What to do, like Renew passport")).focused($titleFocused)
                Section {
                    Toggle("Due Date", isOn: $hasDue.animation())
                    if hasDue { DatePicker("Due", selection: $due, displayedComponents: .date) }
                    if data.isAdmin { PersonPicker(people: data.people, person: $person) }
                }
            }
            .navigationTitle("Add Task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        store.add(PhoneChange(kind: .task, day: hasDue ? Day(due) : nil, title: name, person: person))
                        dismiss()
                    }
                    .disabled(name.isEmpty)
                }
            }
            .onAppear { titleFocused = true }
        }
    }
}

/// Whose it is; only an admin's phone asks.
private struct PersonPicker: View {
    let people: [PhoneSnapshot.Person]
    @Binding var person: String?

    var body: some View {
        Picker("Person", selection: $person) {
            Text("Shared").tag(String?.none)
            ForEach(people) { Text($0.name).tag(String?.some($0.id)) }
        }
    }
}
