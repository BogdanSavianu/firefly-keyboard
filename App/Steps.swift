import SwiftUI

/// What to do in the iPhone's Settings, one after the other.
struct Steps: View {
    var steps: [LocalizedStringKey]

    init(_ steps: [LocalizedStringKey]) { self.steps = steps }

    var body: some View {
        Display {
            ForEach(Array(steps.enumerated()), id: \.offset) { number, step in
                Label { Text(step) } icon: { Text(number + 1, format: .number).font(.system(.subheadline, design: .monospaced, weight: .bold)) }
                    .font(.subheadline)
                    .foregroundStyle(.white)
            }
        }
    }
}
