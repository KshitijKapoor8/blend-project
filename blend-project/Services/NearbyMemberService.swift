import FirebaseAuth
import FirebaseFirestore

struct NearbyMember {
    let id: String
    let name: String
    let shopCount: Int
    let connection: FriendConnection?
    let viewerDiscoverable: Bool
    let memberDiscoverable: Bool
}

@MainActor
protocol NearbyMemberProviding {
    func load(memberID: String, viewer: String) async throws -> NearbyMember
    func enableDiscovery(viewer: String) async throws
    func request(viewer: String, memberID: String) async throws
}

/// Reads public leaderboard data and connection status only. No private profile or rating queries.
@MainActor
final class NearbyMemberService: NearbyMemberProviding {
    private let db = Firestore.firestore()
    private let friends = FriendsService()

    func load(memberID: String, viewer: String) async throws -> NearbyMember {
        guard Auth.auth().currentUser?.uid == viewer, memberID != viewer else { throw LeaderboardError.signedOut }
        let snapshot = try await db.collection("nearbyProfiles").document(memberID).getDocument(source: .server)
        guard let data = snapshot.data(), let name = data["name"] as? String,
              let count = data["shopCount"] as? Int else { throw NearbyMemberError.unavailable }
        let links = try await friends.connectionsForUser(viewer)
        let ownDirectory = try await db.collection("friendDirectory").document(viewer).getDocument(source: .server)
        let otherDirectory = try await db.collection("friendDirectory").document(memberID).getDocument(source: .server)
        guard Auth.auth().currentUser?.uid == viewer else { throw LeaderboardError.signedOut }
        return NearbyMember(id: memberID, name: name, shopCount: count,
                            connection: links.first { $0.otherUser(than: viewer) == memberID },
                            viewerDiscoverable: ownDirectory.exists, memberDiscoverable: otherDirectory.exists)
    }

    func enableDiscovery(viewer: String) async throws {
        guard Auth.auth().currentUser?.uid == viewer else { throw LeaderboardError.signedOut }
        try await friends.setDiscoverable(true, for: viewer)
    }

    func request(viewer: String, memberID: String) async throws {
        guard Auth.auth().currentUser?.uid == viewer, viewer != memberID else { throw LeaderboardError.signedOut }
        try await friends.request(from: viewer, to: memberID)
    }
}

private enum NearbyMemberError: Error { case unavailable }
