import Foundation

/// Stores each note in its own folder:
///
///     <root>/<note id>/note.json        metadata, text blocks, photo placements
///     <root>/<note id>/drawing.data     PencilKit ink
///     <root>/<note id>/images/*.jpg     photos
///     <root>/<note id>/thumbnail.jpg    archive preview
struct NoteRepository {
    let rootURL: URL

    init(rootURL: URL) {
        self.rootURL = rootURL
        try? FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
    }

    /// `Application Support/Notes` inside the app's container.
    static func defaultRootURL() throws -> URL {
        try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Notes", isDirectory: true)
    }

    // MARK: - Locations

    func folderURL(noteID: UUID) -> URL {
        rootURL.appendingPathComponent(noteID.uuidString, isDirectory: true)
    }

    func noteFileURL(noteID: UUID) -> URL {
        folderURL(noteID: noteID).appendingPathComponent("note.json")
    }

    func drawingURL(noteID: UUID) -> URL {
        folderURL(noteID: noteID).appendingPathComponent("drawing.data")
    }

    func imagesFolderURL(noteID: UUID) -> URL {
        folderURL(noteID: noteID).appendingPathComponent("images", isDirectory: true)
    }

    func imageURL(noteID: UUID, fileName: String) -> URL {
        imagesFolderURL(noteID: noteID).appendingPathComponent(fileName)
    }

    func thumbnailURL(noteID: UUID) -> URL {
        folderURL(noteID: noteID).appendingPathComponent("thumbnail.jpg")
    }

    // MARK: - Notes

    /// Every readable note, oldest first. Folders without a valid note.json are skipped.
    func loadAllNotes() -> [Note] {
        let fileManager = FileManager.default
        guard let folders = try? fileManager.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let decoder = JSONDecoder()
        return folders
            .compactMap { folder -> Note? in
                guard let data = try? Data(contentsOf: folder.appendingPathComponent("note.json")) else { return nil }
                return try? decoder.decode(Note.self, from: data)
            }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func save(_ note: Note) throws {
        try ensureFolder(folderURL(noteID: note.id))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(note).write(to: noteFileURL(noteID: note.id), options: .atomic)
    }

    func deleteNote(noteID: UUID) throws {
        let folder = folderURL(noteID: noteID)
        if FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
    }

    // MARK: - Ink

    /// The note's ink, or empty data when nothing has been drawn yet.
    func loadDrawingData(noteID: UUID) -> Data {
        (try? Data(contentsOf: drawingURL(noteID: noteID))) ?? Data()
    }

    func saveDrawingData(_ data: Data, noteID: UUID) throws {
        try ensureFolder(folderURL(noteID: noteID))
        try data.write(to: drawingURL(noteID: noteID), options: .atomic)
    }

    // MARK: - Photos

    /// Writes JPEG data into the note's images folder and returns the new file name.
    func saveImage(_ data: Data, noteID: UUID) throws -> String {
        try ensureFolder(imagesFolderURL(noteID: noteID))
        let fileName = UUID().uuidString + ".jpg"
        try data.write(to: imageURL(noteID: noteID, fileName: fileName), options: .atomic)
        return fileName
    }

    /// Deletes photo files the note no longer refers to.
    func removeImages(notReferencedBy note: Note) {
        let folder = imagesFolderURL(noteID: note.id)
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        let referenced = Set(note.photos.map { $0.fileName })
        for file in files where !referenced.contains(file) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
        }
    }

    // MARK: - Thumbnails

    func loadThumbnailData(noteID: UUID) -> Data? {
        try? Data(contentsOf: thumbnailURL(noteID: noteID))
    }

    func saveThumbnail(_ data: Data, noteID: UUID) throws {
        try ensureFolder(folderURL(noteID: noteID))
        try data.write(to: thumbnailURL(noteID: noteID), options: .atomic)
    }

    func deleteThumbnail(noteID: UUID) {
        try? FileManager.default.removeItem(at: thumbnailURL(noteID: noteID))
    }

    // MARK: - Helpers

    private func ensureFolder(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
}
