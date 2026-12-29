import KeyboardCore
import KeyboardModel
import KeyboardViews
import UIKit

/// Joins the keyboard to the app it is in. Everything it does is in `Board` and `KeyboardView`.
///
/// What is said is written by a model on the phone, or by a service somebody chose (`ElevenLabs`, the only code here that goes online), and never
/// kept. It keeps the emoji picked last, the words it learns and where taps land, and the correction log and the clipboard's history when those are on.
final class KeyboardViewController: UIInputViewController {
    private lazy var document = ProxyDocument { [weak self] in self?.textDocumentProxy }
    private lazy var keyboard = KeyboardView(document: document, settings: (Shared.settings.read() ?? Settings()).inForce(), waits: true)
    private var memory = Own.memory.read() ?? Own.Memory()
    /// Between appearing and disappearing. The field must not be read outside of it.
    private var isShown = false
    /// This opening is in keyboard health.
    private var isCounted = false
    /// How often it appeared.
    private var visits = 0
    private let learning = Learning.shared
    private let health = HealthKeeper.shared
    private let clipboard = ClipboardKeeper()
    /// How much was typed when it was last saved.
    private var saved = TypingTally()
    /// Whether the last field we were told of was private.
    private var wasPrivate = false
    private var saving: Timer?
    private var hasSplits = false
    /// One for the whole process, as `Learning` is.
    private static let haptics = KeyHaptics(report: HealthKeeper.haptics)
    /// A keyboard was here before in this process.
    private static var hasBegun = false
    #if DEBUG || MEASURE
        private let speed = Speed()
        private var isDrawn = false
    #endif

    private let dictator = Dictator()

