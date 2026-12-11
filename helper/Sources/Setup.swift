// Installation and first-run setup, so nobody needs Terminal:
//  • Install: where the app runs from, and copying the companion Figma plugin (embedded in
//    the app) to a stable folder that Figma remembers across app updates.
//  • SetupWindow: a three-step checklist (haptics bridge, Accessibility, Figma plugin) whose
//    ticks update live, shown on first launch and from the menu.

import AppKit
import ApplicationServices

let productName = (Bundle.main.object(forInfoDictionaryKey: "SFProductName") as? String) ?? "Snapfeel"
let repoURL = URL(string: releasesURL.absoluteString.replacingOccurrences(of: "/releases", with: ""))!

enum Install {
    /// Opened straight from the downloaded disk image, or "translocated" by macOS because it
    /// was never moved out of Downloads: either way the path isn't permanent.
    static var isTemporaryLocation: Bool {
        let p = Bundle.main.bundlePath
        return p.hasPrefix("/Volumes/") || p.contains("/AppTranslocation/")
    }

    static var supportDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/\(productName)")
    }
    /// Where Figma loads the companion plugin from. A local development build can point it at
    /// another folder (Info.plist SFPluginDir, set by scripts/dev-install.sh).
    static var pluginDir: URL {
        if let p = Bundle.main.object(forInfoDictionaryKey: "SFPluginDir") as? String, !p.isEmpty {
            return URL(fileURLWithPath: (p as NSString).expandingTildeInPath)
        }
        return supportDir.appendingPathComponent("Figma Plugin")
    }
    static var manifestURL: URL { pluginDir.appendingPathComponent("manifest.json") }

    /// Copies the plugin bundled in the app to ~/Library/Application Support/<product>/Figma Plugin.
    /// Files are overwritten in place (not deleted first) so Figma's file watcher hot-reloads
    /// the plugin after an update. Unchanged files are not touched.
    static func syncPlugin() {
        // Local development builds: scripts/dev-install.sh copies the plugin itself, and the
        // helper must not touch that folder (it may be in Documents, which macOS protects).
        if let p = Bundle.main.object(forInfoDictionaryKey: "SFPluginDir") as? String, !p.isEmpty { return }
        guard let src = Bundle.main.url(forResource: "Figma Plugin", withExtension: nil) else {
            log("embedded plugin missing"); return
        }
        let fm = FileManager.default
        try? fm.createDirectory(at: pluginDir, withIntermediateDirectories: true)
        var changed: [String] = []
        for name in (try? fm.contentsOfDirectory(atPath: src.path)) ?? [] {
            guard let data = try? Data(contentsOf: src.appendingPathComponent(name)) else { continue }
            let dst = pluginDir.appendingPathComponent(name)
            if (try? Data(contentsOf: dst)) == data { continue }
            do { try data.write(to: dst); changed.append(name) } catch { log("plugin copy failed: \(name): \(error)") }
        }
        if !changed.isEmpty { log("plugin files updated: \(changed.joined(separator: ", "))") }
    }

    static var figmaInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: figmaBundleID) != nil
    }
    static var logiOptionsURL: URL? {
        for id in ["com.logi.optionsplus", "com.logitech.logioptionsplus"] {
            if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { return u }
        }
        for p in ["/Applications/logioptionsplus.app", "/Applications/Logi Options+.app"]
            where FileManager.default.fileExists(atPath: p) { return URL(fileURLWithPath: p) }
        return nil
    }

    /// Asks to move the app to Applications when it runs from the disk image or Downloads.
    /// Returns true if the app must quit.
    static func checkLocation() -> Bool {
        guard isTemporaryLocation else { return false }
        log("running from a temporary location (\(Bundle.main.bundlePath)); asking to move to Applications")
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "Move \(appName) to Applications first"
        a.informativeText = "Drag \"\(appName)\" into the Applications folder, then open it from there. "
            + "This way it keeps working after you eject the disk image or empty Downloads."
        a.addButton(withTitle: "Show Applications Folder")
        a.addButton(withTitle: "Quit")
        if a.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications"))
        }
        return true
    }
}

// MARK: - Setup window

final class SetupWindow: NSWindowController {
    struct Status { var haptics: Bool?; var access: Bool; var plugin: Bool }

    var status: () -> Status = { Status(haptics: nil, access: false, plugin: false) }
    var refreshHaptics: (@escaping () -> Void) -> Void = { $0() }
    var onAllowAccess: () -> Void = {}
    private var timer: Timer?
    private var rows: [(icon: NSImageView, detail: NSTextField)] = []
    private let width: CGFloat = 520

