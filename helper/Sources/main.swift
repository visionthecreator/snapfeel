// Snapfeel Helper — optional menu-bar companion for the Snapfeel plugin for Figma Design.
// https://github.com/visionthecreator/snapfeel · MIT License
//
// What it does (and only this):
//  • Watches Figma Desktop (launch/quit/activation and the selected document tab).
//  • When the selected document has no running plugin instance, it presses
//    Plugins ▸ … ▸ Snapfeel (Auto-start) ▸ "Start automatically" through the macOS
//    Accessibility API — the same menu item a person would click. Figma itself is untouched.
//  • Runs a loopback-only WebSocket (ws://localhost:41445) that plugin instances join to
//    report presence and receive the global on/off switch. Haptics never pass through it.
//  • Shows a menu-bar icon with the switch, status and shortcuts.
//
// It sends nothing over the internet. The only network requests are to the plugin
// instances on this Mac and a health check of HapticWebPlugin on 127.0.0.1.
//
// Low cost by design: no polling while Figma is in the background; a 1.5 s tab check
// while Figma is frontmost; everything else is event driven.

import AppKit
import ApplicationServices
import Network

let figmaBundleID = "com.figma.Desktop"
let helperPort: UInt16 = 41445
// Identity comes from Info.plist, so renaming needs no code change.
let bundleID = Bundle.main.bundleIdentifier ?? "io.github.snapfeel.helper"
let appName = (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String) ?? "Snapfeel Helper"
let appVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "?"
let releasesURL = URL(string: (Bundle.main.object(forInfoDictionaryKey: "SFReleasesURL") as? String)
    ?? "https://github.com/visionthecreator/snapfeel/releases")!
// The helper only knows the plugin by its menu titles. They can be overridden without
// rebuilding (for example after renaming the plugin):
//   defaults write io.github.snapfeel.helper pluginTitle "…"
func setting(_ key: String, _ fallback: String) -> String {
    let v = UserDefaults.standard.string(forKey: key) ?? ""
    return v.isEmpty ? fallback : v
}
let autoCommandTitle = setting("autoCommand", "Start automatically")
let panelCommandTitle = setting("panelCommand", "Open panel")
let pluginTitle = setting("pluginTitle", (Bundle.main.object(forInfoDictionaryKey: "SFPluginTitle") as? String) ?? "Snapfeel (Auto-start)")
let hapticHealthURL = URL(string: "https://local.jmw.nz:41443/")!
let launchAgentLabel = bundleID
let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/\(appName).log")

// Writes to ~/Library/Logs/<app>.log itself (works however the app was started),
// trimmed to the last ~256 KB at launch so long sessions never grow it without bound.
let logHandle: FileHandle? = {
    let fm = FileManager.default
    try? fm.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    if let size = (try? fm.attributesOfItem(atPath: logURL.path))?[.size] as? Int, size > 512_000,
       let data = try? Data(contentsOf: logURL) {
        try? data.suffix(256_000).write(to: logURL)
    }
    if !fm.fileExists(atPath: logURL.path) { fm.createFile(atPath: logURL.path, contents: nil) }
    let h = try? FileHandle(forWritingTo: logURL)
    h?.seekToEndOfFile()
    return h
}()
func log(_ s: String) {
    let line = "[\(ISO8601DateFormatter().string(from: Date()))] \(s)\n"
    logHandle?.write(line.data(using: .utf8)!)
}

// MARK: - Plugin instances (WebSocket server)

final class Instance {
    let conn: NWConnection
    var id = ""
    var file = ""
    var command = ""
    var haptic = false
    var helloAt = Date()
    var tab: AXUIElement?     // Figma tab the instance runs in
    var uptime: Double = 0    // ms the plugin had been running when it said hello
    var visible: Bool?        // its tab is the one on screen (answer to "where are you?")
    init(conn: NWConnection) { self.conn = conn }
}

final class HelperServer {
    private var listener: NWListener?
    private(set) var instances: [ObjectIdentifier: Instance] = [:]
    var onChange: (() -> Void)?
    var onEnabledFromPlugin: ((Bool) -> Void)?
    var onDisconnect: ((Instance) -> Void)?
    var onHello: ((Instance) -> Void)?
    var onNeedWindow: ((Instance) -> Void)?
    var currentEnabled: () -> Bool = { true }

    func start() -> Bool {
        let ws = NWProtocolWebSocket.Options()
        ws.autoReplyPing = true
        ws.maximumMessageSize = 64 * 1024
        // Accept only Figma plugin iframes (Origin: null) or native clients (no Origin).
        // Regular websites cannot drive the switch.
        ws.setClientRequestHandler(DispatchQueue.main) { _, headers in
            let origin = headers.first { $0.name.lowercased() == "origin" }?.value
            let ok = origin == nil || origin == "null"
            if !ok { log("rejected websocket origin \(origin ?? "")") }
            return NWProtocolWebSocket.Response(status: ok ? .accept : .reject, subprotocol: nil, additionalHeaders: nil)
        }
        let params = NWParameters.tcp
        params.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        params.requiredInterfaceType = .loopback     // never reachable from the network
        params.allowLocalEndpointReuse = true
        do {
            let l = try NWListener(using: params, on: NWEndpoint.Port(rawValue: helperPort)!)
            l.newConnectionHandler = { [weak self] c in self?.accept(c) }
            l.stateUpdateHandler = { st in if case .failed(let e) = st { log("listener failed: \(e)") } }
            l.start(queue: .main)
            listener = l
            return true
        } catch {
            log("cannot listen on \(helperPort): \(error)")
            return false
        }
    }

