import Testing
@testable import MacAutoHotkey

@Suite("Hotkey option symbols and matching")
struct HotkeyOptionsTests {

    // MARK: - Parsing

    @Test("wildcard star parses into options")
    func wildcardParses() throws {
        let script = try ScriptParser(source: "*^j::MsgBox \"hi\"").parse()
        let hotkey = try #require(script.hotkeys.first)
        #expect(hotkey.options.contains(.wildcard))
        #expect(hotkey.combo.modifiers.contains(.control))
        #expect(hotkey.combo.key == "j")
    }

    @Test("passthrough tilde parses with option modifier")
    func passthroughParses() throws {
        let script = try ScriptParser(source: "~!f::MsgBox \"hi\"").parse()
        let hotkey = try #require(script.hotkeys.first)
        #expect(hotkey.options.contains(.passthrough))
        #expect(!hotkey.options.contains(.wildcard))
        #expect(hotkey.combo.modifiers.contains(.option))
        #expect(hotkey.combo.key == "f")
    }

    @Test("useHook dollar parses with command modifier")
    func useHookParses() throws {
        let script = try ScriptParser(source: "$#space::MsgBox \"hi\"").parse()
        let hotkey = try #require(script.hotkeys.first)
        #expect(hotkey.options.contains(.useHook))
        #expect(hotkey.combo.modifiers.contains(.command))
        #expect(hotkey.combo.key == "space")
    }

    @Test("all three option symbols combine")
    func allOptionsCombine() throws {
        let script = try ScriptParser(source: "*~$^j::MsgBox \"hi\"").parse()
        let hotkey = try #require(script.hotkeys.first)
        #expect(hotkey.options.contains(.wildcard))
        #expect(hotkey.options.contains(.passthrough))
        #expect(hotkey.options.contains(.useHook))
        #expect(hotkey.combo.modifiers.contains(.control))
        #expect(hotkey.combo.key == "j")
    }

    @Test("no option symbols means empty options")
    func noOptions() throws {
        let script = try ScriptParser(source: "^j::MsgBox \"hi\"").parse()
        let hotkey = try #require(script.hotkeys.first)
        #expect(hotkey.options.isEmpty)
    }

    @Test("option symbol order does not matter")
    func optionOrderIndependent() throws {
        let first = try #require(ScriptParser(source: "~*^a::MsgBox \"x\"").parse().hotkeys.first)
        let second = try #require(ScriptParser(source: "*~^a::MsgBox \"x\"").parse().hotkeys.first)
        #expect(first.options == second.options)
        #expect(first.combo == second.combo)
    }

    // MARK: - Bare keys

    @Test("bare key hotkey parses")
    func bareKeyHotkey() throws {
        let script = try ScriptParser(source: "j::Send \"x\"").parse()
        #expect(script.hotkeys.count == 1)
        let hotkey = try #require(script.hotkeys.first)
        #expect(hotkey.combo.key == "j")
        #expect(hotkey.combo.modifiers.isEmpty)
        #expect(hotkey.options.isEmpty)
    }

    @Test("bare alias key resolves to canonical name")
    func bareEscAlias() throws {
        let script = try ScriptParser(source: "esc::MsgBox \"y\"").parse()
        #expect(script.hotkeys.count == 1)
        let hotkey = try #require(script.hotkeys.first)
        #expect(hotkey.combo.key == "escape")
    }

    @Test("looksLikeHotkey recognizes bare keys")
    func looksLikeHotkeyBare() {
        #expect(HotkeyCombo.looksLikeHotkey("~j"))
        #expect(!HotkeyCombo.looksLikeHotkey("notakey"))
    }

    // MARK: - Matching

    @Test("exact combo matches equal modifiers only")
    func exactMatching() {
        let combo = HotkeyCombo(modifiers: .control, key: "j")
        let registration = GlobalHotkeyManager.Registration(combo: combo, handler: {}, options: [])
        #expect(registration.matches(eventModifiers: .control, isSelfInjected: false))
        #expect(!registration.matches(eventModifiers: [.control, .shift], isSelfInjected: false))
        #expect(!registration.matches(eventModifiers: [], isSelfInjected: false))
    }

    @Test("wildcard combo matches extra modifiers")
    func wildcardMatching() {
        let combo = HotkeyCombo(modifiers: .control, key: "j")
        let registration = GlobalHotkeyManager.Registration(combo: combo, handler: {}, options: .wildcard)
        #expect(registration.matches(eventModifiers: [.control, .option], isSelfInjected: false))
        #expect(registration.matches(eventModifiers: .control, isSelfInjected: false))
        #expect(!registration.matches(eventModifiers: [], isSelfInjected: false))
        #expect(!registration.matches(eventModifiers: .option, isSelfInjected: false))
    }

    @Test("useHook suppresses self-injected events")
    func useHookMatching() {
        let combo = HotkeyCombo(modifiers: .control, key: "j")
        let registration = GlobalHotkeyManager.Registration(combo: combo, handler: {}, options: .useHook)
        #expect(!registration.matches(eventModifiers: .control, isSelfInjected: true))
        #expect(registration.matches(eventModifiers: .control, isSelfInjected: false))
    }

    @Test("passthrough does not affect matching")
    func passthroughMatching() {
        let combo = HotkeyCombo(modifiers: .control, key: "j")
        let plain = GlobalHotkeyManager.Registration(combo: combo, handler: {}, options: [])
        let withPassthrough = GlobalHotkeyManager.Registration(combo: combo, handler: {}, options: .passthrough)
        for injected in [true, false] {
            let plainResult = plain.matches(eventModifiers: .control, isSelfInjected: injected)
            let passthroughResult = withPassthrough.matches(eventModifiers: .control, isSelfInjected: injected)
            #expect(plainResult == passthroughResult)
        }
    }
}
