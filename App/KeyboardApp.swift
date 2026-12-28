import SwiftUI

@main
struct KeyboardApp: App {
    @State private var model = SettingsModel()
    @State private var shop = Shop()

    var body: some Scene {
        WindowGroup { RootView().unlocks().knowsThePhone().environment(model).environment(shop).task { LanguageStore.shared.refresh(model) } }
    }
}
