import UIKit
import PencilKit

/// Draws the top of a note (photos, text, ink) into a small preview image for the archive.
enum ThumbnailRenderer {
    /// Height ÷ width of the preview.
    static let aspectRatio: CGFloat = 0.75
    static let pixelWidth: CGFloat = 480

    static func render(
        note: Note,
        drawingData: Data,
        width: CGFloat = pixelWidth,
        image: (String) -> UIImage?
    ) -> UIImage {
        let pageWidth = CGFloat(note.pageWidth)
        let pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageWidth * aspectRatio)
        let scale = width / pageWidth
        let size = CGSize(width: width, height: width * aspectRatio)

        let ink = inkImage(drawingData: drawingData, rect: pageRect, scale: scale)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))

            let cg = context.cgContext
            cg.scaleBy(x: scale, y: scale)

            for photo in note.photos {
                let frame = photo.frame.cgRect
                guard frame.intersects(pageRect), let picture = image(photo.fileName) else { continue }
                cg.saveGState()
                cg.clip(to: frame)
                picture.draw(in: aspectFillRect(for: picture.size, in: frame))
                cg.restoreGState()
            }

            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: CGFloat(PageGeometry.fontSize)),
                .foregroundColor: UIColor.black
            ]
            for block in note.textBlocks where CGFloat(block.frame.y) < pageRect.maxY {
                let rect = CGRect(
                    x: CGFloat(block.frame.x),
                    y: CGFloat(block.frame.y),
                    width: CGFloat(block.frame.width),
                    height: pageRect.maxY - CGFloat(block.frame.y)
                )
                (block.text as NSString).draw(
                    with: rect,
                    options: [.usesLineFragmentOrigin],
                    attributes: attributes,
                    context: nil
                )
            }

            ink?.draw(in: pageRect)
        }
    }

    /// The rectangle that covers `frame` with an image of `imageSize`, keeping proportions.
    static func aspectFillRect(for imageSize: CGSize, in frame: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return frame }
        let factor = max(frame.width / imageSize.width, frame.height / imageSize.height)
        let size = CGSize(width: imageSize.width * factor, height: imageSize.height * factor)
        return CGRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height)
    }

    private static func inkImage(drawingData: Data, rect: CGRect, scale: CGFloat) -> UIImage? {
        guard !drawingData.isEmpty, let drawing = try? PKDrawing(data: drawingData) else { return nil }
        var result: UIImage?
        // Render in light mode so dark ink stays dark on the white preview.
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            result = drawing.image(from: rect, scale: scale * 2)
        }
        return result
    }
}
