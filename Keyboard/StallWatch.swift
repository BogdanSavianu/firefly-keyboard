import Foundation
import Synchronization

/// Notices when the main thread doesn't answer: the keys are dead then, or the panel stays empty, and iOS says nothing. It writes while the keyboard
/// still hangs, as there may be no later.
nonisolated final class StallWatch: Sendable {
    private struct State {
        var timer: (any DispatchSourceTimer)?
        var asked = false
        var waited = 0.0
        var last = 0.0
        var began = Date.distantPast
    }

    private let state = Mutex(State())
    private let queue = DispatchQueue(label: "dev.savianu.keyboard.stalls", qos: .utility)
    /// Twice a second, only while a keyboard is there.
    private static let step = 0.5
    /// Shorter ones are the start of an app on a busy phone.
    private static let least = 1.0
    private let report: @Sendable (_ began: Date, _ seconds: Double) -> Void

    init(report: @escaping @Sendable (_ began: Date, _ seconds: Double) -> Void) { self.report = report }

    func start() {
        state.withLock { state in
            guard state.timer == nil else { return }
            (state.asked, state.waited, state.last) = (false, 0, 0)
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now(), repeating: Self.step, leeway: .milliseconds(50))
            timer.setEventHandler { [weak self] in self?.look() }
            timer.resume()
            state.timer = timer
        }
    }

    func stop() {
        state.withLock { state in
            state.timer?.cancel()
            state.timer = nil
        }
    }

    private func look() {
        let now = ProcessInfo.processInfo.systemUptime
        let (asks, stall) = state.withLock { state -> (Bool, (Date, Double)?) in
            let gap = state.last > 0 ? now - state.last : 0
            state.last = now
            guard state.asked else {
                (state.asked, state.waited, state.began) = (true, 0, .now)
                return (true, nil)
            }
            // All of us stood still, as iOS lets a hidden keyboard do.
            state.waited += gap < 3 * Self.step ? gap : 0
            return (false, state.waited >= Self.least ? (state.began, state.waited) : nil)
        }
        if let stall { report(stall.0, stall.1) }
        guard asks else { return }
        DispatchQueue.main.async { [self] in state.withLock { $0.asked = false } }
    }
}
