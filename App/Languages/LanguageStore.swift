import CryptoKit
import Foundation
import KeyboardCore
import KeyboardModel

/// Downloads languages, removes them, and makes the file of words the keyboard reads.
@MainActor @Observable final class LanguageStore {
    static let shared = LanguageStore()

    /// How much of each is here, 0 to 1.
    private(set) var downloading: [String: Double] = [:]
    private(set) var downloaded: Set<String> = []
    /// The languages whose words are being made, until the keyboard has them.
    private(set) var wanted: [String]?
    var isPreparing: Bool { wanted != nil }
    private(set) var problem: Problem?

    enum Problem: Error { case noConnection, damaged, noSpace, noFolder }

    private var tasks: [String: Task<Void, Never>] = [:]
    private var preparing: Task<Void, Never>?

    private nonisolated static let folder = URL.applicationSupportDirectory.appending(path: "languages")
    private nonisolated static let source = URL(string: "https://github.com/BogdanSavianu/firefly-keyboard/releases/download/words-2/")!
    /// A pack of other words has another name, so an update of the app fetches the new one.
    private nonisolated static func file(of id: String) -> URL {
        folder.appending(path: "\(id)-\(KeyboardLanguage.named(id)?.pack?.sha256.prefix(8) ?? "").pack")
    }
    private static func packsHere() -> Set<String> {
        Set(KeyboardLanguage.all.filter { $0.pack != nil && FileManager.default.fileExists(atPath: file(of: $0.id).path) }.map(\.id))
    }

    init() { downloaded = Self.packsHere() }

    func isHere(_ language: KeyboardLanguage) -> Bool { language.pack == nil || downloaded.contains(language.id) }

    // MARK: Downloads

    /// - Parameter uses: whether it is on as soon as it is here, if there is room for it.
    func download(_ language: KeyboardLanguage, _ model: SettingsModel, uses: Bool = false) {
        guard let pack = language.pack, tasks[language.id] == nil else { return }
        if uses, !wished.contains(language.id) { wished.append(language.id) }
        (problem, downloading[language.id]) = (nil, 0)
        tasks[language.id] = Task {
            do throws(Problem) {
                try await Self.fetch(language.id, pack) { share in Task { @MainActor in self.arrived(share, of: language.id) } }
                downloaded.insert(language.id)
            } catch {
                if !Task.isCancelled { problem = error }
            }
            (tasks[language.id], downloading[language.id]) = (nil, nil)
            // It may have been chosen before it was here: after an update, or on a new phone.
            if downloaded.contains(language.id), !useWished(language.id, model) { refresh(model) }
        }
    }

    func cancel(_ language: KeyboardLanguage) {
        wished.removeAll { $0 == language.id }
        tasks[language.id]?.cancel()
    }

