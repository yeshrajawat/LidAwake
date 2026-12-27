import AppKit
import ServiceManagement

/// Menu bar app that keeps the Mac awake with the lid closed (pmset disablesleep),
/// with an on/off switch and an optional auto-off timer.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let toggleSwitch = NSSwitch()
    private let statusLabel = NSTextField(labelWithString: "")
    private var durationItems: [NSMenuItem] = []
    private var tick: Timer?
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")

    private let endKey = "timerEndDate"

    private let durations: [(String, Int)] = [
        ("15 minutes", 15 * 60), ("30 minutes", 30 * 60), ("1 hour", 3600),
        ("2 hours", 2 * 3600), ("4 hours", 4 * 3600), ("8 hours", 8 * 3600),
    ]

    private var timerEnd: Date? {
        get { UserDefaults.standard.object(forKey: endKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: endKey) }
    }

    // MARK: - Setup

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self

        // Row with a real on/off switch.
        let switchItem = NSMenuItem()
        switchItem.view = makeSwitchRow()
        menu.addItem(switchItem)

        let statusRow = NSMenuItem()
        statusRow.view = makeStatusRow()
        menu.addItem(statusRow)

        menu.addItem(.separator())
        let header = NSMenuItem(title: "Keep awake for…", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        for (title, seconds) in durations {
            let item = NSMenuItem(title: title, action: #selector(pickDuration(_:)), keyEquivalent: "")
            item.target = self
            item.tag = seconds
            item.indentationLevel = 1
            durationItems.append(item)
            menu.addItem(item)
        }

        menu.addItem(.separator())
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(item("About LidAwake", symbol: "info.circle", action: #selector(showAbout)))
        menu.addItem(item("Report an Issue…", symbol: "exclamationmark.bubble", action: #selector(reportIssue)))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit LidAwake", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        // Refresh the countdown every second, also while the menu is open.
        tick = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(tick!, forMode: .common)
        refresh()
        refreshLoginItem()
    }

    private func makeSwitchRow() -> NSView {
        let label = NSTextField(labelWithString: "Keep Awake with Lid Closed")
        label.font = .menuFont(ofSize: 0)
        toggleSwitch.target = self
        toggleSwitch.action = #selector(switchFlipped)
        toggleSwitch.controlSize = .small
        let row = NSStackView(views: [label, NSView(), toggleSwitch])
        row.orientation = .horizontal
        row.edgeInsets = NSEdgeInsets(top: 4, left: 14, bottom: 4, right: 14)
        row.frame = NSRect(x: 0, y: 0, width: 280, height: 30)
        return row
    }

    private func makeStatusRow() -> NSView {
        statusLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        statusLabel.textColor = .secondaryLabelColor
        let row = NSStackView(views: [statusLabel])
        row.edgeInsets = NSEdgeInsets(top: 0, left: 14, bottom: 4, right: 14)
        row.frame = NSRect(x: 0, y: 0, width: 280, height: 20)
        return row
    }

    // MARK: - State

    private func isSleepDisabled() -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["-g"]
        let pipe = Pipe()
        p.standardOutput = pipe
        try? p.run()
        p.waitUntilExit()
        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        for line in out.split(separator: "\n") where line.contains("SleepDisabled") {
            return line.trimmingCharacters(in: .whitespaces).hasSuffix("1")
        }
        return false
    }

    private var lastPmsetCheck = Date.distantPast
    private var cachedOn = false

    private func refresh() {
        // pmset is cheap but not free: re-check every 5 s, or right after a change.
        if Date().timeIntervalSince(lastPmsetCheck) > 5 {
            cachedOn = isSleepDisabled()
            lastPmsetCheck = Date()
        }
        let on = cachedOn
        if !on { timerEnd = nil }

        toggleSwitch.state = on ? .on : .off
        let remaining = timerEnd.map { max(0, Int($0.timeIntervalSinceNow)) }

        if !on {
            statusLabel.stringValue = "Off — Mac sleeps normally"
        } else if let r = remaining, r > 0 {
            statusLabel.stringValue = "On — turns off in \(format(r))"
        } else if remaining != nil {
            statusLabel.stringValue = "On — timer ended, switch off to sleep"
        } else {
            statusLabel.stringValue = "On — until you turn it off"
        }

        let img = NSImage(systemSymbolName: on ? "cup.and.saucer.fill" : "cup.and.saucer",
                          accessibilityDescription: "LidAwake")
        img?.isTemplate = true
        statusItem.button?.image = img
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.title = (on && (remaining ?? 0) > 0) ? " " + format(remaining!) : ""
    }

    private func format(_ s: Int) -> String {
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    // MARK: - Actions

    @objc private func switchFlipped() {
        let turnOn = toggleSwitch.state == .on
        runAfterMenuCloses { self.apply(on: turnOn, seconds: nil) }
    }

    @objc private func pickDuration(_ sender: NSMenuItem) {
        let seconds = sender.tag
        runAfterMenuCloses { self.apply(on: true, seconds: seconds) }
    }

    /// An open menu holds the keyboard, so a password dialog shown from inside it can't be
    /// typed into. Close the menu, bring the app forward, then do the work.
    private func runAfterMenuCloses(_ work: @escaping () -> Void) {
        statusItem.menu?.cancelTracking()
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            work()
        }
    }

    // MARK: - Changing the setting

    private let sudoersPath = "/etc/sudoers.d/lidawake"
    private let declinedKey = "declinedPasswordFreeSetup"
    private let agentLabel = "local.lidawake.timer"
    private let legacySystemLabel = "local.lidawake.timer"   // 1.3 ran the timer as a root job

    /// True when the sudoers rule lets us run pmset without a password.
    private func hasPasswordFreeAccess() -> Bool {
        return run("/usr/bin/sudo", ["-n", "-l", "/usr/bin/pmset", "-a", "disablesleep", "0"], quiet: true) == 0
    }

    private func apply(on: Bool, seconds: Int?) {
        if !hasPasswordFreeAccess() && !UserDefaults.standard.bool(forKey: declinedKey) {
            offerPasswordFreeSetup()
        }

        cancelTimerAgent()
        var ok: Bool
        if hasPasswordFreeAccess() {
            ok = run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", on ? "1" : "0"]) == 0
            if ok, on, let s = seconds { ok = startTimerAgent(seconds: s) }
        } else {
            ok = applyWithPasswordPrompt(on: on, seconds: seconds)
        }

        if ok {
            timerEnd = (on && seconds != nil) ? Date().addingTimeInterval(TimeInterval(seconds!)) : nil
        }
        lastPmsetCheck = .distantPast   // force a fresh read
        refresh()
    }

    /// One-time setup: installs a sudoers rule that allows only `pmset -a disablesleep 0/1`.
    private func offerPasswordFreeSetup() {
        let alert = NSAlert()
        alert.messageText = "Switch LidAwake on and off without a password?"
        alert.informativeText = """
            Changing this setting needs administrator rights. LidAwake can ask for your password             once, and then allow your account to run only these two commands without a password:

              pmset -a disablesleep 1
              pmset -a disablesleep 0

            Nothing else is allowed. You can undo it later: see the README.
            """
        alert.addButton(withTitle: "Set Up (asks for password once)")
        alert.addButton(withTitle: "Ask Every Time")
        guard alert.runModal() == .alertFirstButtonReturn else {
            UserDefaults.standard.set(true, forKey: declinedKey)
            return
        }
        let comment = "# Installed by LidAwake: lets admin users switch lid-closed sleep without a password."
        let rule = "%admin ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"
        let tmp = "/private/tmp/lidawake.sudoers.$$"
        let cmd = "printf '%s\\n' '\(comment)' '\(rule)' > \(tmp) && /usr/sbin/visudo -cf \(tmp) >/dev/null"
            + " && chown root:wheel \(tmp) && chmod 440 \(tmp) && mv \(tmp) \(sudoersPath)"
            + " || { rm -f \(tmp); exit 1; }"
            // Clean up the root timer job left by version 1.3.
            + "; /bin/launchctl bootout system/\(legacySystemLabel) 2>/dev/null; rm -f /var/run/\(legacySystemLabel).plist; true"
        _ = runWithAdminPrompt(cmd)
    }

    /// Fallback when the user chose "Ask Every Time": one password prompt per change.
    private func applyWithPasswordPrompt(on: Bool, seconds: Int?) -> Bool {
        let path = "/var/run/\(legacySystemLabel).plist"
        var cmd = "/bin/launchctl bootout system/\(legacySystemLabel) 2>/dev/null; rm -f \(path); "
        cmd += "/usr/bin/pmset -a disablesleep \(on ? 1 : 0)"
        if on, let s = seconds {
            // Without the sudoers rule the auto-off needs root: hand it to launchd as a system job.
            guard let tmp = writeJobPlist(label: legacySystemLabel, script:
                "sleep \(s); /usr/bin/pmset -a disablesleep 0; rm -f \(path); /bin/launchctl bootout system/\(legacySystemLabel)")
            else { return false }
            cmd += "; cp '\(tmp.path)' \(path); chown root:wheel \(path); chmod 644 \(path); /bin/launchctl bootstrap system \(path)"
        }
        return runWithAdminPrompt(cmd)
    }

    // MARK: - Timer (user launchd agent, needs the sudoers rule)

    private var uidDomain: String { "gui/\(getuid())" }

    private var agentPlistURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LidAwake", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("\(agentLabel).plist")
    }

    /// Runs in the user's own launchd domain, so it survives the app quitting and needs no password.
    private func startTimerAgent(seconds: Int) -> Bool {
        let url = agentPlistURL
        guard writeJobPlist(label: agentLabel, script:
            "sleep \(seconds); /usr/bin/sudo -n /usr/bin/pmset -a disablesleep 0; /bin/launchctl bootout \(uidDomain)/\(agentLabel)",
            to: url) != nil else { return false }
        return run("/bin/launchctl", ["bootstrap", uidDomain, url.path]) == 0
    }

    private func cancelTimerAgent() {
        run("/bin/launchctl", ["bootout", "\(uidDomain)/\(agentLabel)"], quiet: true)
    }

    /// Writes a run-once launchd job and returns its URL.
    @discardableResult
    private func writeJobPlist(label: String, script: String, to url: URL? = nil) -> URL? {
        let job: [String: Any] = [
            "Label": label,
            "ProgramArguments": ["/bin/sh", "-c", script],
            "RunAtLoad": true,
            "KeepAlive": false,
        ]
        let dest = url ?? FileManager.default.temporaryDirectory.appendingPathComponent("\(label).plist")
        guard let data = try? PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0),
              (try? data.write(to: dest)) != nil else { return nil }
        return dest
    }

    // MARK: - Process helpers

    @discardableResult
    private func run(_ path: String, _ args: [String], quiet: Bool = false) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }

    private func runWithAdminPrompt(_ cmd: String) -> Bool {
        let escaped = cmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        var error: NSDictionary?
        NSAppleScript(source: "do shell script \"\(escaped)\" with administrator privileges")?.executeAndReturnError(&error)
        return error == nil
    }

    func menuWillOpen(_ menu: NSMenu) {
        lastPmsetCheck = .distantPast
        refresh()
        refreshLoginItem()
    }

    // MARK: - About and issue reporting

    private let repoURL = URL(string: "https://github.com/yeshrajawat/LidAwake")!
    private let authorURL = URL(string: "https://github.com/yeshrajawat")!

    private func item(_ title: String, symbol: String, action: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return i
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    @objc private func showAbout() {
        let credits = NSMutableAttributedString()
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: center,
        ]
        func add(_ text: String, link: URL? = nil) {
            var attrs = base
            if let link { attrs[.link] = link }
            credits.append(NSAttributedString(string: text, attributes: attrs))
        }
        add("Keep your Mac awake with the lid closed.\n\n")
        add("Made by ")
        add("@yeshrajawat", link: authorURL)
        add(" on GitHub\n")
        add("Source code, updates and help: ")
        add("github.com/yeshrajawat/LidAwake", link: repoURL)
        add("\n\n⭐ If LidAwake helps you, please star the project!")

        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "LidAwake",
            .applicationVersion: appVersion,
            .version: "",
            .credits: credits,
        ])
    }

    /// Opens a new GitHub issue with the app and macOS version filled in (no personal data).
    @objc private func reportIssue() {
        var arch = "unknown"
        #if arch(arm64)
        arch = "Apple Silicon"
        #elseif arch(x86_64)
        arch = "Intel"
        #endif
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let body = """
            **What happened?**


            **What did you expect?**


            **Steps to reproduce**
            1.

            ---
            LidAwake \(appVersion) · macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion) · \(arch)
            """
        var c = URLComponents(url: repoURL.appendingPathComponent("issues/new"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "body", value: body)]
        NSWorkspace.shared.open(c.url ?? repoURL.appendingPathComponent("issues"))
    }

    // MARK: - Launch at login

    private func refreshLoginItem() {
        switch SMAppService.mainApp.status {
        case .enabled:
            loginItem.state = .on
            loginItem.title = "Launch at Login"
        case .requiresApproval:
            loginItem.state = .mixed
            loginItem.title = "Launch at Login (allow in System Settings)"
        default:
            loginItem.state = .off
            loginItem.title = "Launch at Login"
        }
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled || service.status == .requiresApproval {
                try service.unregister()
            } else {
                try service.register()
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = error.localizedDescription
                + "\n\nTip: move LidAwake.app to the Applications folder and try again."
            alert.runModal()
        }
        refreshLoginItem()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // menu bar only, no Dock icon
app.run()
