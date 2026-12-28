import SwiftUI

/// One page of the tour: what to do, and under it where one is and how it goes on.
struct TourPage<Content: View>: View {
    var title: LocalizedStringKey
    var hint: LocalizedStringKey?
    var next: LocalizedStringKey = "Next"
    /// What the page asks for wasn't done yet: going on without it is a word and not a key.
    var isLater = false
    var isLit = false
    /// The keyboard is open on it. On a turned phone that leaves no height for a title.
    var isWritten = false
    /// Instead of the next page.
    var goOn: (() -> Void)?
    @ViewBuilder var content: Content
    @Environment(Tour.self) private var tour
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !isWritten || height != .compact {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                        if let hint { Text(hint).font(.subheadline).foregroundStyle(.secondary) }
                    }
                    .padding(.horizontal, 8)
                }
                content
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaBar(edge: .bottom) { bar }
    }

    private var bar: some View {
        HStack(spacing: 14) {
            if tour.step != .look {
                Button("Back", systemImage: "chevron.left") { tour.back() }.labelStyle(.iconOnly).buttonStyle(SmallKeyStyle())
            } else if Setup.isDone {
                // It is being replayed.
                Button("Close", systemImage: "xmark") { tour.end() }.labelStyle(.iconOnly).buttonStyle(SmallKeyStyle())
            }
            HStack(spacing: 8) {
                ForEach(Tour.Step.allCases, id: \.self) { step in Circle().fill(.primary).opacity(step == tour.step ? 1 : 0.25).frame(width: 7, height: 7) }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(tour.step.place + 1) of \(Tour.Step.allCases.count)")
            Spacer(minLength: 0)
            if isLater {
                Button(next, action: move).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).padding(.vertical, 14).contentShape(.rect)
            } else {
                Button(action: move) { Text(next).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6) }
                    .buttonStyle(KeyStyle(isOn: isLit, size: .small))
                    .frame(width: 136)
                    .fixedSize(horizontal: false, vertical: true)
                    .sunken()
            }
        }
        // The same with a key and with a word.
        .frame(maxWidth: 560, minHeight: 62)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }

    private func move() { if let goOn { goOn() } else { tour.next() } }
}
