#Requires AutoHotkey v2.0

; $ round-trip test: pressing A once fires the hotkey, which sends "a" — an
; event that would RE-MATCH this very hotkey. If the self-injection marker
; survives the event tap, exactly ONE "a" appears in the focused app. If it
; floods with a's, the marker does NOT round-trip (fallback: rework $).
; NOTE: Send does not implement AHK modifier syntax yet (Phase 3), so this
; uses a plain character that self-matches without modifiers.
$a::Send "a"
