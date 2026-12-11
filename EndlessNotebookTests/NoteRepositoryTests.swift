import XCTest
@testable import EndlessNotebook

final class NoteRepositoryTests: XCTestCase {
    private func makeRepository() -> NoteRepository {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("NoteRepositoryTests-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: root)
        }
        return NoteRepository(rootURL: root)
    }

    func testSavedNotesLoadBackOldestFirst() throws {
        let repository = makeRepository()
        let older = Note(pageWidth: 400, createdAt: Date(timeIntervalSinceReferenceDate: 100))
        var newer = Note(pageWidth: 400, createdAt: Date(timeIntervalSinceReferenceDate: 200))
        newer.textBlocks = [TextBlock(frame: PageRect(x: 24, y: 24, width: 200, height: 24), text: "Hello")]

        try repository.save(newer)
        try repository.save(older)

        XCTAssertEqual(repository.loadAllNotes(), [older, newer])
    }

    func testDrawingDataRoundTrip() throws {
        let repository = makeRepository()
        let id = UUID()
        XCTAssertTrue(repository.loadDrawingData(noteID: id).isEmpty)

        let data = Data([1, 2, 3, 4])
        try repository.saveDrawingData(data, noteID: id)
        XCTAssertEqual(repository.loadDrawingData(noteID: id), data)
    }

    func testUnreferencedImagesAreRemoved() throws {
        let repository = makeRepository()
        var note = Note(pageWidth: 400)
        let kept = try repository.saveImage(Data([1]), noteID: note.id)
        let dropped = try repository.saveImage(Data([2]), noteID: note.id)
        note.photos = [PhotoItem(frame: PageRect(x: 0, y: 0, width: 50, height: 50), fileName: kept)]

        repository.removeImages(notReferencedBy: note)

        let fileManager = FileManager.default
        XCTAssertTrue(fileManager.fileExists(atPath: repository.imageURL(noteID: note.id, fileName: kept).path))
        XCTAssertFalse(fileManager.fileExists(atPath: repository.imageURL(noteID: note.id, fileName: dropped).path))
    }

    func testDeleteRemovesTheWholeFolder() throws {
        let repository = makeRepository()
        let note = Note(pageWidth: 400)
        try repository.save(note)
        try repository.saveDrawingData(Data([9]), noteID: note.id)

        try repository.deleteNote(noteID: note.id)

        XCTAssertFalse(FileManager.default.fileExists(atPath: repository.folderURL(noteID: note.id).path))
        XCTAssertTrue(repository.loadAllNotes().isEmpty)
    }

    func testFoldersWithoutAValidNoteAreSkipped() throws {
        let repository = makeRepository()
        let good = Note(pageWidth: 400)
        try repository.save(good)

        let broken = repository.folderURL(noteID: UUID())
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: broken.appendingPathComponent("note.json"))

        XCTAssertEqual(repository.loadAllNotes(), [good])
    }
}
