import CoreGraphics
import Foundation
import Testing
@testable import MacAutoHotkey

@MainActor
@Suite("Modifier keys via flagsChanged")
struct FlagsChangedTests {
    private final class Flag {
        var fired = false
    }

    private func makeKeyEvent(_ keyCode: CGKeyCode, flags: CGEventFlags) -> CGEvent {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true)!
        event.flags = flags
        return event
    }

    private func drainMainRunLoop() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    @Test("shift release fires LShift Up and passes through")
    func shiftReleaseFiresKeyUpHotkey() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        try manager.register(combo: HotkeyCombo.parse("lshift up"), handler: { flag.fired = true })
        let release = makeKeyEvent(56, flags: []) // shift flag already cleared at release
        let result = manager.handle(type: .flagsChanged, event: release)
        #expect(result != nil) // never swallowed
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("shift press fires bare LShift hotkey and passes through")
    func shiftPressFiresKeyDownHotkey() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        try manager.register(combo: HotkeyCombo.parse("lshift"), handler: { flag.fired = true })
        let press = makeKeyEvent(56, flags: .maskShift)
        let result = manager.handle(type: .flagsChanged, event: press)
        #expect(result != nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("capslock release fires CapsLock Up")
    func capsLockReleaseFires() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        try manager.register(combo: HotkeyCombo.parse("capslock up"), handler: { flag.fired = true })
        let release = makeKeyEvent(57, flags: [])
        _ = manager.handle(type: .flagsChanged, event: release)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("flagsChanged for a non-modifier key does not fire anything")
    func nonModifierFlagsChangedIgnored() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        try manager.register(combo: HotkeyCombo.parse("a"), handler: { flag.fired = true })
        let event = makeKeyEvent(0, flags: [])
        let result = manager.handle(type: .flagsChanged, event: event)
        #expect(result != nil)
        drainMainRunLoop()
        #expect(!flag.fired)
    }

    @Test("control press fires LControl hotkey despite its own flag being set")
    func ownModifierExcludedOnPress() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        try manager.register(combo: HotkeyCombo.parse("lcontrol"), handler: { flag.fired = true })
        let press = makeKeyEvent(59, flags: .maskControl)
        _ = manager.handle(type: .flagsChanged, event: press)
        drainMainRunLoop()
        #expect(flag.fired)
    }
}
