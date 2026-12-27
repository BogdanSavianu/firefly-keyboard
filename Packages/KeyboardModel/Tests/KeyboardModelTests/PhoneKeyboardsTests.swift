import Testing

@testable import KeyboardModel

struct PhoneKeyboardsTests {
    private static let (ours, emoji, english, romanian) = ("dev.savianu.keyboard.extension", "emoji@sw=Emoji", "en_US@sw=QWERTY;hw=Automatic", "ro_RO@sw=QWERTY-Romanian;hw=Automatic")

    private func keyboards(_ names: String...) -> PhoneKeyboards { PhoneKeyboards(names, app: "dev.savianu.keyboard") }

    @Test func oneTapGoesToTheNext() {
        #expect(keyboards(Self.english, Self.ours, Self.emoji).stickers == .next)
        #expect(keyboards(Self.emoji, Self.english, Self.ours).stickers == .next, "after the last comes the first")
        #expect(keyboards(Self.emoji, Self.ours).stickers == .next)
        #expect(keyboards(Self.english, Self.emoji, Self.ours).stickers == .listed)
        #expect(keyboards(Self.english, Self.ours).stickers == .missing)
        #expect(keyboards(Self.english, Self.emoji).stickers == .listed)
        #expect(keyboards().stickers == .missing)
    }

    @Test func itSaysHowTheListShouldBe() {
        let (ours, emoji, english, romanian) = (Self.ours, Self.emoji, Self.english, Self.romanian)
        #expect(keyboards(english, emoji, romanian, ours).arranged.all.map(\.id) == [english, romanian, ours, emoji])
        #expect(keyboards(emoji, english, ours).arranged.all.map(\.id) == [emoji, english, ours], "one tap goes there already")
        #expect(keyboards(english, ours, romanian).arranged.all.map(\.kind) == [.apple, .firefly, .emoji, .apple])
        for some in [keyboards(), keyboards(english), keyboards(emoji), keyboards(emoji, english, "com.example.keys")] {
            #expect(some.arranged.stickers == .next && some.arranged.hasFirefly)
        }
    }

    /// Seen in the Settings app: a new keyboard comes last.
    @Test func whereOursIsLastEmojiOnlyHasToBeAdded() {
        #expect(keyboards(Self.english, Self.ours).needsOnlyEmoji)
        #expect(keyboards(Self.english, Self.ours, Self.emoji).stickers == .next, "once it is added")
        #expect(!keyboards(Self.ours, Self.english).needsOnlyEmoji && !keyboards(Self.emoji, Self.ours).needsOnlyEmoji && !keyboards().needsOnlyEmoji)
    }

    @Test func eachIsKnown() {
        let all = keyboards(Self.romanian, "com.example.app.keys", "dev.savianu.keyboards.other", Self.ours, Self.emoji)
        #expect(all.all.map(\.kind) == [.apple, .other, .other, .firefly, .emoji])
        #expect(all.all[0].name?.isEmpty == false && all.all[1].name == nil && all.all[3].name == "Firefly")
        #expect(!all.comesBack && keyboards(Self.ours, Self.emoji).comesBack)
    }
}
