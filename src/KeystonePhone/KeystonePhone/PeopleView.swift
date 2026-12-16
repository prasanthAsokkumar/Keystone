import SwiftUI
import KeystoneKit

/// What a doctor or ambulance asks for, without the Mac or the internet.
struct PeopleView: View {
    @Environment(PhoneStore.self) private var store

    var body: some View {
        let people = store.data.people
        NavigationStack {
            List(people) { person in
                Section {
                    if let born = person.birthDate { LabeledContent("Born", value: born.text) }
                    field("Blood Type", person.bloodType)
                    field("Allergies", person.allergies, important: true)
                    field("Conditions", person.conditions)
                    field("Medicines", person.medicines.joined(separator: "\n"))
                    contact("Family Doctor", person.familyDoctor)
                    contact("Emergency Contact", person.emergencyContact)
                } header: { Text(person.name).font(.headline).textCase(nil) }
            }
            .overlay {
                if people.isEmpty { ContentUnavailableView("Nobody Here Yet", systemImage: "person", description: Text("People added on the Mac show here.")) }
            }
            .navigationTitle("Emergency")
            .refreshable { await store.sync() }
            .phoneToolbar()
        }
    }

    @ViewBuilder
    private func field(_ title: LocalizedStringKey, _ value: String, important: Bool = false) -> some View {
        if !value.isEmpty {
            LabeledContent(title) { Text(value).foregroundStyle(important ? Color.red : .secondary).multilineTextAlignment(.trailing).textSelection(.enabled) }
        }
    }

    /// Name and phone are one text on the Mac; a number in it can be called.
    @ViewBuilder
    private func contact(_ title: LocalizedStringKey, _ value: String) -> some View {
        if let number = Self.phoneNumber(in: value), let url = URL(string: "tel:\(number)") {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(value).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Spacer(minLength: 8)
                Link(destination: url) { Label("Call \(value)", systemImage: "phone.circle.fill") }
                    .labelStyle(.iconOnly).font(.title)
            }
        } else { field(title, value) }
    }

    static func phoneNumber(in text: String) -> String? {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue)
        return detector?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.phoneNumber?.filter { $0.isNumber || $0 == "+" }
    }
}