    override func loadView() {
        let view = ClickingView(frame: .zero, inputViewStyle: .keyboard)
        view.allowsSelfSizing = true
        inputView = view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        if !Self.hasBegun { health.note(.begun) }
        health.starting()
        Self.hasBegun = true
        keyboard.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keyboard)
        NSLayoutConstraint.activate([
            keyboard.topAnchor.constraint(equalTo: view.topAnchor),
            keyboard.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboard.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboard.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        dictator.field = { [weak self] in self?.fieldID }
        dictator.hasAccess = { [weak self] in self?.hasFullAccess ?? false }
        dictator.write = { [weak self] in if let self, isShown { keyboard.board.write(said: $0, heard: $1) } }
        dictator.service = { [weak self] in self?.keyboard.board.settings.speechService ?? .phone }
        dictator.cleansUp = { [weak self] in self?.keyboard.board.settings.cleansSpeech ?? false }
        dictator.expected = { [weak self] in self?.learning.expected ?? ([], nil) }
        dictator.join(keyboard, in: view)
        keyboard.setGlobe(self, #selector(handleInputModeList(from:with:)))
        keyboard.movesVolume = true
        keyboard.board.emojiHistory = memory.emoji
        keyboard.clicks = { [weak self] in
            if self?.keyboard.board.settings.sound == true { UIDevice.current.playInputClick() }
        }
        keyboard.board.asks = { [weak self] in self?.answer($0) }
        keyboard.board.missedDelete = { [health] in health.missed($0) }
        keyboard.unannounced = { [weak self] in
            guard let self, !isShown else { return }
            health.unannounced()
            appear()
            opened()
            // The globe key too.
            view.setNeedsLayout()
            view.layoutIfNeeded()
        }
        keyboard.refused = { [weak self] in self?.learning.save(last: true) }
        clipboard.changed = { [weak self] in self?.keyboard.clips = $0 }
        keyboard.pinClip = { [weak self] in self?.clipboard.setPinned(!$0.pinned, $0) }
        keyboard.deleteClip = { [weak self] in self?.clipboard.remove($0) }
        #if DEBUG || MEASURE
            keyboard.measured = { [weak self, speed] in if speed.note($0), let self { speed.say(keyboard.lightReport) } }
            keyboard.openedEmoji = { [speed] in speed.say("emoji opened in", $0) }
        #endif
        learning.choose(keyboard.board.settings)
        takeWords()
        // iOS answers on a thread of its own: without `@Sendable` that ends the keyboard, and Apple's takes its place.
        requestSupplementaryLexicon { @Sendable [weak self] lexicon in
            let entries = lexicon.entries.map { Shortcut(typed: $0.userInput, text: $0.documentText) }
            Task { @MainActor in
                // "Ana" for "ana" is a name. All others are text replacements from the Settings of iOS.
                let isName = { (entry: Shortcut) in entry.typed.lowercased() == entry.text.lowercased() }
                Learning.shared.use(entries.filter(isName).map(\.text))
                self?.keyboard.board.systemShortcuts = entries.filter { !isName($0) }
            }
        }
        for (name, action) in [
            (Notification.Name.NSExtensionHostDidEnterBackground, #selector(hostLeft(_:))),
            (.NSExtensionHostWillEnterForeground, #selector(hostCame(_:))),
        ] { NotificationCenter.default.addObserver(self, selector: action, name: name, object: nil) }
        health.ready()
    }

    /// One process holds the keyboards of several apps, and each may hear about all of them. The simulator sends nothing (iOS 27.3).
    private func isOurs(_ note: Notification) -> Bool {
        guard let context = note.object as? NSExtensionContext else { return true }
        return context === extensionContext
    }

    /// The app went away with the keyboard still open: iOS may end us now, and nothing is wrong with that.
    @objc private func hostLeft(_ note: Notification) {
        guard isShown, isOurs(note) else { return }
        dictator.leave()
        keyboard.isAway = true
        clipboard.end()
        save(last: true)
        health.left()
    }

    @objc private func hostCame(_ note: Notification) {
        guard isShown, isOurs(note) else { return }
        keyboard.come()
        dictator.come()
        // Another app's keyboard may have been there meanwhile, and this one gave its pictures back.
        keyboard.layoutIfNeeded()
        startHaptics()
        watchClipboard()
        health.opened(again: true, showsGlobe: keyboard.showsGlobe)
    }

    /// iOS keeps the input view of every keyboard it has shown, with all that is in it (3 MB each time, on iOS 27.3). So nothing is
    /// left in it.
    isolated deinit {
        dictator.leave()
        viewIfLoaded?.subviews.forEach { $0.removeFromSuperview() }
        #if DEBUG || MEASURE
            speed.say("SPEED left")
        #endif
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        appear()
    }

    /// iOS says that it comes, or somebody uses one that iOS said nothing about.
    private func appear() {
        health.appearing()
        isShown = true
        visits += 1
        // One process holds the keyboards of several apps, and only one can listen: the one that is shown.
        SettingsWatch.start { [weak self] in self?.readSettings() }
        Announcement.isAnybodyThere.listen { [weak self] in self?.answerTheApp() }
        readSettings()
        keyboard.chooseLook()
        keyboard.come()
        dictator.come()
        startHaptics()
        wasPrivate = false
        sync()
        watchClipboard()
        if keyboard.board.engine.corrector != nil { takeWords() }
        // iOS can end a keyboard at any time without a word: not much may be lost.
        saving?.invalidate()
        saving = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.save(last: false) }
        }
        saving?.tolerance = 5
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        opened()
    }

    private func opened() {
        health.note(.shown)
        health.opened(again: isCounted, showsGlobe: keyboard.showsGlobe)
        isCounted = true
    }

    /// Which field this is. Apple promises one, but there is none once the field has gone, and asking Swift for it then ends the keyboard.
    private var fieldID: UUID? {
        textDocumentProxy.perform(#selector(getter: UITextDocumentProxy.documentIdentifier))?.takeUnretainedValue() as? UUID
    }

    /// Every app could ask, so the answer is only for the field that is there for it.
    private func answerTheApp() {
        if isShown, !keyboard.isAway, textDocumentProxy.textContentType == .practice { Announcement.here.post() }
    }

    /// What a key asks for that only the phone can do.
    private func answer(_ tool: KeyTool) {
        switch tool {
        case .close: dismissKeyboard()
        // Without Full Access there is no clipboard, and nothing happens.
        case .paste:
            // The clipboard's panel says that it needs Full Access.
            guard hasFullAccess else { return keyboard.board.open(.clipboard) }
            // iOS may ask first. If anything was typed meanwhile, or in another field, it would land in the wrong place.
            let (before, field, visit) = (keyboard.board.engine.text.before, fieldID, visits)
            PhoneClipboard.read { [weak self] in
                guard case .text(let text, _) = $0, let self, isShown, visits == visit, fieldID == field,
                    keyboard.board.engine.text.before == before
                else { return }
                keyboard.board.write(text)
            }
        case .clipboard: clipboard.open()
        case .dictation: dictator.begin()
        default: break
        }
    }

    private func watchClipboard() {
        clipboard.begin(keyboard.board.settings.clipboard, hasAccess: hasFullAccess) { [weak self] in
            guard let self, isShown else { return true }
            return keyboard.board.engine.traits.isPrivate
        }
    }

    /// In a keyboard iOS plays haptics only with Full Access.
    private func startHaptics() {
        guard hasFullAccess, keyboard.board.settings.feel != .off else { return keyboard.haptics = nil }
        Self.haptics.start(keyboard.board.settings, for: keyboard)
        keyboard.haptics = Self.haptics
    }

    /// What was learned since the last time, and the log.
    private func save(last: Bool) {
        let tally = keyboard.board.engine.tally
        guard tally != saved else { return }
        saved = tally
        learning.save(last: last)
        let (outcomes, typed, keys) = keyboard.board.takeLog()
        health.typed(typed, last: last)
        guard keyboard.board.settings.keepsLog else { return }
        Kept.later(last: last) { [clears = keyboard.board.settings.logClears] in
            var log = Kept.log.copy(after: clears) ?? .init(clears: clears, CorrectionLog())
            log.value.add(outcomes, tally: typed, keys: keys)
            Kept.log.write(log)
        }
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        guard isShown else { return }
        keyboard.showsGlobe = needsInputModeSwitchKey
        let modes = UITextInputMode.activeInputModes
        let emoji = modes.firstIndex { $0.primaryLanguage == "emoji" }
        keyboard.offersStickers = emoji != nil
        keyboard.stickersAreNext = emoji != nil && textInputMode.flatMap(modes.firstIndex).map { ($0 + 1) % modes.count } == emoji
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
        dictator.leave()
        guard isShown else { return }
        if keyboard.board.engine.tally != saved { health.note(.typed) }
        let light = keyboard.takeLightCount()
        health.drew(
            light.pictures, late: light.late, quick: light.quick, quickTime: light.quickTime, passed: light.passed)
        keyboard.leave()
        clipboard.end()
        (isShown, isCounted) = (false, false)
        saving?.invalidate()
        saving = nil
        save(last: true)
        health.left()
        let before = memory
        memory.emoji = keyboard.board.emojiHistory
        memory.keep(keyboard.board.splits, under: keyboard.board.settings)
        if memory != before { Own.memory.write(memory) }
    }

    override func textDidChange(_ textInput: (any UITextInput)?) { sync() }
    override func selectionDidChange(_ textInput: (any UITextInput)?) { sync() }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        // Before anything is let go.
        health.warned()
        dictator.warned()
        keyboard.trimMemory()
    }

    private func sync() {
        guard isShown else { return }
        let field = FieldTraits(textDocumentProxy, afterPrivate: wasPrivate)
        wasPrivate = field.traits.isPrivate
        keyboard.hostIsDark = textDocumentProxy.keyboardAppearance == .dark
        keyboard.pad = field.pad
        keyboard.board.sync(field.traits)
        clipboard.fieldChanged()
        dictator.fieldChanged(isPrivate: field.traits.isPrivate)
    }

    private func takeWords() {
        learning.ready { [weak self] in
            guard let self, let corrector = learning.corrector, keyboard.board.engine.corrector !== corrector else { return }
            keyboard.board.lacksWords = learning.lacksWords
            keyboard.board.use(corrector)
            health.note(.words)
        }
    }

    private func readSettings() {
        guard isShown, let settings = Shared.settings.read()?.inForce() else { return }
        let before = keyboard.board.settings
        let feel = (before.feel, before.feelStrength)
        keyboard.board.settings = settings
        if before.isCircus != settings.isCircus, saving != nil { keyboard.chooseLook() }
        if before.split != settings.split || !hasSplits {
            keyboard.board.splits = memory.splits(under: settings)
            hasSplits = true
        }
        if before.clipboard != settings.clipboard, saving != nil { watchClipboard() }
        if feel != (settings.feel, settings.feelStrength) { startHaptics() }
        learning.obey(settings)
        if (before.languages, before.languageFile) != (settings.languages, settings.languageFile) {
            learning.choose(settings)
            takeWords()
        }
        if memory.forgetsLog(settings) {
            // What was not written yet goes too.
            health.typed(keyboard.board.takeLog().tally, last: false)
            Kept.later { [clears = settings.logClears] in Kept.log.deleteOld(before: clears) }
            Own.memory.write(memory)
        }
        guard memory.obey(settings) else { return }
        keyboard.board.emojiHistory = memory.emoji
        Own.memory.write(memory)
    }
}

/// Lets iOS play its key click, which follows the phone's own sound setting.
private final class ClickingView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}
