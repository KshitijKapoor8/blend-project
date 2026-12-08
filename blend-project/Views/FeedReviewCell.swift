import UIKit

/// Full card for a rating with a comment or photo.
final class FeedReviewCell: FeedCardCell {
    static let identifier = "FeedReview"

    private let age = UILabel()
    private let photo = UIImageView()
    private let chips = UIStackView()
    private let comment = UILabel()
    private let like = UIButton(type: .system)
    private let replies = UIButton(type: .system)
    private var photoTask: Task<Void, Never>?

    /// Called when the heart is tapped.
    var onLike: (() -> Void)?
    var onComment: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        card.borderColor = .blendLatte
        avatar.backgroundColor = .blendLatte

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
        photo.cornerRadius = 8
        photo.clipsToBounds = true
        photo.isAccessibilityElement = true
        let ratio = photo.heightAnchor.constraint(equalTo: photo.widthAnchor, multiplier: 0.56)
        ratio.priority = .init(999)
        ratio.isActive = true

        chips.spacing = 8
        chips.alignment = .center
        let chipRow = UIStackView(arrangedSubviews: [chips, UIView()])

        comment.font = .preferredFont(forTextStyle: .body)
        comment.adjustsFontForContentSizeCategory = true
        comment.textColor = .blendInk
        comment.numberOfLines = 0

        var likeStyle = UIButton.Configuration.plain()
        likeStyle.imagePadding = 6
        likeStyle.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 8)
        likeStyle.baseForegroundColor = .blendEspresso
        likeStyle.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .preferredFont(forTextStyle: .subheadline)
            return attributes
        }
        like.configuration = likeStyle
        like.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        like.addAction(UIAction { [weak self] _ in self?.onLike?() }, for: .touchUpInside)
        var replyStyle = likeStyle
        replyStyle.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 0)
        replyStyle.image = UIImage(systemName: "bubble.left")
        replyStyle.title = "Comment"
        replies.configuration = replyStyle
        replies.accessibilityLabel = "Read or write comments"
        replies.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        replies.addAction(UIAction { [weak self] _ in self?.onComment?() }, for: .touchUpInside)
        // Like on the left, Comment on the right.
        let engagement = UIStackView(arrangedSubviews: [like, UIView(), replies])
        engagement.spacing = 12

        let stack = UIStackView(arrangedSubviews: [header, photo, chipRow, comment, engagement])
        stack.axis = .vertical
        stack.spacing = 14
        stack.setCustomSpacing(6, after: comment)
        fill(with: stack)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        photoTask?.cancel()
        photo.image = nil
        onLike = nil
        onComment = nil
    }

    func configure(with item: FeedItem, viewer: String?, likePending: Bool = false) {
        let rating = item.rating
        configureAvatar(item.author)
        headline.attributedText = Self.headline(item.displayName, " rated ", rating.shopName)
        age.text = FeedItem.shortAge(item.date)

        chips.arrangedSubviews.forEach { $0.removeFromSuperview() }
        chips.addArrangedSubview(Self.chip(String(format: "%.1f", rating.score), primary: true))
        for category in item.topCategories {
            chips.addArrangedSubview(Self.chip("\(category.name) \(category.value)", primary: false))
        }
        chips.accessibilityLabel = (["Score \(String(format: "%.1f", rating.score))"]
            + item.topCategories.map { "\($0.name) \($0.value)" }).joined(separator: ", ")
        chips.isAccessibilityElement = true

        comment.text = rating.comment
        comment.isHidden = rating.comment.isEmpty

        let liked = viewer.map(rating.likedBy.contains) ?? false
        like.configuration?.image = UIImage(systemName: liked ? "heart.fill" : "heart")
        like.configuration?.title = "\(rating.likeCount)"
        like.isEnabled = viewer != nil && !likePending
        replies.isEnabled = viewer != nil
        like.accessibilityLabel = liked ? "Unlike" : "Like"
        like.accessibilityValue = (rating.likeCount == 1 ? "1 like" : "\(rating.likeCount) likes")
            + (liked ? ", including you" : "")
        like.accessibilityTraits = liked ? [.button, .selected] : .button

        photo.isHidden = rating.photoURL == nil
        photo.accessibilityLabel = item.isOwn ? "Your photo of \(rating.shopName)" : "\(item.author.name)'s photo of \(rating.shopName)"
        photoTask?.cancel()
        if let url = rating.photoURL {
            photoTask = Task { [weak self] in
                let image = await FeedImageLoader.shared.image(for: url)
                guard !Task.isCancelled else { return }
                self?.photo.image = image
            }
        }
    }

    private static func chip(_ text: String, primary: Bool) -> PaddedLabel {
        let chip = PaddedLabel()
        chip.text = text
        chip.horizontalPadding = 10
        chip.verticalPadding = 6
        let font = UIFont.preferredFont(forTextStyle: .subheadline)
        chip.font = primary ? font.bold : font
        chip.adjustsFontForContentSizeCategory = true
        chip.textColor = primary ? .blendCard : .blendInk
        chip.backgroundColor = primary ? .blendEspresso : .blendHighlight
        chip.cornerRadius = 4
        chip.clipsToBounds = true
        chip.setContentCompressionResistancePriority(.required, for: .horizontal)
        return chip
    }
}
