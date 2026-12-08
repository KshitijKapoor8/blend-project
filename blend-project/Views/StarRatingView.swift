import UIKit

/// Row of five tappable stars.
class StarRatingView: UIView {
    @IBInspectable var rating: Int = 0 {
        didSet { updateStars() }
    }

    var onChange: ((Int) -> Void)?

    private var buttons: [UIButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
        ])

        for value in 1...5 {
            let button = UIButton(type: .system)
            button.tag = value
            button.tintColor = .blendEspresso
            button.setPreferredSymbolConfiguration(UIImage.SymbolConfiguration(pointSize: 20), forImageIn: .normal)
            button.addTarget(self, action: #selector(starTapped(_:)), for: .touchUpInside)
            buttons.append(button)
            stack.addArrangedSubview(button)
        }
        updateStars()
    }

    @objc private func starTapped(_ sender: UIButton) {
        rating = sender.tag
        onChange?(rating)
    }

    private func updateStars() {
        for button in buttons {
            button.setImage(UIImage(systemName: button.tag <= rating ? "star.fill" : "star"), for: .normal)
        }
    }
}
