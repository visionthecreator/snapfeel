// In-app updates from GitHub Releases, without Terminal or a browser download.
//
// Safety, in order:
//  1. The release must be newer than this app.
//  2. The zip's SHA-256 must match the release's SHA256SUMS file.
//  3. The new app must pass a strict code-signature check AND satisfy this app's own
//     designated requirement (same bundle id, same signing certificate). A release signed
//     by anyone else is refused, even if it comes from the right URL.
// Only then is the app replaced in place and relaunched. Because the signature is the same,
// macOS keeps the Accessibility permission.
//
// Network: only api.github.com / github.com, only when checking (daily if automatic checks
// are on, or when the user picks "Check for Updates…"). Nothing about the user is sent.

import AppKit
import CryptoKit
import Security

final class Updater {
    static let shared = Updater()
    static let zipName = "Snapfeel-Helper.zip"

    /// Local development builds (scripts/dev-install.sh) never update themselves from GitHub.
    static var enabled: Bool { Bundle.main.object(forInfoDictionaryKey: "SFUpdates") as? Bool ?? true }

    var automatic: Bool {
        get { Self.enabled && (UserDefaults.standard.object(forKey: "autoUpdateCheck") as? Bool ?? true) }
        set { UserDefaults.standard.set(newValue, forKey: "autoUpdateCheck"); schedule() }
    }
    private var timer: Timer?
    private var busy = false

