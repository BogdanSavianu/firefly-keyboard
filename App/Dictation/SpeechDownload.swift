#if MICTEST
    import CryptoKit
    import Foundation
    import KeyboardModel
    import UIKit

    /// Fetches the model that writes down speech, for the test. The keyboard itself never goes online.
    @MainActor @Observable final class SpeechDownload {
        static let shared = SpeechDownload()

        private(set) var share: Double?
        private(set) var isHere = SpeechTest.hasModel
        private(set) var problem: String?
        private var task: Task<Void, Never>?

        private struct Wrong: Error { var text: String }
        private struct Part: Sendable { var path: String, bytes: Int, sum: String }

        /// Parakeet Ultra by Moondream, converted by FluidInference (CC BY 4.0), as it was on one day.
        private nonisolated static let source = URL(string: "https://huggingface.co/FluidInference/parakeet-ultra-coreml/resolve/95eaa59a39d4394f047a4dc5cce480388a60d1b6/")!
        private nonisolated static let parts: [Part] = [
            Part(path: "Encoder.mlmodelc/coremldata.bin", bytes: 514, sum: "397a84a4062f563cbc5f56077c674f09a61d85be5090f61d2f1932afb92ac0fe"),
            Part(path: "Encoder.mlmodelc/model.mil", bytes: 1_002_653, sum: "f5d601568a4171d99a314c0fe3f6bc67715da2623732a3fb566e050ea83e5848"),
            Part(path: "Encoder.mlmodelc/weights/weight.bin", bytes: 594_211_328, sum: "315ba01f33cadbf601d43ac7f5c86208b7aa75fdaa34705c9869d5abe3521c9b"),
            Part(path: "Decoder.mlmodelc/coremldata.bin", bytes: 560, sum: "3b06e66768f0df7e21795f50e2b29300e33eeb1a2579dc42c695279c2d308497"),
            Part(path: "Decoder.mlmodelc/model.mil", bytes: 13_110, sum: "956f600207f88396017ca5c96cfa3acd5bfee60835a5b44b762e033a8fb28955"),
            Part(path: "Decoder.mlmodelc/weights/weight.bin", bytes: 23_604_992, sum: "02a0d219f281b9665bc10c8768649403b2eebbbf4b44c627041d948e0de11bb4"),
            Part(path: "JointDecisionv3.mlmodelc/coremldata.bin", bytes: 592, sum: "5e3af5a4ce686f6c237cadbd9284e10d333bc0e1546633cd0e430e6194044bc4"),
            Part(path: "JointDecisionv3.mlmodelc/model.mil", bytes: 11_777, sum: "791b3c3cf3eb2079c84623fc880f6bba008d1366e5f8b03e9a8ed8bd4d7194a0"),
            Part(path: "JointDecisionv3.mlmodelc/weights/weight.bin", bytes: 12_642_764, sum: "3f310b85b82341c53ec383025ab094a4e462ee1c592e1ad7c6bfe39cff66ca25"),
            Part(path: "Preprocessor.mlmodelc/coremldata.bin", bytes: 486, sum: "dbde3f2300842c1fd51ef3ff948a0bcffe65ffd2dca10707f2509f32c1d65b1d"),
            Part(path: "Preprocessor.mlmodelc/model.mil", bytes: 28_181, sum: "4b8518a956450fec57f06c2a21bdffc26973f7f1fa6842fb38fe917f896b6b93"),
            Part(path: "Preprocessor.mlmodelc/weights/weight.bin", bytes: 491_072, sum: "129b76e3aeafa8afa3ea76d995b964b145fe83700d579f6ff42c4c38fa0968ea"),
            Part(path: "parakeet_vocab.json", bytes: 151_122, sum: "7ec60e05f1b24480736ec0eed40900f4626bce1fa9a60fd700ec7e2a59198735"),
        ]
        static let bytes = parts.reduce(0) { $0 + $1.bytes }

        func start() {
            guard task == nil, !isHere else { return }
            (problem, share) = (nil, 0)
            // iOS would stop it when the screen goes off.
            UIApplication.shared.isIdleTimerDisabled = true
            task = Task {
                do {
                    try await Self.fetch { share in Task { @MainActor in if self.share != nil { self.share = share } } }
                } catch {
                    if !Task.isCancelled { problem = (error as? Wrong)?.text ?? "The download stopped. It goes on where it was." }
                }
                UIApplication.shared.isIdleTimerDisabled = false
                (task, share, isHere) = (nil, nil, SpeechTest.hasModel)
            }
        }

        func cancel() { task?.cancel() }

        func remove() {
            if let folder = SpeechTest.model { try? FileManager.default.removeItem(at: folder) }
            isHere = SpeechTest.hasModel
        }

        private final class Progress: NSObject, URLSessionTaskDelegate {
            private let arrived: @Sendable (Double) -> Void
            nonisolated(unsafe) private var watching: NSKeyValueObservation?
            nonisolated init(_ arrived: @escaping @Sendable (Double) -> Void) { self.arrived = arrived }
            nonisolated func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
                watching = task.progress.observe(\.fractionCompleted) { [arrived] progress, _ in arrived(progress.fractionCompleted) }
            }
        }

        /// Says nothing about the phone, and keeps nothing.
        private nonisolated static func session() -> URLSession {
            let ways = URLSessionConfiguration.ephemeral
            ways.httpAdditionalHeaders = ["User-Agent": "Keyboard", "Accept-Language": "en"]
            ways.httpCookieStorage = nil
            ways.allowsCellularAccess = false
            return URLSession(configuration: ways)
        }

        @concurrent private static func fetch(_ arrived: @escaping @Sendable (Double) -> Void) async throws {
            guard let whole = SpeechTest.model else { throw Wrong(text: "The shared folder is missing.") }
            let (files, new, session) = (FileManager.default, whole.deletingLastPathComponent().appending(path: "speech-new", directoryHint: .isDirectory), session())
            defer { session.finishTasksAndInvalidate() }
            try files.createDirectory(at: new, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var folder = new
            try folder.setResourceValues(values)
            let left = try new.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage ?? .max
            guard left > 1_500_000_000 else { throw Wrong(text: "It needs 1.5 GB of free space.") }

            let total = Double(parts.reduce(0) { $0 + $1.bytes })
            var done = 0
            for part in parts {
                try Task.checkCancellation()
                let (place, before) = (new.appending(path: part.path), done)
                if !isRight(place, part) {
                    let (file, answer) = try await session.download(
                        from: source.appending(path: part.path), delegate: Progress { arrived((Double(before) + $0 * Double(part.bytes)) / total) })
                    guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw Wrong(text: "The server didn’t answer.") }
                    try files.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? files.removeItem(at: place)
                    try files.moveItem(at: file, to: place)
                    guard isRight(place, part) else {
                        try? files.removeItem(at: place)
                        throw Wrong(text: "A part arrived damaged.")
                    }
                }
                done += part.bytes
                arrived(Double(done) / total)
            }
            try? files.removeItem(at: whole)
            try files.moveItem(at: new, to: whole)
        }

        /// Read a piece at a time: one part has 594 MB.
        private nonisolated static func isRight(_ place: URL, _ part: Part) -> Bool {
            guard let file = try? FileHandle(forReadingFrom: place) else { return false }
            defer { try? file.close() }
            var (sum, count) = (SHA256(), 0)
            while let piece = autoreleasepool(invoking: { try? file.read(upToCount: 1 << 22) }), !piece.isEmpty {
                sum.update(data: piece)
                count += piece.count
            }
            return count == part.bytes && sum.finalize().map { String(format: "%02x", $0) }.joined() == part.sum
        }
    }
#endif
