import SwiftUI

/// Looks, typing, what was learned, and the app itself. The first time, how it is set up.
struct RootView: View {
    private enum Page { case look, typing, learned, app }

    @State private var page = Page.look
    @State private var tour = Tour()

    var body: some View {
        ZStack {
            if tour.isOver { tabs.tellsWhenFreeDaysEnd().transition(.opacity) } else { TourView().transition(.opacity) }
        }
        .animation(.smooth(duration: 0.4), value: tour.isOver)
        .environment(tour)
        .keyboardsFly()
    }

    private var tabs: some View {
        TabView(selection: $page) {
            Tab("Look", systemImage: "paintpalette", value: .look) { LookView() }
            Tab("Typing", systemImage: "keyboard", value: .typing) { TypingView() }
            Tab("Learned", systemImage: "hand.tap", value: .learned) { LearnedView() }
            Tab("Settings", systemImage: "gearshape", value: .app) { AppView() }
        }
    }
}
