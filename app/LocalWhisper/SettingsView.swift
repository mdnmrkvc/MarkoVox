import SwiftUI
import UIKit

@MainActor
struct SettingsView: View {
    @ObservedObject var router: AppRouter
    @ObservedObject private var store = SharedStore.shared
    @Environment(\.scenePhase) private var scenePhase

    private enum Tab: String, CaseIterable { case dictation = "Dictation", typing = "Typing", setup = "Setup" }
    @State private var tab: Tab = .dictation
    @State private var keyStatus = ""
    @State private var micAllowed = false
    @State private var keyboardAdded = false
    @State private var testText = ""
    @FocusState private var testing: Bool

    var body: some View {
        NavigationStack(path: $router.settingsPath) {
            VStack(spacing: 0) {
                header
                GeometryReader { geo in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            tabs.padding(.top, 14)
                            rows.padding(.top, 26)
                            if tab == .typing { testKeyboard.padding(.top, 32) }
                            Spacer(minLength: 48)
                            credit
                        }
                        .toggleStyle(MonoToggleStyle())
                        .frame(minHeight: geo.size.height)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .padding(.horizontal, 24)
            .background(Mono.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AppRouter.SettingsScreen.self) { screen in
                switch screen {
                case .key: KeyView()
                case .dictionary: DictionaryView()
                }
            }
        }
        .tint(.primary)
        .onAppear {
            if router.settingsPath.last == .key { tab = .setup }
            refresh()
        }
        .onChange(of: scenePhase) { if $0 == .active { refresh() } }
        .task(id: store.apiToken) { await checkKey() }
    }

    private var header: some View {
        HStack {
            Text("Settings").accessibilityAddTraits(.isHeader)
            Spacer()
            Button { router.showSettings = false } label: { Text("Done").frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
                .buttonStyle(RowStyle())
        }
        .font(.body.weight(.semibold))
        .frame(minHeight: 52)
        .padding(.top, 8)
    }

    /// The same big names as the styles on the home screen.
    private var tabs: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { item in
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { tab = item }
                    HapticFeedback.keyTap()
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 32, weight: .bold))
                        .tracking(-0.6)
                        .foregroundStyle(Color.primary.opacity(tab == item ? 1 : 0.45))
                        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                }
                .buttonStyle(RowStyle())
                .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Mono.line).frame(height: 1)
            switch tab {
            case .dictation:
                link("Dictionary", store.dictionary.count == 1 ? "1 word" : "\(store.dictionary.count) words") { router.settingsPath.append(.dictionary) }
                Toggle("Fix spoken corrections", isOn: $store.fixCorrections).flatRow()
                Toggle("Space after dictation", isOn: $store.autoTrailingSpace).flatRow()
                Toggle("Match spacing and capitals", isOn: $store.smartSpacing).flatRow()
                Toggle("Keep mic ready", isOn: $store.prewarmWebView).flatRow()
            case .typing:
                Toggle("Auto-correct", isOn: $store.autoCorrect).flatRow()
                Toggle("Haptics", isOn: $store.enableHaptics).flatRow()
            case .setup:
                link("Groq key", keyStatus) { router.settingsPath.append(.key) }
                link("Microphone", micAllowed ? "On" : "Off") { openMic() }
                link("Keyboard", keyboardAdded ? "On" : "Off") { SetupCheck.openKeyboardSettings() }
                link("Run setup again", "") { router.runSetup() }
            }
        }
        .transaction { $0.animation = nil }
    }

    /// Somewhere to try the keyboard and these switches without leaving the app.
    private var testKeyboard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Test keyboard").font(.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                if !testText.isEmpty {
                    Button { testText = "" } label: { Text("Clear").frame(minWidth: 44, minHeight: 32, alignment: .trailing) }
                        .buttonStyle(RowStyle())
                }
                if testing {
                    Button { testing = false } label: { Text("Hide").frame(minWidth: 44, minHeight: 32, alignment: .trailing) }
                        .buttonStyle(RowStyle())
                }
            }
            .frame(minHeight: 32)
            TextField("Type here", text: $testText, axis: .vertical)
                .focused($testing)
                .lineLimit(4...8)
                .padding(14)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Mono.line, lineWidth: 1))
                .contentShape(Rectangle())
                .onTapGesture { testing = true }
            Text("Hold the globe key to switch to MarkoVox.")
                .font(.footnote)
                .foregroundStyle(Mono.quiet)
        }
    }

    private var credit: some View {
        VStack(spacing: 3) {
            Text("Made by Medin Markovic 2027")
            Text("Version \(info("CFBundleShortVersionString")), build \(info("CFBundleVersion"))")
            if tab == .setup, !store.lastDiagnostic.isEmpty {
                Text(store.lastDiagnostic).font(.caption2).multilineTextAlignment(.center).padding(.top, 10)
            }
        }
        .font(.footnote)
        .foregroundStyle(Mono.quiet)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 20)
    }

    private func info(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }

    private func link(_ title: String, _ value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title).foregroundStyle(Color.primary)
                Spacer(minLength: 12)
                Text(value).foregroundStyle(Mono.quiet)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Mono.quiet)
                    .accessibilityHidden(true)
            }
            .flatRow()
        }
        .buttonStyle(RowStyle())
    }

    private func refresh() {
        micAllowed = SetupCheck.micAllowed
        keyboardAdded = SetupCheck.keyboardAdded
    }

    private func openMic() {
        if micAllowed { return SetupCheck.openSystemSettings() }
        Task {
            micAllowed = await SetupCheck.requestMic()
            if !micAllowed { SetupCheck.openSystemSettings() }
        }
    }

    private func checkKey() async {
        guard !store.apiToken.isEmpty else {
            keyStatus = "Add"
            return
        }
        keyStatus = "Added"
        try? await Task.sleep(for: .seconds(0.4))        // skip half-typed keys
        guard !Task.isCancelled else { return }
        do {
            _ = try await GroqClient.checkKey(store.apiToken)
            keyStatus = "Works"
        } catch {
            if !Task.isCancelled { keyStatus = "Check it" }
        }
    }
}

