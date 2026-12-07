//
//  ProfileViewController.swift
//  blend-project
//

import UIKit
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage

class ProfileViewController: UIViewController {


    @IBOutlet weak var profileImageView: UIImageView!
    @IBOutlet weak var nameLabel: UILabel!
    @IBOutlet weak var usernameLabel: UILabel!
    @IBOutlet weak var bioLabel: UILabel!
    @IBOutlet weak var shopsCountLabel: UILabel!
    @IBOutlet weak var ratingsCountLabel: UILabel!
    @IBOutlet weak var friendsCountLabel: UILabel!
    @IBOutlet weak var friendsCard: UIView!
    @IBOutlet weak var contentStack: UIStackView!
    @IBOutlet weak var tastePlaceholder: UIView!

    private let tasteSummary = RatingSummaryCard(title: "Your taste")

    private let friendsButton = UIButton(type: .custom)
    private let friendsService = FriendsService()
    private let db = Firestore.firestore()
    private var ratings: [QueryDocumentSnapshot] = []
    private let noRatingsLabel = UILabel()
    // Only cards on screen load their photos.
    private let ratingsView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = ProfileRatingCell.size
        layout.minimumLineSpacing = 12
        return UICollectionView(frame: .zero, collectionViewLayout: layout)
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        // Clear storyboard placeholder text so it never shows as real data.
        nameLabel.text = nil
        usernameLabel.text = nil
        bioLabel.text = nil
        shopsCountLabel.text = "0"
        ratingsCountLabel.text = "0"
        friendsCountLabel.text = "—"
        friendsCard.accessibilityElements = [friendsButton]
        friendsButton.accessibilityLabel = "Open Friends"
        friendsButton.addTarget(self, action: #selector(openFriends), for: .touchUpInside)
        friendsButton.translatesAutoresizingMaskIntoConstraints = false
        friendsCard.addSubview(friendsButton)
        NSLayoutConstraint.activate([
            friendsButton.topAnchor.constraint(equalTo: friendsCard.topAnchor),
            friendsButton.leadingAnchor.constraint(equalTo: friendsCard.leadingAnchor),
            friendsButton.bottomAnchor.constraint(equalTo: friendsCard.bottomAnchor),
            friendsButton.trailingAnchor.constraint(equalTo: friendsCard.trailingAnchor)
        ])
        if let index = contentStack.arrangedSubviews.firstIndex(of: tastePlaceholder) {
            contentStack.removeArrangedSubview(tastePlaceholder)
            tastePlaceholder.removeFromSuperview()
            tasteSummary.accessibilityIdentifier = "profileTasteSummary"
            tasteSummary.showNotice("Loading your rating averages…")
            contentStack.insertArrangedSubview(tasteSummary, at: index)
        }
        addRatingsSection()
    }

