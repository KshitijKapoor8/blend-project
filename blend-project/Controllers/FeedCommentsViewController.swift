import FirebaseAuth
import UIKit

final class FeedCommentsViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UITextViewDelegate {
    private let ratingID: String
    private let ownerID: String
    private var names: [String: String]
    private let viewer: String
    private let service: FeedCommentsProviding
    private let currentUserID: () -> String?
    private var comments: [FeedComment] = []
    private let table = UITableView(frame: .zero, style: .plain)
    private let input = UITextView()
    private let post = UIButton(type: .system)
    private let status = UILabel()
    private let refresh = UIRefreshControl()
    private var loading = false
    private var posting = false
    private var loaded = false
    /// Set when opened from a Feed post: the page then shows the whole post above its comments.
    private let postHeader: FeedPostHeader?

    /// Opens a Feed post: its ratings, likes, and comments. `onLike` toggles the viewer's like.
    convenience init(post: FeedItem, viewer: String, names: [String: String], onLike: @escaping () -> Void) {
        self.init(ratingID: post.rating.id, ownerID: post.rating.userId, viewer: viewer, names: names,
                  header: FeedPostHeader(item: post))
        postHeader?.onLike = onLike
        updateLike(post.rating, pending: false)
    }

    init(ratingID: String, ownerID: String, viewer: String, names: [String: String],
         service: FeedCommentsProviding? = nil, currentUserID: (() -> String?)? = nil, header: FeedPostHeader? = nil) {
        self.postHeader = header
        self.ratingID = ratingID
        self.ownerID = ownerID
        self.viewer = viewer
        self.names = names
        self.service = service ?? FeedCommentsService()
        self.currentUserID = currentUserID ?? { Auth.auth().currentUser?.uid }
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(ratingID:ownerID:viewer:names:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .blendCream
        title = postHeader == nil ? "Comments" : "Post"
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Close", style: .plain, target: self, action: #selector(close))
        navigationController?.navigationBar.tintColor = .blendEspresso
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .blendCream
        appearance.titleTextAttributes = [.foregroundColor: UIColor.blendInk]
        navigationController?.navigationBar.standardAppearance = appearance
        navigationController?.navigationBar.scrollEdgeAppearance = appearance
        table.backgroundColor = .clear
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 90
        table.keyboardDismissMode = .interactive
        refresh.addTarget(self, action: #selector(reload), for: .valueChanged)
        table.refreshControl = refresh
        status.font = .preferredFont(forTextStyle: .footnote)
        status.adjustsFontForContentSizeCategory = true
        status.textColor = .blendMuted
        status.numberOfLines = 0
        input.delegate = self
        input.font = .preferredFont(forTextStyle: .body)
        input.adjustsFontForContentSizeCategory = true
        input.backgroundColor = .blendCard
        input.textColor = .blendInk
        input.layer.cornerRadius = 10
        input.textContainerInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        input.accessibilityLabel = "Write a comment, up to 500 characters"
        input.heightAnchor.constraint(equalToConstant: 100).isActive = true
        var config = UIButton.Configuration.filled()
        config.title = "Post comment"
        config.baseBackgroundColor = .blendEspresso
        config.baseForegroundColor = .blendCard
        post.configuration = config
        post.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        post.addTarget(self, action: #selector(postComment), for: .touchUpInside)
        // On a post page the post is at the top, so the comment status sits by the reply box.
        let stack = UIStackView(arrangedSubviews: postHeader == nil ? [status, table, input, post] : [table, status, input, post])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -12)
        ])
        updatePostButton()
        reload()
    }

    /// With a post, section 0 is the post itself and section 1 the comments; otherwise just comments.
    private var commentSection: Int { postHeader == nil ? 0 : 1 }

    /// Shows the post's current likes. Called again when the Feed finishes a like or unlike.
    func updateLike(_ rating: FeedRating, pending: Bool) {
        postHeader?.setLike(liked: rating.likedBy.contains(viewer), count: rating.likeCount,
                            enabled: !pending && currentUserID() == viewer)
    }

    @objc private func close() { dismiss(animated: true) }

