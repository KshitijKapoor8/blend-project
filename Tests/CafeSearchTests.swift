// Run from the repo root using the command in README.md. No live Maps requests.
import CoreLocation
import MapKit

@main
struct CafeSearchTests {
    static func main() {
        let center = CLLocationCoordinate2D(latitude: 30.286, longitude: -97.742)
        let origin = CLLocation(latitude: center.latitude, longitude: center.longitude)
        let area = CafeSearchArea(name: "West Campus", coordinate: center, radiusMiles: 1)
        func cafe(_ name: String, northMeters: Double) -> MKMapItem {
            let coordinate = CLLocationCoordinate2D(latitude: center.latitude + northMeters / 111_000,
                                                    longitude: center.longitude)
            let item = MKMapItem(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude), address: nil)
            item.name = name
            return item
        }
        let near = cafe("Near", northMeters: 200)
        let far = cafe("Far", northMeters: 1_000)
        let outside = cafe("Outside", northMeters: 2_000)
        let results = NearbyCafe.filtered([outside, far, near, near], in: area)
        assert(results.map { $0.mapItem.name! } == ["Near", "Far"], "Exclude outside radius, remove duplicates, sort by distance")
        assert(results.first!.distanceMeters == origin.distance(from: near.location))
        assert(NearbyCafe.filtered([], in: area).isEmpty)
        let onEdge = origin.distance(from: far.location) / 1_609.344
        let edgeArea = CafeSearchArea(name: "Boundary", coordinate: center, radiusMiles: onEdge)
        assert(NearbyCafe.filtered([far], in: edgeArea).count == 1, "Include boundary")
        let narrowArea = CafeSearchArea(name: "Narrow", coordinate: center, radiusMiles: 0.5)
        assert(NearbyCafe.filtered([far, near], in: narrowArea).count == 1, "Changing radius changes results")
        assert(CafeSearchArea.validatedRadius("0.5") == 0.5)
        assert(CafeSearchArea.validatedRadius("50") == 50)
        assert(CafeSearchArea.validatedRadius("1,5", locale: Locale(identifier: "fr_FR")) == 1.5)
        for invalid in ["", "0", "-3", "0.49", "50.1", "nan", "inf", "3 miles", "3.2.1"] {
            assert(CafeSearchArea.validatedRadius(invalid) == nil, "Reject invalid radius: \(invalid)")
        }
        let nowhere = NearbyCafe.sorted([far, near, near], from: nil)
        assert(nowhere.count == 2 && nowhere.first!.distanceText == nil, "No distance without a location")
        assert(NearbyCafe.sorted([outside, near], from: center).map { $0.mapItem.name! } == ["Near", "Outside"], "No radius limit")
        let tile = CafeSearchTile.covering(area)
        let parts = tile.split(in: area)
        assert(parts.count == 4 && tile.radiusMeters >= area.radiusMeters)
        assert(abs(parts[0].radiusMeters - tile.radiusMeters / 2) < 50)
        for item in [near, far] {
            assert(parts.contains { $0.rect.contains(MKMapPoint(item.location.coordinate)) }, "Pieces cover the area")
        }
        assert(parts.flatMap { $0.split(in: area) }.flatMap { $0.split(in: area) }.count < 64, "Skips corners outside the circle")
        let wide = CafeSearchArea(name: "Wide", coordinate: center, radiusMiles: 50)
        let pieces = CafeSearchTile.covering(wide).pieces(in: wide)
        assert(pieces.count < 150, "Wide areas stay manageable: \(pieces.count)")
        for miles in [0.1, 1.0, 10, 49] {
            var point = MKMapPoint(cafe("Any", northMeters: miles * 1_609).location.coordinate)
            point.x += 1_000 // Off the line between two pieces.
            assert(pieces.filter { $0.rect.contains(point) }.count == 1, "Every spot is in one piece")
        }
        assert(pieces.filter { $0.distance(from: wide) == 0 }.allSatisfy { $0.radiusMeters < 1_000 }, "Small near the middle")
        print("All cafe search checks passed.")
    }
}