    private func accept(_ c: NWConnection) {
        let inst = Instance(conn: c)
        let key = ObjectIdentifier(c)
        instances[key] = inst
        c.stateUpdateHandler = { [weak self] st in
            switch st {
            case .failed, .cancelled: self?.drop(key)
            default: break
            }
        }
        c.start(queue: .main)
        receive(key)
    }

    private func drop(_ key: ObjectIdentifier) {
        guard let inst = instances.removeValue(forKey: key) else { return }
        inst.conn.cancel()
        log("instance left: \(inst.file.isEmpty ? "?" : inst.file)")
        onDisconnect?(inst)
        onChange?()
    }

    private func receive(_ key: ObjectIdentifier) {
        guard let inst = instances[key] else { return }
        inst.conn.receiveMessage { [weak self] data, _, _, error in
            guard let self = self else { return }
            if let data = data, !data.isEmpty { self.handle(key, data) }
            if error != nil { self.drop(key); return }
            self.receive(key)
        }
    }

    private func handle(_ key: ObjectIdentifier, _ data: Data) {
        guard let inst = instances[key],
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else { return }
        switch type {
        case "hello":
            inst.id = obj["id"] as? String ?? ""
            inst.file = obj["file"] as? String ?? ""
            inst.command = obj["command"] as? String ?? ""
            inst.haptic = obj["haptic"] as? Bool ?? false
            inst.helloAt = Date()
            inst.uptime = (obj["uptime"] as? Double) ?? 0
            inst.visible = obj["visible"] as? Bool
            onHello?(inst)
            onNeedWindow?(inst)
            log("instance joined: \(inst.file) [\(inst.command)] tab=\(inst.tab != nil)")
            // Bring the newcomer in line with the global switch.
            send(inst, ["type": "enabled", "value": currentEnabled()])
        case "haptic":
            inst.haptic = obj["ok"] as? Bool ?? false
        case "enabled":
            if let v = obj["value"] as? Bool { onEnabledFromPlugin?(v) }
        case "chipPos":
            // The user moved the corner chip in one tab: the others follow.
            if let anchor = obj["anchor"] {
                for other in instances.values where other !== inst { send(other, ["type": "chipPos", "anchor": anchor]) }
            }
        case "where":
            onNeedWindow?(inst)
        case "visible":
            inst.visible = obj["value"] as? Bool
        default: break
        }
        onChange?()
    }

    func send(_ inst: Instance, _ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj) else { return }
        let meta = NWProtocolWebSocket.Metadata(opcode: .text)
        let ctx = NWConnection.ContentContext(identifier: "msg", metadata: [meta])
        inst.conn.send(content: data, contentContext: ctx, isComplete: true, completion: .contentProcessed { _ in })
    }

    func broadcast(_ obj: [String: Any]) { instances.values.forEach { send($0, obj) } }

    var named: [String] { instances.values.filter { !$0.file.isEmpty }.map { $0.file } }
}

// MARK: - Figma control through the Accessibility API

