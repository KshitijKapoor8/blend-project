import Foundation

/// A friend's rating document, as stored in the `ratings` collection.
struct FeedRating {
    let id: String
    let userId: String
    let shopName: String
    let score: Double
    let categories: [String: Int]
    let comment: String
    let photoURL: URL?
    var likedBy: [String]
    let createdAt: Date
    let updatedAt: Date
    /// True for a revisit, false for a first rating, nil for ratings saved before revisits were marked.
    var isRevisit: Bool? = nil
    var visitCount: Int = 1
    /// When it was last posted to the Feed (first rating or revisit). Edits don't change it.
    var postedAt: Date? = nil

    var likeCount: Int { Set(likedBy).count }
    /// The fields the full review page shows. Blank categories are left out.
    var reviewData: [String: Any] {
        var data: [String: Any] = ["shopName": shopName, "score": score, "comment": comment,
                                   "ratings": categories.filter { $0.value > 0 }]
        data["photoURL"] = photoURL?.absoluteString
        return data
    }
}

/// One entry in the feed.
struct FeedItem {
    enum Kind: Equatable {
        /// Rating with a comment or photo: shown as a full card.
        case review
        /// First rating of a shop with nothing else to show: "tried a new spot".
        case newSpot(number: Int)
        /// A shop the friend marked as a revisit when rating it again: "is back at".
        case revisit
    }

    var rating: FeedRating
    var author: FriendProfile
    var kind: Kind
    /// Written by the signed-in user.
    var isOwn = false

    var displayName: String { isOwn ? "You" : author.name }

    /// Feed order and age: when it was posted, so editing a rating doesn't move it to the top.
    var date: Date { rating.postedAt ?? rating.updatedAt }

    /// A revisit, or (for older ratings) one that was rated again later.
    var isRevisit: Bool {
        rating.isRevisit ?? (rating.updatedAt.timeIntervalSince(rating.createdAt) > 60)
    }

    static let categoryOrder = ["product", "vibe", "service", "seating", "location"]

    /// The three highest-scored categories, for the chips under a review.
    var topCategories: [(name: String, value: Int)] {
        rating.categories
            .filter { $0.value > 0 }
            .sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                let first = Self.categoryOrder.firstIndex(of: $0.key) ?? .max
                let second = Self.categoryOrder.firstIndex(of: $1.key) ?? .max
                return first < second
            }
            .prefix(3)
            .map { (name: $0.key.capitalized, value: $0.value) }
    }

    /// Builds the feed from friends' ratings, newest first.
    static func build(from ratings: [FeedRating], authors: [String: FriendProfile], user: String? = nil, limit: Int = 50) -> [FeedItem] {
        var shopNumbers: [String: Int] = [:]
        for (_, own) in Dictionary(grouping: ratings, by: \.userId) {
            for (index, rating) in own.sorted(by: { $0.createdAt < $1.createdAt }).enumerated() {
                shopNumbers[rating.id] = index + 1
            }
        }

        return ratings.compactMap { rating -> FeedItem? in
            guard let author = authors[rating.userId] else { return nil }
            var item = FeedItem(rating: rating, author: author, kind: .review, isOwn: rating.userId == user)
            if !rating.comment.isEmpty || rating.photoURL != nil {
                item.kind = .review
            } else if item.isRevisit {
                item.kind = .revisit
            } else {
                item.kind = .newSpot(number: shopNumbers[rating.id] ?? 1)
            }
            return item
        }
        .sorted { $0.date > $1.date }
        .prefix(limit)
        .map { $0 }
    }

    /// Shorted version of ages
    static func shortAge(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return "Now"
        case ..<3_600: return "\(Int(seconds / 60))m"
        case ..<86_400: return "\(Int(seconds / 3_600))h"
        default:
            if calendar.isDateInYesterday(date) { return "Yesterday" }
            if seconds < 7 * 86_400 { return "\(Int(seconds / 86_400))d" }
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
    }
}

extension FriendProfile {
    var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}

/// A rating document identifies one user/shop pair; names can repeat across locations.
enum LeaderboardCounts {
    static func distinctShops(_ ratings: [FeedRating]) -> Int {
        Set(ratings.map(\.id)).count
    }
}
