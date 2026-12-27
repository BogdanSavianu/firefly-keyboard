import Foundation
import Testing

/// What the readme promises about the source.
@Suite struct PromiseTests {
    /// What is dictated to a service somebody chose is all that can leave the phone.
    @Test func onlyOneFileKnowsTheInternet() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../..").standardizedFileURL
        let folders = ["Keyboard", "Packages/KeyboardModel/Sources", "Packages/KeyboardViews/Sources", "Vendor/iikb"]
        var seen = 0, found: Set<String> = [], addresses: Set<String> = []
        for folder in folders {
            let files = try #require(FileManager.default.enumerator(at: root.appending(path: folder), includingPropertiesForKeys: nil))
            for case let file as URL in files where file.pathExtension == "swift" && !file.path.contains("/Tests/") && !file.path.contains("/.build/") {
                seen += 1
                let text = try String(contentsOf: file, encoding: .utf8)
                addresses.formUnion(text.matches(of: /"https?:\/\/([^"\/]+)/).map { String($0.output.1) })
                if text.contains(/URLSession|URLRequest|import Network\b|CFNetwork|NWConnection|CFStream|\bsocket\(/) {
                    found.insert(file.lastPathComponent)
                }
            }
        }
        #expect(seen > 50)
        #expect(found == ["ElevenLabs.swift"])
        // The last is no place at all: the page with the microphone needs a name.
        #expect(addresses == ["api.elevenlabs.io", "openrouter.ai", "microphone.invalid"])
    }
}