    convenience init() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 420),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "Set Up \(productName)"
        w.isReleasedWhenClosed = false
        self.init(window: w)
        build()
    }

    private func label(_ s: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSTextField {
        let t = NSTextField(wrappingLabelWithString: s)
        t.font = .systemFont(ofSize: size, weight: weight)
        t.textColor = color
        t.preferredMaxLayoutWidth = width - 120
        return t
    }

    private func button(_ title: String, _ action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action)
        b.bezelStyle = .rounded
        return b
    }

    private func row(_ n: Int, _ title: String, _ buttons: [NSButton]) -> NSView {
        let icon = NSImageView()
        icon.symbolConfiguration = .init(pointSize: 22, weight: .regular)
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.widthAnchor.constraint(equalToConstant: 28).isActive = true
        let detail = label("", size: 12, color: .secondaryLabelColor)
        let text = NSStackView(views: [label("\(n). \(title)", size: 13, weight: .semibold), detail])
        text.orientation = .vertical; text.alignment = .leading; text.spacing = 3
        let btns = NSStackView(views: buttons)
        btns.spacing = 8
        let col = NSStackView(views: [text, btns])
        col.orientation = .vertical; col.alignment = .leading; col.spacing = 8
        let r = NSStackView(views: [icon, col])
        r.alignment = .top; r.spacing = 12
        rows.append((icon, detail))
        return r
    }

    private func build() {
        let head = label("\(productName) makes your Logitech MX Master 4 tick when things line up in Figma. "
            + "Three things are needed; each turns green when it's ready.", size: 13)
        head.preferredMaxLayoutWidth = width - 40
        let r1 = row(1, "Haptics in Logi Options+", [button("Open Logi Options+", #selector(openLogi)),
                                                       button("How?", #selector(helpHaptics))])
        let r2 = row(2, "Accessibility permission", [button("Allow…", #selector(allowAccess))])
        let r3 = row(3, "\(productName) plugin in Figma", [button("Show Plugin File", #selector(showPlugin)),
                                                             button("Open Figma", #selector(openFigma))])
        let auto = NSButton(checkboxWithTitle: "Check for updates automatically",
                            target: self, action: #selector(toggleAuto(_:)))
        auto.state = Updater.shared.automatic ? .on : .off
        let done = button("Done", #selector(close))
        done.keyEquivalent = "\r"
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let foot = NSStackView(views: [auto, spacer, done])
        foot.widthAnchor.constraint(equalToConstant: width - 40).isActive = true
        let main = NSStackView(views: [head, r1, r2, r3, foot])
        main.orientation = .vertical; main.alignment = .leading; main.spacing = 20
        main.edgeInsets = NSEdgeInsets(top: 22, left: 20, bottom: 18, right: 20)
        main.setCustomSpacing(26, after: r3)
        window?.contentView = main
        update()
    }

    func update() {
        let s = status()
        func set(_ i: Int, _ ok: Bool?, _ text: String) {
            let (name, color): (String, NSColor) = ok == nil ? ("circle.dotted", .tertiaryLabelColor)
                : ok! ? ("checkmark.circle.fill", .systemGreen) : ("exclamationmark.circle.fill", .systemOrange)
            rows[i].icon.image = NSImage(systemSymbolName: name, accessibilityDescription: ok == true ? "Ready" : "Not ready")
            rows[i].icon.contentTintColor = color
            rows[i].detail.stringValue = text
        }
        let logi = Install.logiOptionsURL != nil
        set(0, s.haptics, s.haptics == true ? "Connected. Your mouse is ready."
            : !logi ? "Install Logi Options+ (free, from Logitech), then add HapticWebPlugin from its Marketplace."
            : "In Logi Options+, click your MX Master 4 → Haptic Feedback → Install and uninstall plugins → "
              + "install “Haptic Web Plugin”. Keep Logi Options+ running.")
        set(1, s.access, s.access ? "Allowed. The helper can start \(productName) in each Figma file for you."
            : "Lets the helper click Figma's Plugins menu for you, nothing else. Click Allow…, "
              + "then turn on “\(appName)” in System Settings.")
        set(2, s.plugin, s.plugin ? "Running in Figma. You're all set: move something and feel it tick."
            : !Install.figmaInstalled ? "Install the Figma desktop app first (figma.com/downloads)."
            : "In Figma: Plugins → Development → Import plugin from manifest…, then drag the file "
              + "that “Show Plugin File” reveals into that window (or select it). You do this only once.")
        window?.contentView?.layoutSubtreeIfNeeded()
        if let v = window?.contentView { window?.setContentSize(v.fittingSize) }
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        update()
        window?.center()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        refreshHaptics { [weak self] in self?.update() }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self = self, self.window?.isVisible == true else { self?.timer?.invalidate(); return }
            self.refreshHaptics { self.update() }
        }
    }

    /// Test hook: draws the window into a PNG (no screen recording permission involved).
    func render(to path: String) {
        update()
        guard let v = window?.contentView else { return }
        window?.contentView?.wantsLayer = true
        window?.setFrameOrigin(NSPoint(x: -20000, y: -20000))   // drawn for real, but off-screen
        window?.orderFront(nil)
        window?.displayIfNeeded()
        v.layoutSubtreeIfNeeded()
        v.display()
        // Render the layer tree (labels and buttons are layer-hosted on current macOS).
        let scale: CGFloat = 2
        let size = v.bounds.size
        guard let layer = v.layer,
              let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        ctx.scaleBy(x: scale, y: scale)
        v.effectiveAppearance.performAsCurrentDrawingAppearance {
            ctx.setFillColor(NSColor.windowBackgroundColor.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
        }
        layer.render(in: ctx)
        guard let cg = ctx.makeImage() else { return }
        try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    @objc func openLogi() {
        if let u = Install.logiOptionsURL { NSWorkspace.shared.open(u) }
        else { NSWorkspace.shared.open(URL(string: "https://www.logitech.com/software/logi-options-plus.html")!) }
    }
    @objc func helpHaptics() {
        NSWorkspace.shared.open(URL(string: repoURL.absoluteString + "#1-turn-on-haptics-for-apps-hapticwebplugin")!)
    }
    @objc func allowAccess() { onAllowAccess() }
    @objc func showPlugin() {
        Install.syncPlugin()
        NSWorkspace.shared.activateFileViewerSelecting([Install.manifestURL])
    }
    @objc func openFigma() {
        if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: figmaBundleID) {
            NSWorkspace.shared.openApplication(at: u, configuration: .init())
        } else {
            NSWorkspace.shared.open(URL(string: "https://www.figma.com/downloads/")!)
        }
    }
    @objc func toggleAuto(_ b: NSButton) { Updater.shared.automatic = b.state == .on }
}
