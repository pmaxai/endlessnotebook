import UIKit

enum ImageProcessing {
    /// Longest side of a stored photo, in pixels.
    static let maximumPixelSide: CGFloat = 2048
    static let jpegQuality: CGFloat = 0.85

    /// Pixel size after shrinking so the longest side is at most `maxSide`. Never enlarges.
    static func fittedPixelSize(for pixelSize: CGSize, maxSide: CGFloat) -> CGSize {
        let longest = max(pixelSize.width, pixelSize.height)
        guard longest > maxSide, longest > 0 else { return pixelSize }
        let factor = maxSide / longest
        return CGSize(width: (pixelSize.width * factor).rounded(), height: (pixelSize.height * factor).rounded())
    }

    /// Re-encodes a photo as JPEG, upright and no larger than `maxSide` pixels.
    static func jpegData(
        for image: UIImage,
        maxSide: CGFloat = maximumPixelSide,
        quality: CGFloat = jpegQuality
    ) -> Data? {
        let pixelSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let target = fittedPixelSize(for: pixelSize, maxSide: maxSide)
        guard target.width >= 1, target.height >= 1 else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return rendered.jpegData(compressionQuality: quality)
    }
}
