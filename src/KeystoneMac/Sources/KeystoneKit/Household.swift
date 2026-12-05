import Foundation

/// A member's age and the health summary "Copy" puts on the clipboard (S-034).
public enum Household {
    /// Whole years on `day`; a birthday counts from that day on.
    public static func age(born: Day, on day: Day) -> Int {
        let years = day.year - born.year
        return (day.month, day.day) < (born.month, born.day) ? years - 1 : years
    }

    /// One line per filled-in field, under the name, ready to paste into a message or a form.
    /// `fields` are (label, value) pairs in the order to show; empty values are left out.
    public static func healthSummary(name: String, born: String?, fields: [(label: String, value: String)]) -> String {
        var lines = [name + (born.map { " (\($0))" } ?? "")]
        for field in fields {
            let value = field.value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            lines.append("\(field.label): \(value.replacingOccurrences(of: "\n", with: "; "))")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

/// The person view (S-037): with a member picked, only their own items show. Shared items (no member) are left
/// out, as each page's own member filter does.
public enum PersonView {
    public static func shows<ID: Equatable>(item: ID?, person: ID?) -> Bool {
        guard let person else { return true }
        return item == person
    }
}
