import Testing
@testable import MacAutoHotkey

@Suite("Hotstring option parsing")
struct HotstringOptionsTests {
    private func parseHotstring(_ line: String) throws -> HotstringDeclaration {
        let script = try ScriptParser(source: line).parse()
        #expect(script.hotstrings.count == 1)
        return try #require(script.hotstrings.first)
    }

    @Test("plain form parses trigger and replacement with no options")
    func plainForm() throws {
        let hotstring = try parseHotstring("::btw::be right back")
        #expect(hotstring.trigger == "btw")
        #expect(hotstring.replacement == "be right back")
        #expect(hotstring.options.isEmpty)
        #expect(hotstring.keyDelayMilliseconds == nil)
    }

    @Test("C option sets caseSensitive")
    func caseSensitiveOption() throws {
        let hotstring = try parseHotstring(":C:btw::x")
        #expect(hotstring.trigger == "btw")
        #expect(hotstring.options.contains(.caseSensitive))
        #expect(!hotstring.options.contains(.autoTrigger))
    }

    @Test("C and * combine caseSensitive + autoTrigger")
    func caseSensitiveAutoTriggerOptions() throws {
        let hotstring = try parseHotstring(":C*:btw::x")
        #expect(hotstring.options.contains(.caseSensitive))
        #expect(hotstring.options.contains(.autoTrigger))
    }

    @Test("* option sets autoTrigger only")
    func autoTriggerOption() throws {
        let hotstring = try parseHotstring(":*:btw::x")
        #expect(hotstring.options.contains(.autoTrigger))
        #expect(!hotstring.options.contains(.caseSensitive))
    }

    @Test("? and O set insideWord + omitEndingChar")
    func insideWordOmitEndingCharOptions() throws {
        let hotstring = try parseHotstring(":?O:btw::x")
        #expect(hotstring.options.contains(.insideWord))
        #expect(hotstring.options.contains(.omitEndingChar))
    }

    @Test("B0 sets noBackspace")
    func noBackspaceOption() throws {
        let hotstring = try parseHotstring(":B0:btw::x")
        #expect(hotstring.options.contains(.noBackspace))
    }

    @Test("X sets execute")
    func executeOption() throws {
        let hotstring = try parseHotstring(":X:btw::MsgBox \"hi\"")
        #expect(hotstring.options.contains(.execute))
        #expect(hotstring.replacement == "MsgBox \"hi\"")
    }

    @Test("T and R set sendRaw + rawReplacement")
    func sendRawRawReplacementOptions() throws {
        let hotstring = try parseHotstring(":T:R:btw::x")
        #expect(hotstring.trigger == "btw")
        #expect(hotstring.options.contains(.sendRaw))
        #expect(hotstring.options.contains(.rawReplacement))
    }

    @Test("SI sets sendInput")
    func sendInputOption() throws {
        let hotstring = try parseHotstring(":SI:btw::x")
        #expect(hotstring.options.contains(.sendInput))
        #expect(!hotstring.options.contains(.sendEvent))
    }

    @Test("SE sets sendEvent")
    func sendEventOption() throws {
        let hotstring = try parseHotstring(":SE:btw::x")
        #expect(hotstring.options.contains(.sendEvent))
        #expect(!hotstring.options.contains(.sendInput))
    }

    @Test("Z sets resetOnMouseClick")
    func resetOnMouseClickOption() throws {
        let hotstring = try parseHotstring(":Z:btw::x")
        #expect(hotstring.options.contains(.resetOnMouseClick))
    }

    @Test("options form with empty options parses trigger")
    func emptyOptionsForm() throws {
        let hotstring = try parseHotstring(":btw::x")
        #expect(hotstring.trigger == "btw")
        #expect(hotstring.replacement == "x")
        #expect(hotstring.options.isEmpty)
    }

    @Test("combined options parse together")
    func combinedOptions() throws {
        let hotstring = try parseHotstring(":C*?O:btw::x")
        #expect(hotstring.trigger == "btw")
        #expect(hotstring.options.contains(.caseSensitive))
        #expect(hotstring.options.contains(.autoTrigger))
        #expect(hotstring.options.contains(.insideWord))
        #expect(hotstring.options.contains(.omitEndingChar))
    }

    @Test("K alone sets key delay of 10 ms")
    func keyDelayDefault() throws {
        let hotstring = try parseHotstring(":K:btw::x")
        #expect(hotstring.keyDelayMilliseconds == 10)
    }

    @Test("K20 sets key delay of 20 ms")
    func keyDelayExplicit() throws {
        let hotstring = try parseHotstring(":K20:btw::x")
        #expect(hotstring.keyDelayMilliseconds == 20)
    }

    @Test("K0 sets key delay of 0 ms")
    func keyDelayZero() throws {
        let hotstring = try parseHotstring(":K0:btw::x")
        #expect(hotstring.keyDelayMilliseconds == 0)
    }

    @Test("unknown option throws")
    func unknownOptionThrows() {
        do {
            _ = try ScriptParser(source: ":Q:btw::x").parse()
            Issue.record("Expected parse error for unknown option Q")
        } catch let error as AHKError {
            #expect(error.message.contains("Unknown hotstring option"))
        } catch {
            Issue.record("Expected AHKError, got \(error)")
        }
    }

    @Test("B without 0 throws")
    func bareBThrows() {
        do {
            _ = try ScriptParser(source: ":B1:btw::x").parse()
            Issue.record("Expected parse error for invalid B option")
        } catch let error as AHKError {
            #expect(error.message.contains("Unknown hotstring option") || error.message.contains("Invalid"))
        } catch {
            Issue.record("Expected AHKError, got \(error)")
        }
    }

    @Test("S without I or E throws")
    func invalidSThrows() {
        do {
            _ = try ScriptParser(source: ":SX:btw::x").parse()
            Issue.record("Expected parse error for invalid S option")
        } catch let error as AHKError {
            #expect(error.message.contains("Unknown hotstring option") || error.message.contains("Invalid"))
        } catch {
            Issue.record("Expected AHKError, got \(error)")
        }
    }

    @Test("empty replacement without block still parses")
    func emptyReplacementParses() throws {
        let hotstring = try parseHotstring("::btw::")
        #expect(hotstring.trigger == "btw")
        #expect(hotstring.replacement == "")
    }

    @Test("plain hotstring and hotkey coexist")
    func hotstringHotkeyCoexist() throws {
        let script = try ScriptParser(source: "::x::y\n^j::MsgBox \"hi\"").parse()
        #expect(script.hotstrings.count == 1)
        #expect(script.hotkeys.count == 1)
        #expect(script.hotstrings.first?.trigger == "x")
    }

    @Test("line without leading colons is not a hotstring")
    func nonHotstringLine() throws {
        let script = try ScriptParser(source: "^j::MsgBox \"hi\"").parse()
        #expect(script.hotstrings.isEmpty)
        #expect(script.hotkeys.count == 1)
    }
}
