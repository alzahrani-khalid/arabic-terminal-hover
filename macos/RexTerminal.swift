import AppKit
import ApplicationServices

// Read-only access to a terminal application's own accessibility tree.
private struct Element {
    let raw: AXUIElement

    init(_ raw: AXUIElement) {
        self.raw = raw
        AXUIElementSetMessagingTimeout(raw, 0.18)
    }

    func attribute(_ key: String, _ parameter: CFTypeRef? = nil) -> CFTypeRef? {
        var value: CFTypeRef?
        let status: AXError
        if let parameter {
            status = AXUIElementCopyParameterizedAttributeValue(raw, key as CFString, parameter, &value)
        } else {
            status = AXUIElementCopyAttributeValue(raw, key as CFString, &value)
        }
        return status == .success ? value : nil
    }

    func element(_ key: String) -> Element? {
        guard let v = attribute(key), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return Element(v as! AXUIElement)
    }

    func terminal(of pid: pid_t, scope: TerminalScope) -> Bool {
        var owner: pid_t = 0
        guard AXUIElementGetPid(raw, &owner) == .success, owner == pid,
              let role = attribute(kAXRoleAttribute) as? String,
              [kAXTextAreaRole, kAXStaticTextRole, kAXGroupRole, "AXListItem"].contains(role),
              attribute(kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole else { return false }
        if scope == .rex && role != kAXTextAreaRole { return false }
        let labels = [kAXDescriptionAttribute, kAXTitleAttribute, kAXRoleDescriptionAttribute, kAXIdentifierAttribute]
            .compactMap { attribute($0) as? String }
        if scope.accepts(role: role, secure: false, labels: labels, terminalAncestor: false) { return true }
        guard scope == .workspace, role != kAXGroupRole else { return false }
        // xterm.js exposes its visible rows as list items or static text.
        // Only accept these beneath terminal-specific accessible elements.
        var current: Element? = self
        for _ in 0..<7 {
            guard let node = current else { break }
            if let classes = node.attribute("AXDOMClassList") as? [String],
               !Set(classes).isDisjoint(with: ["xterm-screen", "xterm-accessibility-tree", "xterm-rows"]) {
                return scope.accepts(role:role, secure:false, labels:labels, terminalAncestor:true)
            }
            guard let parent = node.element(kAXParentAttribute),
                  let parentRole = parent.attribute(kAXRoleAttribute) as? String,
                  ![kAXWindowRole, "AXWebArea", kAXSheetRole].contains(parentRole) else { break }
            let names = [kAXDescriptionAttribute, kAXRoleDescriptionAttribute, kAXIdentifierAttribute]
                .compactMap { parent.attribute($0) as? String }
            if scope.accepts(role: kAXGroupRole, secure:false, labels:names, terminalAncestor:false) { return true }
            current = parent
        }
        return false
    }

    func decode<T>(_ value: CFTypeRef?, _ type: AXValueType, _ original: T) -> T? {
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var result = original
        let ax = value as! AXValue
        guard AXValueGetType(ax) == type, withUnsafeMutablePointer(to: &result, { AXValueGetValue(ax, type, $0) }) else { return nil }
        return result
    }

    var frame: CGRect? {
        guard let origin = decode(attribute(kAXPositionAttribute), .cgPoint, CGPoint.zero),
              let size = decode(attribute(kAXSizeAttribute), .cgSize, CGSize.zero),
              size.width > 0, size.height > 0 else { return nil }
        return CGRect(origin: origin, size: size)
    }

    func visibleText(scope: TerminalScope) -> String? {
        // Native emulators may include the entire scrollback in AXValue.
        // For Rex the value is already the visible grid, including blank rows.
        if scope != .rex, let range = attribute(kAXVisibleCharacterRangeAttribute),
           let r = decode(range, .cfRange, CFRange()), r.length > 0, r.length <= 512_000,
           let rows = attribute(kAXStringForRangeParameterizedAttribute, range) as? String,
           !rows.isEmpty { return rows }
        if let text = attribute(kAXValueAttribute) as? String, !text.isEmpty,
           text.utf16.count <= 512_000 { return text }
        if let range = attribute(kAXVisibleCharacterRangeAttribute),
           let r = decode(range, .cfRange, CFRange()), r.length > 0, r.length <= 512_000 {
            return attribute(kAXStringForRangeParameterizedAttribute, range) as? String
        }
        return nil
    }

    func directPhrase(at point: CGPoint, in visible: String) -> String? {
        var p = point
        guard let pos = AXValueCreate(.cgPoint, &p),
              let hit = decode(attribute(kAXRangeForPositionParameterizedAttribute, pos), .cfRange, CFRange()),
              hit.location >= 0, hit.location < Int.max else { return nil }
        if let line = attribute(kAXLineForIndexParameterizedAttribute, NSNumber(value: hit.location)),
           let range = attribute(kAXRangeForLineParameterizedAttribute, line),
           let r = decode(range, .cfRange, CFRange()), r.location >= 0, r.length < 8192,
           hit.location >= r.location, hit.location - r.location < r.length,
           let text = attribute(kAXStringForRangeParameterizedAttribute, range) as? String {
            return Arabic.phrase(in: text, at: hit.location - r.location)
        }
        return Arabic.phrase(in: visible, at: hit.location)
    }
}

struct HoverResult {
    var phrase: String?
    var status: String
    var grid = ""
    var hit = ""
    var canRead = false
    var probe = false

