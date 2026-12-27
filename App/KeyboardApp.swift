import SwiftUI
#if MICTEST
    import AVFAudio
#endif

@main
struct KeyboardApp: App {
    @State private var model = SettingsModel()

    var body: some Scene {
        WindowGroup { RootView().environment(model).task { LanguageStore.shared.refresh(model) }
            #if MICTEST
                .task { _ = await AVAudioApplication.requestRecordPermission() }
            #endif
        }
    }
}
