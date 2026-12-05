import SwiftUI

/// Every animation in the app. Quiet and short ("calm and in order"): nothing bounces.
/// Views call `Motion.animation(.ui, reduceMotion:)` or `withMotion(.ui) { … }` so Reduce Motion applies everywhere.
enum Motion {
    /// Hover fills appearing.
    static let hover = Animation.easeOut(duration: 0.12)
    /// Presses, a checkbox ticking, small flips.
    static let quick = Animation.easeOut(duration: 0.15)
    /// A card folding, a filter row appearing, a tab's content changing.
    static let ui = Animation.smooth(duration: 0.25)
    /// Selection moving through a live list.
    static let select = Animation.smooth(duration: 0.18)
    /// The undo notice and other overlays coming in.
    static let appear = Animation.smooth(duration: 0.22)
    /// Overlays leaving: faster than they came.
    static let dismiss = Animation.easeIn(duration: 0.16)
    /// A row added or removed in a list.
    static let listChange = Animation.smooth(duration: 0.22)
    /// A money figure changing in place (with `.contentTransition(.numericText())`).
    static let numberRoll = Animation.smooth(duration: 0.3)

    /// The animation, or none under Reduce Motion.
    static func animation(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

/// `withAnimation` that respects Reduce Motion.
@discardableResult
func withMotion<Result>(_ animation: Animation, _ body: () throws -> Result) rethrows -> Result {
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        return try body()
    }
    return try withAnimation(animation, body)
}
