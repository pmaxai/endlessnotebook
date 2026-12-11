import SwiftUI

/// One note's page. The current note also offers the archive and the cut.
struct NotePageScreen: View {
    private let isCurrent: Bool
    @StateObject private var page: NotePageController
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var confirmingCut = false

    init(noteID: UUID, isCurrent: Bool, store: NotebookStore) {
        self.isCurrent = isCurrent
        _page = StateObject(wrappedValue: NotePageController(noteID: noteID, store: store))
    }

    var body: some View {
        NoteCanvasRepresentable(controller: page)
            .background(Color.white)
            .ignoresSafeArea(.container, edges: .bottom)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .alert("Finish this note?", isPresented: $confirmingCut) {
                Button("Cut") { cut() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The note moves to your archive, where you can still open and edit it. A fresh page starts.")
            }
            .onAppear { page.activate() }
            .onDisappear { page.flush() }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    page.flush()
                }
            }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if isCurrent {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink(value: Route.archive) {
                    Image(systemName: "books.vertical")
                }
                .accessibilityLabel("Archive")
            }
        }
        ToolbarItem(placement: .principal) {
            ToolSwitcher(tool: $page.tool)
        }
        if isCurrent {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    page.flush()
                    confirmingCut = true
                } label: {
                    Image(systemName: "scissors")
                }
                .disabled(page.isEmpty)
                .accessibilityLabel("Cut")
            }
        }
    }

    private func cut() {
        page.flush()
        if store.cut() != nil {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}

/// Segmented control for pen, text and photo.
struct ToolSwitcher: View {
    @Binding var tool: PageTool

    var body: some View {
        Picker("Tool", selection: $tool) {
            ForEach(PageTool.allCases) { tool in
                Image(systemName: tool.symbolName)
                    .accessibilityLabel(tool.title)
                    .tag(tool)
            }
        }
        .pickerStyle(.segmented)
        .frame(width: 180)
    }
}
