import FirebaseFirestore

/// "Log visit": adds a visit to a rating you've already made and posts it to friends' Feed
/// as a small "is back at" card with the visit number. Your stars, comment and photo don't change.
enum VisitLogService {
    enum Failure: Error { case notRated }

    /// Returns the new visit count. Throws `Failure.notRated` if there's no rating to add the visit to.
    @MainActor
    static func log(ratingID: String) async throws -> Int {
        let db = Firestore.firestore()
        let reference = db.collection("ratings").document(ratingID)
        let result = try await db.runTransaction { transaction, errorPointer in
            do {
                let snapshot = try transaction.getDocument(reference)
                guard let visit = RatingActivity.loggedVisit(existing: snapshot.data()) else {
                    errorPointer?.pointee = NSError(domain: "VisitLog", code: 1)
                    return nil
                }
                // updatedAt stays put: the rating itself wasn't edited. postedAt moves the post to the top of the Feed.
                transaction.updateData([
                    VisitCount.field: visit.visits,
                    RatingActivity.activityField: visit.activity,
                    RatingActivity.postedAtField: FieldValue.serverTimestamp()
                ], forDocument: reference)
                return visit.visits
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        guard let count = result as? Int else { throw Failure.notRated }
        return count
    }
}
