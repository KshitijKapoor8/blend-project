import FirebaseAuth
import FirebaseFirestore

@MainActor
protocol CoffeePreferenceProviding {
    func load(user: String) async throws -> CoffeePreferences?
    func save(_ preferences: CoffeePreferences?, user: String) async throws
}

@MainActor
final class CoffeePreferenceService: CoffeePreferenceProviding {
    private let db = Firestore.firestore()

    func load(user: String) async throws -> CoffeePreferences? {
        // Default source refreshes online and uses an existing cached record offline.
        let snapshot = try await db.collection("coffeePreferences").document(user).getDocument()
        guard snapshot.exists else { return nil }
        let data = snapshot.data() ?? [:]
        let preferences = (data["percentages"] as? [String: Int]).flatMap { CoffeePreferences(percentages: $0) }
            ?? (data["importance"] as? [String: Int]).flatMap { CoffeePreferences(importance: $0) }
        guard let preferences else {
            throw FriendsError.invalidProfile
        }
        if Auth.auth().currentUser?.uid == user {
            UserDefaults.standard.set(true, forKey: "coffeePreferencesSaved-\(user)")
        }
        return preferences
    }

    func save(_ preferences: CoffeePreferences?, user: String) async throws {
        guard Auth.auth().currentUser?.uid == user else { throw LeaderboardError.signedOut }
        let reference = db.collection("coffeePreferences").document(user)
        if let preferences {
            try await reference.setData(["percentages": preferences.percentages, "updatedAt": FieldValue.serverTimestamp()])
        } else {
            try await reference.delete()
        }
        guard Auth.auth().currentUser?.uid == user else { return }
        UserDefaults.standard.set(preferences != nil, forKey: "coffeePreferencesSaved-\(user)")
        UserDefaults.standard.set(true, forKey: "coffeePreferencesPromptSeen-\(user)")
        NotificationCenter.default.post(name: .coffeePreferencesChanged, object: nil)
    }
}

extension Notification.Name {
    /// Posted after the signed-in user saves or resets their coffee preferences.
    static let coffeePreferencesChanged = Notification.Name("coffeePreferencesChanged")
}