    // Ensures that profile will reflect updates
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadUserProfile()
        loadRatings()
        loadFriendsCount()
    }

    @objc private func openFriends() {
        (tabBarController as? MainTabBarController)?.openFriends()
    }

    private func loadFriendsCount() {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        friendsCountLabel.text = "—"
        friendsButton.accessibilityValue = nil
        Task { [weak self] in
            guard let self,
                  let connections = try? await self.friendsService.connectionsForUser(uid),
                  Auth.auth().currentUser?.uid == uid else { return }
            let count = connections.filter { $0.status == .accepted }.count
            self.friendsCountLabel.text = count.formatted()
            self.friendsButton.accessibilityValue = count == 1 ? "1 friend" : "\(count) friends"
        }
    }

    private func loadUserProfile() {
        // Get logged in user's uid
        guard let uid = Auth.auth().currentUser?.uid else {
            print("No user is signed in.")
            return
        }

        // Fetch the user's document from Firestore
        db.collection("users").document(uid).getDocument { [weak self] snapshot, error in
            // Ignore the result if a different user signed in while this was loading
            guard let self = self, Auth.auth().currentUser?.uid == uid else { return }
            guard let data = snapshot?.data(), error == nil else {
                print("Error fetching user profile: \(error?.localizedDescription ?? "Unknown error")")
                return
            }

            self.nameLabel.text = data["name"] as? String
            let username = data["username"] as? String ?? ""
            self.usernameLabel.text = username.isEmpty ? nil : "@\(username)"
            self.bioLabel.text = data["bio"] as? String
            // Shops and Ratings counts come from your ratings (loadRatings), so they never drift.

            // Update pfp
            self.profileImageView.image = nil
            if let photoURLString = data["photoURL"] as? String,
               !photoURLString.isEmpty,
               let url = URL(string: photoURLString) {

                URLSession.shared.dataTask(with: url) { data, _, error in
                    if let error = error {
                        print("Error downloading profile image: \(error.localizedDescription)")
                        return
                    }
                    if let data = data, let image = UIImage(data: data) {
                        DispatchQueue.main.async {
                            guard Auth.auth().currentUser?.uid == uid else { return }
                            self.profileImageView.image = image
                        }
                    }
                }.resume()
            }
        }
    }

    private func addRatingsSection() {
        let title = UILabel()
        title.text = "Shops you've visited"
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        title.textColor = .blendInk

        noRatingsLabel.text = "No shops yet. Rate a shop to see it here."
        noRatingsLabel.font = .systemFont(ofSize: 14)
        noRatingsLabel.textColor = .blendMuted
        noRatingsLabel.numberOfLines = 0
        noRatingsLabel.isHidden = true

        ratingsView.backgroundColor = .clear
        ratingsView.showsHorizontalScrollIndicator = false
        ratingsView.alwaysBounceHorizontal = true
        ratingsView.isPrefetchingEnabled = false
        ratingsView.dataSource = self
        ratingsView.delegate = self
        ratingsView.register(ProfileRatingCell.self, forCellWithReuseIdentifier: "Rating")
        let height = ratingsView.heightAnchor.constraint(equalToConstant: ProfileRatingCell.size.height)
        height.priority = .init(999)
        height.isActive = true

        let section = UIStackView(arrangedSubviews: [title, noRatingsLabel, ratingsView])
        section.axis = .vertical
        section.spacing = 10
        // "Your taste" comes first, then the shops you've visited.
        let index = contentStack.arrangedSubviews.firstIndex(of: tasteSummary).map { $0 + 1 }
            ?? contentStack.arrangedSubviews.count
        contentStack.insertArrangedSubview(section, at: index)
    }

    private func loadRatings() {
        guard let uid = Auth.auth().currentUser?.uid else { return }

        // Sorted client-side 
        db.collection("ratings").whereField("userId", isEqualTo: uid).getDocuments { [weak self] snapshot, error in
            guard let self = self, Auth.auth().currentUser?.uid == uid else { return }
            if let error = error {
                print("Error fetching ratings: \(error.localizedDescription)")
                self.tasteSummary.showNotice("Couldn’t load your rating averages. Reopen Profile to try again.")
                return
            }
            let ratings = (snapshot?.documents ?? [])
                .sorted {
                    let a = ($0.data()["updatedAt"] as? Timestamp)?.dateValue() ?? .distantPast
                    let b = ($1.data()["updatedAt"] as? Timestamp)?.dateValue() ?? .distantPast
                    return a > b
                }

            if snapshot?.metadata.isFromCache == false {
                Task {
                    for rating in ratings {
                        await ShopService().addOlderRating(id: rating.documentID, data: rating.data(), user: uid)
                    }
                }
            }
            var summary = ShopSummary()
            for document in ratings {
                guard let raw = document.data()["ratings"] as? [String: Int],
                      let stars = ShopSummary.normalized(raw), stars.values.contains(where: { $0 > 0 }) else { continue }
                summary = summary.applying(ShopSummary.change(from: nil, to: stars))
            }
            if summary.count == 0 {
                self.tasteSummary.showNotice("Rate a café to see your category averages.")
            } else {
                self.tasteSummary.show(summary, person: "rating", people: "ratings")
            }
            // Each rating is one shop; Ratings adds up first ratings and revisits.
            let totals = RatingActivity.profileTotals(ratings.map { $0.data() })
            self.shopsCountLabel.text = totals.shops.formatted()
            self.ratingsCountLabel.text = totals.ratings.formatted()
            self.ratings = ratings
            self.noRatingsLabel.isHidden = !ratings.isEmpty
            self.ratingsView.isHidden = ratings.isEmpty
            self.ratingsView.reloadData()
        }
    }

    private func openRating(_ document: QueryDocumentSnapshot) {
        let rating = document.data()
        guard let uid = Auth.auth().currentUser?.uid, rating["userId"] as? String == uid else { return }
        let page = SavedRatingViewController(
            rating: rating, updatedAt: (rating["updatedAt"] as? Timestamp)?.dateValue(),
            ratingID: document.documentID
        )
        navigationController?.pushViewController(page, animated: true)
    }

    private func confirmDelete(_ document: QueryDocumentSnapshot, shopName: String) {
        let alert = UIAlertController(title: "Delete rating?", message: "Your rating of \(shopName) will be removed.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            self?.deleteRating(document)
        })
        present(alert, animated: true)
    }

    private func deleteRating(_ document: QueryDocumentSnapshot) {
        guard let uid = Auth.auth().currentUser?.uid else { return }

        // Read it again first: the stored stars must match what comes out of the shop's totals.
        document.reference.getDocument(source: .server) { [weak self] snapshot, error in
            guard let self, Auth.auth().currentUser?.uid == uid else { return }
            guard let data = snapshot?.data() else {
                self.showMessage("Couldn't delete rating", error?.localizedDescription ?? "It was already deleted.")
                self.loadRatings()
                return
            }
            self.deleteRating(document, data: data, uid: uid)
        }
    }

    private func deleteRating(_ document: QueryDocumentSnapshot, data: [String: Any], uid: String) {
        // Undo what posting did: remove the rating, its part of the shop's totals, and the shop-visited count.
        let batch = db.batch()
        batch.deleteDocument(document.reference)
        if let stars = ShopService.countedRatings(in: data), let shopId = data["shopId"] as? String {
            ShopService.add(ShopSummary.change(from: stars, to: nil), for: shopId, to: batch)
        }
        batch.setData(["shopsVisitedCount": FieldValue.increment(Int64(-1))], forDocument: db.collection("users").document(uid), merge: true)
        batch.commit { [weak self] error in
            guard let self = self else { return }
            if let error = error {
                self.showMessage("Couldn't delete rating", error.localizedDescription)
                return
            }
            if let photoURL = data["photoURL"] as? String, !photoURL.isEmpty {
                Storage.storage().reference(forURL: photoURL).delete { error in
                    if let error = error { print("Error deleting rating photo: \(error.localizedDescription)") }
                }
            }
            self.loadUserProfile()
            self.loadRatings()
        }
    }
}

extension ProfileViewController: UICollectionViewDataSource, UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { ratings.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "Rating", for: indexPath) as! ProfileRatingCell
        let document = ratings[indexPath.item]
        let rating = document.data()
        cell.show(rating, updatedAt: (rating["updatedAt"] as? Timestamp)?.dateValue(), onOpen: { [weak self] in
            self?.openRating(document)
        }, onEdit: { [weak self] in
            self?.editSavedRating(rating)
        }, onDelete: { [weak self] in
            self?.confirmDelete(document, shopName: rating["shopName"] as? String ?? "Unknown shop")
        })
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        openRating(ratings[indexPath.item])
    }
}
