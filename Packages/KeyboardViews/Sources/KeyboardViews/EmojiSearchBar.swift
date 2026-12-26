import KeyboardCore
import KeyboardModel
import KeyboardWords
import UIKit

/// The field to look for an emoji: a button in the panel, and where the keys write while they search.
final class SearchField: UIControl {
    static let height = 34.0

    private let glass = UIImageView(image: UIImage(systemName: "magnifyingglass"))
    private let text = UILabel()
    private let caret = UIView()
    private var theme: Theme?
    /// Kept free at the end, for a button.
    var trailing = 8.0

    /// What was written, or nil while it is only a button.
    var query: String? {
        didSet { if query != oldValue { show() } }
    }

    init() {
        super.init(frame: .zero)
        layer.cornerCurve = .continuous
        glass.contentMode = .center
        // The end of what was written is what matters.
        text.lineBreakMode = .byTruncatingHead
        caret.layer.cornerRadius = 1
        for part in [glass, text, caret] {
            part.isUserInteractionEnabled = false
            addSubview(part)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Of the field and the buttons beside the emoji. A dark key would hardly show on iOS's dark gray, without the plate under it.
    static func ground(_ theme: Theme) -> UIColor { theme.isDark ? UIColor(white: 1, alpha: 0.12) : theme.letters.cap.ui }

    func use(_ theme: Theme, metrics: Metrics) {
        self.theme = theme
        backgroundColor = Self.ground(theme)
        layer.cornerRadius = metrics.cornerRadius
        text.font = .systemFont(ofSize: 16)
        glass.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        glass.tintColor = theme.letters.legend.ui.withAlphaComponent(0.55)
        caret.backgroundColor = .systemBlue
        show()
    }

    private func show() {
        let isEmpty = query?.isEmpty ?? true
        text.text = isEmpty ? String(localized: "Search emoji") : query
        text.textColor = theme?.letters.legend.ui.withAlphaComponent(isEmpty ? 0.55 : 1)
        caret.isHidden = query == nil
        accessibilityValue = query
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        glass.frame = CGRect(x: 6, y: 0, width: 24, height: bounds.height)
        let room = CGRect(x: 34, y: 0, width: max(bounds.width - 34 - trailing, 0), height: bounds.height)
        text.frame = room
        let isEmpty = query?.isEmpty ?? true
        let end = isEmpty ? 0 : min(text.intrinsicContentSize.width, room.width)
        caret.frame = CGRect(x: room.minX + end + (isEmpty ? -2 : 1), y: bounds.midY - 10, width: 2, height: 20)
    }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }
}

/// In place of the suggestions while the keys look for an emoji: what was written, and beside it what was found. No key moves for it.
final class EmojiSearchBar: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    var pick: (String) -> Void = { _ in }
    /// Back to all of them.
    var close: () -> Void = {}

    private(set) var found: [String] = []
    private let field = SearchField()
    private let back = UIButton(type: .system)
    private let list: UICollectionView
    private let flow = UICollectionViewFlowLayout()
    private let nothing = UILabel()
    private let pictures: EmojiPictures
    private var query: String?
    private var history = EmojiHistory()

    init(scale: Double) {
        pictures = EmojiPictures(scale: scale)
        flow.scrollDirection = .horizontal
        flow.minimumLineSpacing = 0
        flow.minimumInteritemSpacing = 0
        list = UICollectionView(frame: .zero, collectionViewLayout: flow)
        super.init(frame: .zero)
        backgroundColor = UIColor(white: 0.5, alpha: 0.004)
        list.backgroundColor = UIColor(white: 0.5, alpha: 0.004)
        list.showsHorizontalScrollIndicator = false
        list.dataSource = self
        list.delegate = self
        list.register(EmojiCell.self, forCellWithReuseIdentifier: "emoji")
        back.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        back.accessibilityLabel = String(localized: "Close search")
        back.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
        field.trailing = 34
        field.isUserInteractionEnabled = false
        field.isAccessibilityElement = true
        field.accessibilityLabel = String(localized: "Search emoji")
        nothing.text = String(localized: "No emoji found")
        nothing.font = .systemFont(ofSize: 15)
        nothing.textAlignment = .center
        nothing.isHidden = true
        for part in [list, nothing, field, back] { addSubview(part) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ query: String, history: EmojiHistory, theme: Theme, metrics: Metrics) {
        field.use(theme, metrics: metrics)
        back.tintColor = theme.letters.legend.ui.withAlphaComponent(0.55)
        nothing.textColor = theme.letters.legend.ui.withAlphaComponent(0.55)
        layOut(metrics)
        guard query != self.query else { return }
        self.query = query
        field.query = query
        self.history = history
        // The letter first: drawing what it finds takes longer.
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        perform(#selector(look), with: nil, afterDelay: 0, inModes: [.common])
    }

    @objc func look() {
        guard let query else { return }
        let search = WordLists.emoji
        let all = query.isEmpty ? history.frequent.map { search.toned($0, history: history) } : search.nearest(query, history: history)
        found = Array(all.prefix(60))
        nothing.isHidden = !found.isEmpty
        list.reloadData()
        list.setContentOffset(.zero, animated: false)
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        // Made anew for each letter, the copy of the font costs more than the drawing.
        perform(#selector(rest), with: nil, afterDelay: 2)
    }

    @objc private func rest() { pictures.rest() }

    override func willMove(toWindow window: UIWindow?) {
        super.willMove(toWindow: window)
        if window == nil { NSObject.cancelPreviousPerformRequests(withTarget: self) }
    }

    private func layOut(_ metrics: Metrics) {
        let side = metrics.sideInset + 2
        let height = min(SearchField.height, bounds.height - 6)
        let width = min(max(bounds.width * 0.36, 150), 260)
        field.frame = CGRect(x: side, y: (bounds.height - height) / 2, width: width, height: height)
        back.frame = CGRect(x: field.frame.maxX - 34, y: 0, width: 40, height: bounds.height)
        list.frame = CGRect(x: field.frame.maxX + 6, y: 0, width: bounds.width - field.frame.maxX - 6, height: bounds.height)
        nothing.frame = list.frame
        let size = CGSize(width: 44, height: bounds.height)
        if flow.itemSize != size { flow.itemSize = size }
    }

    /// Thumbs land a little high: the lower edge belongs to the keys.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.contains(point) && point.y <= bounds.height - SuggestionBar.highEdge
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { found.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "emoji", for: path)
        (cell as? EmojiCell)?.show(found[path.item], pictures.picture(of: found[path.item]))
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) { pick(found[path.item]) }
}
