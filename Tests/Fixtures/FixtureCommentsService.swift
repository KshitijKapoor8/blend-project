// Test double used by Tests/SocialBlendViewTests.swift.
import Foundation
@testable import blend_project

@MainActor
final class FixtureCommentsService: FeedCommentsProviding {
    var failNextPost = false
    var posted: [String] = []
    func load(ratingID: String) async throws -> [FeedComment] { [] }
    func post(_ text: String, ratingID: String, uid: String) async throws -> FeedComment {
        if failNextPost {
            failNextPost = false
            throw NSError(domain: "Fixture", code: 1)
        }
        posted.append(text)
        return FeedComment(id: "fixture", authorID: uid, text: text, createdAt: Date())
    }
    func delete(_ comment: FeedComment, ratingID: String) async throws {}
}
