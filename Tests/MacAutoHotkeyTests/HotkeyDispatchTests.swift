import CoreGraphics
import Foundation
import Testing
@testable import MacAutoHotkey

@MainActor
@Suite("Hotkey dispatch through GlobalHotkeyManager")
struct HotkeyDispatchTests {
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

    // MARK: - Parse regressions from review

    @Test("multi-key parse rejects doubled ampersands")
    func doubledAmpersandThrows() {
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("a && b")
        }
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("a &&& b")
        }
    }

    @Test("multi-key parse canonicalizes alias keys")
    func aliasCanonicalization() throws {
        let combo = try HotkeyCombo.parse("del & bs")
        #expect(combo.prefixKey == "delete")
        #expect(combo.key == "backspace")
    }

    // MARK: - Dispatch

    @Test("exact hotkey fires and swallows")
    func exactFiresAndSwallows() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let combo = try HotkeyCombo.parse("^j")
        try manager.register(combo: combo, handler: { flag.fired = true })
        let result = manager.handle(type: .keyDown, event: makeKeyEvent(38, down: true, flags: .maskControl))
        #expect(result == nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("non-matching event passes through")
    func nonMatchPasses() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let combo = try HotkeyCombo.parse("^j")
        try manager.register(combo: combo, handler: { flag.fired = true })
        let result = manager.handle(type: .keyDown, event: makeKeyEvent(38, down: true))
        #expect(result != nil)
        drainMainRunLoop()
        #expect(!flag.fired)
    }

    @Test("passthrough option fires but passes the event")
    func passthroughReturnsEvent() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let (options, remainder) = HotkeyCombo.splitOptions(from: "~^j")
        let combo = try HotkeyCombo.parse(remainder)
        try manager.register(combo: combo, options: options, handler: { flag.fired = true })
        let event = makeKeyEvent(38, down: true, flags: .maskControl)
        let result = manager.handle(type: .keyDown, event: event)
        #expect(result != nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("multi-key: prefix arms, suffix fires, both swallowed")
    func multiKeyFlow() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let combo = try HotkeyCombo.parse("a & b")
        try manager.register(combo: combo, handler: { flag.fired = true })
        #expect(manager.handle(type: .keyDown, event: makeKeyEvent(0, down: true)) == nil) // a
        drainMainRunLoop()
        #expect(!flag.fired)
        #expect(manager.handle(type: .keyDown, event: makeKeyEvent(11, down: true)) == nil) // b
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("prefix release disarms the combo")
    func prefixRelease() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let combo = try HotkeyCombo.parse("a & b")
        try manager.register(combo: combo, handler: { flag.fired = true })
        _ = manager.handle(type: .keyDown, event: makeKeyEvent(0, down: true))
        #expect(manager.handle(type: .keyUp, event: makeKeyEvent(0, down: false)) != nil)
        #expect(manager.handle(type: .keyDown, event: makeKeyEvent(11, down: true)) != nil) // b passes now
        drainMainRunLoop()
        #expect(!flag.fired)
    }

    @Test("auto-repeat of prefix is swallowed without firing")
    func autoRepeatSwallowed() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let combo = try HotkeyCombo.parse("a & b")
        try manager.register(combo: combo, handler: { flag.fired = true })
        _ = manager.handle(type: .keyDown, event: makeKeyEvent(0, down: true))
        #expect(manager.handle(type: .keyDown, event: makeKeyEvent(0, down: true)) == nil)
        drainMainRunLoop()
        #expect(!flag.fired)
    }

    @Test("single-key hotkey on the prefix key stays suppressed while a&b exists")
    func singleKeySuppressedWhilePrefix() throws {
        let manager = GlobalHotkeyManager()
        let comboFlag = Flag()
        let bareFlag = Flag()
        let combo = try HotkeyCombo.parse("a & b")
        let bare = try HotkeyCombo.parse("a")
        try manager.register(combo: combo, handler: { comboFlag.fired = true })
        try manager.register(combo: bare, handler: { bareFlag.fired = true })
        // Pressing a always arms a&b (or auto-repeats); the bare 'a' hotkey
        // never fires while the combo exists. Known deviation from AHK v1
        // (which fires the single-key hotkey on prefix release) — documented.
        _ = manager.handle(type: .keyDown, event: makeKeyEvent(0, down: true))
        _ = manager.handle(type: .keyUp, event: makeKeyEvent(0, down: false))
        #expect(manager.handle(type: .keyDown, event: makeKeyEvent(0, down: true)) == nil)
        drainMainRunLoop()
        #expect(!comboFlag.fired)
        #expect(!bareFlag.fired)
    }

    @Test("custom combos arm with extra modifiers held (implicit wildcard)")
    func implicitWildcardArming() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let combo = try HotkeyCombo.parse("a & b")
        try manager.register(combo: combo, handler: { flag.fired = true })
        #expect(manager.handle(type: .keyDown, event: makeKeyEvent(0, down: true, flags: .maskControl)) == nil)
        _ = manager.handle(type: .keyDown, event: makeKeyEvent(11, down: true))
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("useHook skips self-injected events")
    func useHookSelfInjected() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let (options, remainder) = HotkeyCombo.splitOptions(from: "$^j")
        let combo = try HotkeyCombo.parse(remainder)
        try manager.register(combo: combo, options: options, handler: { flag.fired = true })
        let event = makeKeyEvent(38, down: true, flags: .maskControl)
        event.setIntegerValueField(.eventSourceUserData, value: MacAutomation.eventSourceUserData)
        #expect(manager.handle(type: .keyDown, event: event) != nil)
        drainMainRunLoop()
        #expect(!flag.fired)
    }

    @Test("mouse prefix releases on mouse-up")
    func mousePrefixRelease() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let combo = try HotkeyCombo.parse("lbutton & rbutton")
        try manager.register(combo: combo, handler: { flag.fired = true })
        let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: .zero, mouseButton: .left)!
        let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: .zero, mouseButton: .left)!
        let right = CGEvent(mouseEventSource: nil, mouseType: .rightMouseDown, mouseCursorPosition: .zero, mouseButton: .right)!
        #expect(manager.handle(type: .leftMouseDown, event: down) == nil)
        #expect(manager.handle(type: .leftMouseUp, event: up) != nil)
        #expect(manager.handle(type: .rightMouseDown, event: right) != nil)
        drainMainRunLoop()
        #expect(!flag.fired)
    }

    @Test("observeAllEvents sees keyUp and flagsChanged; key observers do not")
    func debugObserverSeesAllEventKinds() {
        let manager = GlobalHotkeyManager()
        var debugCount = 0
        var keyObserverCount = 0
        manager.observeAllEvents { _ in debugCount += 1 }
        manager.observeKeyEvents { _ in keyObserverCount += 1 }
        _ = manager.handle(type: .keyUp, event: makeKeyEvent(0, down: false))
        _ = manager.handle(type: .flagsChanged, event: makeKeyEvent(0, down: true))
        #expect(debugCount == 2)
        #expect(keyObserverCount == 0)
    }
}
