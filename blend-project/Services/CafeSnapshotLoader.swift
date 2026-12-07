import MapKit
import UIKit

/// A street-level picture of a café from Apple's Look Around, where Apple has imagery.
/// Discover asks only for the few cards on screen, and each café is fetched at most once per launch.
@MainActor
final class CafeSnapshotLoader {
    static let shared = CafeSnapshotLoader()
    private var images: [String: UIImage] = [:]
    private var unavailable: Set<String> = []
    private var inFlight: [String: Task<UIImage?, Never>] = [:]

    func image(for cafe: NearbyCafe, size: CGSize) async -> UIImage? {
        let id = CafeIdentity.shopID(for: cafe.mapItem)
        if let image = images[id] { return image }
        if unavailable.contains(id) { return nil }
        if let task = inFlight[id] { return await task.value }
        let item = cafe.mapItem
        let task = Task { @MainActor () -> UIImage? in
            do {
                guard let scene = try await MKLookAroundSceneRequest(mapItem: item).scene else { return nil }
                let options = MKLookAroundSnapshotter.Options()
                options.size = size
                options.pointOfInterestFilter = .excludingAll
                return try await MKLookAroundSnapshotter(scene: scene, options: options).snapshot.image
            } catch {
                return nil
            }
        }
        inFlight[id] = task
        let image = await task.value
        inFlight[id] = nil
        if let image { images[id] = image } else { unavailable.insert(id) }
        return image
    }
}
