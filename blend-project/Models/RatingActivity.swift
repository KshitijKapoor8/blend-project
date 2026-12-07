import Foundation

/// What posting a rating means for the Feed and Profile: a first rating of a shop, a revisit, or a plain edit.
///
/// Stored on the rating document (`ratings/<uid>_<shopId>`):
/// - `activity`: "new" or "revisit", the last thing posted to the Feed.
/// - `postedAt`: when that was posted. The Feed sorts by it, so editing a rating doesn't repost it.
/// - `ratingCount`: how many times the shop has been rated (the first rating plus each revisit).
/// - `visitCount` (see `VisitCount`): also goes up by one on a revisit.
enum RatingActivity {
    static let activityField = "activity"
    static let postedAtField = "postedAt"
    static let ratingCountField = "ratingCount"
    static let newRating = "new"
    static let revisit = "revisit"

    /// Counts to save when posting. `existing` is the rating as stored before this post (nil if none).
    /// Returns nil for a plain edit: no new visit, nothing reposted.
    static func counts(existing: [String: Any]?, isRevisit: Bool) -> (visits: Int, ratings: Int, activity: String)? {
        guard let existing else { return (1, 1, newRating) }
        guard isRevisit else { return nil }
        return (VisitCount.current(existing) + 1, ratingsGiven(existing) + 1, revisit)
    }

    /// Ratings given for one shop. Ratings saved before this was counted are one rating.
    static func ratingsGiven(_ rating: [String: Any]) -> Int {
        max(1, (rating[ratingCountField] as? NSNumber)?.intValue ?? 1)
    }

    /// True for a revisit, false for a first rating, nil for ratings saved before this was stored.
    static func isRevisit(_ rating: [String: Any]) -> Bool? {
        switch rating[activityField] as? String {
        case revisit?: return true
        case newRating?: return false
        default: return nil
        }
    }

    /// Preserve how a legacy post appeared before an edit changes its updatedAt timestamp.
    static func preservedActivity(_ rating: [String: Any], createdAt: Date?, updatedAt: Date?) -> String {
        if let marked = isRevisit(rating) { return marked ? revisit : newRating }
        guard let updatedAt else { return newRating }
        return updatedAt.timeIntervalSince(createdAt ?? updatedAt) > 60 ? revisit : newRating
    }

    /// Profile numbers: each rating document is one shop; ratings add up first ratings and revisits.
    static func profileTotals(_ ratings: [[String: Any]]) -> (shops: Int, ratings: Int) {
        (ratings.count, ratings.reduce(0) { $0 + ratingsGiven($1) })
    }
}
