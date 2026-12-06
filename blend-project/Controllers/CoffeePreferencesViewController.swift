import UIKit
import FirebaseAuth

final class CoffeePreferencesViewController: UIViewController {
    private let service: CoffeePreferenceProviding
    private let currentUserID: () -> String?
    private var sliders: [String: UISlider] = [:]
    private var values: [String: UILabel] = [:]
    private let status = UILabel()
    private let saveButton = UIButton(type: .system)
    private let defaultsButton = UIButton(type: .system)
    private let skipButton = UIButton(type: .system)
    private var loadedUser: String?
    private var busy = false

    init(service: CoffeePreferenceProviding? = nil, currentUserID: @escaping () -> String? = { Auth.auth().currentUser?.uid }) {
        self.service = service ?? CoffeePreferenceService()
        self.currentUserID = currentUserID
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("Use init(service:currentUserID:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .blendCream
        let back = UIButton(type: .system)
        back.setTitle(" Back", for: .normal)
        back.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        back.tintColor = .blendEspresso
        back.contentHorizontalAlignment = .leading
        back.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        back.addTarget(self, action: #selector(backTapped(_:)), for: .touchUpInside)
        let heading = label("Coffee preferences", .largeTitle)
        heading.accessibilityTraits = .header
        let explanation = label("What matters when you choose a café? Set each category from 1 (a little) to 5 (a lot). This personalizes Blend fit, not your reviews.", .body)
        var items: [UIView] = [back, heading, explanation]
        for key in BlendScore.categoryKeys {
            let title = label(CoffeePreferences.titles[key] ?? key, .headline)
            let value = label("", .subheadline)
            values[key] = value
            let row = UIStackView(arrangedSubviews: [title, value])
            row.spacing = 12
            value.setContentHuggingPriority(.required, for: .horizontal)
            let slider = ImportanceSlider()
            slider.minimumValue = 1
            slider.maximumValue = 5
            slider.value = 3
            slider.tintColor = .blendMocha
            slider.accessibilityLabel = "\(CoffeePreferences.titles[key] ?? key) importance"
            slider.accessibilityIdentifier = "priority-\(key)"
            slider.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            slider.addAction(UIAction { [weak self, weak slider] _ in
                if let slider { slider.value = slider.value.rounded() }
                self?.updateValues()
            }, for: .valueChanged)
            sliders[key] = slider
            let card = UIStackView(arrangedSubviews: [row, slider])
            card.axis = .vertical
            card.spacing = 4
            card.backgroundColor = .blendCard
            card.layer.cornerRadius = 12
            card.isLayoutMarginsRelativeArrangement = true
            card.layoutMargins = UIEdgeInsets(top: 12, left: 14, bottom: 8, right: 14)
            items.append(card)
        }
        items.append(label("Your accepted friends can use these priorities in shared Blends. You can edit them in Profile settings anytime.", .footnote))
        status.font = .preferredFont(forTextStyle: .subheadline)
        status.adjustsFontForContentSizeCategory = true
        status.textColor = .blendMuted
        status.numberOfLines = 0
        items.append(status)
        configure(saveButton, title: "Save preferences", action: #selector(savePreferences), primary: true)
        configure(defaultsButton, title: "Use default priorities", action: #selector(useDefaults))
        configure(skipButton, title: "Not now", action: #selector(skip))
        saveButton.accessibilityIdentifier = "saveCoffeePreferences"
        defaultsButton.accessibilityIdentifier = "defaultCoffeePreferences"
        items += [saveButton, defaultsButton, skipButton]
        let stack = UIStackView(arrangedSubviews: items)
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 8), stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20), stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        ])
        updateValues()
        load()
    }

    private var selection: CoffeePreferences {
        CoffeePreferences(importance: sliders.mapValues { Int($0.value.rounded()) }) ?? .initial
    }

    private func updateValues() {
        let preferences = selection
        for key in BlendScore.categoryKeys {
            let value = preferences.importance[key] ?? 3
            let percent = Int(((preferences.weights[key] ?? 0) * 100).rounded())
            values[key]?.text = "\(value)/5 · \(percent)%"
            sliders[key]?.accessibilityValue = "\(value) out of 5, approximately \(percent) percent of your fit score"
        }
    }

    private func load() {
        guard let user = currentUserID() else { setBusy(true); status.text = "Sign in to set your preferences."; return }
        setBusy(true)
        status.text = "Loading preferences…"
        Task { [weak self] in
            guard let self else { return }
            do {
                let saved = try await self.service.load(user: user)
                guard self.currentUserID() == user else { self.status.text = "Your account changed. Reopen this page."; return }
                let preferences = saved ?? .initial
                for key in BlendScore.categoryKeys { self.sliders[key]?.value = Float(preferences.importance[key] ?? 3) }
                self.loadedUser = user
                self.updateValues()
                self.setBusy(false)
                self.status.text = saved == nil ? "No survey saved. Until you save, Blend uses the default priorities." : nil
            } catch {
                self.status.text = "Couldn't load your preferences. Reopen this page when connected to avoid replacing saved choices."
            }
        }
    }

    @objc private func savePreferences() { persist(selection) }
    @objc private func useDefaults() { persist(nil) }
    private func persist(_ preferences: CoffeePreferences?) {
        guard !busy, let user = loadedUser, currentUserID() == user else { return }
        setBusy(true)
        status.text = "Saving…"
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.service.save(preferences, user: user)
                guard self.currentUserID() == user else { self.status.text = "Your account changed. Reopen this page."; return }
                self.navigationController?.popViewController(animated: true)
            } catch {
                self.setBusy(false)
                self.status.text = "Couldn't save. Your choices are still here; check your connection and try again."
            }
        }
    }
    @objc private func skip() {
        guard let user = currentUserID() else { navigationController?.popViewController(animated: true); return }
        UserDefaults.standard.set(true, forKey: "coffeePreferencesPromptSeen-\(user)")
        navigationController?.popViewController(animated: true)
    }
    private func setBusy(_ value: Bool) {
        busy = value
        sliders.values.forEach { $0.isEnabled = !value }
        saveButton.isEnabled = !value
        defaultsButton.isEnabled = !value
        skipButton.isEnabled = loadedUser == nil || !value
    }
    private func configure(_ button: UIButton, title: String, action: Selector, primary: Bool = false) {
        var config = primary ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
        config.title = title
        config.baseBackgroundColor = primary ? .blendEspresso : .blendLatte
        config.baseForegroundColor = primary ? .white : .blendEspresso
        config.cornerStyle = .large
        button.configuration = config
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
    }
    private func label(_ text: String, _ style: UIFont.TextStyle) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .blendInk
        label.numberOfLines = 0
        return label
    }
}

/// VoiceOver moves one whole survey step instead of rounding away a fractional increment.
private final class ImportanceSlider: UISlider {
    override func accessibilityIncrement() {
        value = min(maximumValue, value + 1)
        sendActions(for: .valueChanged)
    }
    override func accessibilityDecrement() {
        value = max(minimumValue, value - 1)
        sendActions(for: .valueChanged)
    }
}
