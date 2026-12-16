import AppKit
import Foundation

struct HotkeyCombo: Hashable, CustomStringConvertible {
    var modifiers: ModifierSet
    var key: String
    /// For AHK custom combos ("prefix & key"): the first key, which must be
    /// held while the second is pressed. Nil for normal hotkeys.
    var prefixKey: String? = nil

    var description: String {
        if let prefixKey {
            return "\(modifiers.description)\(prefixKey) & \(key)"
        }
        return "\(modifiers.description)\(key)"
    }

    static func parse(_ text: String) throws -> HotkeyCombo {
        var modifiers = ModifierSet()
        var remainder = text.trimmingCharacters(in: .whitespaces)

        while let first = remainder.first {
            switch first {
            case "^":
                modifiers.insert(.control)
            case "!":
                modifiers.insert(.option)
            case "+":
                modifiers.insert(.shift)
            case "#":
                modifiers.insert(.command)
            default:
                let comboText = remainder.trimmingCharacters(in: .whitespaces)
                guard !comboText.isEmpty else {
                    throw AHKError("Hotkey '\(text)' has no key.")
                }
                if comboText.contains("&") {
                    return try parseMultiKey(comboText, modifiers: modifiers, original: text)
                }
                let key = normalizeKeyName(comboText)
                guard KeyCodeMap.namedKeys[key] != nil || KeyCodeMap.mouseButtons[key] != nil else {
                    throw AHKError("Unsupported hotkey key '\(key)' in '\(text)'.")
                }
                return HotkeyCombo(modifiers: modifiers, key: key)
            }
            remainder.removeFirst()
        }

        throw AHKError("Hotkey '\(text)' has no key.")
    }

    /// Parses "prefix & key" custom combos. Modifiers bind to the prefix side
    /// only (AHK rule: only the first key may carry modifiers).
    private static func parseMultiKey(_ comboText: String, modifiers: ModifierSet, original: String) throws -> HotkeyCombo {
        let parts = comboText.split(separator: "&", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
            throw AHKError("Invalid multi-key combo '\(original)': expected 'prefix & key'.")
        }

        let prefix = normalizeKeyName(parts[0])
        guard KeyCodeMap.namedKeys[prefix] != nil || KeyCodeMap.mouseButtons[prefix] != nil else {
            throw AHKError("Unsupported hotkey key '\(prefix)' in '\(original)'.")
        }

        let key = normalizeKeyName(parts[1])
        guard KeyCodeMap.namedKeys[key] != nil || KeyCodeMap.mouseButtons[key] != nil else {
            throw AHKError("Unsupported hotkey key '\(key)' in '\(original)'.")
        }

        return HotkeyCombo(modifiers: modifiers, key: key, prefixKey: prefix)
    }

    static func splitOptions(from text: String) -> (options: HotkeyOptions, remainder: String) {
        var options = HotkeyOptions()
        var remainder = text.trimmingCharacters(in: .whitespaces)

        while let first = remainder.first {
            switch first {
            case "*":
                options.insert(.wildcard)
            case "~":
                options.insert(.passthrough)
            case "$":
                options.insert(.useHook)
            default:
                return (options, remainder)
            }
            remainder.removeFirst()
        }

        return (options, remainder)
    }

    static func looksLikeHotkey(_ text: String) -> Bool {
        let (_, remainder) = splitOptions(from: text)
        return (try? parse(remainder)) != nil
    }

    static func lineStartsWithHotkey(_ text: String) -> Bool {
        guard let range = text.range(of: "::") else {
            return false
        }
        return looksLikeHotkey(String(text[..<range.lowerBound]))
    }

    private static func normalizeKeyName(_ text: String) -> String {
        let lowercased = text.trimmingCharacters(in: .whitespaces).lowercased()
        return KeyCodeMap.canonicalName(for: lowercased) ?? lowercased
    }
}

struct ModifierSet: OptionSet, Hashable, CustomStringConvertible {
    let rawValue: Int

    static let control = ModifierSet(rawValue: 1 << 0)
    static let option = ModifierSet(rawValue: 1 << 1)
    static let shift = ModifierSet(rawValue: 1 << 2)
    static let command = ModifierSet(rawValue: 1 << 3)

    var description: String {
        var parts: [String] = []
        if contains(.control) { parts.append("^") }
        if contains(.option) { parts.append("!") }
        if contains(.shift) { parts.append("+") }
        if contains(.command) { parts.append("#") }
        return parts.joined()
    }

    static func from(eventFlags: CGEventFlags) -> ModifierSet {
        var modifiers = ModifierSet()
        if eventFlags.contains(.maskControl) { modifiers.insert(.control) }
        if eventFlags.contains(.maskAlternate) { modifiers.insert(.option) }
        if eventFlags.contains(.maskShift) { modifiers.insert(.shift) }
        if eventFlags.contains(.maskCommand) { modifiers.insert(.command) }
        return modifiers
    }
}
