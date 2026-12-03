// Run from the repo root using the command in README.md. No Firebase access.
import Foundation

@main
struct TasteProfileTests {
    static func main() {
        let ratings = [["vibe": 5, "product": 4, "service": 0], ["vibe": 2, "product": 4], ["vibe": 9]]
        assert(TasteProfile.average(of: "vibe", in: ratings) == 3.5, "Averages valid stars only")
        assert(TasteProfile.average(of: "product", in: ratings) == 4)
        assert(TasteProfile.average(of: "service", in: ratings) == nil, "Zero means not rated")
        assert(TasteProfile.average(of: "seating", in: ratings) == nil)
        assert(TasteProfile.average(of: "vibe", in: []) == nil)
        print("Taste profile tests passed")
    }
}
