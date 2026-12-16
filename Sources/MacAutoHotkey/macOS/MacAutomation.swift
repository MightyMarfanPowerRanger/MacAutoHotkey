import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

final class MacAutomation {
    /// User-data field value stamped on every event MacAutomation posts,
    /// so the event tap can recognize self-injected events.
    static let eventSourceUserData: Int64 = 0x4D41484B

    private lazy var keyboardLayout = KeyboardLayout()

    func hasAccessibilityPermission(prompt: Bool) -> Bool {
        let key = "AXTrustedCheckOptionPrompt"
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    func showMessage(_ message: String) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                Self.showMessageOnMain(message)
            }
        } else {
            DispatchQueue.main.sync {
                MainActor.assumeIsolated {
                    Self.showMessageOnMain(message)
                }
            }
        }
    }

    @MainActor
    private static func showMessageOnMain(_ message: String) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = message
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    func sendText(_ text: String, keyDelayMicroseconds: UInt32 = 3_000) {
        for char in text {
            send(character: char)
            usleep(keyDelayMicroseconds)
        }
    }

    func moveMouse(to point: CGPoint) {
        CGWarpMouseCursorPosition(point)
    }

    func clickCurrentLocation() {
        let location = NSEvent.mouseLocation
        let mainHeight = NSScreen.screens.map(\.frame.maxY).max() ?? 0
        let quartzPoint = CGPoint(x: location.x, y: mainHeight - location.y)
        click(at: quartzPoint)
    }

    func click(at point: CGPoint) {
        moveMouse(to: point)
        postMouse(type: .leftMouseDown, point: point)
        postMouse(type: .leftMouseUp, point: point)
    }

    /// Backspaces `triggerLength` characters, then types `replacement`.
    /// When `keyDelayMilliseconds` is non-nil (hotstring K option), that
    /// delay replaces the fixed usleeps for BOTH the backspaces and the
    /// typed characters (µs = ms * 1000).
    func replaceTypedText(triggerLength: Int, with replacement: String, keyDelayMilliseconds: Int? = nil) {
        let backspaceDelay: UInt32 = keyDelayMilliseconds.map { delayMicroseconds($0) } ?? 2_000
        for _ in 0..<triggerLength {
            postKey(keyCode: 51, keyDown: true, flags: [])
            postKey(keyCode: 51, keyDown: false, flags: [])
            usleep(backspaceDelay)
        }
        if let keyDelayMilliseconds {
            sendText(replacement, keyDelayMicroseconds: delayMicroseconds(keyDelayMilliseconds))
        } else {
            sendText(replacement)
        }
    }

    /// Converts a script-supplied key delay (ms) to microseconds, clamped to
    /// [0, 1000] ms. The ceiling protects the main run loop: a large delay
    /// would stall the tap callback long enough for macOS to disable the
    /// event tap mid-typing. Clamping BEFORE multiplying also prevents Int
    /// overflow traps on huge K values from script input.
    static func clampedKeyDelayMicroseconds(_ milliseconds: Int) -> UInt32 {
        let clampedMilliseconds = min(max(0, milliseconds), 1_000)
        return UInt32(clampedMilliseconds * 1_000)
    }

    private func delayMicroseconds(_ milliseconds: Int) -> UInt32 {
        Self.clampedKeyDelayMicroseconds(milliseconds)
    }

    private func send(character: Character) {
        guard let mapping = keyboardLayout.mapping(for: character) else {
            pasteViaClipboard(String(character))
            return
        }

        postKey(keyCode: mapping.keyCode, keyDown: true, flags: mapping.flags)
        postKey(keyCode: mapping.keyCode, keyDown: false, flags: mapping.flags)
    }

    private func pasteViaClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        let previous = pasteboard.string(forType: .string)

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        postKey(keyCode: 9, keyDown: true, flags: .maskCommand)
        postKey(keyCode: 9, keyDown: false, flags: .maskCommand)

        if let previous {
            pasteboard.clearContents()
            pasteboard.setString(previous, forType: .string)
        }
    }

    private func postKey(keyCode: CGKeyCode, keyDown: Bool, flags: CGEventFlags) {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: keyDown) else {
            return
        }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: Self.eventSourceUserData)
        event.post(tap: .cghidEventTap)
    }

    private func postMouse(type: CGEventType, point: CGPoint) {
        guard let event = CGEvent(
            mouseEventSource: nil,
            mouseType: type,
            mouseCursorPosition: point,
            mouseButton: .left
        ) else {
            return
        }
        event.setIntegerValueField(.eventSourceUserData, value: Self.eventSourceUserData)
        event.post(tap: .cghidEventTap)
    }
}
