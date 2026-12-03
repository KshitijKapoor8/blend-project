import MapKit

/// Loads cafés a page at a time, working outward from the center, so requests
/// are only made for the cafés someone scrolls to.
@MainActor
final class CafePager {
    private let area: CafeSearchArea
    private let service: CafeSearchService
    private var found: [MKMapItem] = []
    private var pending: [CafeSearchTile]?
    /// How far out Apple's nearby request has already covered.
    private var closestReach = 0.0
    private let pageSize = 25
    /// Apple allows about 50 requests a minute, so one page uses only a few.
    private let requestsPerPage = 12
    /// Apple returns at most 25 text results; a piece this full probably has more.
    private let fullCount = 20

    init(area: CafeSearchArea, service: CafeSearchService) {
        self.area = area
        self.service = service
    }

    var hasMore: Bool { pending?.isEmpty == false }

    /// Nearest first. Cafés past the closest unsearched piece wait, so later pages add to the end.
    var cafes: [NearbyCafe] {
        let all = NearbyCafe.filtered(found, in: area)
        guard hasMore, let next = pending?.map({ $0.distance(from: area) }).min() else { return all }
        let reach = max(next, closestReach)
        return all.filter { $0.distanceMeters <= reach }
    }

    private func isCovered(_ tile: CafeSearchTile) -> Bool {
        tile.farthestDistance(from: area) <= closestReach
    }

    /// On failure, everything loaded so far is kept and the same pieces are tried again next time.
    func loadMore() async throws {
        if pending == nil {
            let whole = CafeSearchTile.covering(area)
            async let closestItems = service.items(center: area.coordinate, radius: area.radiusMeters)
            async let wholeItems = service.items(in: whole.rect)
            // The nearby request only adds to the text search, so it may fail.
            let closest = (try? await closestItems) ?? []
            let wide = try await wholeItems
            try Task.checkCancellation()
            found = closest + wide.filter { $0.pointOfInterestCategory == .cafe }
            let distances = NearbyCafe.filtered(closest, in: area).map(\.distanceMeters)
            closestReach = distances.count >= pageSize ? distances.max() ?? 0 : 0
            // A quiet area fits in this one search. Otherwise start with larger pieces where cafés are sparse.
            pending = wide.count < fullCount ? []
                : whole.pieces(in: area, smallestMeters: distances.count < pageSize ? 16_000 : 1_000)
                .filter { !isCovered($0) }
            if cafes.count >= pageSize { return }
        }
        let target = cafes.count + pageSize
        var requests = 0
        while hasMore, requests < (cafes.isEmpty ? requestsPerPage * 2 : requestsPerPage), cafes.count < target {
            let queue = (pending ?? []).sorted { $0.distance(from: area) < $1.distance(from: area) }
            let group = Array(queue.prefix(4))
            requests += group.count
            let tasks = group.map { tile in Task { try await service.items(in: tile.rect) } }
            var results: [[MKMapItem]] = []
            var failure: Error?
            for task in tasks {
                do { results.append(try await task.value) } catch { failure = error }
            }
            try Task.checkCancellation()
            if let failure { throw failure }
            var remaining = Array(queue.dropFirst(group.count))
            for (tile, items) in zip(group, results) {
                found += items.filter { $0.pointOfInterestCategory == .cafe }
                if items.count >= fullCount, tile.canSplit { remaining += tile.split(in: area).filter { !isCovered($0) } }
            }
            pending = remaining
        }
    }
}
