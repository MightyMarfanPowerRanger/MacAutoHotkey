import CoreGraphics
import Foundation

final class CommandLineInterface {
    func run(arguments: [String]) throws {
        let args = Array(arguments.dropFirst())

        if args.isEmpty || args.contains("--help") || args.contains("-h") {
            printHelp()
            return
        }

        if args.contains("--check-accessibility") {
            let automation = MacAutomation()
            if automation.hasAccessibilityPermission(prompt: true) {
                print("Accessibility permission is granted.")
            } else {
                print("Accessibility permission is not granted. Enable it in System Settings > Privacy & Security > Accessibility.")
            }
            return
        }

        if args.contains("--debug-keys") {
            let manager = GlobalHotkeyManager()
            manager.observeAllEvents { event in
                let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
                let name = KeyCodeMap.keyNamesByCode[CGKeyCode(keyCode)] ?? "?"
                let injected = event.getIntegerValueField(.eventSourceUserData) == MacAutomation.eventSourceUserData
                let liveness = event.getIntegerValueField(.eventSourceUserData) == 0x4D41484C
                print("type=\(event.type.rawValue) keycode=\(keyCode) name=\(name) flags=\(event.flags) injected=\(injected) probe=\(liveness)")
            }
            try manager.start()
            print("Dumping raw key events. Press Ctrl+C to stop.")
            RunLoop.main.run()
            return
        }

        if args.contains("--check-script") {
            guard let scriptPath = args.first(where: { !$0.hasPrefix("-") }) else {
                throw AHKError("Missing script path.")
            }
            let script = try loadScript(at: scriptPath)
            print("Script OK: \(scriptPath)")
            print("Top-level actions: \(script.topLevelActions.count)")
            print("Hotkeys: \(script.hotkeys.count)")
            print("Hotstrings: \(script.hotstrings.count)")
            return
        }

        if let layoutIndex = args.firstIndex(of: "--keyboard-layout") {
            let characters = args.indices.contains(layoutIndex + 1) ? args[layoutIndex + 1] : "aAzZ0123456789äöüÄÖÜß.,;:-_+*#'\"!?()[]{}<>/\\@€ "
            printKeyboardLayout(characters: characters)
            return
        }

        guard let scriptPath = args.first(where: { !$0.hasPrefix("-") }) else {
            throw AHKError("Missing script path.")
        }

        let script = try loadScript(at: scriptPath)

        let runtime = AHKScriptingRuntime(
            script: script,
            automation: MacAutomation(),
            hotkeyManager: GlobalHotkeyManager(),
            hotstringManager: HotstringManager()
        )

        // Persistent runs get a menu-bar presence (Stop Script / Quit) and a
        // built-in Ctrl+Q quit, so the process never needs Activity Monitor.
        if runtime.isPersistent {
            let statusItem = CLIStatusItem(title: scriptPath) { [weak runtime] in
                runtime?.stop()
                exit(0)
            }
            statusItem.install()
            runtime.onQuitRequested = { exit(0) }
        }

        try runtime.start()
    }

    private func loadScript(at scriptPath: String) throws -> AHKScript {
        let source = try String(contentsOfFile: scriptPath, encoding: .utf8)
        let parser = ScriptParser(source: source, fileName: scriptPath)
        return try parser.parse()
    }

    private func printHelp() {
        print("""
        macahk - experimental AutoHotkey v2 style runtime for macOS

        Usage:
          macahk <script.ahk>
          macahk --check-script <script.ahk>
          macahk --keyboard-layout [characters]
          macahk --check-accessibility
          macahk --debug-keys

        This prototype supports a focused v2-style subset:
          hotkeys, hotstrings, := variables, MsgBox, Send, MouseMove, Click, Sleep
        """)
    }

    private func printKeyboardLayout(characters: String) {
        let layout = KeyboardLayout()
        print("Keyboard layout: \(layout.inputSourceName)")
        for entry in layout.describe(characters: characters) {
            if let mapping = entry.mapping {
                print("\(entry.character): keyCode=\(mapping.keyCode) flags=\(describe(mapping.flags))")
            } else {
                print("\(entry.character): pasteboard fallback")
            }
        }
    }

    private func describe(_ flags: CGEventFlags) -> String {
        var names: [String] = []
        if flags.contains(.maskShift) { names.append("shift") }
        if flags.contains(.maskAlternate) { names.append("option") }
        if flags.contains(.maskControl) { names.append("control") }
        if flags.contains(.maskCommand) { names.append("command") }
        return names.isEmpty ? "none" : names.joined(separator: "+")
    }
}
