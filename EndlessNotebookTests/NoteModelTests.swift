import XCTest
@testable import EndlessNotebook

final class NoteModelTests: XCTestCase {
    func testNewNoteIsEmptyAndOpen() {
        let note = Note(pageWidth: 400)
        XCTAssertTrue(note.isEmpty)
        XCTAssertFalse(note.isFinished)
        XCTAssertEqual(note.updatedAt, note.createdAt)
    }

    func testBlankTextDoesNotCountAsContent() {
        var note = Note(pageWidth: 400)
        note.textBlocks = [TextBlock(frame: PageRect(x: 0, y: 0, width: 100, height: 24), text: "  \n ")]
        XCTAssertTrue(note.isEmpty)
    }

    func testInkTextOrPhotoMakeANoteNonEmpty() {
        var inked = Note(pageWidth: 400)
        inked.hasInk = true
        XCTAssertFalse(inked.isEmpty)

        var typed = Note(pageWidth: 400)
        typed.textBlocks = [TextBlock(frame: PageRect(x: 0, y: 0, width: 100, height: 24), text: "Hi")]
        XCTAssertFalse(typed.isEmpty)

        var withPhoto = Note(pageWidth: 400)
        withPhoto.photos = [PhotoItem(frame: PageRect(x: 0, y: 0, width: 50, height: 50), fileName: "a.jpg")]
        XCTAssertFalse(withPhoto.isEmpty)
    }

    func testTitleIsFirstLineOfTopmostText() {
        var note = Note(pageWidth: 400)
        note.textBlocks = [
            TextBlock(frame: PageRect(x: 24, y: 300, width: 200, height: 24), text: "Lower block"),
            TextBlock(frame: PageRect(x: 24, y: 40, width: 200, height: 48), text: "\n  Shopping list  \nmilk")
        ]
        XCTAssertEqual(note.titleFromText, "Shopping list")
    }

    func testTitleIsNilWithoutText() {
        XCTAssertNil(Note(pageWidth: 400).titleFromText)
    }

    func testItemsMaxYCoversTextAndPhotos() {
        var note = Note(pageWidth: 400)
        note.textBlocks = [TextBlock(frame: PageRect(x: 0, y: 100, width: 100, height: 24), text: "a")]
        note.photos = [PhotoItem(frame: PageRect(x: 0, y: 500, width: 100, height: 80), fileName: "p.jpg")]
        XCTAssertEqual(note.itemsMaxY, 580)
    }

    func testDecodingFillsFieldsMissingFromOlderFiles() throws {
        let id = UUID()
        let json = #"{"id":"\#(id.uuidString)","createdAt":1000}"#
        let note = try JSONDecoder().decode(Note.self, from: Data(json.utf8))
        XCTAssertEqual(note.id, id)
        XCTAssertEqual(note.createdAt, Date(timeIntervalSinceReferenceDate: 1000))
        XCTAssertEqual(note.updatedAt, note.createdAt)
        XCTAssertNil(note.endedAt)
        XCTAssertEqual(note.pageWidth, PageGeometry.phonePageWidth)
        XCTAssertTrue(note.textBlocks.isEmpty)
        XCTAssertTrue(note.photos.isEmpty)
    }

    func testEncodingRoundTrip() throws {
        var note = Note(pageWidth: 800, createdAt: Date(timeIntervalSinceReferenceDate: 12345.678))
        note.hasInk = true
        note.endedAt = Date(timeIntervalSinceReferenceDate: 99999.5)
        note.textBlocks = [TextBlock(frame: PageRect(x: 24, y: 10, width: 300, height: 48), text: "Two\nlines")]
        note.photos = [PhotoItem(frame: PageRect(x: 10, y: 200, width: 120, height: 90), fileName: "x.jpg")]
        let decoded = try JSONDecoder().decode(Note.self, from: JSONEncoder().encode(note))
        XCTAssertEqual(decoded, note)
    }
}
