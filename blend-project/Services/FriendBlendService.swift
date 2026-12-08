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
        let links = try await friends.connectionsForUser(uid, source: .default)
        return links.filter { $0.status == .accepted }.map { $0.otherProfile(than: uid) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func blend(with friend: FriendProfile, for uid: String) async throws -> FriendBlend {
        guard Auth.auth().currentUser?.uid == uid else { throw FriendsError.discoveryUnavailable }
        let accepted = try await availableFriends(for: uid)
        guard accepted.contains(where: { $0.id == friend.id }) else { throw FriendsError.discoveryUnavailable }
        func ratings(_ user: String) async throws -> [BlendCafeRating] {
            let snapshot = try await db.collection("ratings").whereField("userId", isEqualTo: user)
                .getDocuments()
            return snapshot.documents.compactMap {
                let data = $0.data()
                guard data["userId"] as? String == user, let id = data["shopId"] as? String,
                      let categories = data["ratings"] as? [String: NSNumber] else { return nil }
                let location = data["shopLocation"] as? [String: Double]
                return BlendCafeRating(shopID: id, shopName: data["shopName"] as? String ?? "Coffee shop",
                                       categories: categories.mapValues(\.doubleValue),
                                       coordinate: BlendCoordinate(latitude: location?["latitude"], longitude: location?["longitude"]))
            }
        }
        async let ownRatings = ratings(uid)
        async let friendRatings = ratings(friend.id)
        let yours = try await ownRatings
        let theirs = try await friendRatings
        guard Auth.auth().currentUser?.uid == uid else { throw FriendsError.discoveryUnavailable }
        // Optional local-cache lookup only; never download a friend's location for a Blend.
        let shared = try? await db.collection("nearbyProfiles").document(friend.id).getDocument(source: .cache)
        let data = shared?.data()
        let location = data?["userId"] as? String == friend.id ? BlendCoordinate.recentShared(
            latitude: (data?["lat"] as? NSNumber)?.doubleValue,
            longitude: (data?["lng"] as? NSNumber)?.doubleValue,
            updatedAt: (data?["updatedAt"] as? Timestamp)?.dateValue()) : nil
        guard Auth.auth().currentUser?.uid == uid else { throw FriendsError.discoveryUnavailable }
        let preferences = CoffeePreferenceService()
        async let yourPreferences = preferences.load(user: uid)
        async let theirPreferences = preferences.load(user: friend.id)
        let own = try await yourPreferences
        let other = try await theirPreferences
        guard Auth.auth().currentUser?.uid == uid else { throw FriendsError.discoveryUnavailable }
        var result = FriendBlend.build(yours: yours, friends: theirs,
                                       yourLocation: BlendCoordinate.savedDiscoverLocation(), friendLocation: location,
                                       yourWeights: own?.weights ?? BlendScore.defaultWeights,
                                       friendWeights: other?.weights ?? BlendScore.defaultWeights)
        result.yourCustomPriorities = own != nil
        result.friendCustomPriorities = other != nil
        return result
    }
}
