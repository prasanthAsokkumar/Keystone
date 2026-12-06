import Foundation
import Testing

/// Every text the app shows has its German (S-055). The catalog is brought up to date by `tools/strings.sh`,
/// which adds new texts without German; this test then fails until they get one.
struct TranslationTests {
    struct Catalog: Decodable, Sendable {
        struct Entry: Decodable, Sendable {
            var extractionState: String?
            var shouldTranslate: Bool?
            var localizations: [String: Localization]?
        }
        struct Localization: Decodable, Sendable {
            struct Unit: Decodable, Sendable { var value: String }
            struct Variations: Decodable, Sendable { var plural: [String: Localization]? }
            var stringUnit: Unit?
            var variations: Variations?
        }
        var strings: [String: Entry]
    }

    static let catalog: Catalog = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Resources/Localizable.xcstrings")
        return try! JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
    }()

    /// Texts in use that have letters to translate.
    static var texts: [(key: String, entry: Catalog.Entry)] {
        catalog.strings.filter { key, entry in
            entry.extractionState != "stale" && entry.shouldTranslate != false && key.contains(where: \.isLetter)
        }.map { ($0.key, $0.value) }.sorted { $0.key < $1.key }
    }

    static func count(_ text: String) -> Int {
        text.matches(of: try! Regex(#"%(\d+\$)?(lld|ld|d|@|f|\.\d+f)"#)).count
    }

    @Test func everyTextHasAGermanTranslation() {
        let missing = Self.texts.filter { $0.entry.localizations?["de"] == nil }.map(\.key)
        #expect(missing.isEmpty, "No German for: \(missing.prefix(20).joined(separator: " | "))")
    }

    @Test func germanKeepsEveryPlaceholder() {
        for (key, entry) in Self.texts {
            guard let german = entry.localizations?["de"] else { continue }
            let values = german.stringUnit.map { [$0.value] } ?? german.variations?.plural?.values.compactMap(\.stringUnit?.value) ?? []
            for value in values {
                #expect(Self.count(value) == Self.count(key), "“\(key)” → “\(value)”")
            }
        }
    }

    /// Foundation's grammar agreement doesn't make German plurals, so counted texts carry both forms.
    @Test func countedTextsHaveGermanPlurals() {
        for (key, entry) in Self.texts where key.contains("inflect: true") {
            let plural = entry.localizations?["de"]?.variations?.plural
            #expect(plural?["one"] != nil && plural?["other"] != nil, "“\(key)” needs one and other in German")
        }
    }

    /// Swiss spelling: no ß, and quotes as «…».
    @Test func germanUsesSwissSpelling() {
        for (key, entry) in Self.texts {
            guard let value = entry.localizations?["de"]?.stringUnit?.value else { continue }
            #expect(!value.contains("ß"), "“\(value)”")
            #expect(!value.contains("„"), "“\(value)”")
        }
    }
}
