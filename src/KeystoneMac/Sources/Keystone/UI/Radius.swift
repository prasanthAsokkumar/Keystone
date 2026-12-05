import SwiftUI

/// Corner radii, all continuous. Nested corners are concentric: inner = outer − inset.
enum Radius {
    /// Chips (a member's name, "Recurring"), key caps.
    static let xs: CGFloat = 6
    /// Custom controls, swatches, small badges.
    static let sm: CGFloat = 8
    /// A row's hover or selection fill.
    static let row: CGFloat = 10
    /// Dashboard cards and tiles.
    static let md: CGFloat = 12
    /// Large panels inside a page, the week strip's day tiles' container.
    static let lg: CGFloat = 18
    /// Custom floating glass (none in version one).
    static let xl: CGFloat = 26
}
