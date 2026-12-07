import Foundation
import FirebaseAuth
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
                                      username: own["username"] as? String ?? "",
                                      photoURL: FriendProfile.validatedPhotoURL(own["photoURL"] as? String))
        var items = FeedItem.build(from: ratings, authors: authors, user: user)
        // Shared profiles contain only bio/photo; never read a friend's private /users record.
        // Fetch each visible author once, regardless of how many posts they have.
        let visibleFriends = Set(items.filter { !$0.isOwn }.map { $0.author.id })
        let photos = await withTaskGroup(of: (String, URL?).self, returning: [String: URL].self) { group in
            for id in visibleFriends {
                group.addTask { [friends] in
                    let details = try? await friends.sharedProfile(of: id)
                    let url = FriendProfile.validatedPhotoURL(details?.photoURL?.absoluteString)
                    return (id, url)
                }
            }
            var result: [String: URL] = [:]
            for await (id, url) in group { result[id] = url }
            return result
        }
        for index in items.indices where !items[index].isOwn {
            items[index].author.photoURL = photos[items[index].author.id]
        }
        return items
    }

    /// Adds or removes the user from a friend's rating likes. Doesn't change updatedAt, so the post keeps its place.
    func setLiked(_ liked: Bool, ratingId: String, user: String) async throws {
        guard Auth.auth().currentUser?.uid == user else { throw FriendsError.discoveryUnavailable }
        try await db.collection("ratings").document(ratingId).updateData([
            "likedBy": liked ? FieldValue.arrayUnion([user]) : FieldValue.arrayRemove([user])
        ])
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
              let score = BlendScore.savedRatingScore(data),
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
            likedBy: data["likedBy"] as? [String] ?? [],
            createdAt: createdAt,
            updatedAt: updatedAt,
            isRevisit: RatingActivity.isRevisit(data),
            visitCount: VisitCount.current(data),
            postedAt: (data[RatingActivity.postedAtField] as? Timestamp)?.dateValue()
        )
    }
}
