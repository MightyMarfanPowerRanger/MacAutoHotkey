# Phase 1 Manual Test Checklist

Run from `~/Developer/MacAutoHotkey`. The automated suites (Swift Testing) cover
parser + dispatch logic; this checklist covers what only a human on real
hardware can verify: OS-level events, permissions, and tap behavior.

## Setup

1. Build: `swift build`
2. Parse-check the corpus: `.build/debug/macahk --check-script Tests/Conformance/hotkeys.ahk`
   → expect `Script OK ... Hotkeys: 25`
3. Start the corpus: `.build/debug/macahk Tests/Conformance/hotkeys.ahk`
   → expect `macahk is running. Press Ctrl+C to stop.`
4. Stop anytime: Ctrl+C in the terminal (or use the menu-bar app flow).

## Press tests (corpus script)

Press each combo, then click OK on the MsgBox that must appear:

- [ ] `Ctrl+J` → "Control+J"
- [ ] `Opt+K` → "Option+K"
- [ ] `Shift+L` → "Shift+L"
- [ ] `Cmd+M` → "Command+M" (careful: conflicts with system Cmd+M minimize — use a
      window that tolerates it, or temporarily remap; expected to fight the OS)
- [ ] bare `F` (no modifiers, in a text field it should NOT type "f") → "bare f"
- [ ] `Ctrl+Esc` → "Control+Escape"
- [ ] `Ctrl+Del` (forward delete) → "Control+ForwardDelete"
- [ ] `Home` → "Home"
- [ ] `Ctrl+Opt+F12` → "Control+Option+F12"
- [ ] `Numpad 5` → "Numpad5" (external numpad only; Apple keyboards have no numpad)
- [ ] `Ctrl+Numpad +` → "Control+NumpadAdd"
- [ ] `Cmd+C` with an extra modifier held too (e.g. Cmd+Shift+C) → "wildcard Command+C"
      (must fire despite the extra modifier)
- [ ] `Ctrl+R` → "passthrough Control+R" AND the focused app must still receive the
      r keystroke (test in a text field: an "r" should appear)
- [ ] `Ctrl+T` → "useHook Control+T"
- [ ] Hold `A`, tap `B` → "a held, then b"; release A; typing `a` alone does nothing
- [ ] Hold `Ctrl+X`, tap `Y` → "Ctrl+x held, then y"
- [ ] Press and release left Shift → "Left Shift released" (fires on release)
- [ ] Mouse button 5 (back button, e.g. Logitech) → "mouse button 5 (back)"
- [ ] Middle click → "middle click"
- [ ] `Ctrl+scroll up` → "Control+scroll up"
- [ ] Horizontal scroll left (trackpad two-finger left, or tilt wheel) → "horizontal
      scroll left" — DIRECTION DEPENDS on System Settings → Trackpad → Natural
      scrolling. If reversed, note it; sign mapping is a Phase 2 refinement.

## $ (useHook) round-trip — the one unverified mechanism

This is the most important manual check. Run `Tests/Conformance/usehook-self.ahk`
(the file is checked in):

```ahk
#Requires AutoHotkey v2.0
$^y::Send "^y"
```

- [ ] Run it, press `Ctrl+Y` once, release. Expected: exactly ONE `Ctrl+Y` is sent
      to the app (e.g. paste in a terminal shows once). If it loops or floods, the
      eventSourceUserData marker does NOT round-trip through the tap — report it
      (fallback: strip $ support or find another injection signature).

## Duplicate detection

Create a temp script with two identical lines:

```ahk
#Requires AutoHotkey v2.0
^j::MsgBox "one"
^j::MsgBox "two"
```

- [ ] Run it: the process must exit immediately with a stderr message containing
      `Duplicate hotkey '^j'` and BOTH line numbers (2 and 3). No MsgBox, no hang.

## Watchdog (informal)

- [ ] While the corpus script runs, hammer the CPU (e.g. `yes > /dev/null &` in a
      few terminals) and lock/unlock the screen. Hotkeys should keep working after
      the load passes; if they die, wait ≤20 s — the watchdog rebuild should bring
      them back without a restart.
- [ ] Revoke/regrant Accessibility while running is NOT covered by the rebuild
      retry in the same run — expect to restart the process after a permission
      change.

## Known deviations from AHK (documented, not bugs)

- A single-key hotkey on a custom-combo prefix key never fires while the combo is
  registered (AHK v1 fires it on prefix release). See HotkeyDispatchTests.
- `PrintScreen`/`ScrollLock`/`Pause`/`AppsKey`, `F21-F24`, `Browser_*`/`Media_*`
  keys are unsupported and produce a parse error.
- Wheel direction follows raw event deltas; natural-scrolling settings flip it.
- Key-up hotkeys match modifiers present at RELEASE time; macOS may clear the
  released modifier's own flag before keyUp, so `LShift Up` fires on plain release
  (works) but e.g. `^lshift up` may not — don't rely on modifier+key-up combos.
