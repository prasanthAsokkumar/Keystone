import AppKit
import KeystoneKit

/// Made-up scans for the Inbox tab (S-068): PDFs with real text, and what the local AI would have read from them, so
/// snapshots need no model.
extension SeedData {
    /// A one-page PDF with this text.
    static func pdf(_ text: String, to file: URL) {
        var box = CGRect(origin: .zero, size: LetterPage.size)
        guard let context = CGContext(file as CFURL, mediaBox: &box, nil) else { return }
        context.beginPDFPage(nil)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        (text as NSString).draw(in: box.insetBy(dx: 64, dy: 72), withAttributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black])
        NSGraphicsContext.restoreGraphicsState()
        context.endPDFPage()
        context.closePDF()
    }

    static func insertScans(into model: AppModel, today: Day) {
        try? FileManager.default.createDirectory(at: model.inboxFolder, withIntermediateDirectories: true)
        func german(_ day: Day) -> String { Letters.date(day, in: .german) }
        func add(_ number: Int, _ text: String, _ details: PaperDetails?, ask: LetterAsk? = nil) {
            let file = model.inboxFolder.appending(path: "Scan \(today.iso) 081\(number).pdf")
            pdf(text, to: file)
            // An hour old, so it is offered at once.
            try? FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(Double(number) - 3600)], ofItemAtPath: file.path)
            if let details { model.keep(MailReading(text: text, details: details, ask: ask), for: DocumentFiler.hash(of: file) ?? "") }
        }
        let due = today.adding(days: 30), day = today.adding(days: -4), form = today.adding(days: 25)
        add(1, "Kinderarztpraxis Rhein\nFamilie Meier\nPatientin: Sofia Meier\nBasel, \(german(day))\n\nRechnung\n\nKontrolle und Impfung\nTotal CHF 148.60\nZahlbar bis \(german(due))",
            PaperDetails(kind: .bill, title: "Child check-up", sender: "Kinderarztpraxis Rhein", date: day, amount: Decimal(string: "148.60"), dueDate: due, person: "Sofia Meier"))
        if let gym = model.handledCases.first(where: { $0.recipient == "Fitnesspark Basel" }), let end = gym.date {
            add(2, "Fitnesspark Basel\nFrau Anna Meier\nBasel, \(german(day))\n\nIhre Kündigung\n\nSehr geehrte Frau Meier\n\nGerne bestätigen wir Ihre Kündigung.\nIhr Abonnement endet am \(german(end)).",
                PaperDetails(kind: .letter, title: "Cancellation confirmed", sender: "Fitnesspark Basel", date: day, person: "Anna Meier"),
                ask: LetterAsk(matter: gym.uuid, verdict: .confirmed, endDate: end))
        }
        add(3, "Primarschule Gotthelf\nAn die Eltern von Sofia Meier\nBasel, \(german(day))\n\nSkilager\n\nLiebe Eltern\n\nBitte senden Sie den unterschriebenen Anmeldetalon\nbis \(german(form)) zurück.",
            PaperDetails(kind: .letter, title: "Ski camp registration", sender: "Primarschule Gotthelf", date: day, person: "Sofia Meier"),
            ask: LetterAsk(task: "Return the ski camp form", taskDue: form))
        add(4, "Velo Basel\nHerr Lukas Meier\nBasel, \(german(day))\n\nRechnung Service\nTotal CHF 89.00\nZahlbar innert 30 Tagen",
            PaperDetails(kind: .invoice, title: "Bike service", sender: "Velo Basel", date: day, amount: 89, dueDate: day.adding(days: 30), person: "Lukas Meier"))
    }
}
