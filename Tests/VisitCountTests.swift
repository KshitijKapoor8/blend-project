// Run from the repo root using the command in README.md. No Firebase access.
import Foundation

@main
struct VisitCountTests {
    static func main() {
        assert(VisitCount.current([:]) == 1, "Older ratings count as one visit")
        assert(VisitCount.current(["visitCount": 4]) == 4)
        assert(VisitCount.current(["visitCount": 0]) == 1)
        print("Visit count tests passed")
    }
}
