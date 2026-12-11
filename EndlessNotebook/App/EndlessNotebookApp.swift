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

struct RootView: View {
    @EnvironmentObject private var store: NotebookStore

    var body: some View {
        NavigationStack {
            NotePageScreen(noteID: store.currentNoteID, store: store)
                .id(store.currentNoteID)
        }
    }
}
