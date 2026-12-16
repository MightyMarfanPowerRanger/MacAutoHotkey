import Foundation

final class ScriptParser {
    private let fileName: String
    private var lines: [SourceLine]
    private var index = 0

    init(source: String, fileName: String = "<memory>") {
        self.fileName = fileName
        self.lines = source
            .split(separator: "\n", omittingEmptySubsequences: false)
            .enumerated()
            .map { SourceLine(number: $0.offset + 1, text: String($0.element)) }
    }

    func parse() throws -> AHKScript {
        var topLevelActions: [Action] = []
        var hotkeys: [HotkeyDeclaration] = []
        var hotstrings: [HotstringDeclaration] = []

        while let line = nextMeaningfulLine() {
            if let hotstring = try parseHotstring(line) {
                hotstrings.append(hotstring)
                continue
            }

            if let hotkey = try parseHotkey(line) {
                hotkeys.append(hotkey)
                continue
            }

            if isDirective(line.text) {
                continue
            }

            topLevelActions.append(try parseAction(line.text, lineNumber: line.number))
        }

        return AHKScript(topLevelActions: topLevelActions, hotkeys: hotkeys, hotstrings: hotstrings)
    }

    private func nextMeaningfulLine() -> SourceLine? {
        while index < lines.count {
            let line = lines[index]
            index += 1
            let trimmed = stripComment(line.text).trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return SourceLine(number: line.number, text: trimmed)
            }
        }
        return nil
    }

    private func parseHotkey(_ line: SourceLine) throws -> HotkeyDeclaration? {
        guard let range = line.text.range(of: "::") else {
            return nil
        }

        let lhs = String(line.text[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        guard HotkeyCombo.looksLikeHotkey(lhs) else {
            return nil
        }

        let (options, comboText) = HotkeyCombo.splitOptions(from: lhs)
        let combo = try HotkeyCombo.parse(comboText)
        let rhs = String(line.text[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        let actions: [Action]
        if rhs.isEmpty {
            actions = try parseBlockActions(startingAt: line.number)
        } else {
            actions = [try parseAction(rhs, lineNumber: line.number)]
        }
        return HotkeyDeclaration(combo: combo, actions: actions, options: options, sourceLine: line.number)
    }

    private func parseHotstring(_ line: SourceLine) throws -> HotstringDeclaration? {
        let parts = line.text.split(separator: "::", omittingEmptySubsequences: false)

        var trigger: String
        var replacement: String
        var options = HotstringOptions()
        var keyDelayMilliseconds: Int? = nil

        if parts.first?.isEmpty == true {
            // Plain form: "::btw::text"
            guard parts.count >= 3 else {
                return nil
            }
            trigger = String(parts[1])
            replacement = parts.dropFirst(2).joined(separator: "::")
        } else if let first = parts.first, first.hasPrefix(":") {
            // Options form: ":C*:btw::text"
            guard parts.count >= 2 else {
                return nil
            }
            let segments = first.split(separator: ":", omittingEmptySubsequences: false)
            guard segments.count >= 2 else {
                return nil
            }
            // segments[0] is empty (text before the leading colon); the trigger is the
            // last segment; everything between is the options string ("T:R" -> "TR").
            let optionsString = segments.dropFirst().dropLast().joined()
            (options, keyDelayMilliseconds) = try parseHotstringOptions(optionsString, line: line.number)
            trigger = String(segments[segments.count - 1])
            replacement = parts.dropFirst(1).joined(separator: "::")
        } else {
            return nil
        }

        guard !trigger.isEmpty else {
            throw parseError("Hotstring trigger cannot be empty.", line: line.number)
        }

        if replacement.isEmpty, let bodyStart = nextMeaningfulLine() {
            // Multi-line form: an empty replacement expects "(" on the next
            // meaningful line, with the body collected until a line that is
            // exactly ")".
            guard bodyStart.text == "(" else {
                throw parseError("Expected '(' to start multi-line hotstring replacement.", line: line.number)
            }
            var bodyLines: [String] = []
            var sawClosingParen = false
            while let bodyLine = nextMeaningfulLine() {
                if bodyLine.text == ")" {
                    sawClosingParen = true
                    break
                }
                bodyLines.append(bodyLine.text)
            }
            guard sawClosingParen else {
                throw parseError("Missing closing ')' for multi-line hotstring.", line: line.number)
            }
            replacement = bodyLines.joined(separator: "\n")
        }

        return HotstringDeclaration(
            trigger: trigger,
            replacement: replacement,
            sourceLine: line.number,
            options: options,
            keyDelayMilliseconds: keyDelayMilliseconds
        )
    }

    private func parseHotstringOptions(_ text: String, line: Int) throws -> (HotstringOptions, Int?) {
        var options = HotstringOptions()
        var keyDelayMilliseconds: Int? = nil
        let characters = Array(text)
        var index = 0

        while index < characters.count {
            let character = characters[index]
            switch character {
            case "C":
                options.insert(.caseSensitive)
            case "*":
                options.insert(.autoTrigger)
            case "?":
                options.insert(.insideWord)
            case "O":
                options.insert(.omitEndingChar)
            case "X":
                options.insert(.execute)
            case "T":
                options.insert(.sendRaw)
            case "R":
                options.insert(.rawReplacement)
            case "Z":
                options.insert(.resetOnMouseClick)
            case "B":
                guard index + 1 < characters.count, characters[index + 1] == "0" else {
                    throw parseError("Invalid hotstring option 'B' (must be B0).", line: line)
                }
                options.insert(.noBackspace)
                index += 1
            case "S":
                guard index + 1 < characters.count,
                      characters[index + 1] == "I" || characters[index + 1] == "E" else {
                    throw parseError("Invalid hotstring option 'S' (must be SI or SE).", line: line)
                }
                options.insert(characters[index + 1] == "I" ? .sendInput : .sendEvent)
                index += 1
            case "K":
                var digits = ""
                var next = index + 1
                while next < characters.count, characters[next].isASCII, characters[next].isNumber {
                    digits.append(characters[next])
                    next += 1
                }
                if digits.isEmpty {
                    keyDelayMilliseconds = 10
                } else if let value = Int(digits) {
                    keyDelayMilliseconds = value
                } else {
                    throw parseError("Invalid hotstring option 'K\(digits)'.", line: line)
                }
                index = next - 1
            default:
                throw parseError("Unknown hotstring option '\(character)'.", line: line)
            }
            index += 1
        }

        return (options, keyDelayMilliseconds)
    }

    private func parseBlockActions(startingAt lineNumber: Int) throws -> [Action] {
        var actions: [Action] = []
        var sawBrace = false

        while let line = nextMeaningfulLine() {
            if line.text == "{" {
                sawBrace = true
                continue
            }
            if line.text == "}" || line.text.caseInsensitiveCompare("Return") == .orderedSame {
                return actions
            }
            if HotkeyCombo.lineStartsWithHotkey(line.text) || line.text.hasPrefix("::") || line.text.hasPrefix(":") {
                index -= 1
                if sawBrace {
                    throw parseError("Missing closing } for hotkey block.", line: lineNumber)
                }
                return actions
            }
            actions.append(try parseAction(line.text, lineNumber: line.number))
        }

        return actions
    }

    /// Parses a single action statement from text. Used by the runtime for
    /// X hotstring replacements via `parseActionText`.
    static func parseActionText(_ text: String) throws -> Action {
        try ScriptParser(source: text, fileName: "<hotstring>")
            .parseAction(text.trimmingCharacters(in: .whitespaces), lineNumber: 1)
    }

    func parseAction(_ text: String, lineNumber: Int) throws -> Action {
        if text.caseInsensitiveCompare("if") == .orderedSame || text.lowercased().hasPrefix("if ") {
            let conditionText = String(text.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            guard !conditionText.isEmpty else {
                throw parseError("If expects a condition.", line: lineNumber)
            }
            return .ifBlock(
                condition: try parseExpression(conditionText, lineNumber: lineNumber),
                actions: try parseActionBody(startingAt: lineNumber)
            )
        }

        if text.caseInsensitiveCompare("loop") == .orderedSame || text.lowercased().hasPrefix("loop ") {
            let countText = String(text.dropFirst(4)).trimmingCharacters(in: .whitespaces)
            guard !countText.isEmpty else {
                throw parseError("Loop currently expects an iteration count.", line: lineNumber)
            }
            return .loop(
                count: try parseExpression(countText, lineNumber: lineNumber),
                actions: try parseActionBody(startingAt: lineNumber)
            )
        }

        if let assignment = text.range(of: ":=") {
            let name = String(text[..<assignment.lowerBound]).trimmingCharacters(in: .whitespaces)
            guard isIdentifier(name) else {
                throw parseError("Invalid assignment target '\(name)'.", line: lineNumber)
            }
            let expression = try parseExpression(String(text[assignment.upperBound...]), lineNumber: lineNumber)
            return .assign(name: name, expression: expression)
        }

        let call = splitFunctionLikeCommand(text)
        switch call.name.lowercased() {
        case "msgbox":
            return .msgBox(try parseExpression(call.arguments.joined(separator: " "), lineNumber: lineNumber))
        case "send":
            return .send(try parseExpression(call.arguments.joined(separator: " "), lineNumber: lineNumber))
        case "mousemove":
            guard call.arguments.count >= 2 else {
                throw parseError("MouseMove expects x and y.", line: lineNumber)
            }
            return .mouseMove(
                x: try parseExpression(call.arguments[0], lineNumber: lineNumber),
                y: try parseExpression(call.arguments[1], lineNumber: lineNumber)
            )
        case "click":
            if call.arguments.isEmpty {
                return .click(x: nil, y: nil)
            }
            guard call.arguments.count >= 2 else {
                throw parseError("Click expects either no arguments or x and y.", line: lineNumber)
            }
            return .click(
                x: try parseExpression(call.arguments[0], lineNumber: lineNumber),
                y: try parseExpression(call.arguments[1], lineNumber: lineNumber)
            )
        case "sleep":
            guard let first = call.arguments.first else {
                throw parseError("Sleep expects milliseconds.", line: lineNumber)
            }
            return .sleep(milliseconds: try parseExpression(first, lineNumber: lineNumber))
        default:
            throw parseError("Unsupported statement '\(text)'.", line: lineNumber)
        }
    }

    private func parseExpression(_ raw: String, lineNumber: Int) throws -> Expression {
        do {
            return try ExpressionParser(source: raw).parse()
        } catch let error as AHKError {
            throw parseError(error.message, line: lineNumber)
        } catch {
            throw parseError("Unsupported expression '\(raw.trimmingCharacters(in: .whitespaces))'.", line: lineNumber)
        }
    }

    private func parseActionBody(startingAt lineNumber: Int) throws -> [Action] {
        guard let line = nextMeaningfulLine() else {
            throw parseError("Expected action body.", line: lineNumber)
        }

        if line.text == "{" {
            return try parseBracedActions(startingAt: lineNumber)
        }

        if line.text == "}" {
            throw parseError("Unexpected }.", line: line.number)
        }

        return [try parseAction(line.text, lineNumber: line.number)]
    }

    private func parseBracedActions(startingAt lineNumber: Int) throws -> [Action] {
        var actions: [Action] = []

        while let line = nextMeaningfulLine() {
            if line.text == "}" {
                return actions
            }
            actions.append(try parseAction(line.text, lineNumber: line.number))
        }

        throw parseError("Missing closing }.", line: lineNumber)
    }

    private func splitFunctionLikeCommand(_ text: String) -> (name: String, arguments: [String]) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if let open = trimmed.firstIndex(of: "("), trimmed.hasSuffix(")") {
            let name = String(trimmed[..<open]).trimmingCharacters(in: .whitespaces)
            let inside = String(trimmed[trimmed.index(after: open)..<trimmed.index(before: trimmed.endIndex)])
            return (name, splitArguments(inside))
        }

        let pieces = trimmed.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" })
        let name = pieces.first.map(String.init) ?? trimmed
        let rest = pieces.count > 1 ? String(pieces[1]) : ""
        return (name, rest.isEmpty ? [] : splitArguments(rest))
    }

    private func splitArguments(_ text: String) -> [String] {
        var args: [String] = []
        var current = ""
        var inString = false
        var previous: Character?

        for char in text {
            if char == "\"" && previous != "`" {
                inString.toggle()
            }
            if char == "," && !inString {
                args.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(char)
            }
            previous = char
        }

        if !current.trimmingCharacters(in: .whitespaces).isEmpty {
            args.append(current.trimmingCharacters(in: .whitespaces))
        }
        return args
    }

    private func stripComment(_ text: String) -> String {
        var result = ""
        var inString = false
        var previous: Character?

        for char in text {
            if char == "\"" && previous != "`" {
                inString.toggle()
            }
            if char == ";" && !inString {
                break
            }
            result.append(char)
            previous = char
        }
        return result
    }

    private func unescapeString(_ text: String) -> String {
        text
            .replacingOccurrences(of: "``", with: "`")
            .replacingOccurrences(of: "`n", with: "\n")
            .replacingOccurrences(of: "`t", with: "\t")
            .replacingOccurrences(of: "`\"", with: "\"")
    }

    private func isDirective(_ text: String) -> Bool {
        text.hasPrefix("#")
    }

    private func isIdentifier(_ text: String) -> Bool {
        guard let first = text.first, first.isLetter || first == "_" else {
            return false
        }
        return text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    private func parseError(_ message: String, line: Int) -> AHKError {
        AHKError("\(fileName):\(line): \(message)")
    }
}

private struct SourceLine {
    var number: Int
    var text: String
}
