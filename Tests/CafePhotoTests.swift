// Run from the repo root using the command in README.md. No Firebase access.
import Foundation

@main
struct CafePhotoTests {
    static func main() {
        func photo(_ age: Double, own: Bool = false) -> CafePhoto {
            CafePhoto(urlString: "https://example.com/\(age).jpg", date: Date(timeIntervalSince1970: 1_000 - age), isOwn: own)!
        }
        assert(CafePhoto(urlString: nil, date: Date(), isOwn: true) == nil)
        assert(CafePhoto(urlString: "", date: Date(), isOwn: true) == nil)
        assert(CafePhoto(urlString: "http://example.com/a.jpg", date: Date(), isOwn: true) == nil)
        assert(CafePhoto.gallery(own: nil, friends: []).isEmpty)
        assert(CafePhoto.gallery(own: photo(2, own: true), friends: [photo(3), photo(1)]) == [photo(1), photo(2, own: true), photo(3)])
        assert(CafePhoto.gallery(own: nil, friends: (0..<20).map { photo(Double($0)) }).count == 12)
        print("Café photo tests passed")
    }
}
