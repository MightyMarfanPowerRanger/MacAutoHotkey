import CoreGraphics
import Foundation

final class HotstringManager {
    private var declarations: [HotstringDeclaration] = []
    private var buffer = ""
    private let maxBufferLength = 80
    private var replacementHandler: ((_ replacement: String, _ backspaceCount: Int) -> Void)?

    func register(
        _ declaration: HotstringDeclaration,
        replacementHandler: @escaping (_ replacement: String, _ backspaceCount: Int) -> Void
    ) {
        declarations.append(declaration)
        self.replacementHandler = replacementHandler
    }

    func attach(to hotkeyManager: GlobalHotkeyManager) {
        hotkeyManager.observeKeyEvents { [weak self] event in
            self?.record(event: event)
        }
    }

    func reset() {
        declarations.removeAll()
        buffer.removeAll()
        replacementHandler = nil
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
        guard declarations.contains(where: { $0.options.contains(.resetOnMouseClick) }) else {
            return
        }
        buffer.removeAll()
    }

    private func record(event: CGEvent) {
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
            // The buffer clears whether or not anything matched.
            if let match = bestMatch(requireAutoTrigger: false) {
                fire(match, consumedEndingCharacter: true)
            }
            buffer.removeAll()
            return
        }

        buffer.append(character)
        if buffer.count > maxBufferLength {
            buffer.removeFirst(buffer.count - maxBufferLength)
        }

        // Auto-trigger (*) hotstrings fire immediately after the trigger
        // text, no ending character needed. O has no effect here.
        if let match = bestMatch(requireAutoTrigger: true) {
            fire(match, consumedEndingCharacter: false)
            buffer.removeAll()
        }
    }

    /// AHK ending character: anything that is not a letter or number, with
    /// the apostrophe excluded so contractions don't split.
    private func isEndingCharacter(_ character: Character) -> Bool {
        !(character.isLetter || character.isNumber) && character != "'"
    }

    /// Longest-trigger match; ties go to the first registered declaration.
    /// Execute (X) declarations are stored but never match here (execution
    /// is wired at the runtime level in a later task).
    private func bestMatch(requireAutoTrigger: Bool) -> HotstringDeclaration? {
        var best: HotstringDeclaration?

        for declaration in declarations where !declaration.options.contains(.execute) {
            if requireAutoTrigger && !declaration.options.contains(.autoTrigger) {
                continue
            }
            guard matches(declaration) else {
                continue
            }
            if best == nil || declaration.trigger.count > best!.trigger.count {
                best = declaration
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

    private func fire(_ declaration: HotstringDeclaration, consumedEndingCharacter: Bool) {
        let backspaceCount: Int
        if declaration.options.contains(.noBackspace) {
            backspaceCount = 0
        } else if consumedEndingCharacter {
            backspaceCount = declaration.trigger.count
                + (declaration.options.contains(.omitEndingChar) ? 1 : 0)
        } else {
            backspaceCount = declaration.trigger.count
        }
        replacementHandler?(declaration.replacement, backspaceCount)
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
