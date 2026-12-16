import Testing
@testable import MacAutoHotkey

@Suite("KeyCodeMap canonical key name table")
struct KeyCodeMapTests {
    // kVK values verified against HIToolbox Events.h (macOS 14 SDK):
    //   kVK_ANSI_Keypad5 = 0x57 = 87   kVK_VolumeUp = 0x48 = 72
    //   kVK_Delete = 0x33 = 51         kVK_ForwardDelete = 0x75 = 117

    @Test("namedKeys values are unique")
    func namedKeysUnique() {
        #expect(Set(KeyCodeMap.namedKeys.values).count == KeyCodeMap.namedKeys.count)
    }

    @Test("keyNamesByCode round-trips every canonical name")
    func reverseMapRoundTrip() {
        for (name, code) in KeyCodeMap.namedKeys {
            #expect(KeyCodeMap.keyNamesByCode[code] == name)
        }
    }

    @Test("canonicalName resolves aliases to canonical names")
    func aliasResolution() {
        for (alias, canonical) in KeyCodeMap.keyAliases {
            #expect(KeyCodeMap.canonicalName(for: alias) == canonical)
            #expect(KeyCodeMap.namedKeys[canonical] != nil)
        }
    }

    @Test("canonicalName returns canonical names unchanged")
    func canonicalNamesAreIdentity() {
        for name in KeyCodeMap.namedKeys.keys {
            #expect(KeyCodeMap.canonicalName(for: name) == name)
        }
    }

    @Test("canonicalName lowercases input")
    func canonicalNameLowercases() {
        #expect(KeyCodeMap.canonicalName(for: "Enter") == "enter")
        #expect(KeyCodeMap.canonicalName(for: "F1") == "f1")
        #expect(KeyCodeMap.canonicalName(for: "ESC") == "escape")
    }

    @Test("canonicalName rejects unknown and unsupported names")
    func unknownNamesAreNil() {
        #expect(KeyCodeMap.canonicalName(for: "lbutton") == nil)
        #expect(KeyCodeMap.canonicalName(for: "f21") == nil)
        #expect(KeyCodeMap.canonicalName(for: "printscreen") == nil)
        #expect(KeyCodeMap.canonicalName(for: "notakey") == nil)
        #expect(KeyCodeMap.canonicalName(for: "") == nil)
        #expect(KeyCodeMap.canonicalName(for: "  ") == nil)
    }

    @Test("delete is forward-delete; backspace is the Mac delete key")
    func deleteBackspaceSemantics() {
        #expect(KeyCodeMap.namedKeys["delete"] == 117)
        #expect(KeyCodeMap.namedKeys["backspace"] == 51)
        #expect(KeyCodeMap.namedKeys["forwarddelete"] == nil)
    }

    @Test("numpad and volume codes match HIToolbox kVK values")
    func numpadAndVolumeCodes() {
        #expect(KeyCodeMap.namedKeys["numpad5"] == 87)
        #expect(KeyCodeMap.namedKeys["numpaddot"] == 65)
        #expect(KeyCodeMap.namedKeys["numpadenter"] == 76)
        #expect(KeyCodeMap.namedKeys["volume_up"] == 72)
        #expect(KeyCodeMap.namedKeys["volume_down"] == 73)
        #expect(KeyCodeMap.namedKeys["volume_mute"] == 74)
    }

    @Test("left/right modifiers use canonical names")
    func modifierNames() {
        #expect(KeyCodeMap.namedKeys["lshift"] == 56)
        #expect(KeyCodeMap.namedKeys["rshift"] == 60)
        #expect(KeyCodeMap.namedKeys["lcontrol"] == 59)
        #expect(KeyCodeMap.namedKeys["rcontrol"] == 62)
        #expect(KeyCodeMap.namedKeys["loption"] == 58)
        #expect(KeyCodeMap.namedKeys["roption"] == 61)
        #expect(KeyCodeMap.namedKeys["lcommand"] == 55)
        #expect(KeyCodeMap.namedKeys["rcommand"] == 54)
        #expect(KeyCodeMap.namedKeys["lwin"] == nil)
    }
}
