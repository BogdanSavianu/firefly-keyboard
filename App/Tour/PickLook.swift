import KeyboardCore
import KeyboardModel
import SwiftUI

/// The keyboards themselves come first. They light up before anything has to be set up.
struct PickLook: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.verticalSizeClass) private var height

    /// In the language of the app, whatever the phone's are.
    private static let words = ["Hello", "Hey", "Thanks"].map { Suggestion($0, .candidate) }

    var body: some View {
        let settings = model.inForce
        // Somebody who sees this again may have fewer to choose from.
        let gallery = settings.gallery.filter { !settings.isLocked($0) }
        TourPage(title: "Pick a look", hint: "Press the keys. You can change everything later.") {
            // On a closed phone that is turned there is no height for one under the other.
            let isLow = height == .compact
            let layout = isLow ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(spacing: 14))
            layout {
                LookPager(settings: settings, gallery: gallery, plays: !reducesMotion, words: Self.words) { model.settings.wear(look: $0) }.padding(isLow ? .leading : .horizontal, -16)
                Plate(columns: isLow ? 1 : 3) {
                    KeyChoices(values: gallery.map(\.id), chosen: Binding { settings.look } set: { id in withAnimation(.smooth) { model.settings.wear(look: id) } }) { id in gallery.first { $0.id == id }?.name ?? "" }
                }
                .frame(maxWidth: isLow ? 150 : .infinity)
                if settings.pass.isTrying(), !settings.pass.ownsLooks, let style = settings.style(settings.look) {
                    Note(style.isPaid ? "Free for \(Pass.freeDays) days." : "Free for good.")
                }
            }
        }
    }
}
