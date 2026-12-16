import AppKit
import Foundation

/// Pure state machine tracking whether the event tap is still alive. The
/// watchdog timer posts a marker probe each tick and expects to see it flow
/// back through the tap; two consecutive un-seen probes mean macOS disabled
/// the tap (timeout or load) and it must be rebuilt.
struct TapLiveness {
    private(set) var missedProbes = 0

    mutating func probeSent() {
        missedProbes += 1
    }

    mutating func eventSeen() {
        missedProbes = 0
    }

    var needsRebuild: Bool {
        missedProbes >= 2
    }
}

/// Event tap + hotkey dispatch. All mutable state is confined to the main
/// thread: the tap's run loop source and the watchdog timer both run on the
/// main run loop, and handle() is only ever entered from the tap callback on
/// that thread (or directly from @MainActor tests). The class is @unchecked
/// Sendable for exactly that reason — the C tap callback and the @Sendable
/// timer block are invisible to the compiler's isolation analysis.
final class GlobalHotkeyManager: @unchecked Sendable {
    typealias Handler = () -> Void
    typealias KeyObserver = (CGEvent) -> Void

    struct Registration {
        let combo: HotkeyCombo
        let handler: Handler
        let options: HotkeyOptions
        /// Source line of the hotkey declaration, used in duplicate-conflict
        /// errors. Nil for programmatic registrations.
        let sourceLine: Int?

        init(combo: HotkeyCombo, handler: @escaping Handler, options: HotkeyOptions, sourceLine: Int? = nil) {
            self.combo = combo
            self.handler = handler
            self.options = options
            self.sourceLine = sourceLine
        }

        func matches(eventModifiers: ModifierSet, isSelfInjected: Bool) -> Bool {
            if isSelfInjected && options.contains(.useHook) {
                return false
            }
            if options.contains(.wildcard) {
                return combo.modifiers.isSubset(of: eventModifiers)
            }
            return combo.modifiers == eventModifiers
        }

        /// True when this registration's prefix key is pressed. AHK custom
        /// combos act as though they have the wildcard modifier by default:
        /// extra modifiers never block arming. The useHook + self-injection
        /// rule still applies.
        func isPrefixTrigger(forKey key: String, eventModifiers: ModifierSet, isSelfInjected: Bool) -> Bool {
            combo.prefixKey == key
                && !(isSelfInjected && options.contains(.useHook))
                && combo.modifiers.isSubset(of: eventModifiers)
        }

        /// True when the given key completes this multi-key combo. Modifiers on
        /// the completing event are ignored (AHK custom-combo semantics); only
        /// the useHook + self-injection rule applies.
        func completes(withKey key: String, isSelfInjected: Bool) -> Bool {
            combo.key == key && !(options.contains(.useHook) && isSelfInjected)
        }
    }

    private var registrations: [HotkeyCombo: Registration] = [:]
    private(set) var multiKeyRegistrations: [Registration] = []
    /// Multi-key combos currently armed (their prefix key is held down).
    private var activeMultiKeys: Set<HotkeyCombo> = []
    private var keyObservers: [KeyObserver] = []
    /// Diagnostic observers notified of EVERY tapped event type (used by
    /// `macahk --debug-keys`); separate from keyObservers so hotstring
    /// semantics are untouched.
    private var debugObservers: [KeyObserver] = []
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    /// Watchdog liveness state. Internal (settable) so dispatch tests can
    /// prime it via probeSent() — all mutation happens on the main thread.
    var liveness = TapLiveness()
    private var watchdogTimer: Timer?
    private let watchdogInterval: TimeInterval = 10
    /// User-data marker stamped on watchdog probe events ("MAHL").
    /// Distinct from MacAutomation.eventSourceUserData ("MAHK", 0x4D41484B).
    private static let livenessProbeUserData: Int64 = 0x4D41484C

    func register(combo: HotkeyCombo, options: HotkeyOptions = HotkeyOptions(), sourceLine: Int? = nil, handler: @escaping Handler) throws {
        if let existing = registrations[combo] {
            throw AHKError("Duplicate hotkey '\(combo.description)' at line \(sourceLine ?? 0) (first registered at line \(existing.sourceLine ?? 0)).")
        }
        let registration = Registration(combo: combo, handler: handler, options: options, sourceLine: sourceLine)
        registrations[combo] = registration
        if combo.prefixKey != nil {
            multiKeyRegistrations.append(registration)
        }
    }

    func observeKeyEvents(_ observer: @escaping KeyObserver) {
        keyObservers.append(observer)
    }

    /// Registers a diagnostic observer that sees every event the tap receives
    /// (key down/up, mouse down/up, scroll, flags-changed, probes). Intended
    /// for the CLI debug mode; production observers must use observeKeyEvents.
    func observeAllEvents(_ observer: @escaping KeyObserver) {
        debugObservers.append(observer)
    }

