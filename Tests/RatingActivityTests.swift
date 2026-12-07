// Run from the repo root using the command in README.md. No Firebase access.
import Foundation

@main
struct RatingActivityTests {
    static func main() {
        let first = RatingActivity.counts(existing: nil, isRevisit: false)
        assert(first?.visits == 1 && first?.ratings == 1 && first?.activity == "new", "First rating is visit 1, rating 1")
        assert(RatingActivity.counts(existing: nil, isRevisit: true)?.activity == "new", "Can't revisit an unrated shop")
        assert(RatingActivity.counts(existing: ["visitCount": 2, "ratingCount": 2], isRevisit: false) == nil,
               "Plain edit adds nothing and isn't reposted")
        let again = RatingActivity.counts(existing: ["visitCount": 3, "ratingCount": 2], isRevisit: true)
        assert(again?.visits == 4 && again?.ratings == 3 && again?.activity == "revisit")
        let legacy = RatingActivity.counts(existing: [:], isRevisit: true)
        assert(legacy?.visits == 2 && legacy?.ratings == 2, "Older ratings count as one visit and one rating")

        assert(RatingActivity.loggedVisit(existing: nil) == nil, "Can't log a visit to an unrated shop")
        assert(RatingActivity.loggedVisit(existing: ["visitCount": 2]) == nil, "A visit needs a rating to add to")
        let logged = RatingActivity.loggedVisit(existing: ["ratings": ["product": 4], "visitCount": 2, "ratingCount": 2])
        assert(logged?.visits == 3 && logged?.activity == "revisit", "Logging a visit adds one and posts it as a revisit")
        assert(RatingActivity.loggedVisit(existing: ["ratings": ["vibe": 5]])?.visits == 2, "Older ratings were visit 1")

        assert(RatingActivity.isRevisit(["activity": "revisit"]))
        assert(!RatingActivity.isRevisit(["activity": "new"]))
        assert(!RatingActivity.isRevisit(["activity": "edit"]), "An edit is a rating")
        assert(!RatingActivity.isRevisit([:]), "Older ratings are ratings")

        let totals = RatingActivity.profileTotals([["ratingCount": 3], [:], ["ratingCount": 0]])
        assert(totals.shops == 3 && totals.ratings == 5, "3 shops; 3 + 1 + 1 ratings")
        assert(RatingActivity.profileTotals([]) == (0, 0))
        print("Rating activity tests passed")
    }
}
