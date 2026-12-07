import MapKit
import UIKit

/// Discover › Picked for your taste › See all: the scored nearby cafés, best match first.
final class TastePicksViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let picks: [TastePick]
    var onSelect: ((NearbyCafe) -> Void)?

    init(picks: [TastePick]) {
        self.picks = picks
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(picks:)") }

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
        let title = UILabel()
        title.text = "Picked for your taste"
        title.font = UIFontMetrics(forTextStyle: .title1).scaledFont(for: .systemFont(ofSize: 28, weight: .bold))
        title.adjustsFontForContentSizeCategory = true
        title.textColor = .blendInk
        title.numberOfLines = 0
        title.accessibilityTraits = .header
        let note = UILabel()
        note.text = "Nearby cafés others have rated, scored with your coffee preferences. Places you've already rated are last."
        note.font = .preferredFont(forTextStyle: .footnote)
        note.adjustsFontForContentSizeCategory = true
        note.textColor = .blendMuted
        note.numberOfLines = 0
        let table = UITableView(frame: .zero, style: .plain)
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.dataSource = self
        table.delegate = self
        let stack = UIStackView(arrangedSubviews: [back, title, note, table])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
        ])
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { picks.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let pick = picks[indexPath.row]
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        var content = cell.defaultContentConfiguration()
        content.text = pick.cafe.mapItem.name ?? "Coffee shop"
        content.textProperties.font = .preferredFont(forTextStyle: .headline)
        content.textProperties.color = .blendInk
        var details = ["\(pick.matchPercent)% match", String(format: "★ %.1f", pick.fit), pick.cafe.distanceText]
        details.append(pick.ratedByYou ? "you've rated it" : nil)
        content.secondaryText = details.compactMap { $0 }.joined(separator: " · ")
        content.secondaryTextProperties.color = .blendMuted
        content.image = UIImage(systemName: "cup.and.saucer.fill")
        content.imageProperties.tintColor = .blendMocha
        cell.contentConfiguration = content
        cell.backgroundColor = .clear
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        onSelect?(picks[indexPath.row].cafe)
    }
}
