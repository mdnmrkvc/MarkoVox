import SwiftUI
import UIKit

/// Lets keys make the system click when Keyboard Feedback > Sound is on.
extension UIInputView: UIInputViewAudioFeedback {
    public var enableInputClicksWhenVisible: Bool { true }
}

final class KeyboardViewController: UIInputViewController {
    private let viewModel = KeyboardViewModel()
    private var hostingController: UIHostingController<KeyboardRootView>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        wireViewModelCallbacks()

        let rootView = KeyboardRootView(viewModel: viewModel) { [weak self] button, event in
            self?.handleInputModeList(from: button, with: event)
        }
        let host = UIHostingController(rootView: rootView)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false

        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            // iOS can briefly hand over a taller or shorter box than asked for. The keys keep their
            // own size and stay on the bottom edge instead of stretching or floating with it.
            host.view.heightAnchor.constraint(equalToConstant: KeyboardRootView.height),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)
        self.hostingController = host

        inputView?.allowsSelfSizing = true
        let hc = view.heightAnchor.constraint(equalToConstant: KeyboardRootView.height)
        hc.priority = UILayoutPriority(999)
        hc.isActive = true

        // Attach the 1x1 invisible WKWebView directly to the keyboard's root UIView
        viewModel.hasFullAccess = hasFullAccess
        viewModel.attachRecorder(to: view)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        hasDictationKey = true
        readField()
        let numeric: [UIKeyboardType] = [.numberPad, .decimalPad, .phonePad, .numbersAndPunctuation, .asciiCapableNumberPad]
        defer { if numeric.contains(textDocumentProxy.keyboardType ?? .default) { viewModel.page = .numbers } }
        viewModel.handleAppear(
            hasFullAccess: hasFullAccess,
            needsInputModeSwitchKey: needsInputModeSwitchKey
        )
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // iOS only takes this once the keyboard is connected to the field, so it is set again here.
        hasDictationKey = false
        hasDictationKey = true
        viewModel.attachRecorder(to: view)
        // Stop the system's edge gestures from holding back touches on the outer keys.
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
        requestSupplementaryLexicon { [weak self] lexicon in
            let words = lexicon.entries.flatMap { $0.documentText.split(separator: " ").map(String.init) }
            Task { @MainActor [weak self] in self?.viewModel.addPersonalWords(words) }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        viewModel.handleDisappear()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        viewModel.handleMemoryWarning()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        readField()
        viewModel.updateAutoShift()
    }

    /// Match the keyboard to the field: capitals, correction, return key and email keys.
    private func readField() {
        let proxy = textDocumentProxy
        let literal: [UIKeyboardType] = [.URL, .emailAddress, .webSearch, .numberPad, .phonePad, .decimalPad]
        viewModel.allowsCorrection = proxy.autocorrectionType != .no && !literal.contains(proxy.keyboardType ?? .default)
        viewModel.autocapitalization = proxy.autocapitalizationType ?? .sentences
        let title: String?
        switch proxy.returnKeyType ?? .default {
        case .go: title = "go"
        case .search, .google, .yahoo: title = "search"
        case .send: title = "send"
        case .next: title = "next"
        case .done: title = "done"
        case .join: title = "join"
        case .route: title = "route"
        case .continue: title = "continue"
        default: title = nil
        }
        if viewModel.returnTitle != title { viewModel.returnTitle = title }
        let extra: [String]
        switch proxy.keyboardType ?? .default {
        case .emailAddress: extra = ["@", "."]
        case .URL: extra = ["/", "."]
        default: extra = []
        }
        if viewModel.extraKeys != extra { viewModel.extraKeys = extra }
    }

    private func wireViewModelCallbacks() {
        viewModel.onMoveCursor = { [weak self] steps in
            self?.textDocumentProxy.adjustTextPosition(byCharacterOffset: steps)
        }

        viewModel.onInsertText = { [weak self] text in
            self?.textDocumentProxy.insertText(text)
        }

        viewModel.onDeleteBackward = { [weak self] count in
            guard let proxy = self?.textDocumentProxy else { return }
            for _ in 0..<max(0, count) {
                proxy.deleteBackward()
            }
        }

        viewModel.onContextBeforeCursor = { [weak self] in
            self?.textDocumentProxy.documentContextBeforeInput
        }

        viewModel.onContextAfterCursor = { [weak self] in
            self?.textDocumentProxy.documentContextAfterInput
        }

        viewModel.onAdvanceKeyboard = { [weak self] in
            self?.advanceToNextInputMode()
        }

        viewModel.onOpenURL = { [weak self] url in
            self?.openURLFromExtension(url)
        }
    }

    /// Opens a custom URL scheme in the containing app safely on iOS 18+ under APPLICATION_EXTENSION_API_ONLY.
    private func openURLFromExtension(_ url: URL) {
        // 1. Official NSExtensionContext opener (works cleanly for parent app custom schemes on iOS 18+)
        if let context = extensionContext {
            context.open(url) { [weak self] success in
                if !success {
                    Task { @MainActor in
                        self?.openURLViaResponderChain(url)
                    }
                }
            }
            return
        }
        openURLViaResponderChain(url)
    }

    private func openURLViaResponderChain(_ url: URL) {
        let modernSelector = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let current = responder {
            if current.responds(to: modernSelector),
               let imp = class_getMethodImplementation(type(of: current), modernSelector) {
                typealias OpenURLFn = @convention(c) (
                    AnyObject,
                    Selector,
                    NSURL,
                    NSDictionary,
                    (@convention(block) (Bool) -> Void)?
                ) -> Void
                let fn = unsafeBitCast(imp, to: OpenURLFn.self)
                fn(current, modernSelector, url as NSURL, [:], nil)
                return
            }
            responder = current.next
        }
    }
}
