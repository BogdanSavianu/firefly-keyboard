import KeyboardCore
import KeyboardModel
import Testing
import UIKit

@testable import KeyboardViews

extension ViewTests {
    /// Speaking as it is seen and touched. The microphone and the model are the keyboard's, and not here.
    @MainActor @Suite struct DictationViewTests {
        private enum Place: CaseIterable { case beside, tool, key }

        private static func show(_ place: Place, _ field: Field = Field(), look: String = "night", width: Double = 452, tools: [KeyTool]? = nil, holes: Bool = true) -> (UIWindow, KeyboardView) {
            ViewTests.show(field, width: width, words: true) {
                $0.wear(look)
                if holes { $0.style[holesInDark: true] = true }
                $0.style.beside = place == .beside ? .microphone : .nothing
                $0.showsTools = place != .beside
                $0.tools = tools ?? [.calculator, .clipboard, .undo, .dictation, .left, .right, .close]
                $0.suggests = place != .key
            }
        }

        private static func tap(_ at: CGPoint, in view: KeyboardView) {
            let target = view.hitTest(at, with: nil)
            let finger = Finger()
            finger.at = target.map { view.convert(at, to: $0) } ?? at
            target?.touchesBegan([finger], with: nil)
            target?.touchesEnded([finger], with: nil)
        }

        @Test func aTapOnTheMicrophoneAsks() throws {
            for place in Place.allCases {
                let field = Field()
                let (window, view) = Self.show(place, field)
                var asked: [KeyTool] = []
                view.board.asks = { asked.append($0) }
                if place == .beside {
                    let microphone = try #require(view.microphone)
                    Self.tap(CGPoint(x: microphone.frame.midX, y: view.barHeight / 2), in: view)
                    #expect(view.bar.slots.allSatisfy { $0.frame.maxX <= microphone.frame.minX }, "the words make room")
                    // Thumbs land a little high: its lower edge is the letters'.
                    #expect(view.hitTest(CGPoint(x: microphone.frame.midX, y: view.barHeight - 1), with: nil) === view)
                } else {
                    #expect(view.microphone == nil)
                    ViewTests.tap("dictation tool", in: view)
                }
                #expect(asked == [.dictation] && field.text.isEmpty)
                window.isHidden = true
            }
        }

