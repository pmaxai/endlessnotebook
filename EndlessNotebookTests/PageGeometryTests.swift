import XCTest
@testable import EndlessNotebook

final class PageGeometryTests: XCTestCase {
    func testScaleFitsPageToViewWidth() {
        XCTAssertEqual(PageGeometry.scale(viewWidth: 393, pageWidth: 400), 0.9825, accuracy: 0.0001)
        XCTAssertEqual(PageGeometry.scale(viewWidth: 820, pageWidth: 800), 1.025, accuracy: 0.0001)
    }

    func testScaleIsCappedOnWideScreens() {
        XCTAssertEqual(PageGeometry.scale(viewWidth: 1180, pageWidth: 800), 1.25)
    }

    func testScaleFallsBackToOneWithoutWidth() {
        XCTAssertEqual(PageGeometry.scale(viewWidth: 0, pageWidth: 400), 1)
        XCTAssertEqual(PageGeometry.scale(viewWidth: 400, pageWidth: 0), 1)
    }

    func testCappedPageIsCentred() {
        XCTAssertEqual(PageGeometry.horizontalInset(viewWidth: 1180, pageWidth: 800, scale: 1.25), 90)
        XCTAssertEqual(PageGeometry.horizontalInset(viewWidth: 393, pageWidth: 400, scale: 0.9825), 0, accuracy: 0.0001)
    }

    func testPageKeepsRunwayBelowContent() {
        XCTAssertEqual(PageGeometry.pageHeight(contentMaxY: 1000, visibleHeight: 700), 1600)
    }

    func testEmptyPageFillsOneScreen() {
        XCTAssertEqual(PageGeometry.pageHeight(contentMaxY: 0, visibleHeight: 900), 900)
    }

    func testNewTextBlockStartsAtTapAndReachesRightMargin() {
        let frame = PageGeometry.newTextBlockFrame(at: CGPoint(x: 100, y: 200), pageWidth: 400)
        XCTAssertEqual(frame, PageRect(x: 100, y: 188, width: 276, height: 24))
    }

    func testNewTextBlockRespectsLeftMargin() {
        let frame = PageGeometry.newTextBlockFrame(at: CGPoint(x: 5, y: 5), pageWidth: 400)
        XCTAssertEqual(frame.x, 24)
        XCTAssertEqual(frame.y, 0)
        XCTAssertEqual(frame.width, 352)
    }

    func testNewTextBlockNearRightEdgeKeepsMinimumWidth() {
        let frame = PageGeometry.newTextBlockFrame(at: CGPoint(x: 390, y: 50), pageWidth: 400)
        XCTAssertEqual(frame.x, 216)
        XCTAssertEqual(frame.width, 160)
    }

    func testPhotoFrameAcceptsDragInAnyDirection() {
        let frame = PageGeometry.photoFrame(from: CGPoint(x: 300, y: 400), to: CGPoint(x: 100, y: 200), pageWidth: 400)
        XCTAssertEqual(frame, PageRect(x: 100, y: 200, width: 200, height: 200))
    }

    func testPhotoFrameIsClampedToPage() {
        let frame = PageGeometry.photoFrame(from: CGPoint(x: 350, y: -20), to: CGPoint(x: 500, y: 100), pageWidth: 400)
        XCTAssertEqual(frame, PageRect(x: 350, y: 0, width: 50, height: 100))
    }

    func testPhotoFrameRejectsTinyDrag() {
        XCTAssertNil(PageGeometry.photoFrame(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 30, y: 200), pageWidth: 400))
    }
}
