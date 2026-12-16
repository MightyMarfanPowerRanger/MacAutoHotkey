import CoreGraphics
import Foundation
import Testing
@testable import MacAutoHotkey

@MainActor
@Suite("Event tap watchdog: TapLiveness and probe handling")
struct TapWatchdogTests {

    /// Mirrors GlobalHotkeyManager.livenessProbeUserData ("MAHL"), which is
    /// private. Kept as a literal here so an accidental marker change breaks
    /// these tests. Must stay distinct from MacAutomation.eventSourceUserData
    /// (0x4D41484B, "MAHK").
    private let probeMarker: Int64 = 0x4D41484C

    private func makeNullEvent(marker: Int64) -> CGEvent {
        let event = CGEvent(source: CGEventSource(stateID: .hidSystemState))!
        event.setIntegerValueField(.eventSourceUserData, value: marker)
        return event
    }

    // MARK: - Pure liveness state machine

    @Test("fresh liveness is healthy")
    func freshLiveness() {
        let liveness = TapLiveness()
        #expect(liveness.missedProbes == 0)
        #expect(!liveness.needsRebuild)
    }

    @Test("one missed probe does not rebuild")
    func oneMissedProbe() {
        var liveness = TapLiveness()
        liveness.probeSent()
        #expect(liveness.missedProbes == 1)
        #expect(!liveness.needsRebuild)
    }

    @Test("two missed probes demand a rebuild")
    func twoMissedProbes() {
        var liveness = TapLiveness()
        liveness.probeSent()
        liveness.probeSent()
        #expect(liveness.missedProbes == 2)
        #expect(liveness.needsRebuild)
    }

    @Test("an event seen between probes prevents rebuild")
    func eventSeenBetweenProbes() {
        var liveness = TapLiveness()
        liveness.probeSent()
        liveness.eventSeen()
        liveness.probeSent()
        #expect(liveness.missedProbes == 1)
        #expect(!liveness.needsRebuild)
    }

    @Test("eventSeen resets the missed count to zero")
    func eventSeenResets() {
        var liveness = TapLiveness()
        liveness.probeSent()
        liveness.probeSent()
        #expect(liveness.missedProbes == 2)
        liveness.eventSeen()
        #expect(liveness.missedProbes == 0)
        #expect(!liveness.needsRebuild)
    }

    @Test("three or more missed probes still demand a rebuild")
    func manyMissedProbes() {
        var liveness = TapLiveness()
        liveness.probeSent()
        liveness.probeSent()
        liveness.probeSent()
        #expect(liveness.needsRebuild)
    }

    // MARK: - handle() watchdog branches

    @Test("marked liveness probe is swallowed and resets liveness")
    func markedProbeSwallowedAndResets() {
        let manager = GlobalHotkeyManager()
        manager.liveness.probeSent()
        #expect(manager.liveness.missedProbes == 1)
        let result = manager.handle(type: .null, event: makeNullEvent(marker: probeMarker))
        #expect(result == nil)
        #expect(manager.liveness.missedProbes == 0)
    }

    @Test("unmarked null event is swallowed without resetting liveness")
    func unmarkedNullEventDoesNotReset() {
        let manager = GlobalHotkeyManager()
        manager.liveness.probeSent()
        #expect(manager.liveness.missedProbes == 1)
        let result = manager.handle(type: .null, event: makeNullEvent(marker: 0x1234))
        #expect(result == nil)
        #expect(manager.liveness.missedProbes == 1)
    }

    @Test("tapDisabledByTimeout re-arms without a tap and returns nil")
    func tapDisabledByTimeoutWithoutTap() {
        let manager = GlobalHotkeyManager() // never started: eventTap is nil
        let result = manager.handle(type: .tapDisabledByTimeout, event: makeNullEvent(marker: 0))
        #expect(result == nil)
        #expect(manager.liveness.missedProbes == 0)
    }

    @Test("tapDisabledByTimeout does not reset liveness")
    func tapDisabledDoesNotResetLiveness() {
        let manager = GlobalHotkeyManager() // never started: eventTap is nil
        manager.liveness.probeSent()
        _ = manager.handle(type: .tapDisabledByTimeout, event: makeNullEvent(marker: 0))
        #expect(manager.liveness.missedProbes == 1)
    }

    @Test("tapDisabledByUserInput re-arms without a tap and returns nil")
    func tapDisabledByUserInputWithoutTap() {
        let manager = GlobalHotkeyManager() // never started: eventTap is nil
        let result = manager.handle(type: .tapDisabledByUserInput, event: makeNullEvent(marker: 0))
        #expect(result == nil)
        #expect(manager.liveness.missedProbes == 0)
    }
}