final class FigmaController {
    var pid: pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: figmaBundleID).first?.processIdentifier
    }
    var isRunning: Bool { pid != nil }
    var isFrontmost: Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == figmaBundleID }

    private func attr(_ el: AXUIElement, _ name: String) -> AnyObject? {
        var v: AnyObject?
        return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
    }
    private func children(_ el: AXUIElement) -> [AXUIElement] {
        (attr(el, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    }
    private func title(_ el: AXUIElement) -> String { (attr(el, kAXTitleAttribute) as? String) ?? "" }
    /// Tab buttons expose their document name as the description, not the title.
    func label(_ el: AXUIElement) -> String {
        let t = title(el)
        return t.isEmpty ? ((attr(el, kAXDescriptionAttribute) as? String) ?? "") : t
    }

    /// Chromium/Electron keeps its accessibility tree off until an assistive app asks for it.
    /// AXManualAccessibility is Electron's documented switch for that (no permission changes).
    /// Set once per Figma process.
    private var preparedPid: pid_t = 0
    private var lastRequest = Date.distantPast
    private func appElement() -> AXUIElement? {
        guard let pid = pid else { return nil }
        let app = AXUIElementCreateApplication(pid)
        if pid != preparedPid { requestTree(app, pid, reason: "new process") }
        return app
    }
    private func requestTree(_ app: AXUIElement, _ pid: pid_t, reason: String) {
        lastRequest = Date()
        // Electron's switch, plus the generic one Chromium also honours.
        let r1 = AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let r2 = AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        log("figma accessibility tree requested (pid \(pid), \(reason)): manual=\(r1.rawValue) enhanced=\(r2.rawValue)")
        if r1 == .success || r2 == .success { preparedPid = pid }
    }
    /// Figma's document window: focused, else main, else the first window.
    /// While Figma answers nothing (just launched), the request is repeated every 5 s.
    func window() -> AXUIElement? {
        guard let app = appElement(), let pid = pid else { return nil }
        for a in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            if let w = attr(app, a) { return (w as! AXUIElement) }
        }
        if let ws = attr(app, kAXWindowsAttribute) as? [AXUIElement], let w = ws.first { return w }
        if Date().timeIntervalSince(lastRequest) > 5 { requestTree(app, pid, reason: "no window yet") }
        return nil
    }

    /// Title of Figma's focused window = name of the active document tab.
    func activeTitle() -> String? {
        guard let win = window() else { return nil }
        return title(win)
    }

    /// The selected document tab (an AXTabButton whose value is 1). Several tabs can share
    /// a name ("Untitled"), so tabs are told apart by element identity, not by title.
    /// Figma has several tab groups (document tabs, Design/Prototype…): the document tab
    /// bar is the one holding the "Home" tab, or failing that the one highest on screen.
    /// It is found once and cached, so the regular check reads only a few elements.
    private var tabBar: AXUIElement?

    private func tabButtons(_ group: AXUIElement) -> [AXUIElement] {
        var out: [AXUIElement] = []
        func walk(_ el: AXUIElement, _ depth: Int) {
            for c in children(el) {
                if (attr(c, kAXSubroleAttribute) as? String) == "AXTabButton" { out.append(c) }
                else if depth < 6 { walk(c, depth + 1) }
            }
        }
        walk(group, 0)
        return out
    }
    private func yOf(_ el: AXUIElement) -> CGFloat {
        guard let v = attr(el, kAXPositionAttribute) else { return .greatestFiniteMagnitude }
        var p = CGPoint.zero
        AXValueGetValue(v as! AXValue, .cgPoint, &p)
        return p.y
    }
    func tabGroups() -> [AXUIElement] {
        guard let win = window() else { return [] }
        var queue: [(AXUIElement, Int)] = [(win, 0)]
        var head = 0, groups: [AXUIElement] = []
        while head < queue.count && head < 2500 {
            let (el, depth) = queue[head]; head += 1
            if (attr(el, kAXRoleAttribute) as? String) == "AXTabGroup" { groups.append(el); continue }
            if depth < 12 { queue.append(contentsOf: children(el).map { ($0, depth + 1) }) }
        }
        return groups
    }
    private func findTabBar() -> AXUIElement? {
        let groups = tabGroups().filter { !tabButtons($0).isEmpty }
        if let home = groups.first(where: { tabButtons($0).contains { label($0) == "Home" } }) { return home }
        return groups.min { yOf($0) < yOf($1) }
    }
    func allTabs() -> [AXUIElement] {
        var tabs = tabBar.map(tabButtons) ?? []
        if tabs.isEmpty { tabBar = findTabBar(); tabs = tabBar.map(tabButtons) ?? [] }
        return tabs
    }
    func selectedTab() -> AXUIElement? {
        var tabs = tabBar.map(tabButtons) ?? []
        if tabs.isEmpty { tabBar = findTabBar(); tabs = tabBar.map(tabButtons) ?? [] }
        return tabs.first { (attr($0, kAXValueAttribute) as? NSNumber)?.intValue == 1 }
    }
    func resetTabBar() { tabBar = nil; helpButton = nil }

    // ---- window geometry for the plugin's corner chip ----
    private var helpButton: AXUIElement?
    private func point(_ el: AXUIElement, _ a: String) -> CGPoint? {
        guard let v = attr(el, a) else { return nil }
        var p = CGPoint.zero
        return AXValueGetValue(v as! AXValue, .cgPoint, &p) ? p : nil
    }
    private func size(_ el: AXUIElement) -> CGSize? {
        guard let v = attr(el, kAXSizeAttribute) else { return nil }
        var s = CGSize.zero
        return AXValueGetValue(v as! AXValue, .cgSize, &s) ? s : nil
    }
    /// Size of Figma's document window, in points (cheap: two attribute reads).
    func windowSize() -> CGSize? { window().flatMap(size) }
    /// Window size and the frame of Figma's "?" (Help) button relative to the window,
    /// in points. The button is found once and cached.
    func windowInfo() -> [String: Any]? {
        guard let win = window(), let wp = point(win, kAXPositionAttribute), let ws = size(win) else { return nil }
        var info: [String: Any] = ["w": Double(ws.width), "h": Double(ws.height)]
        // Plugin "window space" starts right under the document tab bar.
        if tabBar == nil { _ = allTabs() }
        if let tb = tabBar, let tp = point(tb, kAXPositionAttribute), let ts = size(tb) {
            info["top"] = Double(tp.y + ts.height - wp.y)
        }
        if helpButton == nil || point(helpButton!, kAXPositionAttribute) == nil { helpButton = findHelp(win) }
        if let hb = helpButton, let hp = point(hb, kAXPositionAttribute), let hs = size(hb) {
            info["help"] = ["x": Double(hp.x - wp.x), "y": Double(hp.y - wp.y), "w": Double(hs.width), "h": Double(hs.height)]
        }
        return info
    }
    private func findHelp(_ win: AXUIElement) -> AXUIElement? {
        var queue: [(AXUIElement, Int)] = [(win, 0)]
        var head = 0
        while head < queue.count && head < 4000 {
            let (el, depth) = queue[head]; head += 1
            if (attr(el, kAXRoleAttribute) as? String) == "AXPopUpButton", label(el) == "Help" { return el }
            if depth < 14 { queue.append(contentsOf: children(el).map { ($0, depth + 1) }) }
        }
        return nil
    }

    /// Diagnostics (kill -USR1): what the helper sees in Figma's window.
    func dump() -> String {
        var lines: [String] = ["AX=\(AXIsProcessTrusted()) frontmost=\(isFrontmost) pid=\(pid ?? 0) title=\(activeTitle() ?? "nil")"]
        if let app = appElement() {
            for a in [kAXFocusedWindowAttribute, kAXMainWindowAttribute, kAXWindowsAttribute, kAXMenuBarAttribute, kAXRoleAttribute] {
                var v: AnyObject?
                let e = AXUIElementCopyAttributeValue(app, a as CFString, &v)
                lines.append("\(a): \(e.rawValue)")
            }
        }
        for (i, g) in tabGroups().enumerated() {
            let tabs = tabButtons(g).map { "\(label($0))=\((attr($0, kAXValueAttribute) as? NSNumber)?.intValue ?? -1)" }
            lines.append("group \(i) y=\(Int(yOf(g))): \(tabs.joined(separator: ", "))")
        }
        lines.append("selected: \(selectedTab().map(label) ?? "nil")")
        lines.append("menu item found: \(findCommand(autoCommandTitle) != nil)")
        return lines.joined(separator: "\n  ")
    }
    func isHomeTab(_ tab: AXUIElement) -> Bool { label(tab) == "Home" }

    /// Finds Plugins ▸ … ▸ <plugin> ▸ <command> in Figma's real menu bar.
    private func findCommand(_ command: String) -> AXUIElement? {
        guard let app = appElement() else { return nil }
        guard let barObj = attr(app, kAXMenuBarAttribute) else { return nil }
        let bar = barObj as! AXUIElement
        // English Figma: the "Plugins" menu. Localized Figma: search every top-level menu.
        let tops = children(bar)
        let plugins = tops.first(where: { title($0) == "Plugins" })
        func dfs(_ el: AXUIElement, _ parentTitle: String, _ depth: Int) -> AXUIElement? {
            if depth > 6 { return nil }
            for c in children(el) {
                let t = title(c)
                if t == command && parentTitle == pluginTitle { return c }
                if let hit = dfs(c, t.isEmpty ? parentTitle : t, depth + 1) { return hit }
            }
            return nil
        }
        if let p = plugins, let hit = dfs(p, "Plugins", 0) { return hit }
        for top in tops where !(plugins.map { $0 == top } ?? false) {
            if let hit = dfs(top, title(top), 0) { return hit }
        }
        return nil
    }

    /// Is the command in Figma's menu right now? (The Plugins menu says "Loading…" at first.)
    func hasCommand(_ command: String) -> Bool { findCommand(command) != nil }

    /// Has the selected document finished loading? Figma lists the plugins in its menu up to
    /// a second or more BEFORE a document is ready, and a plugin started in that gap hangs
    /// inside Figma for good. The editor's toolbar (a row of toggle buttons) only exists once
    /// the document is open, whatever Figma's language is, so it is the signal.
    func documentReady() -> Bool {
        guard let win = window() else { return false }
        var queue: [(AXUIElement, Int)] = [(win, 0)]
        var head = 0, toggles = 0
        while head < queue.count && head < 4000 {
            let (el, depth) = queue[head]; head += 1
            if (attr(el, kAXSubroleAttribute) as? String) == "AXToggleButton" {
                toggles += 1
                if toggles >= 6 { return true }     // the developer console alone has 2 or 3
            }
            if depth < 22 { queue.append(contentsOf: children(el).map { ($0, depth + 1) }) }
        }
        return false
    }

    /// Cancels a start of our plugin that hangs in Figma: presses the button in Figma's
    /// "Running <plugin> · Cancel" bar. Only that bar is touched (never another plugin's).
    /// Returns false when there is no such bar.
    func cancelHungStart() -> Bool {
        guard let win = window() else { return false }
        var queue: [(AXUIElement, Int)] = [(win, 0)]
        var head = 0
        while head < queue.count && head < 6000 {
            let (el, depth) = queue[head]; head += 1
            if (attr(el, kAXRoleAttribute) as? String) == "AXStaticText" {
                let text = (attr(el, kAXValueAttribute) as? String) ?? label(el)
                // "Running Snapfeel (Auto-start)" in any language; the bare name is a window title.
                if text.contains(pluginTitle), text != pluginTitle, text.count < pluginTitle.count + 40,
                   let button = onlyButton(near: el) {
                    return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
                }
            }
            if depth < 30 { queue.append(contentsOf: children(el).map { ($0, depth + 1) }) }
        }
        return false
    }
    /// The single button that shares a small container with `el` (nil if there are several).
    private func onlyButton(near el: AXUIElement) -> AXUIElement? {
        var node = el
        for _ in 0..<4 {
            guard let p = attr(node, kAXParentAttribute) else { return nil }
            node = p as! AXUIElement
            var buttons: [AXUIElement] = []
            func walk(_ e: AXUIElement, _ d: Int) {
                if (attr(e, kAXRoleAttribute) as? String) == "AXButton" { buttons.append(e); return }
                if d < 5 && buttons.count < 3 { children(e).forEach { walk($0, d + 1) } }
            }
            walk(node, 0)
            if !buttons.isEmpty { return buttons.count == 1 ? buttons[0] : nil }
        }
        return nil
    }

    enum RunResult { case ok, noFigma, noAccess, notFound, disabled, failed }

    func run(_ command: String) -> RunResult {
        guard isRunning else { return .noFigma }
        guard AXIsProcessTrusted() else { return .noAccess }
        guard let item = findCommand(command) else { return .notFound }
        if let enabled = attr(item, kAXEnabledAttribute) as? Bool, !enabled { return .disabled }
        return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success ? .ok : .failed
    }
}

