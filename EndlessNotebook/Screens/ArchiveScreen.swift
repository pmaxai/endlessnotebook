import SwiftUI

/// Finished notes, most recently cut first.
struct ArchiveScreen: View {
    @EnvironmentObject private var store: NotebookStore
    @State private var noteToDelete: Note?

    var body: some View {
        Group {
            if store.archivedNotes.isEmpty {
                ContentUnavailableView(
                    "No finished notes yet",
                    systemImage: "scissors",
                    description: Text("Tap the scissors on your page to finish a note. It will appear here.")
                )
            } else {
                List {
                    ForEach(store.archivedNotes) { note in
                        NavigationLink(value: Route.note(note.id)) {
                            ArchiveRow(note: note)
                        }
                        .swipeActions(edge: .trailing) {
                            Button {
                                noteToDelete = note
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Notes")
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            "Delete this note?",
            isPresented: Binding(
                get: { noteToDelete != nil },
                set: { if !$0 { noteToDelete = nil } }
            ),
            presenting: noteToDelete
        ) { note in
            Button("Delete", role: .destructive) {
                store.delete(noteID: note.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Its handwriting, text and photos are removed. This cannot be undone.")
        }
    }
}

/// Preview, title and date range of one finished note.
struct ArchiveRow: View {
    let note: Note
    @EnvironmentObject private var store: NotebookStore
    @State private var thumbnail: UIImage?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color.white
                }
            }
            .frame(width: 88, height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color(uiColor: .separator), lineWidth: 0.5)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(note.displayTitle)
                    .font(.headline)
                    .lineLimit(1)
                Text(note.dateRangeText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
        .task(id: note.updatedAt) {
            thumbnail = store.thumbnail(for: note)
        }
    }
}
