import AppKit
import SwiftUI

/// Custom surfaces and status colors. Everything else uses system colors (.primary, .secondary, .background).
enum Surfaces {
    /// A dashboard card or tile on the page. A system fill, so it stays a little translucent and follows
    /// light, dark and Increase Contrast by itself.
    static let card = Color(nsColor: .quinarySystemFill)
    /// A card or row under the pointer.
    static let cardHover = Color(nsColor: .quaternarySystemFill)
    /// A line around a card or between groups.
    static let hairline = Color(nsColor: .separatorColor)
}

/// Colors that carry meaning. Always shown with a sign, an icon or a word, never by color alone.
enum Tone {
    /// Money coming in: "+CHF 7'200". Money going out stays `.primary`, so a normal month looks calm.
    static let income = Color(light: 0x067647, dark: 0x47CD89, highContrastLight: 0x05603A, highContrastDark: 0x75E0A7)
    /// Money below zero, overdue, critical. 6.6:1 on white, 7.3:1 on dark.
    static let negative = Color(light: 0xB42318, dark: 0xFF8A80, highContrastLight: 0x912018, highContrastDark: 0xFFB1AA)
    /// Soon due, "Watch". 5.4:1 on white, 9:1 on dark.
    static let warning = Color(light: 0xB54708, dark: 0xFDB022, highContrastLight: 0x93370D, highContrastDark: 0xFEC84B)
}

/// Colors that tell the slices of a chart apart, nothing more (S-086). Their order is what keeps neighbours apart for
/// color-blind eyes; keep it. Four are faint on white, so a list with names and amounts always goes with them.
enum Slices {
    static let colors = [Color(light: 0x257DE0, dark: 0x338CED), Color(light: 0xF47230, dark: 0xE76624),
                         Color(light: 0x00B894, dark: 0x00A888), Color(light: 0xF2A600, dark: 0xD28E05),
                         Color(light: 0xEE7FAC, dark: 0xE24D8B), Color(light: 0x008A17, dark: 0x0AAC23),
                         Color(light: 0x6A4CE2, dark: 0x9887EF), Color(light: 0xEC4647, dark: 0xEB6263)]
    /// The small ones together.
    static let rest = Color(light: 0x9A9AA0, dark: 0x7C7C82)

    static func color(_ index: Int?) -> Color { index.map { colors[$0 % colors.count] } ?? rest }
}