    func start() throws {
        guard eventTap == nil else {
            return
        }

        try createTap()
        startWatchdog()
    }

    /// Creates and enables the event tap and installs its run loop source on
    /// the main run loop. Shared by start() and the watchdog's rebuild path;
    /// registrations live in the manager, so a rebuild re-registers nothing.
    private func createTap() throws {
        let mask = (1 << CGEventType.null.rawValue)
            | (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
            | (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.leftMouseUp.rawValue)
            | (1 << CGEventType.rightMouseDown.rawValue)
            | (1 << CGEventType.rightMouseUp.rawValue)
            | (1 << CGEventType.otherMouseDown.rawValue)
            | (1 << CGEventType.otherMouseUp.rawValue)
            | (1 << CGEventType.scrollWheel.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: eventTapCallback,
            userInfo: refcon
        ) else {
            throw AHKError("Could not create keyboard event tap. Grant Accessibility/Input Monitoring permission and retry.")
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        if let runLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    /// Starts the repeating watchdog timer. The block fires on the main run
    /// loop; it captures an unmanaged reference (rather than `self`) because
    /// the manager retains the timer, and a strong self-capture in the timer
    /// block would create a retain cycle broken only by stop().
    private func startWatchdog() {
        guard watchdogTimer == nil else { return }
        let ref = Unmanaged.passUnretained(self)
        watchdogTimer = Timer.scheduledTimer(withTimeInterval: watchdogInterval, repeats: true) { _ in
            ref.takeUnretainedValue().watchdogTick()
        }
    }

    /// One watchdog tick: post a marker probe through the tap and, if two
    /// consecutive probes went unseen, tear the tap down and rebuild it.
    private func watchdogTick() {
        // If the tap is down because a rebuild failed, keep retrying the
        // rebuild every tick (missedProbes stays above the threshold).
        guard eventTap != nil || liveness.needsRebuild else { return }

        if eventTap != nil {
            // Post a null event stamped with our marker. If it can't be created,
            // skip this tick silently (log-free). CGEventPost returns void, so
            // there is no error code to check.
            if let probe = CGEvent(source: CGEventSource(stateID: .hidSystemState)) {
                probe.setIntegerValueField(.eventSourceUserData, value: Self.livenessProbeUserData)
                probe.post(tap: .cghidEventTap)
                liveness.probeSent()
            }
        }

        guard liveness.needsRebuild else { return }
        rebuildTap()
    }

    /// Watchdog recovery: invalidate the dead tap, then recreate it with the
    /// same logic as start(). Registrations persist, so nothing re-registers.
    /// A successful rebuild resets liveness; on failure a later tick retries.
    private func rebuildTap() {
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            CFMachPortInvalidate(eventTap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil

        // Conservative reset: a prefix keyUp missed during the dead-tap
        // window would leave a combo armed forever (phantom fires). Drop
        // armed prefixes rather than risk firing combos the user released.
        activeMultiKeys.removeAll()

        do {
            try createTap()
            liveness.eventSeen()
        } catch {
            // createTap failed (e.g. permissions revoked); missedProbes stays
            // above the threshold so a later tick can retry the rebuild.
        }
    }

    func stop() {
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            CFMachPortInvalidate(eventTap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        registrations.removeAll()
        multiKeyRegistrations.removeAll()
        activeMultiKeys.removeAll()
        keyObservers.removeAll()
        debugObservers.removeAll()
        // Hygiene: a stop()/start() cycle on the same manager must not carry
        // a stale miss count into a fresh, healthy tap.
        liveness = TapLiveness()
    }

    func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        debugObservers.forEach { $0(event) }

        // Watchdog: macOS disables the tap under load or on timeout and
        // delivers one of these events. Re-arm in-callback (the standard
        // response); liveness is NOT marked here — if the re-arm doesn't
        // stick, the probe flow dries up and the watchdog rebuilds anyway.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return nil
        }

        // Watchdog: our own liveness probe flowing back through the tap.
        // A null event stamped with the probe marker proves the tap is
        // alive; swallow it either way (null events are ignored by apps).
        if type == .null {
            if event.getIntegerValueField(.eventSourceUserData) == Self.livenessProbeUserData {
                liveness.eventSeen()
            }
            return nil
        }

        // Keyboard key-ups release held prefix keys and can fire "key up"
        // hotkeys. Key-up events are ALWAYS passed through — swallowing the
        // up while the down passed through could stick modifiers.
        if type == .keyUp {
            guard let key = keyName(for: event, type: type) else {
                return Unmanaged.passUnretained(event)
            }
            activeMultiKeys = activeMultiKeys.filter { $0.prefixKey != key }
            let modifiers = ModifierSet.from(eventFlags: event.flags)
            let isSelfInjected = event.getIntegerValueField(.eventSourceUserData) == MacAutomation.eventSourceUserData
            matchKeyUpHotkeys(modifiers: modifiers, key: key, event: event, isSelfInjected: isSelfInjected)
            return Unmanaged.passUnretained(event)
        }

        // Modifier keys (Shift/Ctrl/Opt/Cmd/CapsLock) arrive as flagsChanged,
        // not keyDown/keyUp. Synthesize press/release semantics: presses fire
        // keyDown hotkeys, releases fire key-up hotkeys. Never swallow either
        // — a swallowed flagsChanged would corrupt the modifier state. On
        // press, the key's own modifier flag is excluded from matching (AHK
        // matches the state BEFORE the key).
        if type == .flagsChanged {
            guard let key = keyName(for: event, type: type),
                  Self.modifierFlag(forKeyName: key) != nil else {
                return Unmanaged.passUnretained(event)
            }
            let modifiers = ModifierSet.from(eventFlags: event.flags)
            let isSelfInjected = event.getIntegerValueField(.eventSourceUserData) == MacAutomation.eventSourceUserData
            if let flag = Self.modifierFlag(forKeyName: key), event.flags.contains(flag) {
                let matchingModifiers = modifiers.subtracting(Self.modifierSet(forKeyName: key))
                _ = matchSingleKey(modifiers: matchingModifiers, key: key, event: event, isSelfInjected: isSelfInjected)
            } else {
                activeMultiKeys = activeMultiKeys.filter { $0.prefixKey != key }
                matchKeyUpHotkeys(modifiers: modifiers, key: key, event: event, isSelfInjected: isSelfInjected)
            }
            return Unmanaged.passUnretained(event)
        }

        // Mouse-ups never fire hotkeys; they release held prefix keys.
        if type == .leftMouseUp || type == .rightMouseUp || type == .otherMouseUp {
            if let key = keyName(for: event, type: type) {
                activeMultiKeys = activeMultiKeys.filter { $0.prefixKey != key }
            }
            return Unmanaged.passUnretained(event)
        }

        // Mouse wheel: the dominant axis maps to a wheel key name. Wheel
        // events repeat legitimately, so each event fires independently (no
        // auto-repeat suppression). Wheels can never be custom-combo keys,
        // so multi-key state is untouched, and key observers must not see
        // wheel events (hotstrings shouldn't react to scrolling).
        // Note: natural-scrolling direction quirks are documented at the
        // manual gate and deliberately not handled here.
        if type == .scrollWheel {
            let vertical = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
            let horizontal = event.getIntegerValueField(.scrollWheelEventDeltaAxis2)
            guard vertical != 0 || horizontal != 0 else {
                return Unmanaged.passUnretained(event)
            }
            let wheelName: String
            if abs(vertical) >= abs(horizontal) {
                wheelName = vertical > 0 ? "wheelup" : "wheeldown"
            } else {
                wheelName = horizontal > 0 ? "wheelright" : "wheelleft"
            }
            let modifiers = ModifierSet.from(eventFlags: event.flags)
            let isSelfInjected = event.getIntegerValueField(.eventSourceUserData) == MacAutomation.eventSourceUserData
            return matchSingleKey(modifiers: modifiers, key: wheelName, event: event, isSelfInjected: isSelfInjected)
        }

        guard type == .keyDown || type == .leftMouseDown || type == .rightMouseDown || type == .otherMouseDown else {
            return Unmanaged.passUnretained(event)
        }

        keyObservers.forEach { $0(event) }

        let modifiers = ModifierSet.from(eventFlags: event.flags)
        guard let key = keyName(for: event, type: type) else {
            return Unmanaged.passUnretained(event)
        }

        let isSelfInjected = event.getIntegerValueField(.eventSourceUserData) == MacAutomation.eventSourceUserData

        // Auto-repeat of a held prefix key: swallow it without re-activating
        // or firing the prefix key's own single-key hotkey.
        if type == .keyDown, activeMultiKeys.contains(where: { $0.prefixKey == key }) {
            return nil
        }

        // Suffix completion: while a prefix is held, its suffix key fires the
        // combo on keyDown. Modifiers on the completing event are ignored.
        for registration in multiKeyRegistrations
        where activeMultiKeys.contains(registration.combo) {
            if registration.completes(withKey: key, isSelfInjected: isSelfInjected) {
                return fire(registration, event: event)
            }
        }

        // Prefix activation: a multi-key prefix press claims the key. The
        // prefix keyDown is swallowed (unless passthrough) and does not fire
        // any single-key hotkey on the same key.
        for registration in multiKeyRegistrations
        where registration.isPrefixTrigger(forKey: key, eventModifiers: modifiers, isSelfInjected: isSelfInjected) {
            activeMultiKeys.insert(registration.combo)
            if registration.options.contains(.passthrough) {
                return Unmanaged.passUnretained(event)
            }
            return nil
        }

        // Single-key hotkeys must not fire for a held prefix key.
        if !activeMultiKeys.contains(where: { $0.prefixKey == key }) {
            return matchSingleKey(modifiers: modifiers, key: key, event: event, isSelfInjected: isSelfInjected)
        }

        return Unmanaged.passUnretained(event)
    }

    /// Single-key matching shared by the keyDown path and the scrollWheel
    /// path: exact combo lookup, then the wildcard scan. Never fires onKeyUp
    /// registrations and never touches multi-key state.
    private func matchSingleKey(modifiers: ModifierSet, key: String, event: CGEvent, isSelfInjected: Bool) -> Unmanaged<CGEvent>? {
        let eventCombo = HotkeyCombo(modifiers: modifiers, key: key)
        if let registration = registrations[eventCombo],
           registration.matches(eventModifiers: modifiers, isSelfInjected: isSelfInjected) {
            return fire(registration, event: event)
        }

        for registration in registrations.values
        where registration.options.contains(.wildcard) && registration.combo.key == key && !registration.combo.onKeyUp {
            if registration.matches(eventModifiers: modifiers, isSelfInjected: isSelfInjected) {
                return fire(registration, event: event)
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private func fire(_ registration: Registration, event: CGEvent, alwaysPassThrough: Bool = false) -> Unmanaged<CGEvent>? {
        let scheduled = ScheduledHotkeyHandler(registration.handler)
        RunLoop.main.perform {
            scheduled()
        }
        if alwaysPassThrough || registration.options.contains(.passthrough) {
            return Unmanaged.passUnretained(event)
        }
        return nil
    }

    /// Fires the key-up hotkey matching this key (exact dict lookup + wildcard
    /// scan, always passing events through). Returns true if a hotkey fired.
    @discardableResult
    private func matchKeyUpHotkeys(modifiers: ModifierSet, key: String, event: CGEvent, isSelfInjected: Bool) -> Bool {
        let eventCombo = HotkeyCombo(modifiers: modifiers, key: key, onKeyUp: true)

        if let registration = registrations[eventCombo],
           registration.matches(eventModifiers: modifiers, isSelfInjected: isSelfInjected) {
            _ = fire(registration, event: event, alwaysPassThrough: true)
            return true
        }

        for registration in registrations.values
        where registration.options.contains(.wildcard)
            && registration.combo.key == key
            && registration.combo.onKeyUp {
            if registration.matches(eventModifiers: modifiers, isSelfInjected: isSelfInjected) {
                _ = fire(registration, event: event, alwaysPassThrough: true)
                return true
            }
        }

        return false
    }

    /// The CGEventFlags bit a modifier key toggles, or nil for non-modifiers.
    /// CapsLock is included so `CapsLock::` / `CapsLock Up::` work.
    private static func modifierFlag(forKeyName name: String) -> CGEventFlags? {
        switch name {
        case "lshift", "rshift": return .maskShift
        case "lcontrol", "rcontrol": return .maskControl
        case "loption", "roption": return .maskAlternate
        case "lcommand", "rcommand": return .maskCommand
        case "capslock": return .maskAlphaShift
        default: return nil
        }
    }

    /// The ModifierSet a modifier key contributes to combo matching.
    private static func modifierSet(forKeyName name: String) -> ModifierSet {
        switch name {
        case "lshift", "rshift": return .shift
        case "lcontrol", "rcontrol": return .control
        case "loption", "roption": return .option
        case "lcommand", "rcommand": return .command
        default: return []
        }
    }

    private func keyName(for event: CGEvent, type: CGEventType) -> String? {
        switch type {
        case .keyDown, .keyUp, .flagsChanged:
            let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
            return KeyCodeMap.keyNamesByCode[keyCode]
        case .leftMouseDown, .leftMouseUp:
            return "lbutton"
        case .rightMouseDown, .rightMouseUp:
            return "rbutton"
        case .otherMouseDown, .otherMouseUp:
            let rawButton = event.getIntegerValueField(.mouseEventButtonNumber)
            return KeyCodeMap.mouseButtonNames[rawButton]
        default:
            return nil
        }
    }
}

private struct ScheduledHotkeyHandler: @unchecked Sendable {
    private let handler: () -> Void

    init(_ handler: @escaping () -> Void) {
        self.handler = handler
    }

    func callAsFunction() {
        handler()
    }
}

private let eventTapCallback: CGEventTapCallBack = { proxy, type, event, refcon in
    guard let refcon else {
        return Unmanaged.passUnretained(event)
    }
    let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
    return manager.handle(type: type, event: event)
}
