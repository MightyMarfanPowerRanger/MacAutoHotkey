import CoreGraphics
import Foundation

final class HotstringManager {
    /// One entry per registered hotstring: declaration + its OWN handler.
    /// The handler is per-declaration because the runtime wires different
    /// behavior per hotstring (X executes an action, K captures its delay) —
    /// a shared handler slot silently mis-fires multi-hotstring scripts.
    private struct Registration {
        let declaration: HotstringDeclaration
        let handler: (_ replacement: String, _ backspaceCount: Int) -> Void
    }

    private var registrations: [Registration] = []
    private var buffer = ""
    private let maxBufferLength = 80

    func register(
        _ declaration: HotstringDeclaration,
        replacementHandler: @escaping (_ replacement: String, _ backspaceCount: Int) -> Void
    ) {
        registrations.append(Registration(declaration: declaration, handler: replacementHandler))
    }

    func attach(to hotkeyManager: GlobalHotkeyManager) {
        hotkeyManager.observeKeyEvents { [weak self] event in
            self?.record(event: event)
        }
    }

    func reset() {
        registrations.removeAll()
        buffer.removeAll()
    }

    /// Pure, unit-testable entry point: processes typed characters (one or
    /// many). All matching semantics live here so event extraction stays a
    /// thin shell around it.
    func handleTyped(text: String) {
        for character in text {
            handle(character: character)
        }
    }

    /// Z option: a mouse click clears the buffer when ANY declaration carries
    /// .resetOnMouseClick. Without a Z declaration, clicks leave the buffer
    /// alone.
    func handleMouseClick() {
        guard registrations.contains(where: { $0.declaration.options.contains(.resetOnMouseClick) }) else {
            return
        }
        buffer.removeAll()
    }

    private func record(event: CGEvent) {
        // Defense in depth: our own injected events (Send, hotstring
        // backspaces/replacements) must never feed the recognizer — AHK's
        // Send does not trigger hotstrings, and an injected re-match of the
        // just-fired trigger is the recursion path the clear-before-fire
        // ordering also guards against.
        if event.getIntegerValueField(.eventSourceUserData) == MacAutomation.eventSourceUserData {
            return
        }

        switch event.type {
        case .keyDown:
            guard let chars = event.characters, !chars.isEmpty else {
                return
            }
            handleTyped(text: chars)
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            handleMouseClick()
        default:
            return
        }
    }

    private func handle(character: Character) {
        if isEndingCharacter(character) {
            // Ending character: match against the buffer BEFORE this char.
            // Clear the buffer BEFORE firing: the handler may inject events
            // (backspaces, replacement text) that re-enter this observer
            // synchronously — with the old buffer still present, an X
            // hotstring's backspaces re-matched the trigger and recursed
            // into an infinite fire loop.
            if let match = bestMatch(requireAutoTrigger: false) {
                buffer.removeAll()
                fire(match, consumedEndingCharacter: true)
            } else {
                buffer.removeAll()
            }
            return
        }

        buffer.append(character)
        if buffer.count > maxBufferLength {
            buffer.removeFirst(buffer.count - maxBufferLength)
        }

        // Auto-trigger (*) hotstrings fire immediately after the trigger
        // text, no ending character needed. O has no effect here.
        if let match = bestMatch(requireAutoTrigger: true) {
            buffer.removeAll()
            fire(match, consumedEndingCharacter: false)
        }
    }

    /// AHK ending character: anything that is not a letter or number, with
    /// the apostrophe excluded so contractions don't split.
    private func isEndingCharacter(_ character: Character) -> Bool {
        !(character.isLetter || character.isNumber) && character != "'"
    }

    /// Longest-trigger match; ties go to the first registered declaration.
    /// Execute (X) declarations match like any other — the runtime handler
    /// decides what to run.
    private func bestMatch(requireAutoTrigger: Bool) -> Registration? {
        var best: Registration?

        for registration in registrations {
            if requireAutoTrigger && !registration.declaration.options.contains(.autoTrigger) {
                continue
            }
            guard matches(registration.declaration) else {
                continue
            }
            if best == nil || registration.declaration.trigger.count > best!.declaration.trigger.count {
                best = registration
            }
        }

        return best
    }

    private func matches(_ declaration: HotstringDeclaration) -> Bool {
        let trigger = declaration.trigger
        let caseSensitive = declaration.options.contains(.caseSensitive)
        let haystack = caseSensitive ? buffer : buffer.lowercased()
        let needle = caseSensitive ? trigger : trigger.lowercased()

        guard haystack.hasSuffix(needle) else {
            return false
        }

        guard !declaration.options.contains(.insideWord) else {
            return true
        }

        // Word boundary: the character immediately before the trigger must
        // not be a letter/number. A trigger at buffer start counts as a
        // boundary.
        let prefixLength = haystack.count - needle.count
        guard prefixLength > 0 else {
            return true
        }
        let before = haystack[haystack.index(haystack.startIndex, offsetBy: prefixLength - 1)]
        return !(before.isLetter || before.isNumber)
    }

    private func fire(_ registration: Registration, consumedEndingCharacter: Bool) {
        let declaration = registration.declaration
        let backspaceCount: Int
        if declaration.options.contains(.noBackspace) {
            backspaceCount = 0
        } else if consumedEndingCharacter {
            backspaceCount = declaration.trigger.count
                + (declaration.options.contains(.omitEndingChar) ? 1 : 0)
        } else {
            backspaceCount = declaration.trigger.count
        }
        registration.handler(declaration.replacement, backspaceCount)
    }
}

private extension CGEvent {
    var characters: String? {
        var length = 0
        keyboardGetUnicodeString(maxStringLength: 0, actualStringLength: &length, unicodeString: nil)
        guard length > 0 else {
            return nil
        }

        var buffer = [UniChar](repeating: 0, count: length)
        keyboardGetUnicodeString(maxStringLength: length, actualStringLength: &length, unicodeString: &buffer)
        return String(utf16CodeUnits: buffer, count: length)
    }
}
