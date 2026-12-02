import Foundation

struct FeedComment {
    let id: String
    let authorID: String
    let text: String
    let createdAt: Date

    static let maximumLength = 500

    static func validatedText(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Use a conservative UTF-16 limit, matching the emulator and UITextView ranges.
        guard !trimmed.isEmpty, trimmed.utf16.count <= maximumLength else { return nil }
        return trimmed
    }
}
