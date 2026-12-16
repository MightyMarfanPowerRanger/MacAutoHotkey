import CoreGraphics
import Foundation
import Testing
@testable import MacAutoHotkey

@MainActor
@Suite("Mouse wheel hotkeys")
struct WheelHotkeyTests {
    private final class Flag {
        var fired = false
    }

    /// Builds a scrollWheel event with explicit axis deltas. The deltas are
    /// set via setIntegerValueField because the scrollWheelEvent2Source
    /// constructor normalizes pixel-unit magnitudes to +/-1 (observed on
    /// macOS 14 SDK); explicit setting round-trips exactly.
    private func makeScrollEvent(wheel1: Int64 = 0, wheel2: Int64 = 0, flags: CGEventFlags = []) -> CGEvent {
        let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: 0, wheel3: 0)!
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: wheel1)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: wheel2)
        event.flags = flags
        return event
    }

    private func drainMainRunLoop() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    // MARK: - Parse

    @Test("wheelup parses as a single key with no modifiers")
    func parseWheelUp() throws {
        let combo = try HotkeyCombo.parse("wheelup")
        #expect(combo.key == "wheelup")
        #expect(combo.modifiers.isEmpty)
    }

    @Test("WheelUp normalizes to lowercase wheelup")
    func normalizeWheelName() throws {
        let combo = try HotkeyCombo.parse("WheelUp")
        #expect(combo.key == "wheelup")
    }

    @Test("^wheeldown parses the control modifier")
    func parseWheelDownWithModifier() throws {
        let combo = try HotkeyCombo.parse("^wheeldown")
        #expect(combo.key == "wheeldown")
        #expect(combo.modifiers.contains(.control))
    }

    @Test("wheelleft and wheelright parse")
    func parseHorizontalWheels() throws {
        #expect(try HotkeyCombo.parse("wheelleft").key == "wheelleft")
        #expect(try HotkeyCombo.parse("wheelright").key == "wheelright")
    }

    @Test("wheel keys are rejected in custom combos")
    func wheelRejectedInCombos() {
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("wheelup & b")
        }
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("b & wheelup")
        }
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("wheeldown & lbutton")
        }
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("lbutton & wheelright")
        }
    }

    @Test("wheel keys reject the Up/Down suffix (would never fire)")
    func wheelRejectsUpSuffix() {
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("wheelup up")
        }
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("^wheeldown Up")
        }
    }

    @Test("looksLikeHotkey recognizes wheel names")
    func wheelLooksLikeHotkey() {
        #expect(HotkeyCombo.looksLikeHotkey("wheelup"))
        #expect(HotkeyCombo.looksLikeHotkey("~wheeldown"))
        #expect(HotkeyCombo.lineStartsWithHotkey("wheelup::Send \"x\""))
    }

    // MARK: - Dispatch

    @Test("positive vertical delta fires wheelup and swallows")
    func wheelUpFiresAndSwallows() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        try manager.register(combo: try HotkeyCombo.parse("wheelup"), handler: { flag.fired = true })
        let result = manager.handle(type: .scrollWheel, event: makeScrollEvent(wheel1: 5))
        #expect(result == nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("negative vertical delta fires wheeldown")
    func wheelDownFires() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        try manager.register(combo: try HotkeyCombo.parse("wheeldown"), handler: { flag.fired = true })
        let result = manager.handle(type: .scrollWheel, event: makeScrollEvent(wheel1: -5))
        #expect(result == nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("positive horizontal delta fires wheelright")
    func wheelRightFires() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        try manager.register(combo: try HotkeyCombo.parse("wheelright"), handler: { flag.fired = true })
        let result = manager.handle(type: .scrollWheel, event: makeScrollEvent(wheel2: 8))
        #expect(result == nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("negative horizontal delta fires wheelleft")
    func wheelLeftFires() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        try manager.register(combo: try HotkeyCombo.parse("wheelleft"), handler: { flag.fired = true })
        let result = manager.handle(type: .scrollWheel, event: makeScrollEvent(wheel2: -8))
        #expect(result == nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("dominant axis decides the wheel name")
    func dominantAxisWins() throws {
        let manager = GlobalHotkeyManager()
        let rightFlag = Flag()
        try manager.register(combo: try HotkeyCombo.parse("wheelright"), handler: { rightFlag.fired = true })
        let upFlag = Flag()
        try manager.register(combo: try HotkeyCombo.parse("wheelup"), handler: { upFlag.fired = true })
        // Horizontal clearly dominates.
        #expect(manager.handle(type: .scrollWheel, event: makeScrollEvent(wheel1: 2, wheel2: 8)) == nil)
        drainMainRunLoop()
        #expect(rightFlag.fired)
        #expect(!upFlag.fired)
        // Tie goes to vertical.
        let manager2 = GlobalHotkeyManager()
        let tieUp = Flag()
        try manager2.register(combo: try HotkeyCombo.parse("wheelup"), handler: { tieUp.fired = true })
        _ = manager2.handle(type: .scrollWheel, event: makeScrollEvent(wheel1: 5, wheel2: 5))
        drainMainRunLoop()
        #expect(tieUp.fired)
    }

    @Test("zero deltas pass through without firing")
    func zeroDeltasPassThrough() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        try manager.register(combo: try HotkeyCombo.parse("wheelup"), handler: { flag.fired = true })
        let result = manager.handle(type: .scrollWheel, event: makeScrollEvent())
        #expect(result != nil)
        drainMainRunLoop()
        #expect(!flag.fired)
    }

    @Test("^wheelup fires when control is held")
    func wheelWithModifier() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        try manager.register(combo: try HotkeyCombo.parse("^wheelup"), handler: { flag.fired = true })
        let result = manager.handle(type: .scrollWheel, event: makeScrollEvent(wheel1: 5, flags: .maskControl))
        #expect(result == nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("~wheelup fires and passes the event through")
    func passthroughWheel() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        let (options, remainder) = HotkeyCombo.splitOptions(from: "~wheelup")
        let combo = try HotkeyCombo.parse(remainder)
        try manager.register(combo: combo, options: options, handler: { flag.fired = true })
        let result = manager.handle(type: .scrollWheel, event: makeScrollEvent(wheel1: 5))
        #expect(result != nil)
        drainMainRunLoop()
        #expect(flag.fired)
    }

    @Test("wheel events do not reach key observers")
    func wheelSkipsKeyObservers() throws {
        let manager = GlobalHotkeyManager()
        let flag = Flag()
        manager.observeKeyEvents { _ in flag.fired = true }
        _ = manager.handle(type: .scrollWheel, event: makeScrollEvent(wheel1: 5))
        drainMainRunLoop()
        #expect(!flag.fired)
    }

    @Test("constructed scroll events read back the fields set explicitly")
    func deltaFieldRoundTrip() {
        let event = makeScrollEvent(wheel1: 5, wheel2: -8)
        #expect(event.getIntegerValueField(.scrollWheelEventDeltaAxis1) == 5)
        #expect(event.getIntegerValueField(.scrollWheelEventDeltaAxis2) == -8)
    }
}
