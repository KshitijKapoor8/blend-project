import UIKit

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
