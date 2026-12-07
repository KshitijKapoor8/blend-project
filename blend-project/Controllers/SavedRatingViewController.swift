import UIKit
import FirebaseAuth
import FirebaseFirestore

/// A read-only view of a rating already loaded by Profile or a friend's profile.
/// Your own rating can be edited from here; the page refreshes when you come back.
final class SavedRatingViewController: UIViewController {
    private var rating: [String: Any]
    private let ratingID: String?
    /// The friend who wrote it; nil for the signed-in user's own rating.
    private let author: String?
    private let stack = UIStackView()
    private var reloadOnAppear = false

    init(rating: [String: Any], updatedAt: Date?, ratingID: String? = nil, author: String? = nil) {
        self.rating = rating
        self.ratingID = ratingID
        self.author = author
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(rating:updatedAt:)") }

    /// Opened from your own Profile rather than a friend's. Edit and comments re-check the signed-in user.
    private var isOwn: Bool { author == nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .blendCream
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        ])
        render()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard reloadOnAppear, let ratingID else { return }
        reloadOnAppear = false
        // Back from editing: show what was just saved.
        Firestore.firestore().collection("ratings").document(ratingID).getDocument { [weak self] snapshot, _ in
            guard let self else { return }
            guard let data = snapshot?.data() else {
                // Deleted or unreadable: Profile has the current list.
                self.navigationController?.popViewController(animated: true)
                return
            }
            self.rating = data
            self.render()
        }
    }

    private func render() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let back = UIButton(type: .system)
        back.setTitle(" Back", for: .normal)
        back.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        back.tintColor = .blendEspresso
        back.contentHorizontalAlignment = .leading
        back.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        back.addTarget(self, action: #selector(backTapped(_:)), for: .touchUpInside)

        let owner = author.map { "\($0)’s" } ?? "Your"
        let eyebrow = label(author.map { "\($0.uppercased())’S REVIEW" } ?? "YOUR REVIEW",
                            font: .systemFont(ofSize: 12, weight: .semibold), color: .blendMocha)
        let heading = label(rating["shopName"] as? String ?? "Coffee shop",
                            font: .systemFont(ofSize: 30, weight: .bold), color: .blendInk)
        heading.accessibilityTraits = .header
        let titleBlock = UIStackView(arrangedSubviews: [eyebrow, heading])
        titleBlock.axis = .vertical
        titleBlock.spacing = 4

        var items: [UIView] = [back, titleBlock, scoreCard(owner: owner), categoriesCard()]

        let comment = (rating["comment"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let commentText = label(comment.isEmpty ? "No comment added." : comment,
                                font: .preferredFont(forTextStyle: .body), color: comment.isEmpty ? .blendMuted : .blendInk)
        commentText.accessibilityIdentifier = "savedRatingComment"
        items.append(card(title: "\(owner) comment", content: commentText))

        if let photo = photoView(owner: owner) {
            items.append(card(title: "Photo", content: photo))
        }

        if isOwn {
            // Same pair as the café page: edit the stars, or log another visit without re-rating.
            let edit = button("Edit rating", symbol: "pencil", primary: false, action: #selector(editRating))
            let visit = button("Log visit", symbol: "plus.circle", primary: false, action: #selector(logVisit(_:)))
            visit.accessibilityHint = "Adds a visit and shares it with friends"
            visit.isHidden = ratingID == nil
            let actions = UIStackView(arrangedSubviews: [edit, visit])
            actions.spacing = 10
            actions.distribution = .fillEqually
            items.append(actions)
        }
        if ratingID != nil, isOwn {
            items.append(button("Read or reply to comments", symbol: "bubble.left", primary: false, action: #selector(openComments)))
        }
        items.forEach(stack.addArrangedSubview)
        stack.setCustomSpacing(4, after: back)
        stack.setCustomSpacing(20, after: titleBlock)
    }

    /// The overall score, large, with a row of stars.
    private func scoreCard(owner: String) -> UIView {
        let value = BlendScore.savedRatingScore(rating)
        let number = label(value.map { String(format: "%.1f", $0) } ?? "–",
                           font: .systemFont(ofSize: 40, weight: .bold), color: .blendInk)
        let outOf = label("/ 5", font: .systemFont(ofSize: 17, weight: .semibold), color: .blendMuted)
        let numberRow = UIStackView(arrangedSubviews: [number, outOf])
        numberRow.alignment = .firstBaseline
        numberRow.spacing = 4
        let caption = label("\(owner) rating", font: .systemFont(ofSize: 15, weight: .semibold), color: .blendMuted)
        var lines: [UIView] = [caption, numberRow]
        if isOwn {
            let visits = label(VisitCount.text(VisitCount.current(rating)),
                               font: .preferredFont(forTextStyle: .footnote), color: .blendMuted)
            visits.accessibilityIdentifier = "savedRatingVisits"
            lines.append(visits)
        }
        let text = UIStackView(arrangedSubviews: lines)
        text.axis = .vertical
        text.spacing = 2
        let stars = starRow(value ?? 0, size: 18)
        let row = UIStackView(arrangedSubviews: [text, UIView(), stars])
        row.alignment = .center
        let box = boxed(row)
        box.isAccessibilityElement = true
        box.accessibilityLabel = "\(owner) rating"
        box.accessibilityValue = (value.map { String(format: "%.1f out of 5", $0) } ?? "Not recorded")
            + (isOwn ? ". " + VisitCount.text(VisitCount.current(rating)) : "")
        return box
    }

    /// One row per category: name on the left, stars and score on the right.
    private func categoriesCard() -> UIView {
        let rows = UIStackView()
        rows.axis = .vertical
        rows.spacing = 0
        let categories = rating["ratings"] as? [String: Any] ?? [:]
        let all = [("product", "Coffee & drinks"), ("vibe", "Atmosphere"), ("service", "Service"),
                   ("seating", "Seating"), ("location", "Location")]
        for (index, (key, name)) in all.enumerated() {
            let raw = (categories[key] as? NSNumber)?.doubleValue
            let value = raw.flatMap { $0.isFinite && (1...5).contains($0) ? $0 : nil }
            let title = label(name, font: .preferredFont(forTextStyle: .body), color: .blendInk)
            let score = label(value.map { String(format: "%g", $0) } ?? "–",
                              font: .monospacedDigitSystemFont(ofSize: 15, weight: .semibold), color: .blendInk)
            score.textAlignment = .right
            score.widthAnchor.constraint(equalToConstant: 22).isActive = true
            let row = UIStackView(arrangedSubviews: [title, UIView(), starRow(value ?? 0, size: 13), score])
            row.alignment = .center
            row.spacing = 10
            row.isLayoutMarginsRelativeArrangement = true
            row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 11, leading: 0, bottom: 11, trailing: 0)
            row.isAccessibilityElement = true
            row.accessibilityLabel = name
            row.accessibilityValue = value.map { String(format: "%g out of 5", $0) } ?? "Not rated"
            rows.addArrangedSubview(row)
            if index < all.count - 1 {
                let line = UIView()
                line.backgroundColor = .blendLine
                line.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale).isActive = true
                rows.addArrangedSubview(line)
            }
        }
        return card(title: "Categories", content: rows)
    }

    private func photoView(owner: String) -> UIView? {
        let image = UIImageView()
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 10
        image.layer.cornerCurve = .continuous
        image.heightAnchor.constraint(equalToConstant: 220).isActive = true
        image.isAccessibilityElement = true
        image.accessibilityLabel = "\(owner) review photo"
        if author == nil {
            // Your own photo shows only when it's already on this device; no extra download.
            guard let cached = CachedCafePhoto.image(for: rating["photoURL"] as? String) else { return nil }
            image.image = cached
            return image
        }
        guard let value = rating["photoURL"] as? String, let url = URL(string: value) else { return nil }
        image.backgroundColor = .blendPlaceholder
        Task { [weak image] in
            let loaded = await FeedImageLoader.shared.image(for: url)
            image?.image = loaded
            // Hide the whole card if the photo can't load.
            if loaded == nil { image?.superview?.superview?.isHidden = true }
        }
        return image
    }

    // MARK: - Building blocks

    private func card(title: String, content: UIView) -> UIView {
        let heading = label(title, font: .systemFont(ofSize: 15, weight: .semibold), color: .blendMuted)
        heading.accessibilityTraits = .header
        let inner = UIStackView(arrangedSubviews: [heading, content])
        inner.axis = .vertical
        inner.spacing = 8
        return boxed(inner)
    }

    private func boxed(_ content: UIView) -> UIView {
        let box = UIView()
        box.backgroundColor = .blendCard
        box.cornerRadius = 14
        box.borderWidth = 1
        box.borderColor = .blendLine
        content.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: box.topAnchor, constant: 14),
            content.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -14),
            content.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -16)
        ])
        return box
    }

    private func starRow(_ value: Double, size: CGFloat) -> UIView {
        let row = UIStackView()
        row.spacing = 2
        let config = UIImage.SymbolConfiguration(pointSize: size, weight: .semibold)
        for index in 1...5 {
            let name = value >= Double(index) ? "star.fill" : value >= Double(index) - 0.5 ? "star.leadinghalf.filled" : "star"
            let star = UIImageView(image: UIImage(systemName: name, withConfiguration: config))
            star.tintColor = value >= Double(index) - 0.5 ? .blendMocha : .blendLine
            row.addArrangedSubview(star)
        }
        row.isAccessibilityElement = false
        row.setContentHuggingPriority(.required, for: .horizontal)
        return row
    }

    private func button(_ title: String, symbol: String, primary: Bool, action: Selector) -> UIButton {
        var config = primary ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
        config.title = title
        config.image = UIImage(systemName: symbol)
        config.imagePadding = 8
        config.cornerStyle = .large
        config.baseBackgroundColor = primary ? .blendEspresso : .blendLatte
        config.baseForegroundColor = primary ? .white : .blendEspresso
        let button = UIButton(configuration: config)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func label(_ text: String, font: UIFont, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFontMetrics.default.scaledFont(for: font)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textColor = color
        return label
    }

    // MARK: - Actions

    @objc private func editRating() {
        guard isOwn, rating["userId"] as? String == Auth.auth().currentUser?.uid else { return }
        reloadOnAppear = true
        editSavedRating(rating)
    }

    @objc private func logVisit(_ sender: UIButton) {
        guard isOwn, let ratingID, let uid = Auth.auth().currentUser?.uid,
              rating["userId"] as? String == uid else { return }
        sender.isEnabled = false
        Task { [weak self] in
            do {
                let count = try await VisitLogService.log(ratingID: ratingID)
                guard let self, Auth.auth().currentUser?.uid == uid else { return }
                self.rating[VisitCount.field] = count
                self.render()
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                self.showToast("✓ \(VisitCount.ordinal(count)) logged and shared with friends.")
            } catch VisitLogService.Failure.notRated {
                sender.isEnabled = true
                self?.showMessage("Rate it first", "This rating was removed. Rate the café again to log a visit.")
            } catch {
                sender.isEnabled = true
                self?.showMessage("Couldn't log your visit", "Check your connection and try again.")
            }
        }
    }

    @objc private func openComments() {
        guard let ratingID, let uid = Auth.auth().currentUser?.uid,
              rating["userId"] as? String == uid else { return }
        let thread = FeedCommentsViewController(ratingID: ratingID, ownerID: uid, viewer: uid, names: [:])
        present(UINavigationController(rootViewController: thread), animated: true)
    }
}
