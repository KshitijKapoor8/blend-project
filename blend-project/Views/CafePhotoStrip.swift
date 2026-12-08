import UIKit

/// A sideways-scrolling row of café photos. Only photos on screen are downloaded. Hidden when empty.
final class CafePhotoStrip: UICollectionView, UICollectionViewDataSource {
    private var photos: [CafePhoto] = []

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 260, height: 190)
        layout.minimumLineSpacing = 10
        super.init(frame: .zero, collectionViewLayout: layout)
        backgroundColor = .clear
        showsHorizontalScrollIndicator = false
        isPrefetchingEnabled = false
        isHidden = true
        dataSource = self
        register(CafePhotoCell.self, forCellWithReuseIdentifier: "Photo")
        let height = heightAnchor.constraint(equalToConstant: 190)
        height.priority = .init(999)
        height.isActive = true
    }

    required init?(coder: NSCoder) { fatalError("Use init()") }

    func show(_ photos: [CafePhoto]) {
        guard photos != self.photos else { return }
        self.photos = photos
        isHidden = photos.isEmpty
        reloadData()
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { photos.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "Photo", for: indexPath) as! CafePhotoCell
        cell.show(photos[indexPath.item])
        return cell
    }
}
