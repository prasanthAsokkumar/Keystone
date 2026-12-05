import Foundation

/// Swiss money text: "CHF 1'234", "−CHF 890", "+CHF 7'200". Whole francs, like the earlier app's tiles.
public enum Money {
    public static func text(_ value: Decimal, cents: Bool = false) -> String {
        let negative = value < 0
        let digits = grouped(negative ? -value : value, cents: cents)
        return negative ? "−CHF \(digits)" : "CHF \(digits)"
    }

    /// Always with a sign: money in is "+", money out "−".
    public static func signed(_ value: Decimal, cents: Bool = false) -> String {
        value < 0 ? text(value, cents: cents) : "+" + text(value, cents: cents)
    }

    /// "1'234.50" or "1'234": the number alone, for tables.
    public static func number(_ value: Decimal, cents: Bool = true) -> String {
        (value < 0 ? "−" : "") + grouped(value < 0 ? -value : value, cents: cents)
    }

    private static func grouped(_ value: Decimal, cents: Bool) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "'"
        formatter.decimalSeparator = "."
        formatter.usesGroupingSeparator = true
        formatter.roundingMode = .halfEven
        formatter.minimumFractionDigits = cents ? 2 : 0
        formatter.maximumFractionDigits = cents ? 2 : 0
        return formatter.string(from: value as NSDecimalNumber) ?? "\(value)"
    }

    /// True when the amount isn't whole francs, so bills show "CHF 286.40" and not "CHF 286".
    public static func hasCents(_ value: Decimal) -> Bool {
        var source = value, whole = Decimal()
        NSDecimalRound(&whole, &source, 0, .plain)
        return whole != value
    }

    /// Whole francs where that is all there is, centimes where there are some.
    public static func exact(_ value: Decimal) -> String { text(value, cents: hasCents(value)) }

    /// Reads what people type: "1'234.50", "1234,50", "CHF 89", "1 234". Nil when it isn't a number.
    public static func parse(_ text: String) -> Decimal? {
        var s = text.replacingOccurrences(of: "CHF", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "’", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: "−", with: "-")
        // A comma with no dot is a decimal comma (1234,50); with a dot it groups thousands (1,234.50).
        if s.contains(","), !s.contains(".") { s = s.replacingOccurrences(of: ",", with: ".") }
        s = s.replacingOccurrences(of: ",", with: "")
        guard !s.isEmpty, s.range(of: #"^-?\d+(\.\d{0,2})?$"#, options: .regularExpression) != nil else { return nil }
        return Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))
    }
}

extension Decimal {
    /// Rounded to whole cents, as money is stored.
    public var cents: Decimal {
        var value = self
        var result = Decimal()
        NSDecimalRound(&result, &value, 2, .bankers)
        return result
    }

    public var double: Double { NSDecimalNumber(decimal: self).doubleValue }
}
