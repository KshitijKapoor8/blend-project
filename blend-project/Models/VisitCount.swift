import Foundation

/// How many times someone has been to a café, stored on their rating of it.
enum VisitCount {
    static let field = "visitCount"

    static func text(_ count: Int) -> String {
        "You’ve been here \(count) \(count == 1 ? "time" : "times")"
    }

    /// Ratings saved before visits were counted have no number; rating a café means at least one visit.
    static func current(_ rating: [String: Any]) -> Int {
        max(1, (rating[field] as? NSNumber)?.intValue ?? 1)
    }

    /// "1st visit", "2nd visit", "11th visit", "23rd visit": the Feed's visit badge.
    static func ordinal(_ count: Int) -> String {
        let suffix: String
        switch (count % 10, count % 100) {
        case (_, 11...13): suffix = "th"
        case (1, _): suffix = "st"
        case (2, _): suffix = "nd"
        case (3, _): suffix = "rd"
        default: suffix = "th"
        }
        return "\(count)\(suffix) visit"
    }
}
