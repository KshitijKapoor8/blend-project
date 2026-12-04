import FirebaseAuth
import FirebaseFirestore

@MainActor
protocol FeedCommentsProviding {
    func cachedAuthorNames(for uid: String) async -> [String: String]
    func load(ratingID: String) async throws -> [FeedComment]
    func post(_ text: String, ratingID: String, uid: String) async throws -> FeedComment
    func delete(_ comment: FeedComment, ratingID: String) async throws
}

extension FeedCommentsProviding {
    func cachedAuthorNames(for uid: String) async -> [String: String] { [:] }
}

@MainActor
final class FeedCommentsService: FeedCommentsProviding {
    private let db = Firestore.firestore()

    func cachedAuthorNames(for uid: String) async -> [String: String] {
        let links = (try? await FriendsService().connectionsForUser(uid, source: .cache)) ?? []
        var names: [String: String] = [:]
        for link in links where link.status == .accepted {
            let profile = link.otherProfile(than: uid)
            names[profile.id] = profile.name
        }
        return names
    }

    func load(ratingID: String) async throws -> [FeedComment] {
        let snapshot = try await db.collection("ratings").document(ratingID).collection("comments")
            .order(by: "createdAt", descending: true).limit(to: 50).getDocuments(source: .server)
        return Array(snapshot.documents.compactMap { document -> FeedComment? in
            let data = document.data()
            guard let author = data["authorID"] as? String, let text = data["text"] as? String,
                  let date = (data["createdAt"] as? Timestamp)?.dateValue() else { return nil }
            return FeedComment(id: document.documentID, authorID: author, text: text, createdAt: date)
        }.reversed())
    }

    func post(_ text: String, ratingID: String, uid: String) async throws -> FeedComment {
        guard Auth.auth().currentUser?.uid == uid,
              let text = FeedComment.validatedText(text) else { throw CommentError.invalidText }
        let ref = db.collection("ratings").document(ratingID).collection("comments").document()
        try await ref.setData(["authorID": uid, "text": text, "createdAt": FieldValue.serverTimestamp()])
        return FeedComment(id: ref.documentID, authorID: uid, text: text, createdAt: Date())
    }

    func delete(_ comment: FeedComment, ratingID: String) async throws {
        try await db.collection("ratings").document(ratingID).collection("comments").document(comment.id).delete()
    }
}

enum CommentError: LocalizedError {
    case invalidText

    var errorDescription: String? { "Enter a comment of 1–500 characters." }
}
