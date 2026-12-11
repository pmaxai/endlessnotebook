import SwiftUI

/// One note's page with the tool switcher.
struct NotePageScreen: View {
    @StateObject private var page: NotePageController
    @Environment(\.scenePhase) private var scenePhase

    init(noteID: UUID, store: NotebookStore) {
        _page = StateObject(wrappedValue: NotePageController(noteID: noteID, store: store))
    }

    var body: some View {
        NoteCanvasRepresentable(controller: page)
            .background(Color.white)
            .ignoresSafeArea(.container, edges: .bottom)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    ToolSwitcher(tool: $page.tool)
                }
            }
            .onAppear { page.activate() }
            .onDisappear { page.flush() }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    page.flush()
                }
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
