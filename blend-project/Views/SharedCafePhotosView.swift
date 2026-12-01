import UIKit

/// Shows only photos explicitly shared with the Blend community.
final class SharedCafePhotosView: UIStackView {
    private var downloads: [URLSessionDataTask] = []

    init() {
        super.init(frame: .zero)
        axis = .vertical
        spacing = 8
    }

    required init(coder: NSCoder) { fatalError("Use init()") }

    deinit {
        downloads.forEach { $0.cancel() }
    }

    func showMessage(_ message: String) {
        reset()
        let label = UILabel()
        label.text = message
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .blendMuted
        addArrangedSubview(label)
    }

    func showPhotos(_ urls: [URL]) {
        guard !urls.isEmpty else {
            showMessage("No community photos yet. You can share a photo when rating this café.")
            return
        }
        reset()
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 160).isActive = true
        let row = UIStackView()
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(row)
        addArrangedSubview(scroll)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor)
        ])
        for url in urls.prefix(12) {
            let image = UIImageView(image: UIImage(systemName: "photo"))
            image.contentMode = .scaleAspectFit
            image.tintColor = .blendMuted
            image.backgroundColor = .blendLatte
            image.clipsToBounds = true
            image.layer.cornerRadius = 10
            image.isAccessibilityElement = true
            image.accessibilityLabel = "Loading community café photo"
            image.widthAnchor.constraint(equalToConstant: 210).isActive = true
            row.addArrangedSubview(image)
            let request = URLRequest(url: url, timeoutInterval: 20)
            let task = URLSession.shared.dataTask(with: request) { [weak image] data, response, error in
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                let photo = error == nil && (200...299).contains(status) && (data?.count ?? 0) <= 8_000_000
                    ? data.flatMap(UIImage.init(data:)) : nil
                DispatchQueue.main.async {
                    image?.image = photo ?? UIImage(systemName: "photo")
                    image?.contentMode = photo == nil ? .scaleAspectFit : .scaleAspectFill
                    image?.accessibilityLabel = photo == nil ? "Photo unavailable" : "Community café photo"
                }
            }
            downloads.append(task)
            task.resume()
        }
    }

    private func reset() {
        downloads.forEach { $0.cancel() }
        downloads.removeAll()
        for subview in arrangedSubviews {
            removeArrangedSubview(subview)
            subview.removeFromSuperview()
        }
    }
}
