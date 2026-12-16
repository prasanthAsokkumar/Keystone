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
