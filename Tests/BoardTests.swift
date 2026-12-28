import KeyboardCore
import KeyboardModel
import Testing
import UIKit

@testable import KeyboardViews

/// A case with holes for the light, and the knob beside the words.
extension ViewTests {
    @MainActor @Suite struct BoardTests {
        /// Day & Night with everything one can add to it.
        static func board(_ look: String = "night") -> Style {
            var style = Style.night
            style.mode = look == "day" ? .light : .dark
            style[holesInDark: look == "night"] = true
            (style.beside, style.light.press) = (.knob, .ring)
            return style
        }

        private static func show(_ field: Field = Field(), _ look: String = "night", width: Double = 452, words: Bool = false, _ change: @escaping (inout Settings) -> Void = { _ in }) -> (UIWindow, KeyboardView) {
            ViewTests.show(field, width: width, words: words) {
                $0.keep(board(look))
                $0.wear(look)
                change(&$0)
            }
        }

        private static func middle(of knob: KnobView) -> CGPoint { knob.convert(knob.place, to: knob.window) }

        /// From the small knob around the large one, clockwise. - Parameter turns: whole ones.
        private static func turn(_ knob: KnobView, by turns: Double) {
            let (small, large) = (middle(of: knob), knob.convert(knob.large!.middle, to: knob.window))
            let (far, begin) = (hypot(small.x - large.x, small.y - large.y), atan2(small.y - large.y, small.x - large.x))
            let finger = Finger()
            finger.at = small
            knob.touchesBegan([finger], with: nil)
            for step in 0...60 where turns != 0 {
                let angle = begin + 2 * .pi * turns * Double(step) / 60
                finger.at = CGPoint(x: large.x + cos(angle) * far, y: large.y + sin(angle) * far)
                knob.touchesMoved([finger], with: nil)
            }
            knob.touchesEnded([finger], with: nil)
        }

        /// One as in the app, on its own.
        private static func knobOfTheApp(_ size: Double = 72) -> (UIWindow, KnobView) {
            let window = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
            window.rootViewController = UIViewController()
            window.isHidden = false
            let knob = KnobView()
            knob.frame = CGRect(x: 160, y: 300, width: size, height: size)
            window.rootViewController!.view.addSubview(knob)
            knob.show(on: Tint(0x202020), light: LightSettings(), scale: 2)
            return (window, knob)
        }

        /// Both are extras: Day & Night begins without.
        @Test(arguments: ["night", "day"]) func dayAndNightBeginsWithout(_ look: String) {
            let (window, view) = ViewTests.show(Field(), width: 452) { $0.wear(look) }
            #expect(view.shownHoles == nil && view.shownKnob == nil)
            window.isHidden = true
        }

