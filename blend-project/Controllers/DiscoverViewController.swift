import MapKit
import UIKit
import FirebaseAuth
import FirebaseFirestore

final class DiscoverViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    private let locationButton = UIButton(type: .system)
    private let searchBar = UISearchBar()
    private let statusLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let resultMode = UISegmentedControl(items: ["List", "Map"])
    private let map = CafeMapView(frame: .zero)
    private let recenterButton = UIButton(type: .system)
    private let retryButton = UIButton(type: .system)
    private let visitFilterButton = UIButton(type: .system)
    private let clearFiltersButton = UIButton(type: .system)
    private let filterNote = UILabel()
    private var visitFilter = CafeVisitFilter.all
    private var ratedShopIDs = Set<String>()
    private var ratingsRequestID = UUID()
    private var isSearching = false
    private var searchError: String?
    private let service = CafeSearchService()
    private var area: CafeSearchArea?
    private var cafes: [NearbyCafe] = []
    private var task: Task<Void, Never>?
    private var requestID = UUID()

    private let db = Firestore.firestore()
    private var profileRadiusMiles: Double?

    private var visibleCafes: [NearbyCafe] {
        CafeResultFilter.apply(cafes, query: searchBar.text ?? "", visit: visitFilter,
                               ratedShopIDs: ratedShopIDs)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .blendCream
        let titleLabel = UILabel()
        titleLabel.text = "Discover"
        titleLabel.font = .systemFont(ofSize: 30, weight: .bold)
        titleLabel.textColor = .blendInk
        titleLabel.accessibilityTraits = .header
        locationButton.setImage(UIImage(systemName: "mappin.and.ellipse"), for: .normal)
        locationButton.tintColor = .blendEspresso
        locationButton.titleLabel?.font = .preferredFont(forTextStyle: .subheadline)
        locationButton.titleLabel?.numberOfLines = 2
        locationButton.accessibilityIdentifier = "locationAndRadius"
        locationButton.addTarget(self, action: #selector(editLocation), for: .touchUpInside)
        locationButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        let header = UIStackView(arrangedSubviews: [titleLabel, locationButton])
        header.axis = .horizontal
        header.alignment = .center
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        header.spacing = 8
        searchBar.placeholder = "Search coffee shops"
        searchBar.searchBarStyle = .minimal
        searchBar.delegate = self
        searchBar.accessibilityIdentifier = "coffeeShopSearch"
        statusLabel.numberOfLines = 0
        statusLabel.font = .preferredFont(forTextStyle: .subheadline)
        statusLabel.textColor = .blendMuted
        statusLabel.accessibilityTraits = .updatesFrequently
        let nearLabel = UILabel()
        nearLabel.text = "Near you"
        nearLabel.font = .preferredFont(forTextStyle: .headline)
        nearLabel.textColor = .blendInk
        nearLabel.accessibilityTraits = .header
        retryButton.setTitle("Try again", for: .normal)
        retryButton.tintColor = .blendEspresso
        retryButton.addTarget(self, action: #selector(loadCafes), for: .touchUpInside)
        retryButton.isHidden = true
        resultMode.selectedSegmentIndex = 0
        resultMode.accessibilityLabel = "Coffee shop results view"
        resultMode.addTarget(self, action: #selector(changeResultMode), for: .valueChanged)
        resultMode.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        visitFilterButton.showsMenuAsPrimaryAction = true
        visitFilterButton.accessibilityIdentifier = "cafeVisitFilter"
        visitFilterButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        updateFilterMenu()
        filterNote.text = "Based on ratings saved on this device. Other ratings or visits may be missing."
        filterNote.font = .preferredFont(forTextStyle: .footnote)
        filterNote.adjustsFontForContentSizeCategory = true
        filterNote.textColor = .blendMuted
        filterNote.numberOfLines = 0
        filterNote.isHidden = true
        clearFiltersButton.setTitle("Clear filters", for: .normal)
        clearFiltersButton.accessibilityIdentifier = "clearCafeFilters"
        clearFiltersButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        clearFiltersButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        clearFiltersButton.setContentHuggingPriority(.required, for: .horizontal)
        clearFiltersButton.addTarget(self, action: #selector(clearFilters), for: .touchUpInside)
        clearFiltersButton.isEnabled = false
        let filterRow = UIStackView(arrangedSubviews: [resultMode, visitFilterButton])
        filterRow.spacing = 10
        filterRow.distribution = .fillEqually
        let countRow = UIStackView(arrangedSubviews: [statusLabel, clearFiltersButton])
        countRow.spacing = 8
        countRow.alignment = .center
        recenterButton.setTitle("Recenter search area", for: .normal)
        recenterButton.tintColor = .blendEspresso
        recenterButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        recenterButton.addTarget(self, action: #selector(recenterMap), for: .touchUpInside)
        map.cornerRadius = 10
        map.clipsToBounds = true
        map.accessibilityIdentifier = "coffeeShopMap"
        map.onShowCafe = { [weak self] cafe in self?.showDetails(for: cafe) }
        map.onShowCafeChoices = { [weak self] cafes in self?.chooseCafe(cafes) }
        let results = UIView()
        for child in [tableView, map] {
            child.translatesAutoresizingMaskIntoConstraints = false
            results.addSubview(child)
            NSLayoutConstraint.activate([
                child.topAnchor.constraint(equalTo: results.topAnchor),
                child.bottomAnchor.constraint(equalTo: results.bottomAnchor),
                child.leadingAnchor.constraint(equalTo: results.leadingAnchor),
                child.trailingAnchor.constraint(equalTo: results.trailingAnchor),
            ])
        }
        let stack = UIStackView(arrangedSubviews: [header, searchBar, filterRow, filterNote, nearLabel, countRow, retryButton, recenterButton, results])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 80
        tableView.keyboardDismissMode = .onDrag
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "Cafe")
        restoreArea()
        fetchProfileRadiusIfNeeded()
        updateLocationButton()
        changeResultMode()
        if let area {
            map.setArea(area)
            loadCafes()
        } else {
            showNoAreaState()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadCachedRatings()
    }

    private func loadCachedRatings() {
        let request = UUID()
        ratingsRequestID = request
        ratedShopIDs = []
        visitFilterButton.isEnabled = false
        updateResults()
        guard let uid = Auth.auth().currentUser?.uid else {
            visitFilter = .all
            updateFilterMenu()
            updateResults()
            return
        }
        // Never fall back to the server for these optional filters.
        db.collection("ratings").whereField("userId", isEqualTo: uid).getDocuments(source: .cache) { [weak self] snapshot, error in
            guard let self, self.ratingsRequestID == request, Auth.auth().currentUser?.uid == uid else { return }
            guard let snapshot, error == nil else {
                self.visitFilter = .all
                self.updateFilterMenu()
                self.visitFilterButton.accessibilityHint = "Saved ratings are unavailable on this device"
                self.updateResults()
                return
            }
            self.visitFilterButton.accessibilityHint = "Filters using ratings saved on this device"
            self.ratedShopIDs = Set(snapshot.documents.compactMap {
                guard $0.data()["userId"] as? String == uid else { return nil }
                return $0.data()["shopId"] as? String
            })
            self.visitFilterButton.isEnabled = true
            self.updateResults()
        }
    }

    private func updateFilterMenu() {
        visitFilterButton.setTitle(visitFilter.title + " ▾", for: .normal)
        visitFilterButton.accessibilityLabel = "Rating filter: " + visitFilter.menuTitle
        visitFilterButton.menu = UIMenu(children: CafeVisitFilter.allCases.map { filter in
            UIAction(title: filter.menuTitle, state: filter == visitFilter ? .on : .off) { [weak self] _ in
                guard let self else { return }
                self.visitFilter = filter
                self.updateFilterMenu()
                self.updateResults()
            }
        })
        filterNote.isHidden = visitFilter == .all
    }

    @objc private func clearFilters() {
        searchBar.text = ""
        visitFilter = .all
        updateFilterMenu()
        view.endEditing(true)
        updateResults()
    }

    private func chooseCafe(_ cafes: [NearbyCafe]) {
        let alert = UIAlertController(title: "Cafés at this location", message: "Choose a café to see its page.",
                                      preferredStyle: .actionSheet)
        for cafe in cafes {
            alert.addAction(UIAlertAction(title: cafe.mapItem.name ?? "Coffee shop", style: .default) { [weak self] _ in
                self?.showDetails(for: cafe)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.popoverPresentationController?.sourceView = map
        alert.popoverPresentationController?.sourceRect = CGRect(x: map.bounds.midX, y: map.bounds.midY, width: 1, height: 1)
        present(alert, animated: true)
    }

    @objc private func editLocation() {
        view.endEditing(true)
        let picker = LocationPickerViewController(area: area)
        picker.onSelect = { [weak self] area in
            guard let self else { return }
            self.area = area
            self.saveArea(area)
            self.updateLocationButton()
            self.changeResultMode()
            self.map.setArea(area)
            self.loadCafes()
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    private func updateLocationButton() {
        let title = area?.name ?? "Choose location"
        locationButton.setTitle(" " + title, for: .normal)
        locationButton.accessibilityLabel = "Location: \(title)"
    }

    /// Status text shown before the user has picked a location.
    private func showNoAreaState() {
        if let radius = profileRadiusMiles {
            statusLabel.text = "Choose a location to discover coffee shops within \(radius.formatted()) miles."
        } else {
            statusLabel.text = "Choose a location to discover nearby coffee shops."
        }
    }

    @objc private func changeResultMode() {
        view.endEditing(true)
        let showMap = resultMode.selectedSegmentIndex == 1 && area != nil
        tableView.isHidden = showMap
        map.isHidden = !showMap
        recenterButton.isHidden = !showMap
        if showMap {
            view.layoutIfNeeded()
            map.recenter(animated: false)
        }
    }

    @objc private func recenterMap() { map.recenter() }

    @objc private func loadCafes() {
        guard let area else { return }
        task?.cancel()
        service.cancel()
        let id = UUID()
        requestID = id
        cafes = []
        isSearching = true
        searchError = nil
        updateResultViews()
        statusLabel.text = "Finding coffee shops within \(area.radiusMiles.formatted()) miles…"
        retryButton.isHidden = true
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let results = try await self.service.cafes(in: area)
                guard !Task.isCancelled, self.requestID == id else { return }
                self.cafes = results
                self.isSearching = false
                self.updateResults()
            } catch {
                guard !Task.isCancelled, self.requestID == id else { return }
                self.isSearching = false
                self.searchError = "Couldn't load coffee shops. Check your connection and try again."
                self.updateResults()
            }
        }
    }

    private func updateResults() {
        let count = visibleCafes.count
        let hasFilters = !(searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || visitFilter != .all
        clearFiltersButton.isEnabled = hasFilters
        retryButton.isHidden = searchError == nil
        if area == nil {
            showNoAreaState()
        } else if isSearching, let area {
            statusLabel.text = "Finding coffee shops within \(area.radiusMiles.formatted()) miles…"
        } else if let searchError {
            statusLabel.text = searchError
        } else if cafes.isEmpty {
            statusLabel.text = "0 cafés found in this radius. Try another location or a larger radius."
        } else if count == 0 {
            statusLabel.text = "0 of \(cafes.count) cafés shown. Clear filters to see more."
        } else {
            statusLabel.text = "\(count) of \(cafes.count) cafés shown · nearest first"
        }
        updateResultViews()
    }

    private func updateResultViews() {
        tableView.reloadData()
        map.showCafes(visibleCafes)
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        // Text search narrows only the cafes already inside the selected radius.
        updateResults()
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) { searchBar.resignFirstResponder() }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { visibleCafes.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cafe = visibleCafes[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "Cafe", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = cafe.mapItem.name ?? "Coffee shop"
        content.secondaryText = [cafe.distanceText, cafe.mapItem.address?.fullAddress]
            .compactMap { $0 }.joined(separator: " · ")
        content.image = UIImage(systemName: "cup.and.saucer.fill")
        content.imageProperties.tintColor = .blendMocha
        content.textProperties.color = .blendInk
        content.secondaryTextProperties.color = .blendMuted
        content.secondaryTextProperties.numberOfLines = 0
        cell.contentConfiguration = content
        cell.backgroundColor = .blendCard
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        showDetails(for: visibleCafes[indexPath.row])
    }

    private func showDetails(for cafe: NearbyCafe) {
        view.endEditing(true)
        navigationController?.pushViewController(CafeDetailViewController(cafe: cafe), animated: true)
    }

    private func saveArea(_ area: CafeSearchArea) {
        UserDefaults.standard.set(["name": area.name, "latitude": area.coordinate.latitude,
                                  "longitude": area.coordinate.longitude, "radius": area.radiusMiles],
                                 forKey: "discoverSearchArea")
    }

    private func restoreArea() {
        guard let saved = UserDefaults.standard.dictionary(forKey: "discoverSearchArea"),
              let name = saved["name"] as? String,
              let latitude = saved["latitude"] as? Double,
              let longitude = saved["longitude"] as? Double,
              let radius = saved["radius"] as? Double,
              radius.isFinite, (0.5...50).contains(radius) else { return }
        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        guard CLLocationCoordinate2DIsValid(coordinate) else { return }
        area = CafeSearchArea(name: name, coordinate: coordinate, radiusMiles: radius)
    }

    private func fetchProfileRadiusIfNeeded() {
        // Only fetch if no saved area and a user is signed in
        guard area == nil, let uid = Auth.auth().currentUser?.uid else { return }
        db.collection("users").document(uid).getDocument { [weak self] snap, _ in
            guard let self = self, self.area == nil else { return }
            if let radiusNum = (snap?.data()? ["radiusMiles"] as? NSNumber)?.doubleValue,
               radiusNum.isFinite, (0.5...50).contains(radiusNum) {
                self.profileRadiusMiles = radiusNum
                self.updateLocationButton()
                self.showNoAreaState()
            }
        }
    }
}
