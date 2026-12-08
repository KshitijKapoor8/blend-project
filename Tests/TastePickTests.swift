// Run from the repo root using the command in README.md. No Firebase or network access.
import CoreLocation
import MapKit

@main
struct TastePickTests {
    static func main() {
        func cafe(_ name: String, _ miles: Double) -> NearbyCafe {
            let item = MKMapItem(location: CLLocation(latitude: 30.28, longitude: -97.74), address: nil)
            item.name = name
            return NearbyCafe(mapItem: item, distanceMeters: miles * 1609.344)
        }
        func summary(_ ratings: [[String: Int]]) -> ShopSummary {
            ratings.reduce(ShopSummary()) { $0.applying(ShopSummary.change(from: nil, to: $1)) }
        }
        func stars(_ p: Int, _ v: Int, _ s: Int, _ se: Int, _ l: Int) -> [String: Int] {
            ["product": p, "vibe": v, "service": s, "seating": se, "location": l]
        }
        let cozy = cafe("Cozy", 1.0)
        let strong = cafe("Strong", 0.5)
        let unrated = cafe("Unrated", 0.1)
        let lone = cafe("Lone", 0.2)
        let summaries = [
            "Cozy": summary(Array(repeating: stars(3, 5, 4, 5, 4), count: 6)),
            "Strong": summary(Array(repeating: stars(5, 3, 4, 3, 4), count: 6)),
            "Lone": summary([stars(5, 5, 5, 5, 5)]),
        ]
        func names(_ weights: [String: Double], rated: Set<String> = []) -> [String] {
            TastePicker.rank([cozy, strong, unrated, lone], shopID: { $0.mapItem.name ?? "" },
                             summaries: summaries, weights: weights, ratedByYou: rated).map(\.shopID)
        }
        let vibeFirst = ["product": 0.1, "vibe": 0.5, "service": 0.1, "seating": 0.2, "location": 0.1]
        let productFirst = ["product": 0.6, "vibe": 0.1, "service": 0.1, "seating": 0.1, "location": 0.1]

        // Preferences change the winner.
        precondition(names(vibeFirst).first == "Cozy")
        precondition(names(productFirst).first == "Strong")
        // Cafés nobody has rated can't be scored.
        precondition(!names(vibeFirst).contains("Unrated"))
        // One perfect review is pulled toward an average café and doesn't win.
        precondition(names(vibeFirst).first != "Lone" && names(productFirst).first != "Lone")
        // Somewhere you've already rated drops below new places.
        precondition(names(vibeFirst, rated: ["Cozy"]).last == "Cozy")

        let pick = TastePicker.rank([cozy], shopID: { $0.mapItem.name ?? "" }, summaries: summaries, weights: vibeFirst)[0]
        precondition(pick.reasonKey == "vibe")
        precondition((0...100).contains(pick.matchPercent))
        precondition(TastePicker.rank([cozy], shopID: { $0.mapItem.name ?? "" }, summaries: summaries, weights: productFirst)[0]
            .reasonKey == "vibe", "Product is weak here; among equally weighted strengths, the best one is the reason")
        print("Taste pick checks passed.")
    }
}
