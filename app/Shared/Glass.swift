import SwiftUI

/// Rounded frosted surface drawn entirely in SwiftUI, so its shape is predictable.
struct GlassBackground: View {
    var cornerRadius: CGFloat? = nil // nil means capsule

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius ?? 100, style: .continuous)
        shape
            .fill(.ultraThinMaterial)
            .overlay(shape.strokeBorder(
                LinearGradient(colors: [Color.primary.opacity(0.22), Color.primary.opacity(0.05)],
                               startPoint: .top, endPoint: .bottom),
                lineWidth: 0.75))
    }
}
