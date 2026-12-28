import KeyboardModel
import SwiftUI

/// The app as other people have it. Whoever one is here, the app and the keyboard are the same as for them, down to the purchase.
struct TestingView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(Shop.self) private var shop
    @AppStorage(FreeDays.toldKey) private var isTold = false

    private enum Person: CaseIterable {
        case new, free, paid, subscribed

        var title: String {
            switch self {
            case .new: "First \(Pass.freeDays) days"
            case .free: "Free"
            case .paid: "Paid once"
            case .subscribed: "Subscribed"
            }
        }
    }

    var body: some View {
        @Bindable var shop = shop
        Panels {
            VStack(spacing: 8) {
                Panel(title: "Use the app as") { KeyChoices(values: Person.allCases, chosen: person) { $0.title } }
                Note("What gets locked is kept, and comes back when it is unlocked.")
            }
            Plate(columns: 1) {
                if model.settings.pass.isTrying() {
                    KeyButton(title: "End the \(Pass.freeDays) days now", symbol: "hourglass") { model.settings.pass.freeUntil = .now }
                }
                KeySwitch(title: "Purchases fail", symbol: "exclamationmark.triangle", isOn: $shop.fails, isLow: true)
            }
        }
        .onStage()
        .navigationTitle("Testing")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var person: Binding<Person> {
        Binding {
            let pass = model.settings.pass
            return pass.isSubscribed ? .subscribed : pass.ownsLooks ? .paid : pass.isTrying() ? .new : .free
        } set: { new in
            withAnimation {
                // Who is free here was so for long.
                isTold = new != .new
                switch new {
                case .new: model.settings.pass = .new()
                case .free: model.settings.pass = Pass()
                case .paid: model.settings.pass = Pass(ownsLooks: true)
                case .subscribed:
                    model.settings.pass = Pass()
                    shop.subscribe(.month, model)
                }
            }
        }
    }
}
