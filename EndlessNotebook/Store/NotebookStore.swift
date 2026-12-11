import UIKit
import os

/// Owns every note: which one is current, saving, the cut, deletion and archive previews.
@MainActor
final class NotebookStore: ObservableObject {
    /// All notes, oldest first, including the current one.
    @Published private(set) var notes: [Note]
    /// The note shown on the main page. It has no end date.
    @Published private(set) var currentNoteID: UUID

    let repository: NoteRepository
    /// Page width given to new notes; depends on the device class.
    let newPageWidth: Double

    private let clock: () -> Date
    private var thumbnailCache: [UUID: UIImage] = [:]
    private let log = Logger(subsystem: "com.antalyse.endlessnotebook", category: "store")

    init(repository: NoteRepository, newPageWidth: Double, clock: @escaping () -> Date = { Date() }) {
        self.repository = repository
        self.newPageWidth = newPageWidth
        self.clock = clock

        var loaded = repository.loadAllNotes()
        let unfinished = loaded.filter { !$0.isFinished }.sorted { $0.createdAt < $1.createdAt }

        if let current = unfinished.last {
            // Only one note may be open. Should older open notes exist, finish them where they stopped.
            for var stale in unfinished.dropLast() {
                stale.endedAt = stale.updatedAt
                try? repository.save(stale)
                if let index = loaded.firstIndex(where: { $0.id == stale.id }) {
                    loaded[index] = stale
                }
            }
            self.notes = loaded
            self.currentNoteID = current.id
        } else {
            let fresh = Note(pageWidth: newPageWidth, createdAt: clock())
            try? repository.save(fresh)
            loaded.append(fresh)
            self.notes = loaded
            self.currentNoteID = fresh.id
        }
    }

    /// The store used by the app, saving into Application Support.
    static func makeDefault() -> NotebookStore {
        let root = (try? NoteRepository.defaultRootURL())
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("Notes", isDirectory: true)
        let pageWidth = UIDevice.current.userInterfaceIdiom == .pad
            ? PageGeometry.padPageWidth
            : PageGeometry.phonePageWidth
        return NotebookStore(repository: NoteRepository(rootURL: root), newPageWidth: pageWidth)
    }

    // MARK: - Reading

    func note(id: UUID) -> Note? {
        notes.first { $0.id == id }
    }

    var currentNote: Note? {
        note(id: currentNoteID)
    }

    /// Finished notes, most recently cut first.
    var archivedNotes: [Note] {
        notes.filter { $0.isFinished }.sorted { $0.archiveDate > $1.archiveDate }
    }

    func drawingData(for noteID: UUID) -> Data {
        repository.loadDrawingData(noteID: noteID)
    }

    func image(named fileName: String, noteID: UUID) -> UIImage? {
        UIImage(contentsOfFile: repository.imageURL(noteID: noteID, fileName: fileName).path)
    }

    // MARK: - Writing

    /// Stores a photo file for a note and returns its file name.
    func saveImage(_ data: Data, noteID: UUID) throws -> String {
        try repository.saveImage(data, noteID: noteID)
    }

    /// Saves a note edited on the page. Pass `drawingData` only when the ink changed.
    /// The store keeps the end date it owns, so a page holding an older copy cannot reopen a cut note.
    func save(_ edited: Note, drawingData: Data?) {
        var note = edited
        if let existing = self.note(id: note.id) {
            note.endedAt = existing.endedAt
        } else {
            // The note was deleted while its page was still open; nothing to save.
            return
        }

        do {
            if let drawingData {
                try repository.saveDrawingData(drawingData, noteID: note.id)
            }
            try repository.save(note)
        } catch {
            log.error("Saving note \(note.id.uuidString, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
        repository.removeImages(notReferencedBy: note)
        replace(note)
        if note.isFinished {
            invalidateThumbnail(noteID: note.id)
        }
    }

    /// Finishes the current note and starts a fresh one. Does nothing while the current note is empty.
    /// Returns the finished note.
    @discardableResult
    func cut() -> Note? {
        guard var finished = currentNote, !finished.isEmpty else { return nil }
        let time = clock()
        finished.endedAt = time
        finished.updatedAt = time
        persist(finished)

        let fresh = Note(pageWidth: newPageWidth, createdAt: time)
        persist(fresh)
        currentNoteID = fresh.id

        invalidateThumbnail(noteID: finished.id)
        return finished
    }

    /// Deletes a finished note with its ink and photos. The current note cannot be deleted.
    func delete(noteID: UUID) {
        guard noteID != currentNoteID else { return }
        do {
            try repository.deleteNote(noteID: noteID)
        } catch {
            log.error("Deleting note \(noteID.uuidString, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
        notes.removeAll { $0.id == noteID }
        thumbnailCache[noteID] = nil
    }

    // MARK: - Previews

    /// Archive preview, rendered on first use and kept on disk until the note changes.
    func thumbnail(for note: Note) -> UIImage {
        if let cached = thumbnailCache[note.id] {
            return cached
        }
        if let data = repository.loadThumbnailData(noteID: note.id), let stored = UIImage(data: data) {
            thumbnailCache[note.id] = stored
            return stored
        }
        let repository = self.repository
        let rendered = ThumbnailRenderer.render(note: note, drawingData: drawingData(for: note.id)) { fileName in
            UIImage(contentsOfFile: repository.imageURL(noteID: note.id, fileName: fileName).path)
        }
        if let data = rendered.jpegData(compressionQuality: 0.8) {
            try? repository.saveThumbnail(data, noteID: note.id)
        }
        thumbnailCache[note.id] = rendered
        return rendered
    }

    // MARK: - Helpers

    private func persist(_ note: Note) {
        do {
            try repository.save(note)
        } catch {
            log.error("Saving note \(note.id.uuidString, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
        replace(note)
    }

    private func replace(_ note: Note) {
        if let index = notes.firstIndex(where: { $0.id == note.id }) {
            notes[index] = note
        } else {
            notes.append(note)
        }
    }

    private func invalidateThumbnail(noteID: UUID) {
        thumbnailCache[noteID] = nil
        repository.deleteThumbnail(noteID: noteID)
    }
}
