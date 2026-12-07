import UIKit

/// The top of a post's page: who posted, the photo, every category rating, the review, and the like button.
final class FeedPostHeader: UIView {
    private let avatar = FeedAvatarView()
    private let headline = UILabel()
    private let age = UILabel()
    private let photo = UIImageView()
    private let ratings = RatingSummaryCard(title: "Ratings")
    private let review = UILabel()
    private let like = UIButton(type: .system)
    private let commentsHeading = UILabel()
    private var photoTask: Task<Void, Never>?

    var onLike: (() -> Void)?

    init(item: FeedItem, avatarLoader: @escaping @MainActor (URL) async -> UIImage? = { await FeedImageLoader.shared.image(for: $0) }) {
        super.init(frame: .zero)
        let rating = item.rating

        avatar.imageLoader = avatarLoader
        avatar.show(item.author)
        avatar.backgroundColor = item.kind == .review ? .blendLatte : .blendHighlight
        avatar.font = .preferredFont(forTextStyle: .subheadline)
        avatar.textAlignment = .center
        avatar.textColor = .blendInk
        avatar.isAccessibilityElement = false
        avatar.widthAnchor.constraint(equalToConstant: 44).isActive = true
        avatar.heightAnchor.constraint(equalTo: avatar.widthAnchor).isActive = true

        let verb = item.kind == .revisit ? (item.isOwn ? " are back at " : " is back at ") : " rated "
        headline.attributedText = FeedCardCell.headline(item.displayName, verb, rating.shopName)
        headline.numberOfLines = 0
        headline.textColor = .blendInk
        headline.adjustsFontForContentSizeCategory = true

        age.text = FeedItem.shortAge(item.date)
        age.font = .preferredFont(forTextStyle: .subheadline)
        age.adjustsFontForContentSizeCategory = true
        age.textColor = .blendMuted
        age.setContentHuggingPriority(.required, for: .horizontal)
        age.setContentCompressionResistancePriority(.required, for: .horizontal)

        let header = UIStackView(arrangedSubviews: [avatar, headline, age])
        header.spacing = 12
        header.alignment = .center

        photo.backgroundColor = .blendPlaceholder
        photo.contentMode = .scaleAspectFill
        photo.cornerRadius = 12
        photo.clipsToBounds = true
        photo.isAccessibilityElement = true
        photo.accessibilityLabel = item.isOwn ? "Your photo of \(rating.shopName)" : "\(item.author.name)'s photo of \(rating.shopName)"
        let ratio = photo.heightAnchor.constraint(equalTo: photo.widthAnchor, multiplier: 0.62)
        ratio.priority = .init(999)
        ratio.isActive = true
        photo.isHidden = rating.photoURL == nil
        if let url = rating.photoURL {
            photoTask = Task { [weak self] in
                let image = await FeedImageLoader.shared.image(for: url)
                guard !Task.isCancelled else { return }
                self?.photo.image = image
            }
        }

        // Every category, not just the top three the feed card shows. Blank categories read "—".
        ratings.showStars(rating.categories.filter { $0.value > 0 })
        ratings.overall.text = String(format: "★ %.1f / 5 overall", rating.score)
        ratings.detail.text = rating.visitCount > 1 ? VisitCount.ordinal(rating.visitCount) : nil
        ratings.detail.isHidden = rating.visitCount <= 1
        ratings.isHidden = false

        review.text = rating.comment.isEmpty ? nil : "“\(rating.comment)”"
        review.isHidden = rating.comment.isEmpty
        review.font = .preferredFont(forTextStyle: .body)
        review.adjustsFontForContentSizeCategory = true
        review.textColor = .blendInk
        review.numberOfLines = 0

        var likeStyle = UIButton.Configuration.plain()
        likeStyle.imagePadding = 6
        likeStyle.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 8)
        likeStyle.baseForegroundColor = .blendEspresso
        like.configuration = likeStyle
        like.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        like.addAction(UIAction { [weak self] _ in self?.onLike?() }, for: .touchUpInside)

        commentsHeading.text = "Comments"
        commentsHeading.font = .preferredFont(forTextStyle: .headline)
        commentsHeading.adjustsFontForContentSizeCategory = true
        commentsHeading.textColor = .blendInk
        commentsHeading.accessibilityTraits = .header

        let likeRow = UIStackView(arrangedSubviews: [like, UIView()])
        let stack = UIStackView(arrangedSubviews: [header, photo, ratings, review, likeRow, commentsHeading])
        stack.axis = .vertical
        stack.spacing = 16
        stack.setCustomSpacing(4, after: likeRow)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        ])
    }

    required init?(coder: NSCoder) { fatalError("Use init(item:)") }

    deinit { photoTask?.cancel() }

    func setLike(liked: Bool, count: Int, enabled: Bool) {
        like.configuration?.image = UIImage(systemName: liked ? "heart.fill" : "heart")
        like.configuration?.title = count == 1 ? "1 like" : "\(count) likes"
        like.isEnabled = enabled
        like.accessibilityLabel = liked ? "Unlike" : "Like"
        like.accessibilityValue = (count == 1 ? "1 like" : "\(count) likes") + (liked ? ", including you" : "")
        like.accessibilityTraits = liked ? [.button, .selected] : .button
    }
}
