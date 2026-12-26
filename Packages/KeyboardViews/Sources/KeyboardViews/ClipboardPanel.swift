import KeyboardCore
import KeyboardModel
import UIKit

/// What there is to show about the clipboard, and why there may be nothing.
public enum Clips: Equatable, Sendable {
    case isOff
    /// iOS lets a keyboard see the clipboard only with Full Access.
    case needsAccess
    /// iOS asked before pasting, and the answer was no.
    case refused
    case items([ClipboardHistory.Item])
}

/// What was copied, where the letters were. A tap writes it, the pin keeps it, a swipe to the left deletes it.
final class ClipboardPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    var pick: (String) -> Void = { _ in }
    var pin: (ClipboardHistory.Item) -> Void = { _ in }
    var delete: (ClipboardHistory.Item) -> Void = { _ in }

    /// Half the room between two of them.
    static let apart = 3.0

    private(set) var items: [ClipboardHistory.Item] = []
    private let nothing = UILabel()
    private var list: UICollectionView!
    private var theme: Theme?
    private var corner = 8.0
    private var size = 16.0

    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor(white: 0.5, alpha: 0.004)
        var look = UICollectionLayoutListConfiguration(appearance: .plain)
        look.showsSeparators = false
        look.backgroundColor = UIColor(white: 0.5, alpha: 0.004)
        look.trailingSwipeActionsConfigurationProvider = { [weak self] path in
            guard let self, items.indices.contains(path.item) else { return nil }
            let item = items[path.item]
            let delete = UIContextualAction(style: .destructive, title: String(localized: "Delete")) { [weak self] _, _, done in
                self?.delete(item)
                done(true)
            }
            return UISwipeActionsConfiguration(actions: [delete])
        }
        list = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewCompositionalLayout.list(using: look))
        list.backgroundColor = UIColor(white: 0.5, alpha: 0.004)
        list.register(ClipCell.self, forCellWithReuseIdentifier: "clip")
        list.dataSource = self
        list.delegate = self
        nothing.numberOfLines = 0
        nothing.textAlignment = .center
        for part in [list!, nothing] { addSubview(part) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ clips: Clips, theme: Theme, metrics: Metrics) {
        let look = (theme, metrics.cornerRadius, metrics.labelSize)
        let isNew = self.theme != theme || corner != look.1 || size != look.2
        (self.theme, corner, size) = (theme, look.1, look.2)
        list.frame = bounds
        nothing.frame = bounds.insetBy(dx: 24, dy: 0)
        nothing.font = .systemFont(ofSize: 16)
        nothing.textColor = Theme.ink(on: theme.plate, usual: theme.letters.legend).ui.withAlphaComponent(0.7)
        var found: [ClipboardHistory.Item] = []
        switch clips {
        case .isOff: nothing.text = String(localized: "Clipboard history is off. You can switch it on in the Firefly app.")
        case .needsAccess: nothing.text = String(localized: "Clipboard history needs Full Access.")
        case .refused: nothing.text = String(localized: "Allow “Paste from Other Apps” for Firefly in Settings.")
        case .items(let items):
            found = items
            nothing.text = String(localized: "What you copy shows up here.")
        }
        nothing.isHidden = !found.isEmpty
        list.isHidden = found.isEmpty
        guard isNew || found != items else { return }
        items = found
        list.reloadData()
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { items.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "clip", for: path)
        guard let cell = cell as? ClipCell, let theme else { return cell }
        let item = items[path.item]
        cell.show(item, colors: theme.letters, corner: corner, size: size)
        cell.pin = { [weak self] in self?.pin(item) }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
        collectionView.deselectItem(at: path, animated: false)
        items[path.item].content.preview.map(pick)
    }
}

/// One text that was copied: its beginning, when, and its pin.
private final class ClipCell: UICollectionViewListCell {
    var pin: () -> Void = {}
    private let words = UILabel()
    private let time = UILabel()
    private let button = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        words.lineBreakMode = .byTruncatingTail
        time.font = .systemFont(ofSize: 13)
        time.textAlignment = .right
        button.addAction(UIAction { [weak self] _ in self?.pin() }, for: .touchUpInside)
        for part in [words, time, button] { contentView.addSubview(part) }
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ item: ClipboardHistory.Item, colors: KeyColors, corner: Double, size: Double) {
        let text = item.content.preview ?? ""
        // One line, whatever was copied.
        words.text = text.prefix(200).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        words.font = .systemFont(ofSize: size)
        words.textColor = colors.legend.ui
        time.text = Self.age(Date.now.timeIntervalSince1970 - item.found)
        time.textColor = colors.legend.ui.withAlphaComponent(0.55)
        button.setImage(
            UIImage(systemName: item.pinned ? "pin.fill" : "pin", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15)), for: .normal)
        button.tintColor = colors.legend.ui.withAlphaComponent(item.pinned ? 1 : 0.4)
        var ground = UIBackgroundConfiguration.clear()
        ground.backgroundColor = colors.cap.ui
        ground.cornerRadius = corner
        ground.backgroundInsets = NSDirectionalEdgeInsets(top: ClipboardPanel.apart, leading: 0, bottom: ClipboardPanel.apart, trailing: 0)
        backgroundConfiguration = ground
        accessibilityLabel = words.text
        accessibilityValue = [time.text, item.pinned ? String(localized: "Pinned") : nil].compactMap(\.self).joined(separator: ", ")
        accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: item.pinned ? String(localized: "Unpin") : String(localized: "Pin")) { [weak self] _ in
                self?.pin()
                return true
            }
        ]
    }

    static func age(_ seconds: Double) -> String {
        switch seconds {
        case ..<60: String(localized: "now")
        case ..<3600: String(localized: "\(Int(seconds / 60)) min")
        case ..<86400: String(localized: "\(Int(seconds / 3600)) h")
        default: String(localized: "\(Int(seconds / 86400)) d")
        }
    }

    override func preferredLayoutAttributesFitting(_ attributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
        attributes.size.height = 50
        return attributes
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // The list lets its cells end before their edge.
        let room = bounds
        button.frame = CGRect(x: room.maxX - 48, y: 0, width: 48, height: room.height)
        let wide = time.intrinsicContentSize.width
        time.frame = CGRect(x: button.frame.minX - wide - 2, y: 0, width: wide, height: room.height)
        words.frame = CGRect(x: 14, y: 0, width: max(time.frame.minX - 24, 0), height: room.height)
    }
}
