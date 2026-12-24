import KeyboardCore
import KeyboardEnglish
import KeyboardModel
import UIKit

/// The emoji, in Apple's order, page after page to the side. Holding one offers its skin tones.
final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegate, UIGestureRecognizerDelegate {
    var pick: (String, String?) -> Void = { _, _ in }
    var delete: () -> Void = {}
    var close: () -> Void = {}

    private let pages: [(category: EmojiCategory, emoji: [String])]
    private let list: UICollectionView
    private let flow = UICollectionViewFlowLayout()
    private let strip = UIStackView()
    private var tabs: [UIButton] = []
    private let letters = UIButton(type: .system)
    private let back = UIButton(type: .system)
    private var tones: TonesView?
    private var theme = Theme.standard(dark: true, colorful: true)
    private var metrics = Metrics(.folded, split: false)
    private var deleting: Timer?

    private let pictures: EmojiPictures

    init(history: EmojiHistory, scale: Double) {
        pictures = EmojiPictures(scale: scale)
        pages = EmojiSearch.english.pages(history: history)
        flow.scrollDirection = .horizontal
        flow.minimumLineSpacing = 0
        flow.minimumInteritemSpacing = 0
        list = UICollectionView(frame: .zero, collectionViewLayout: flow)
        super.init(frame: .zero)
        list.backgroundColor = UIColor(white: 0, alpha: 0.001)
        list.showsHorizontalScrollIndicator = false
        list.dataSource = self
        list.delegate = self
        list.register(EmojiCell.self, forCellWithReuseIdentifier: "emoji")
        addSubview(list)
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held))
        hold.minimumPressDuration = 0.4
        hold.delegate = self
        list.addGestureRecognizer(hold)

        strip.distribution = .fillEqually
        for (place, page) in pages.enumerated() {
            let tab = UIButton(type: .system)
            let light = UITraitCollection(userInterfaceStyle: .light)
            tab.setImage(UIImage(systemName: Self.symbol(page.category), compatibleWith: light), for: .normal)
            tab.accessibilityLabel = page.category.title
            tab.addAction(UIAction { [weak self] _ in self?.show(page: place) }, for: .touchDown)
            tabs.append(tab)
            strip.addArrangedSubview(tab)
        }
        letters.setTitle("ABC", for: .normal)
        letters.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
        back.setImage(UIImage(systemName: Self.deleteSymbol), for: .normal)
        back.accessibilityLabel = String(localized: "Delete")
        back.addTarget(self, action: #selector(deleteDown), for: .touchDown)
        back.addTarget(self, action: #selector(deleteUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        for part in [strip, letters, back] { addSubview(part) }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The list, the symbols of the page bar and the font, asked for once. What iOS keeps from it makes the panel open several
    /// times faster (`ViewTests.theEmojiOpenAtOnce`).
    nonisolated static func warmUp() {
        let light = UITraitCollection(userInterfaceStyle: .light)
        for name in EmojiCategory.allCases.map(symbol) + [deleteSymbol] { _ = UIImage(systemName: name, compatibleWith: light) }
        _ = EmojiSearch.english.all.count
        guard let font = EmojiPictures.copyOfFont() else { return }
        _ = UIGraphicsImageRenderer(size: CGSize(width: 48, height: 48)).image { _ in
            NSAttributedString(string: "😀", attributes: [.font: font]).draw(at: .zero)
        }
    }

    private nonisolated static let deleteSymbol = "delete.left"

    func use(_ theme: Theme, metrics: Metrics) {
        guard theme != self.theme || metrics != self.metrics || letters.titleLabel?.font == nil || list.frame.isEmpty else {
            return
        }
        (self.theme, self.metrics) = (theme, metrics)
        backgroundColor = theme.board.ui
        letters.titleLabel?.font = Caps.font(metrics.labelSize)
        for button in [letters, back] {
            button.tintColor = theme.sides.legend.ui
            button.backgroundColor = theme.sides.cap.ui
            button.layer.cornerRadius = metrics.cornerRadius
        }
        mark(page: currentPage)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bottom = min(metrics.keyHeight, 42.0)
        let side = metrics.sideInset + 2
        let y = bounds.height - bottom - metrics.bottomInset
        letters.frame = CGRect(x: side, y: y, width: 58, height: bottom)
        back.frame = CGRect(x: bounds.width - side - 58, y: y, width: 58, height: bottom)
        strip.frame = CGRect(x: letters.frame.maxX + 6, y: y, width: back.frame.minX - letters.frame.maxX - 12, height: bottom)
        list.frame = CGRect(x: 0, y: 4, width: bounds.width, height: y - 10)
        let rows = max((list.frame.height / 46).rounded(.down), 1)
        let size = CGSize(width: 48, height: (list.frame.height / rows).rounded(.down))
        if flow.itemSize != size {
            flow.itemSize = size
            flow.sectionInset = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: 16)
        }
    }

    // MARK: Pages

    func numberOfSections(in collectionView: UICollectionView) -> Int { pages.count }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        pages[section].emoji.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "emoji", for: path)
        let emoji = pages[path.section].emoji[path.item]
        (cell as? EmojiCell)?.show(emoji, pictures.picture(of: emoji))
        restLater()
        return cell
    }

    private func restLater() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(rest), object: nil)
        perform(#selector(rest), with: nil, afterDelay: 0.3)
    }

    @objc private func rest() { pictures.rest() }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
        let emoji = pages[path.section].emoji[path.item]
        pick(emoji, nil)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { mark(page: currentPage) }

    private var currentPage: Int {
        list.indexPathForItem(at: CGPoint(x: list.contentOffset.x + 60, y: 20))?.section ?? 0
    }

    private func show(page: Int) {
        guard let start = list.layoutAttributesForItem(at: IndexPath(item: 0, section: page)) else { return }
        let furthest = max(list.contentSize.width - list.bounds.width, 0)
        list.setContentOffset(CGPoint(x: min(start.frame.minX - 8, furthest), y: 0), animated: false)
        mark(page: page)
    }

    private func mark(page: Int) {
        for (place, tab) in tabs.enumerated() {
            tab.tintColor = theme.sides.legend.ui.withAlphaComponent(place == page ? 1 : 0.5)
        }
    }

    private nonisolated static func symbol(_ category: EmojiCategory) -> String {
        switch category {
        case .recents: "clock"
        case .people: "face.smiling"
        case .nature: "leaf"
        case .food: "fork.knife"
        case .activity: "soccerball"
        case .travel: "car"
        case .objects: "lightbulb"
        case .symbols: "heart"
        case .flags: "flag"
        }
    }

    // MARK: Delete

    @objc private func deleteDown() {
        delete()
        deleting = Timer.scheduledTimer(timeInterval: 0.42, target: self, selector: #selector(startRepeating), userInfo: nil, repeats: false)
    }

    @objc private func startRepeating() {
        delete()
        deleting = Timer.scheduledTimer(timeInterval: 0.085, target: self, selector: #selector(repeatDelete), userInfo: nil, repeats: true)
    }

    @objc private func repeatDelete() { delete() }

    @objc private func deleteUp() {
        deleting?.invalidate()
        deleting = nil
    }

    override func willMove(toWindow window: UIWindow?) {
        super.willMove(toWindow: window)
        guard window == nil else { return }
        deleteUp()
        NSObject.cancelPreviousPerformRequests(withTarget: self)
    }

    // MARK: Skin tones

    /// An emoji without tones stays a plain tap, however long it is held.
    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard gesture is UILongPressGestureRecognizer, gesture.view === list else { return super.gestureRecognizerShouldBegin(gesture) }
        guard let path = list.indexPathForItem(at: gesture.location(in: list)) else { return false }
        return hasTones(pages[path.section].emoji[path.item])
    }

    static var everyEmoji: [String] { EmojiSearch.english.all + EmojiSearch.english.tones.values.joined() }

    func hasTones(_ emoji: String) -> Bool { EmojiSearch.english.base(of: emoji).map { EmojiSearch.english.tones[$0] != nil } ?? false }

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            let at = gesture.location(in: list)
            guard let path = list.indexPathForItem(at: at), let cell = list.cellForItem(at: path) else { return }
            let emoji = pages[path.section].emoji[path.item]
            guard let base = EmojiSearch.english.base(of: emoji), let toned = EmojiSearch.english.tones[base] else { return }
            let view = TonesView([base] + toned, theme: theme, pictures: pictures)
            let over = cell.convert(cell.bounds, to: self)
            view.place(over: over, in: bounds)
            addSubview(view)
            tones = view
            list.isScrollEnabled = false
        case .changed: tones?.move(to: gesture.location(in: tones))
        case .ended:
            if let tones, let base = tones.options.first { pick(tones.options[tones.selected], base) }
            closeTones()
        default: closeTones()
        }
    }

    private func closeTones() {
        tones?.removeFromSuperview()
        tones = nil
        list.isScrollEnabled = true
    }
}

