import UIKit

/// One circular profile-photo implementation for feed cards and their post pages.
final class FeedAvatarView: AvatarLabel {
    private let photo = UIImageView()
    private var task: Task<Void, Never>?
    private var request = UUID()
    var imageLoader: @MainActor (URL) async -> UIImage? = { await FeedImageLoader.shared.image(for: $0) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        photo.contentMode = .scaleAspectFill
        photo.isHidden = true
        photo.isAccessibilityElement = false
        photo.accessibilityIdentifier = "feedProfilePhoto"
        photo.translatesAutoresizingMaskIntoConstraints = false
        addSubview(photo)
        NSLayoutConstraint.activate([
            photo.leadingAnchor.constraint(equalTo: leadingAnchor),
            photo.trailingAnchor.constraint(equalTo: trailingAnchor),
            photo.topAnchor.constraint(equalTo: topAnchor),
            photo.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

    func reset() {
        request = UUID()
        task?.cancel()
        task = nil
        photo.image = nil
        photo.isHidden = true
    }

    func show(_ profile: FriendProfile) {
        reset()
        text = profile.initials
        guard let url = profile.photoURL else { return }
        let id = request
        let load = imageLoader
        task = Task { [weak self] in
            let image = await load(url)
            guard !Task.isCancelled, let self, self.request == id else { return }
            self.photo.image = image
            self.photo.isHidden = image == nil
        }
    }
}
