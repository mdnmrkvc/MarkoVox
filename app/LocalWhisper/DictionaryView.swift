import SwiftUI

@MainActor
struct DictionaryView: View {
    @ObservedObject private var store = SharedStore.shared

    @State private var showingEditor = false
    @State private var editingEntryId: String?
    @State private var draftSpoken = ""
    @State private var draftReplacement = ""
    @State private var draftCaseSensitive = false

    var body: some View {
        Group {
            Group {
                if store.dictionary.isEmpty {
                    EmptyState(
                        title: "No words yet",
                        message: "Add names and jargon so they come out right."
                    )
                } else {
                    List {
                        Section {
                            ForEach(store.dictionary) { entry in
                                Button {
                                    beginEdit(entry)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(entry.replacement)
                                                .font(.body)
                                                .foregroundStyle(.primary)
                                            Text("Hears “\(entry.spoken)”")
                                                .font(.footnote)
                                                .foregroundStyle(Mono.quiet)
                                        }
                                        Spacer()
                                        if entry.caseSensitive {
                                            Text("Aa")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(Mono.quiet)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.secondary.opacity(0.15), in: Capsule())
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(RowStyle())
                                .listRowBackground(Mono.background)
                                .listRowSeparatorTint(Mono.line)
                                .listRowInsets(EdgeInsets(top: 10, leading: 24, bottom: 10, trailing: 24))
                            }
                            .onDelete { offsets in
                                deleteEntries(at: offsets)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(Mono.background)
                }
            }
            .navigationTitle("Dictionary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        editingEntryId = nil
                        draftSpoken = ""
                        draftReplacement = ""
                        draftCaseSensitive = false
                        showingEditor = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add word")
                }
            }
            .sheet(isPresented: $showingEditor) {
                NavigationStack {
                    VStack(spacing: 0) {
                        TextField("When I say", text: $draftSpoken)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .flatRow()
                        TextField("Write", text: $draftReplacement)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .flatRow()
                        Toggle("Match capitals exactly", isOn: $draftCaseSensitive)
                            .toggleStyle(MonoToggleStyle())
                            .flatRow()
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 24)
                    .background(Mono.background)
                    .navigationTitle(editingEntryId == nil ? "New word" : "Edit word")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showingEditor = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                saveDraft()
                            }
                            .disabled(
                                draftSpoken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                draftReplacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            )
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
    }

    private func beginEdit(_ entry: DictionaryEntry) {
        editingEntryId = entry.id
        draftSpoken = entry.spoken
        draftReplacement = entry.replacement
        draftCaseSensitive = entry.caseSensitive
        showingEditor = true
    }

    private func saveDraft() {
        let spoken = draftSpoken.trimmingCharacters(in: .whitespacesAndNewlines)
        let replacement = draftReplacement.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !spoken.isEmpty, !replacement.isEmpty else { return }

        let entry = DictionaryEntry(
            id: editingEntryId ?? UUID().uuidString.lowercased(),
            spoken: spoken,
            replacement: replacement,
            caseSensitive: draftCaseSensitive
        )

        var next = store.dictionary
        if let idx = next.firstIndex(where: { $0.id == entry.id || $0.spoken.lowercased() == entry.spoken.lowercased() }) {
            next[idx] = entry
        } else {
            next.append(entry)
        }
        store.dictionary = next
        showingEditor = false
    }

    private func deleteEntries(at offsets: IndexSet) {
        var next = store.dictionary
        for idx in offsets.sorted(by: >) where next.indices.contains(idx) {
            next.remove(at: idx)
        }
        store.dictionary = next
    }
}
