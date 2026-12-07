import UIKit

/// One of your ratings on your profile. Shows your photo if you added one, and the category bars if not.
final class ProfileRatingCell: UICollectionViewCell {
    static let size = CGSize(width: 250, height: 276)

    private let photo = UIImageView()
    private let name = UILabel()
    private let menuSpace = UIView()
    private let score = UILabel()
    private let date = UILabel()
    private let comment = UILabel()
    private let bars = UIStackView()
    private var rows: [String: (value: UILabel, bar: UIProgressView)] = [:]
    private let menuButton = UIButton(type: .system)
    private var photoTask: Task<Void, Never>?
    private var onOpen: (() -> Void)?
    private var onEdit: (() -> Void)?
    private var onDelete: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .blendCard
        contentView.cornerRadius = 16
        contentView.borderWidth = 1
        contentView.borderColor = .blendLine
        contentView.clipsToBounds = true

        photo.contentMode = .scaleAspectFill
        photo.clipsToBounds = true
        photo.backgroundColor = .blendPlaceholder
        photo.setContentHuggingPriority(.defaultLow, for: .vertical)
        photo.setContentCompressionResistancePriority(.init(1), for: .vertical)
        photo.heightAnchor.constraint(equalToConstant: 132).isActive = true

        style(name, 16, .semibold, .blendInk, lines: 2)
        style(score, 13, .semibold, .blendEspresso)
        style(date, 12, .regular, .blendMuted)
        style(comment, 13, .regular, .blendInk, lines: 2)
        date.textAlignment = .right
        date.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let scoreBackground = UIView()
        scoreBackground.backgroundColor = .blendHighlight
        scoreBackground.cornerRadius = 11
        score.translatesAutoresizingMaskIntoConstraints = false
        scoreBackground.addSubview(score)
        NSLayoutConstraint.activate([
            score.topAnchor.constraint(equalTo: scoreBackground.topAnchor, constant: 3),
            score.bottomAnchor.constraint(equalTo: scoreBackground.bottomAnchor, constant: -3),
            score.leadingAnchor.constraint(equalTo: scoreBackground.leadingAnchor, constant: 9),
            score.trailingAnchor.constraint(equalTo: scoreBackground.trailingAnchor, constant: -9)
        ])
        let info = UIStackView(arrangedSubviews: [scoreBackground, UIView(), date])
        info.alignment = .center

        bars.axis = .vertical
        bars.spacing = 7
        for (key, title) in RatingCategory.all {
            let label = UILabel()
            style(label, 12, .regular, .blendMuted)
            label.text = title
            label.widthAnchor.constraint(equalToConstant: 56).isActive = true
            let bar = UIProgressView(progressViewStyle: .bar)
            bar.progressTintColor = .blendMocha
            bar.trackTintColor = .blendHighlight
            let value = UILabel()
            style(value, 12, .semibold, .blendInk)
            value.textAlignment = .right
            value.widthAnchor.constraint(equalToConstant: 14).isActive = true
            let row = UIStackView(arrangedSubviews: [label, bar, value])
            row.alignment = .center
            row.spacing = 8
            bars.addArrangedSubview(row)
            rows[key] = (value, bar)
        }