    @objc private func reload() {
        guard !loading, !posting, currentUserID() == viewer else {
            refresh.endRefreshing()
            return
        }
        loading = true
        status.text = "Loading comments…"
        updatePostButton()
        Task { [weak self] in
            guard let self else { return }
            defer {
                self.loading = false
                self.refresh.endRefreshing()
                self.updatePostButton()
            }
            do {
                let cachedNames = await self.service.cachedAuthorNames(for: self.viewer)
                let result = try await self.service.load(ratingID: self.ratingID)
                guard self.currentUserID() == self.viewer else { return }
                self.names.merge(cachedNames) { _, cached in cached }
                self.comments = result
                self.loaded = true
                self.status.text = result.isEmpty ? "No comments yet. Start the conversation." : "Showing the latest \(result.count) comments."
                self.table.reloadData()
            } catch {
                self.status.text = "Couldn't load comments. Pull down to retry."
            }
        }
    }

    @objc private func postComment() {
        guard !posting, loaded, !loading, let text = FeedComment.validatedText(input.text),
              currentUserID() == viewer else { return }
        posting = true
        input.isEditable = false
        updatePostButton()
        Task { [weak self] in
            guard let self else { return }
            defer {
                self.posting = false
                self.input.isEditable = true
                self.updatePostButton()
            }
            do {
                let comment = try await self.service.post(text, ratingID: self.ratingID, uid: self.viewer)
                guard self.currentUserID() == self.viewer else { return }
                self.comments.append(comment)
                self.comments = Array(self.comments.suffix(50))
                self.input.text = ""
                self.status.text = "Comment posted."
                self.table.reloadData()
                self.table.scrollToRow(at: IndexPath(row: self.comments.count - 1, section: self.commentSection), at: .bottom, animated: true)
            } catch {
                self.status.text = "Couldn't post. Your comment is still here; check your connection or friendship and try again."
            }
        }
    }

    private func updatePostButton() {
        post.isEnabled = currentUserID() == viewer && loaded && !loading && !posting && FeedComment.validatedText(input.text ?? "") != nil
        post.configuration?.title = posting ? "Posting…" : "Post comment"
    }

    func textViewDidChange(_ textView: UITextView) { updatePostButton() }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        let next = (textView.text as NSString).replacingCharacters(in: range, with: text)
        return next.utf16.count <= FeedComment.maximumLength
    }

    func numberOfSections(in tableView: UITableView) -> Int { commentSection + 1 }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == commentSection ? comments.count : 1
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section != commentSection, let postHeader {
            // The post is a self-sizing cell, so it always fits its photo, ratings and review.
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.backgroundColor = .clear
            cell.selectionStyle = .none
            cell.separatorInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: .greatestFiniteMagnitude)
            postHeader.removeFromSuperview()
            postHeader.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(postHeader)
            NSLayoutConstraint.activate([
                postHeader.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
                postHeader.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor),
                postHeader.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor),
                postHeader.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor)
            ])
            return cell
        }
        let comment = comments[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        var content = cell.defaultContentConfiguration()
        let author = comment.authorID == viewer ? "You" : names[comment.authorID] ?? "Blend member"
        content.text = author + "\n" + comment.text
        content.textProperties.numberOfLines = 0
        content.textProperties.color = .blendInk
        content.secondaryText = comment.createdAt.formatted(date: .abbreviated, time: .shortened)
        content.secondaryTextProperties.color = .blendMuted
        cell.contentConfiguration = content
        cell.backgroundColor = .blendCard
        return cell
    }

    func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        guard indexPath.section == commentSection else { return false }
        return comments[indexPath.row].authorID == viewer || ownerID == viewer
    }

    func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.section == commentSection, !posting, !loading,
              currentUserID() == viewer else { return }
        let comment = comments[indexPath.row]
        posting = true
        updatePostButton()
        Task { [weak self] in
            guard let self else { return }
            defer {
                self.posting = false
                self.updatePostButton()
            }
            do {
                try await self.service.delete(comment, ratingID: self.ratingID)
                guard self.currentUserID() == self.viewer else { return }
                self.comments.removeAll { $0.id == comment.id }
                self.table.reloadData()
            } catch {
                self.status.text = "Couldn't delete the comment. Try again."
            }
        }
    }
}