        /// Any tap but the one on the cross says that all was said, and no key types meanwhile.
        @Test func tapsFinishOrCancel() throws {
            for place in Place.allCases {
                for width in [452.0, 669, 801] {
                    let field = Field()
                    let (window, view) = Self.show(place, field, width: width)
                    var (finished, cancelled) = (0, 0)
                    view.finishDictation = { finished += 1 }
                    view.cancelDictation = { cancelled += 1 }
                    let q = ViewTests.middle("q", in: view)
                    view.dictation = .opening
                    view.layoutIfNeeded()
                    let stage = try #require(view.dictationStage), laid = try #require(stage.place)
                    #expect(laid.isInKey == (place == .key) && view.bar.stepsAside && laid.area.contains(laid.cross))
                    #expect(laid.sharp.count == [.beside: 0, .tool: 1, .key: 2][place])
                    for y in stride(from: 1.0, to: view.bounds.height, by: 9) {
                        for x in stride(from: 1.0, to: width, by: 11) { #expect(view.hitTest(CGPoint(x: x, y: y), with: nil) === stage) }
                    }
                    Self.tap(q, in: view)
                    #expect((finished, cancelled) == (1, 0))
                    Self.tap(laid.cross, in: view)
                    #expect((finished, cancelled) == (1, 1))
                    // The microphone again.
                    Self.tap(place == .beside ? CGPoint(x: width - 30, y: 20) : ViewTests.middle("dictation tool", in: view), in: view)
                    #expect((finished, cancelled) == (2, 1) && field.text.isEmpty)
                    view.dictation = .writing
                    #expect(view.accessibilityElements?.first as? DictationStage === stage && stage.accessibilityElements?.count == 1)
                    // Then the keys are there at once.
                    view.dictation = .off
                    Self.tap(q, in: view)
                    #expect(field.text == "q" && !view.bar.stepsAside)
                    window.isHidden = true
                }
            }
        }

        /// Nothing could write it: a tap tries again, the cross lets it go, and the words over the letters fit and can be read.
        @Test func anotherTryIsATap() throws {
            for look in Style.made.map(\.id) {
                for (place, width) in [(Place.beside, 320.0), (.key, 452), (.tool, 801)] {
                    let field = Field()
                    let (window, view) = Self.show(place, field, look: look, width: width, holes: look == "night")
                    var (again, cancelled) = (0, 0)
                    view.finishDictation = { again += 1 }
                    view.cancelDictation = { cancelled += 1 }
                    view.dictation = .listening
                    view.layoutIfNeeded()
                    let stage = try #require(view.dictationStage), laid = try #require(stage.place)
                    let label = try #require(stage.subviews.compactMap { $0 as? UILabel }.first)
                    #expect(label.alpha == 0)
                    view.dictation = .writing
                    for problem in Dictation.Problem.allCases {
                        view.dictation = .waiting(problem)
                        #expect(label.alpha == 1 && label.text?.hasPrefix(problem.title) == true)
                        // Beside the cross, in the bar if there is one.
                        #expect(!label.frame.intersects(CGRect(x: laid.cross.x - 14, y: laid.cross.y - 14, width: 28, height: 28)), "\(look) \(width) \(problem)")
                        if laid.isInKey { #expect(laid.plate.contains(label.frame)) } else { #expect(label.frame.minY >= 1 && label.frame.maxY <= laid.plate.minY && stage.blocks.alpha == 0) }
                        #expect(label.sizeThatFits(CGSize(width: 1000, height: 1000)).width <= label.bounds.width)
                    }
                    #expect(laid.letters.contrast(with: laid.ground) >= 4.5, "\(look)")
                    // As it is seen: a label without a ground was once drawn on black.
                    label.layer.removeAllAnimations()
                    let (width, height) = (Int(label.bounds.width), Int(label.bounds.height))
                    var dots = [UInt8](repeating: 0, count: width * height * 4)
                    dots.withUnsafeMutableBytes {
                        let page = CGContext(data: $0.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                        page.map { label.layer.render(in: $0) }
                    }
                    let middleOfTheEdge = (height / 2 * width + 2) * 4
                    #expect((dots[middleOfTheEdge + 3] == 0) == !laid.isInKey, "\(look)")
                    #expect(stage.accessibilityElements?.count == 2)
                    Self.tap(ViewTests.middle("g", in: view), in: view)
                    Self.tap(laid.cross, in: view)
                    #expect((again, cancelled) == (1, 1) && field.text.isEmpty)
                    // Nothing moves while it waits, and it does again after that.
                    for _ in 0..<60 where stage.blocks.isRunning { RunLoop.main.run(until: .now + 0.05) }
                    #expect(!stage.blocks.isRunning)
                    view.dictation = .writing
                    #expect(label.alpha == 0 && stage.blocks.alpha == 1 && stage.blocks.isRunning)
                    window.isHidden = true
                }
            }
        }

        /// The cross never lies on the blocks, whatever the look and however few tools there are.
        @Test func allHasItsPlace() throws {
            for look in Style.made.map(\.id) {
                for (place, tools) in [(Place.beside, nil), (.tool, nil), (.key, nil), (.key, [KeyTool.dictation]), (.key, [.dictation, .close]), (.tool, [.dictation])] as [(Place, [KeyTool]?)] {
                    let (window, view) = Self.show(place, look: look, tools: tools, holes: look == "night")
                    view.dictation = .listening
                    view.layoutIfNeeded()
                    let laid = try #require(view.dictationStage?.place, "\(look) \(place)")
                    let size = laid.isInKey ? BlocksView.Size.key.whole : BlocksView.Size.bar.whole
                    let blocks = CGRect(x: laid.blocks.x - size.width / 2, y: laid.blocks.y - size.height * laid.share / 2, width: size.width, height: size.height * laid.share)
                    #expect(!blocks.intersects(CGRect(x: laid.cross.x - 14, y: laid.cross.y - 14, width: 28, height: 28)))
                    #expect(view.bounds.contains(blocks) && blocks.minY >= 1)
                    if !laid.isInKey { #expect(blocks.maxY <= laid.plate.minY && abs(laid.blocks.x - view.bounds.midX) < 0.5) }
                    #expect(laid.colors.count == (laid.isInKey ? 7 : 13))
                    window.isHidden = true
                }
            }
        }

        /// Its colors are the light's, then the letters' where the light is off, then whatever was chosen.
        @Test func blocksTakeTheChosenColors() throws {
            let (window, view) = Self.show(.beside)
            view.dictation = .listening
            func colors() throws -> [Tint] { try #require(view.dictationStage?.place).colors }
            let rainbow = try colors()
            #expect(Set(rainbow).count > 8)
            view.board.settings.style.light.palette = .ocean
            view.layoutIfNeeded()
            let ocean = try colors()
            #expect(ocean != rainbow)
            view.board.settings.dictation.colors = .palette
            #expect(try colors() == rainbow)
            view.board.settings.dictation.colors = .light
            (view.board.settings.style.light.press, view.board.settings.style.light.background) = (.off, .off)
            #expect(try Set(colors()).count == 1)
            window.isHidden = true
        }

        /// A tap that was meant to end it comes just after it ended by itself. Below it may be return.
        @Test func aLateTapPressesNothing() async throws {
            let (window, view) = Self.show(.beside)
            let place = CGPoint(x: view.bounds.midX, y: view.bounds.maxY - 80)
            view.dictation = .listening
            view.dictation = .off
            #expect(view.hitTest(place, with: nil) is DictationStage)
            try await Task.sleep(for: .milliseconds(700))
            #expect(!(view.hitTest(place, with: nil) is DictationStage) && view.dictationStage == nil)
            // Who ended it with a finger types on at once.
            view.dictation = .listening
            view.finishDictation = { [weak view] in view?.dictation = .off }
            let finish = try #require(view.dictationStage?.accessibilityElements?.first as? UIAccessibilityElement)
            #expect(finish.accessibilityActivate())
            #expect(!(view.hitTest(place, with: nil) is DictationStage))
            window.isHidden = true
        }

        @Test func blocksMoveWithTheVoiceAndGo() async throws {
            let (window, view) = Self.show(.beside)
            view.dictation = .listening
            let stage = try #require(view.dictationStage)
            let voice = (0..<4096).map { Int16(9000 * sin(Double($0) / 5)) }
            view.hear(voice)
            for _ in 0..<6 { stage.blocks.step(1 / 60) }
            #expect(stage.blocks.levels.max()! > 0.5)
            view.dictation = .off
            try await Task.sleep(for: .milliseconds(500))
            #expect(view.dictationStage == nil && stage.superview == nil)
            // Again, and the keyboard goes away in the middle of it.
            view.dictation = .listening
            #expect(view.openParts.contains(.dictation))
            view.leave()
            #expect(view.dictationStage == nil && !view.dictation.isOn && !view.board.isListening)
            window.isHidden = true
        }

        /// In the app it is asked for before the keyboard has a size.
        @Test func theExampleComesWithTheKeyboard() async throws {
            let (window, _) = Self.show(.beside)
            var settings = Settings()
            settings.putMicrophone(besideWords: true)
            let view = KeyboardView(document: Field(), settings: settings)
            view.showsExample = true
            window.rootViewController!.view.addSubview(view)
            view.frame = CGRect(x: 0, y: 0, width: 452, height: 280)
            view.layoutIfNeeded()
            let stage = try #require(view.dictationStage)
            #expect(stage.place != nil && stage.blocks.alpha == 1 && !stage.isUserInteractionEnabled)
            for _ in 0..<20 { stage.blocks.step(1 / 60) }
            #expect(stage.blocks.levels.max()! > 0.2)
            // Another place for the microphone while it plays.
            view.board.settings.putMicrophone(besideWords: false)
            view.board.settings.putMicrophone(onTool: true)
            view.board.settings.suggests = false
            view.layoutIfNeeded()
            #expect(stage.place?.isInKey == true && stage.blocks.size == .key)
            view.showsExample = false
            #expect(!view.dictation.isOn)
            window.isHidden = true
        }

        /// The stage goes with its display link, or it would stay for good.
        @Test func nothingIsLeftOfIt() async throws {
            weak var stage: DictationStage?
            weak var keyboard: KeyboardView?
            do {
                let (window, view) = Self.show(.tool)
                view.dictation = .listening
                (stage, keyboard) = (view.dictationStage, view)
                #expect(stage != nil)
                view.dictation = .off
                view.leave()
                view.removeFromSuperview()
                window.isHidden = true
            }
            for _ in 0..<30 where stage != nil || keyboard != nil { try await Task.sleep(for: .milliseconds(100)) }
            #expect(stage == nil && keyboard == nil)
        }

        /// A problem is said where the words are, which come back.
        @Test func problemsAreSaidInTheBar() async throws {
            let (window, view) = Self.show(.beside)
            view.tell(.noModel)
            #expect(view.bar.stepsAside && view.shownNote == Dictation.Problem.noModel.title)
            view.dictation = .opening
            #expect(view.shownNote == nil && view.bar.stepsAside)
            view.dictation = .off
            view.tell(.nothingHeard)
            try await Task.sleep(for: .seconds(2.7))
            #expect(!view.bar.stepsAside && view.shownNote == nil)
            window.isHidden = true
        }

        /// Opening the microphone takes a second or two the first time. The blocks stood still from then on.
        @Test func theBlocksMoveAfterASlowStart() throws {
            let (window, view) = Self.show(.beside)
            view.dictation = .opening
            let blocks = try #require(view.dictationStage).blocks
            for _ in 0..<90 { blocks.step(1 / 60) }
            view.dictation = .listening
            let voice = (0..<1024).map { Int16(9000 * sin(Double($0) / 9)) }
            for _ in 0..<15 {
                view.hear(voice)
                for _ in 0..<4 { blocks.step(1 / 60) }
            }
            #expect(blocks.levels.max()! > 0.5)
            window.isHidden = true
        }

        /// Without suggestions there are only the action keys to say it on.
        @Test func problemsAreSaidOnTheActionKeys() throws {
            let (window, view) = Self.show(.key)
            view.tell(.noAccess)
            let note = view.noteFrame
            #expect(view.shownNote == Dictation.Problem.noAccess.title && note.height > 20 && note.width > 300 && view.bounds.contains(note))
            // A tap on it takes it away, and doesn't press the key that nobody sees.
            Self.tap(CGPoint(x: note.minX + 20, y: note.midY), in: view)
            #expect(view.shownNote == nil && view.board.panel == nil)
            Self.tap(CGPoint(x: note.minX + 20, y: note.midY), in: view)
            #expect(view.board.panel == .calculator)
            window.isHidden = true
        }

        /// The key for it is gone, as when the phone is turned: what covers the keys still does, and can be ended.
        @Test func theKeyMayGoWhileOneSpeaks() throws {
            let (window, view) = Self.show(.key)
            view.dictation = .listening
            let stage = try #require(view.dictationStage)
            #expect(stage.place?.isInKey == true)
            view.board.settings.tools.removeAll { $0 == .dictation }
            view.frame.size.width = 669
            view.layoutIfNeeded()
            let place = try #require(stage.place)
            #expect(!place.isInKey && stage.frame == view.bounds && place.plate.contains(place.blocks) && place.area.contains(place.cross))
            #expect(view.bounds.contains(place.area))
            window.isHidden = true
        }

        @Test func aPrivateFieldHasNoMicrophone() throws {
            let (window, view) = Self.show(.beside)
            view.board.sync(InputTraits(isPrivate: true))
            view.layoutIfNeeded()
            var asked = 0
            view.board.asks = { _ in asked += 1 }
            let microphone = try #require(view.microphone)
            #expect(microphone.isPale)
            Self.tap(CGPoint(x: microphone.frame.midX, y: 20), in: view)
            #expect(asked == 0)
            window.isHidden = true
        }

        @Test func everyMicrophoneHasAPicture() {
            for one in Style.Microphone.allCases { #expect(LookPicture.microphone(one)?.cgImage?.width == 184) }
        }
    }
}
