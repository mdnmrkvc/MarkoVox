import AVFoundation
import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var router: AppRouter
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        FlowHomeView(router: router)
        .tint(.primary)
        .sheet(isPresented: $router.showSettings) {
            SettingsView(router: router)
        }
        .sheet(isPresented: $router.showTryKeyboard) {
            NavigationStack {
                TryKeyboardView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                UserDefaults.standard.set(true, forKey: "triedKeyboard")
                                router.showTryKeyboard = false
                            }
                        }
                    }
            }
            .tint(.primary)
            .interactiveDismissDisabled()      // only Done closes it
        }
        .sheet(isPresented: $router.showFallbackDictation) {
            FallbackDictationSheet()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                SharedStore.shared.reload()
            }
        }
    }
}

/// Optional fallback recorder when opened via `markovox://dictate`.
/// Records natively with AVAudioEngine, transcribes with Groq, and stages the result
/// in the App Group so switching back inserts it automatically.
@MainActor
private struct FallbackDictationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var recorder = NativeAudioRecorder()
    @State private var streamSession: GroqSession?
    @State private var isRecording = false
    @State private var isTranscribing = false
    @State private var levels: [CGFloat] = Array(repeating: 0.08, count: 24)
    @State private var resultText = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer(minLength: 8)

                if !resultText.isEmpty {
                    VStack(spacing: 12) {
                        Text(resultText)
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        Text("Copied. Swipe back and it goes in for you.")
                            .font(.footnote)
                            .foregroundStyle(Mono.quiet)
                    }
                } else {
                    VoiceStrip(level: isRecording ? levels.last ?? 0 : 0, tint: .primary, murmur: !isRecording)
                        .frame(height: 130)
                        .padding(.horizontal, 24)

                    Text(statusText)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Mono.quiet)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(Mono.quiet)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Spacer()

                Button {
                    if isRecording {
                        stopAndTranscribe()
                    } else {
                        startRecording()
                    }
                } label: {
                    HStack(spacing: 11) {
                        if isRecording {
                            RoundedRectangle(cornerRadius: 4, style: .continuous).frame(width: 14, height: 14)
                        } else {
                            VoiceMark(width: 30)
                        }
                        Text(isRecording ? "Stop" : "Dictate")
                    }
                    .font(.system(size: 18, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 60)
                }
                .buttonStyle(MonoButtonStyle())
                .disabled(isTranscribing)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity)
            .background(Mono.background)
            .navigationTitle("Dictate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        recorder.cancelRecording()
                        dismiss()
                    }
                }
            }
            .onAppear {
                startRecording()
            }
            .onDisappear {
                recorder.cancelRecording()
            }
        }
    }

    private var statusText: String {
        if isTranscribing { return "Transcribing" }
        if isRecording { return "Listening" }
        return "Ready"
    }

    private func startRecording() {
        errorMessage = nil
        resultText = ""

        let store = SharedStore.shared
        let session = GroqSession(
            apiKey: store.apiToken,
            mode: store.mode,
            dictionary: store.dictionary,
            context: nil,
            smartSpacing: false,
            fixCorrections: store.fixCorrections
        )
        self.streamSession = session

        recorder.onPCMChunk = { chunk, level in
            var next = levels
            next.removeFirst()
            next.append(max(0.08, CGFloat(level)))
            levels = next
            Task { await session.appendPCMChunk(chunk) }
        }

        do {
            try recorder.startRecording()
            isRecording = true
            HapticFeedback.startListening()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func stopAndTranscribe() {
        let (pcm, duration) = recorder.stopRecording()
        isRecording = false
        isTranscribing = true
        HapticFeedback.stopListening()

        let activeSession = streamSession
        streamSession = nil

        Task {
            do {
                guard let activeSession else { return }
                let response = try await activeSession.finish(fallbackPCM: pcm)
                let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
                UIPasteboard.general.string = text
                SharedStore.shared.setPendingHandoffText(text)
                SharedStore.shared.appendHistory(
                    DictationRecord(
                        text: text,
                        rawText: response.rawText,
                        durationSeconds: max(duration, response.durationSeconds),
                        inferenceMs: response.inferenceMs,
                        mode: SharedStore.shared.mode,
                        source: "App Handoff"
                    )
                )
                resultText = text
                isTranscribing = false
                HapticFeedback.inserted()
            } catch {
                errorMessage = error.localizedDescription
                isTranscribing = false
                HapticFeedback.error()
            }
        }
    }
}
