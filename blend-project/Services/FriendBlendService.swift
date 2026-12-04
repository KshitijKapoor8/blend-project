import FirebaseAuth
import FirebaseFirestore

@MainActor
protocol FriendBlendProviding {
    func availableFriends(for uid: String) async throws -> [FriendProfile]
    func blend(with friend: FriendProfile, for uid: String) async throws -> FriendBlend
}

@MainActor
final class FriendBlendService: FriendBlendProviding {
    private let db = Firestore.firestore()
    private let friends = FriendsService()

    func availableFriends(for uid: String) async throws -> [FriendProfile] {
        let links = try await friends.connectionsForUser(uid, source: .cache)
        return links.filter { $0.status == .accepted }.map { $0.otherProfile(than: uid) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func blend(with friend: FriendProfile, for uid: String) async throws -> FriendBlend {
        guard Auth.auth().currentUser?.uid == uid else { throw FriendsError.discoveryUnavailable }
        let accepted = try await availableFriends(for: uid)
        guard accepted.contains(where: { $0.id == friend.id }) else { throw FriendsError.discoveryUnavailable }
        func ratings(_ user: String) async throws -> [BlendCafeRating] {
            let snapshot = try await db.collection("ratings").whereField("userId", isEqualTo: user)
                .getDocuments(source: .cache)
            return snapshot.documents.compactMap {
                let data = $0.data()
                guard data["userId"] as? String == user, let id = data["shopId"] as? String,
                      let categories = data["ratings"] as? [String: NSNumber] else { return nil }
                return BlendCafeRating(shopID: id, shopName: data["shopName"] as? String ?? "Coffee shop",
                                       categories: categories.mapValues(\.doubleValue))
            }
        }
        let yours = try await ratings(uid)
        let theirs = try await ratings(friend.id)
        guard Auth.auth().currentUser?.uid == uid else { throw FriendsError.discoveryUnavailable }
        return FriendBlend.build(yours: yours, friends: theirs)
    }
}
