import Testing
@testable import MacAutoHotkey

@Suite("Multi-key custom combo parsing")
struct MultiKeyParsingTests {

    @Test("plain prefix & key parses with empty modifiers")
    func plainMultiKeyParses() throws {
        let combo = try HotkeyCombo.parse("a & b")
        #expect(combo.prefixKey == "a")
        #expect(combo.key == "b")
        #expect(combo.modifiers.isEmpty)
    }

    @Test("modifiers bind to the prefix side")
    func modifiersBindToPrefix() throws {
        let combo = try HotkeyCombo.parse("^a & b")
        #expect(combo.prefixKey == "a")
        #expect(combo.key == "b")
        #expect(combo.modifiers == .control)
    }

    @Test("modifiers on the suffix are invalid")
    func suffixModifiersThrow() {
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("a & ^b")
        }
    }

    @Test("unknown suffix key throws")
    func unknownSuffixThrows() {
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("a & notakey")
        }
    }

    @Test("mouse buttons work as prefix and suffix")
    func mouseButtonCombo() throws {
        let combo = try HotkeyCombo.parse("lbutton & rbutton")
        #expect(combo.prefixKey == "lbutton")
        #expect(combo.key == "rbutton")
    }

    @Test("more than two sides throws")
    func threePartComboThrows() {
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("a & b & c")
        }
    }

    @Test("empty side throws")
    func emptySideThrows() {
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("a &")
        }
        #expect(throws: AHKError.self) {
            try HotkeyCombo.parse("& b")
        }
    }

    @Test("looksLikeHotkey recognizes multi-key strings")
    func looksLikeMultiKey() {
        #expect(HotkeyCombo.looksLikeHotkey("a & b"))
        #expect(!HotkeyCombo.looksLikeHotkey("notakey & x"))
    }

    @Test("prefixKey participates in equality and hashing")
    func prefixKeyInEquality() {
        let withPrefix = HotkeyCombo(modifiers: [], key: "b", prefixKey: "a")
        let withoutPrefix = HotkeyCombo(modifiers: [], key: "b")
        #expect(withPrefix != withoutPrefix)
        #expect(Set([withPrefix, withoutPrefix]).count == 2)
    }

    @Test("description renders prefix & key")
    func descriptionRendersMultiKey() throws {
        let combo = try HotkeyCombo.parse("^a & b")
        #expect(combo.description == "^a & b")
    }
}

@Suite("Multi-key registration helpers")
struct MultiKeyRegistrationTests {

    private func registration(
        prefix: String,
        key: String,
        modifiers: ModifierSet = [],
        options: HotkeyOptions = []
    ) -> GlobalHotkeyManager.Registration {
        GlobalHotkeyManager.Registration(
            combo: HotkeyCombo(modifiers: modifiers, key: key, prefixKey: prefix),
            handler: {},
            options: options
        )
    }

    @Test("isPrefixTrigger requires declared modifiers; extra modifiers never block (implicit wildcard)")
    func prefixExact() {
        let registration = registration(prefix: "a", key: "b", modifiers: .control)
        #expect(registration.isPrefixTrigger(forKey: "a", eventModifiers: .control, isSelfInjected: false))
        #expect(!registration.isPrefixTrigger(forKey: "a", eventModifiers: [], isSelfInjected: false))
        // AHK custom combos act as though they have the wildcard modifier:
        // supersets arm too.
        #expect(registration.isPrefixTrigger(forKey: "a", eventModifiers: [.control, .shift], isSelfInjected: false))
        #expect(!registration.isPrefixTrigger(forKey: "b", eventModifiers: .control, isSelfInjected: false))
    }

    @Test("isPrefixTrigger wildcard allows modifier supersets")
    func prefixWildcard() {
        let registration = registration(prefix: "a", key: "b", modifiers: .control, options: .wildcard)
        #expect(registration.isPrefixTrigger(forKey: "a", eventModifiers: [.control, .option], isSelfInjected: false))
        #expect(registration.isPrefixTrigger(forKey: "a", eventModifiers: [], isSelfInjected: false) == false)
    }

    @Test("isPrefixTrigger useHook rejects self-injected")
    func prefixUseHook() {
        let registration = registration(prefix: "a", key: "b", options: .useHook)
        #expect(!registration.isPrefixTrigger(forKey: "a", eventModifiers: [], isSelfInjected: true))
        #expect(registration.isPrefixTrigger(forKey: "a", eventModifiers: [], isSelfInjected: false))
    }

    @Test("completes ignores modifiers and matches only the suffix key")
    func completesSuffix() {
        let registration = registration(prefix: "a", key: "b")
        #expect(registration.completes(withKey: "b", isSelfInjected: false))
        #expect(registration.completes(withKey: "b", isSelfInjected: true))
        #expect(!registration.completes(withKey: "c", isSelfInjected: false))
        #expect(!registration.completes(withKey: "a", isSelfInjected: false))
    }

    @Test("completes useHook rejects self-injected suffix")
    func completesUseHook() {
        let registration = registration(prefix: "a", key: "b", options: .useHook)
        #expect(!registration.completes(withKey: "b", isSelfInjected: true))
        #expect(registration.completes(withKey: "b", isSelfInjected: false))
    }
}
