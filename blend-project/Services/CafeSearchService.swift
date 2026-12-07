import MapKit

@MainActor
final class CafeSearchService {
    private var searches: [MKLocalSearch] = []
    func cancel() {
        searches.forEach { $0.cancel() }
        searches = []
    }

    /// One search box for both: cafés whose name matches the text, then cafés near it as a place.
    /// "Blue Bottle" finds the chain; "Austin, TX" or "78701" finds cafés there.
    func cafes(matching text: String, origin: CLLocationCoordinate2D?) async throws -> [NearbyCafe] {
        cancel()
        async let named = namedCafes(text, origin: origin)
        async let nearby = cafesNear(text, origin: origin)
        var found: [NearbyCafe] = []
        var failures: [Error] = []
        do { found += try await named } catch { failures.append(error) }
        // A plain name like "Blue Bottle" can also match some street; only add cafés near it as a
        // place when the name found nothing or the text reads like an address ("Austin, TX", "78701").
        let looksLikePlace = text.contains(",") || text.contains(where: \.isNumber)
        do {
            let near = try await nearby
            if found.isEmpty || looksLikePlace { found += near }
        } catch { failures.append(error) }
        try Task.checkCancellation()
        if found.isEmpty, let failure = failures.first { throw failure }
        var seen = Set<String>()
        return found.filter { seen.insert(CafeIdentity.shopID(for: $0.mapItem)).inserted }
    }

    /// Cafes anywhere whose name matches, such as "Stumptown" or "Blue Bottle New York".
    private func namedCafes(_ name: String, origin: CLLocationCoordinate2D?) async throws -> [NearbyCafe] {
        // The second wording finds cafes when the text is also a place name, like "Denver".
        let tasks = [name, name + " coffee"].map { text in
            Task { try await self.items(matching: text, origin: origin) }
        }
        var found: [MKMapItem] = []
        var failure: Error?
        for task in tasks {
            do { found += try await task.value } catch { failure = error }
        }
        try Task.checkCancellation()
        if found.isEmpty, let failure { throw failure }
        return NearbyCafe.sorted(found.filter { $0.pointOfInterestCategory == .cafe }, from: origin)
    }

    /// Cafes closest to an address, city, or ZIP code anywhere.
    private func cafesNear(_ address: String, origin: CLLocationCoordinate2D?) async throws
        -> [NearbyCafe]
    {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = address
        request.resultTypes = .address
        guard let place = try await start(MKLocalSearch(request: request)).first?.location else {
            return []
        }
        let near = CafeSearchArea(name: address, coordinate: place.coordinate, radiusMiles: 5)
        async let closest = items(center: place.coordinate, radius: near.radiusMeters)
        async let wider = items(in: CafeSearchTile.covering(near).rect)
        let found = try await closest + wider.filter { $0.pointOfInterestCategory == .cafe }
        try Task.checkCancellation()
        // Ordered by the searched address; the distance shown is still from the chosen location.
        return NearbyCafe.sorted(found, from: place.coordinate).map {
            NearbyCafe($0.mapItem, from: origin)
        }
    }

    func items(center: CLLocationCoordinate2D, radius: Double) async throws -> [MKMapItem] {
        let request = MKLocalPointsOfInterestRequest(center: center, radius: radius)
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.cafe])
        return try await start(MKLocalSearch(request: request))
    }

    func items(in rect: MKMapRect) async throws -> [MKMapItem] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "coffee"
        request.resultTypes = .pointOfInterest
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.cafe])
        request.region = MKCoordinateRegion(rect)
        request.regionPriority = .required
        return try await start(MKLocalSearch(request: request))
    }

    private func items(matching text: String, origin: CLLocationCoordinate2D?) async throws
        -> [MKMapItem]
    {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.resultTypes = .pointOfInterest
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.cafe])
        if let origin {
            request.region = MKCoordinateRegion(
                center: origin, latitudinalMeters: 20_000, longitudinalMeters: 20_000)
            request.regionPriority = .default
        }
        return try await start(MKLocalSearch(request: request))
    }

    private func start(_ search: MKLocalSearch) async throws -> [MKMapItem] {
        try Task.checkCancellation()
        searches.append(search)
        defer { searches.removeAll { $0 === search } }
        do {
            return try await search.start().mapItems
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []
        }
    }
}