    /// GitHub's "latest release" API. Overridable for testing: defaults write <id> updateFeedURL <url>
    var feedURL: URL {
        if let s = UserDefaults.standard.string(forKey: "updateFeedURL"), let u = URL(string: s) { return u }
        let slug = repoURL.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: "https://api.github.com/repos/\(slug)/releases/latest")!
    }

    func schedule() {
        timer?.invalidate(); timer = nil
        guard automatic else { return }
        let last = UserDefaults.standard.double(forKey: "lastUpdateCheck")
        let soon = UserDefaults.standard.bool(forKey: "installUpdatesSilently") ? 5.0 : 60.0
        let due = max(soon, 86_400 - (Date().timeIntervalSince1970 - last))
        timer = Timer.scheduledTimer(withTimeInterval: due, repeats: false) { [weak self] _ in
            self?.check(interactive: false)
            self?.schedule()
        }
    }

    // MARK: Check

    struct Release { let version: String; let notes: String; let zip: URL; let sums: URL; let page: URL }

    func check(interactive: Bool) {
        guard Self.enabled else {
            if interactive { alert("Local development build", "This copy is updated by scripts/dev-install.sh, not from GitHub.") }
            return
        }
        guard !busy else { return }
        busy = true
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastUpdateCheck")
        var req = URLRequest(url: feedURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("\(productName)Helper/\(appVersion)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, resp, err in
            let rel = data.flatMap { Self.parse($0) }
            DispatchQueue.main.async {
                self.busy = false
                guard let rel = rel else {
                    log("update check failed: \(err?.localizedDescription ?? "HTTP \((resp as? HTTPURLResponse)?.statusCode ?? 0)")")
                    if interactive { self.alert("Couldn't check for updates", "Check your internet connection and try again.") }
                    return
                }
                log("update check: latest \(rel.version), running \(appVersion)")
                if Self.isNewer(rel.version, than: appVersion) {
                    // Test hook (undocumented for users): install without the dialog.
                    if UserDefaults.standard.bool(forKey: "installUpdatesSilently") { self.install(rel) } else { self.offer(rel) }
                }
                else if interactive { self.alert("\(productName) is up to date", "You have the latest version (\(appVersion)).") }
            }
        }.resume()
    }

    static func parse(_ data: Data) -> Release? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = o["tag_name"] as? String,
              let assets = o["assets"] as? [[String: Any]] else { return nil }
        func asset(_ name: String) -> URL? {
            (assets.first { $0["name"] as? String == name }?["browser_download_url"] as? String).flatMap(URL.init(string:))
        }
        guard let zip = asset(zipName), let sums = asset("SHA256SUMS") else { return nil }
        let page = (o["html_url"] as? String).flatMap(URL.init(string:)) ?? releasesURL
        let v = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return Release(version: v, notes: (o["body"] as? String) ?? "", zip: zip, sums: sums, page: page)
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    private func offer(_ rel: Release) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "\(productName) \(rel.version) is available"
        let notes = rel.notes.count > 600 ? String(rel.notes.prefix(600)) + "…" : rel.notes
        a.informativeText = "You have \(appVersion). " + (notes.isEmpty ? "" : "\n\n" + notes)
        a.addButton(withTitle: "Install and Relaunch")
        a.addButton(withTitle: "Later")
        a.addButton(withTitle: "Release Notes")
        switch a.runModal() {
        case .alertFirstButtonReturn: install(rel)
        case .alertThirdButtonReturn: NSWorkspace.shared.open(rel.page)
        default: break
        }
    }

    // MARK: Install

    private func install(_ rel: Release) {
        busy = true
        Task.detached {
            do {
                let app = try await Self.downloadAndVerify(rel)
                await MainActor.run { self.replaceAndRelaunch(with: app) }
            } catch {
                log("update failed: \(error)")
                await MainActor.run {
                    self.busy = false
                    if UserDefaults.standard.bool(forKey: "installUpdatesSilently") { return }
                    self.alert("The update couldn't be installed", "\(error)\n\nNothing was changed. You can download it from the releases page.")
                }
            }
        }
    }

    struct Failure: Error, CustomStringConvertible { let description: String }

    static func download(_ url: URL) async throws -> Data {
        let (data, resp) = try await URLSession.shared.data(from: url)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw Failure(description: "Download failed (\(url.lastPathComponent)).") }
        return data
    }

    /// Returns the verified new app, unpacked next to the installed one (same volume).
    static func downloadAndVerify(_ rel: Release) async throws -> URL {
        let zip = try await download(rel.zip)
        let sums = String(decoding: try await download(rel.sums), as: UTF8.self)
        let want = sums.split(separator: "\n").map { $0.split(separator: " ", omittingEmptySubsequences: true) }
            .first { $0.count == 2 && $0[1] == Substring(zipName) }?[0]
        let have = SHA256.hash(data: zip).map { String(format: "%02x", $0) }.joined()
        guard let w = want, w.lowercased() == have else { throw Failure(description: "The download is damaged (checksum mismatch).") }

        let fm = FileManager.default
        let work = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                              appropriateFor: Bundle.main.bundleURL, create: true)
        let zipURL = work.appendingPathComponent(zipName)
        try zip.write(to: zipURL)
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unzip.arguments = ["-x", "-k", zipURL.path, work.appendingPathComponent("new").path]
        try unzip.run(); unzip.waitUntilExit()
        let app = work.appendingPathComponent("new/\(appName).app")
        guard fm.fileExists(atPath: app.path) else { throw Failure(description: "The download doesn't contain \(appName).") }
        try verifySignature(app)
        let v = Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        guard isNewer(v, than: appVersion) else { throw Failure(description: "The downloaded version (\(v)) isn't newer.") }
        return app
    }

    /// The new app must be validly signed and meet this running app's designated requirement.
    static func verifySignature(_ app: URL) throws {
        var me: SecCode?, myReq: SecRequirement?, other: SecStaticCode?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me = me else { throw Failure(description: "Can't read this app's signature.") }
        var myStatic: SecStaticCode?
        guard SecCodeCopyStaticCode(me, [], &myStatic) == errSecSuccess, let ms = myStatic,
              SecCodeCopyDesignatedRequirement(ms, [], &myReq) == errSecSuccess, let req = myReq
        else { throw Failure(description: "Can't read this app's signing requirement.") }
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &other) == errSecSuccess, let o = other else {
            throw Failure(description: "Can't read the new app's signature.")
        }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        let r = SecStaticCodeCheckValidity(o, flags, req)
        guard r == errSecSuccess else { throw Failure(description: "The new app isn't signed by \(productName) (error \(r)).") }
    }

    @MainActor private func replaceAndRelaunch(with app: URL) {
        let current = Bundle.main.bundleURL
        do {
            _ = try FileManager.default.replaceItemAt(current, withItemAt: app)
        } catch {
            busy = false
            log("update: replace failed: \(error)")
            alert("The update couldn't be installed", "macOS didn't allow replacing \(current.path).\n\n"
                + "Download the new version from the releases page and drag it into Applications.")
            NSWorkspace.shared.open(releasesURL)
            return
        }
        log("updated; relaunching")
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.createsNewApplicationInstance = true
        cfg.arguments = ["--after-update", String(ProcessInfo.processInfo.processIdentifier)]
        NSWorkspace.shared.openApplication(at: current, configuration: cfg) { _, err in
            if let err = err { log("relaunch failed: \(err)") }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    private func alert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }
}
