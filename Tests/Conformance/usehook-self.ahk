#Requires AutoHotkey v2.0

; $ round-trip test: if the self-injection marker survives the event tap,
; pressing Ctrl+Y once must produce exactly ONE Ctrl+Y in the focused app
; (no loop, no flood). See docs/MANUAL-TEST.md.
$^y::Send "^y"
