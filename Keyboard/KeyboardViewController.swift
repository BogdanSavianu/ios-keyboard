import KeyboardCore
import KeyboardModel
import KeyboardViews
import UIKit

/// Joins the keyboard to the app it is in. Everything it does is in `Board` and `KeyboardView`.
///
/// There is no networking code in this extension. Nothing typed is logged, and only the emoji picked last are kept.
final class KeyboardViewController: UIInputViewController {
    private lazy var document = ProxyDocument { [unowned self] in textDocumentProxy }
    private lazy var keyboard = KeyboardView(document: document, settings: Shared.settings.read() ?? Settings())
    private var memory = Own.memory.read() ?? Own.Memory()
    /// Between appearing and disappearing. The field must not be read outside of it.
    private var isShown = false
    #if DEBUG || MEASURE
        private let speed = Speed()
        private var isDrawn = false
    #endif

    override func loadView() {
        let view = ClickingView(frame: .zero, inputViewStyle: .keyboard)
        view.allowsSelfSizing = true
        inputView = view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        keyboard.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keyboard)
        NSLayoutConstraint.activate([
            keyboard.topAnchor.constraint(equalTo: view.topAnchor),
            keyboard.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboard.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboard.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        keyboard.setGlobe(self, #selector(handleInputModeList(from:with:)))
        keyboard.board.emojiHistory = memory.emoji
        keyboard.clicks = { [unowned self] in
            if keyboard.board.settings.sound { UIDevice.current.playInputClick() }
        }
        #if DEBUG || MEASURE
            keyboard.measured = { [weak self, speed] in if speed.note($0), let self { speed.say(keyboard.lightReport) } }
            keyboard.openedEmoji = { [speed] in speed.say("emoji opened in", $0) }
        #endif
        SettingsWatch.start { [weak self] in self?.readSettings() }
    }

    /// iOS keeps the input view of every keyboard it has shown, with all that is in it (3 MB each time, on iOS 27.3). So nothing is
    /// left in it.
    isolated deinit {
        viewIfLoaded?.subviews.forEach { $0.removeFromSuperview() }
        #if DEBUG || MEASURE
            speed.say("SPEED left")
        #endif
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isShown = true
        readSettings()
        keyboard.come()
        sync()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        if isShown { keyboard.showsGlobe = needsInputModeSwitchKey }
    }

    #if DEBUG || MEASURE
        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            guard isShown, !isDrawn else { return }
            isDrawn = true
            let start = CACurrentMediaTime()
            keyboard.layoutIfNeeded()
            speed.say("ready, drawn in", CACurrentMediaTime() - start)
        }
    #endif

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        guard isShown else { return }
        keyboard.leave()
        isShown = false
        guard memory.emoji != keyboard.board.emojiHistory else { return }
        memory.emoji = keyboard.board.emojiHistory
        Own.memory.write(memory)
    }

    override func textDidChange(_ textInput: (any UITextInput)?) { sync() }
    override func selectionDidChange(_ textInput: (any UITextInput)?) { sync() }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        keyboard.trimMemory()
    }

    private func sync() {
        guard isShown else { return }
        let field = FieldTraits(textDocumentProxy)
        keyboard.hostIsDark = textDocumentProxy.keyboardAppearance == .dark
        keyboard.pad = field.pad
        keyboard.board.sync(field.traits)
    }

    private func readSettings() {
        guard isShown, let settings = Shared.settings.read() else { return }
        keyboard.board.settings = settings
        guard memory.obey(settings) else { return }
        keyboard.board.emojiHistory = memory.emoji
        Own.memory.write(memory)
    }
}

/// Lets iOS play its key click, which follows the phone's own sound setting.
private final class ClickingView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}
