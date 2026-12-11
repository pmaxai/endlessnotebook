import Foundation
import CoreGraphics

/// Page measurements and the maths that maps the logical page onto the screen.
enum PageGeometry {
    /// Page width for notes created on iPhone, in points.
    static let phonePageWidth: Double = 400
    /// Page width for notes created on iPad, in points.
    static let padPageWidth: Double = 800
    /// The page never scales up by more than this; wider screens centre it.
    static let maximumScale: Double = 1.25
    /// Free space kept below the lowest content so there is always room to write.
    static let bottomRunway: Double = 600
    /// Left and right margin for new text blocks.
    static let margin: Double = 24
    /// Narrowest text block a tap can create.
    static let minimumTextWidth: Double = 160
    /// Typed text size in page points.
    static let fontSize: Double = 18
    /// Height of one line of typed text in page points.
    static let lineHeight: Double = 24
    /// Smallest photo area accepted from a drag, per side.
    static let minimumPhotoSide: Double = 40

    /// Display scale for a page of `pageWidth` in a view of `viewWidth`.
    static func scale(viewWidth: Double, pageWidth: Double) -> Double {
        guard viewWidth > 0, pageWidth > 0 else { return 1 }
        return min(viewWidth / pageWidth, maximumScale)
    }

    /// Left and right inset that centres a page whose scale was capped.
    static func horizontalInset(viewWidth: Double, pageWidth: Double, scale: Double) -> Double {
        max(0, (viewWidth - pageWidth * scale) / 2)
    }

    /// Page height in page points: the lowest content plus the runway, and at least one screen.
    static func pageHeight(contentMaxY: Double, visibleHeight: Double) -> Double {
        max(visibleHeight, contentMaxY + bottomRunway)
    }

    /// Frame for a new text block created by a tap at `point` (page coordinates).
    static func newTextBlockFrame(at point: CGPoint, pageWidth: Double) -> PageRect {
        let right = pageWidth - margin
        var x = min(max(Double(point.x), margin), right - minimumTextWidth)
        x = max(x, margin)
        let y = max(0, Double(point.y) - lineHeight / 2)
        return PageRect(x: x, y: y, width: max(right - x, 1), height: lineHeight)
    }

    /// Normalises a drag in any direction into a photo area, clamped to the page.
    /// Returns nil when the area is too small to hold a photo.
    static func photoFrame(from start: CGPoint, to end: CGPoint, pageWidth: Double) -> PageRect? {
        let minX = max(0, Double(min(start.x, end.x)))
        let maxX = min(pageWidth, Double(max(start.x, end.x)))
        let minY = max(0, Double(min(start.y, end.y)))
        let maxY = max(0, Double(max(start.y, end.y)))
        guard maxX - minX >= minimumPhotoSide, maxY - minY >= minimumPhotoSide else { return nil }
        return PageRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
