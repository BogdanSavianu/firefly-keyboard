import KeyboardModel
import UIKit

/// Columns of small blocks that move with a voice, as on old music players.
final class BlocksView: UIView {
    /// In points.
    struct Size: Equatable {
        var columns: Int, rows: Int
        var block: CGSize, step: CGSize
        var radius: Double

        static let bar = Size(columns: 13, rows: 7, block: CGSize(width: 4.9, height: 2.7), step: CGSize(width: 6.8, height: 3.9), radius: 0.9)
        /// In a key.
        static let key = Size(columns: 7, rows: 5, block: CGSize(width: 3.6, height: 2.4), step: CGSize(width: 5, height: 3.3), radius: 0.8)

        var whole: CGSize { CGSize(width: Double(columns) * step.width - (step.width - block.width), height: Double(rows) * step.height - (step.height - block.height)) }
    }

    let size: Size
    private var blocks: Blocks
    private var bands: VoiceBands
    /// What was heard and is not a whole piece yet.
    private var rest: [Int16] = []
    private var columns: [[CALayer]] = []
    private var link: CADisplayLink?
    private var last = 0.0
    var stage = Dictation.Stage.off { didSet { if oldValue.isWaiting, stage.isOn { run() } } }
    /// The app shows it without a microphone.
    var isExample = false
    private var time = 0.0

    init(_ size: Size) {
        (self.size, blocks, bands) = (size, Blocks(count: size.columns), VoiceBands(count: size.columns))
        super.init(frame: CGRect(origin: .zero, size: size.whole))
        isUserInteractionEnabled = false
        for column in 0..<size.columns {
            columns.append((0..<size.rows).map { row in
                let block = CALayer()
                block.frame = CGRect(
                    origin: CGPoint(x: Double(column) * size.step.width, y: size.whole.height - Double(row) * size.step.height - size.block.height), size: size.block)
                block.cornerRadius = size.radius
                layer.addSublayer(block)
                return block
            })
        }
        draw()
    }

    required init?(coder: NSCoder) { nil }

    func color(_ colors: [Tint]) {
        for (column, color) in zip(columns, colors) { for block in column { block.backgroundColor = color.cg } }
    }

    func hear(_ sound: [Int16]) {
        rest += sound
        while rest.count >= VoiceBands.size {
            blocks.hear(bands.hear(rest[..<VoiceBands.size]))
            rest.removeFirst(VoiceBands.size)
        }
    }

    /// What is seen, for tests.
    var levels: [Double] { blocks.levels }

    func run() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        last = CACurrentMediaTime()
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// The link holds on to this view as long as it runs.
    func stop() {
        link?.invalidate()
        link = nil
    }

    override func willMove(toWindow window: UIWindow?) {
        super.willMove(toWindow: window)
        if window == nil { stop() }
    }

    @objc private func tick(_ link: CADisplayLink) {
        step(min(link.targetTimestamp - last, 0.05))
        last = link.targetTimestamp
        if stage.isWaiting, blocks.isAtRest { stop() }
    }

    var isRunning: Bool { link != nil }

    func step(_ seconds: Double) {
        guard seconds > 0 else { return }
        time += seconds
        if isExample { blocks.show(Blocks.example(at: time, count: size.columns)) }
        blocks.step(seconds, stage: isExample ? .listening : stage, isStill: UIAccessibility.isReduceMotionEnabled)
        draw()
    }

    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (at, column) in columns.enumerated() {
            for (row, block) in column.enumerated() {
                let light = Float(blocks.light(column: at, row: row, of: size.rows))
                if abs(block.opacity - light) > 0.004 { block.opacity = light }
            }
        }
        CATransaction.commit()
    }
}
