import Foundation

/// What posting a rating means for the Feed and Profile: a first rating of a shop, a revisit, or an edit.
///
/// Stored on the rating document (`ratings/<uid>_<shopId>`):
/// - `activity`: "new", "revisit" or "edit", the last thing done to the rating. The Feed shows a revisit
///   as a small "is back at" card and everything else (first rating, edit, older ratings) as a full rating card.
/// - `postedAt`: when it was last posted (first rating or revisit). The Feed sorts by it, so an edit stays in place.
/// - `ratingCount`: how many times the shop has been rated (the first rating plus each revisit).
/// - `visitCount` (see `VisitCount`): also goes up by one on a revisit or a logged visit ("Log visit").
enum RatingActivity {
    static let activityField = "activity"
    static let postedAtField = "postedAt"
    static let ratingCountField = "ratingCount"
    static let newRating = "new"
    static let revisit = "revisit"
    static let edit = "edit"

    /// Counts to save when posting. `existing` is the rating as stored before this post (nil if none).
    /// Returns nil for a plain edit: no new visit, nothing reposted.
    static func counts(existing: [String: Any]?, isRevisit: Bool) -> (visits: Int, ratings: Int, activity: String)? {
        guard let existing else { return (1, 1, newRating) }
        guard isRevisit else { return nil }
        return (VisitCount.current(existing) + 1, ratingsGiven(existing) + 1, revisit)
    }

    /// Fields to save when logging a visit without re-rating: one more visit, posted to the Feed as a revisit.
    /// Returns nil when the shop hasn't been rated: a visit can only be logged on an existing rating.
    /// The rating count stays the same, since nothing was rated.
    static func loggedVisit(existing: [String: Any]?) -> (visits: Int, activity: String)? {
        guard let existing, existing["ratings"] != nil else { return nil }
        return (VisitCount.current(existing) + 1, revisit)
    }

    /// Ratings given for one shop. Ratings saved before this was counted are one rating.
    static func ratingsGiven(_ rating: [String: Any]) -> Int {
        max(1, (rating[ratingCountField] as? NSNumber)?.intValue ?? 1)
    }

    /// True only when the last thing done was a revisit. First ratings, edits and older ratings are ratings.
    static func isRevisit(_ rating: [String: Any]) -> Bool {
        rating[activityField] as? String == revisit
    }

    /// Profile numbers: each rating document is one shop; ratings add up first ratings and revisits.
    static func profileTotals(_ ratings: [[String: Any]]) -> (shops: Int, ratings: Int) {
        (ratings.count, ratings.reduce(0) { $0 + ratingsGiven($1) })
    }
}
