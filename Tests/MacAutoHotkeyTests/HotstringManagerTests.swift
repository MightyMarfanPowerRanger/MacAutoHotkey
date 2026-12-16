import Testing
@testable import MacAutoHotkey

/// Pure hotstring-matching semantics through handleTyped/handleMouseClick —
/// no CGEvent construction needed.
@Suite("Hotstring manager matching")
struct HotstringManagerTests {
    private func declaration(
        trigger: String,
        replacement: String = "R",
        options: HotstringOptions = []
    ) -> HotstringDeclaration {
        HotstringDeclaration(trigger: trigger, replacement: replacement, sourceLine: 0, options: options)
    }

    @Test("plain hotstring needs an ending character and clears the buffer")
    func plainNeedsEndingCharacter() {
        let recorder = FireRecorder()
        let manager = makeManager(
            [declaration(trigger: "btw", replacement: "be right back")], recordingInto: recorder)

        manager.handleTyped(text: "btw")
        #expect(recorder.fires.isEmpty)

        manager.handleTyped(text: " ")
        #expect(recorder.fires.count == 1)
        #expect(recorder.fires[0].replacement == "be right back")
        #expect(recorder.fires[0].backspaceCount == 3)

        // Buffer was cleared: the same trigger + ending char fires again.
        manager.handleTyped(text: "btw ")
        #expect(recorder.fires.count == 2)
        #expect(recorder.fires[1].backspaceCount == 3)
    }

    @Test("* auto-trigger fires immediately without an ending character")
    func autoTriggerFiresImmediately() {
        let recorder = FireRecorder()
        let manager = makeManager(
            [declaration(trigger: "btw", options: .autoTrigger)], recordingInto: recorder)

        manager.handleTyped(text: "btw")
        #expect(recorder.fires.count == 1)
        #expect(recorder.fires[0].backspaceCount == 3)
    }

    @Test("C option requires the exact case")
    func caseSensitive() {
        let recorder = FireRecorder()
        let manager = makeManager(
            [declaration(trigger: "btw", options: .caseSensitive)], recordingInto: recorder)

        manager.handleTyped(text: "BTW ")
        #expect(recorder.fires.isEmpty)

        manager.handleTyped(text: "btw ")
        #expect(recorder.fires.count == 1)
    }

    @Test("without C the trigger matches case-insensitively")
    func caseInsensitiveByDefault() {
        let recorder = FireRecorder()
        let manager = makeManager([declaration(trigger: "btw")], recordingInto: recorder)

        manager.handleTyped(text: "BTW ")
        #expect(recorder.fires.count == 1)
    }

    @Test("? option allows firing inside a word")
    func insideWord() {
        let recorder = FireRecorder()
        let manager = makeManager(
            [declaration(trigger: "btw", options: .insideWord)], recordingInto: recorder)

        manager.handleTyped(text: "xxbtw ")
        #expect(recorder.fires.count == 1)
        #expect(recorder.fires[0].backspaceCount == 3)
    }

    @Test("without ? the trigger must sit at a word boundary")
    func wordBoundaryRequired() {
        let recorder = FireRecorder()
        let manager = makeManager([declaration(trigger: "btw")], recordingInto: recorder)

        manager.handleTyped(text: "xxbtw ")
        #expect(recorder.fires.isEmpty)

        manager.handleTyped(text: "btw ")
        #expect(recorder.fires.count == 1)
    }

    @Test("O adds the ending character to the backspace count")
    func omitEndingCharBackspaceCount() {
        let recorder = FireRecorder()
        let manager = makeManager(
            [declaration(trigger: "btw", options: .omitEndingChar)], recordingInto: recorder)

        manager.handleTyped(text: "btw ")
        #expect(recorder.fires.count == 1)
        #expect(recorder.fires[0].backspaceCount == 4)
    }

    @Test("B0 never backspaces")
    func noBackspace() {
        let recorder = FireRecorder()
        let manager = makeManager(
            [declaration(trigger: "btw", options: .noBackspace)], recordingInto: recorder)

        manager.handleTyped(text: "btw ")
        #expect(recorder.fires.count == 1)
        #expect(recorder.fires[0].backspaceCount == 0)
    }

    @Test("B0 wins over O")
    func noBackspaceWinsOverOmitEndingChar() {
        let recorder = FireRecorder()
        let manager = makeManager(
            [declaration(trigger: "btw", options: [.noBackspace, .omitEndingChar])], recordingInto: recorder)

        manager.handleTyped(text: "btw ")
        #expect(recorder.fires.count == 1)
        #expect(recorder.fires[0].backspaceCount == 0)
    }

    @Test("longest matching trigger wins")
    func longestTriggerWins() {
        let recorder = FireRecorder()
        let manager = makeManager(
            [
                declaration(trigger: "bt", replacement: "short"),
                declaration(trigger: "btw", replacement: "long"),
            ],
            recordingInto: recorder)

        manager.handleTyped(text: "btw ")
        #expect(recorder.fires.count == 1)
        #expect(recorder.fires[0].replacement == "long")
        #expect(recorder.fires[0].backspaceCount == 3)
    }

