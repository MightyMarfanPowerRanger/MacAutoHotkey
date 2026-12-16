import AppKit
import Foundation

struct HotkeyCombo: Hashable, CustomStringConvertible {
    var modifiers: ModifierSet
    var key: String
    /// For AHK custom combos ("prefix & key"): the first key, which must be
    /// held while the second is pressed. Nil for normal hotkeys.
    var prefixKey: String? = nil
    /// True for "key up::" hotkeys, which fire when the key is released.
    /// Part of Hashable identity: a key and its "key Up" variant are
    /// different hotkeys.
    var onKeyUp: Bool = false

    var description: String {
        var text: String
        if let prefixKey {
            text = "\(modifiers.description)\(prefixKey) & \(key)"
        } else {
            text = "\(modifiers.description)\(key)"
        }
        if onKeyUp {
            text += " up"
        }
        return text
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
                let (keyText, onKeyUp) = parseUpDownSuffix(comboText) ?? (comboText, false)
                let key = normalizeKeyName(keyText)
                guard KeyCodeMap.namedKeys[key] != nil || KeyCodeMap.mouseButtons[key] != nil || KeyCodeMap.wheelNames.contains(key) else {
                    throw AHKError("Unsupported hotkey key '\(key)' in '\(text)'.")
                }
                // Wheel events have no up-event, so a key-up wheel hotkey could
                // never fire — reject instead of silently never firing.
                guard !onKeyUp || !KeyCodeMap.wheelNames.contains(key) else {
                    throw AHKError("Wheel keys do not support the Up/Down suffix: '\(key)'.")
                }
                return HotkeyCombo(modifiers: modifiers, key: key, onKeyUp: onKeyUp)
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
        guard parseUpDownSuffix(parts[0]) == nil, parseUpDownSuffix(parts[1]) == nil else {
            throw AHKError("Custom combos do not support the Up/Down suffix.")
        }

        let prefix = normalizeKeyName(parts[0])
        // Wheel keys have no up-event, so a wheel prefix could never be
        // released and would arm the combo forever.
        guard !KeyCodeMap.wheelNames.contains(prefix) else {
            throw AHKError("Wheel keys are not supported in custom combos: '\(prefix)'.")
        }
        guard KeyCodeMap.namedKeys[prefix] != nil || KeyCodeMap.mouseButtons[prefix] != nil else {
            throw AHKError("Unsupported hotkey key '\(prefix)' in '\(original)'.")
        }

        let key = normalizeKeyName(parts[1])
        guard !KeyCodeMap.wheelNames.contains(key) else {
            throw AHKError("Wheel keys are not supported in custom combos: '\(key)'.")
        }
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

    /// Detects an AHK Up/Down suffix ("key up::" / "key down::"). The space
    /// before the word is required — "aUp" is a (bogus) key name, not a
    /// suffix. Returns the stripped key text and whether the hotkey fires on
    /// key-up, or nil when no suffix is present.
    private static func parseUpDownSuffix(_ text: String) -> (keyText: String, onKeyUp: Bool)? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let lowercased = trimmed.lowercased()
        if lowercased.hasSuffix(" up") {
            return (String(trimmed.dropLast(3)), true)
        }
        if lowercased.hasSuffix(" down") {
            return (String(trimmed.dropLast(5)), false)
        }
        return nil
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
