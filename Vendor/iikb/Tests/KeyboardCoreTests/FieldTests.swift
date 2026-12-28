import Testing

@testable import KeyboardCore

/// The engine in a field whose text is selected, taken or changed for another field's. From iikb's `LineDocumentTests`.
struct FieldTests {
    @Test func leavingAFieldForOneWithTheSameEndingDropsItsTextAndUndoHistory() {
        var engine = TypingEngine()
        let line = TestDocument()
        engine.documentChanged(line)
        engine.write(.text("For your eyes only"), in: line)
        #expect(engine.canUndo)

        engine.leaveField()
        let host = TestDocument("only")
        engine.documentChanged(host)
        #expect(engine.text.before == "only")
        #expect(engine.text.owned == 0)
        #expect(!engine.canUndo)
        engine.perform(.undo, in: host)
        #expect(host.text == "only")
    }

    @Test func returnStartsANewLineAndAnEmptiedFieldStartsOver() {
        var engine = TypingEngine()
        let line = TestDocument()
        engine.documentChanged(line)
        engine.type("hey hex", in: line)
        #expect(line.text == "Hey hex", "the line capitalizes as a field asking for sentences does")
        engine.perform(.return, in: line)
        engine.type("again", in: line)
        #expect(line.text == "Hey hex\nAgain")
        engine.finishWord(in: line)
        line.clear()
        engine.documentChanged(line)
        #expect(engine.text.isEmpty)
        engine.type("more", in: line)
        #expect(line.text == "More")
    }

    @Test func theEngineTypesOverASelection() {
        var engine = TypingEngine()
        let line = TestDocument()
        engine.documentChanged(line)
        engine.type("meet at five ", in: line)
        line.select("five")
        engine.documentChanged(line)
        #expect(engine.text.selected == "five")
        engine.type("six", in: line)
        #expect(line.text == "Meet at six ")
        #expect(line.cursor == 11)
        #expect(line.selection == 0)
        #expect(engine.text.before == "Meet at six")
        #expect(engine.text.selected.isEmpty)
    }

    @Test func theEngineDeletesASelectionWithOneDelete() {
        var engine = TypingEngine()
        let line = TestDocument()
        engine.documentChanged(line)
        engine.type("call me later", in: line)
        line.select("me ")
        engine.documentChanged(line)
        engine.perform(.delete, in: line)
        #expect(line.text == "Call later")
        #expect(engine.text.before == "Call ")
        engine.perform(.delete, in: line)
        #expect(line.text == "Calllater")
        #expect(engine.documentChanged(line) == .current)
    }
}