    @Test("equal-length triggers: first registered wins")
    func tieGoesToFirstRegistered() {
        let recorder = FireRecorder()
        let manager = makeManager(
            [
                declaration(trigger: "btw", replacement: "first"),
                declaration(trigger: "btw", replacement: "second"),
            ],
            recordingInto: recorder)

        manager.handleTyped(text: "btw ")
        #expect(recorder.fires.count == 1)
        #expect(recorder.fires[0].replacement == "first")
    }

    @Test("apostrophe is not an ending character")
    func apostropheNotEnding() {
        let recorder = FireRecorder()
        let manager = makeManager([declaration(trigger: "btw")], recordingInto: recorder)

        manager.handleTyped(text: "btw'")
        #expect(recorder.fires.isEmpty)

        // Buffer is now "btw'": no btw suffix, so the space fires nothing.
        manager.handleTyped(text: " ")
        #expect(recorder.fires.isEmpty)
    }

    @Test("contractions don't fire their root word")
    func contractionDoesNotFire() {
        let recorder = FireRecorder()
        let manager = makeManager([declaration(trigger: "don")], recordingInto: recorder)

        manager.handleTyped(text: "don't ")
        #expect(recorder.fires.isEmpty)
    }

    @Test("full contraction trigger fires")
    func fullContractionTrigger() {
        let recorder = FireRecorder()
        let manager = makeManager([declaration(trigger: "dont")], recordingInto: recorder)

        manager.handleTyped(text: "dont ")
        #expect(recorder.fires.count == 1)
    }

    @Test("Z option: mouse click resets the buffer")
    func mouseClickResetsWithZ() {
        let recorder = FireRecorder()
        let manager = makeManager(
            [declaration(trigger: "btw", options: .resetOnMouseClick)], recordingInto: recorder)

        manager.handleTyped(text: "bt")
        manager.handleMouseClick()
        manager.handleTyped(text: "w ")
        #expect(recorder.fires.isEmpty)
    }

    @Test("without Z the mouse click leaves the buffer alone")
    func mouseClickIgnoredWithoutZ() {
        let recorder = FireRecorder()
        let manager = makeManager([declaration(trigger: "btw")], recordingInto: recorder)

        manager.handleTyped(text: "bt")
        manager.handleMouseClick()
        manager.handleTyped(text: "w ")
        #expect(recorder.fires.count == 1)
    }

    @Test("long input past maxBufferLength still matches")
    func maxBufferLengthKeepsTail() {
        let recorder = FireRecorder()
        let manager = makeManager([declaration(trigger: "btw")], recordingInto: recorder)

        // 100 apostrophes (non-ending, non-word characters) exceed the
        // 80-char buffer; the tail plus the trigger must still match.
        manager.handleTyped(text: String(repeating: "'", count: 100))
        manager.handleTyped(text: "btw ")
        #expect(recorder.fires.count == 1)
        #expect(recorder.fires[0].backspaceCount == 3)
    }

    @Test("X declarations fire with the normal backspace count")
    func executeFiresWithNormalBackspace() {
        let recorder = FireRecorder()
        let manager = makeManager(
            [declaration(trigger: "btw", options: .execute)], recordingInto: recorder)

        manager.handleTyped(text: "btw ")
        #expect(recorder.fires.count == 1)
        #expect(recorder.fires[0].backspaceCount == 3)
    }

    @Test("period is an ending character")
    func periodEnds() {
        let recorder = FireRecorder()
        let manager = makeManager([declaration(trigger: "btw")], recordingInto: recorder)

        manager.handleTyped(text: "btw.")
        #expect(recorder.fires.count == 1)
        #expect(recorder.fires[0].backspaceCount == 3)
    }

    @Test("tab and newline are ending characters")
    func tabAndNewlineEnd() {
        let recorder = FireRecorder()
        let manager = makeManager([declaration(trigger: "btw")], recordingInto: recorder)

        manager.handleTyped(text: "btw\t")
        #expect(recorder.fires.count == 1)

        manager.handleTyped(text: "btw\n")
        #expect(recorder.fires.count == 2)
    }
}

/// A manager whose fire events are recorded. The handler is set by the
/// LAST register call (shared-handler design).
private final class FireRecorder {
    var fires: [(replacement: String, backspaceCount: Int)] = []
}

private func makeManager(
    _ declarations: [HotstringDeclaration],
    recordingInto recorder: FireRecorder
) -> HotstringManager {
    let manager = HotstringManager()
    for declaration in declarations {
        manager.register(declaration) { replacement, backspaceCount in
            recorder.fires.append((replacement, backspaceCount))
        }
    }
    return manager
}
