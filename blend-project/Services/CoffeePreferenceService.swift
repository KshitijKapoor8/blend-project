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
        guard let importance = snapshot.data()?["importance"] as? [String: Int],
              let preferences = CoffeePreferences(importance: importance) else {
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
            try await reference.setData(["importance": preferences.importance, "updatedAt": FieldValue.serverTimestamp()])
        } else {
            try await reference.delete()
        }
        guard Auth.auth().currentUser?.uid == user else { return }
        UserDefaults.standard.set(preferences != nil, forKey: "coffeePreferencesSaved-\(user)")
        UserDefaults.standard.set(true, forKey: "coffeePreferencesPromptSeen-\(user)")
    }
}
