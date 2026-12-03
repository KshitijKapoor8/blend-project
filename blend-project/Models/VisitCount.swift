import Foundation

/// How many times someone has been to a café, stored on their rating of it.
enum VisitCount {
    static let field = "visitCount"

    /// Ratings saved before visits were counted have no number; rating a café means at least one visit.
    static func current(_ rating: [String: Any]) -> Int {
        max(1, (rating[field] as? NSNumber)?.intValue ?? 1)
    }
}
