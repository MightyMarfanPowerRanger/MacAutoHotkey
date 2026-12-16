import Foundation

struct AHKScript {
    var topLevelActions: [Action]
    var hotkeys: [HotkeyDeclaration]
    var hotstrings: [HotstringDeclaration]

    var requiresAccessibility: Bool {
        !hotkeys.isEmpty || !hotstrings.isEmpty || topLevelActions.contains { $0.requiresAccessibility }
    }
}

struct HotkeyOptions: OptionSet {
    let rawValue: Int

    static let wildcard = HotkeyOptions(rawValue: 1 << 0)
    static let passthrough = HotkeyOptions(rawValue: 1 << 1)
    static let useHook = HotkeyOptions(rawValue: 1 << 2)
}

struct HotkeyDeclaration {
    var combo: HotkeyCombo
    var actions: [Action]
    var options: HotkeyOptions = HotkeyOptions()
    var sourceLine: Int
}

struct HotstringOptions: OptionSet {
    let rawValue: Int

    static let caseSensitive = HotstringOptions(rawValue: 1 << 0) // C
    static let autoTrigger = HotstringOptions(rawValue: 1 << 1) // *
    static let insideWord = HotstringOptions(rawValue: 1 << 2) // ?
    static let omitEndingChar = HotstringOptions(rawValue: 1 << 3) // O
    static let noBackspace = HotstringOptions(rawValue: 1 << 4) // B0
    static let execute = HotstringOptions(rawValue: 1 << 5) // X
    static let sendRaw = HotstringOptions(rawValue: 1 << 6) // T
    static let rawReplacement = HotstringOptions(rawValue: 1 << 7) // R
    static let sendInput = HotstringOptions(rawValue: 1 << 8) // SI
    static let sendEvent = HotstringOptions(rawValue: 1 << 9) // SE
    static let resetOnMouseClick = HotstringOptions(rawValue: 1 << 10) // Z
}

struct HotstringDeclaration {
    var trigger: String
    var replacement: String
    var sourceLine: Int
    var options: HotstringOptions = []
    var keyDelayMilliseconds: Int? = nil
}

enum Action {
    case assign(name: String, expression: Expression)
    case ifBlock(condition: Expression, actions: [Action])
    case loop(count: Expression, actions: [Action])
    case msgBox(Expression)
    case send(Expression)
    case mouseMove(x: Expression, y: Expression)
    case click(x: Expression?, y: Expression?)
    case sleep(milliseconds: Expression)

    var requiresAccessibility: Bool {
        switch self {
        case .assign, .msgBox, .sleep:
            false
        case .send, .mouseMove, .click:
            true
        case .ifBlock(_, let actions), .loop(_, let actions):
            actions.contains { $0.requiresAccessibility }
        }
    }
}

indirect enum Expression {
    case literal(AHKValue)
    case variable(String)
    case unary(operator: UnaryOperator, expression: Expression)
    case binary(left: Expression, operator: BinaryOperator, right: Expression)
}

enum UnaryOperator {
    case not
    case negative
}

enum BinaryOperator {
    case add
    case subtract
    case multiply
    case divide
    case concatenate
    case equal
    case notEqual
    case lessThan
    case lessThanOrEqual
    case greaterThan
    case greaterThanOrEqual
    case and
    case or
}
