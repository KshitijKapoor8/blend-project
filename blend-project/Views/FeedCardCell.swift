import UIKit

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
