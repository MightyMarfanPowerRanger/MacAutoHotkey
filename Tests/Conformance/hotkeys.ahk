#Requires AutoHotkey v2.0

; === Phase 1 conformance corpus ===
; Every construct below exercises a Phase 1 hotkey feature.
; Parse-check with:  .build/debug/macahk --check-script Tests/Conformance/hotkeys.ahk
; Manual press-test against docs/MANUAL-TEST.md.

; --- Modifier symbols ---
^j::MsgBox "Control+J"
!k::MsgBox "Option+K"
+l::MsgBox "Shift+L"
#m::MsgBox "Command+M"
^!p::MsgBox "Control+Option+P"

; --- Bare keys ---
f::MsgBox "bare f"

; --- Key aliases (canonicalize: esc->escape, del->delete=forward delete, return->enter) ---
^esc::MsgBox "Control+Escape"
^del::MsgBox "Control+ForwardDelete"
^return::MsgBox "Control+Enter"

; --- Navigation / editing keys ---
Home::MsgBox "Home"
PgUp::MsgBox "PageUp"

; --- Function keys ---
^!F12::MsgBox "Control+Option+F12"

; --- Numpad ---
Numpad5::MsgBox "Numpad5"
^NumpadAdd::MsgBox "Control+NumpadAdd"

; --- Left/right modifiers as keys ---
LControl Up::MsgBox "Left Control released"

; --- Hotkey options ---
*#c::MsgBox "wildcard Command+C (fires even with extra modifiers)"
~z::MsgBox "passthrough z (z still gets typed in the focused app)"
$^t::MsgBox "useHook Control+T (ignores script-sent events)"

; --- Custom combos ---
a & b::MsgBox "a held, then b"
^x & y::MsgBox "Ctrl+x held, then y"

; --- Key-up hotkeys ---
LShift Up::MsgBox "Left Shift released"

; --- Mouse buttons ---
XButton2::MsgBox "mouse button 5 (back)"
MButton::MsgBox "middle click"

; --- Wheel ---
^WheelUp::MsgBox "Control+scroll up"
WheelLeft::MsgBox "horizontal scroll left"
