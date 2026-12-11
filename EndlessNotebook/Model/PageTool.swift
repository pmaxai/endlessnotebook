import Foundation

/// What a touch on the page does.
enum PageTool: String, CaseIterable, Identifiable {
    case pen
    case text
    case photo

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pen: return "Pen"
        case .text: return "Text"
        case .photo: return "Photo"
        }
    }

    var symbolName: String {
        switch self {
        case .pen: return "pencil.tip"
        case .text: return "textformat"
        case .photo: return "photo.badge.plus"
        }
    }
}
