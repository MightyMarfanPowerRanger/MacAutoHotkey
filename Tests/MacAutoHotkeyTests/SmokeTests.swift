import Testing
@testable import MacAutoHotkey

@Suite("Parser smoke tests")
struct ParserSmokeTests {
    @Test("inline hotkey parses with modifier and action")
    func inlineHotkeyParses() throws {
        let script = try ScriptParser(source: "^j::MsgBox \"hi\"").parse()
        #expect(script.hotkeys.count == 1)
        let hotkey = try #require(script.hotkeys.first)
        #expect(hotkey.combo.modifiers.contains(.control))
        #expect(hotkey.combo.key == "j")
        if case .some(.msgBox(_)) = hotkey.actions.first {
            // expected action kind
        } else {
            Issue.record("Expected a MsgBox action")
        }
    }

    @Test("hotstring parses trigger and replacement")
    func hotstringParses() throws {
        let script = try ScriptParser(source: "::brb::be right back").parse()
        #expect(script.hotstrings.count == 1)
        let hotstring = try #require(script.hotstrings.first)
        #expect(hotstring.trigger == "brb")
        #expect(hotstring.replacement == "be right back")
    }

    @Test("block hotkey collects braced actions")
    func blockHotkeyParses() throws {
        let source = """
        ^!m::
        {
            MsgBox "one"
            MsgBox "two"
        }
        """
        let script = try ScriptParser(source: source).parse()
        #expect(script.hotkeys.count == 1)
        let hotkey = try #require(script.hotkeys.first)
        #expect(hotkey.actions.count == 2)
    }

    @Test("hotkey key aliases resolve to canonical names")
    func hotkeyAliasesResolve() throws {
        let source = """
        ^esc::MsgBox "a"
        ^del::MsgBox "b"
        +bs::MsgBox "c"
        ^return::MsgBox "d"
        """
        let script = try ScriptParser(source: source).parse()
        #expect(script.hotkeys.count == 4)
        let keys = script.hotkeys.map(\.combo.key)
        #expect(keys == ["escape", "delete", "backspace", "enter"])
    }

    @Test("options-form hotstring terminates a hotkey block like the plain form")
    func optionsFormHotstringTerminatesBlock() throws {
        let source = """
        ^j::
        MsgBox "one"
        :C:btw::be right back
        ^k::MsgBox "two"
        """
        let script = try ScriptParser(source: source).parse()
        #expect(script.hotkeys.count == 2)
        #expect(script.hotstrings.count == 1)
        let hotstring = try #require(script.hotstrings.first)
        #expect(hotstring.trigger == "btw")
        #expect(hotstring.options.contains(.caseSensitive))
    }
}
