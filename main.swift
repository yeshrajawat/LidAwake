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
        if toggleSwitch.state == .on {
            apply(on: true, seconds: nil)
        } else {
            apply(on: false, seconds: nil)
        }
    }

    @objc private func pickDuration(_ sender: NSMenuItem) {
        apply(on: true, seconds: sender.tag)
    }

    /// Runs one privileged shell command (one password prompt). With a timer, the auto-off is
    /// handed to launchd as a system job, so it still runs after this command returns, if the
    /// app quits, or while the user is away.
    private func apply(on: Bool, seconds: Int?) {
        let label = "local.lidawake.timer"
        let plistPath = "/var/run/\(label).plist"
        // Cancel any running auto-off job first (the pid file is from versions 1.0-1.2).
        var cmd = "/bin/launchctl bootout system/\(label) 2>/dev/null; rm -f \(plistPath); "
        cmd += "if [ -f /var/run/lidawake-timer.pid ]; then kill $(cat /var/run/lidawake-timer.pid) 2>/dev/null; rm -f /var/run/lidawake-timer.pid; fi; "
        if on {
            cmd += "/usr/bin/pmset -a disablesleep 1"
            if let s = seconds, let tmp = writeTimerPlist(label: label, seconds: s, plistPath: plistPath) {
                cmd += "; cp '\(tmp)' \(plistPath); chown root:wheel \(plistPath); chmod 644 \(plistPath)"
                cmd += "; /bin/launchctl bootstrap system \(plistPath)"
            }
        } else {
            cmd += "/usr/bin/pmset -a disablesleep 0"
        }
        let script = "do shell script \"\(cmd)\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: script)?.executeAndReturnError(&error)

        if error == nil {
            timerEnd = (on && seconds != nil) ? Date().addingTimeInterval(TimeInterval(seconds!)) : nil
        }
        lastPmsetCheck = .distantPast   // force a fresh read
        refresh()
    }

    /// Writes the launchd job for the auto-off to a temp file and returns its path.
    private func writeTimerPlist(label: String, seconds: Int, plistPath: String) -> String? {
        let job: [String: Any] = [
            "Label": label,
            "ProgramArguments": ["/bin/sh", "-c",
                "sleep \(seconds); /usr/bin/pmset -a disablesleep 0; rm -f \(plistPath); /bin/launchctl bootout system/\(label)"],
            "RunAtLoad": true,
            "KeepAlive": false,
        ]
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(label).plist")
        guard let data = try? PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0),
              (try? data.write(to: url)) != nil else { return nil }
        return url.path
    }

    func menuWillOpen(_ menu: NSMenu) {
        lastPmsetCheck = .distantPast
        refresh()
        refreshLoginItem()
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
