import SwiftUI

/// Somewhere to use the keyboard right after adding it. It stays until you say you're done.
@MainActor
struct TryKeyboardView: View {
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Hold the globe key and choose MarkoVox. Then type, swipe, or tap the mic and talk.")
            Text("The mic needs Allow Full Access, in Settings > General > Keyboard > Keyboards > MarkoVox.")
                .font(.footnote)
                .foregroundStyle(Mono.quiet)
            TextEditor(text: $text)
                .focused($typing)
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(minHeight: 110)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.25)))
                .accessibilityLabel("Practice text")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Mono.background)
        .navigationTitle("Try your keyboard")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            try? await Task.sleep(for: .seconds(0.6))      // after the screen has slid in
            typing = true
        }
    }
}
