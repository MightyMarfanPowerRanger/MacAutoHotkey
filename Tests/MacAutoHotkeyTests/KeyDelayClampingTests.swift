import Testing
@testable import MacAutoHotkey

@Suite("Key delay clamping (regression: overflow trap + run-loop stall)")
struct KeyDelayClampingTests {
    @Test("huge K values clamp to the 1000ms ceiling without trapping")
    func hugeValuesClamp() {
        #expect(MacAutomation.clampedKeyDelayMicroseconds(Int.max) == 1_000_000)
        #expect(MacAutomation.clampedKeyDelayMicroseconds(9_223_372_036_854_775_807) == 1_000_000)
    }

    @Test("negative values clamp to zero")
    func negativeClampsToZero() {
        #expect(MacAutomation.clampedKeyDelayMicroseconds(Int.min) == 0)
        #expect(MacAutomation.clampedKeyDelayMicroseconds(-1) == 0)
    }

    @Test("boundary values: exactly at the ceiling and just above")
    func ceilingBoundary() {
        #expect(MacAutomation.clampedKeyDelayMicroseconds(1_000) == 1_000_000)
        #expect(MacAutomation.clampedKeyDelayMicroseconds(1_001) == 1_000_000)
    }

    @Test("normal values convert untouched")
    func normalValues() {
        #expect(MacAutomation.clampedKeyDelayMicroseconds(0) == 0)
        #expect(MacAutomation.clampedKeyDelayMicroseconds(10) == 10_000)
        #expect(MacAutomation.clampedKeyDelayMicroseconds(500) == 500_000)
    }
}
