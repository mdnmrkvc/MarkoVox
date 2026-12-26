import SwiftUI

enum Mono {
    /// Plain black or white, also inside sheets.
    static let background = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .black : .white })
    static let line = Color.primary.opacity(0.12)
    static let quiet = Color(uiColor: UIColor { UIColor(white: $0.userInterfaceStyle == .dark ? 0.62 : 0.42, alpha: 1) })
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct RowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

struct MonoToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.16)) { configuration.isOn.toggle() }
            Task { @MainActor in HapticFeedback.keyTap() }
        } label: {
            HStack {
                configuration.label
                Spacer(minLength: 12)
                Capsule()
                    .fill(Color.primary.opacity(configuration.isOn ? 1 : 0.22))
                    .frame(width: 46, height: 28)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle()
                            .fill(configuration.isOn ? Mono.background : Color.white)
                            .frame(width: 22, height: 22)
                            .padding(3)
                    }
            }
        }
        .buttonStyle(RowStyle())
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

/// One line of a flat list: label, value, hairline.
struct FlatRow: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.body)
            .frame(maxWidth: .infinity, minHeight: 59, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(Mono.line).frame(height: 1) }
    }
}

extension View {
    func flatRow() -> some View { modifier(FlatRow()) }
}

struct MonoButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Mono.background)
            .background(Color.primary.opacity(configuration.isPressed ? 0.6 : 1), in: Capsule())
    }
}

@MainActor
struct EmptyState: View {
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(.title3.weight(.semibold))
            Text(message).font(.subheadline).foregroundStyle(Mono.quiet).multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Mono.background)
    }
}