    /// Those that were chosen before they were here. Kept, since the app may end meanwhile.
    private var wished: [String] {
        get { UserDefaults.standard.stringArray(forKey: "wishedLanguages") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "wishedLanguages") }
    }

    /// False when nobody waits for it any more.
    private func useWished(_ id: String, _ model: SettingsModel) -> Bool {
        guard wished.contains(id) else { return false }
        wished.removeAll { $0 == id }
        let chosen = wanted ?? model.settings.languages
        guard !chosen.contains(id), chosen.count < KeyboardLanguage.mostAtOnce else { return false }
        use(chosen + [id], model)
        return true
    }

    private func arrived(_ share: Double, of id: String) { if downloading[id] != nil { downloading[id] = share } }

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
        return URLSession(configuration: ways)
    }

    @concurrent private static func fetch(
        _ id: String, _ pack: KeyboardLanguage.Pack, arrived: @escaping @Sendable (Double) -> Void
    ) async throws(Problem) {
        let (place, session): (URL, URLSession) = (URL.temporaryDirectory.appending(path: UUID().uuidString), session())
        defer { session.finishTasksAndInvalidate() }
        do {
            let (file, answer) = try await session.download(from: source.appending(path: id + ".pack"), delegate: Progress(arrived))
            guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw Problem.noConnection }
            try FileManager.default.moveItem(at: file, to: place)
        } catch { throw .noConnection }
        defer { try? FileManager.default.removeItem(at: place) }
        guard let data = try? Data(contentsOf: place, options: .alwaysMapped), data.count == pack.bytes,
            SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == pack.sha256
        else { throw .damaged }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var kept = file(of: id)
            try data.write(to: kept, options: .atomic)
            // It can be downloaded again.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try kept.setResourceValues(values)
        } catch { throw .noSpace }
    }

    /// One that is in use is deleted only once the keyboard has other words. At least one language always stays.
    func remove(_ language: KeyboardLanguage, _ model: SettingsModel) {
        downloaded.remove(language.id)
        wished.removeAll { $0 == language.id }
        let chosen = wanted ?? model.settings.languages, left = chosen.filter { $0 != language.id }
        if left != chosen { use(left.isEmpty ? [KeyboardLanguage.builtIn[1]] : left, model) } else { tidy(model) }
    }

    // MARK: Choosing

    /// Makes the words of these languages, and then tells the keyboard. Until then it goes on with the ones it has.
    func use(_ languages: [String], _ model: SettingsModel) {
        preparing?.cancel()
        problem = nil
        if Set(languages) == Set(KeyboardLanguage.builtIn) {
            var settings = model.settings
            (settings.languages, settings.languageFile, wanted) = (KeyboardLanguage.builtIn, nil, nil)
            model.settings = settings
            return tidy(model)
        }
        wanted = languages
        // Its own packs are read before any of them is removed.
        let packs = languages.compactMap { id in KeyboardLanguage.named(id)?.pack == nil ? nil : (id, try? Data(contentsOf: Self.file(of: id))) }
        preparing = Task {
            do throws(Problem) {
                let name = try await Self.prepare(languages, Dictionary(packs) { $1 })
                if !Task.isCancelled {
                    var settings = model.settings
                    (settings.languages, settings.languageFile, wanted) = (languages, name, nil)
                    model.settings = settings
                }
            } catch {
                // What was to be removed is still in use.
                if !Task.isCancelled { (problem, wanted, downloaded) = (error, nil, Self.packsHere()) }
            }
            tidy(model)
        }
    }

    /// When the app starts. After an update its words may be new, and what was made of the old ones is made again. On a new phone the settings
    /// are there and the downloads aren't.
    func refresh(_ model: SettingsModel) {
        guard !isPreparing else { return }
        for language in wished.compactMap(KeyboardLanguage.named) where tasks[language.id] == nil {
            if !isHere(language) { download(language, model, uses: true) } else if useWished(language.id, model) { return }
        }
        guard !model.settings.hasBuiltInLanguages else { return tidy(model) }
        let missing = model.settings.languages.compactMap(KeyboardLanguage.named).filter { !isHere($0) }
        guard missing.isEmpty else { return missing.forEach { download($0, model) } }
        let name = Self.name(of: model.settings.languages)
        let isThere = LanguageWords.folder.map { FileManager.default.fileExists(atPath: $0.appending(path: name).path) } ?? false
        if model.settings.languageFile != name || !isThere { use(model.settings.languages, model) } else { tidy(model) }
    }

    /// Changes with everything the file is made of.
    private nonisolated static func name(of languages: [String]) -> String {
        let parts = languages.map { KeyboardLanguage.named($0)?.pack?.sha256.prefix(8).description ?? builtInStamp }
        return languages.joined(separator: "+") + "-" + parts.joined(separator: "-") + "-1.words"
    }

    /// The words that come with the keyboard lie inside it.
    private nonisolated static let builtIn: URL? = {
        guard let folder = Bundle.main.builtInPlugInsURL, let all = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return nil }
        return all.map { $0.appending(path: "KeyboardModel_KeyboardWords.bundle") }.first { FileManager.default.fileExists(atPath: $0.path) }
    }()

    private nonisolated static let builtInStamp: String = {
        guard let data = builtIn.flatMap({ try? Data(contentsOf: $0.appending(path: "words.lexicon"), options: .alwaysMapped) }) else { return "" }
        return SHA256.hash(data: data).prefix(4).map { String(format: "%02x", $0) }.joined()
    }()

    @concurrent private static func prepare(_ languages: [String], _ packs: [String: Data?]) async throws(Problem) -> String {
        guard let folder = LanguageWords.folder else { throw .noFolder }
        let own = builtIn.flatMap { LanguageWords(in: $0) }
        var sources: [JoinedWords.Source] = []
        for id in languages {
            let words = packs[id].map { pack in
                pack.flatMap { try? ($0 as NSData).decompressed(using: .zlib) as Data }.flatMap { LanguageWords($0, languages: [id]) }
            } ?? own
            guard let source = words.flatMap({ JoinedWords.Source(id, in: $0.pairs) }) else { throw .damaged }
            sources.append(source)
        }
        let (data, name) = (LanguageWords.file(JoinedWords(sources)), name(of: languages))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var url = folder.appending(path: name)
            // The keyboard also reads it while the phone is locked.
            try data.write(to: url, options: [.atomic, .noFileProtection])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
        } catch { throw .noSpace }
        return name
    }

    /// Deletes what neither the keyboard uses nor anybody waits for. A keyboard that is open goes on reading the old words, which are gone once it
    /// closes them.
    private func tidy(_ model: SettingsModel) {
        let used = Set(model.settings.languages + (wanted ?? [])).union(downloaded).union(tasks.keys)
        Self.delete(in: Self.folder, but: used.map { Self.file(of: $0).lastPathComponent })
        if let folder = LanguageWords.folder { Self.delete(in: folder, but: [model.settings.languageFile, wanted.map(Self.name)].compactMap(\.self)) }
    }

    private static func delete(in folder: URL, but kept: [String]) {
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where !kept.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}
