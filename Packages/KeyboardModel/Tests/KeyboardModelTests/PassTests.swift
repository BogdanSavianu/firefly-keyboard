import Foundation
import Testing

@testable import KeyboardModel

/// What is locked waits, and comes back as it was.
@Suite struct PassTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Somebody who changed a lot while everything was free.
    private let used: Settings = {
        var settings = Settings()
        var (night, taffy) = (Style.night, Style.taffy)
        night.artisans = ["a": .koi, "space": .coral]
        night.light.strength = 0.3
        taffy.artisans = ["return": .burger]
        settings.keep(night)
        settings.keep(taffy)
        settings.keep(Style.confetti.copy(named: "Mine"))
        (settings.look, settings.lightLook) = ("taffy", "night")
        (settings.speechService, settings.cleansSpeech) = (.elevenLabs, true)
        return settings
    }()

    @Test func nothingIsLockedUntilSomethingIsSold() throws {
        #expect(used.inForce(at: now) == used)
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"look":"taffy","version":1}"#.utf8))
        #expect(old.inForce(at: now).look == "taffy" && old.pass.includes(.cloud, at: now))
    }

    @Test func eachPassHasItsParts() {
        for (pass, looks, cloud) in [
            (Pass(), false, false), (Pass(ownsLooks: true), true, false), (Pass(isSubscribed: true), true, true), (.new(at: now), true, true),
        ] {
            #expect(pass.includes(.looks, at: now) == looks && pass.includes(.cloud, at: now) == cloud, "\(pass)")
        }
        let week = Double(Pass.freeDays) * 86400
        #expect(Pass.new(at: now).includes(.looks, at: now + week - 1) && !Pass.new(at: now).includes(.looks, at: now + week))
    }

    @Test func aLockChangesOnlyWhatTheKeyboardShows() {
        var settings = used
        settings.pass = Pass()
        let shown = settings.inForce(at: now)
        #expect(shown.look == "night" && shown.lookInLight == "night")
        #expect(shown.style(dark: true).artisans.isEmpty && shown.style(dark: true).light.strength == 0.3, "the free look keeps what is free")
        #expect(shown.speechService == .phone && !shown.cleansSpeech)
        #expect(shown.style("taffy")?.artisans == ["return": .burger], "a locked one can still be looked at")
        #expect((shown.shortcuts, shown.corrects, shown.languages) == (settings.shortcuts, settings.corrects, settings.languages))
        // Paid for once, the looks are all as they were, and dictation still waits.
        settings.pass = Pass(ownsLooks: true)
        #expect(settings.inForce(at: now).styles == used.styles && settings.inForce(at: now).look == "taffy" && settings.inForce(at: now).speechService == .phone)
        settings.pass = used.pass
        #expect(settings == used && settings.inForce(at: now) == used)
    }

    /// Shared ones are seen on the looks that are locked with them, and on no free one.
    @Test func sharedArtisansAreLockedToo() {
        var settings = used
        settings.keep(settings.dressed(settings.style("taffy")!), sharing: true)
        settings.pass = Pass()
        let shown = settings.inForce(at: now)
        #expect(shown.gallery.allSatisfy { $0.artisans == ($0.isPaid ? ["return": .burger] : [:]) })
        settings.pass = Pass(isSubscribed: true)
        #expect(settings.inForce(at: now).gallery.allSatisfy { $0.artisans == ["return": .burger] })
        #expect(settings.style("night")?.artisans == ["a": .koi, "space": .coral])
    }

    @Test func aLookChosenMeanwhileIsOnlyForMeanwhile() throws {
        var settings = used
        settings.pass = Pass()
        settings.wear(look: "confetti", at: now)
        #expect(settings.inForce(at: now).look == "night", "that one is locked too")
        settings.wear(look: "gelato", at: now)
        settings.wear(lookInLight: "night", at: now)
        settings = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        #expect((settings.inForce(at: now).look, settings.inForce(at: now).lookInLight) == ("gelato", "night"))
        #expect(settings.look == "taffy" && settings.lightLook == "night")
        settings.pass = Pass(ownsLooks: true)
        #expect(settings.inForce(at: now).look == "taffy")
        settings.wear(look: "confetti", at: now)
        #expect(settings.look == "confetti")
        // Without a locked one there is nothing to keep.
        settings.wear(look: "night", at: now)
        settings.pass = Pass()
        settings.wear(look: "gelato", at: now)
        #expect(settings.look == "gelato" && settings.inForce(at: now).look == "gelato")
    }

    @Test func circusHasOnlyWhatIsUnlocked() {
        var settings = used
        (settings.isCircus, settings.pass) = (true, Pass())
        let shown = settings.inForce()
        #expect(Set((0..<100).compactMap { _ in shown.surprise(after: nil) }) == Set(Style.free.map(\.id)))
        settings.pass = Pass(ownsLooks: true)
        #expect(Set((0..<400).compactMap { _ in settings.surprise(after: nil) }).count == settings.gallery.count)
    }

    /// A microphone is put on the look that is seen, not on the one that waits.
    @Test func theMicrophoneGoesOnTheLookThatIsWorn() {
        var settings = used
        settings.pass = Pass()
        settings.wear(look: "gelato", at: .now)
        settings.putMicrophone(besideWords: true)
        #expect(settings.style("gelato")?.beside == .microphone && settings.style("taffy") == used.style("taffy"))
        #expect(settings.style("night")?.artisans == used.style("night")?.artisans)
    }
}
