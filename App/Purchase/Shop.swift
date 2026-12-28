import KeyboardModel
import SwiftUI

/// What is sold. There is no App Store behind it yet: it asks, waits and answers as one would, and nothing is paid.
@Observable final class Shop {
    enum Offer: CaseIterable {
        /// Once.
        case looks
        case year, month

        /// Examples, until there is an App Store to ask.
        var price: String { (self == .looks ? 9.99 : self == .year ? 59.99 : 7.99 as Decimal).formatted(.currency(code: "USD")) }
    }

    /// Asked before each purchase, as the App Store does.
    var asked: Offer?
    private(set) var isBusy = false
    private(set) var answer: Answer?

    enum Answer { case failed, nothingToRestore, restored }

    /// To see what happens then. Only while testing.
    var fails: Bool {
        didSet { UserDefaults.standard.set(fails, forKey: "purchasesFail") }
    }
    /// The next time the subscription is paid.
    private(set) var renews: Date? {
        didSet { UserDefaults.standard.set(renews, forKey: "renews") }
    }

    init() {
        fails = UserDefaults.standard.bool(forKey: "purchasesFail")
        renews = UserDefaults.standard.object(forKey: "renews") as? Date
    }

    func ask(for offer: Offer) { (answer, asked) = (nil, offer) }
    func forgetAnswer() { answer = nil }

    /// - Returns: whether it was bought.
    func buy(_ offer: Offer, _ model: SettingsModel) async -> Bool {
        guard await answered() else { return false }
        switch offer {
        case .looks: model.settings.pass.ownsLooks = true
        case .year, .month: subscribe(offer, model)
        }
        return true
    }

    func restore(_ model: SettingsModel) async {
        guard await answered() else { return }
        answer = model.settings.pass.ownsLooks || model.settings.pass.isSubscribed ? .restored : .nothingToRestore
    }

    func subscribe(_ offer: Offer, _ model: SettingsModel) {
        model.settings.pass.isSubscribed = true
        renews = Calendar.current.date(byAdding: offer == .year ? .year : .month, value: 1, to: .now)
    }

    /// What was paid for once stays.
    func endSubscription(_ model: SettingsModel) { (model.settings.pass.isSubscribed, renews) = (false, nil) }

    private func answered() async -> Bool {
        guard !isBusy else { return false }
        (isBusy, answer) = (true, nil)
        try? await Task.sleep(for: .seconds(1.1))
        isBusy = false
        if fails { answer = .failed }
        return !fails
    }
}

extension Shop.Answer {
    var text: LocalizedStringKey {
        switch self {
        case .failed: "The App Store didn’t answer. Try again."
        case .nothingToRestore: "There is nothing to restore."
        case .restored: "Your purchases are here."
        }
    }
}

extension View {
    /// Where something is bought.
    func buys(_ done: @escaping () -> Void = {}) -> some View { modifier(Buys(done: done)) }
}

private struct Buys: ViewModifier {
    var done: () -> Void
    @Environment(Shop.self) private var shop
    @Environment(SettingsModel.self) private var model

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Test purchase", isPresented: Binding { shop.asked != nil } set: { if !$0 { shop.asked = nil } }, titleVisibility: .visible, presenting: shop.asked
        ) { offer in
            Button("Buy for \(offer.price)") { Task { if await shop.buy(offer, model) { done() } } }
        } message: { _ in
            Text("Nothing is paid.")
        }
    }
}
