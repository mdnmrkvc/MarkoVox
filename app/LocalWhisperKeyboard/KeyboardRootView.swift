import SwiftUI
import UIKit

@MainActor
struct KeyboardRootView: View {
    /// 235 points makes the whole panel as tall as the Apple keyboard with its suggestion bar.
    static let height: CGFloat = 235
    private static let keysHeight: CGFloat = 190
    private static let minHeight: CGFloat = 120  // anything less is iOS still opening the keyboard
    private static let barSize: CGFloat = 32
    private static let barHeight: CGFloat = 45        // kept in every app, so the bar stays centred; keys give way

    @ObservedObject var viewModel: KeyboardViewModel
    let nextKeyboardAction: (UIButton, UIEvent) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var showStyleMenu = false


    private var keyFill: Color {
        colorScheme == .dark
            ? Color(white: 0.24)
            : Color.white
    }

    private var keyShadow: Color {
        colorScheme == .dark
            ? Color.black.opacity(0.45)
            : Color.black.opacity(0.14)
    }

    private var primaryInk: Color {
        colorScheme == .dark ? Color.white : Color(white: 0.089)
    }

    private var secondaryInk: Color {
        colorScheme == .dark ? Color.white.opacity(0.60) : Color(white: 0.401)
    }

    private var recordIdleFill: Color {
        colorScheme == .dark ? Color(white: 0.948) : Color(white: 0.109)
    }

    private var recordIdleIcon: Color {
        colorScheme == .dark ? Color(white: 0.089) : Color.white
    }

