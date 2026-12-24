import Carbon
import Foundation

let englishID = "com.apple.keylayout.ABC"
let koreanID = "com.apple.inputmethod.Korean.2SetKorean"

func currentSourceID() -> String {
    let src = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    return Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty(src, kTISPropertyInputSourceID)).takeUnretainedValue() as String
}

@discardableResult
func selectSource(_ id: String) -> Bool {
    let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource], let src = list.first else {
        return false
    }
    if debug {
        observeSource()
        if id != trace.source { trace.automatic = (id, ProcessInfo.processInfo.systemUptime + 0.5) }
    }
    let selected = TISSelectInputSource(src) == noErr
    if debug {
        if !selected { trace.automatic = nil }
        observeSource()
    }
    return selected
}

func isKoreanMode() -> Bool { currentSourceID().hasPrefix("com.apple.inputmethod.Korean") }