        menuSpace.widthAnchor.constraint(equalToConstant: 26).isActive = true
        let heading = UIStackView(arrangedSubviews: [name, menuSpace])
        let text = UIStackView(arrangedSubviews: [heading, info, bars, comment])
        text.axis = .vertical
        text.spacing = 8
        text.isLayoutMarginsRelativeArrangement = true
        text.layoutMargins = UIEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)
        let stack = UIStackView(arrangedSubviews: [photo, text])
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: "ellipsis",
                               withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold))
        config.baseForegroundColor = .blendInk
        config.background.backgroundColor = UIColor.blendCard.withAlphaComponent(0.92)
        config.background.cornerRadius = 15
        // A 30-point circle inside a 44-point touch area.
        config.background.backgroundInsets = NSDirectionalEdgeInsets(top: 7, leading: 7, bottom: 7, trailing: 7)
        menuButton.configuration = config
        menuButton.showsMenuAsPrimaryAction = true
        menuButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(menuButton)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor),
            menuButton.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2),
            menuButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            menuButton.widthAnchor.constraint(equalToConstant: 44),
            menuButton.heightAnchor.constraint(equalToConstant: 44)
        ])
        menuButton.menu = UIMenu(children: [
            UIAction(title: "View rating", image: UIImage(systemName: "text.alignleft")) { [weak self] _ in self?.onOpen?() },
            UIAction(title: "Edit rating", image: UIImage(systemName: "pencil")) { [weak self] _ in self?.onEdit?() },
            UIAction(title: "Delete rating", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
                self?.onDelete?()
            }
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityHint = "Opens your full saved review"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool {
        didSet { contentView.alpha = isHighlighted ? 0.7 : 1 }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        photoTask?.cancel()
        photo.image = nil
    }

    func show(_ rating: [String: Any], updatedAt: Date?, onOpen: @escaping () -> Void,
              onEdit: @escaping () -> Void, onDelete: @escaping () -> Void) {
        self.onOpen = onOpen
        self.onEdit = onEdit
        self.onDelete = onDelete
        let shop = rating["shopName"] as? String ?? "Unknown shop"
        name.text = shop
        score.text = String(format: "★ %.1f", BlendScore.savedRatingScore(rating) ?? 0)
        let visits = VisitCount.current(rating)
        date.text = ([visits > 1 ? "\(visits) visits" : nil, updatedAt?.formatted(date: .abbreviated, time: .omitted)]
            .compactMap { $0 }).joined(separator: " · ")
        let written = (rating["comment"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        comment.text = "“\(written)”"
        comment.isHidden = written.isEmpty

        let stars = rating["ratings"] as? [String: Any] ?? [:]
        for (key, row) in rows {
            let value = (stars[key] as? NSNumber)?.intValue
            row.value.text = value.map(String.init) ?? "—"
            row.bar.progress = Float(value ?? 0) / 5
        }
        let spoken = RatingCategory.all.compactMap { key, title in
            (stars[key] as? NSNumber).map { "\(title) \($0.intValue)" }
        }

        let url = (rating["photoURL"] as? String).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
        showPhoto(url != nil)
        photoTask?.cancel()
        if let url {
            photoTask = Task { [weak self] in
                let image = await FeedImageLoader.shared.image(for: url)
                guard !Task.isCancelled, let self else { return }
                // A photo that can't load falls back to the bars, not an empty box.
                if let image { self.photo.image = image } else { self.showPhoto(false) }
            }
        }

        accessibilityLabel = "Your rating for \(shop)" + (url == nil ? "" : ", with photo")
        accessibilityValue = ([score.text, date.text].compactMap { $0 } + spoken + (written.isEmpty ? [] : [written]))
            .joined(separator: ", ")
        accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Edit rating") { [weak self] _ in
            self?.onEdit?()
            return true
        }, UIAccessibilityCustomAction(name: "Delete rating") { [weak self] _ in
            self?.onDelete?()
            return true
        }]
    }

    private func showPhoto(_ visible: Bool) {
        photo.isHidden = !visible
        bars.isHidden = visible
        // With a photo the menu sits on the picture; without one, keep the name clear of it.
        menuSpace.isHidden = visible
        name.numberOfLines = visible ? 1 : 2
    }

    private func style(_ label: UILabel, _ size: CGFloat, _ weight: UIFont.Weight, _ color: UIColor, lines: Int = 1) {
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.numberOfLines = lines
    }
}

enum RatingCategory {
    static let all = [("product", "Product"), ("vibe", "Vibe"), ("service", "Service"),
                      ("seating", "Seating"), ("location", "Location")]
}
