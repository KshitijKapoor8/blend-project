import Foundation
import FirebaseFirestore

@MainActor
final class FriendsService {
    struct Overview {
        let discoverable: Bool
        let connections: [FriendConnection]
    }

    private let db = Firestore.firestore()
    private static var remembered: (user: String, friends: [FriendProfile], date: Date)?
    private var directory: CollectionReference { db.collection("friendDirectory") }
    private var sharedProfiles: CollectionReference { db.collection("friendProfiles") }
    private var connections: CollectionReference { db.collection("friendConnections") }

    func overview(for user: String) async throws -> Overview {
        let own = try await directory.document(user).getDocument(source: .server)
        let links = try await connectionsForUser(user)
        return Overview(discoverable: own.exists, connections: links)
    }

    func connectionsForUser(_ user: String, source: FirestoreSource = .server) async throws -> [FriendConnection] {
        let snapshot = try await connections.whereFilter(Filter.orFilter([
            Filter.whereField("sender", isEqualTo: user),
            Filter.whereField("recipient", isEqualTo: user)
        ])).getDocuments(source: source)
        let links = snapshot.documents.compactMap { doc -> FriendConnection? in
            let data = doc.data()
            guard let sender = data["sender"] as? String,
                  let recipient = data["recipient"] as? String,
                  let senderData = data["senderProfile"] as? [String: Any],
                  let recipientData = data["recipientProfile"] as? [String: Any],
                  let senderProfile = profile(id: sender, data: senderData),
                  let recipientProfile = profile(id: recipient, data: recipientData),
                  let rawStatus = data["status"] as? String,
                  let status = FriendConnection.Status(rawValue: rawStatus) else { return nil }
            return FriendConnection(id: doc.documentID, sender: sender, recipient: recipient, status: status,
                                    senderProfile: senderProfile, recipientProfile: recipientProfile)
        }
        // Cached Blend reads must not refresh the server-backed friend list's freshness.
        if source != .cache {
            Self.remembered = (user, links.filter { $0.status == .accepted }.map { $0.otherProfile(than: user) }, Date())
        }
        return links
    }

    /// Friends, remembered for five minutes so opening several cafés doesn't reload the list each time.
    func acceptedFriends(for user: String) async throws -> [FriendProfile] {
        if let saved = Self.remembered, saved.user == user, Date().timeIntervalSince(saved.date) < 300 {
            return saved.friends
        }
        return try await connectionsForUser(user).filter { $0.status == .accepted }.map { $0.otherProfile(than: user) }
    }

    static func forgetFriends() { remembered = nil }

    /// The part of a friend's profile they share with friends. Nil if they haven't published it yet.
    func sharedProfile(of friend: String) async throws -> (bio: String, photoURL: URL?)? {
        guard let data = try await sharedProfiles.document(friend).getDocument(source: .server).data() else { return nil }
        let photo = (data["photoURL"] as? String).flatMap(URL.init(string:))
        return (data["bio"] as? String ?? "", photo)
    }

    /// Copies the user's bio and photo to where friends can read them. `users` stays private because it
    /// also holds email, phone and location. Failures are ignored; this runs again at the next launch.
    func publishSharedProfile(for user: String) {
        Task {
            guard let data = try? await db.collection("users").document(user).getDocument(source: .server).data() else { return }
            try? await sharedProfiles.document(user).setData([
                "bio": data["bio"] as? String ?? "",
                "photoURL": data["photoURL"] as? String ?? ""
            ])
        }
    }

    func setDiscoverable(_ enabled: Bool, for user: String) async throws {
        let entry = directory.document(user)
        guard enabled else {
            try await entry.delete()
            return
        }
        let own = try await db.collection("users").document(user).getDocument(source: .server)
        guard let data = own.data(),
              let name = data["name"] as? String,
              let username = data["username"] as? String,
              let key = data["usernameLower"] as? String,
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              UsernameRegistry.key(for: username) == key else { throw FriendsError.profileUnavailable }
        try await entry.setData(["name": name, "username": username, "usernameLower": key])
    }

