import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers
import KeystoneKit

/// The letter as paper (S-066): its PDF, the copy that is filed, printing, saving and copying.
extension AppModel {
    func letterPDF(_ draft: CaseDraft, on day: Day = .today) -> Data {
        let page = LetterPage.size
        let renderer = ImageRenderer(content: LetterPage(draft: draft, day: day))
        let data = NSMutableData()
        renderer.render { _, draw in
            var box = CGRect(origin: .zero, size: page)
            guard let consumer = CGDataConsumer(data: data as CFMutableData),
                  let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return }
            context.beginPDFPage(nil)
            draw(context)
            context.endPDFPage()
            context.closePDF()
        }
        return data as Data
    }

    /// Files the letter like any other paper, under the recipient's name so it is found with their papers.
    func fileLetter(_ draft: CaseDraft, on day: Day) throws -> Document {
        let file = FileManager.default.temporaryDirectory.appending(path: "keystone-letter-\(UUID().uuidString).pdf")
        try letterPDF(draft, on: day).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let member = member(draft.member)
        let title = "\(draft.letter.subject)"
        let path = try filer.add(file, kind: .letter, title: title, date: day, person: member?.name)
        let document = Document(title: title, kind: .letter, date: day)
        document.sender = draft.recipient.trimmingCharacters(in: .whitespaces)
        document.member = member
        document.fileHash = DocumentFiler.hash(of: file) ?? ""
        document.path = path
        context.insert(document)
        readTexts()
        return document
    }

    func printLetter(_ draft: CaseDraft) {
        guard let pdf = PDFDocument(data: letterPDF(draft)),
              let print = pdf.printOperation(for: .shared, scalingMode: .pageScaleNone, autoRotate: false) else { return }
        print.run()
    }

    func saveLetter(_ draft: CaseDraft) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = draft.letter.subject.replacingOccurrences(of: "/", with: "-") + ".pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try letterPDF(draft).write(to: url)
            notice = Notice(text: String(localized: "Exported “\(url.lastPathComponent)”"))
        } catch {
            notice = Notice(text: String(localized: "Could not export: \(error.localizedDescription)"))
        }
    }

    /// Subject and text, for an e-mail or the company's web form.
    func copyLetter(_ draft: CaseDraft, to pasteboard: NSPasteboard = .general) {
        let letter = draft.letter
        pasteboard.clearContents()
        pasteboard.setString(letter.subject + "\n\n" + letter.body.replacingOccurrences(of: "\n\n\n\n", with: "\n"), forType: .string)
        notice = Notice(text: String(localized: "Copied the letter"))
    }

    /// The Swiss rule worth knowing before this letter goes out.
    func caseGuide(_ draft: CaseDraft) -> LocalizedStringKey {
        switch draft.kind {
        case .cancelPolicy:
            let policy = draft.policy.flatMap { context.model(for: $0) as? InsurancePolicy }
            return policy?.kind == .healthBasic
                ? "Basic insurance ends on 31 December if the letter arrives by 30 November, open premiums are paid and a new insurer has taken you on. A guide, not advice."
                : "Send it registered: the day it arrives counts. After a claim or a higher premium you can often leave earlier. A guide, not advice."
        case .cancelContract:
            return contract(draft.contract)?.kind == .rent
                ? "For the family home both spouses must sign, and rent can usually only end on your canton’s moving dates. A guide, not advice."
                : "Send it registered: the day it arrives counts. Some companies also cancel in your customer account. A guide, not advice."
        case .disputeBill: return "Object before the bill is due, and pay the part you agree with. A guide, not advice."
        case .instalments: return "Ask before the bill is due. The company may refuse or charge a fee. A guide, not advice."
        case .warrantyClaim: return "Report a defect as soon as you find it. The law gives two years on new goods unless the shop excluded it. A guide, not advice."
        case .refund: return "Keep the proof of both payments: the company will ask for it. A guide, not advice."
        case .taxExtension: return "The date and the way to ask differ by canton; many let you ask online. A guide, not advice."
        }
    }
}

/// The letter on an A4 page with the address where Swiss window envelopes show it. Always black on white.
struct LetterPage: View {
    static let size = CGSize(width: 595, height: 842) // grid: ok, A4 paper in points
    let draft: CaseDraft
    let day: Day

    var body: some View {
        let letter = draft.letter
        ZStack(alignment: .topLeading) {
            Color.white
            lines(draft.senderName, draft.senderAddress)
                .padding(.leading, 72).padding(.top, 56)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(Letters.registered(draft.language)).bold()
                lines(draft.recipient, draft.recipientAddress)
            }
            .padding(.leading, 336).padding(.top, 136)
            VStack(alignment: .leading, spacing: Space.xxl) {
                Text(dateLine)
                // A long text gets smaller type rather than losing its signature.
                ViewThatFits(in: .vertical) {
                    ForEach([11, 10, 9, 8], id: \.self) { size in
                        VStack(alignment: .leading, spacing: Space.lg) {
                            Text(letter.subject).font(.system(size: size + 1, weight: .semibold))
                            Text(letter.body).font(.system(size: size)).lineSpacing(2)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(width: 452, height: 532, alignment: .topLeading)
            .padding(.leading, 72).padding(.top, 264)
        }
        .font(.system(size: 11))
        .foregroundStyle(.black)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .clipped()
        .environment(\.colorScheme, .light)
    }

    private var dateLine: String {
        let place = Letters.place(address: draft.senderAddress)
        return (place.isEmpty ? "" : place + (draft.language == .french ? ", le " : ", ")) + Letters.date(day, in: draft.language)
    }

    private func lines(_ name: String, _ address: String) -> some View {
        Text(([name] + address.split(whereSeparator: \.isNewline).map(String.init)).filter { !$0.isEmpty }.joined(separator: "\n"))
            .lineSpacing(2)
    }
}
