import Foundation
import CoreGraphics

/// A rectangle in page coordinates: points on the note's logical page, before scaling to the screen.
struct PageRect: Codable, Equatable, Hashable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    var maxX: Double { x + width }
    var maxY: Double { y + height }

    var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    /// The same rectangle multiplied by a display scale.
    func scaled(by scale: Double) -> CGRect {
        CGRect(x: x * scale, y: y * scale, width: width * scale, height: height * scale)
    }
}

/// Typed text placed on the page. The height follows the text and is refreshed on layout.
struct TextBlock: Codable, Equatable, Identifiable {
    var id: UUID
    var frame: PageRect
    var text: String

    init(id: UUID = UUID(), frame: PageRect, text: String = "") {
        self.id = id
        self.frame = frame
        self.text = text
    }

    var isBlank: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// A photo placed into a rectangle the user dragged on the page.
struct PhotoItem: Codable, Equatable, Identifiable {
    var id: UUID
    var frame: PageRect
    /// File name inside the note's `images` folder.
    var fileName: String

    init(id: UUID = UUID(), frame: PageRect, fileName: String) {
        self.id = id
        self.frame = frame
        self.fileName = fileName
    }
}

/// One endless note. Ink lives next to it in `drawing.data`; photos in its `images` folder.
struct Note: Codable, Equatable, Identifiable {
    var id: UUID
    var createdAt: Date
    var updatedAt: Date
    /// Set by a cut. A note without an end date is the current note.
    var endedAt: Date?
    /// Logical page width in points, fixed when the note is created.
    var pageWidth: Double
    var hasInk: Bool
    var textBlocks: [TextBlock]
    var photos: [PhotoItem]

    init(id: UUID = UUID(), pageWidth: Double, createdAt: Date = Date()) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.endedAt = nil
        self.pageWidth = pageWidth
        self.hasInk = false
        self.textBlocks = []
        self.photos = []
    }

    enum CodingKeys: String, CodingKey {
        case id, createdAt, updatedAt, endedAt, pageWidth, hasInk, textBlocks, photos
    }

    /// Tolerates missing fields so notes written by older versions keep loading.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        endedAt = try container.decodeIfPresent(Date.self, forKey: .endedAt)
        pageWidth = try container.decodeIfPresent(Double.self, forKey: .pageWidth) ?? PageGeometry.phonePageWidth
        hasInk = try container.decodeIfPresent(Bool.self, forKey: .hasInk) ?? false
        textBlocks = try container.decodeIfPresent([TextBlock].self, forKey: .textBlocks) ?? []
        photos = try container.decodeIfPresent([PhotoItem].self, forKey: .photos) ?? []
    }

    var isFinished: Bool { endedAt != nil }

    /// True when there is no ink, no photo and no non-blank text.
    var isEmpty: Bool {
        !hasInk && photos.isEmpty && textBlocks.allSatisfy { $0.isBlank }
    }

    /// Lowest point of typed text and photos, in page coordinates.
    var itemsMaxY: Double {
        let textMax = textBlocks.map { $0.frame.maxY }.max() ?? 0
        let photoMax = photos.map { $0.frame.maxY }.max() ?? 0
        return max(textMax, photoMax)
    }

    /// First non-empty line of typed text, reading the page top to bottom, left to right.
    var titleFromText: String? {
        let ordered = textBlocks.sorted { lhs, rhs in
            if lhs.frame.y != rhs.frame.y { return lhs.frame.y < rhs.frame.y }
            return lhs.frame.x < rhs.frame.x
        }
        for block in ordered {
            for line in block.text.split(whereSeparator: { $0.isNewline }) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return nil
    }

    /// The date used to sort the archive: when the note was cut.
    var archiveDate: Date { endedAt ?? updatedAt }
}
