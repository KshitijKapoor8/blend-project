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

        assert(RatingActivity.isRevisit(["activity": "revisit"]) == true)
        assert(RatingActivity.isRevisit(["activity": "new"]) == false)
        assert(RatingActivity.isRevisit([:]) == nil)

        let firstDate = Date(timeIntervalSince1970: 1_700_000_000)
        assert(RatingActivity.preservedActivity([:], createdAt: firstDate, updatedAt: firstDate) == "new")
        assert(RatingActivity.preservedActivity([:], createdAt: firstDate, updatedAt: firstDate.addingTimeInterval(120)) == "revisit")
        assert(RatingActivity.preservedActivity(["activity": "new"], createdAt: firstDate, updatedAt: firstDate.addingTimeInterval(120)) == "new")
        assert(RatingActivity.preservedActivity([:], createdAt: nil, updatedAt: firstDate) == "new")
        assert(RatingActivity.preservedActivity([:], createdAt: nil, updatedAt: nil) == "new")

        let totals = RatingActivity.profileTotals([["ratingCount": 3], [:], ["ratingCount": 0]])
        assert(totals.shops == 3 && totals.ratings == 5, "3 shops; 3 + 1 + 1 ratings")
        assert(RatingActivity.profileTotals([]) == (0, 0))
        print("Rating activity tests passed")
    }
}
