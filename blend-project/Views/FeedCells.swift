import UIKit

/// Shares an in-memory image cache across rating photos and profile avatars.
final class FeedImageLoader {
    static let shared = FeedImageLoader()
    private let cache = NSCache<NSURL, UIImage>()

    func image(for url: URL) async -> UIImage? {
        if let cached = cache.object(forKey: url as NSURL) { return cached }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}

/// Shared card chrome: rounded card inset inside a clear cell.
class FeedCardCell: UITableViewCell {
    let card = UIView()
    let avatar = FeedAvatarView()
    let headline = UILabel()
    var avatarImageLoader: @MainActor (URL) async -> UIImage? {
        get { avatar.imageLoader }
        set { avatar.imageLoader = newValue }
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        card.backgroundColor = .blendCard
        card.cornerRadius = 12
        card.borderWidth = 1
        card.borderColor = .blendLine
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6)
        ])

        avatar.font = .preferredFont(forTextStyle: .subheadline).bold
        avatar.textAlignment = .center
        avatar.textColor = .blendInk
        avatar.isAccessibilityElement = false
        avatar.widthAnchor.constraint(equalToConstant: 44).isActive = true
        avatar.heightAnchor.constraint(equalTo: avatar.widthAnchor).isActive = true

        headline.numberOfLines = 0
        headline.adjustsFontForContentSizeCategory = true
        headline.textColor = .blendInk
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        avatar.reset()
        avatar.text = nil
    }

    func configureAvatar(_ profile: FriendProfile) { avatar.show(profile) }

    /// Pins a view inside the card with 16pt padding.
    func fill(with content: UIView) {
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])
    }

    /// "**Name** middle **Shop**" with the names in bold.
    static func headline(_ name: String, _ middle: String, _ shop: String) -> NSAttributedString {
        let regular = UIFont.preferredFont(forTextStyle: .body)
        let text = NSMutableAttributedString(string: name, attributes: [.font: regular.bold])
        text.append(NSAttributedString(string: middle, attributes: [.font: regular]))
        text.append(NSAttributedString(string: shop, attributes: [.font: regular.bold]))
        return text
    }
}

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

/// Compact card for a revisit: "is back at", with a small box saying which visit it was.
final class FeedActivityCell: FeedCardCell {
    static let identifier = "FeedActivity"

    private let visitBadge = PaddedLabel()
    private let detail = UILabel()
    private let like = UIButton(type: .system)
    private let reply = UIButton(type: .system)
    var onLike: (() -> Void)?
    var onComment: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        avatar.backgroundColor = .blendHighlight

        detail.font = .preferredFont(forTextStyle: .subheadline)
        detail.adjustsFontForContentSizeCategory = true
        detail.textColor = .blendMuted
        detail.numberOfLines = 0

        visitBadge.horizontalPadding = 8
        visitBadge.verticalPadding = 4
        visitBadge.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: .systemFont(ofSize: 12, weight: .semibold))
        visitBadge.adjustsFontForContentSizeCategory = true
        visitBadge.textColor = .blendEspresso
        visitBadge.backgroundColor = .blendHighlight
        visitBadge.cornerRadius = 6
        visitBadge.clipsToBounds = true
        let badgeRow = UIStackView(arrangedSubviews: [visitBadge, UIView()])

        let text = UIStackView(arrangedSubviews: [headline, badgeRow, detail])
        text.axis = .vertical
        text.spacing = 4
        let row = UIStackView(arrangedSubviews: [avatar, text])
        row.spacing = 12
        row.alignment = .center
        for button in [like, reply] {
            var config = UIButton.Configuration.plain()
            config.baseForegroundColor = .blendEspresso
            config.imagePadding = 6
            button.configuration = config
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        }
        // Same edges as the full card: heart flush left, Comment flush right.
        like.configuration?.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 8)
        reply.configuration?.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 0)
        reply.configuration?.image = UIImage(systemName: "bubble.left")
        reply.configuration?.title = "Comment"
        reply.accessibilityLabel = "Read or write comments"
        like.addAction(UIAction { [weak self] _ in self?.onLike?() }, for: .touchUpInside)
        reply.addAction(UIAction { [weak self] _ in self?.onComment?() }, for: .touchUpInside)
        let engagement = UIStackView(arrangedSubviews: [like, UIView(), reply])
        engagement.spacing = 12
        let stack = UIStackView(arrangedSubviews: [row, engagement])
        stack.axis = .vertical
        stack.spacing = 8
        fill(with: stack)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        onLike = nil
        onComment = nil
    }

    func configure(with item: FeedItem, viewer: String? = nil, likePending: Bool = false) {
        let rating = item.rating
        let liked = viewer.map(rating.likedBy.contains) ?? false
        like.configuration?.image = UIImage(systemName: liked ? "heart.fill" : "heart")
        like.configuration?.title = "\(rating.likeCount)"
        like.isEnabled = viewer != nil && !likePending
        reply.isEnabled = viewer != nil
        like.accessibilityLabel = liked ? "Unlike" : "Like"
        like.accessibilityValue = "\(rating.likeCount) likes"
        like.accessibilityTraits = liked ? [.button, .selected] : .button
        let age = FeedItem.shortAge(item.date)
        configureAvatar(item.author)
        headline.attributedText = Self.headline(item.displayName, item.isOwn ? " are back at " : " is back at ", rating.shopName)
        visitBadge.text = VisitCount.ordinal(rating.visitCount)
        detail.text = "Rated \(String(format: "%.1f", rating.score)) · \(age)"
    }
}

private extension UIFont {
    var bold: UIFont {
        fontDescriptor.withSymbolicTraits(.traitBold).map { UIFont(descriptor: $0, size: 0) } ?? self
    }
}
