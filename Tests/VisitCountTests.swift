// Run from the repo root using the command in README.md. No Firebase access.
import Foundation

@main
struct VisitCountTests {
    static func main() {
        assert(VisitCount.current([:]) == 1, "Older ratings count as one visit")
        assert(VisitCount.current(["visitCount": 4]) == 4)
        assert(VisitCount.current(["visitCount": 0]) == 1)
        assert(VisitCount.text(1) == "You’ve been here 1 time")
        assert(VisitCount.text(3) == "You’ve been here 3 times")
        assert(VisitCount.ordinal(1) == "1st visit" && VisitCount.ordinal(2) == "2nd visit")
        assert(VisitCount.ordinal(3) == "3rd visit" && VisitCount.ordinal(4) == "4th visit")
        assert(VisitCount.ordinal(11) == "11th visit" && VisitCount.ordinal(12) == "12th visit")
        assert(VisitCount.ordinal(13) == "13th visit" && VisitCount.ordinal(22) == "22nd visit")
        assert(VisitCount.ordinal(101) == "101st visit" && VisitCount.ordinal(111) == "111th visit")
        print("Visit count tests passed")
    }
}
