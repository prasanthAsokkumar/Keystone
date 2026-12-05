import SwiftData
import SwiftUI
import KeystoneKit

/// Household: one profile per member with contacts, health basics and an emergency contact (S-034).
/// Medicines (S-035), work and sick days (S-036) join the member's page.
struct HouseholdPage: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]

    var body: some View {
        @Bindable var model = model
        let shown = model.shownMember
        Group {
            if let member = shown {
                PageScroll {
                    VStack(alignment: .leading, spacing: Space.lg) {
                        ProfileCard(member: member)
                        HealthCard(member: member)
                        GuideNote("Kept only on this Mac. A guide, not medical advice.")
                    }
                    .gridProbe("member", area: "household")
                    .frame(maxWidth: Layout.contentMaxWidth, alignment: .leading)
                    .padding(Space.margin)
                    .gridArea("household")
                }
            } else {
                ContentUnavailableView {
                    Label("Who Lives With You?", systemImage: "person.2")
                } description: {
                    Text("Each member gets contacts, health basics, medicines and work. Entries and documents can belong to one of them.")
                } actions: {
                    Button("Add Household Member") { model.newMember() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle("Household")
        .navigationSubtitle(shown?.name ?? "")
        .toolbar {
            if members.count > 1 {
                ToolbarItem(placement: .principal) {
                    Picker("Member", selection: Binding { shown?.persistentModelID } set: { model.householdMember = $0 }) {
                        ForEach(members) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .help("Whose page to show")
                }
            }
            ToolbarItem {
                Button("Add Household Member", systemImage: "person.badge.plus") { model.newMember() }
                    .help("Add a household member")
            }
        }
        .confirmationDialog(deleteTitle, isPresented: Binding { model.memberToDelete != nil } set: { if !$0 { model.memberToDelete = nil } }) {
            Button("Delete", role: .destructive) {
                if let member = model.member(model.memberToDelete) { model.delete(member) }
                model.memberToDelete = nil
            }
        } message: {
            Text("Their medicines, jobs and sick days are deleted. Their entries, documents and policies stay and become shared.")
        }
    }

    private var deleteTitle: String {
        String(localized: "Delete \(model.member(model.memberToDelete)?.name ?? "")?")
    }
}

private struct ProfileCard: View {
    @Environment(AppModel.self) private var model
    let member: Member

    var body: some View {
        DashboardCard(LocalizedStringKey(member.name)) {
            Button("Edit", systemImage: "pencil") { model.edit(member) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Edit \(member.name)")
        } content: {
            if let born = member.birthDate {
                Text("\(Household.age(born: born, on: .today)) years · born \(Formats.date(born))")
                    .foregroundStyle(.secondary)
            }
            if !member.phone.isEmpty || !member.email.isEmpty {
                HStack(spacing: Space.lg) {
                    if !member.phone.isEmpty { Label(member.phone, systemImage: "phone").textSelection(.enabled) }
                    if !member.email.isEmpty { Label(member.email, systemImage: "envelope").textSelection(.enabled) }
                }
                .foregroundStyle(.secondary)
            }
        }
        .contextMenu {
            Button("Edit") { model.edit(member) }
            Button("Delete…", role: .destructive) { model.memberToDelete = member.persistentModelID }
        }
    }
}

private struct HealthCard: View {
    @Environment(AppModel.self) private var model
    let member: Member

    var body: some View {
        let fields = model.healthFields(of: member).filter { !$0.value.isEmpty }
        DashboardCard("Health and Emergency") {
            Button("Copy", systemImage: "doc.on.doc") { model.copyHealthSummary(of: member) }
                .help("Copy the health summary as text")
        } content: {
            if fields.isEmpty {
                Text("Add blood type, allergies, the family doctor and an emergency contact, so they're at hand when it matters.")
                    .foregroundStyle(.secondary)
                Button("Add Health Details") {
                    model.edit(member)
                    model.memberForm?.healthOpen = true
                }
            } else {
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: Space.lg, verticalSpacing: Space.sm) {
                    ForEach(fields, id: \.label) { field in
                        GridRow {
                            Text(field.label).foregroundStyle(.secondary)
                            Text(field.value)
                                .foregroundStyle(field.label == String(localized: "Allergies") ? Tone.negative : .primary)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }
}
