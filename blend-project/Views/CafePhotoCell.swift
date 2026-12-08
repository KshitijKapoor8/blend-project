import UIKit

final class CafePhotoCell: UICollectionViewCell {
    private let imageView = UIImageView()
    private var task: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .blendPlaceholder
        contentView.cornerRadius = 12
        contentView.clipsToBounds = true
        imageView.contentMode = .scaleAspectFill
        imageView.frame = contentView.bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.addSubview(imageView)
        isAccessibilityElement = true
        accessibilityTraits = .image
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        task?.cancel()
        imageView.image = nil
    }

    func show(_ photo: CafePhoto) {
        accessibilityLabel = photo.isOwn ? "Your photo of this café" : "A friend’s photo of this café"
        task?.cancel()
        task = Task { [weak self] in
            let image = await FeedImageLoader.shared.image(for: photo.url)
            guard !Task.isCancelled else { return }
            self?.imageView.image = image
        }
    }
}
