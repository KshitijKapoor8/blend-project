import UIKit
import FirebaseAuth

final class CoffeePreferencesViewController: UIViewController {
    private let service: CoffeePreferenceProviding
    private let currentUserID: () -> String?
    private var sliders: [String: UISlider] = [:]
    private var fields: [String: UITextField] = [:]
    private let status = UILabel()
    private let saveButton = UIButton(type: .system)
    private let defaultsButton = UIButton(type: .system)
    private let skipButton = UIButton(type: .system)
    private var loadedUser: String?
    private var busy = false
    private var percentages = CoffeePreferences.initial.percentages
    private let totalLabel = UILabel()
    private var stepButtons: [UIButton] = []
    /// Shown right after sign-up or login when no preferences are saved yet.
    private let isOnboarding: Bool

    init(service: CoffeePreferenceProviding? = nil, onboarding: Bool = false,
         currentUserID: @escaping () -> String? = { Auth.auth().currentUser?.uid }) {
        self.service = service ?? CoffeePreferenceService()
        self.isOnboarding = onboarding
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
        back.isHidden = isOnboarding
        let heading = label(isOnboarding ? "What matters most in a café?" : "Coffee preferences", .largeTitle)
        heading.accessibilityTraits = .header
        let explanation = label(isOnboarding
            ? "Tell us what you care about and Discover will pick cafés for your taste. Set each category with the slider or type a percentage. Your total must equal 100%."
            : "Set each category with the slider or type a percentage. Categories don't affect each other, but your total must equal 100% to save. Each category needs at least 5%.", .body)
        totalLabel.font = .preferredFont(forTextStyle: .headline)
        totalLabel.textColor = .blendEspresso
        totalLabel.accessibilityIdentifier = "coffeePreferencesTotal"
        var items: [UIView] = [back, heading, explanation, totalLabel]
        for key in BlendScore.categoryKeys {
            let title = label(CoffeePreferences.titles[key] ?? key, .headline)

            let field = UITextField()
            field.keyboardType = .numberPad
            field.borderStyle = .roundedRect
            field.textAlignment = .center
            field.font = .preferredFont(forTextStyle: .subheadline)
            field.adjustsFontForContentSizeCategory = true
            field.inputAccessoryView = doneToolbar()
            field.accessibilityLabel = "\(CoffeePreferences.titles[key] ?? key) percent"
            field.accessibilityIdentifier = "percent-\(key)"
            field.widthAnchor.constraint(equalToConstant: 64).isActive = true
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: 36).isActive = true
            field.setContentHuggingPriority(.required, for: .horizontal)
            // Live total while typing (no snapping yet, so typing isn't fought)
            field.addAction(UIAction { [weak self, weak field] _ in
                guard let self, let field else { return }
                self.percentages[key] = min(100, Int(field.text ?? "") ?? 0)
                self.updateValues()
            }, for: .editingChanged)
            // Snap to a valid 5% step when done typing
            field.addAction(UIAction { [weak self, weak field] _ in
                guard let self, let field else { return }
                let typed = Int(field.text ?? "") ?? (self.percentages[key] ?? 5)
                let snapped = Int((Double(typed) / 5).rounded()) * 5
                self.percentages[key] = min(80, max(5, snapped))
                self.updateValues()
            }, for: .editingDidEnd)
            fields[key] = field

            let suffix = label("%", .subheadline)
            suffix.setContentHuggingPriority(.required, for: .horizontal)
            let row = UIStackView(arrangedSubviews: [title, field, suffix])
            row.spacing = 6
            row.alignment = .center

            let slider = ImportanceSlider()
            slider.minimumValue = 5
            slider.maximumValue = 80
            slider.value = Float(percentages[key] ?? 20)
            slider.tintColor = .blendMocha
            slider.accessibilityLabel = "\(CoffeePreferences.titles[key] ?? key) importance"
            slider.accessibilityIdentifier = "priority-\(key)"
            slider.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            slider.addAction(UIAction { [weak self, weak slider] _ in
                guard let self, let slider else { return }
                self.view.endEditing(true)
                // Independent: touches only this key
                self.percentages[key] = Int((slider.value / 5).rounded()) * 5
                self.updateValues()
            }, for: .valueChanged)
            sliders[key] = slider
            let minus = stepButton(symbol: "minus.circle", key: key, slider: slider, change: -5)
            let plus = stepButton(symbol: "plus.circle", key: key, slider: slider, change: 5)
            let controls = UIStackView(arrangedSubviews: [minus, slider, plus])
            controls.spacing = 8
            let card = UIStackView(arrangedSubviews: [row, controls])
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
        configure(skipButton, title: isOnboarding ? "Skip for now" : "Not now", action: #selector(skip))
        saveButton.accessibilityIdentifier = "saveCoffeePreferences"
        defaultsButton.accessibilityIdentifier = "defaultCoffeePreferences"
        items += [saveButton, defaultsButton, skipButton]
        let stack = UIStackView(arrangedSubviews: items)
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.keyboardDismissMode = .interactive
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

    private var total: Int { percentages.values.reduce(0, +) }
    private var selection: CoffeePreferences? { CoffeePreferences(percentages: percentages) }

    private func updateValues() {
        for key in BlendScore.categoryKeys {
            let percent = percentages[key] ?? 5
            if let field = fields[key], !field.isFirstResponder { field.text = "\(percent)" }
            sliders[key]?.value = Float(percent)
            sliders[key]?.accessibilityValue = "\(percent) percent of your fit score"
        }
        let diff = 100 - total
        if diff == 0 {
            totalLabel.text = "Total: 100% ✓"
            totalLabel.textColor = .blendEspresso
        } else {
            totalLabel.text = diff > 0 ? "Total: \(total)% — \(diff)% left to assign"
                                       : "Total: \(total)% — \(-diff)% over"
            totalLabel.textColor = .systemRed
        }
    }

    private func doneToolbar() -> UIToolbar {
        let bar = UIToolbar()
        bar.sizeToFit()
        bar.items = [UIBarButtonItem(systemItem: .flexibleSpace),
                     UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
                         self?.view.endEditing(true)
                     })]
        return bar
    }