    func discoveryProfile(for user: String) async throws -> (name: String, username: String) {
        let snapshot = try await db.collection("users").document(user).getDocument(source: .server)
        let data = snapshot.data() ?? [:]
        return (data["name"] as? String ?? "", data["username"] as? String ?? "")
    }

    /// Completes legacy profiles without replacing unrelated profile fields.
    func completeDiscoveryProfile(name: String, username: String, for user: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let username = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let key = UsernameRegistry.key(for: username) else {
            throw FriendsError.invalidProfile
        }
        let profile = db.collection("users").document(user)
        let claim = UsernameRegistry.document(key)
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let current = try transaction.getDocument(profile)
                let existing = try transaction.getDocument(claim)
                // This is profile completion, not a username change flow.
                if let old = current.data()?["username"] as? String,
                   UsernameRegistry.key(for: old) != nil, old != username {
                    throw FriendsError.profileChanged
                }
                if existing.exists, existing.data()?["uid"] as? String != user {
                    throw FriendsError.usernameTaken
                }
                transaction.setData(["name": name, "username": username, "usernameLower": key],
                                    forDocument: profile, merge: true)
                if !existing.exists {
                    transaction.setData(["uid": user], forDocument: claim)
                }
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }

    func find(username: String, excluding user: String) async throws -> [FriendProfile] {
        let key = FriendProfile.lookupKey(username)
        guard !key.isEmpty else { return [] }
        let snapshot = try await directory.whereField("usernameLower", isEqualTo: key)
            .limit(to: 10).getDocuments(source: .server)
        return snapshot.documents.filter { $0.documentID != user }.compactMap {
            profile(id: $0.documentID, data: $0.data())
        }
    }

    func request(from user: String, to recipient: String) async throws {
        let senderProfile = try await directoryProfile(user)
        let recipientProfile = try await directoryProfile(recipient)
        let id = FriendConnection.pairID(user, recipient)
        try await connections.document(id).setData([
            "sender": user, "recipient": recipient, "status": FriendConnection.Status.pending.rawValue,
            "senderProfile": ["name": senderProfile.name, "username": senderProfile.username],
            "recipientProfile": ["name": recipientProfile.name, "username": recipientProfile.username],
            "createdAt": FieldValue.serverTimestamp()
        ])
    }

    func accept(_ connection: FriendConnection) async throws {
        try await connections.document(connection.id).updateData(["status": FriendConnection.Status.accepted.rawValue])
        Self.forgetFriends()
    }

    func remove(_ connection: FriendConnection) async throws {
        try await connections.document(connection.id).delete()
        Self.forgetFriends()
    }

    private func directoryProfile(_ id: String) async throws -> FriendProfile {
        let snapshot = try await directory.document(id).getDocument(source: .server)
        guard let data = snapshot.data(), let profile = profile(id: id, data: data) else {
            throw FriendsError.discoveryUnavailable
        }
        return profile
    }

    private func profile(id: String, data: [String: Any]) -> FriendProfile? {
        guard let name = data["name"] as? String, let username = data["username"] as? String else { return nil }
        return FriendProfile(id: id, name: name, username: username)
    }
}

enum FriendsError: LocalizedError {
    case profileUnavailable
    case discoveryUnavailable
    case invalidProfile
    case usernameTaken
    case profileChanged

    var errorDescription: String? {
        switch self {
        case .invalidProfile: return "Enter a name and a username with 1–30 letters, numbers, or underscores."
        case .usernameTaken: return "That username is already taken. Choose another username."
        case .profileChanged: return "Your username has changed. Refresh Friends and try again."
        case .profileUnavailable: return "Your Blend profile is missing a name or username."
        case .discoveryUnavailable: return "Both members need to enable friend discovery before sending a request."
        }
    }
}
