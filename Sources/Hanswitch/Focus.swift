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
