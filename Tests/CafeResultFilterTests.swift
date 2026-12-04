import CoreLocation
import MapKit

@main
struct CafeResultFilterTests {
    static func main() {
        func cafe(_ name: String, latitude: Double, distance: Double) -> NearbyCafe {
            let item = MKMapItem(location: CLLocation(latitude: latitude, longitude: -97.74), address: nil)
            item.name = name
            return NearbyCafe(mapItem: item, distanceMeters: distance)
        }
        let first = cafe("Coffee One", latitude: 30.28, distance: 100)
        let second = cafe("Coffee Two", latitude: 30.29, distance: 200)
        let third = cafe("Other Café", latitude: 30.30, distance: 300)
        let cafes = [first, second, third]
        let saved: Set<String> = [CafeIdentity.shopID(for: first.mapItem)]
        func names(_ query: String, _ visit: CafeVisitFilter, _ ids: Set<String> = []) -> [String] {
            CafeResultFilter.apply(cafes, query: query, visit: visit, ratedShopIDs: ids).compactMap { $0.mapItem.name }
        }
        precondition(names("", .all, saved) == ["Coffee One", "Coffee Two", "Other Café"])
        precondition(names("", .rated, saved) == ["Coffee One"])
        precondition(names("", .notSaved, saved) == ["Coffee Two", "Other Café"])
        precondition(names("  COFFEE  ", .notSaved, saved) == ["Coffee Two"])
        precondition(names("Other", .rated, saved).isEmpty)
        precondition(names("", .rated).isEmpty)
        precondition(names("", .notSaved).count == 3)
        precondition(CafeResultFilter.apply([], query: "", visit: .all, ratedShopIDs: saved).isEmpty)
        precondition(CafeIdentity.shopID(for: first.mapItem) != CafeIdentity.shopID(for: second.mapItem))
        let street = MKMapItem(location: CLLocation(latitude: 30.31, longitude: -97.74),
                               address: MKAddress(fullAddress: "211 San Antonio St, Austin, TX", shortAddress: nil))
        street.name = "Walk-Up"
        let addressed = NearbyCafe(mapItem: street, distanceMeters: 400)
        func found(_ query: String, _ field: CafeSearchField) -> Int {
            CafeResultFilter.apply(cafes + [addressed], query: query, visit: .all, ratedShopIDs: [], field: field).count
        }
        precondition(found("san antonio", .address) == 1)
        precondition(found("san antonio", .name) == 0)
        precondition(found("Coffee", .address) == 0)
        print("Cafe filter checks passed.")
    }
}
