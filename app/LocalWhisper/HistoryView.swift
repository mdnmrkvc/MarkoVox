import SwiftUI
import UIKit

@MainActor
struct HistoryView: View {
    @ObservedObject private var store = SharedStore.shared
    @State private var searchText = ""
    @State private var copiedId: UUID?
    @State private var expandedRawIds: Set<UUID> = []
    @State private var confirmClear = false

    private var filtered: [DictationRecord] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return store.history }
        return store.history.filter { $0.text.lowercased().contains(q) || $0.rawText.lowercased().contains(q) }
    }

    var body: some View {
        Group {
            if filtered.isEmpty {
                EmptyState(title: store.history.isEmpty ? "No dictations yet" : "No matches",
                           message: store.history.isEmpty ? "They show up here." : "Try a different word.")
            } else {
                List {
                    ForEach(filtered) { record in
                        row(record)
                            .listRowBackground(Mono.background)
                            .listRowSeparatorTint(Mono.line)
                            .listRowInsets(EdgeInsets(top: 12, leading: 24, bottom: 12, trailing: 24))
                    }
                    .onDelete { offsets in
                        let ids = Set(offsets.map { filtered[$0].id })
                        store.history.removeAll { ids.contains($0.id) }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Mono.background)
            }
        }
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search dictations")
        .toolbar {
            if !store.history.isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Clear") { confirmClear = true }
                }
            }
        }
        .confirmationDialog("Delete all dictations?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) { store.clearHistory() }
        }
        .onAppear { store.reload() }
    }

    private func row(_ record: DictationRecord) -> some View {
        Button { copy(record) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(record.text)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                if expandedRawIds.contains(record.id) {
                    Text(record.rawText)
                        .font(.footnote)
                        .foregroundStyle(Mono.quiet)
                        .multilineTextAlignment(.leading)
                }
                Text(copiedId == record.id ? "Copied" : record.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.footnote)
                    .foregroundStyle(Mono.quiet)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(RowStyle())
        .accessibilityHint("Copies the text")
        .contextMenu {
            Button("Copy") { copy(record) }
            if record.rawText != record.text {
                Button(expandedRawIds.contains(record.id) ? "Hide original" : "Show original") {
                    if expandedRawIds.remove(record.id) == nil { expandedRawIds.insert(record.id) }
                }
            }
            Button("Delete", role: .destructive) { store.history.removeAll { $0.id == record.id } }
        }
    }

    private func copy(_ record: DictationRecord) {
        UIPasteboard.general.string = record.text
        HapticFeedback.keyTap()
        copiedId = record.id
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if copiedId == record.id { copiedId = nil }
        }
    }
}
