import KeyboardCore
import KeyboardModel
import KeyboardWords
import UIKit

/// The emoji, in Apple's order, page after page to the side, under a field that opens the search. Holding one offers its skin tones.
final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegate, UIGestureRecognizerDelegate {
    var pick: (String, String?) -> Void = { _, _ in }
    var delete: () -> Void = {}
    var close: () -> Void = {}
    var search: () -> Void = {}

    private let pages: [(category: EmojiCategory, emoji: [String])]
    private let list: UICollectionView
    private let flow = UICollectionViewFlowLayout()
    private let field = SearchField()
    /// Leads to Apple's emoji keyboard, as the globe does.
    let stickers = UIButton(type: .system)
    private let strip = UIStackView()
    /// Behind the symbol of the page that is shown.
    private let marker = UIView()
    private var tabs: [UIButton] = []
    private let letters = UIButton(type: .system)
    private let back = UIButton(type: .system)
    private var tones: TonesView?
    private var theme = Theme.standard(dark: true, accents: false)
    private var metrics = Metrics(.folded, split: false)
    private var deleting: Timer?

    private let pictures: EmojiPictures

    init(history: EmojiHistory, scale: Double) {
        pictures = EmojiPictures(scale: scale)
        pages = WordLists.emoji.pages(history: history)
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

        field.isAccessibilityElement = true
        field.accessibilityTraits = .searchField
        field.accessibilityLabel = String(localized: "Search emoji")
        field.addAction(UIAction { [weak self] _ in self?.search() }, for: .touchUpInside)
        marker.isUserInteractionEnabled = false
        marker.layer.cornerCurve = .continuous
        addSubview(marker)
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
        stickers.setImage(Self.sticker, for: .normal)
        stickers.accessibilityLabel = String(localized: "Stickers")
        for part in [field, stickers, strip, letters, back] { addSubview(part) }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The list, the symbols of the page bar and the font, asked for once. What iOS keeps from it makes the panel open several
    /// times faster (`ViewTests.theEmojiOpenAtOnce`).
    nonisolated static func warmUp() {
        let light = UITraitCollection(userInterfaceStyle: .light)
        for name in EmojiCategory.allCases.map(symbol) + [deleteSymbol] { _ = UIImage(systemName: name, compatibleWith: light) }
        _ = WordLists.emoji.all.count
        guard let font = EmojiPictures.copyOfFont() else { return }
        _ = UIGraphicsImageRenderer(size: CGSize(width: 48, height: 48)).image { _ in
            NSAttributedString(string: "😀", attributes: [.font: font]).draw(at: .zero)
        }
    }

    private nonisolated static let deleteSymbol = "delete.left"

    /// A smile on a square with one corner coming off. Apple has no symbol for it.
    private static let sticker = UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { _ in
        let (low, high, round, fold) = (2.0, 20.0, 5.0, 7.0)
        let edge = UIBezierPath()
        edge.move(to: CGPoint(x: high, y: high - fold))
        edge.addLine(to: CGPoint(x: high, y: low + round))
        edge.addArc(withCenter: CGPoint(x: high - round, y: low + round), radius: round, startAngle: 0, endAngle: -.pi / 2, clockwise: false)
        edge.addArc(withCenter: CGPoint(x: low + round, y: low + round), radius: round, startAngle: -.pi / 2, endAngle: .pi, clockwise: false)
        edge.addArc(withCenter: CGPoint(x: low + round, y: high - round), radius: round, startAngle: .pi, endAngle: .pi / 2, clockwise: false)
        edge.addLine(to: CGPoint(x: high - fold, y: high))
        edge.close()
        edge.move(to: CGPoint(x: high, y: high - fold))
        edge.addLine(to: CGPoint(x: high - fold + 2, y: high - fold))
        edge.addQuadCurve(to: CGPoint(x: high - fold, y: high - fold + 2), controlPoint: CGPoint(x: high - fold, y: high - fold))
        edge.addLine(to: CGPoint(x: high - fold, y: high))
        edge.move(to: CGPoint(x: 6.8, y: 11.4))
        edge.addQuadCurve(to: CGPoint(x: 12.6, y: 11), controlPoint: CGPoint(x: 9.8, y: 14.6))
        edge.lineWidth = 1.6
        edge.lineCapStyle = .round
        edge.lineJoinStyle = .round
        edge.stroke()
        for x in [7.6, 13.4] { UIBezierPath(ovalIn: CGRect(x: x - 1.1, y: 6.6, width: 2.2, height: 2.2)).fill() }
    }.withRenderingMode(.alwaysTemplate)

    func use(_ theme: Theme, metrics: Metrics) {
        guard theme != self.theme || metrics != self.metrics || letters.titleLabel?.font == nil || list.frame.isEmpty else {
            return
        }
        (self.theme, self.metrics) = (theme, metrics)
        letters.titleLabel?.font = Print.font(metrics.labelSize)
        for button in [letters, back, stickers] {
            button.tintColor = theme.sides.legend.ui
            button.backgroundColor = SearchField.ground(theme)
            button.layer.cornerRadius = metrics.cornerRadius
        }
        field.use(theme, metrics: metrics)
        marker.backgroundColor = SearchField.ground(theme)
        marker.layer.cornerRadius = metrics.cornerRadius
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
        let sticker = stickers.isHidden ? 0 : 58.0
        stickers.frame = CGRect(x: bounds.width - side - sticker, y: 6, width: sticker, height: SearchField.height)
        field.frame = CGRect(
            x: side, y: 6, width: bounds.width - 2 * side - (stickers.isHidden ? 0 : sticker + 6), height: SearchField.height)
        let top = field.frame.maxY + 6
        list.frame = CGRect(x: 0, y: top, width: bounds.width, height: y - 6 - top)
        // As many as fit, spread from edge to edge.
        let width = bounds.width - 2 * side
        let rows = max((list.frame.height / Self.pitch).rounded(.down), 1)
        let columns = max((width / Self.pitch).rounded(.down), 1)
        let size = CGSize(width: width / columns, height: (list.frame.height / rows).rounded(.down))
        if flow.itemSize != size {
            flow.itemSize = size
            flow.sectionInset = UIEdgeInsets(top: 0, left: side, bottom: 0, right: side)
        }
        strip.layoutIfNeeded()
        mark(page: currentPage)
    }

    /// From one emoji to the next, at least.
    private static let pitch = 41.0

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
        list.setContentOffset(CGPoint(x: min(start.frame.minX - flow.sectionInset.left, furthest), y: 0), animated: false)
        mark(page: page)
    }

    private func mark(page: Int) {
        for (place, tab) in tabs.enumerated() {
            tab.tintColor = theme.sides.legend.ui.withAlphaComponent(place == page ? 1 : 0.5)
        }
        guard tabs.indices.contains(page) else { return }
        let tab = tabs[page].frame
        let width = min(tab.width, 44)
        marker.frame = CGRect(x: strip.frame.minX + tab.midX - width / 2, y: strip.frame.minY, width: width, height: strip.frame.height)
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

    static var everyEmoji: [String] { WordLists.emoji.all + WordLists.emoji.tones.values.joined() }

    func hasTones(_ emoji: String) -> Bool { WordLists.emoji.base(of: emoji).map { WordLists.emoji.tones[$0] != nil } ?? false }

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            let at = gesture.location(in: list)
            guard let path = list.indexPathForItem(at: at), let cell = list.cellForItem(at: path) else { return }
            let emoji = pages[path.section].emoji[path.item]
            guard let base = WordLists.emoji.base(of: emoji), let toned = WordLists.emoji.tones[base] else { return }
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

final class EmojiCell: UICollectionViewCell {
    private let picture = CALayer()
    private let ground = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        picture.actions = ["contents": NSNull(), "position": NSNull(), "bounds": NSNull()]
        ground.cornerRadius = 9
        ground.cornerCurve = .continuous
        ground.backgroundColor = UIColor(white: 0.5, alpha: 0.3).cgColor
        ground.actions = ["bounds": NSNull(), "position": NSNull()]
        ground.opacity = 0
        contentView.layer.addSublayer(ground)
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
        ground.frame = bounds.insetBy(dx: 1, dy: 1)
    }

    /// Seen at once, and gone softly.
    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            CATransaction.begin()
            CATransaction.setAnimationDuration(isHighlighted ? 0 : 0.25)
            ground.opacity = isHighlighted ? 1 : 0
            CATransaction.commit()
        }
    }
}

private final class TonesView: UIView {
    let options: [String]
    private(set) var selected = 0
    private let marker = UIView()
    private static let cell = CGSize(width: 46, height: 48)

    init(_ options: [String], theme: Theme, pictures: EmojiPictures) {
        self.options = options
        super.init(frame: CGRect(x: 0, y: 0, width: Self.cell.width * Double(options.count) + 8, height: Self.cell.height + 8))
        backgroundColor = theme.letters.cap.mixed(with: .white, 0.1).ui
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
