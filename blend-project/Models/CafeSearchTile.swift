import MapKit

/// A square piece of the search area. Apple Maps limits results per request,
/// so a piece that fills up is split into four smaller ones.
struct CafeSearchTile {
    let rect: MKMapRect

    static func covering(_ area: CafeSearchArea) -> CafeSearchTile {
        CafeSearchTile(rect: MKCircle(center: area.coordinate, radius: area.radiusMeters).boundingMapRect)
    }

    var center: CLLocationCoordinate2D { MKMapPoint(x: rect.midX, y: rect.midY).coordinate }

    /// Reaches the corners, so nothing in the square is missed.
    var radiusMeters: Double {
        let middle = MKMapPoint(x: rect.midX, y: rect.midY)
        return max(middle.distance(to: MKMapPoint(x: rect.minX, y: rect.minY)),
                   middle.distance(to: MKMapPoint(x: rect.minX, y: rect.maxY)))
    }

    private var sideMeters: Double { radiusMeters * 2.0.squareRoot() }

    /// Stops at about a quarter mile, so a very crowded block can't split forever.
    var canSplit: Bool { sideMeters > 400 }

    /// Meters from the middle of the search to the closest part of this square.
    func distance(from area: CafeSearchArea) -> Double {
        let origin = MKMapPoint(area.coordinate)
        return origin.distance(to: MKMapPoint(x: min(max(origin.x, rect.minX), rect.maxX),
                                              y: min(max(origin.y, rect.minY), rect.maxY)))
    }

    /// Meters from the middle of the search to the farthest corner of this square.
    func farthestDistance(from area: CafeSearchArea) -> Double {
        let origin = MKMapPoint(area.coordinate)
        return origin.distance(to: MKMapPoint(x: origin.x < rect.midX ? rect.maxX : rect.minX,
                                              y: origin.y < rect.midY ? rect.maxY : rect.minY))
    }

    /// Small squares near the middle and larger ones farther out.
    func pieces(in area: CafeSearchArea, smallestMeters: Double = 1_000) -> [CafeSearchTile] {
        split(in: area).flatMap { tile in
            tile.sideMeters > max(smallestMeters, tile.distance(from: area) * 1.2)
                ? tile.pieces(in: area, smallestMeters: smallestMeters) : [tile]
        }
    }

    /// The four quarters that touch the search circle.
    func split(in area: CafeSearchArea) -> [CafeSearchTile] {
        let size = MKMapSize(width: rect.width / 2, height: rect.height / 2)
        return [(0.0, 0.0), (1, 0), (0, 1), (1, 1)].map { x, y in
            CafeSearchTile(rect: MKMapRect(origin: MKMapPoint(x: rect.minX + x * size.width, y: rect.minY + y * size.height), size: size))
        }.filter { $0.distance(from: area) <= area.radiusMeters }
    }
}
