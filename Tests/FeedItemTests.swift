// Run from the repo root using the command in README.md. No Firebase access.
import Foundation

@main
struct FeedItemTests {
    static func main() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func rating(_ id: String, by user: String, created: Double, updated: Double? = nil,
                    comment: String = "", photo: String? = nil, categories: [String: Int] = [:]) -> FeedRating {
            FeedRating(id: id, userId: user, shopName: id, score: 4.2, categories: categories, comment: comment,
                       photoURL: photo.flatMap(URL.init(string:)), likedBy: [],
                       createdAt: now.addingTimeInterval(-created), updatedAt: now.addingTimeInterval(-(updated ?? created)))
        }
        let authors = [
            "k": FriendProfile(id: "k", name: "Karnika Choudhury", username: "karnika"),
            "p": FriendProfile(id: "p", name: "Pranav", username: "pranav")
        ]
        let avatarURL = URL(string: "https://example.com/profile.jpg")!
        precondition(FriendProfile.validatedPhotoURL("  https://example.com/profile.jpg  ") == avatarURL)
        precondition(FriendProfile.validatedPhotoURL("") == nil)
        precondition(FriendProfile.validatedPhotoURL("file:///private/photo.jpg") == nil)
        precondition(FriendProfile.validatedPhotoURL("relative.jpg") == nil)
        precondition(FriendProfile(id: "p", name: "Pranav", username: "pranav", photoURL: avatarURL).photoURL == avatarURL)
        let ratings = [
            rating("first", by: "p", created: 9_000),
            rating("second", by: "p", created: 5_000),
            rating("review", by: "k", created: 7_200, comment: "Good beans"),
            rating("photo", by: "k", created: 100, photo: "https://example.com/a.jpg"),
            rating("revisit", by: "k", created: 90_000, updated: 60),
            rating("stranger", by: "x", created: 10)
        ]
        let feed = FeedItem.build(from: ratings, authors: authors)

        assert(feed.map(\.rating.id) == ["revisit", "photo", "second", "review", "first"], "Newest first; skip non-friends")
        assert(feed.first { $0.rating.id == "review" }?.kind == .review, "Comment makes a full card")
        assert(feed.first { $0.rating.id == "photo" }?.kind == .review, "Photo makes a full card")
        assert(feed.first { $0.rating.id == "revisit" }?.kind == .revisit, "Rated again later")
        assert(feed.first { $0.rating.id == "first" }?.kind == .newSpot(number: 1), "Shops numbered oldest first")
        assert(feed.first { $0.rating.id == "second" }?.kind == .newSpot(number: 2))
        assert(FeedItem.build(from: ratings, authors: authors, limit: 2).count == 2)

        // Marked revisits and first ratings: posting time orders the Feed, edits don't.
        var edited = rating("edited", by: "p", created: 50_000, updated: 30)
        edited.isRevisit = false
        edited.postedAt = now.addingTimeInterval(-50_000)
        var marked = rating("marked", by: "k", created: 80_000, updated: 20)
        marked.isRevisit = true
        marked.visitCount = 3
        marked.postedAt = now.addingTimeInterval(-20)
        var revisitReview = rating("backReview", by: "k", created: 70_000, updated: 10, comment: "Still great")
        revisitReview.isRevisit = true
        let explicit = FeedItem.build(from: [edited, marked, revisitReview], authors: authors)
        assert(explicit.map(\.rating.id) == ["backReview", "marked", "edited"], "Edited first rating keeps its place")
        assert(explicit.first { $0.rating.id == "edited" }?.kind == .newSpot(number: 1), "Editing isn't a revisit")
        assert(explicit.first { $0.rating.id == "marked" }?.kind == .revisit)
        let back = explicit.first { $0.rating.id == "backReview" }
        assert(back?.kind == .review && back?.isRevisit == true, "Revisit with a comment is a full card that says it's a revisit")
        // Editing a legacy review freezes its old posting time and activity first.
        let legacy = rating("legacy-edit", by: "p", created: 90_000, comment: "Original note")
        var legacyEdit = rating("legacy-edit", by: "p", created: 90_000, updated: 5, comment: "Fixed a typo")
        legacyEdit.postedAt = legacy.updatedAt
        legacyEdit.isRevisit = RatingActivity.preservedActivity([:], createdAt: legacy.createdAt, updatedAt: legacy.updatedAt) == "revisit"
        let preserved = FeedItem.build(from: [legacyEdit], authors: authors)[0]
        assert(preserved.date == legacy.updatedAt && !preserved.isRevisit, "Legacy edits keep the old post in place without announcing a revisit")
        assert(FeedItem.build(from: ratings, authors: [:]).isEmpty)

        let mixed = FeedItem.build(from: ratings, authors: authors, user: "p")
        assert(mixed.first { $0.rating.id == "first" }?.displayName == "You", "Own ratings say You")
        assert(mixed.first { $0.rating.id == "review" }?.displayName == "Karnika Choudhury")

        let chips = FeedItem(rating: rating("c", by: "k", created: 0, categories:
            ["seating": 4, "vibe": 5, "product": 5, "location": 2, "service": 0]), author: authors["k"]!, kind: .review)
        assert(chips.topCategories.map(\.name) == ["Product", "Vibe", "Seating"], "Highest first, ties in Rate order, at most 3")

        let calendar = Calendar(identifier: .gregorian)
        assert(FeedItem.shortAge(now.addingTimeInterval(-30), now: now) == "Now")
        assert(FeedItem.shortAge(now.addingTimeInterval(-5 * 60), now: now) == "5m")
        assert(FeedItem.shortAge(now.addingTimeInterval(-2 * 3_600), now: now) == "2h")
        assert(FeedItem.shortAge(now.addingTimeInterval(60), now: now) == "Now", "Clock skew never goes negative")
        let threeDays = now.addingTimeInterval(-3 * 86_400)
        assert(FeedItem.shortAge(threeDays, now: now, calendar: calendar) == "3d")

        assert(authors["k"]!.initials == "KC")
        assert(authors["p"]!.initials == "P")
        assert(FriendProfile(id: "e", name: " ", username: "e").initials == "?")
        func branch(_ id: String, name: String) -> FeedRating {
            FeedRating(id: id, userId: "p", shopName: name, score: 4, categories: [:], comment: "",
                       photoURL: nil, likedBy: [], createdAt: now, updatedAt: now)
        }
        assert(LeaderboardCounts.distinctShops([branch("p_north", name: "Starbucks"),
                                               branch("p_south", name: "Starbucks")]) == 2,
               "Separate locations with the same name count separately")
        assert(LeaderboardCounts.distinctShops([branch("p_north", name: "Old name"),
                                               branch("p_north", name: "New name")]) == 1,
               "One shop is not counted twice when its name changes")
        assert(LeaderboardCounts.distinctShops([]) == 0)
        print("All feed checks passed.")
    }
}
