// Run from the repo root using the command in README.md. No Firebase access.
import Foundation

@main
struct ShopSummaryTests {
    static func main() {
        func stars(_ p: Int, _ v: Int, _ s: Int, _ se: Int, _ l: Int) -> [String: Int] {
            ["product": p, "vibe": v, "service": s, "seating": se, "location": l]
        }
        let empty = ShopSummary()
        assert(empty.blendScore == nil && empty.average("vibe") == nil, "No ratings, no score")

        // Two people rate; one leaves location at 0 stars.
        var shop = empty.applying(ShopSummary.change(from: nil, to: stars(5, 4, 4, 3, 0)))
        shop = shop.applying(ShopSummary.change(from: nil, to: stars(3, 5, 4, 5, 4)))
        assert(shop.count == 2)
        assert(shop.average("product") == 4.0)
        assert(shop.average("location") == 4.0, "0 stars means not rated, so it doesn't lower the average")
        assert(shop.counts["location"] == 1)
        assert(shop.blendScore == (4.0 + 4.5 + 4.0 + 4.0 + 4.0) / 5, "Mean of category averages")

        // Re-rating changes by the difference; deleting takes the rating back out.
        let reRate = ShopSummary.change(from: stars(5, 4, 4, 3, 0), to: stars(4, 4, 4, 3, 5))
        assert(reRate.count == 0 && reRate.sums["product"] == -1 && reRate.sums["location"] == 5 && reRate.counts["location"] == 1)
        shop = shop.applying(reRate)
        assert(shop.average("location") == 4.5)
        shop = shop.applying(ShopSummary.change(from: stars(3, 5, 4, 5, 4), to: nil))
        assert(shop.count == 1 && shop.sums == stars(4, 4, 4, 3, 5) && shop.counts == stars(1, 1, 1, 1, 1))
        assert(ShopSummary.change(from: stars(1, 2, 3, 4, 5), to: stars(1, 2, 3, 4, 5)).isEmpty, "Unchanged rating, nothing to write")
        assert(!ShopSummary.change(from: nil, to: stars(0, 0, 0, 0, 0)).isEmpty, "Still counts as a rating")

        // Regression: one person's score must equal the community score for that one rating.
        for partial in [stars(5, 0, 0, 0, 0), stars(5, 1, 0, 0, 0), stars(0, 4, 3, 0, 2), stars(5, 4, 3, 2, 1)] {
            let own = BlendScore.starAverage(ratings: partial.mapValues(Double.init))!
            let community = empty.applying(ShopSummary.change(from: nil, to: partial)).weightedScore!
            assert(abs(own - community) < 0.000001, "Personal and community scores handle blanks consistently")
        }
        let uneven = empty.applying(ShopSummary.change(from: nil, to: stars(5, 1, 0, 0, 0)))
        assert(abs(uneven.weightedScore! - (5 * 0.40 + 1 * 0.25) / 0.65) < 0.0001, "Weighted like one rating, blanks skipped")
        assert(uneven.adding(uneven).count == 2 && uneven.adding(empty) .count == 1)
        assert(uneven.adding(uneven).average("product") == 5)
        assert(empty.weightedScore == nil)
        assert(ShopSummary.normalized(["vibe": 3]) == stars(0, 3, 0, 0, 0))
        assert(ShopSummary.normalized(["vibe": 9]) == nil)

        func line(_ names: [String]) -> String { ShopSummary.visitorsLine(names).map(\.text).joined() }
        assert(line([]) == "")
        assert(line(["Karnika Choudhury"]) == "Karnika has been here")
        assert(line(["Karnika C", "Pranav T"]) == "Karnika and Pranav have been here")
        assert(line(["Karnika", "Pranav", "Kshitij"]) == "Karnika, Pranav and Kshitij have been here")
        assert(line(["A", "B", "C", "D", "E"]) == "A, B and 3 others have been here")
        assert(ShopSummary.visitorsLine(["Karnika", "Pranav"]).filter(\.bold).map(\.text) == ["Karnika", "Pranav"], "Names in bold")
        print("All shop summary checks passed.")
    }
}
