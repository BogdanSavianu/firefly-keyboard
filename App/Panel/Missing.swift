import SwiftUI

/// Why something can't be changed now, and what would help.
struct Missing: Equatable {
    var text: LocalizedStringResource
    var symbol = Symbol.of("exclamationmark.triangle")

    enum Symbol: Equatable {
        case of(String)
        /// A phone that opens.
        case opening
    }
}

/// It stands on a display under what it is about. When that is touched, it lights up.
struct MissingDisplay: View {
    var missing: Missing
    /// How often it was touched.
    var touched: Int
    @State private var isLit = false
    @State private var id = UUID()
    @Environment(\.scrollsTo) private var scrollsTo
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private static let amber = Color(red: 1, green: 0.74, blue: 0.29)

    var body: some View {
        Display {
            HStack(spacing: 11) {
                Group {
                    switch missing.symbol {
                    case .of(let name): Image(systemName: name).symbolEffect(.wiggle, value: touched).symbolEffectsRemoved(reducesMotion)
                    case .opening: OpeningPhone(times: touched)
                    }
                }
                .font(.body.weight(.semibold))
                .frame(minWidth: 26)
                .accessibilityHidden(true)
                Text(missing.text).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(isLit ? Self.amber : .white.opacity(0.75))
            .frame(maxWidth: .infinity)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Self.amber, lineWidth: 1.5)
                .shadow(color: Self.amber.opacity(0.9), radius: 6)
                .opacity(isLit ? 1 : 0)
        }
        .accessibilityElement(children: .combine)
        .id(id)
        // It may have come because of the touch, and be under the edge of the screen.
        .task(id: touched) {
            // Something else is missing now.
            guard touched > 0 else { return isLit = false }
            scrollsTo(id)
            withAnimation(.easeOut(duration: 0.12)) { isLit = true }
            guard (try? await Task.sleep(for: .seconds(3.5))) != nil else { return }
            withAnimation(.easeInOut(duration: 0.6)) { isLit = false }
        }
    }
}

/// Two halves and the hinge between them. Each time it closes and opens again.
private struct OpeningPhone: View {
    var times: Int
    @ScaledMetric private var height = 21.0
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        HStack(spacing: 0) {
            half(.leading).phaseAnimator([0.0, 165, 165, 0], trigger: times) { half, angle in
                half.rotation3DEffect(.degrees(reducesMotion ? 0 : angle), axis: (0, 1, 0), anchor: .trailing, perspective: 0.5)
            } animation: { $0 == 0 ? .spring(duration: 0.55, bounce: 0.2) : .smooth(duration: 0.3) }
            half(.trailing)
        }
        .frame(height: height)
    }

    private func half(_ side: HorizontalEdge) -> some View {
        let (outer, inner) = (4.0, 1.0)
        let isLeft = side == .leading
        return UnevenRoundedRectangle(
            topLeadingRadius: isLeft ? outer : inner, bottomLeadingRadius: isLeft ? outer : inner, bottomTrailingRadius: isLeft ? inner : outer,
            topTrailingRadius: isLeft ? inner : outer, style: .continuous
        )
        .strokeBorder(lineWidth: 1.8)
        .frame(width: height * 0.72)
    }
}
