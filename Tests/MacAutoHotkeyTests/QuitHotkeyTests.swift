import Testing
@testable import MacAutoHotkey

@Suite("Built-in quit hotkey conflict decision")
struct QuitHotkeyTests {
    @Test("script claims the combo when it registers Ctrl+Q")
    func claimsWhenPresent() throws {
        let script = try ScriptParser(source: "^q::MsgBox \"x\"").parse()
        #expect(AHKScriptingRuntime.scriptClaimsQuitCombo(script.hotkeys))
    }

    @Test("options do not disambiguate the claim")
    func optionsStillClaim() throws {
        let script = try ScriptParser(source: "*~$^q::MsgBox \"x\"").parse()
        #expect(AHKScriptingRuntime.scriptClaimsQuitCombo(script.hotkeys))
    }

    @Test("key-up variant does not claim the combo")
    func keyUpDoesNotClaim() throws {
        let script = try ScriptParser(source: "^q up::MsgBox \"x\"").parse()
        #expect(!AHKScriptingRuntime.scriptClaimsQuitCombo(script.hotkeys))
    }

    @Test("other keys do not claim the combo")
    func otherKeysNoClaim() throws {
        let script = try ScriptParser(source: "^j::MsgBox \"x\"").parse()
        #expect(!AHKScriptingRuntime.scriptClaimsQuitCombo(script.hotkeys))
    }
}
