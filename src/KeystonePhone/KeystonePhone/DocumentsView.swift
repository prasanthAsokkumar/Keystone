import QuickLook
import SwiftUI
import KeystoneKit

/// Every paper this phone may see. The list is here; a file comes from the Mac when it's first opened.
struct DocumentsView: View {
    @Environment(PhoneStore.self) private var store
    @State private var search = ""
    @State private var opening: String?
    @State private var preview: URL?
    @State private var problem: String?

    var body: some View {
        let papers = store.data.documents.filter { paper in
            search.split(separator: " ").allSatisfy { word in
                [paper.title, paper.sender, paper.owner ?? "", String(localized: paper.kind.title)].contains { $0.localizedStandardContains(word) }
            }
        }
        NavigationStack {
            List(papers) { paper in
                Button { open(paper) } label: { row(paper) }.disabled(!paper.hasFile).foregroundStyle(.primary)
            }
            .overlay {
                if papers.isEmpty {
                    if search.isEmpty { ContentUnavailableView("No Documents", systemImage: "doc.text", description: Text("Papers filed on the Mac show here.")) }
                    else { ContentUnavailableView.search(text: search) }
                }
            }
            .navigationTitle("Documents")
            .searchable(text: $search, prompt: Text("Title, sender, person"))
            .refreshable { await store.sync() }
            .phoneToolbar()
            .toolbar { PapersPicker(store: store) }
            .sheet(item: $preview) { PaperPreview(url: $0).ignoresSafeArea().coveredWhenLocked() }
            .alert("Can’t Open the Document", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {} message: { Text(problem ?? "") }
        }
    }

    private func row(_ paper: PhoneSnapshot.Paper) -> some View {
        HStack(spacing: 12) {
            Group {
                if opening == paper.id { ProgressView() } else { Image(systemName: paper.kind.symbol).foregroundStyle(.tint) }
            }
            .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(paper.title)
                Text([paper.sender, paper.date.text, store.data.isAdmin ? paper.owner ?? "" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if let left = paper.left { Text(Money.exact(left)).monospacedDigit() }
        }
    }

    private func open(_ paper: PhoneSnapshot.Paper) {
        guard opening == nil else { return }
        opening = paper.id
        Task {
            defer { opening = nil }
            do { preview = try await store.file(of: paper) } catch let error as PhoneStore.FileProblem {
                problem = error.problem == .tooLarge ? String(localized: "The file is too large for the phone. Open it on the Mac.")
                    : String(localized: "The Mac doesn’t have this file any more.")
            } catch { problem = String(localized: "The Mac isn’t there. A document can be opened away from home once it was opened at home.") }
        }
    }
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

/// Quick Look in a sheet of our own, so the lock covers it too (`quickLookPreview` shows above everything).
private struct PaperPreview: UIViewControllerRepresentable {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }
    func makeUIViewController(context: Context) -> UINavigationController {
        let preview = QLPreviewController()
        preview.dataSource = context.coordinator
        let close = dismiss
        preview.navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { _ in close() })
        return UINavigationController(rootViewController: preview)
    }
    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as NSURL }
    }
}
