import KeyboardModel
import SwiftUI

/// What one has, and what else there is.
struct PurchasesPanel: View {
    @Environment(SettingsModel.self) private var model
    @Environment(Shop.self) private var shop
    @Environment(\.unlock) private var unlock
    @State private var asksToEnd = false

    var body: some View {
        let pass = model.settings.pass
        VStack(spacing: 8) {
            Panel(title: "Purchases") {
                Display {
                    LabeledContent("Looks and artisan keys", value: looks)
                    LabeledContent("Cloud dictation", value: cloud)
                }
                .wholeRow()
                if !pass.ownsLooks, !pass.isSubscribed { PriceKey(title: "Every look", symbol: "paintpalette", price: Shop.Offer.looks.price, share: 0.35) { unlock(.looks) } }
                if !pass.isSubscribed {
                    PriceKey(title: "Cloud dictation", symbol: "waveform", price: String(localized: "\(Shop.Offer.month.price) a month"), share: 0.75) { unlock(.cloud) }
                } else {
                    KeyButton(title: "Manage subscription", symbol: "creditcard") { asksToEnd = true }.wholeRow()
                }
                KeyButton(title: shop.isBusy ? "One moment…" : "Restore purchases", symbol: "arrow.clockwise") { Task { await shop.restore(model) } }
                    .disabled(shop.isBusy)
                    .wholeRow()
            }
            if let answer = shop.answer { Note(answer.text, isWrong: answer == .failed) }
        }
        .confirmationDialog("Test subscription", isPresented: $asksToEnd, titleVisibility: .visible) {
            Button("End it now", role: .destructive) { withAnimation { shop.endSubscription(model) } }
        } message: {
            Text("In the App Store, this opens your subscriptions.")
        }
        .onAppear { shop.forgetAnswer() }
    }

    private var looks: String {
        let pass = model.settings.pass
        if pass.ownsLooks { return String(localized: "Yours") }
        if pass.isSubscribed { return String(localized: "With your subscription") }
        if let end = trialEnd { return end }
        return Style.free.map(\.name).formatted(.list(type: .and))
    }

    private var cloud: String {
        if model.settings.pass.isSubscribed { return shop.renews.map { String(localized: "Renews \(day($0))") } ?? String(localized: "On") }
        return trialEnd ?? String(localized: "Locked")
    }

    private var trialEnd: String? {
        guard model.settings.pass.isTrying(), let end = model.settings.pass.freeUntil else { return nil }
        return String(localized: "Free until \(day(end))")
    }

    private func day(_ date: Date) -> String { date.formatted(.dateTime.month(.abbreviated).day()) }
}

/// A key that leads to something that costs, with what it costs.
private struct PriceKey: View {
    var title: LocalizedStringKey
    var symbol: String
    var price: String
    var share: Double
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(height: 20).accessibilityHidden(true)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(price).font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(KeyStyle(isOn: true, share: share))
    }
}
