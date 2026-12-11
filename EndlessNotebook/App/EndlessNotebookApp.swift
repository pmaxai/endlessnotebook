import SwiftUI

@main
struct EndlessNotebookApp: App {
    @StateObject private var store = NotebookStore.makeDefault()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}

/// Places reachable from the current note.
enum Route: Hashable {
    case archive
    case note(UUID)
}

struct RootView: View {
    @EnvironmentObject private var store: NotebookStore

    var body: some View {
        NavigationStack {
            NotePageScreen(noteID: store.currentNoteID, isCurrent: true, store: store)
                .id(store.currentNoteID)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .archive:
                        ArchiveScreen()
                    case .note(let id):
                        NotePageScreen(noteID: id, isCurrent: false, store: store)
                    }
                }
        }
    }
}
