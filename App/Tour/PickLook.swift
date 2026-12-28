import KeyboardCore
import SwiftUI

/// The keyboards themselves come first. They light up before anything has to be set up.
struct PickLook: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.verticalSizeClass) private var height

    /// In the language of the app, whatever the phone's are.
    private static let words = ["Hello", "Hey", "Thanks"].map { Suggestion($0, .candidate) }

    var body: some View {
        @Bindable var model = model
        let gallery = model.settings.gallery
        TourPage(title: "Pick a look", hint: "Press the keys. You can change everything later.") {
            // On a closed phone that is turned there is no height for one under the other.
            let isLow = height == .compact
            let layout = isLow ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(spacing: 14))
            layout {
                LookPager(settings: model.settings, plays: !reducesMotion, words: Self.words) { model.settings.look = $0 }.padding(isLow ? .leading : .horizontal, -16)
                Plate(columns: isLow ? 1 : 3) {
                    KeyChoices(values: gallery.map(\.id), chosen: $model.settings.look.animation(.smooth)) { id in gallery.first { $0.id == id }?.name ?? "" }
                }
                .frame(maxWidth: isLow ? 150 : .infinity)
            }
        }
    }
}
