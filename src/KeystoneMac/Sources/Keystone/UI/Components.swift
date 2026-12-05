import SwiftUI

extension View {
    /// A dashboard card: padding, the card surface and its corners. Content of a page, never glass.
    func card(padding: CGFloat = Space.lg) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Surfaces.card, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
    }

    /// A fill under the pointer for custom rows and tiles. Never moves anything, never lowers contrast.
    func hoverFill(cornerRadius: CGFloat = Radius.row) -> some View {
        modifier(HoverFill(cornerRadius: cornerRadius))
    }
}

private struct HoverFill: ViewModifier {
    let cornerRadius: CGFloat
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .background(hovering ? Surfaces.cardHover : .clear,
                        in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .onHover { inside in
                withAnimation(Motion.animation(Motion.hover, reduceMotion: reduceMotion)) { hovering = inside }
            }
    }
}

/// The note under every Swiss rule shown in the UI: what the rule is, and that it's a guide, not advice.
struct GuideNote: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Label(text, systemImage: "info.circle")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
    }
}

/// A short label in a capsule: a member's name, "Recurring", "Shared".
struct Chip: View {
    let text: String
    var tint: Color? = nil

    var body: some View {
        Text(text)
            .font(.caption)
            .padding(.horizontal, Space.sm)
            .padding(.vertical, Space.xs)
            .foregroundStyle(tint ?? .secondary)
            .background((tint ?? .secondary).opacity(0.12), in: Capsule())
    }
}
