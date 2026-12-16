import Foundation
import KeystoneKit

/// Insurance ▸ Check Filed Papers (S-061): papers filed before Keystone saved policies from them are read again, oldest
/// first, so the latest letter's premium is the one that counts. One notice undoes the whole check.
extension AppModel {
    /// Insurance papers no policy was saved from and no check has read yet, oldest first. Without the AI only papers
    /// filed as policies say what they are.
    var papersToCheck: [Document] {
        let linked = Set(policies.compactMap { $0.paper?.uuid })
        let checked = Set(settings.checkedPapers)
        return fetch(Document.self)
            .filter { $0.isInsurancePaper && !linked.contains($0.uuid) && !checked.contains($0.uuid.uuidString)
                && filer.exists($0.path) && (ai != nil || $0.kind == .policy) }
            .sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
    }

    func checkFiledPapers() {
        guard paperCheck == nil, !isRestricted else { return }
        let papers = papersToCheck
        guard !papers.isEmpty else {
            notice = Notice(text: ai == nil
                ? String(localized: "No policies to check. Turn on the local AI in Settings to read premium letters and other insurance papers too.")
                : String(localized: "No insurance papers left to check: each one is already linked to a policy."))
            return
        }
        let ai = ai, today = Day.today, names = members.map(\.name)
        paperCheckTask = Task {
            var undos: [(AppModel) -> Void] = [], added: [String] = [], updated: [String] = []
            var read: [String] = [], failed = 0
            for (index, paper) in papers.enumerated() {
                if Task.isCancelled { break }
                paperCheck = String(localized: "Reading \(index + 1) of \(papers.count): \(paper.title)…")
                var record: PaperRecord?
                if let ai {
                    let file = filer.url(paper.path)
                    let document = await Task.detached { AIDocument.read(file) }.value
                    do {
                        record = try await PaperAI.describe(document, with: ai, today: today, household: names).record
                    } catch {
                        if Task.isCancelled { break }
                        failed += 1
                        continue
                    }
                } else {
                    record = PaperRecord(kind: .insurance)
                }
                read.append(paper.uuid.uuidString)
                guard let record, record.kind == .insurance else { continue }
                let isNew = matchingPolicy(for: paper, record: record) == nil
                let saved = savePolicy(from: paper, record: record, today: today)
                undos.append(saved.undo)
                if isNew, !added.contains(saved.policy.insurer) { added.append(saved.policy.insurer) }
                if !isNew, !added.contains(saved.policy.insurer), !updated.contains(saved.policy.insurer) { updated.append(saved.policy.insurer) }
            }
            settings.checkedPapers += read
            save()
            paperCheck = nil
            var parts = [Formats.inflected(AttributedString(localized: "Checked ^[\(read.count) paper](inflect: true)"))]
            if !added.isEmpty { parts.append(String(localized: "added \(added.formatted(.list(type: .and)))")) }
            if !updated.isEmpty { parts.append(String(localized: "updated \(updated.formatted(.list(type: .and)))")) }
            if added.isEmpty && updated.isEmpty { parts.append(String(localized: "no new policies or premiums found")) }
            if failed > 0 { parts.append(Formats.inflected(AttributedString(localized: "^[\(failed) paper](inflect: true) couldn’t be read"))) }
            let text = parts.joined(separator: " · ")
            guard !undos.isEmpty else {
                notice = Notice(text: text)
                return
            }
            sidebar = .insurance
            registerUndo(String(localized: "Check Filed Papers"), notice: text) { model in
                // Newest first, so each policy gets back what it had before.
                for undo in undos.reversed() { undo(model) }
                // Undone, the papers can be checked again.
                model.settings.checkedPapers.removeAll { read.contains($0) }
                model.save()
            }
        }
    }

    func stopCheckingPapers() {
        paperCheckTask?.cancel()
    }
}
