import Foundation

/// Empty files that say how far a start got. They are there at once, where the health file comes a moment later: a keyboard that ends while it starts
/// has no such moment.
public struct Crumbs: Sendable {
    /// What is left of a start that never finished.
    public struct Found: Hashable, Sendable {
        public var date: Date
        /// Our code had begun. Without that iOS ended the keyboard, or something of its own did.
        public var isOurs: Bool
        var url: URL
    }

    private let folder: URL
    private let process: Int32

    public init(folder: URL = .libraryDirectory, process: Int32 = getpid()) { (self.folder, self.process) = (folder, process) }

    /// `Begin.c` makes this one.
    private var start: URL { folder.appending(path: "start-\(process)") }
    private var begun: URL { folder.appending(path: "begun-\(process)") }

    /// Our own code runs, or runs again to show the keyboard.
    public func begin() {
        if rename(start.path, begun.path) != 0 { FileManager.default.createFile(atPath: begun.path, contents: nil) }
    }

    public func finish() { for file in [start, begun] { unlink(file.path) } }

    /// Those of other processes.
    public func others() -> [Found] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.compactMap { url in
            let name = url.lastPathComponent
            guard name.hasPrefix("start-") || name.hasPrefix("begun-"), !name.hasSuffix("-\(process)"),
                let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            else { return nil }
            return Found(date: date, isOurs: name.hasPrefix("begun-"), url: url)
        }
    }

    /// - Parameter found: what was there a while ago. A keyboard that was only slow has taken its own away since.
    /// - Returns: those that are left. They are only found once.
    public func settle(_ found: [Found]) -> [Found] {
        let left = found.filter(Set(others()).contains)
        for crumb in left { unlink(crumb.url.path) }
        return left
    }
}
