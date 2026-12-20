import AppKit

// Only explicit app identifiers qualify. A browser tab or document named
// "Terminal" cannot opt its host into accessibility reads.
enum TerminalScope: Equatable {
    case rex, native, workspace

    static func match(_ identifier: String?) -> Self? {
        switch identifier {
        case "com.superlogical.rex": return .rex
        case "dev.herdr.app", "com.stablyai.orca", "dev.warp.Warp-Stable",
             "dev.warp.Warp-Preview", "com.cmuxterm.app", "co.zeit.hyper",
             "org.tabby", "com.termius-dmg.mac", "com.termius.mac",
             "dev.waveterm.waveterm": return .workspace
        case "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty",
             "com.github.wez.wezterm", "net.kovidgoyal.kitty", "org.alacritty",
             "com.raphaelamorim.rio": return .native
        default: return nil
        }
    }

    // Never use a title or an arbitrary text field as proof of a terminal.
    // Hybrid apps can contain editors, chat messages and browser tabs.
    func accepts(role: String, secure: Bool, labels: [String], terminalAncestor: Bool) -> Bool {
        guard !secure else { return false }
        let area = role == kAXTextAreaRole
        let marked = labels.contains { label in
            let name = label.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            return ["terminal", "terminal input", "terminal output", "terminal screen",
                    "terminal content", "terminal view", "terminal session", "terminal pane",
                    "terminal buffer", "terminal emulator", "terminal grid"].contains(name)
                || name.hasPrefix("terminal input,") || name.hasPrefix("terminal buffer,")
        }
        if self == .rex { return area && marked }
        if self == .native && area { return true }
        return (area || role == kAXStaticTextRole || role == "AXListItem" || role == kAXGroupRole)
            && (marked || terminalAncestor)
    }

    static func allows(_ front: String?, pid: pid_t, windowOwner: pid_t?) -> Bool {
        pid > 0 && match(front) != nil && windowOwner == pid
    }

    // WindowServer returns windows front-to-back. Only compare ownership and
    // geometry. AppKit's windowNumber(at:) can miss another process's windows.
    static func ownsPoint(_ point: CGPoint, app: NSRunningApplication) -> Bool {
        guard match(app.bundleIdentifier) != nil, let primary = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String:Any]] else { return false }
        let xy = CGPoint(x: point.x, y: primary.frame.maxY - point.y)
        return ownsPoint(xy, bundleID: app.bundleIdentifier, pid: app.processIdentifier, windows: list) {
            // Only ask for the process at this point, never the contents of another app.
            var element: AXUIElement?
            guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(xy.x),
                                                    Float(xy.y), &element) == .success,
                  let element else { return nil }
            var owner: pid_t = 0
            return AXUIElementGetPid(element, &owner) == .success ? owner : nil
        }
    }

    static func ownsPoint(_ xy: CGPoint, bundleID: String?, pid: pid_t,
                          windows: [[String: Any]], hitOwner: () -> pid_t?) -> Bool {
        guard match(bundleID) != nil, pid > 0 else { return false }
        var hasOverlay = false
        for entry in windows {
            guard let layer = entry[kCGWindowLayer as String] as? NSNumber, layer.intValue >= 0,
                  let alpha = entry[kCGWindowAlpha as String] as? NSNumber, alpha.doubleValue > 0,
                  let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds), rect.contains(xy) else { continue }
            let owner = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
            if allows(bundleID, pid: pid, windowOwner: owner) {
                return !hasOverlay || hitOwner() == pid
            }
            // A normal window in front always blocks. Cursor and overlay windows
            // can be click-through, but only trust them if Accessibility agrees.
            if layer.intValue == 0 { return false }
            hasOverlay = true
        }
        return false
    }

    static var frontmost: NSRunningApplication? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              match(app.bundleIdentifier) != nil else { return nil }
        return app
    }
}
