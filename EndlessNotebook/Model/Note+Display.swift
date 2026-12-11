import Foundation

extension Note {
    /// Title shown in the archive: the first typed line, or the start date.
    var displayTitle: String {
        if let title = titleFromText { return title }
        return "Note from " + createdAt.formatted(date: .abbreviated, time: .omitted)
    }

    /// "Dec 11, 2026, 4:12 PM – Dec 12, 2026, 9:03 AM", shortened by the system when days match.
    var dateRangeText: String {
        let formatter = DateIntervalFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: createdAt, to: archiveDate)
    }
}
