# Phase 1 Manual Test Checklist

Run from `~/Developer/MacAutoHotkey`. The automated suites (Swift Testing) cover parser + dispatch logic; this checklist covers what only a human on real hardware can verify: OS-level events, permissions, and tap behavior.

## Setup

1. Build: `swift build`
2. Parse-check the corpus: `.build/debug/macahk --check-script Tests/Conformance/hotkeys.ahk`
   → expect `Script OK ... Hotkeys: 25`
3. Start the corpus: `.build/debug/macahk Tests/Conformance/hotkeys.ahk`
   → expect `macahk is running. Press Ctrl+C to stop.`
4. Stop anytime: Ctrl+C in the terminal (or use the menu-bar app flow).

## First live run — results and resolutions (2026-12-15)

| Item | Result | Root cause / resolution |
|---|---|---|
| Ctrl+J, Opt+K, Shift+L, Cmd+M | works | — |
| bare F | works | — |
| Ctrl+Esc | works | — |
| Ctrl+Del (forward delete) | doesn't work | On Mac keyboards the key labeled `delete` IS Backspace. Forward delete = **Fn+Delete**. Retest with `Fn+Ctrl+Delete`. |
| Home | no key | hardware |
| Ctrl+Opt+F12 | doesn't work | Mac F-keys are media keys by default: `Ctrl+Opt+F12` sends volume-up, not keycode F12. Retest with **Fn+Ctrl+Opt+F12**, or enable System Settings → Keyboard → "Use F1, F2, etc. keys as standard function keys". |
| Numpad 5 / NumpadAdd | no key | Apple keyboards have no numpad. |
| Cmd+C wildcard | fires with and without extra modifier | wildcard works as specced. |
| `~^r` passthrough | popup appeared, "R does not reach app" | Test design was wrong, not the code: passthrough delivers the ORIGINAL event (Ctrl+R) — apps don't render Ctrl+R as "r" (Terminal uses it for reverse-search). Corpus now uses `~z::`: press plain **Z** in a text field → popup AND a "z" typed. |
| Ctrl+T ($ useHook) | works | — |
| `a & b::` custom combo | works; "give me back my 'a' key dammit" | Expected AHK behavior: the prefix key loses its native function. To keep typing `a`, use `~a & b::` (passthrough on the prefix). Note in Known deviations below. |
| Ctrl+X & Y | works | — |
| LShift Up | doesn't work | Needs diagnosis — see "Diagnosing the three failing items" below. |
| Mouse button 5 / middle click | no key (trackpad) | — |
| Ctrl+scroll up | doesn't work; "ctrl+scroll zooms in and out" | macOS Accessibility Zoom CLAIMS Ctrl+scroll at the HID level (System Settings → Accessibility → Zoom → "Use scroll gesture with modifier keys to zoom" is on). Our tap never sees the events. Turn that setting off, or test with a different modifier (e.g. `!WheelUp`). Environment fact, not a code bug. |
| Horizontal scroll left | works but "spammed with popups" | Correct AHK behavior: the hotkey fires per scroll notch, and each notch opens a MsgBox. One two-finger swipe = many notches = many popups. Use Send/other side effects for wheel hotkeys in real scripts. |
| `$` round-trip test | "zsh: permission denied" | The `.ahk` file is a script INPUT, not an executable. Run it with: `.build/debug/macahk Tests/Conformance/usehook-self.ahk` |

## Diagnosing the three failing items

`--debug-keys` prints every raw event the tap sees (type, keycode, canonical name, flags, markers):

```bash
.build/debug/macahk --debug-keys
```