    private static let numberRow1 = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
    private static let numberRow2 = ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""]
    private static let symbolRow1 = ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="]
    private static let symbolRow2 = ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"]
    private static let punctRow3 = [".", ",", "?", "!", "'"]

    private static let letterRow1 = ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"]
    private static let letterRow2 = ["a", "s", "d", "f", "g", "h", "j", "k", "l"]
    private static let letterRow3 = ["z", "x", "c", "v", "b", "n", "m"]

    var body: some View {
        // Laid out from the room iOS actually gives, which some apps make shorter or taller.
        GeometryReader { space in
            // Extra height stays empty above the bar, so the bar always sits on the keys. The near-zero
            // height iOS can report for a moment while opening is ignored.
            let given = space.size.height
            let height = given < Self.minHeight ? Self.height : min(given, Self.height)
            let keys = max(0, min(Self.keysHeight, height - Self.barHeight))
            panel(keysHeight: keys, barSpace: height - keys)
                .frame(height: height)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        // Nothing to steer around in a keyboard; safe-area changes would only nudge the keys.
        .ignoresSafeArea()
        .onChange(of: viewModel.phase) { newPhase in
            if newPhase == .starting || newPhase == .recording || newPhase == .transcribing {
                showStyleMenu = false
            }
        }
    }

    private func panel(keysHeight: CGFloat, barSpace: CGFloat) -> some View {
        // Always the same size, just above the keys. iOS sometimes adds 17 points over the keyboard, depending on
        // which keyboard was open before. We can neither see nor draw there, so the bar does not chase it.
        let bar = Self.barSize
        return ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                // Centred in whatever is left between the top edge and the keys.
                topToolbar(bar)
                    .frame(height: bar)
                    .padding(.horizontal, 10)
                    .frame(maxHeight: .infinity)

                // Runs to every edge so taps beside the outer keys still count.
                KeyGrid(viewModel: viewModel, page: viewModel.page, shift: viewModel.shiftState,
                        returnTitle: viewModel.returnTitle, extraKeys: viewModel.extraKeys,
                        showGlobe: viewModel.showNeedsInputSwitchKey, globeAction: nextKeyboardAction)
                    .frame(height: keysHeight)
                    .allowsHitTesting(!showStyleMenu)
            }

            if showStyleMenu {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                            showStyleMenu = false
                        }
                    }

                styleDropdownMenu
                    .padding(.top, (barSpace + bar) / 2 + 4)      // just under the bar
                    .padding(.trailing, 22 + ButtonWave.restingWidth(for: bar))
                    .transition(
                        .asymmetric(
                            insertion: .scale(scale: 0.88, anchor: .topTrailing).combined(with: .opacity),
                            removal: .scale(scale: 0.92, anchor: .topTrailing).combined(with: .opacity)
                        )
                    )
                    .zIndex(20)
            }
        }
    }

    // MARK: - Top Toolbar 

    private var dictateStage: DictateButton.Stage {
        switch viewModel.phase {
        case .starting: return .starting
        case .recording: return .recording
        case .transcribing: return .transcribing
        case .idle, .inserted, .error: return .idle
        }
    }

    private func topToolbar(_ size: CGFloat) -> some View {
        let resting = ButtonWave.restingWidth(for: size)
        return GeometryReader { bar in
            ZStack(alignment: .trailing) {
                barControls(size)
                    .padding(.trailing, dictateStage == .idle ? resting + 8 : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                DictateButton(stage: dictateStage, level: viewModel.voiceLevel, time: formattedElapsed,
                              resting: !viewModel.suggestions.isEmpty,
                              fullWidth: max(resting, bar.size.width - 46), height: size,
                              fill: recordIdleFill, ink: recordIdleIcon, shadow: keyShadow) {
                    viewModel.toggleDictation()
                }
            }
            .frame(width: bar.size.width, height: bar.size.height)
        }
        .padding(.horizontal, 4)
        .animation(.easeOut(duration: 0.18), value: viewModel.phase)
        .animation(.easeOut(duration: 0.15), value: viewModel.canUndo)
    }

    private func barControls(_ size: CGFloat) -> some View {
        let k = size / Self.barSize
        return HStack(spacing: 8) {
            // Left: Cancel during recording, otherwise Settings Link to MarkoVox app
            if viewModel.isActivelyRecording {
                Button {
                    viewModel.cancelRecording()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16 * k, weight: .semibold))
                        .foregroundStyle(primaryInk)
                        .frame(width: 60, height: size)      // the whole gap between the edge and the open button
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, -14)
                .accessibilityLabel("Cancel recording")
            } else if viewModel.phase != .transcribing {
                settingsAppLink(size)
            }

            // Center / Right cluster adapts smoothly to state
            switch viewModel.phase {
            case .starting, .recording, .transcribing:
                Spacer(minLength: 0)        // the open button covers this

            case .error(let message, let recovery):
                errorBanner(message: message, recovery: recovery)

            case .idle where !viewModel.suggestions.isEmpty:
                suggestionBar(size)

            case .idle, .inserted:
                Spacer(minLength: 0)

                if case .inserted(_, let ms) = viewModel.phase, ms > 0 {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(primaryInk)
                            Text("\(ms)ms")
                                .font(.system(size: 14))
                                .monospacedDigit()
                                .fixedSize()
                                .foregroundStyle(secondaryInk)
                        }
                        Color.clear.frame(width: 0, height: 0)     // no room on narrow phones
                    }
                    .layoutPriority(1)
                    .transition(.opacity)

                    Spacer(minLength: 0)      // centred between the settings and undo buttons
                }

                // Undo button next to style picker
                Button {
                    viewModel.undoLastInsertion()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 15 * k, weight: .semibold))
                        .foregroundStyle(viewModel.canUndo ? primaryInk : secondaryInk.opacity(0.45))
                        .frame(width: 30 * k, height: 30 * k)
                        .background(GlassBackground())
                        .shadow(color: viewModel.canUndo ? keyShadow : .clear, radius: 0.5, x: 0, y: 1)
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.canUndo)
                .accessibilityLabel("Undo last dictation")

                // Style button: the letters show how the text will come out
                Button {
                    HapticFeedback.keyTap()
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                        showStyleMenu.toggle()
                    }
                } label: {
                    StyleLetters(style: viewModel.mode, size: 14 * k)
                        .foregroundStyle(primaryInk)
                        .frame(width: 42 * k, height: 30 * k)
                        .contentShape(Rectangle())
                    .modifier(LiquidGlassCapsule(fallbackFill: keyFill, fallbackShadow: keyShadow))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Style: \(viewModel.mode.title)")
                .accessibilityHint("Opens typing style menu")
            }
        }
    }

    private func suggestionBar(_ size: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(viewModel.suggestions.prefix(3).enumerated()), id: \.offset) { index, word in
                if index > 0 {
                    Divider().frame(height: 20)
                }
                Button {
                    viewModel.chooseSuggestion(word)
                } label: {
                    Text(word)
                        .font(.system(size: 16))
                        .foregroundStyle(primaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: size)
                        // Marked when space will swap the typed word for this one.
                        .background(word == viewModel.pendingFix ? primaryInk.opacity(0.16) : .clear,
                                    in: Capsule())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func settingsAppLink(_ size: CGFloat) -> some View {
        Group {
            if let settingsURL = URL(string: "\(AppGroup.urlScheme)://settings") {
                // SwiftUI Link uses Apple's extension-safe URL opener on iOS 18+;
                // simultaneous tap fallback also triggers extensionContext.open.
                Link(destination: settingsURL) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 19 * size / Self.barSize, weight: .medium))
                        .foregroundStyle(primaryInk)
                        .frame(width: 36, height: size, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Open MarkoVox Settings")
            } else {
                Button {
                    viewModel.openCompanionSettings()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 19 * size / Self.barSize, weight: .medium))
                        .foregroundStyle(primaryInk)
                        .frame(width: 44, height: size, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func errorBanner(message: String, recovery: KeyboardViewModel.RecoveryAction) -> some View {
        HStack(spacing: 6) {
            Text(message)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(primaryInk)
                .lineLimit(2)
                .minimumScaleFactor(0.85)

            Spacer(minLength: 2)

            if let page = recovery.appPage {
                if let url = URL(string: "\(AppGroup.urlScheme)://\(page)") {
                    Link(recovery == .openFallbackDictation ? "Use app" : "Fix", destination: url)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(recordIdleIcon)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(primaryInk, in: Capsule())
                }
            } else if recovery == .pasteKey {
                Button("Paste") { viewModel.performRecovery(.pasteKey) }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(recordIdleIcon)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(primaryInk, in: Capsule())
                    .buttonStyle(.plain)
            } else {
                Button {
                    viewModel.phase = .idle
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(secondaryInk)
                        .padding(6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 30)
        .frame(maxWidth: .infinity)
        .background(GlassBackground())
        .overlay(Capsule().stroke(primaryInk.opacity(0.45), lineWidth: 1))
    }

    /// The chosen style sits in a solid pill, like the shift key when it is on.
    private var styleDropdownMenu: some View {
        VStack(spacing: 0) {
            ForEach(TranscriptionMode.allCases) { style in
                let isSelected = viewModel.mode == style
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { viewModel.selectMode(style) }
                    // Long enough to see the pill land.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) { showStyleMenu = false }
                    }
                } label: {
                    HStack(spacing: 9) {
                        StyleLetters(style: style, size: 15.5)
                            .foregroundStyle(isSelected ? recordIdleIcon : secondaryInk)
                            .frame(width: 40, height: 28)
                            .background(Capsule().fill(recordIdleFill).opacity(isSelected ? 1 : 0))
                        Text(style.title)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(isSelected ? primaryInk : secondaryInk)
                            .lineLimit(1)
                            .fixedSize()
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 8)
                    .frame(height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(style.title)
                .accessibilityHint(style.shortHint)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
        .frame(width: 148)
        .modifier(LiquidGlassCard(cornerRadius: 20, colorScheme: colorScheme))
    }

    private var formattedElapsed: String {
        let mins = viewModel.elapsedSeconds / 60
        let secs = viewModel.elapsedSeconds % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

private struct LiquidGlassCapsule: ViewModifier {
    let fallbackFill: Color
    let fallbackShadow: Color

    func body(content: Content) -> some View {
        content.background(GlassBackground())
    }
}

private struct LiquidGlassCard: ViewModifier {
    let cornerRadius: CGFloat
    let colorScheme: ColorScheme

    func body(content: Content) -> some View {
        content
            .background(GlassBackground(cornerRadius: cornerRadius))
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.42 : 0.16), radius: 18, x: 0, y: 8)
    }
}


private extension KeyboardViewModel.RecoveryAction {
    /// The part of the app that fixes this problem, if there is one.
    var appPage: String? {
        switch self {
        case .openAppSettings: return "settings"
        case .openMicSetup: return "setup-mic"
        case .openKeyboardSetup: return "setup-keyboard"
        case .openFallbackDictation: return "dictate"
        default: return nil
        }
    }
}

/// "Aa." with a full stop, "Aa" without one, "aa" with no capitals.
private struct StyleLetters: View {
    let style: TranscriptionMode
    let size: CGFloat

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: size * 0.07) {
            Text(style == .veryCasual ? "aa" : "Aa").font(.system(size: size, weight: .semibold)).fixedSize()
            if style == .formal { Circle().frame(width: size * 0.25, height: size * 0.25) }     // bolder than a typed one
        }
        .accessibilityHidden(true)
    }
}
