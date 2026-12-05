import SwiftData
import SwiftUI
import KeystoneKit

/// The member's jobs: whom to tell when ill and by when, so the numbers are at hand on a bad morning (S-036).
struct WorkCard: View {
    @Environment(AppModel.self) private var model
    @Query private var all: [Employment]
    let member: Member

    var body: some View {
        let today = Day.today
        let jobs = all.filter { $0.member === member }
            .sorted { ($0.hasEnded(today: today) ? 1 : 0, $0.createdAt) < ($1.hasEnded(today: today) ? 1 : 0, $1.createdAt) }
        DashboardCard("Work") {
            Button("Add Job", systemImage: "plus") { model.newJob(for: member) }
                .help("Add a job for \(member.name)")
        } content: {
            if jobs.isEmpty {
                Text("No job added. Add the employer with the manager and HR, and how they want to hear when you’re ill, so the numbers are at hand on a bad morning.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(jobs.enumerated()), id: \.element.id) { index, job in
                        if index > 0 { Divider() }
                        JobRow(job: job, today: today)
                    }
                }
            }
        }
    }
}

private struct JobRow: View {
    @Environment(AppModel.self) private var model
    let job: Employment
    let today: Day

    var body: some View {
        let ended = job.hasEnded(today: today)
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(job.employer).font(.body.weight(.medium))
                Spacer()
                Button("Edit", systemImage: "pencil") { model.edit(job) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Edit \(job.employer)")
            }
            Text([job.role, job.workload < 100 ? "\(job.workload)%" : "", ended ? String(localized: "ended \(Formats.date(job.endedOn ?? today))") : ""]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.callout).foregroundStyle(.secondary)
            if !ended {
                Label(AppModel.reportRule(job), systemImage: job.reportBy.symbol)
                    .font(.callout)
                contact(String(localized: "Manager"), job.managerName, job.managerPhone, job.managerEmail)
                contact(String(localized: "HR"), job.hrName, job.hrPhone, job.hrEmail)
                if !job.phone.isEmpty { contact(String(localized: "Main number"), "", job.phone, "") }
                Text("Doctor’s certificate from day \(job.certificateFromDay)")
                    .font(.callout).foregroundStyle(.secondary)
                if let line = model.sickPayLine(for: job, today: today) {
                    Text(line).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, Space.sm)
        .opacity(ended ? 0.6 : 1)
        .contentShape(.rect)
        .onTapGesture(count: 2) { model.edit(job) }
        .contextMenu {
            Button("Edit") { model.edit(job) }
            Divider()
            Button("Delete", role: .destructive) { model.delete(job) }
        }
    }

    @ViewBuilder
    private func contact(_ label: String, _ name: String, _ phone: String, _ email: String) -> some View {
        let parts = [name, phone, email].filter { !$0.isEmpty }
        if !parts.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                Text(label).foregroundStyle(.secondary)
                Text(parts.joined(separator: " · ")).textSelection(.enabled)
            }
            .font(.callout)
        }
    }
}

/// "Ill today" and "Accident" start a time off with steps and a message to work; "Back at work" ends it (S-036).
struct SickDaysCard: View {
    @Environment(AppModel.self) private var model
    @Query private var leaves: [SickLeave]
    let member: Member

    var body: some View {
        let today = Day.today
        let leaves = self.leaves.filter { $0.member === member }.sorted { $0.from > $1.from }
        let ongoing = leaves.first { $0.spell.isOngoing(today: today) }
        DashboardCard("Sick Days") {
            if ongoing == nil {
                HStack(spacing: Space.sm) {
                    Button("Ill Today") { model.reportSick(member) }
                        .buttonStyle(.borderedProminent)
                        .help("Start a time off from today and see whom to tell")
                    Button("Accident") { model.reportSick(member, accident: true) }
                        .help("Start a time off after an accident from today")
                }
            }
        } content: {
            if let ongoing {
                OngoingLeave(leave: ongoing, today: today)
            } else if leaves.isEmpty {
                Text("No sick days. On a day off ill, click “Ill Today” to see whom to tell and when a doctor’s certificate is due.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let earlier = leaves.filter { $0 !== ongoing }
            if !earlier.isEmpty {
                let totals = SickSpell.totals(leaves.map(\.spell), today: today).prefix(2)
                Text(totals.map { "\(String($0.year)): \(AppModel.daysText($0.days))" }.joined(separator: " · "))
                    .font(.callout.weight(.medium))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(earlier.prefix(5)) { leave in
                        LeaveRow(leave: leave, today: today)
                    }
                }
            }
            Button("Add Earlier Sick Days") { model.newSickLeave(for: member) }
                .buttonStyle(.link)
        }
    }
}

private struct OngoingLeave: View {
    @Environment(AppModel.self) private var model
    let leave: SickLeave
    let today: Day

    var body: some View {
        let days = leave.spell.days(today: today)
        VStack(alignment: .leading, spacing: Space.md) {
            Label(leave.isAccident
                  ? String(localized: "Off after an accident since \(Formats.date(leave.from)) · day \(days)")
                  : String(localized: "Off ill since \(Formats.date(leave.from)) · day \(days)"),
                  systemImage: leave.isAccident ? "bandage" : "bed.double")
                .font(.body.weight(.medium))
            VStack(alignment: .leading, spacing: Space.sm) {
                ForEach(model.steps(for: leave, today: today)) { step in
                    StepRow(step: step, leave: leave)
                }
            }
            HStack(spacing: Space.sm) {
                Button("Copy Message to Work", systemImage: "doc.on.doc") { model.copySickMessage(for: leave) }
                    .help("Copy a short message to paste into a text or email")
                Button("Back at Work", systemImage: "checkmark") { model.backAtWork(leave) }
                    .help("End the time off today")
                Spacer()
                Button("Edit", systemImage: "pencil") { model.edit(leave) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Edit these sick days")
            }
        }
    }
}

private struct StepRow: View {
    @Environment(AppModel.self) private var model
    let step: SickStep
    let leave: SickLeave

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
            if let tick = step.tick {
                Toggle(step.title, isOn: Binding { step.isDone } set: { model.setDone(tick, of: leave, $0) })
                    .toggleStyle(.checkbox)
                    .labelsHidden()
            } else {
                Image(systemName: "info.circle").foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(step.title)
                    .strikethrough(step.isDone)
                    .foregroundStyle(step.isDone ? .secondary : .primary)
                if !step.detail.isEmpty {
                    Text(step.detail)
                        .font(.callout)
                        .foregroundStyle(step.isUrgent && !step.isDone ? Tone.warning : .secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LeaveRow: View {
    @Environment(AppModel.self) private var model
    let leave: SickLeave
    let today: Day

    var body: some View {
        let end = leave.to ?? today
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: leave.isAccident ? "bandage" : "bed.double")
                .foregroundStyle(.secondary)
                .frame(width: Layout.rowIconWidth)
            Text(end == leave.from ? Formats.date(leave.from) : "\(Formats.date(leave.from)) – \(Formats.date(end))")
            if !leave.reason.isEmpty { Text(leave.reason).foregroundStyle(.secondary) }
            Spacer()
            Text(AppModel.daysText(leave.spell.days(today: today))).foregroundStyle(.secondary).monospacedDigit()
        }
        .font(.callout)
        .padding(.vertical, Space.xs)
        .contentShape(.rect)
        .hoverFill()
        .onTapGesture(count: 2) { model.edit(leave) }
        .contextMenu {
            Button("Edit") { model.edit(leave) }
            Divider()
            Button("Delete", role: .destructive) { model.delete(leave) }
        }
    }
}