**Diagnosis complete (2026-12-15):**
- **LShift Up** — FIXED. macOS delivers modifier keys (Shift/Ctrl/Opt/Cmd/CapsLock) as `flagsChanged` (type=12) events, NOT keyDown/keyUp. The runtime now synthesizes press/release matching from flagsChanged (press fires keyDown hotkeys with the key's own flag excluded; release fires key-up hotkeys). Covers `LShift Up`, `LControl Up`, bare `LShift::`, `CapsLock::`.
- **Fn+Ctrl+Delete** — delivers `keyDown keycode=117 name=delete` with the Control flag. Works in the corpus; the first run's failure was pressing Backspace (the Mac "delete" key). Retest with Fn held.
- **Fn+Ctrl+Opt+F12** — delivers real F12 (keycode=111) with modifiers. Retest with Fn held (or enable standard function keys).
- **Ctrl+scroll** — while Control is held, ZERO scrollWheel events reach the tap (Zoom gesture consumes them at the HID level; every delivered scroll event had flags=0). Confirmed environment block, not a bug. Disable Accessibility → Zoom → "Use scroll gesture with modifier keys to zoom" or use a different modifier.
- Watchdog probes verified live: `probe=true` null events round-trip through the tap every 10 s.

## $ (useHook) round-trip — the one unverified mechanism

```bash
.build/debug/macahk Tests/Conformance/usehook-self.ahk
```

Press plain **A** once in a text field. Expected: exactly ONE "a" is typed,
no flood. If it floods with a's, the eventSourceUserData marker does NOT
round-trip through the tap — report it (fallback: strip $ support or find
another injection signature).

(Original design used `$^y::Send "^y"`, but Send does not implement AHK
modifier syntax yet — Phase 3 — so it typed the literal characters "^y" and
never re-matched. `$a::Send "a"` self-matches directly.)

## Hotstrings (corpus: Tests/Conformance/hotstrings.ahk)

Run `.build/debug/macahk Tests/Conformance/hotstrings.ahk`, open TextEdit, and type
each line below (trailing space included where shown):

- [ ] `btw ` → becomes "by the way" (trigger backspaced, ending space stays)
- [ ] `BTW ` → ALSO fires (default is case-insensitive)
- [ ] `lol ` → fires; `LOL ` → does NOT (C option)
- [ ] `brb` → fires immediately, no space needed (* option)
- [ ] `keyword ` → becomes "keyREPLACED" (? fires inside words)
- [ ] `nobs ` → becomes "nobs kept trigger" (B0 keeps the trigger text)
- [ ] `eat ` → becomes "EAT" (O also deletes the ending space)
- [ ] `slow ` → replacement types visibly slower (K20 = 20 ms per event)
- [ ] `ztest` then click the mouse then ` ` → nothing fires (Z reset); type
      `ztest ` fresh → fires
- [ ] `addr ` → pastes the two-line address (multi-line body)
- [ ] `now ` → MsgBox "The time is now" appears (X executes an action)
- [ ] Ctrl+Q quits cleanly (exit 0, not SIGTERM)

## Duplicate detection

Create a temp script with two identical lines:

```ahk
#Requires AutoHotkey v2.0
^j::MsgBox "one"
^j::MsgBox "two"
```

Run it with macahk: the process must exit immediately with a stderr message
containing `Duplicate hotkey '^j'` and BOTH line numbers (2 and 3). No MsgBox,
no hang.

## Watchdog (informal)

- While the corpus script runs, hammer the CPU (e.g. `yes > /dev/null &` in a few terminals) and lock/unlock the screen. Hotkeys should keep working after the load passes; if they die, wait ≤20 s — the watchdog rebuild should bring them back without a restart.
- Revoke/regrant Accessibility while running is NOT covered by the rebuild retry in the same run — expect to restart the process after a permission change.

## Stopping scripts

Three ways, in order of preference — Activity Monitor should never be needed:

1. **Ctrl+Q** (built-in, registered automatically unless your script defines its
   own `^q::`). It's passthrough, so the Q also reaches the focused app.
2. **Menu-bar item** — every persistent CLI run shows an "AHK" item with
   *Stop Script (Ctrl+Q)* and *Quit macahk*. Right-click it → Quit.
3. **Ctrl+C** — in the terminal that launched it.

The menu-bar app (`MacAutoHotkey.app`) has the same controls under its own
AHK menu item.

## Known deviations from AHK (documented, not bugs)

- A single-key hotkey on a custom-combo prefix key never fires while the combo is registered (AHK v1 fires it on prefix release). The prefix key loses its native function; use `~` on the prefix (`~a & b::`) to keep typing it. See HotkeyDispatchTests.
- `PrintScreen`/`ScrollLock`/`Pause`/`AppsKey`, `F21-F24`, `Browser_*`/`Media_*` keys are unsupported and produce a parse error.
- Wheel direction follows raw event deltas; natural-scrolling settings flip it.
- macOS system shortcuts that claim keys at the HID level (Zoom scroll gesture, Cmd+M minimize, Cmd+Space Spotlight) beat any event tap — pick different modifiers or disable the system binding.
- Key-up hotkeys match modifiers present at RELEASE time; macOS may clear the released modifier's own flag before keyUp, so `LShift Up` fires on plain release (works) but e.g. `^lshift up` may not — don't rely on modifier+key-up combos.
