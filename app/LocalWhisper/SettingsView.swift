import SwiftUI
import UIKit

@MainActor
struct SettingsView: View {
    @ObservedObject var router: AppRouter
    @ObservedObject private var store = SharedStore.shared
    @State private var keyboardInstalled = false

    var body: some View {
        NavigationStack(path: $router.settingsPath) {
            ScrollView {
                VStack(spacing: 0) {
                    link("Groq key", store.apiToken.isEmpty ? "Add" : "Added", .key)
                    link("Dictionary", store.dictionary.count == 1 ? "1 word" : "\(store.dictionary.count) words", .dictionary)
                    Toggle("Fix spoken corrections", isOn: $store.fixCorrections).flatRow()
                    Toggle("Auto-correct", isOn: $store.autoCorrect).flatRow()
                    Toggle("Match spacing and capitals", isOn: $store.smartSpacing).flatRow()
                    Toggle("Space after dictation", isOn: $store.autoTrailingSpace).flatRow()
                    Toggle("Haptics", isOn: $store.enableHaptics).flatRow()
                    Toggle("Keep mic ready", isOn: $store.prewarmWebView).flatRow()
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        row("Keyboard setup", keyboardInstalled ? "Done" : "Open")
                    }
                    .buttonStyle(RowStyle())
                    link("Try the keyboard", "", .tryKeyboard)

                    Group {
                    Text("Made by Medin Markovic\n2027")
                        .font(.footnote)
                        .lineSpacing(3)
                        .foregroundStyle(Mono.quiet)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 76)
                        .padding(.bottom, 24)

                    if !store.lastDiagnostic.isEmpty {
                        Text(store.lastDiagnostic)
                            .font(.caption2)
                            .foregroundStyle(Mono.quiet)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 20)
                    }
                    }
                }
                .toggleStyle(MonoToggleStyle())
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
            }
            .background(Mono.background)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { router.showSettings = false }
                }
            }
            .navigationDestination(for: AppRouter.SettingsScreen.self) { screen in
                switch screen {
                case .key: KeyView()
                case .dictionary: DictionaryView()
                case .tryKeyboard: TryKeyboardView()
                }
            }
        }
        .tint(.primary)
        .onAppear {
            keyboardInstalled = UITextInputMode.activeInputModes.contains { mode in
                (mode.value(forKey: "identifier") as? String)?.contains(AppGroup.keyboardBundleIdentifier) == true
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Color.primary)
            Spacer(minLength: 12)
            Text(value).foregroundStyle(Mono.quiet)
        }
        .flatRow()
        .contentShape(Rectangle())
    }

    private func link(_ title: String, _ value: String, _ screen: AppRouter.SettingsScreen) -> some View {
        Button { router.settingsPath.append(screen) } label: { row(title, value) }
            .buttonStyle(RowStyle())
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
