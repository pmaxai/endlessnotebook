import XCTest
@testable import EndlessNotebook

final class ImageProcessingTests: XCTestCase {
    private func makeImage(width: CGFloat, height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    func testFittedSizeShrinksLongestSideAndKeepsProportions() {
        let size = ImageProcessing.fittedPixelSize(for: CGSize(width: 4000, height: 3000), maxSide: 2048)
        XCTAssertEqual(size, CGSize(width: 2048, height: 1536))
    }

    func testFittedSizeNeverEnlarges() {
        let size = ImageProcessing.fittedPixelSize(for: CGSize(width: 800, height: 600), maxSide: 2048)
        XCTAssertEqual(size, CGSize(width: 800, height: 600))
    }

    func testJPEGOfLargePhotoIsDownscaled() throws {
        let data = try XCTUnwrap(ImageProcessing.jpegData(for: makeImage(width: 3000, height: 4000)))
        let decoded = try XCTUnwrap(UIImage(data: data))
        XCTAssertEqual(decoded.size.width * decoded.scale, 1536, accuracy: 1)
        XCTAssertEqual(decoded.size.height * decoded.scale, 2048, accuracy: 1)
    }

    func testAspectFillCoversTheFrame() {
        let frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        let rect = ThumbnailRenderer.aspectFillRect(for: CGSize(width: 400, height: 200), in: frame)
        XCTAssertEqual(rect, CGRect(x: -50, y: 0, width: 200, height: 100))
    }
}