        /// The shader and the pictures each find the holes by themselves: a light beside its hole would look like a printing mistake.
        @Test(arguments: [452.0, 669, 801], ["night", "day"]) func theLightIsInTheHoles(_ width: Double, _ look: String) throws {
            let (window, view) = Self.show(Field(), look, width: width)
            defer { window.isHidden = true }
            let holes = try #require(view.shownHoles)
            let middles = holes.parts.flatMap { holes.middles(in: $0) }
            #expect(middles.count > 1200)
            #expect(Set(middles.map { "\($0.x) \($0.y)" }).count == middles.count, "none is drawn twice")
            // No other one is a hole, and none is missing between the parts.
            #expect(holes.middles(in: CGRect(origin: .zero, size: holes.size)).count == middles.count)
            let inside = holes.plate.insetBy(dx: holes.plateRadius * 0.3, dy: holes.plateRadius * 0.3)
            #expect(middles.allSatisfy { !inside.contains($0) && CGRect(origin: .zero, size: holes.size).insetBy(dx: 3, dy: 3).contains($0) })
            let picture = try #require(view.light(pressed: "g", age: 0.45))
            let (wide, high) = (picture.width, picture.height)
            var dots = [UInt8](repeating: 0, count: wide * high * 4)
            CGContext(
                data: &dots, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpace(name: CGColorSpace.displayP3)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(picture, in: CGRect(x: 0, y: 0, width: wide, height: high))
            let scale = Double(wide) / holes.size.width
            func amount(_ point: CGPoint) -> Int {
                let (x, y) = (Int(point.x * scale), Int(point.y * scale))
                return x >= 0 && y >= 0 && x < wide && y < high ? Int(dots[(y * wide + x) * 4 + 3]) : 0
            }
            let lit = middles.filter { amount($0) > 60 }
            #expect(lit.count > middles.count / 2, "\(lit.count) of \(middles.count)")
            for middle in lit {
                // Halfway to the next one there is only what lies on the metal.
                #expect(amount(CGPoint(x: middle.x + Holes.pitch.width / 2, y: middle.y)) < amount(middle) / 2)
            }
        }

        /// The current goes on for some seconds after the last key, then everything is dark, and the pictures are let go of.
        @Test func theHolesGoDark() throws {
            let field = LightField(Self.board().light, on: Self.show().1.board.grid, lamps: [(20, -20), (300, -20)])
            let press = [Press(key: 5, time: 10, phase: 0)]
            #expect(field.beside(press, at: 11.5, background: 0).contains { $0.w > 0.02 })
            #expect(field.beside(press, at: 10 + field.pressDuration, background: 0).allSatisfy { $0.w < 0.001 })
            #expect(field.pressDuration < 8)
            #expect(field.light(press, at: 11.5, background: 0).allSatisfy { $0.w == 0 }, "the keys are as they are without holes")
        }

        /// Holes without light: the keys glow as before, nothing beside them does, and the words stay while the knob turns.
        @Test(arguments: ["night", "day"]) func theHolesCanStayDark(_ look: String) throws {
            func picture(lit: Bool, pressed: Bool) throws -> (whole: Data, above: Data) {
                let (window, view) = Self.show(Field(), look) {
                    var style = Self.board(look)
                    style.housing?.lightsHoles = lit
                    $0.keep(style)
                }
                defer { window.isHidden = true }
                #expect(view.shownHoles != nil)
                let picture = try #require(view.picture(pressed: pressed ? ["t"] : [], age: 0.35, scale: 2))
                let above = try #require(picture.cgImage?.cropping(to: CGRect(x: 0, y: 0, width: 904, height: 2 * Int(view.keysTop) - 8)))
                if !lit {
                    Self.turn(try #require(view.shownKnob), by: 0.2)
                    #expect(!view.bar.stepsAside && !view.lightIsPlaying)
                }
                return (try #require(picture.pngData()), try #require(UIImage(cgImage: above).pngData()))
            }
            let (still, dark) = try (picture(lit: false, pressed: false), picture(lit: false, pressed: true))
            #expect(still.above == dark.above && still.whole != dark.whole)
            #expect(try picture(lit: true, pressed: true).above != dark.above)
        }

        /// A word is read on metal, not on lights.
        @Test func theHolesCloseBehindAWord() async throws {
            let (window, view) = Self.show(words: true)
            for letter in ["s", "t"] { ViewTests.tap(letter, in: view) }
            try await Task.sleep(for: .milliseconds(200))
            for slot in view.bar.slots {
                let word = try #require(slot.suggestion?.text)
                let wide = NSString(string: word).size(withAttributes: [.font: UIFont.systemFont(ofSize: view.board.metrics.labelSize + 1)]).width
                #expect(slot.closedWidth > min(wide, slot.bounds.width - 10) + 18, "\(word)")
            }
            view.bar.show([], theme: Theme(.night), metrics: view.board.metrics)
            #expect(view.bar.slots.allSatisfy { $0.closedWidth == 0 })
            window.isHidden = true
        }

        /// While the knob turns nobody sees the words, so a finger there picks none. When they are back, it does.
        @Test func aWordThatSteppedAsideIsNotPicked() async throws {
            let field = Field()
            let (window, view) = Self.show(field, words: true)
            for letter in ["s", "t"] { ViewTests.tap(letter, in: view) }
            try await Task.sleep(for: .milliseconds(200))
            let slot = try #require(view.bar.slots.first { $0.choice != nil })
            func pick() {
                let finger = Finger()
                finger.at = CGPoint(x: slot.frame.midX, y: slot.frame.midY)
                view.bar.touchesBegan([finger], with: nil)
                view.bar.touchesEnded([finger], with: nil)
            }
            Self.turn(try #require(view.shownKnob), by: 0.2)
            pick()
            #expect(field.text == "st")
            view.bar.stepsAside = false
            pick()
            #expect(field.text != "st")
            window.isHidden = true
        }

        /// While a panel or the search is above the keys there are no holes under it, and none at all under the emoji.
        @Test func somethingElseAboveTheKeysClosesThem() throws {
            let (window, view) = Self.show()
            #expect(view.shownHoles?.isOpenAbove == true)
            ViewTests.tap("calculator tool", in: view)
            #expect(try !#require(view.shownHoles).isOpenAbove && view.shownKnob?.isHidden == true)
            view.board.open(nil)
            #expect(view.shownHoles?.isOpenAbove == true && view.shownKnob?.isHidden == false)
            view.board.showsEmoji = true
            #expect(view.shownHoles == nil)
            view.board.showsEmoji = false
            #expect(view.shownHoles != nil)
            window.isHidden = true
        }

        @Test(arguments: [452.0, 669, 801]) func theKnobTurnsAndTypesNothing(_ width: Double) throws {
            let field = Field()
            let (window, view) = Self.show(field, width: width)
            defer { window.isHidden = true }
            let knob = try #require(view.shownKnob)
            var last = 0.0
            let turned = knob.turned
            knob.turned = { last = $0; turned($0, $1) }
            #expect(view.hitTest(CGPoint(x: knob.frame.midX, y: view.barHeight / 2), with: nil) === knob)
            #expect(view.bar.slots.allSatisfy { $0.frame.maxX <= knob.frame.minX }, "the words make room")
            // The keys under it keep the bar's lower edge, as they do under a word.
            #expect(view.hitTest(CGPoint(x: knob.frame.midX, y: view.barHeight - 1), with: nil) === view)
            let begin = knob.level
            Self.turn(knob, by: 0.2)
            #expect(knob.level > begin + 0.2 && last == knob.level, "clockwise is louder")
            #expect(view.bar.stepsAside)
            Self.turn(knob, by: -1.2)
            #expect(knob.level == 0)
            Self.turn(knob, by: 1.2)
            #expect(knob.level == 1)
            // A tap turns it off, and back to where it was.
            Self.turn(knob, by: -0.35)
            let set = knob.level
            #expect(set > 0.3 && set < 0.8)
            Self.turn(knob, by: 0)
            #expect(knob.level == 0 && last == 0)
            Self.turn(knob, by: 0)
            #expect(knob.level == set && last == set)
            #expect(field.text == "")
            // Keys are typed while a finger holds it.
            let finger = Finger()
            knob.touchesBegan([finger], with: nil)
            ViewTests.tap("g", in: view)
            #expect(field.text == "g")
            // Every other look has none.
            view.board.settings.wear("taffy")
            view.setNeedsLayout()
            view.layoutIfNeeded()
            #expect(view.shownKnob == nil && view.shownHoles == nil)
        }

        /// Held, it is larger and away from the edge. A finger that lands on the small one goes around the large one: clockwise is louder.
        @Test(arguments: [452.0, 669, 801]) func aFingerGoesAroundTheLargeKnob(_ width: Double) throws {
            let (window, view) = Self.show(width: width)
            defer { window.isHidden = true }
            let knob = try #require(view.shownKnob)
            let large = try #require(knob.large)
            let middle = knob.convert(large.middle, to: knob.window)
            let small = Self.middle(of: knob)
            let distance = hypot(small.x - middle.x, small.y - middle.y)
            let finger = Finger()
            // From where it is to anywhere around it, the finger stays on the keyboard.
            #expect(large.middle.x + knob.frame.minX + distance < width && large.middle.y + distance < view.bounds.height)
            /// By half turns, clockwise, from the small knob on.
            func go(_ turns: Double) {
                func place(_ share: Double) -> CGPoint {
                    let angle = (-0.25 + turns * share) * .pi
                    return CGPoint(x: middle.x + cos(angle) * distance, y: middle.y + sin(angle) * distance)
                }
                finger.at = place(0)
                knob.touchesBegan([finger], with: nil)
                #expect(view.knobStage == nil || !knob.isLarge)
                for step in 1...90 {
                    finger.at = place(Double(step) / 90)
                    knob.touchesMoved([finger], with: nil)
                }
                #expect(knob.isLarge && view.knobStage?.knob.level == knob.level)
                knob.touchesEnded([finger], with: nil)
                #expect(!knob.isLarge)
            }
            // The finger can do it all, from silent to the loudest, in one go.
            knob.turn(to: 0)
            go(1.6)
            #expect(knob.level == 1)
            go(-0.5)
            #expect(knob.level < 0.75 && knob.level > 0.6, "\(knob.level)")
            go(0.3)
            #expect(knob.level < 0.97 && knob.level > 0.78, "\(knob.level)")
        }

        /// Nobody sees where the knob's middle is under a finger. Circles of any size and place, a little crooked, flat or uneven, held first or not:
        /// going round and round clockwise reaches the loudest and stays there, and the other way silence.
        @Test(arguments: ["at once", "held first", "in the app"]) func circlesTurnTheKnobWhereverTheyAre(_ kind: String) async throws {
            let isHeld = kind == "held first"
            let (window, view) = Self.show()
            let (other, own) = Self.knobOfTheApp()
            defer { (window.isHidden, other.isHidden) = (true, true) }
            let knob = kind == "in the app" ? own : try #require(view.shownKnob)
            let small = Self.middle(of: knob)
            var chance = Dice(seed: 11)
            var (worst, wrong, count, jump) = (0.0, 0.0, 0, 0.0)
            for number in 0..<(isHeld ? 48 : 400) {
                let isUp = number % 2 == 0
                let (radius, flat, lean) = (Double.random(in: 16...(knob === own ? 45 : 85), using: &chance), Double.random(in: 0.65...1, using: &chance), Double.random(in: 0...Double.pi, using: &chance))
                let (start, uneven) = (Double.random(in: 0...(2 * .pi), using: &chance), Double.random(in: 0...0.4, using: &chance))
                let drift = CGVector(dx: Double.random(in: -12...12, using: &chance), dy: Double.random(in: -12...12, using: &chance))
                func place(_ turns: Double) -> CGPoint {
                    let angle = start + (isUp ? 1 : -1) * (2 * .pi * turns + uneven * sin(2 * .pi * turns))
                    let (u, v) = (radius * cos(angle), radius * flat * sin(angle))
                    let (dx, dy) = (u * cos(lean) - v * sin(lean) + drift.dx * turns, u * sin(lean) + v * cos(lean) + drift.dy * turns)
                    return CGPoint(x: dx, y: dy)
                }
                let begin = place(0), finger = Finger()
                func put(_ turns: Double) {
                    let at = place(turns)
                    finger.at = CGPoint(x: small.x + at.x - begin.x + .random(in: -0.6...0.6, using: &chance), y: small.y + at.y - begin.y + .random(in: -0.6...0.6, using: &chance))
                }
                knob.turn(to: isUp ? 0 : 1)
                put(0)
                knob.touchesBegan([finger], with: nil)
                if isHeld { try await Task.sleep(for: .milliseconds(230)) }
                var (most, back) = (knob.level, 0.0)
                for step in 1...180 {
                    put(Double(step) / 90)
                    let old = knob.level
                    knob.touchesMoved([finger], with: nil)
                    jump = max(jump, abs(knob.level - old))
                    most = isUp ? max(most, knob.level) : min(most, knob.level)
                    back = max(back, abs(most - knob.level))
                }
                let off = isUp ? 1 - knob.level : knob.level
                #expect(off < 0.02, "circle \(number): \(knob.level), radius \(radius), flat \(flat), start \(start)")
                worst = max(worst, back)
                if back > 0.15 { wrong += 1 }
                count += 1
                knob.touchesEnded([finger], with: nil)
            }
            print("MEASURED circles, \(kind): the most one went the wrong way \(worst), \(Int(wrong)) of \(count) by more than 0.15, largest step \(jump)")
            #expect(jump < 0.09, "never a sudden loud one")
            // In the app a line turns it too, and the first piece of some circles looks like one.
            #expect(wrong / Double(count) < (knob === own ? 0.03 : 0.01))
        }

        /// Too loud: a finger that turns back is followed at once, wherever its circle is.
        @Test func aFingerThatTurnsBackIsFollowed() throws {
            let (window, view) = Self.show()
            defer { window.isHidden = true }
            let knob = try #require(view.shownKnob)
            let small = Self.middle(of: knob)
            var chance = Dice(seed: 5)
            var late: [Double] = []
            for _ in 0..<300 {
                let (radius, start) = (Double.random(in: 20...80, using: &chance), Double.random(in: 0...(2 * .pi), using: &chance))
                let (far, way) = (Double.random(in: 0.35...0.8, using: &chance) * 2 * .pi, Bool.random(using: &chance) ? 1.0 : -1)
                let finger = Finger()
                func put(_ angle: Double) {
                    let now = start + way * angle
                    finger.at = CGPoint(x: small.x + radius * (cos(now) - cos(start)), y: small.y + radius * (sin(now) - sin(start)))
                }
                knob.turn(to: 0.5 - way * 0.25)
                put(0)
                knob.touchesBegan([finger], with: nil)
                for step in 1...45 {
                    put(far * Double(step) / 45)
                    knob.touchesMoved([finger], with: nil)
                }
                let most = knob.level
                var back = 0.0
                // Where it turns at an end of the scale, there is nothing it could show.
                while abs(knob.level - most) < 0.02, back < 3 {
                    back += 0.05
                    put(far - back)
                    knob.touchesMoved([finger], with: nil)
                }
                #expect((knob.level - most) * way < 0)
                late.append(back)
                knob.touchesEnded([finger], with: nil)
            }
            late.sort()
            print("MEASURED turning back: seen after \(late[150]) radians in the middle, \(late[285]) at 95 %, at most \(late[299])")
            #expect(late[285] < 0.5)
        }

        /// A thumb's way up is bent. In the app, where lines turn the knob, it stays one, and nothing jumps.
        @Test func aBentLineInTheAppDoesNotJump() {
            let (window, knob) = Self.knobOfTheApp()
            defer { window.isHidden = true }
            let middle = Self.middle(of: knob)
            var chance = Dice(seed: 8)
            var (jump, wrong) = (0.0, 0)
            for number in 0..<400 {
                let (radius, long) = (Double.random(in: 60...130, using: &chance), Double.random(in: 50...100, using: &chance))
                let side = number % 2 == 0 ? 1.0 : -1
                let begin = CGPoint(x: middle.x + .random(in: -10...10, using: &chance), y: middle.y + .random(in: -10...10, using: &chance))
                let finger = Finger()
                finger.at = begin
                knob.turn(to: 0.3)
                knob.touchesBegan([finger], with: nil)
                for step in 1...40 {
                    // Up, and more and more to a side.
                    let angle = long / radius * Double(step) / 40
                    finger.at = CGPoint(x: begin.x + side * radius * (1 - cos(angle)), y: begin.y - radius * sin(angle))
                    let old = knob.level
                    knob.touchesMoved([finger], with: nil)
                    jump = max(jump, abs(knob.level - old))
                }
                if knob.level < 0.3 { wrong += 1 }
                knob.touchesEnded([finger], with: nil)
            }
            print("MEASURED bent lines in the app: largest step \(jump), \(wrong) of 400 went down")
            // Close to its middle a small move is a large turn.
            #expect(jump < 0.13 && wrong < 12)
        }

        /// A tap is over before it grows. Held still it grows, and nothing changes. The keyboard is back in focus after that.
        @Test func aHeldKnobGrows() async throws {
            let (window, view) = Self.show()
            defer { window.isHidden = true }
            let knob = try #require(view.shownKnob)
            let begin = knob.level
            Self.turn(knob, by: 0)
            #expect(view.knobStage == nil && knob.level == 0)
            Self.turn(knob, by: 0)
            let finger = Finger()
            finger.at = Self.middle(of: knob)
            knob.touchesBegan([finger], with: nil)
            try await Task.sleep(for: .milliseconds(400))
            #expect(knob.isLarge && view.knobStage?.superview === view)
            knob.touchesEnded([finger], with: nil)
            #expect(!knob.isLarge && knob.level == begin)
            // While it shrinks, the next touch is still for it, not for the word behind.
            #expect(view.knobStage != nil && view.hitTest(CGPoint(x: knob.frame.midX, y: view.barHeight / 2), with: nil) === knob)
            try await Task.sleep(for: .milliseconds(900))
            #expect(view.knobStage == nil && knob.alpha == 1)
            // Nor does it stay when the keyboard goes away with a finger on it.
            knob.touchesBegan([finger], with: nil)
            try await Task.sleep(for: .milliseconds(300))
            view.leave()
            #expect(view.knobStage == nil && knob.alpha == 1 && !knob.isLarge)
            // Nor when the phone is folded meanwhile.
            view.come()
            knob.touchesBegan([finger], with: nil)
            finger.at.y -= 10
            knob.touchesMoved([finger], with: nil)
            #expect(view.knobStage != nil)
            view.frame.size.width = 669
            view.layoutIfNeeded()
            #expect(view.knobStage == nil && !knob.isLarge && !knob.isHeld)
        }

        /// In the app: an amount isn't lost by a tap or by VoiceOver when it is pale, and a choice goes on by one.
        @Test func aKnobOfTheAppKeepsItsAmount() throws {
            func tap(_ knob: KnobView) {
                let finger = Finger()
                knob.touchesBegan([finger], with: nil)
                knob.touchesEnded([finger], with: nil)
            }
            let (amount, choice) = (KnobView(), KnobView(stops: 5))
            var last: Double?
            for knob in [amount, choice] { knob.turned = { level, _ in last = level } }
            amount.turn(to: 0.6)
            tap(amount)
            #expect(amount.level == 0.6 && last == nil)
            choice.turn(to: 0.25)
            tap(choice)
            #expect(choice.level == 0.5 && last == 0.5)
            choice.turn(to: 1)
            tap(choice)
            #expect(choice.level == 0)
            choice.isPale = true
            choice.accessibilityIncrement()
            #expect(choice.level == 0 && choice.accessibilityTraits.contains(.notEnabled))
        }

        /// A finger that scrolls the settings turned the knobs it went over, and one that meant to turn them scrolled. They differ in how fast they go.
        @Test func onlyAFingerThatMeansItTurnsAKnob() {
            typealias Way = KnobGrip.Way
            var chance = Dice(seed: 3)
            func near() -> Double { .random(in: -0.6...0.6, using: &chance) }
            /// - Parameters fast: its speed, in points a second; first: the share of that it lands with; soon: seconds until it has it.
            func finger(fast: Double, first: Double, soon: Double, long: Double, _ place: (Double) -> CGPoint) -> (way: Way, isKnob: Bool) {
                var (far, time) = (0.0, 0.0)
                var way = Way(from: place(0), at: 0)
                while far < long, way.meaning == .unclear {
                    time += 1 / 120
                    // One that rests, or nearly.
                    if time > 0.15 { return (way, true) }
                    far += fast * (first + (1 - first) * min(time / soon, 1)) / 120
                    let at = place(far)
                    way.add(CGPoint(x: at.x + near(), y: at.y + near()), at: time)
                }
                return (way, way.meaning == .knob)
            }
            #expect(finger(fast: 100, first: 0, soon: 0.1, long: 4) { CGPoint(x: 0, y: $0) }.way.meaning == .unclear)
            #expect(finger(fast: 900, first: 0, soon: 0.1, long: 40) { CGPoint(x: $0, y: $0 * 0.3) }.isKnob, "sideways nothing scrolls")
            var taken = 0
            for number in 0..<2000 {
                // A thumb scrolls in a bow, up or down, and leans, up to 34 degrees.
                let (radius, lean) = (Double.random(in: 170...600, using: &chance), Double.random(in: -0.6...0.6, using: &chance))
                let (side, up) = (number % 2 == 0 ? 1.0 : -1, number % 4 < 2 ? 1.0 : -1)
                let scrolls = finger(
                    fast: .random(in: 500...2500, using: &chance), first: .random(in: 0.3...0.7, using: &chance), soon: .random(in: 0.03...0.08, using: &chance), long: 60
                ) {
                    let angle = $0 / radius + lean
                    return CGPoint(x: side * radius * (cos(lean) - cos(angle)), y: up * radius * (sin(angle) - sin(lean)))
                }
                if scrolls.way.meaning != .list { taken += 1 }
            }
            var missed = 0, latest = 0.0
            for number in 0..<2000 {
                // Around it, or in a line.
                let (radius, start) = (Double.random(in: 14...60, using: &chance), Double.random(in: 0...(2 * .pi), using: &chance))
                let turn = number % 2 == 0 ? 1.0 : -1
                let turns = finger(fast: .random(in: 60...350, using: &chance), first: 0, soon: .random(in: 0.05...0.15, using: &chance), long: 60) {
                    if number % 3 == 0 { return CGPoint(x: cos(start) * $0, y: sin(start) * $0) }
                    let angle = start + turn * $0 / radius
                    return CGPoint(x: radius * cos(angle), y: radius * sin(angle))
                }
                if !turns.isKnob { missed += 1 }
                let points = turns.way.points
                latest = max(latest, hypot(points.last!.x - points[0].x, points.last!.y - points[0].y))
            }
            print("MEASURED simulated fingers: \(taken) of 2000 that scroll were taken for the knob, \(missed) of 2000 that turn it were not, clear after \(latest) points at most")
            #expect(taken < 20 && missed < 20 && latest < 20)
        }

        /// It goes as far as the finger around it, also when that isn't a perfect circle, and what the finger did before it was clear is not lost.
        @Test func aKnobOfTheAppGoesAsFarAsTheFinger() {
            let (window, knob) = Self.knobOfTheApp(92)
            defer { window.isHidden = true }
            knob.show(on: Tint(0x202020), light: LightSettings(), scale: 2, grown: 156)
            let middle = Self.middle(of: knob)
            func errors(_ reach: Double) -> [Double] {
                knob.reach = reach
                var chance = Dice(seed: 21)
                return (0..<600).map { number in
                    let (radius, start) = (Double.random(in: 22...75, using: &chance), Double.random(in: 0...(2 * .pi), using: &chance))
                    let (turn, wide, slow) = (number % 2 == 0 ? 1.0 : -1, Double.random(in: -0.15...0.15, using: &chance), Double.random(in: 0.5...1.5, using: &chance))
                    let far = Double.random(in: 0.2...0.6, using: &chance)
                    func place(_ share: Double) -> CGPoint {
                        let angle = start + turn * share * far * 1.5 * .pi
                        let now = radius * (1 + wide * sin(share * slow * .pi))
                        return CGPoint(x: middle.x + cos(angle) * now, y: middle.y + sin(angle) * now)
                    }
                    let begin = 0.5 - turn * far / 2
                    knob.turn(to: begin)
                    knob.begin(at: place(0))
                    for step in 1...60 { knob.go(to: place(Double(step) / 60)) }
                    knob.end(isTap: false)
                    return abs(knob.level - begin - turn * far)
                }.sorted()
            }
            let (before, now) = (errors(34), errors(156 * 0.4))
            print("MEASURED turning around it, how far off: \(now[300]) in the middle, \(now[570]) at 95 %; with the smaller reach \(before[300]) and \(before[570])")
            #expect(now[570] < 0.12)
            // From anywhere on it a line up or to the right is more, and down or to the left less.
            var chance = Dice(seed: 22)
            var wrong = 0
            for number in 0..<600 {
                let (far, start) = (Double.random(in: 0...45, using: &chance), Double.random(in: 0...(2 * .pi), using: &chance))
                let (lean, long, radius) = (Double.random(in: -0.25...0.25, using: &chance), Double.random(in: 40...80, using: &chance), Double.random(in: 200...600, using: &chance))
                let angle = Double(number % 4) * .pi / 2 + lean
                knob.turn(to: 0.5)
                func place(_ share: Double) -> CGPoint {
                    let (on, off) = (long * share, long * share * long * share / 2 / radius)
                    return CGPoint(x: middle.x + cos(start) * far + cos(angle) * on - sin(angle) * off, y: middle.y + sin(start) * far + sin(angle) * on + cos(angle) * off)
                }
                knob.begin(at: place(0))
                for step in 1...50 { knob.go(to: place(Double(step) / 50)) }
                knob.end(isTap: false)
                // Right, down, left, up.
                if (knob.level - 0.5) * [1.0, -1, -1, 1][number % 4] <= 0 { wrong += 1 }
            }
            print("MEASURED lines from anywhere on it: \(wrong) of 600 turned it the wrong way")
            #expect(wrong < 60)
        }

        /// One that can't be turned now says so to whoever touches it, and leaves the list to whoever scrolls.
        @Test func aPaleKnobRefuses() {
            var (opened, refused) = (0, 0)
            for isPale in [false, true] {
                for move in [CGPoint(x: 0, y: 0), CGPoint(x: 30, y: 0), CGPoint(x: 0, y: 60)] {
                    let listed = ListedKnob()
                    listed.isPale = isPale
                    (listed.opens, listed.refused) = ({ opened += 1 }, { refused += 1 })
                    let (grip, finger) = (listed.gestureRecognizers!.first!, Finger())
                    grip.touchesBegan([finger], with: UIEvent())
                    if move != .zero {
                        (finger.at, finger.time) = (move, finger.time + 0.1)
                        grip.touchesMoved([finger], with: UIEvent())
                    }
                    grip.touchesEnded([finger], with: UIEvent())
                }
            }
            #expect(opened == 2 && refused == 2)
        }

        /// The small one follows the large one that a finger turns, and must not turn that one once more.
        @Test func aKnobThatIsTurnedIsLeftAlone() {
            let (window, small) = Self.knobOfTheApp(92)
            defer { window.isHidden = true }
            let large = KnobView()
            large.frame = CGRect(x: 100, y: 300, width: 204, height: 204)
            window.rootViewController!.view.addSubview(large)
            large.show(on: Tint(0x202020), light: LightSettings(), scale: 2, room: 24)
            small.twin = large
            small.turn(to: 0.3)
            #expect(large.level == 0.3)
            large.turned = { level, _ in small.turn(to: level - 0.05) }
            let middle = Self.middle(of: large)
            func place(_ share: Double) -> CGPoint { CGPoint(x: middle.x + cos(share * .pi) * 60, y: middle.y + sin(share * .pi) * 60) }
            large.begin(at: place(0))
            for step in 1...30 { large.go(to: place(Double(step) / 60)) }
            #expect(abs(large.level - 0.3 - 1.0 / 3) < 0.05, "a quarter of the way around is a third of all of it")
            large.end(isTap: false)
        }

        @Test func aFastCircleTurnsTheLargeKnob() {
            let (window, knob) = Self.knobOfTheApp(196)
            defer { window.isHidden = true }
            let middle = Self.middle(of: knob)
            for steps in [4, 8, 16, 40, 80] {
                let finger = Finger()
                func put(_ share: Double) {
                    let angle = (0.75 + share) * .pi
                    finger.at = CGPoint(x: middle.x + 60 * cos(angle), y: middle.y + 60 * sin(angle))
                }
                knob.turn(to: 0)
                put(0)
                knob.touchesBegan([finger], with: nil)
                for step in 1...steps {
                    put(Double(step) / Double(steps))
                    knob.touchesMoved([finger], with: nil)
                }
                knob.touchesEnded([finger], with: nil)
                #expect(abs(knob.level - 2.0 / 3) < 0.12, "\(steps) steps: \(knob.level)")
            }
        }

        /// From the rim straight on, far past the knob: it goes on turning the way it began, and back.
        @Test func aFingerLeavesTheKnobInALine() {
            let (window, knob) = Self.knobOfTheApp()
            defer { window.isHidden = true }
            let middle = Self.middle(of: knob)
            let finger = Finger()
            finger.at = CGPoint(x: middle.x - 14, y: middle.y)
            knob.touchesBegan([finger], with: nil)
            func go(_ way: Double) -> Double {
                for _ in 0..<40 {
                    finger.at.y += way / 40
                    knob.touchesMoved([finger], with: nil)
                }
                return knob.level
            }
            knob.turn(to: 0.2)
            let begin = knob.level
            let near = go(-40)
            #expect(near > begin + 0.1)
            let far = go(-50)
            #expect(far > near + 0.3)
            #expect(abs(go(50) - near) < 0.05)
            knob.touchesEnded([finger], with: nil)
        }

        /// Straight up or to the right is louder wherever a finger begins, also where going around that way would make it quieter.
        @Test(arguments: [0, 0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75], [12.0, 20, 30]) func aStraightLineIsLouderFromEverySide(_ from: Double, _ distance: Double) {
            let (window, knob) = Self.knobOfTheApp()
            defer { window.isHidden = true }
            let middle = Self.middle(of: knob)
            for (way, sign) in [(CGVector(dx: 0, dy: -60), 1.0), (CGVector(dx: 60, dy: 0), 1), (CGVector(dx: 0, dy: 60), -1), (CGVector(dx: -60, dy: 0), -1)] {
                knob.turn(to: 0.5)
                let finger = Finger()
                let start = CGPoint(x: middle.x + cos(from * .pi) * distance, y: middle.y + sin(from * .pi) * distance)
                finger.at = start
                knob.touchesBegan([finger], with: nil)
                for step in 1...30 {
                    finger.at = CGPoint(x: start.x + way.dx * Double(step) / 30, y: start.y + way.dy * Double(step) / 30)
                    knob.touchesMoved([finger], with: nil)
                }
                knob.touchesEnded([finger], with: nil)
                #expect((knob.level - 0.5) * sign > 0.07, "\(way): \(knob.level)")
            }
        }

        /// The knob, its dots and what closes the holes around it stay in the metal above the keys, and leave the screw and the edge alone.
        @Test(arguments: [452.0, 669, 801], ["night", "day"]) func theKnobStaysInItsRow(_ width: Double, _ look: String) throws {
            let (window, view) = Self.show(Field(), look, width: width) { $0.style.housing?.hasScrews = true }
            defer { window.isHidden = true }
            let (knob, holes) = (try #require(view.shownKnob), try #require(view.shownHoles))
            let (middle, reach) = (view.convert(knob.place, from: knob), KnobView.ring * KnobView.share(inRow: holes.plate.minY) + 1.2)
            #expect(middle.y - reach > 4 && middle.y + reach < holes.plate.minY - 4)
            #expect(middle.x + reach < width - 20)
            let closed = view.convert(knob.closed, from: knob)
            #expect(closed.height > 2 * reach && closed.minY >= 0 && closed.maxY <= holes.plate.minY)
            let screws = view.shownScrews
            #expect(screws.count == 2)
            for screw in screws {
                let near = CGPoint(x: min(max(middle.x, screw.minX), screw.maxX), y: min(max(middle.y, screw.minY), screw.maxY))
                // What closes the holes fades out from two points around the dots on, over five more.
                #expect(hypot(near.x - middle.x, near.y - middle.y) > reach + 2, "\(screw), \(middle), \(reach)")
            }
        }

        @Test func voiceOverTurnsTheKnob() throws {
            let (window, view) = Self.show()
            let knob = try #require((view.accessibilityElements ?? []).compactMap { $0 as? KnobView }.first)
            #expect(knob.accessibilityTraits == .adjustable && knob.accessibilityLabel == "Volume")
            let begin = knob.level
            knob.accessibilityIncrement()
            #expect(knob.level > begin && knob.accessibilityValue?.contains("%") == true)
            knob.accessibilityDecrement()
            #expect(abs(knob.level - begin) < 0.001)
            #expect(knob.accessibilityActivate() && knob.level == 0)
            // The buttons at the phone's side made it louder: that is read, and one step goes on from there.
            knob.asks = { 0.8 }
            #expect(knob.accessibilityValue?.contains("80") == true)
            knob.accessibilityIncrement()
            #expect(abs(knob.level - 0.8 - 1 / 16) < 0.001)
            window.isHidden = true
        }

        /// The keyboard goes while a finger turns the knob: nothing is lit any more.
        @Test func leavingLetsGoOfTheKnob() async throws {
            let (window, view) = Self.show()
            let knob = try #require(view.shownKnob)
            let finger = Finger()
            finger.at = Self.middle(of: knob)
            knob.touchesBegan([finger], with: nil)
            finger.at.y -= 40
            for _ in 0..<2 {
                finger.at.y -= 20
                knob.touchesMoved([finger], with: nil)
            }
            view.leave()
            #expect(!knob.isHeld && !view.lightIsPlaying)
            // Nor by one that lands while it goes.
            knob.touchesBegan([finger], with: nil)
            knob.touchesEnded([finger], with: nil)
            try await Task.sleep(for: .milliseconds(100))
            #expect(!view.lightIsPlaying)
            window.isHidden = true
        }

        /// What of a board takes how long, when the keyboard opens.
        @Test func aBoardIsDrawnQuickly() throws {
            let (window, view) = Self.show()
            defer { window.isHidden = true }
            let (holes, housing) = (try #require(view.shownHoles), try #require(Self.board().housing))
            func time(_ what: () -> Void) -> String {
                let times = (0..<5).map { _ in
                    let start = CACurrentMediaTime()
                    what()
                    return CACurrentMediaTime() - start
                }
                return String(format: "%.1f", times.min()! * 1000)
            }
            var picture: CGImage?
            let metal = time { picture = Case.picture(housing, size: holes.size, around: nil, radius: holes.radius) }
            let pits = time { _ = Case.pictures(of: holes, in: housing.color, scale: 3) }
            let cover = time { _ = Case.cover(from: picture, of: holes.size, top: 0, height: 45, core: CGSize(width: 24, height: 25), soft: 11) }
            let knob = time { KnobView().show(KnobView.Place(middle: CGPoint(x: 30, y: 25), share: 1), on: housing.color, light: LightSettings(), closes: nil, scale: 3) }
            print("MEASURED a board: metal \(metal) ms, holes \(pits), one cover \(cover), knob \(knob)")
        }

        /// It points where the volume was last, from the first picture on, and at the real one a moment later, without typing anything.
        @Test func theKnobBeginsAtTheVolume() async throws {
            let start = CACurrentMediaTime()
            let real = await SystemVolume.now()
            print("MEASURED the volume is read in \(((CACurrentMediaTime() - start) * 1000).formatted(.number.precision(.fractionLength(1)))) ms: \(real)")
            SystemVolume.last = 0.8
            let (window, view) = Self.show()
            view.board.settings.style.beside = .nothing
            view.layoutIfNeeded()
            view.movesVolume = true
            view.board.settings.style.beside = .knob
            view.layoutIfNeeded()
            let knob = try #require(view.shownKnob)
            #expect(knob.level == 0.8)
            for _ in 0..<50 where abs(knob.level - real) > 0.01 { try await Task.sleep(for: .milliseconds(10)) }
            #expect(abs(knob.level - real) < 0.01 && abs(SystemVolume.last - real) < 0.01)
            window.isHidden = true
        }

        /// Apple's view for the volume is found. The simulator has no slider in it, so there the knob only turns: whether a phone gets louder
        /// only a phone can tell.
        @Test func theKnobTurnsWithoutAVolume() async throws {
            let (window, view) = Self.show()
            let before = view.subviews.count
            view.movesVolume = true
            await SystemVolume.load()
            let start = CACurrentMediaTime()
            await view.findVolume()
            print("MEASURED the volume is found in \(Int((CACurrentMediaTime() - start) * 1000) - 200) ms")
            #expect(view.subviews.count == before + 1)
            let knob = try #require(view.shownKnob)
            Self.turn(knob, by: 0.2)
            #expect(knob.level > 0.6)
            // It goes with the knob.
            view.board.settings.style.beside = .nothing
            view.setNeedsLayout()
            view.layoutIfNeeded()
            #expect(view.shownKnob == nil && view.subviews.count == before - 1)
            window.isHidden = true
        }
    }
}

/// The same numbers every time.
private struct Dice: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
