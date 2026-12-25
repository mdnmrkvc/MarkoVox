import SwiftUI
import UIKit

@MainActor
struct KeyboardRootView: View {
    /// 235 points makes the whole panel as tall as the Apple keyboard with its suggestion bar.
    static let height: CGFloat = 235
    private static let keysHeight: CGFloat = 190
    private static let maxHeight: CGFloat = 320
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

    private var modifierFill: Color {
        colorScheme == .dark
            ? Color(white: 0.17)
            : Color(white: 0.915)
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
            // Some apps give extra height; the bar centres in it. The limit only catches the
            // full-screen box iOS can hand over for a moment while opening.
            let height = min(space.size.height, Self.maxHeight)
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
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                // Centred in whatever is left between the top edge and the keys.
                topToolbar
                    .frame(height: 32)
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
                    .padding(.top, barSpace / 2 + 20)      // just under the bar
                    .padding(.trailing, 54)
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

    private var topToolbar: some View {
        HStack(spacing: 8) {
            // Left: Cancel during recording, otherwise Settings Link to MarkoVox app
            if viewModel.isActivelyRecording {
                Button {
                    viewModel.cancelRecording()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(primaryInk)
                        .frame(width: 44, height: 32, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancel recording")
            } else {
                settingsAppLink
            }

            // Center / Right cluster adapts smoothly to state
            switch viewModel.phase {
            case .starting:
                startingMicPill
                recordToggleButton

            case .recording:
                recordingPill
                recordToggleButton

            case .transcribing:
                transcribingPill
                recordToggleButton

            case .error(let message, let recovery):
                errorBanner(message: message, recovery: recovery)
                recordToggleButton

            case .idle where !viewModel.suggestions.isEmpty:
                suggestionBar
                recordToggleButton

            case .idle, .inserted:
                Spacer(minLength: 4)

                if case .inserted(_, let ms) = viewModel.phase, ms > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(primaryInk)
                        Text("\(ms)ms")
                            .font(.system(size: 14))
                            .monospacedDigit()
                            .foregroundStyle(secondaryInk)
                    }
                    .transition(.opacity)

                    Spacer(minLength: 4)      // centred between the settings and undo buttons
                }

                // Undo button next to style picker
                Button {
                    viewModel.undoLastInsertion()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(viewModel.canUndo ? primaryInk : secondaryInk.opacity(0.45))
                        .frame(width: 30, height: 30)
                        .background(GlassBackground())
                        .shadow(color: viewModel.canUndo ? keyShadow : .clear, radius: 0.5, x: 0, y: 1)
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.canUndo)
                .accessibilityLabel("Undo last dictation")

                // Style picker pill ("Formal" / "Casual" / "lowercase") — opens Liquid Glass dropdown
                Button {
                    HapticFeedback.keyTap()
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                        showStyleMenu.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(viewModel.mode.title)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(primaryInk)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(secondaryInk)
                            .rotationEffect(.degrees(showStyleMenu ? 180 : 0))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .modifier(LiquidGlassCapsule(fallbackFill: keyFill, fallbackShadow: keyShadow))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Style: \(viewModel.mode.title)")
                .accessibilityHint("Opens typing style menu")

                recordToggleButton
            }
        }
        .padding(.horizontal, 4)
        .animation(.easeOut(duration: 0.18), value: viewModel.phase)
        .animation(.easeOut(duration: 0.15), value: viewModel.canUndo)
    }

    private var suggestionBar: some View {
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
                        .frame(maxWidth: .infinity, minHeight: 32)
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

    private var settingsAppLink: some View {
        Group {
            if let settingsURL = URL(string: "\(AppGroup.urlScheme)://settings") {
                // SwiftUI Link uses Apple's extension-safe URL opener on iOS 18+;
                // simultaneous tap fallback also triggers extensionContext.open.
                Link(destination: settingsURL) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(primaryInk)
                        .frame(width: 44, height: 32, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Open MarkoVox Settings")
            } else {
                Button {
                    viewModel.openCompanionSettings()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(primaryInk)
                        .frame(width: 44, height: 32, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var recordToggleButton: some View {
        let isLiveRecording = viewModel.phase == .recording
        let isBusy = viewModel.phase == .starting || viewModel.phase == .transcribing

        return Button {
            viewModel.toggleDictation()
        } label: {
            ZStack {
                Circle()
                    .fill(viewModel.phase == .starting ? modifierFill : recordIdleFill)
                    .frame(width: 32, height: 32)
                    .shadow(
                        color: isLiveRecording ? primaryInk.opacity(0.35) : keyShadow,
                        radius: isLiveRecording ? 6 : 1,
                        x: 0,
                        y: 1
                    )

                if isBusy {
                    ProgressView()
                        .tint(viewModel.phase == .starting ? primaryInk : recordIdleIcon)
                        .scaleEffect(0.85)
                } else if isLiveRecording {
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(recordIdleIcon)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(recordIdleIcon)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(viewModel.phase == .transcribing)
        .accessibilityLabel(isLiveRecording ? "Stop dictation" : (viewModel.phase == .starting ? "Starting microphone" : "Start dictation"))
    }

    private var startingMicPill: some View { busyLines("Starting") }

    private var recordingPill: some View {
        HStack(spacing: 10) {
            VoiceStrip(level: viewModel.voiceLevel, tint: primaryInk)
            Text(formattedElapsed)
                .font(.system(size: 14))
                .monospacedDigit()
                .foregroundStyle(secondaryInk)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
    }

    private var transcribingPill: some View { busyLines("Transcribing") }

    /// The voice lines at a gentle ripple, with what is happening beside them.
    private func busyLines(_ label: String) -> some View {
        HStack(spacing: 10) {
            VoiceStrip(level: 0, tint: primaryInk, murmur: true)
            Text(label)
                .font(.system(size: 14))
                .foregroundStyle(secondaryInk)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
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

    private var styleDropdownMenu: some View {
        VStack(spacing: 2) {
            ForEach(Array(TranscriptionMode.allCases.enumerated()), id: \.element.id) { index, style in
                let isSelected = viewModel.mode == style
                Button {
                    viewModel.selectMode(style)
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                        showStyleMenu = false
                    }
                } label: {
                    HStack(spacing: 10) {
                        Group {
                            if style == .veryCasual {
                                Text("abc").font(.system(size: 13, weight: .semibold))
                            } else {
                                Image(systemName: style.symbolName).font(.system(size: 14, weight: .semibold))
                            }
                        }
                        .foregroundStyle(isSelected ? primaryInk : secondaryInk)
                        .frame(width: 26)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(style.title)
                                .font(.system(size: 15, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(primaryInk)
                            Text(style.shortHint)
                                .font(.system(size: 11, weight: .regular))
                                .foregroundStyle(secondaryInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }

                        Spacer(minLength: 6)

                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(primaryInk)
                        }
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(
                        isSelected
                            ? (colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.06))
                            : Color.clear,
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if index < TranscriptionMode.allCases.count - 1 {
                    Divider()
                        .opacity(0.35)
                        .padding(.horizontal, 12)
                }
            }
        }
        .padding(6)
        .frame(width: 218)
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
