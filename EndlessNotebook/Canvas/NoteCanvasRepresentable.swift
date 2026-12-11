import SwiftUI

/// Hosts a page's UIKit canvas inside SwiftUI. The controller owns the view.
struct NoteCanvasRepresentable: UIViewRepresentable {
    let controller: NotePageController

    func makeUIView(context: Context) -> NoteCanvasView {
        controller.canvasView
    }

    func updateUIView(_ uiView: NoteCanvasView, context: Context) {}
}