    init(_ status: String) { self.status = status }
}

enum TerminalReader {

    static func read(at point: CGPoint, in app: NSRunningApplication, probe: Bool) -> HoverResult {
        guard let scope = TerminalScope.match(app.bundleIdentifier),
              TerminalScope.frontmost?.processIdentifier == app.processIdentifier,
              let primary = NSScreen.screens.first else { return HoverResult("Waiting for a terminal") }
        guard AXIsProcessTrusted() else { return HoverResult("Access needed") }
        guard TerminalScope.ownsPoint(point, app:app) else { return HoverResult("Outside terminal window") }
        let xy = CGPoint(x: point.x, y: primary.frame.maxY - point.y)
        let pid = app.processIdentifier
        let root = Element(AXUIElementCreateApplication(pid))
        var found: AXUIElement?
        let hit = AXUIElementCopyElementAtPosition(root.raw, Float(xy.x), Float(xy.y), &found)
        let direct = found.map(Element.init)
        let focused = root.element(kAXFocusedUIElementAttribute)
        var result = HoverResult("Waiting for terminal")
        let role = direct?.attribute(kAXRoleAttribute) as? String
        result.hit = hit == .success ? (role ?? "unknown") : "error \(hit.rawValue)"

        if let role, [kAXTextFieldRole, kAXButtonRole, kAXComboBoxRole, kAXMenuItemRole].contains(role) {
            return HoverResult("Outside terminal")
        }
        var options = [direct, focused].compactMap { $0 }
        if options.count == 2 && CFEqual(options[0].raw, options[1].raw) { options.removeLast() }
        if !options.contains(where: { $0.terminal(of: pid, scope: scope) && $0.frame?.contains(xy) == true }),
           let window = root.element(kAXFocusedWindowAttribute), window.frame?.contains(xy) == true {
            // Walk just the split layout when the pointer lands on an overlay.
            // Do not descend into lists, other windows, or the sidebar.
            var stack = [window]
            for _ in 0..<32 {
                guard let node = stack.popLast() else { break }
                if node.terminal(of: pid, scope: scope) {
                    options.append(node)
                    if node.attribute(kAXRoleAttribute) as? String != kAXGroupRole { continue }
                }
                guard let role = node.attribute(kAXRoleAttribute) as? String,
                      [kAXWindowRole, kAXGroupRole, kAXSplitGroupRole, kAXScrollAreaRole, kAXLayoutAreaRole, "AXWebArea", kAXTabGroupRole].contains(role),
                      let children = node.attribute(kAXChildrenAttribute) as? [AXUIElement] else { continue }
                for child in children.prefix(16) {
                    let element = Element(child)
                    if element.frame?.contains(xy) != false { stack.append(element) }
                }
            }
        }
        for view in options where view.terminal(of: pid, scope: scope) {
            guard let frame = view.frame else { result.status = "No pane frame"; continue }
            guard frame.contains(xy) else { result.status = "Outside terminal"; continue }
            guard let text = view.visibleText(scope:scope) else { result.status = "No visible rows"; continue }
            let grid = TerminalGrid(text: text, frame: frame)
            result.canRead = true
            result.grid = "\(Int(frame.width))x\(Int(frame.height)) / \(grid.rows.count) rows / \(grid.valid ? "grid" : "native")"
            if probe { result.probe = grid.roundTrip() }
            // A hit test can claim success but return an empty character range,
            // or always point to the insertion cursor. Prefer visible rows.
            if scope != .rex { result.phrase = view.directPhrase(at: xy, in: text) }
            if result.phrase == nil && grid.valid { result.phrase = grid.phrase(at: xy) }
            if result.phrase == nil && scope == .rex { result.phrase = view.directPhrase(at: xy, in: text) }
            result.status = result.phrase == nil ? "Ready" : "Arabic detected"
            if result.phrase != nil || scope == .rex { break }
        }
        return result
    }
}
