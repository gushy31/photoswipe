import SwiftUI

struct StatsAndFilterSheet: View {
    @EnvironmentObject private var library: PhotoLibraryManager
    @Environment(\.dismiss) private var dismiss
    @State private var showResetAlert = false

    var body: some View {
        NavigationStack {
            List {
                Section("Progress") {
                    StatRow(title: "Unreviewed", value: library.unreviewedCount, icon: "rectangle.stack", color: .blue)
                    StatRow(title: "Kept", value: library.keptCount, icon: "checkmark.circle.fill", color: .green)
                    StatRow(title: "Decide Later", value: library.laterCount, icon: "clock.arrow.circlepath", color: .orange)
                    StatRow(title: "Queued for Trash", value: library.trashCount, icon: "trash.fill", color: .red)
                }

                Section("Sort Deck") {
                    ForEach(PhotoBucketFilter.allCases) { filter in
                        Button {
                            library.activeFilter = filter
                            dismiss()
                        } label: {
                            HStack {
                                Label(filter.rawValue, systemImage: filter.systemImage)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if library.activeFilter == filter {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                    }

                    Toggle("Newest Photos First", isOn: $library.sortNewestFirst)
                }

                Section {
                    Button(role: .destructive) {
                        showResetAlert = true
                    } label: {
                        Label("Reset Keep & Decide Later History", systemImage: "arrow.counterclockwise")
                    }
                } footer: {
                    Text("This only resets your local sorting progress inside PhotoSwipe. Photos in your Trash Queue stay queued, and nothing is deleted from your iPhone.")
                }
            }
            .navigationTitle("Sorting Options")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Reset Sorting History?", isPresented: $showResetAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Reset", role: .destructive) {
                    library.clearSavedDecisions(keepingTrash: true)
                    dismiss()
                }
            } message: {
                Text("All kept and decide-later photos will return to the To Sort deck.")
            }
        }
    }
}

private struct StatRow: View {
    let title: String
    let value: Int
    let icon: String
    let color: Color

    var body: some View {
        HStack {
            Label(title, systemImage: icon)
                .foregroundStyle(color)
            Spacer()
            Text("\(value)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(.primary)
        }
    }
}
