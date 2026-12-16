import SwiftData
import SwiftUI
import KeystoneKit

/// Household: one profile per member with contacts, health basics and an emergency contact (S-034).
/// Medicines (S-035), and work (S-036) join the member's page.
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
                        HStack(alignment: .top, spacing: Space.lg) {
                            VStack(alignment: .leading, spacing: Space.lg) {
                                ProfileCard(member: member)
                                HealthCard(member: member)
                                MedicinesCard(member: member)
                            }
                            .gridProbe("member", area: "household")
                            VStack(alignment: .leading, spacing: Space.lg) {
                                WorkCard(member: member)
                            }
                            .gridProbe("work", area: "household-work")
                            .gridArea("household-work", inset: 0)
                        }
                        GuideNote("Kept only on this Mac. Medicine amounts are what you enter; follow your doctor and the package leaflet. Sick pay and certificate rules depend on the contract; a guide, not advice.")
                    }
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
            if model.visible(members).count > 1 {
                ToolbarItem(placement: .principal) {
                    Picker("Member", selection: Binding { shown?.persistentModelID } set: { model.householdMember = $0 }) {
                        ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .help("Whose page to show")
                }
            }
            if !model.isRestricted {
                ToolbarItem {
                    Button("Add Household Member", systemImage: "person.badge.plus") { model.newMember() }
                        .help("Add a household member")
                }
            }
        }
        .confirmationDialog(deleteTitle, isPresented: Binding { model.memberToDelete != nil } set: { if !$0 { model.memberToDelete = nil } }) {
            Button("Delete", role: .destructive) {
                if let member = model.member(model.memberToDelete) { model.delete(member) }
                model.memberToDelete = nil
            }
        } message: {
            Text("Their medicines and jobs are deleted. Their entries, documents and policies stay and become shared.")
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
            if !model.isRestricted {
                Button("Delete…", role: .destructive) { model.memberToDelete = member.persistentModelID }
            }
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

/// The member's medicines: dose and times, what it's for, how long the supply lasts, and one-click refill (S-035).
private struct MedicinesCard: View {
    @Environment(AppModel.self) private var model
    @Query private var all: [Medicine]
    let member: Member

    var body: some View {
        let today = Day.today
        let medicines = all.filter { $0.member === member }.sorted { ($0.hasStopped(today: today) ? 1 : 0, $0.name) < ($1.hasStopped(today: today) ? 1 : 0, $1.name) }
        DashboardCard("Medicines") {
            Button("Add Medicine", systemImage: "plus") { model.newMedicine(for: member) }
                .help("Add a medicine for \(member.name)")
        } content: {
            if medicines.isEmpty {
                Text("Add what \(member.name) takes regularly. With the number on hand, Keystone knows when it runs out.")
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(medicines.enumerated()), id: \.element.id) { index, medicine in
                        if index > 0 { Divider() }
                        MedicineRow(medicine: medicine, today: today)
                    }
                }
            }
        }
    }
}

private struct MedicineRow: View {
    @Environment(AppModel.self) private var model
    let medicine: Medicine
    let today: Day

    var body: some View {
        let supply = medicine.supply
        let runsOut = supply.runsOutOn
        let soon = runsOut.map { $0 <= today.adding(days: MedicineSupply.alertDays) } ?? false
        let stopped = medicine.hasStopped(today: today)
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: "pills")
                .foregroundStyle(.secondary)
                .frame(width: Layout.rowIconWidth)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text([medicine.name, medicine.strength].filter { !$0.isEmpty }.joined(separator: " ")).font(.body.weight(.medium))
                Text([medicine.doseText, medicine.timesText, medicine.reason].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.callout).foregroundStyle(.secondary)
                if stopped, let end = medicine.endsOn {
                    Text("Stopped \(Formats.date(end))").font(.callout).foregroundStyle(.secondary)
                } else if let runsOut, let left = supply.stock(on: today) {
                    Label("Enough until \(Formats.date(runsOut)) · \(AppModel.units(left)) left", systemImage: "exclamationmark.triangle")
                        .labelStyle(WarningLabelStyle(warns: soon))
                        .font(.callout)
                        .foregroundStyle(soon ? Tone.warning : .secondary)
                }
                if let until = medicine.prescriptionUntil, !stopped {
                    Text("Prescription valid until \(Formats.date(until))")
                        .font(.callout)
                        .foregroundStyle(until <= today.adding(days: 14) ? Tone.warning : .secondary)
                }
            }
            Spacer()
            if medicine.packSize != nil && !medicine.asNeeded && !stopped {
                Button("Refilled", systemImage: "arrow.triangle.2.circlepath") { model.refill(medicine) }
                    .controlSize(.small)
                    .help("Add one pack of \(AppModel.units(medicine.packSize ?? 0)), counted today")
            }
        }
        .padding(.vertical, Space.sm)
        .opacity(stopped ? 0.6 : 1)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2) { model.edit(medicine) }
        .contextMenu {
            Button("Edit") { model.edit(medicine) }
            if medicine.packSize != nil { Button("Refilled") { model.refill(medicine) } }
            Divider()
            Button("Delete", role: .destructive) { model.delete(medicine) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(medicine) }
    }
}

/// The warning icon shows only when it runs out soon.
private struct WarningLabelStyle: LabelStyle {
    let warns: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Space.xs) {
            if warns { configuration.icon }
            configuration.title
        }
    }
}
