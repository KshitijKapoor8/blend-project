import UIKit

/// A card with a heading, a line or two of text, and a bar for each rating category.
final class RatingSummaryCard: UIView {
    let overall = UILabel()
    let detail = UILabel()
    private var rows: [String: (value: UILabel, bar: UIProgressView, row: UIStackView)] = [:]

    private let categories = UIStackView()
    private let toggle = UIButton(type: .system)

    /// A collapsible card starts small, with the categories behind "View details".
    init(title: String, collapsible: Bool = false) {
        super.init(frame: .zero)
        backgroundColor = .blendCard
        cornerRadius = 18
        borderWidth = 1
        borderColor = .blendLine

        let heading = UILabel()
        heading.text = title
        heading.accessibilityTraits = .header
        style(heading, .headline)
        style(overall, .body)
        style(detail, .subheadline)
        detail.textColor = .blendMuted

        let stack = UIStackView(arrangedSubviews: [heading, overall, detail])
        stack.axis = .vertical
        stack.spacing = collapsible ? 6 : 12
        categories.axis = .vertical
        categories.spacing = 12
        for (key, name) in [("product", "Coffee & drinks"), ("vibe", "Atmosphere"),
                            ("service", "Service"), ("seating", "Seating"), ("location", "Location")] {
            let nameLabel = UILabel()
            nameLabel.text = name
            style(nameLabel, .subheadline)
            nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            let value = UILabel()
            style(value, .subheadline)
            value.textColor = .blendMocha
            value.setContentCompressionResistancePriority(.required, for: .horizontal)
            let line = UIStackView(arrangedSubviews: [nameLabel, value])
            line.distribution = .equalSpacing
            line.spacing = 12
            let bar = UIProgressView(progressViewStyle: .bar)
            bar.progressTintColor = .blendMocha
            bar.trackTintColor = .blendHighlight
            let row = UIStackView(arrangedSubviews: [line, bar])
            row.axis = .vertical
            row.spacing = 6
            row.isAccessibilityElement = true
            row.accessibilityLabel = name
            categories.addArrangedSubview(row)
            rows[key] = (value, bar, row)
        }
        stack.addArrangedSubview(categories)
        if collapsible {
            var config = UIButton.Configuration.plain()
            config.imagePlacement = .trailing
            config.imagePadding = 6
            config.contentInsets = .zero
            config.baseForegroundColor = .blendEspresso
            toggle.configuration = config
            toggle.contentHorizontalAlignment = .leading
            toggle.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            toggle.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.setExpanded(self.categories.isHidden)
                UIAccessibility.post(notification: .layoutChanged, argument: self.toggle)
            }, for: .touchUpInside)
            stack.insertArrangedSubview(toggle, at: 3)
            setExpanded(false)
        }
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 18),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -18),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18)
        ])
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("Use init(title:collapsible:)") }

    private func setExpanded(_ expanded: Bool) {
        categories.isHidden = !expanded
        toggle.configuration?.title = expanded ? "Hide details" : "View details"
        toggle.configuration?.image = UIImage(
            systemName: expanded ? "chevron.up" : "chevron.down",
            withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote))
    }

    /// Averages for a group of people. Hidden when nobody has rated.
    func show(_ summary: ShopSummary, person: String, people: String) {
        guard summary.count > 0, let score = summary.weightedScore else {
            isHidden = true
            return
        }
        overall.text = String(format: "★ %.1f / 5 overall", score)
        detail.text = "From \(summary.count) \(summary.count == 1 ? person : people)"
        setCategories { summary.average($0).map { String(format: "%.1f", $0) } } progress: { summary.average($0) }
        detail.isHidden = false
        categories.isHidden = false
        isHidden = false
    }

    /// Text in place of averages.
    func showNotice(_ text: String) {
        overall.text = text
        detail.isHidden = true
        categories.isHidden = true
        isHidden = false
    }

    /// One person's own stars.
    func showStars(_ stars: [String: Int]) {
        func rated(_ key: String) -> Int? { stars[key].flatMap { (0...5).contains($0) ? $0 : nil } }
        setCategories { rated($0).map(String.init) } progress: { rated($0).map(Double.init) }
    }

    private func setCategories(_ text: (String) -> String?, progress: (String) -> Double?) {
        for (key, row) in rows {
            let value = text(key)
            row.value.text = value.map { "\($0) / 5" } ?? "—"
            row.bar.progress = Float((progress(key) ?? 0) / 5)
            row.row.accessibilityValue = value.map { "\($0) out of 5" } ?? "Not rated"
        }
    }

    private func style(_ label: UILabel, _ textStyle: UIFont.TextStyle) {
        label.font = .preferredFont(forTextStyle: textStyle)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .blendInk
        label.numberOfLines = 0
    }
}
