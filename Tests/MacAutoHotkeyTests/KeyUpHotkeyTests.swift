import CoreGraphics
import Foundation
import Testing
@testable import MacAutoHotkey

@Suite("Key-up hotkeys: parsing")
struct KeyUpParseTests {
    @Test("'key up' parses with onKeyUp and no modifiers")
    func keyUpSuffix() throws {
        let combo = try HotkeyCombo.parse("lshift up")
        #expect(combo.onKeyUp)
        #expect(combo.key == "lshift")
        #expect(combo.modifiers.isEmpty)
    }

    @Test("'key down' parses as a normal keyDown hotkey")
    func keyDownSuffix() throws {
        let combo = try HotkeyCombo.parse("a Down")
        #expect(!combo.onKeyUp)
        #expect(combo.key == "a")
    }

    @Test("suffix word is case-insensitive")
    func caseInsensitiveSuffix() throws {
        let combo = try HotkeyCombo.parse("LShift Up")
        #expect(combo.onKeyUp)
        #expect(combo.key == "lshift")
    }

    @Test("'aUp' without a space is a key name, not a suffix, and is invalid")
    func noSpaceIsNotASuffix() {
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("aUp")
        }
    }

    @Test("custom combos reject the Up/Down suffix")
    func multiKeySuffixThrows() {
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("a & b up")
        }
    }

    @Test("onKeyUp is part of Hashable identity")
    func hashableIdentity() {
        let keyUp = HotkeyCombo(modifiers: ModifierSet(), key: "a", onKeyUp: true)
        let keyDown = HotkeyCombo(modifiers: ModifierSet(), key: "a", onKeyUp: false)
        #expect(keyUp != keyDown)
        #expect(Set([keyUp]).contains(keyUp))
        #expect(!Set([keyUp]).contains(keyDown))
    }

    @Test("description appends ' up'")
    func description() throws {
        let combo = try HotkeyCombo.parse("lshift up")
        #expect(combo.description == "lshift up")
    }
}

@MainActor
@Suite("Key-up hotkey dispatch through GlobalHotkeyManager")
struct KeyUpDispatchTests {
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

    @Test("'a up' ignores keyDown and fires on keyUp, passing the event through")
    func keyUpFiresOnRelease() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let combo = try HotkeyCombo.parse("a up")
        try manager.register(combo: combo, handler: { flag.fired = true })

        #expect(manager.handle(type: .keyDown, event: makeKeyEvent(0, down: true)) != nil)
        drainMainRunLoop()
        #expect(!flag.fired)

        #expect(manager.handle(type: .keyUp, event: makeKeyEvent(0, down: false)) != nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("'^a up' fires only when the modifier is held at release")
    func modifierRequiredAtRelease() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let combo = try HotkeyCombo.parse("^a up")
        try manager.register(combo: combo, handler: { flag.fired = true })

        #expect(manager.handle(type: .keyUp, event: makeKeyEvent(0, down: false)) != nil)
        drainMainRunLoop()
        #expect(!flag.fired)

        #expect(manager.handle(type: .keyUp, event: makeKeyEvent(0, down: false, flags: .maskControl)) != nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("wildcard key-up fires with extra modifiers at release")
    func wildcardKeyUp() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let (options, remainder) = HotkeyCombo.splitOptions(from: "*a up")
        let combo = try HotkeyCombo.parse(remainder)
        try manager.register(combo: combo, options: options, handler: { flag.fired = true })

        #expect(manager.handle(type: .keyUp, event: makeKeyEvent(0, down: false, flags: [.maskControl, .maskShift])) != nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("useHook skips self-injected key-up events")
    func useHookSelfInjectedKeyUp() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let (options, remainder) = HotkeyCombo.splitOptions(from: "$a up")
        let combo = try HotkeyCombo.parse(remainder)
        try manager.register(combo: combo, options: options, handler: { flag.fired = true })

        let event = makeKeyEvent(0, down: false)
        event.setIntegerValueField(.eventSourceUserData, value: MacAutomation.eventSourceUserData)
        #expect(manager.handle(type: .keyUp, event: event) != nil)
        drainMainRunLoop()
        #expect(!flag.fired)
    }

    @Test("key-up hotkey coexists with a custom combo: fires and disarms on release")
    func coexistsWithCustomCombo() throws {
        let manager = GlobalHotkeyManager()
        let comboFlag = Flag()
        let upFlag = Flag()
        let combo = try HotkeyCombo.parse("a & b")
        let keyUp = try HotkeyCombo.parse("a up")
        try manager.register(combo: combo, handler: { comboFlag.fired = true })
        try manager.register(combo: keyUp, handler: { upFlag.fired = true })

        // a down arms the combo and does not fire the key-up hotkey.
        #expect(manager.handle(type: .keyDown, event: makeKeyEvent(0, down: true)) == nil)
        drainMainRunLoop()
        #expect(!comboFlag.fired)
        #expect(!upFlag.fired)

        // a up fires the key-up hotkey AND disarms the combo.
        #expect(manager.handle(type: .keyUp, event: makeKeyEvent(0, down: false)) != nil)
        drainMainRunLoop()
        #expect(upFlag.fired)

        // b down no longer completes the combo.
        #expect(manager.handle(type: .keyDown, event: makeKeyEvent(11, down: true)) != nil)
        drainMainRunLoop()
        #expect(!comboFlag.fired)
    }
}
