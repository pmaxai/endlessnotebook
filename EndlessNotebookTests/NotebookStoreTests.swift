import XCTest
@testable import EndlessNotebook

/// A clock that moves one minute forward each time it is read.
private final class SteppingClock {
    private var current = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func now() -> Date {
        current = current.addingTimeInterval(60)
        return current
    }
}

final class NotebookStoreTests: XCTestCase {
    private func makeRepository() -> NoteRepository {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("NotebookStoreTests-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: root)
        }
        return NoteRepository(rootURL: root)
    }

    @MainActor
    private func makeStore(_ repository: NoteRepository, clock: SteppingClock = SteppingClock()) -> NotebookStore {
        NotebookStore(repository: repository, newPageWidth: 400, clock: clock.now)
    }

    @MainActor
    private func typedNote(from note: Note, text: String) -> Note {
        var edited = note
        edited.textBlocks = [TextBlock(frame: PageRect(x: 24, y: 24, width: 300, height: 24), text: text)]
        return edited
    }

    @MainActor
    func testFirstLaunchCreatesOneEmptyCurrentNote() throws {
        let repository = makeRepository()
        let store = makeStore(repository)

        let current = try XCTUnwrap(store.currentNote)
        XCTAssertTrue(current.isEmpty)
        XCTAssertFalse(current.isFinished)
        XCTAssertEqual(current.pageWidth, 400)
        XCTAssertEqual(repository.loadAllNotes().map { $0.id }, [current.id])
    }

    @MainActor
    func testRelaunchReopensTheSameCurrentNote() throws {
        let repository = makeRepository()
        let first = makeStore(repository)
        let reopened = makeStore(repository)
        XCTAssertEqual(reopened.currentNoteID, first.currentNoteID)
        XCTAssertEqual(reopened.notes.count, 1)
    }

    @MainActor
    func testSavePersistsEdits() throws {
        let repository = makeRepository()
        let store = makeStore(repository)
        let edited = typedNote(from: try XCTUnwrap(store.currentNote), text: "Hello")

        store.save(edited, drawingData: Data([7]))

        XCTAssertEqual(store.currentNote?.titleFromText, "Hello")
        XCTAssertEqual(repository.loadAllNotes().first?.titleFromText, "Hello")
        XCTAssertEqual(repository.loadDrawingData(noteID: edited.id), Data([7]))
    }

    @MainActor
    func testCutDoesNothingOnAnEmptyNote() {
        let store = makeStore(makeRepository())
        let before = store.currentNoteID

        XCTAssertNil(store.cut())
        XCTAssertEqual(store.currentNoteID, before)
        XCTAssertTrue(store.archivedNotes.isEmpty)
    }

    @MainActor
    func testCutFinishesTheNoteAndStartsAFreshOne() throws {
        let repository = makeRepository()
        let store = makeStore(repository)
        let original = try XCTUnwrap(store.currentNote)
        store.save(typedNote(from: original, text: "Day one"), drawingData: nil)

        let finished = try XCTUnwrap(store.cut())

        XCTAssertEqual(finished.id, original.id)
        XCTAssertNotNil(finished.endedAt)
        XCTAssertNotEqual(store.currentNoteID, original.id)
        XCTAssertEqual(store.currentNote?.isEmpty, true)
        XCTAssertEqual(store.archivedNotes.map { $0.id }, [original.id])

        // The cut survives a relaunch.
        let reopened = makeStore(repository)
        XCTAssertEqual(reopened.currentNoteID, store.currentNoteID)
        XCTAssertEqual(reopened.archivedNotes.map { $0.id }, [original.id])
    }

    @MainActor
    func testAStaleCopyCannotReopenACutNote() throws {
        let store = makeStore(makeRepository())
        let open = typedNote(from: try XCTUnwrap(store.currentNote), text: "Draft")
        store.save(open, drawingData: nil)
        store.cut()

        // A page that still holds the pre-cut copy saves it again.
        store.save(typedNote(from: open, text: "Draft, edited later"), drawingData: nil)

        let saved = try XCTUnwrap(store.note(id: open.id))
        XCTAssertNotNil(saved.endedAt)
        XCTAssertEqual(saved.titleFromText, "Draft, edited later")
        XCTAssertNotEqual(store.currentNoteID, open.id)
    }

    @MainActor
    func testArchiveListsNewestCutFirst() throws {
        let store = makeStore(makeRepository())
        var cutIDs: [UUID] = []
        for text in ["first", "second", "third"] {
            store.save(typedNote(from: try XCTUnwrap(store.currentNote), text: text), drawingData: nil)
            cutIDs.append(try XCTUnwrap(store.cut()).id)
        }
        XCTAssertEqual(store.archivedNotes.map { $0.id }, Array(cutIDs.reversed()))
    }

    @MainActor
    func testDeleteRemovesAnArchivedNoteButNeverTheCurrentOne() throws {
        let repository = makeRepository()
        let store = makeStore(repository)
        store.save(typedNote(from: try XCTUnwrap(store.currentNote), text: "Old"), drawingData: nil)
        let finished = try XCTUnwrap(store.cut())

        store.delete(noteID: store.currentNoteID)
        XCTAssertNotNil(store.currentNote)

        store.delete(noteID: finished.id)
        XCTAssertNil(store.note(id: finished.id))
        XCTAssertFalse(FileManager.default.fileExists(atPath: repository.folderURL(noteID: finished.id).path))
    }

    @MainActor
    func testOnlyOneNoteStaysOpenAfterLoading() throws {
        let repository = makeRepository()
        let older = Note(pageWidth: 400, createdAt: Date(timeIntervalSinceReferenceDate: 100))
        let newer = Note(pageWidth: 400, createdAt: Date(timeIntervalSinceReferenceDate: 200))
        try repository.save(older)
        try repository.save(newer)

        let store = makeStore(repository)

        XCTAssertEqual(store.currentNoteID, newer.id)
        XCTAssertEqual(store.note(id: older.id)?.isFinished, true)
    }

    @MainActor
    func testThumbnailHasArchiveProportions() throws {
        let store = makeStore(makeRepository())
        store.save(typedNote(from: try XCTUnwrap(store.currentNote), text: "Preview me"), drawingData: nil)
        let finished = try XCTUnwrap(store.cut())

        let image = store.thumbnail(for: finished)

        XCTAssertEqual(image.size.width, ThumbnailRenderer.pixelWidth, accuracy: 1)
        XCTAssertEqual(image.size.height, ThumbnailRenderer.pixelWidth * ThumbnailRenderer.aspectRatio, accuracy: 1)
    }
}
