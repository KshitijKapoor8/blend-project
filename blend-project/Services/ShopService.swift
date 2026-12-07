import FirebaseFirestore
import Foundation

@MainActor
final class ShopService {
    struct FriendsRatings {
        var summary = ShopSummary()
        var photos: [CafePhoto] = []
        var entries: [Entry] = []
        /// Older ratings that aren't in the shop's totals yet.
        var uncounted = ShopSummary()

        struct Entry {
            let friend: FriendProfile
            let rating: FeedRating
        }
    }

    private let db = Firestore.firestore()
    private let friends = FriendsService()

    /// Everyone's totals for the shop, or an empty summary if nobody has rated it.
    func summary(for shopId: String) async throws -> ShopSummary {
        let snapshot = try await db.collection("shops").document(shopId).getDocument(source: .server)
        guard let data = snapshot.data() else { return ShopSummary() }
        return ShopSummary(
            count: (data["count"] as? NSNumber)?.intValue ?? 0,
            sums: data["sums"] as? [String: Int] ?? [:],
            counts: data["counts"] as? [String: Int] ?? [:]
        )
    }

    /// Totals for a handful of shops at once, for Discover. Uses the local cache when it can;
    /// a shop that can't be read is left out rather than failing the rest.
    func summaries(for shopIds: [String]) async -> [String: ShopSummary] {
        let db = self.db
        return await withTaskGroup(of: (String, ShopSummary?).self) { group in
            for id in Set(shopIds) where !id.isEmpty {
                group.addTask {
                    guard let snapshot = try? await db.collection("shops").document(id).getDocument() else { return (id, nil) }
                    let data = snapshot.data() ?? [:]
                    return (id, ShopSummary(count: (data["count"] as? NSNumber)?.intValue ?? 0,
                                            sums: data["sums"] as? [String: Int] ?? [:],
                                            counts: data["counts"] as? [String: Int] ?? [:]))
                }
            }
            var result: [String: ShopSummary] = [:]
            for await (id, summary) in group { if let summary { result[id] = summary } }
            return result
        }
    }

    /// Totals and photos from accepted friends only, from one read of their ratings of this shop.
    func friendsRatings(for shopId: String, user: String) async throws -> FriendsRatings {
        do {
            return try await friendsRatings(for: shopId, of: friends.acceptedFriends(for: user))
        } catch {
            // The remembered friend list may be out of date (someone unfriended), so fetch it again once.
            FriendsService.forgetFriends()
            return try await friendsRatings(for: shopId, of: friends.acceptedFriends(for: user))
        }
    }

    private func friendsRatings(for shopId: String, of people: [FriendProfile]) async throws -> FriendsRatings {
        var result = FriendsRatings()
        let profiles = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ids = Array(profiles.keys)
        // Each friend costs one rules lookup, and rules allow at most 10 per query.
        for start in stride(from: 0, to: ids.count, by: 10) {
            let snapshot = try await db.collection("ratings")
                .whereField("userId", in: Array(ids[start..<min(start + 10, ids.count)]))
                .whereField("shopId", isEqualTo: shopId)
                .getDocuments(source: .server)
            for document in snapshot.documents {
                let data = document.data()
                let date = (data["updatedAt"] as? Timestamp)?.dateValue() ?? .distantPast
                if let photo = CafePhoto(urlString: data["photoURL"] as? String, date: date, isOwn: false) {
                    result.photos.append(photo)
                }
                if let rating = FeedService.rating(document), let friend = profiles[rating.userId] {
                    result.entries.append(.init(friend: friend, rating: rating))
                }
                guard let raw = data["ratings"] as? [String: Int],
                      let stars = ShopSummary.normalized(raw) else { continue }
                let change = ShopSummary.change(from: nil, to: stars)
                result.summary = result.summary.applying(change)
                if Self.countedRatings(in: data) == nil {
                    result.uncounted = result.uncounted.applying(change)
                }
            }
        }
        return result
    }

    private static var adding: Set<String> = []

    /// Ratings saved before totals existed are added once. Each person can only add their own.
    /// Returns true if the totals changed.
    @discardableResult
    func addOlderRating(id: String, data: [String: Any], user: String) async -> Bool {
        guard data["inSummary"] as? Bool != true, data["userId"] as? String == user,
              let shopId = data["shopId"] as? String, id == "\(user)_\(shopId)",
              let raw = data["ratings"] as? [String: Int], let stars = ShopSummary.normalized(raw),
              Self.adding.insert(id).inserted else { return false }
        defer { Self.adding.remove(id) }
        let batch = db.batch()
        // updatedAt stays the same, so this doesn't repost the rating to friends' feeds.
        batch.updateData(["inSummary": true, "ratings": stars], forDocument: db.collection("ratings").document(id))
        Self.add(ShopSummary.change(from: nil, to: stars), for: shopId, to: batch)
        do {
            try await batch.commit()
            return true
        } catch {
            return false
        }
    }

    /// The rules require matching totals whenever a counted rating changes.
    static func add(_ change: ShopSummary.Change, for shopId: String, to batch: WriteBatch) {
        guard !change.isEmpty else { return }
        batch.setData(increments(for: change), forDocument: Firestore.firestore().collection("shops").document(shopId), merge: true)
    }

    /// Read before any writes in the transaction so retries preserve all community contributions.
    static func add(_ change: ShopSummary.Change, for shopId: String, to transaction: Transaction) throws {
        guard !change.isEmpty else { return }
        let reference = Firestore.firestore().collection("shops").document(shopId)
        let data = try transaction.getDocument(reference).data() ?? [:]
        let current = ShopSummary(count: (data["count"] as? NSNumber)?.intValue ?? 0,
                                  sums: data["sums"] as? [String: Int] ?? [:],
                                  counts: data["counts"] as? [String: Int] ?? [:])
        let next = current.applying(change)
        transaction.setData(["count": next.count, "sums": next.sums, "counts": next.counts], forDocument: reference)
    }

    private static func increments(for change: ShopSummary.Change) -> [String: Any] {
        func categories(_ values: [String: Int]) -> [String: Any] {
            Dictionary(uniqueKeysWithValues: ShopSummary.categories.map {
                ($0, FieldValue.increment(Int64(values[$0] ?? 0)))
            })
        }
        return ["count": FieldValue.increment(Int64(change.count)),
                "sums": categories(change.sums), "counts": categories(change.counts)]
    }

    /// A rating's category scores if it's included in its shop's totals.
    static func countedRatings(in data: [String: Any]?) -> [String: Int]? {
        guard let data, data["inSummary"] as? Bool == true else { return nil }
        return data["ratings"] as? [String: Int] ?? [:]
    }
}
