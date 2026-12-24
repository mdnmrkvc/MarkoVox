import SwiftUI

enum Mono {
    /// Plain black or white, also inside sheets.
    static let background = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .black : .white })
    static let line = Color.primary.opacity(0.12)
    static let quiet = Color(uiColor: UIColor { UIColor(white: $0.userInterfaceStyle == .dark ? 0.62 : 0.42, alpha: 1) })
}

/// The app icon's mark: three voice lines, each rising into an M.
struct VoiceMark: View {
    var width: CGFloat
    private var u: CGFloat { width / 734 }      // the lines are 734 units wide in the icon, ends included

    var body: some View {
        ZStack {
            line(0).opacity(0.4)
            line(2).opacity(0.4)
            line(1)
        }
        .frame(width: width, height: 554 * u)
        .accessibilityHidden(true)
    }

    private func line(_ i: Int) -> some View {
        Path { p in
            for step in 0...80 {
                let t = Double(step) / 80
                let rise = exp(-pow((t - 0.31) / 0.115, 2)) + exp(-pow((t - 0.69) / 0.115, 2))
                let point = CGPoint(x: (25 + 684 * CGFloat(t)) * u, y: (205 + 162 * CGFloat(i) - 180 * CGFloat(rise)) * u)
                if step == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
        }
        .stroke(style: StrokeStyle(lineWidth: 50 * u, lineCap: .round, lineJoin: .round))
    }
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
