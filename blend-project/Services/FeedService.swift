import Foundation
import FirebaseFirestore

@MainActor
final class FeedService {
    private let db = Firestore.firestore()
    private let friends = FriendsService()

    /// The user's own ratings and their accepted friends', newest first.
    func items(for user: String) async throws -> [FeedItem] {
        let connections = try await friends.connectionsForUser(user).filter { $0.status == .accepted }
        var authors: [String: FriendProfile] = [:]
        for connection in connections {
            let profile = connection.otherProfile(than: user)
            authors[profile.id] = profile
        }

        // Each friend costs one rules lookup, and rules allow at most 10 per query.
        let ids = Array(authors.keys)
        async let ownRatings = self.ratings(by: user)
        async let ownProfile = db.collection("users").document(user).getDocument()
        var ratings: [FeedRating] = []
        for start in stride(from: 0, to: ids.count, by: 10) {
            let chunk = Array(ids[start..<min(start + 10, ids.count)])
            let snapshot = try await db.collection("ratings")
                .whereField("userId", in: chunk)
                .getDocuments(source: .server)
            ratings += snapshot.documents.compactMap(Self.rating)
        }
        ratings += try await ownRatings
        let own = (try? await ownProfile)?.data() ?? [:]
        authors[user] = FriendProfile(id: user, name: own["name"] as? String ?? "You",
                                      username: own["username"] as? String ?? "")
        return FeedItem.build(from: ratings, authors: authors, user: user)
    }

    /// One friend's ratings, newest first.
    func ratings(by friend: String) async throws -> [FeedRating] {
        let snapshot = try await db.collection("ratings")
            .whereField("userId", isEqualTo: friend)
            .getDocuments(source: .server)
        return snapshot.documents.compactMap(Self.rating).sorted { $0.updatedAt > $1.updatedAt }
    }

    static func rating(_ doc: QueryDocumentSnapshot) -> FeedRating? {
        let data = doc.data()
        guard let userId = data["userId"] as? String,
              let shopName = data["shopName"] as? String,
              let score = (data["score"] as? NSNumber)?.doubleValue,
              let updatedAt = (data["updatedAt"] as? Timestamp)?.dateValue() else { return nil }
        let createdAt = (data["createdAt"] as? Timestamp)?.dateValue() ?? updatedAt
        let comment = (data["comment"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return FeedRating(
            id: doc.documentID,
            userId: userId,
            shopName: shopName,
            score: score,
            categories: data["ratings"] as? [String: Int] ?? [:],
            comment: comment,
            photoURL: (data["photoURL"] as? String).flatMap(URL.init(string:)),
            likeCount: (data["likeCount"] as? NSNumber)?.intValue ?? 0,
            commentCount: (data["commentCount"] as? NSNumber)?.intValue ?? 0,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}