@MainActor
private struct KeyView: View {
    @ObservedObject private var store = SharedStore.shared
    @State private var result: String?
    @State private var isTesting = false
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SecureField("gsk_…", text: $store.apiToken)
                    // Also takes what "Copy key for keyboard" puts on the clipboard.
                    .onChange(of: store.apiToken) { if !$0.hasPrefix("gsk_") { store.applySetup($0) } }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .flatRow()
                Button { Task { await test() } } label: {
                    HStack {
                        Text("Test key")
                        Spacer(minLength: 12)
                        if isTesting {
                            ProgressView()
                        } else if let result {
                            Text(result).font(.footnote).foregroundStyle(Mono.quiet).multilineTextAlignment(.trailing)
                        }
                    }
                    .flatRow()
                }
                .buttonStyle(RowStyle())
                .disabled(isTesting)
                Button {
                    UIPasteboard.general.setItems(
                        [["public.utf8-plain-text": store.setupString]],
                        options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(180)]
                    )
                    copied = true
                } label: {
                    HStack {
                        Text("Copy key for keyboard")
                        Spacer(minLength: 12)
                        if copied { Text("Copied").foregroundStyle(Mono.quiet) }
                    }
                    .flatRow()
                }
                .buttonStyle(RowStyle())
                .disabled(store.apiToken.isEmpty)

                Text("Recordings go to Groq to be transcribed. "
                     + (store.isAppGroupActive
                        ? "The keyboard uses this key on its own."
                        : "The keyboard can't read this key by itself on your install. Copy it here, then tap Paste on the keyboard."))
                    .font(.footnote)
                    .foregroundStyle(Mono.quiet)
                    .padding(.top, 16)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
        }
        .background(Mono.background)
        .navigationTitle("Groq key")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func test() async {
        isTesting = true
        defer { isTesting = false }
        do {
            let ms = try await GroqClient.checkKey(store.apiToken)
            result = "Works, \(Int(ms.rounded()))ms"
        } catch {
            result = error.localizedDescription
        }
    }
}
