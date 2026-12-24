import AppKit

/// Compare focus without reading the text in the field.
struct Focus: Equatable {
    let pid: pid_t
    let window: CFTypeRef?
    let field: CFTypeRef?

    static func current() -> Focus? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.03)
        var window: CFTypeRef?, field: CFTypeRef?
        let w = AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &window)
        let f = AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &field)
        guard w != .cannotComplete, f == .success, field != nil else { return nil }
        return Focus(pid: pid, window: window, field: field)
    }

    static func == (a: Focus, b: Focus) -> Bool {
        func same(_ x: CFTypeRef?, _ y: CFTypeRef?) -> Bool {
            guard let x, let y else { return x == nil && y == nil }
            return CFEqual(x, y)
        }
        return a.pid == b.pid && same(a.window, b.window) && same(a.field, b.field)
    }
}

extension Focus {
    private var element: AXUIElement? {
        guard let field, CFGetTypeID(field) == AXUIElementGetTypeID() else { return nil }
        let element = field as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.03)
        return element
    }

    func caret() -> Int? {
        var value: CFTypeRef?
        guard let element,
              AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range),
              range.location >= 0, range.length == 0 else { return nil }
        return range.location
    }

    // Never fetch the whole field. Read only the candidate range, without logging it.
    func text(at range: CFRange) -> String? {
        var range = range
        var value: CFTypeRef?
        guard let element, let parameter = AXValueCreate(.cfRange, &range),
              AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString,
                                                        parameter, &value) == .success else { return nil }
        return value as? String
    }
}

struct TextAnchor {
    let focus: Focus
    let offset: Int

    static func current() -> TextAnchor? {
        guard let focus = Focus.current(), let offset = focus.caret() else { return nil }
        return TextAnchor(focus: focus, offset: offset)
    }

    func matches(_ expected: String, at current: TextAnchor?, read: (CFRange) -> String?) -> Bool {
        guard let current, focus == current.focus, current.offset >= offset,
              current.offset - offset == expected.utf16.count else { return false }
        let range = CFRange(location: offset, length: expected.utf16.count)
        guard let actual = read(range) else { return false }
        return actual.utf16.elementsEqual(expected.utf16)
    }

    func verified(_ expected: String) -> Bool {
        let current = TextAnchor.current()
        return matches(expected, at: current, read: focus.text)
            && focus.caret() == current?.offset && Focus.current() == focus
    }
}
