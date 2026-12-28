import SwiftUI

@main
struct KeyboardApp: App {
    @State private var model = SettingsModel()

    var body: some Scene {
        WindowGroup { RootView().knowsWhetherItFolds().environment(model).task { LanguageStore.shared.refresh(model) } }
    }
}
