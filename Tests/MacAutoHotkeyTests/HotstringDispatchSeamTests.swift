import Testing
@testable import MacAutoHotkey

@Suite("Per-declaration handler dispatch (regression: shared-handler slot)")
struct HotstringDispatchSeamTests {
    private final class Record {
        var calls: [(replacement: String, backspaceCount: Int)] = []
    }

    @Test("two hotstrings with different handlers each fire their own")
    func perDeclarationHandlers() throws {
        let manager = HotstringManager()
        let script = try ScriptParser(source: """
        ::btw::be right back
        ::omw::on my way
        """).parse()

        let first = Record()
        let second = Record()

        try #require(script.hotstrings.count == 2)
        manager.register(script.hotstrings[0]) { replacement, backspaceCount in
            first.calls.append((replacement, backspaceCount))
        }
        manager.register(script.hotstrings[1]) { replacement, backspaceCount in
            second.calls.append((replacement, backspaceCount))
        }

        manager.handleTyped(text: "btw ")
        manager.handleTyped(text: "omw ")

        #expect(first.calls.count == 1)
        #expect(first.calls[0].replacement == "be right back")
        #expect(first.calls[0].backspaceCount == 3)
        #expect(second.calls.count == 1)
        #expect(second.calls[0].replacement == "on my way")
        #expect(second.calls[0].backspaceCount == 3)
    }

    @Test("X and non-X hotstrings coexist without cross-firing")
    func mixedKindsCoexist() throws {
        let manager = HotstringManager()
        let script = try ScriptParser(source: """
        ::btw::be right back
        :X:omw::MsgBox "on my way"
        """).parse()

        let typed = Record()
        let executed = Record()

        try #require(script.hotstrings.count == 2)
        manager.register(script.hotstrings[0]) { replacement, backspaceCount in
            typed.calls.append((replacement, backspaceCount))
        }
        manager.register(script.hotstrings[1]) { replacement, backspaceCount in
            executed.calls.append((replacement, backspaceCount))
        }

        manager.handleTyped(text: "omw ")
        #expect(executed.calls.count == 1)
        #expect(executed.calls[0].replacement == "MsgBox \"on my way\"")
        #expect(typed.calls.isEmpty)

        manager.handleTyped(text: "btw ")
        #expect(typed.calls.count == 1)
        #expect(typed.calls[0].replacement == "be right back")
        #expect(executed.calls.count == 1)
    }
}
