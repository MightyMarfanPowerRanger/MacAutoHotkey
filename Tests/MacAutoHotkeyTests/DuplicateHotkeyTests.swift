import CoreGraphics
import Foundation
import Testing
@testable import MacAutoHotkey

@MainActor
@Suite("Duplicate hotkey conflict detection")
struct DuplicateHotkeyTests {
    private final class Flag {
        var fired = false
    }

    private func makeKeyEvent(_ keyCode: CGKeyCode, down: Bool, flags: CGEventFlags = []) -> CGEvent {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: down)!
        event.flags = flags
        return event
    }

    private func drainMainRunLoop() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    @Test("registering the same combo twice throws with both source lines")
    func duplicateThrowsWithLineNumbers() throws {
        let manager = GlobalHotkeyManager()
        let combo = try HotkeyCombo.parse("^j")
        try manager.register(combo: combo, sourceLine: 7) {}
        do {
            try manager.register(combo: combo, sourceLine: 12) {}
            Issue.record("Second registration of the same combo should throw.")
        } catch let error as AHKError {
            #expect(error.message.contains("Duplicate hotkey"))
            #expect(error.message.contains("7"))
            #expect(error.message.contains("12"))
        }
    }

    @Test("first registration still fires after a failed duplicate attempt")
    func firstRegistrationSurvivesDuplicate() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let combo = try HotkeyCombo.parse("^j")
        try manager.register(combo: combo, sourceLine: 7) { flag.fired = true }
        #expect(throws: AHKError.self) {
            try manager.register(combo: combo, sourceLine: 12) {}
        }
        #expect(manager.handle(type: .keyDown, event: makeKeyEvent(38, down: true, flags: .maskControl)) == nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("same combo with different options is still a duplicate")
    func optionsDoNotDisambiguate() throws {
        let manager = GlobalHotkeyManager()
        let combo = try HotkeyCombo.parse("^j")
        try manager.register(combo: combo, options: .wildcard, sourceLine: 7) {}
        do {
            try manager.register(combo: combo, options: .passthrough, sourceLine: 12) {}
            Issue.record("Different options must not disambiguate duplicates.")
        } catch let error as AHKError {
            #expect(error.message.contains("Duplicate hotkey"))
            #expect(error.message.contains("7"))
            #expect(error.message.contains("12"))
        }
    }

    @Test("a key-down and a key-up hotkey on the same key coexist and fire per event kind")
    func keyDownAndKeyUpCoexist() throws {
        let manager = GlobalHotkeyManager()
        let downFlag = Flag()
        let upFlag = Flag()
        let down = try HotkeyCombo.parse("a")
        let up = try HotkeyCombo.parse("a up")
        try manager.register(combo: down, sourceLine: 1) { downFlag.fired = true }
        try manager.register(combo: up, sourceLine: 2) { upFlag.fired = true }

        // keyDown fires the plain hotkey and is swallowed.
        #expect(manager.handle(type: .keyDown, event: makeKeyEvent(0, down: true)) == nil)
        drainMainRunLoop()
        #expect(downFlag.fired)
        #expect(!upFlag.fired)

        // keyUp fires the key-up hotkey and passes through.
        #expect(manager.handle(type: .keyUp, event: makeKeyEvent(0, down: false)) != nil)
        drainMainRunLoop()
        #expect(upFlag.fired)
    }

    @Test("a multi-key combo and a plain hotkey on the prefix key coexist")
    func multiKeyAndSingleCoexist() throws {
        let manager = GlobalHotkeyManager()
        let combo = try HotkeyCombo.parse("a & b")
        let bare = try HotkeyCombo.parse("a")
        try manager.register(combo: combo, sourceLine: 1) {}
        try manager.register(combo: bare, sourceLine: 2) {}
        #expect(manager.multiKeyRegistrations.count == 1)
    }

    @Test("duplicate multi-key registration throws and leaves no stale entry")
    func duplicateMultiKeyLeavesNoStaleEntry() throws {
        let manager = GlobalHotkeyManager()
        let combo = try HotkeyCombo.parse("a & b")
        try manager.register(combo: combo, sourceLine: 3) {}
        do {
            try manager.register(combo: combo, sourceLine: 4) {}
            Issue.record("Duplicate multi-key registration should throw.")
        } catch let error as AHKError {
            #expect(error.message.contains("Duplicate hotkey"))
            #expect(error.message.contains("3"))
            #expect(error.message.contains("4"))
        }
        // The throw happens before mutation: the original entry survives and
        // no duplicate entry was appended.
        #expect(manager.multiKeyRegistrations.count == 1)
    }

    @Test("multi-key first registration still fires after a failed duplicate")
    func multiKeySurvivesDuplicate() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let combo = try HotkeyCombo.parse("a & b")
        try manager.register(combo: combo, sourceLine: 3) { flag.fired = true }
        #expect(throws: AHKError.self) {
            try manager.register(combo: combo, sourceLine: 4) {}
        }
        _ = manager.handle(type: .keyDown, event: makeKeyEvent(0, down: true)) // a arms
        _ = manager.handle(type: .keyDown, event: makeKeyEvent(11, down: true)) // b fires
        drainMainRunLoop()
        #expect(flag.fired)
    }
}
