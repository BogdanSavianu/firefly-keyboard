import Foundation
import Testing

@testable import KeyboardModel

/// What says why a keyboard was gone, and what is read from the clipboard when iOS is slow to answer.
struct VanishTests {
    private func folder() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func aStartThatEndedIsFoundOnce() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        // iOS ended the first, our code the second, the third was only slow, and the fourth worked.
        FileManager.default.createFile(atPath: folder.appending(path: "start-1").path, contents: nil)
        for process in [2, 3, 4] as [Int32] {
            FileManager.default.createFile(atPath: folder.appending(path: "start-\(process)").path, contents: nil)
            Crumbs(folder: folder, process: process).begin()
        }
        Crumbs(folder: folder, process: 4).finish()
        let now = Crumbs(folder: folder, process: 5)
        now.begin()
        let found = now.others()
        #expect(found.count == 3)
        Crumbs(folder: folder, process: 3).finish()
        var health = Health()
        health.settle(now.settle(found))
        #expect(health.failedToStart.count == 1)
        #expect(health.neverBegan.count == 1)
        #expect(now.others().isEmpty)
        now.finish()
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test func aStallIsOneHoweverOftenItIsTold() {
        var health = Health()
        let began = Date(timeIntervalSince1970: 1000)
        for seconds in [1.0, 1.5, 6] { health.stalled(since: began, seconds) }
        health.stalled(since: began + 60, 1)
        #expect(health.stalls.map(\.seconds) == [6, 1])
    }

    /// Saved by the version before.
    @Test func anOlderHealthIsRead() throws {
        var old = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(Health())) as? [String: Any])
        for key in ["stalled", "unbegun"] { old[key] = nil }
        #expect(try JSONDecoder().decode(Health.self, from: JSONSerialization.data(withJSONObject: old)).stalls.isEmpty)
    }

    // MARK: The clipboard

    @Test func whatIsCopiedInANormalFieldIsRead() {
        var watch = ClipboardWatch()
        watch.ask(isPrivate: false, at: 0)
        #expect(watch.answer(5, seen: 4, isPrivate: false, at: 0.01) == .read)
        watch.ask(isPrivate: false, at: 1)
        #expect(watch.answer(5, seen: 5, isPrivate: false, at: 1.01) == .nothing)
        // However long it takes.
        watch.ask(isPrivate: false, at: 2)
        #expect(watch.answer(6, seen: 5, isPrivate: false, at: 14) == .read)
    }

    @Test func whatIsCopiedInAPrivateFieldNeverIs() {
        var watch = ClipboardWatch()
        watch.ask(isPrivate: true, at: 0)
        // From before: it is left for later.
        #expect(watch.answer(5, seen: 4, isPrivate: true, at: 0.01) == .nothing)
        watch.ask(isPrivate: true, at: 1)
        #expect(watch.answer(6, seen: 4, isPrivate: true, at: 1.01) == .skip)
        watch.ask(isPrivate: false, at: 2)
        #expect(watch.answer(6, seen: 6, isPrivate: false, at: 2.01) == .nothing)
    }

    @Test func aSlowAnswerCountsTheFieldsSinceTheQuestion() {
        var watch = ClipboardWatch()
        watch.ask(isPrivate: false, at: 0)
        #expect(watch.answer(5, seen: 5, isPrivate: false, at: 0.01) == .nothing)
        watch.ask(isPrivate: false, at: 1)
        // A password field was open while iOS thought about it.
        watch.look(isPrivate: true)
        #expect(watch.isUnsure)
        #expect(watch.answer(6, seen: 5, isPrivate: false, at: 9) == .skip)
        // The answer may be from before the copy. The next one still knows.
        watch.ask(isPrivate: false, at: 10)
        #expect(watch.answer(7, seen: 6, isPrivate: false, at: 10.01) == .skip)
        watch.ask(isPrivate: false, at: 11)
        #expect(watch.answer(8, seen: 7, isPrivate: false, at: 11.01) == .read)
    }

    @Test func aSlowFirstAnswerInAPrivateFieldIsNotTrusted() {
        var watch = ClipboardWatch()
        watch.ask(isPrivate: true, at: 0)
        #expect(watch.answer(5, seen: 4, isPrivate: true, at: 6) == .skip)
    }

    @Test func whatWasDeletedDoesNotComeBack() {
        var watch = ClipboardWatch(skipsFirst: true)
        watch.ask(isPrivate: false, at: 0)
        #expect(watch.answer(5, seen: nil, isPrivate: false, at: 0.01) == .skip)
        watch.ask(isPrivate: false, at: 1)
        #expect(watch.answer(6, seen: 5, isPrivate: false, at: 1.01) == .read)
    }

    /// Without the leave to read, nothing is asked while a private field is open. The question after it finds what was copied there.
    @Test func whatIsCopiedAfterAPrivateFieldIsReadAgain() {
        var watch = ClipboardWatch()
        watch.ask(isPrivate: false, at: 0)
        #expect(watch.answer(5, seen: nil, isPrivate: false, at: 0.01) == .read)
        watch.look(isPrivate: true)
        watch.ask(isPrivate: false, at: 20)
        #expect(watch.answer(6, seen: nil, isPrivate: false, at: 20.01) == .skip)
        #expect(!watch.isUnsure)
        watch.ask(isPrivate: false, at: 30)
        #expect(watch.answer(7, seen: 6, isPrivate: false, at: 30.01) == .read)
    }
}