    private func stepButton(symbol: String, key: String, slider: UISlider, change: Int) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: symbol), for: .normal)
        button.tintColor = .blendEspresso
        button.accessibilityLabel = "\(change > 0 ? "Increase" : "Decrease") \(CoffeePreferences.titles[key] ?? key) by 5 percentage points"
        button.accessibilityIdentifier = "\(change > 0 ? "increase" : "decrease")-\(key)"
        button.widthAnchor.constraint(equalToConstant: 44).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        stepButtons.append(button)
        button.addAction(UIAction { [weak self, weak slider] _ in
            guard let self, !self.busy, let slider else { return }
            slider.value = min(slider.maximumValue, max(slider.minimumValue, slider.value + Float(change)))
            slider.sendActions(for: .valueChanged)
        }, for: .touchUpInside)
        return button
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
                self.percentages = CoffeePreferences(percentages: (saved ?? .initial).percentages)?.percentages
                    ?? CoffeePreferences.initial.percentages
                self.loadedUser = user
                self.updateValues()
                self.setBusy(false)
                self.status.text = saved?.isLegacy == true ? "Your older priorities are shown in 5% steps. Save to apply this mix." : saved == nil ? "This is the default mix. Adjust it and save, or keep the defaults." : nil
            } catch {
                self.status.text = "Couldn't load your preferences. Reopen this page when connected to avoid replacing saved choices."
            }
        }
    }

    @objc private func savePreferences() {
        view.endEditing(true)   // commits and snaps any field being typed in
        guard total == 100, let prefs = selection else {
            status.text = "Your priorities add up to \(total)%. Adjust them to reach exactly 100% before saving."
            return
        }
        persist(prefs)
    }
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
                self.close()
            } catch {
                self.setBusy(false)
                self.status.text = "Couldn't save. Your choices are still here; check your connection and try again."
            }
        }
    }
    @objc private func skip() {
        guard let user = currentUserID() else { close(); return }
        UserDefaults.standard.set(true, forKey: "coffeePreferencesPromptSeen-\(user)")
        close()
    }

    /// Pushed from Settings or Blend: go back. Presented as the first-run survey: dismiss.
    private func close() {
        if navigationController?.viewControllers.first === self, presentingViewController != nil {
            dismiss(animated: true)
        } else {
            navigationController?.popViewController(animated: true)
        }
    }
    private func setBusy(_ value: Bool) {
        busy = value
        sliders.values.forEach { $0.isEnabled = !value }
        fields.values.forEach { $0.isEnabled = !value }
        stepButtons.forEach { $0.isEnabled = !value }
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

/// VoiceOver moves one 5% survey step instead of rounding away a fractional increment.
private final class ImportanceSlider: UISlider {
    override func accessibilityIncrement() {
        value = min(maximumValue, value + 5)
        sendActions(for: .valueChanged)
    }
    override func accessibilityDecrement() {
        value = max(minimumValue, value - 5)
        sendActions(for: .valueChanged)
    }
}
