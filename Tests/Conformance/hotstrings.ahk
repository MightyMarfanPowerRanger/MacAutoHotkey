#Requires AutoHotkey v2.0

; === Phase 2 hotstring conformance corpus ===
; Parse-check:  .build/debug/macahk --check-script Tests/Conformance/hotstrings.ahk
; Manual press-test against docs/MANUAL-TEST.md (Hotstrings section).

; Default: case-insensitive, fires on an ending character
::btw::by the way
::omw::on my way

; C: case-sensitive trigger
:C:lol::laughing out loud

; *: auto-trigger, no ending character required
:*:brb::be right back

; ?: fires inside words
:?:word::REPLACED

; B0: do not backspace the trigger
:B0:nobs::kept trigger

; O: also delete the ending character
:O:eat::EAT

; K: key delay for the replacement typing (K20 = 20 ms per event)
:K20:slow::slow replacement

; Z: mouse click resets the recognizer
:Z:ztest::reset test

; Multi-line body
::addr::
(
123 Main Street
Springfield, IL
)

; X: replacement is an action to execute
:X:now::MsgBox "The time is now"
