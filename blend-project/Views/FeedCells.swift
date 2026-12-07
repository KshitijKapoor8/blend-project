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
    let avatar = AvatarLabel()
    let headline = UILabel()
    private let avatarPhoto = UIImageView()
    private var avatarTask: Task<Void, Never>?
    private var avatarRequest = UUID()
    var avatarImageLoader: @MainActor (URL) async -> UIImage? = { await FeedImageLoader.shared.image(for: $0) }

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

        avatarPhoto.contentMode = .scaleAspectFill
        avatarPhoto.isHidden = true
        avatarPhoto.isAccessibilityElement = false
        avatarPhoto.accessibilityIdentifier = "feedProfilePhoto"
        avatarPhoto.translatesAutoresizingMaskIntoConstraints = false
        avatar.addSubview(avatarPhoto)
        NSLayoutConstraint.activate([
            avatarPhoto.leadingAnchor.constraint(equalTo: avatar.leadingAnchor),
            avatarPhoto.trailingAnchor.constraint(equalTo: avatar.trailingAnchor),
            avatarPhoto.topAnchor.constraint(equalTo: avatar.topAnchor),
            avatarPhoto.bottomAnchor.constraint(equalTo: avatar.bottomAnchor)
        ])

        headline.numberOfLines = 0
        headline.adjustsFontForContentSizeCategory = true
        headline.textColor = .blendInk
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        resetAvatar()
        avatar.text = nil
    }

    private func resetAvatar() {
        avatarRequest = UUID()
        avatarTask?.cancel()
        avatarTask = nil
        avatarPhoto.image = nil
        avatarPhoto.isHidden = true
    }

    func configureAvatar(_ profile: FriendProfile) {
        resetAvatar()
        avatar.text = profile.initials
        guard let url = profile.photoURL else { return }
        let request = avatarRequest
        let load = avatarImageLoader
        avatarTask = Task { [weak self] in
            let image = await load(url)
            guard !Task.isCancelled, let self, self.avatarRequest == request else { return }
            self.avatarPhoto.image = image
            self.avatarPhoto.isHidden = image == nil
        }
    }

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
        replyStyle.image = UIImage(systemName: "bubble.left")
        replyStyle.title = "Comment"
        replies.configuration = replyStyle
        replies.accessibilityLabel = "Read or write comments"
        replies.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        replies.addAction(UIAction { [weak self] _ in self?.onComment?() }, for: .touchUpInside)
        let engagement = UIStackView(arrangedSubviews: [like, replies, UIView()])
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
        let verb = item.isRevisit ? (item.isOwn ? " are back at " : " is back at ") : " rated "
        headline.attributedText = Self.headline(item.displayName, verb, rating.shopName)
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

/// Compact card: "tried a new spot" or "is back at".
final class FeedActivityCell: FeedCardCell {
    static let identifier = "FeedActivity"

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

        let text = UIStackView(arrangedSubviews: [headline, detail])
        text.axis = .vertical
        text.spacing = 2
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
        reply.configuration?.image = UIImage(systemName: "bubble.left")
        reply.configuration?.title = "Comment"
        reply.accessibilityLabel = "Read or write comments"
        like.addAction(UIAction { [weak self] _ in self?.onLike?() }, for: .touchUpInside)
        reply.addAction(UIAction { [weak self] _ in self?.onComment?() }, for: .touchUpInside)
        let engagement = UIStackView(arrangedSubviews: [like, reply, UIView()])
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
        switch item.kind {
        case .newSpot(let number):
            headline.attributedText = Self.headline(item.displayName, " tried a new spot: ", rating.shopName)
            detail.text = "Shop #\(number) · \(age)"
        case .revisit, .review:
            headline.attributedText = Self.headline(item.displayName, item.isOwn ? " are back at " : " is back at ", rating.shopName)
            let visit = rating.visitCount > 1 ? "Visit #\(rating.visitCount) · " : ""
            detail.text = "\(visit)Rated \(String(format: "%.1f", rating.score)) · \(age)"
        }
    }
}

private extension UIFont {
    var bold: UIFont {
        fontDescriptor.withSymbolicTraits(.traitBold).map { UIFont(descriptor: $0, size: 0) } ?? self
    }
}