// MARK: - Launch at login (user LaunchAgent, no special entitlements)

enum LoginItem {
    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(launchAgentLabel).plist")
    }
    static var isEnabled: Bool { FileManager.default.fileExists(atPath: plistURL.path) }

    static func set(_ on: Bool) {
        if on {
            let exe = Bundle.main.executablePath ?? CommandLine.arguments[0]
            let plist: [String: Any] = [
                "Label": launchAgentLabel,
                "ProgramArguments": [exe],
                "RunAtLoad": true,
                // Restart after a crash, but not after "Quit" (clean exit).
                "KeepAlive": ["SuccessfulExit": false],
                "ProcessType": "Interactive",
                "LimitLoadToSessionType": "Aqua",
            ]
            try? FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? data.write(to: plistURL)
            }
        } else {
            try? FileManager.default.removeItem(at: plistURL)
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let server = HelperServer()
    let figma = FigmaController()
    var statusItem: NSStatusItem!
    var titleTimer: Timer?
    var accessTimer: Timer?
    var lastTab: AXUIElement?                      // selected Figma tab last seen
    var pending: (tab: AXUIElement, at: Date)?     // launched, waiting for the instance's hello
    var unconfirmed: [AXUIElement] = []            // launched, but the user left the tab before the hello
    var recoveries: [AXUIElement] = []             // tabs where a hung start was cancelled (one entry per time)
    var stuck: [AXUIElement] = []                  // Figma cannot run plugins there until the tab is reopened
    var attemptID = 0                              // only the newest start attempt goes on
    var hapticServerOK: Bool?
    var usr1: DispatchSourceSignal?
    var usr2: DispatchSourceSignal?

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "enabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "enabled") }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        let args = CommandLine.arguments
        // Test hook: draw the setup window to a PNG and quit (starts nothing).
        if let i = args.firstIndex(of: "--render-setup"), i + 1 < args.count {
            let w = setupWindow()
            w.render(to: args[i + 1]); exit(0)
        }
        // Relaunched by the updater: wait for the old copy to quit and free the port.
        if let i = args.firstIndex(of: "--after-update"), i + 1 < args.count, let old = pid_t(args[i + 1]) {
            for _ in 0..<50 where kill(old, 0) == 0 { usleep(100_000) }
        }
        if Install.checkLocation() { exit(0) }
        // One helper only: a second copy (or a launchd restart racing a manual open) quits.
        let me = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0.processIdentifier != me }
        if !others.isEmpty { log("already running; exiting"); exit(0) }
        guard server.start() else { log("port busy; another helper is running"); exit(0) }

        Install.syncPlugin()
        let firstRun = UserDefaults.standard.object(forKey: "didSetupLogin") == nil
        if firstRun {
            UserDefaults.standard.set(true, forKey: "didSetupLogin")
            LoginItem.set(true)  // first run: start at login (can be turned off in the menu)
        } else if LoginItem.isEnabled {
            LoginItem.set(true)  // keep the login item pointing at wherever the app is now
        }
        Updater.shared.schedule()

        server.currentEnabled = { [weak self] in self?.enabled ?? true }
        server.onChange = { [weak self] in self?.refreshIcon() }
        server.onEnabledFromPlugin = { [weak self] v in self?.setEnabled(v, from: "plugin") }
        server.onNeedWindow = { [weak self] inst in
            guard let self = self, AXIsProcessTrusted(), let info = self.figma.windowInfo() else { return }
            self.server.send(inst, ["type": "figmaWindow", "info": info])
        }
        server.onHello = { [weak self] inst in
            // A plugin always starts in the selected tab; a launch we triggered names it exactly.
            // Which tab is this instance in? Plugins cannot tell, so:
            //  1. launched by us a moment ago -> the tab we launched it in;
            //  2. otherwise (reconnect, hot reload, started by hand) -> the only tab with
            //     that document name, if the name is unique;
            //  3. ambiguous names ("Untitled" ×3) -> unassigned (no guessing).
            guard let self = self else { return }
            if !UserDefaults.standard.bool(forKey: "pluginSeen") {
                UserDefaults.standard.set(true, forKey: "pluginSeen")
                self.setup?.update()
            }
            // Only a plugin that has just started can be the one we launched
            // (reconnecting instances have been running for longer).
            let tabs = self.figma.allTabs()
            if let p = self.pending, Date().timeIntervalSince(p.at) < self.startTimeout, inst.uptime < 5000 {
                // Figma may have recreated the tab's element meanwhile: then it is the selected one.
                inst.tab = tabs.contains { CFEqual($0, p.tab) } ? p.tab : self.figma.selectedTab()
                self.pending = nil
                self.recoveries.removeAll { self.same($0, p.tab) }
            } else {
                let same = tabs.filter { self.figma.label($0) == inst.file }
                if same.count == 1 { inst.tab = same[0] }
            }
            if let t = inst.tab {
                self.unconfirmed.removeAll { self.same($0, t) }
                self.stuck.removeAll { self.same($0, t) }
            }
        }
        // An instance that leaves (Cancel, Detener, another plugin took the tab) is not
        // relaunched on the spot, so stopping it by hand is respected. It comes back the
        // next time that tab is selected or Figma comes to the front.

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        refreshIcon()

        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(appActivated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        ws.addObserver(self, selector: #selector(appLaunched(_:)), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        ws.addObserver(self, selector: #selector(appTerminated(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)

        signal(SIGUSR1, SIG_IGN)
        let sig = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        sig.setEventHandler { [weak self] in
            guard let self = self else { return }
            log("diagnostics:\n  " + self.figma.dump() + "\n  instances: " +
                self.server.instances.values.map { "\($0.file)[tab=\($0.tab != nil)]" }.joined(separator: ", "))
        }
        sig.resume()
        usr1 = sig
        // Test hook (kill -USR2): runs exactly what the menu's "Haptic Feedback" item runs.
        signal(SIGUSR2, SIG_IGN)
        let sig2 = DispatchSource.makeSignalSource(signal: SIGUSR2, queue: .main)
        sig2.setEventHandler { [weak self] in self?.toggleEnabled() }
        sig2.resume()
        usr2 = sig2
        if firstRun || !UserDefaults.standard.bool(forKey: "pluginSeen") {
            setupWindow().present()          // the guide asks for Accessibility with its own button
            requestAccess(prompt: false)
        } else if !AXIsProcessTrusted() { requestAccess() }
        if figma.isFrontmost { startTitleWatch() }
        if figma.isRunning {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.ensureActiveDocument(reason: "helper started")
            }
        }
        log("helper \(appVersion) started from \(Bundle.main.bundlePath) (enabled=\(enabled), AX=\(AXIsProcessTrusted()))")
    }

    // MARK: Setup guide

    var setup: SetupWindow?
    func setupWindow() -> SetupWindow {
        if let s = setup { return s }
        let s = SetupWindow()
        s.status = { [weak self] in
            SetupWindow.Status(haptics: self?.hapticServerOK, access: AXIsProcessTrusted(),
                               plugin: !(self?.server.instances.isEmpty ?? true) || UserDefaults.standard.bool(forKey: "pluginSeen"))
        }
        s.refreshHaptics = { [weak self] done in self?.checkHapticServer(done) ?? done() }
        s.onAllowAccess = { [weak self] in
            UserDefaults.standard.set(true, forKey: "axPrompted")
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            if !AXIsProcessTrustedWithOptions(opts) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
            self?.requestAccess(prompt: false)
        }
        setup = s
        return s
    }

    @objc func openSetup() { setupWindow().present() }

    // MARK: Accessibility permission

    /// Shows the macOS prompt at most once per installation, then only checks quietly
    /// every 2 s until access is granted (AXIsProcessTrusted has no side effects).
    /// Never loops on prompts: the menu has a "Grant Accessibility Permission…" item for later.
    func requestAccess(prompt: Bool = true) {
        if prompt && !UserDefaults.standard.bool(forKey: "axPrompted") {
            UserDefaults.standard.set(true, forKey: "axPrompted")
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
            log("accessibility prompt shown (once)")
        }
        guard accessTimer == nil else { return }
        accessTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            guard AXIsProcessTrusted() else { return }
            t.invalidate()
            self?.accessTimer = nil
            log("accessibility granted")
            self?.refreshIcon()
            self?.setup?.update()
            if self?.figma.isFrontmost == true {
                self?.startTitleWatch()
                self?.ensureActiveDocument(reason: "access granted")
            }
        }
    }

    // MARK: Figma lifecycle

    func isFigma(_ n: Notification) -> Bool {
        (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == figmaBundleID
    }

    @objc func appActivated(_ n: Notification) {
        if isFigma(n) {
            startTitleWatch()
            ensureActiveDocument(reason: "figma activated")
        } else {
            stopTitleWatch()   // nothing to do while Figma is in the background
        }
    }
    @objc func appLaunched(_ n: Notification) {
        guard isFigma(n) else { return }
        log("figma launched")
        figma.resetTabBar()
        forgetTabs()
        // Start in the restored document even if Figma opens in the background.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.ensureActiveDocument(reason: "figma launched")
        }
    }
    @objc func appTerminated(_ n: Notification) {
        guard isFigma(n) else { return }
        log("figma quit")
        figma.resetTabBar()
        stopTitleWatch()
        forgetTabs()
        refreshIcon()
    }

    func startTitleWatch() {
        guard titleTimer == nil else { return }
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in self?.checkTab() }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        titleTimer = t
    }
    func stopTitleWatch() { titleTimer?.invalidate(); titleTimer = nil }

    func same(_ a: AXUIElement?, _ b: AXUIElement?) -> Bool {
        guard let a = a, let b = b else { return false }
        return CFEqual(a, b)
    }

    var lastWindowSize: CGSize?
    func checkTab() {
        guard figma.isFrontmost, AXIsProcessTrusted() else { return }
        // Window resized (or moved to another display): plugins re-place their chip.
        if let sz = figma.windowSize(), sz != lastWindowSize {
            let first = lastWindowSize == nil
            lastWindowSize = sz
            if !first, let info = figma.windowInfo() { server.broadcast(["type": "figmaWindow", "info": info]) }
        }
        guard let tab = figma.selectedTab() else { return }
        if !same(tab, lastTab) {
            lastTab = tab
            ensureActiveDocument(reason: "tab changed")
        } else if let miss = lastMiss, Date().timeIntervalSince(miss) > 10, !covered(tab) {
            // Retries ran out before Figma showed its plugin menu (slow start, window on
            // another display, editor not focused yet): one more try every 10 s, only
            // while Figma is in front.
            lastMiss = nil
            ensureActiveDocument(reason: "menu late", patient: false)
        }
    }
    var lastMiss: Date?
    let startTimeout = 8.0            // s without a hello = the start failed
    let settleTime = 0.8              // s the document must stay ready before starting
    let hiddenInterfaceWait = 20.0    // s to wait for the toolbar before starting anyway

    func covered(_ tab: AXUIElement) -> Bool {
        server.instances.values.contains { same($0.tab, tab) }
    }

    func forgetTabs() {
        attemptID += 1
        lastTab = nil; pending = nil; lastMiss = nil
        unconfirmed = []; recoveries = []; stuck = []
    }

    // Starting the plugin
    //
    // Figma has ONE plugin sandbox per tab. Pressing the command while a document is still
    // loading makes the start hang inside Figma before any plugin code runs, and pressing it
    // again on top of that fails with "An error occurred while running this plugin" (console:
    // "Cannot create two CppVm objects at the same time") until the tab is reopened. Hence:
    //  1. start only when the document is ready (documentReady), seen twice in a row;
    //  2. one attempt at a time, and never a second press while one is unanswered;
    //  3. a start that gives no sign of life is cancelled first, then repeated.

    /// Makes sure the selected tab has a running plugin instance.
    /// `patient: false` = a single look, without the series of retries.
    func ensureActiveDocument(reason: String, force: Bool = false, patient: Bool = true) {
        attemptID += 1            // replaces any attempt still waiting
        attempt(Attempt(id: attemptID, reason: reason, force: force, patient: patient))
    }

    struct Attempt {
        let id: Int, reason: String, force: Bool, patient: Bool
        var misses = 0                // looks without the command in the menu
        var tab: AXUIElement?         // tab the two fields below refer to
        var menuSince: Date?          // command first seen
        var readySince: Date?         // command + document ready, without interruption
        var asked = false
    }

    func again(_ a: Attempt, after s: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in self?.attempt(a) }
    }

    func attempt(_ from: Attempt) {
        var a = from
        guard a.id == attemptID else { return }
        // Works with Figma in the background too (menu items are pressed through
        // accessibility, Figma is not brought forward).
        guard enabled || a.force, figma.isRunning, AXIsProcessTrusted() else { return }
        // Figma rebuilds its menus when a tab becomes active, and right after launch it adds
        // the plugins only after ~20-30 s. Retry with growing gaps (~75 s in total).
        let gaps: [Double] = [1, 1, 1.5, 2, 3, 5, 8, 12, 18, 25]
        func miss() {
            if a.patient && a.misses < gaps.count { a.misses += 1; again(a, after: gaps[a.misses - 1]) }
            else { lastMiss = Date() }
        }
        guard let tab = figma.selectedTab() else { miss(); return }   // Figma still starting
        lastTab = tab
        if figma.isHomeTab(tab) { return }                      // file browser: nothing to run
        if let p = pending, same(p.tab, tab) { return }         // started, the watchdog decides
        if !a.force {
            if covered(tab) { return }                          // already running there
            if stuck.contains(where: { same($0, tab) }) { return }
        }
        // While loading, Figma recreates its tab elements; and the user may switch tabs.
        if !same(a.tab, tab) { a.tab = tab; a.menuSince = nil; a.readySince = nil; a.asked = false }

        guard figma.hasCommand(autoCommandTitle) else { a.menuSince = nil; a.readySince = nil; miss(); return }
        let now = Date()
        if a.menuSince == nil { a.menuSince = now }
        if !figma.documentReady() {
            a.readySince = nil
            // With Figma's interface hidden there is no toolbar to look for: give up waiting.
            if now.timeIntervalSince(a.menuSince!) < hiddenInterfaceWait { again(a, after: 0.5); return }
        } else {
            if a.readySince == nil { a.readySince = now }
            if now.timeIntervalSince(a.readySince!) < settleTime { again(a, after: settleTime); return }
        }

        // Tabs can share a name ("Untitled"), so after a reconnection it may be unknown which
        // instance is here. Ask before starting: a start would replace the running one.
        let homeless = server.instances.values.filter { $0.tab == nil && $0.file == figma.label(tab) }
        if !homeless.isEmpty && !a.force {
            if !a.asked {
                a.asked = true
                homeless.forEach { $0.visible = nil; server.send($0, ["type": "where?"]) }
                again(a, after: 0.4); return
            }
            let here = homeless.filter { $0.visible == true }
            if here.count == 1 { here[0].tab = tab; log("already running here: \(here[0].file)"); return }
        }

        // An earlier start here never answered: clear it before starting again.
        if unconfirmed.contains(where: { same($0, tab) }) {
            unconfirmed.removeAll { same($0, tab) }
            if figma.cancelHungStart() {
                log("cancelled an unanswered start")
                again(a, after: 1.5); return
            }
        }
        let r = figma.run(autoCommandTitle)
        log("launch (\(a.reason)): \(r)")
        guard r == .ok else { miss(); return }
        lastMiss = nil
        let at = Date()
        pending = (tab, at)
        DispatchQueue.main.asyncAfter(deadline: .now() + startTimeout) { [weak self] in self?.checkStarted(tab, at) }
    }

    /// Watchdog: the plugin says hello within a second of a healthy start.
    func checkStarted(_ tab: AXUIElement, _ at: Date) {
        guard let p = pending, p.at == at else { return }       // it answered
        pending = nil
        guard figma.isRunning, !covered(tab) else { return }
        guard let now = figma.selectedTab(), same(now, tab) else {
            unconfirmed.append(tab)                             // looked at when the tab is back
            log("start not confirmed (tab left)")
            return
        }
        let before = recoveries.filter { same($0, tab) }.count
        let cancelled = figma.cancelHungStart()
        if cancelled && before < 2 {
            recoveries.append(tab)
            log("start hung in Figma: cancelled, trying again")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.ensureActiveDocument(reason: "recovery") }
        } else {
            // Pressing again would only repeat Figma's error message.
            stuck.append(tab)
            log("no answer from the plugin in this tab (cancelled=\(cancelled)); not retrying until it is reopened")
        }
    }

    // MARK: Global switch

    func setEnabled(_ v: Bool, from source: String) {
        guard v != enabled else { return }
        enabled = v
        log("haptics \(v ? "on" : "off") (\(source))")
        server.broadcast(["type": "enabled", "value": v])
        refreshIcon()
        if v { ensureActiveDocument(reason: "switch on") }
    }

    // MARK: Menu bar

    func refreshIcon() {
        guard let button = statusItem?.button else { return }
        let name = enabled ? "hand.tap.fill" : "hand.tap"
        let img = NSImage(systemSymbolName: name, accessibilityDescription: appName)
            ?? NSImage(systemSymbolName: "circle.fill", accessibilityDescription: appName)
        img?.isTemplate = true
        button.image = img
        button.appearsDisabled = !enabled || !AXIsProcessTrusted()
        button.toolTip = "Snapfeel — haptics \(enabled ? "on" : "off")"
    }

    func menuWillOpen(_ menu: NSMenu) {
        rebuild(menu)
        checkHapticServer { [weak self] in self?.rebuild(menu) }
    }

    func checkHapticServer(_ done: @escaping () -> Void) {
        var req = URLRequest(url: hapticHealthURL)
        req.timeoutInterval = 1.5
        URLSession.shared.dataTask(with: req) { [weak self] _, resp, _ in
            DispatchQueue.main.async {
                self?.hapticServerOK = (resp as? HTTPURLResponse)?.statusCode == 200
                done()
            }
        }.resume()
    }

    func rebuild(_ menu: NSMenu) {
        menu.removeAllItems()
        let header = NSMenuItem(title: "Snapfeel \(appVersion)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        let toggle = NSMenuItem(title: "Haptic Feedback", action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.target = self
        toggle.state = enabled ? .on : .off
        menu.addItem(toggle)
        menu.addItem(.separator())

        let docs = server.named
        let status: String
        if !AXIsProcessTrusted() { status = "Needs Accessibility permission" }
        else if !figma.isRunning { status = "Figma is not open" }
        else if let t = lastTab, stuck.contains(where: { same($0, t) }) { status = "Close and reopen this Figma tab to start" }
        else if docs.isEmpty { status = "Waiting for a Figma document" }
        else { status = "Active in \(docs.count) document\(docs.count == 1 ? "" : "s")" }
        addInfo(menu, status)
        let haptic: String
        switch hapticServerOK {
        case .some(true): haptic = "HapticWebPlugin: connected"
        case .some(false): haptic = "HapticWebPlugin: not found (open Logi Options+)"
        case .none: haptic = "HapticWebPlugin: checking…"
        }
        addInfo(menu, haptic)
        for d in Set(docs).sorted() { addInfo(menu, "   • \(d)") }

        if !AXIsProcessTrusted() {
            menu.addItem(.separator())
            let grant = NSMenuItem(title: "Grant Accessibility Permission…", action: #selector(openAccessSettings), keyEquivalent: "")
            grant.target = self
            menu.addItem(grant)
        }

        menu.addItem(.separator())
        let settings = NSMenuItem(title: "\(productName) Settings…", action: #selector(openPanel), keyEquivalent: ",")
        settings.target = self
        settings.isEnabled = figma.isRunning
        menu.addItem(settings)
        let now = NSMenuItem(title: "Start in Current Document", action: #selector(activateNow), keyEquivalent: "")
        now.target = self
        now.isEnabled = figma.isRunning
        menu.addItem(now)

        menu.addItem(.separator())
        let login = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)
        let guide = NSMenuItem(title: "Set Up \(productName)…", action: #selector(openSetup), keyEquivalent: "")
        guide.target = self
        menu.addItem(guide)
        let updates = NSMenuItem(title: "Check for Updates…", action: #selector(checkUpdates), keyEquivalent: "")
        updates.target = self
        menu.addItem(updates)
        let help = NSMenuItem(title: "Help & Troubleshooting…", action: #selector(openHelp), keyEquivalent: "")
        help.target = self
        menu.addItem(help)
        let uninstall = NSMenuItem(title: "Uninstall \(appName)…", action: #selector(uninstall), keyEquivalent: "")
        uninstall.target = self
        menu.addItem(uninstall)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    func addInfo(_ menu: NSMenu, _ s: String) {
        let i = NSMenuItem(title: s, action: nil, keyEquivalent: "")
        i.isEnabled = false
        menu.addItem(i)
    }

    @objc func toggleEnabled() { setEnabled(!enabled, from: "menu") }

    /// Opens the settings panel of the plugin running in the selected Figma tab without
    /// restarting it (the plugin expands its indicator). Falls back to the menu command.
    @objc func openPanel() {
        bringFigmaForward {
            if AXIsProcessTrusted(), let tab = self.figma.selectedTab(),
               let inst = self.server.instances.values.first(where: { $0.tab.map { CFEqual($0, tab) } ?? false }) {
                self.server.send(inst, ["type": "showPanel"])
                log("open panel: expanded the running instance (\(inst.file))")
                return
            }
            let r = self.figma.run(panelCommandTitle)
            log("open panel: \(r)")
        }
    }

    @objc func activateNow() {
        bringFigmaForward {
            if let tab = self.figma.selectedTab() {
                // Asked for by hand: forget past failures; a hung start is cancelled first.
                if self.stuck.contains(where: { self.same($0, tab) }) { self.unconfirmed.append(tab) }
                self.stuck.removeAll { self.same($0, tab) }
                self.recoveries.removeAll { self.same($0, tab) }
            }
            self.ensureActiveDocument(reason: "menu", force: true)
        }
    }

    func bringFigmaForward(_ then: @escaping () -> Void) {
        NSRunningApplication.runningApplications(withBundleIdentifier: figmaBundleID).first?.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: then)
    }

    @objc func openAccessSettings() {
        requestAccess(prompt: false)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc func toggleLogin() { LoginItem.set(!LoginItem.isEnabled) }

    @objc func quit() { NSApp.terminate(nil) }

    func run(_ tool: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
        p.waitUntilExit()
    }

    @objc func checkUpdates() { Updater.shared.check(interactive: true) }

    @objc func openHelp() {
        NSWorkspace.shared.open(URL(string: repoURL.absoluteString + "/blob/main/docs/TROUBLESHOOTING.md")!)
    }

    /// Removes everything the helper installed: login item, preferences, log, the companion
    /// plugin files and the app itself. The Accessibility entry is reset for this app only.
    @objc func uninstall() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Uninstall \(appName)?"
        alert.informativeText = "This removes the helper, its login item, its settings and its Accessibility permission. "
            + "To remove the plugin from Figma too: Plugins → Manage plugins → Development → \(pluginTitle) → Remove."
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        log("uninstalling")
        let fm = FileManager.default
        try? fm.removeItem(at: LoginItem.plistURL)
        try? fm.removeItem(at: logURL)
        try? fm.removeItem(at: Install.supportDir)
        UserDefaults.standard.removePersistentDomain(forName: bundleID)
        // Deleting a running app's bundle is safe on macOS (the code is already in memory).
        try? fm.removeItem(at: Bundle.main.bundleURL)
        run("/usr/bin/tccutil", ["reset", "Accessibility", bundleID])
        // Last: unloading the login item also ends this process (if launchd started it).
        run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(bundleID)"])
        NSApp.terminate(nil)
    }
}

// `--version`: used by the installer to check the app runs, without starting anything.
if CommandLine.arguments.contains("--version") { print(appVersion); exit(0) }

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
