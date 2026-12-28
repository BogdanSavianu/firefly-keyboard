import SwiftUI

struct TourView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(Tour.self) private var tour
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        NavigationStack {
            ZStack {
                switch tour.step {
                case .look: PickLook().transition(turn)
                case .languages: PickLanguages().transition(turn)
                case .turnOn: TurnOn().transition(turn)
                case .tryIt: TryIt().transition(turn)
                case .done: AllSet().transition(turn)
                }
            }
            .animation(.smooth(duration: 0.4), value: tour.step)
            .onStage()
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .task { tour.begin(model) }
    }

    private var turn: Turn { Turn(tour: tour, isStill: reducesMotion) }
}

/// Pages come from where the next ones are, or go back there. It asks which way only when it moves: a page that leaves was made before that was known.
private struct Turn: Transition {
    var tour: Tour
    var isStill: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let way = isStill ? 0 : tour.goesBack ? phase.value : -phase.value
        content.visualEffect { content, place in content.offset(x: way * place.size.width) }.opacity(phase.isIdentity || !isStill ? 1 : 0)
    }
}
