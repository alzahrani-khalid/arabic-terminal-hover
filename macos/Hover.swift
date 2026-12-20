import AppKit
import ApplicationServices

@main
@MainActor
final class Hover: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = Hover()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private var status: NSStatusItem!
    private let pause = NSMenuItem(title: "Pause Hover", action: #selector(toggle), keyEquivalent: "")
    private var active = true
    private let stateItem = NSMenuItem(title: "Waiting for a terminal", action: nil, keyEquivalent: "")
    private let health = Health()
    private var lastStatus = ""
    private var observedPID: pid_t?
    private var timer: Timer?
    private var last = CGPoint(x: -100000, y: -100000)
    private var moved = 0.0
    private var read = 0.0
    private var shown: String?
    private let popup = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: true)
    private let label = NSTextField(wrappingLabelWithString: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").count == 1 else {
            NSApp.terminate(nil)
            return
        }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "ع"
        status.button?.toolTip = "Rex Arabic Hover"
        let menu = NSMenu()
        menu.addItem(withTitle: "Rex Arabic Hover", action: nil, keyEquivalent: "")
        menu.addItem(stateItem)
        pause.target = self
        menu.addItem(pause)
        menu.addItem(withTitle: "Accessibility Access…", action: #selector(access), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Rex Arabic Hover", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status.menu = menu
        popup.isOpaque = false
        popup.backgroundColor = .clear
        popup.isReleasedWhenClosed = false
        popup.hasShadow = true
        popup.ignoresMouseEvents = true
        popup.hidesOnDeactivate = false
        popup.level = .popUpMenu
        popup.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        popup.animationBehavior = .none
        let body = NSView()
        body.wantsLayer = true
        body.layer?.cornerRadius = 12
        body.layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.98).cgColor
        body.layer?.borderColor = NSColor(white: 1, alpha: 0.25).cgColor
        body.layer?.borderWidth = 1
        popup.contentView = body
        label.isSelectable = false
        body.addSubview(label)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(update),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(update),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        update()
        if !AXIsProcessTrusted() { access() }
    }

    @objc private func access() {
        if !AXIsProcessTrusted() {
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        } else {
            let alert = NSAlert()
            alert.messageText = "Accessibility access is enabled"
            alert.informativeText = "Pause the pointer over an Arabic word in a supported terminal to read its phrase."
            alert.runModal()
        }
    }

    @objc private func toggle() {
        active.toggle()
        pause.title = active ? "Pause Hover" : "Resume Hover"
        status.button?.appearsDisabled = !active
        update()
    }

    @objc private func update() {
        hide()
        timer?.invalidate()
        timer = nil
        observedPID = nil
        guard active else { report(HoverResult("Paused")); return }
        guard let app = TerminalScope.frontmost else {
            report(HoverResult(AXIsProcessTrusted() ? "Waiting for a terminal" : "Access needed"))
            return
        }
        observedPID = app.processIdentifier
        moved = ProcessInfo.processInfo.systemUptime
        read = 0
        let tick = Timer(timeInterval: 0.08, target: self, selector: #selector(check), userInfo: nil, repeats: true)
        tick.tolerance = 0.02
        RunLoop.main.add(tick, forMode: .common)
        timer = tick
    }

    private func hide() {
        if shown != nil { popup.orderOut(nil); label.stringValue = ""; shown = nil }
    }

    @objc private func check() {
        let now = ProcessInfo.processInfo.systemUptime
        guard active, let app = TerminalScope.frontmost, observedPID == app.processIdentifier else {
            update()
            return
        }
        let pt = NSEvent.mouseLocation
        if NSEvent.pressedMouseButtons != 0 || hypot(pt.x - last.x, pt.y - last.y) > 3 {
            last = pt
            moved = now
            read = 0
            hide()
            return
        }
        guard now - moved >= 0.24, now - read > (shown == nil ? 0.7 : 0.26) else { return }
        read = now
        let result = TerminalReader.read(at: pt, in: app, probe: health.probing)
        guard let phrase = result.phrase, phrase.utf16.count < 1200,
              TerminalScope.frontmost?.processIdentifier == app.processIdentifier,
              hypot(pt.x - NSEvent.mouseLocation.x, pt.y - NSEvent.mouseLocation.y) <= 3,
              TerminalScope.ownsPoint(pt, app: app) else {
            hide()
            report(result)
            return
        }
        display(phrase, at: pt)
        report(result, visible: popup.isVisible && popup.isOnActiveSpace)
    }

    private func report(_ result: HoverResult, visible: Bool = false) {
        let status = visible ? "Showing Arabic" : result.status
        if status != lastStatus {
            stateItem.title = status
            lastStatus = status
            statusItemHint(status)
        }
        health.update(result, visible: visible)
    }

    private func statusItemHint(_ message: String) {
        status.button?.toolTip = "Rex Arabic Hover — " + message
    }

    private func display(_ phrase: String, at pt: CGPoint) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pt) }) else { return }
        guard phrase != shown || !popup.isVisible else { return }
        shown = phrase
        let text = Arabic.attributed(phrase)
        let maxSize = CGSize(width: min(480, screen.visibleFrame.width - 60), height: screen.visibleFrame.height * 0.45)
        let measured = text.boundingRect(with: maxSize, options: [.usesLineFragmentOrigin, .usesFontLeading])
        let size = CGSize(width: ceil(measured.width) + 36, height: ceil(measured.height) + 26)
        popup.setFrame(Arabic.placement(near: pt, size: size, visible: screen.visibleFrame), display: false)
        label.frame = NSRect(origin: .zero, size: size).insetBy(dx: 14, dy: 10)
        label.attributedStringValue = text
        popup.orderFrontRegardless()
    }
}

// Opt-in local verification. Store one current state, never terminal content,
// pointer coordinates, other app identifiers, or a history of activity.
private final class Health {
    private let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("local.rex.arabic-hover")
    private var last = ""
    private var probed = false
    private var opened = false
    private var didRead = false
    private var lastGrid = ""
    private var lastHit = ""
    private lazy var expiry: Date = {
        guard let data = try? root.appendingPathComponent("check").resourceValues(forKeys:[.contentModificationDateKey]),
              let start = data.contentModificationDate else { return .distantPast }
        return start.addingTimeInterval(900)
    }()
    var probing: Bool { !probed && Date() < expiry }
    func update(_ result: HoverResult, visible: Bool) {
        guard Date() < expiry else { return }
        probed = probed || result.probe
        opened = opened || visible
        didRead = didRead || result.canRead
        if !result.grid.isEmpty { lastGrid = result.grid }
        if !result.hit.isEmpty { lastHit = result.hit }
        let line = "\(result.status) / permitted \(AXIsProcessTrusted()) / found terminal \(didRead) / hit \(lastHit) / \(lastGrid) / grid test \(probed) / popup seen \(opened)\n"
        guard last != line, FileManager.default.fileExists(atPath:root.appendingPathComponent("check").path) else { return }
        last = line
        try? line.write(to:root.appendingPathComponent("status"),atomically:true,encoding:.utf8)
    }
}