private final class EmojiCell: UICollectionViewCell {
    private let picture = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        picture.actions = ["contents": NSNull(), "position": NSNull(), "bounds": NSNull()]
        contentView.layer.addSublayer(picture)
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ emoji: String, _ image: CGImage?) {
        picture.contents = image
        accessibilityLabel = emoji
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        picture.bounds.size = CGSize(width: EmojiPictures.side, height: EmojiPictures.side)
        picture.position = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    override var isHighlighted: Bool { didSet { contentView.alpha = isHighlighted ? 0.5 : 1 } }
}

private final class TonesView: UIView {
    let options: [String]
    private(set) var selected = 0
    private let marker = UIView()
    private static let cell = CGSize(width: 46, height: 48)

    init(_ options: [String], theme: Theme, pictures: EmojiPictures) {
        self.options = options
        super.init(frame: CGRect(x: 0, y: 0, width: Self.cell.width * Double(options.count) + 8, height: Self.cell.height + 8))
        backgroundColor = theme.sides.cap.ui
        layer.cornerRadius = 13
        layer.cornerCurve = .continuous
        marker.backgroundColor = (theme.keys["space"]?.cap ?? theme.letters.legend).ui
        marker.layer.cornerRadius = 10
        marker.layer.cornerCurve = .continuous
        addSubview(marker)
        for (place, option) in options.enumerated() {
            let picture = CALayer()
            picture.contents = pictures.picture(of: option)
            let cell = frame(of: place)
            picture.frame = CGRect(
                x: cell.midX - EmojiPictures.side / 2, y: cell.midY - EmojiPictures.side / 2, width: EmojiPictures.side,
                height: EmojiPictures.side)
            layer.addSublayer(picture)
        }
        marker.frame = frame(of: 0)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func frame(of place: Int) -> CGRect {
        CGRect(origin: CGPoint(x: 4 + Double(place) * Self.cell.width, y: 4), size: Self.cell)
    }

    func place(over cell: CGRect, in room: CGRect) {
        let x = min(max(cell.midX - Self.cell.width / 2 - 4, 4), room.width - bounds.width - 4)
        frame.origin = CGPoint(x: x, y: max(cell.minY - bounds.height, 2))
    }

    func move(to point: CGPoint?) {
        guard let point else { return }
        selected = min(max(Int((point.x - 4) / Self.cell.width), 0), options.count - 1)
        marker.frame = frame(of: selected)
    }
}
