import KeyboardModel
import SwiftUI

/// The first minutes with the app: a look, the languages, and the keyboard, turned on and tried. Where one was is kept, since iOS ends the app
/// when its keyboard gets Full Access.
@Observable final class Tour {
    enum Step: String, CaseIterable { case look, languages, turnOn, tryIt, done }

    /// When it is over, the last one stays until the page is gone.
    private(set) var step: Step
    private(set) var isOver: Bool
    private(set) var goesBack = false
    /// Whether nothing was chosen yet.
    private var isFirst = false

    private static let key = "tour", over = "over"

    init() {
        let kept = UserDefaults.standard.string(forKey: Self.key)
        // Who has the keyboard already knows it.
        isOver = kept.map { $0 == Self.over } ?? Setup.isDone
        let last = kept.flatMap(Step.init) ?? .look
        // It may have been turned off since.
        step = last == .tryIt && !Setup.isOn ? .turnOn : last
        isFirst = kept == nil && !isOver
        keep()
    }

    /// The languages of somebody new are those of the phone, as far as nothing has to be downloaded.
    func begin(_ model: SettingsModel) {
        guard isFirst else { return }
        isFirst = false
        guard Shared.settings.read() == nil else { return }
        let languages = KeyboardLanguage.first(for: Self.languages)
        if Set(languages) != Set(model.settings.languages) { LanguageStore.shared.use(languages, model) }
    }

    /// As the phone has them, for its apps and for its keyboards.
    static var languages: [String] { Locale.preferredLanguages + Setup.keyboards.all.map(\.id) }

    func next() { move(1) }
    func back() { move(-1) }
    func replay() { (step, isOver) = (.look, false); keep() }
    func end() { isOver = true; keep() }

    func go(to new: Step) {
        (goesBack, step) = (new.place < step.place, new)
        keep()
    }

    private func move(_ steps: Int) {
        // There is nothing to try before it is on.
        let all = Step.allCases.filter { $0 != .tryIt || $0 == step || Setup.isOn }
        let place = (all.firstIndex(of: step) ?? 0) + steps
        if all.indices.contains(place) { go(to: all[place]) } else if steps > 0 { end() }
    }

    private func keep() { UserDefaults.standard.set(isOver ? Self.over : step.rawValue, forKey: Self.key) }
}

extension Tour.Step {
    var place: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}
