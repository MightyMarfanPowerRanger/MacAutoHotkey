import Testing
@testable import MacAutoHotkey

@Suite("Multi-line hotstring bodies")
struct MultiLineHotstringTests {
    @Test("plain form collects body lines joined with newlines")
    func plainFormMultiLine() throws {
        let script = try ScriptParser(source: "::btw::\n(\nfirst\nsecond\n)").parse()
        #expect(script.hotstrings.count == 1)
        let hotstring = try #require(script.hotstrings.first)
        #expect(hotstring.trigger == "btw")
        #expect(hotstring.replacement == "first\nsecond")
        #expect(hotstring.options.isEmpty)
    }

    @Test("options form preserves options with a multi-line body")
    func optionsFormMultiLine() throws {
        let script = try ScriptParser(source: ":C:btw::\n(\nfirst\n)").parse()
        #expect(script.hotstrings.count == 1)
        let hotstring = try #require(script.hotstrings.first)
        #expect(hotstring.trigger == "btw")
        #expect(hotstring.replacement == "first")
        #expect(hotstring.options.contains(.caseSensitive))
    }

    @Test("a next line that is not ( throws")
    func missingOpenParenThrows() {
        #expect(throws: AHKError.self) {
            try ScriptParser(source: "::btw::\n^j::MsgBox \"hi\"").parse()
        }
        #expect(throws: AHKError.self) {
            try ScriptParser(source: "::btw::\nMsgBox \"hi\"").parse()
        }
    }

    @Test("an unterminated body throws")
    func missingCloseParenThrows() {
        #expect(throws: AHKError.self) {
            try ScriptParser(source: "::btw::\n(\nfirst").parse()
        }
    }

    @Test("an empty body produces an empty replacement")
    func emptyBodyIsEmptyReplacement() throws {
        let script = try ScriptParser(source: "::btw::\n(\n)").parse()
        #expect(script.hotstrings.count == 1)
        #expect(script.hotstrings.first?.replacement == "")
    }

    @Test("a multi-line hotstring followed by a hotkey parses both")
    func multiLineThenHotkey() throws {
        let script = try ScriptParser(source: "::btw::\n(\nfirst\nsecond\n)\nj::Send \"x\"").parse()
        #expect(script.hotstrings.count == 1)
        #expect(script.hotkeys.count == 1)
        #expect(script.hotstrings.first?.replacement == "first\nsecond")
    }
}

@Suite("parseActionText (X hotstring action parsing)")
struct ParseActionTextTests {
    @Test("MsgBox parses to a msgBox action")
    func msgBoxAction() throws {
        let action = try ScriptParser.parseActionText("MsgBox \"hi\"")
        guard case .msgBox(let expression) = action else {
            Issue.record("Expected msgBox action, got \\(action)")
            return
        }
        guard case .literal(let value) = expression else {
            Issue.record("Expected literal expression, got \\(expression)")
            return
        }
        #expect(value == .string("hi"))
    }

    @Test("assignment parses to an assign action")
    func assignAction() throws {
        let action = try ScriptParser.parseActionText("x := 5")
        guard case .assign(let name, let expression) = action else {
            Issue.record("Expected assign action, got \\(action)")
            return
        }
        #expect(name == "x")
        guard case .literal(let value) = expression else {
            Issue.record("Expected literal expression, got \\(expression)")
            return
        }
        #expect(value == .number(5))
    }

    @Test("Sleep parses to a sleep action")
    func sleepAction() throws {
        let action = try ScriptParser.parseActionText("Sleep 100")
        guard case .sleep(let expression) = action else {
            Issue.record("Expected sleep action, got \\(action)")
            return
        }
        guard case .literal(let value) = expression else {
            Issue.record("Expected literal expression, got \\(expression)")
            return
        }
        #expect(value == .number(100))
    }

    @Test("unsupported text throws")
    func unsupportedTextThrows() {
        #expect(throws: AHKError.self) {
            _ = try ScriptParser.parseActionText("nonsense")
        }
    }
}
