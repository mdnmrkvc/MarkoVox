import AVFoundation
import SwiftUI

@MainActor
final class AppRouter: ObservableObject {
    enum HomeScreen: Hashable { case history }
    enum SettingsScreen: Hashable { case key, dictionary }

    @Published var homePath: [HomeScreen] = []
    @Published var settingsPath: [SettingsScreen] = []
    @Published var showSettings = false
    @Published var showFallbackDictation = false
    @Published var shouldPromptMicPermission = false
    @Published var showSetup: Bool

    private static let setupDone = "setupDone"

    init() {
        // Anyone already up and running skips it; Settings can bring it back.
        let ready = (SharedStore.shared.offlineMode || !SharedStore.shared.apiToken.isEmpty) && SetupCheck.micAllowed && SetupCheck.keyboardAdded
        if ready { UserDefaults.standard.set(true, forKey: Self.setupDone) }
        showSetup = !UserDefaults.standard.bool(forKey: Self.setupDone)
    }

    func finishSetup() {
        UserDefaults.standard.set(true, forKey: Self.setupDone)
        showSetup = false
    }

    func runSetup() {
        goHome()
        showSetup = true
    }

    func openSettings(_ screen: SettingsScreen? = nil) {
        settingsPath = screen.map { [$0] } ?? []
        showSettings = true
    }

    private func goHome() {
        showSettings = false
        homePath = []
    }

    func handleIncomingURL(_ url: URL) {
        guard url.scheme == AppGroup.urlScheme else { return }
        if showSetup {                                  // setup already covers the rest
            if url.host == "setup-keyboard" { SetupCheck.openKeyboardSettings() }
            return
        }
        switch url.host {
        case "settings":
            openSettings()
        case "history":
            showSettings = false
            homePath = [.history]
        case "dictionary":
            openSettings(.dictionary)
        case "setup-mic":
            goHome()
            shouldPromptMicPermission = true
        case "setup-keyboard":
            goHome()
            SetupCheck.openKeyboardSettings()
        case "dictate":
            let wait = showSettings ? 0.6 : 0        // let the settings sheet close first
            goHome()
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { self.showFallbackDictation = true }
        default:
            goHome()
        }
    }
}

@main
struct LocalWhisperApp: App {
    @StateObject private var router = AppRouter()

    var body: some Scene {
        WindowGroup {
            ContentView(router: router)
                .onOpenURL { url in
                    router.handleIncomingURL(url)
                }
        }
    }
}
