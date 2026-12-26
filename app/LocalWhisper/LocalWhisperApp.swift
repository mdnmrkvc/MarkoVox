import AVFoundation
import SwiftUI

@MainActor
final class AppRouter: ObservableObject {
    enum HomeScreen: Hashable { case history }
    enum SettingsScreen: Hashable { case key, dictionary, tryKeyboard }

    @Published var homePath: [HomeScreen] = []
    @Published var settingsPath: [SettingsScreen] = []
    @Published var showSettings = false
    @Published var showFallbackDictation = false
    @Published var shouldPromptMicPermission = false
    @Published var showTryKeyboard = false

    func openSettings(_ screen: SettingsScreen? = nil) {
        showTryKeyboard = false
        settingsPath = screen.map { [$0] } ?? []
        showSettings = true
    }

    private func goHome() {
        showSettings = false
        showTryKeyboard = false
        homePath = []
    }

    func handleIncomingURL(_ url: URL) {
        guard url.scheme == AppGroup.urlScheme else { return }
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
            if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(settingsURL)
            }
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
