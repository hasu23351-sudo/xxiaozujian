import AppKit
import SwiftUI
import WidgetKit
import ServiceManagement

@MainActor
final class Monitor: ObservableObject {
    @Published var readings: [String: Reading] = [:]
    @Published var failed = Set<String>()
    @Published var refreshing = false
    private var restoredSnapshot = false

    func refresh() {
        guard !refreshing else { return }
        if !restoredSnapshot {
            if let snapshot = WidgetStore.readForHost() {
                readings = snapshot.readings
                failed = snapshot.failed
            }
            restoredSnapshot = true
        }
        refreshing = true
        let script = Bundle.main.url(forResource: "quota", withExtension: "py")!
        Task {
            let results = await Task.detached {
                let task = Process()
                let output = Pipe()
                task.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
                task.arguments = [script.path]
                task.standardOutput = output
                task.standardError = FileHandle.nullDevice
                do {
                    try task.run()
                    let data = output.fileHandleForReading.readDataToEndOfFile()
                    task.waitUntilExit()
                    return try JSONDecoder().decode([String: Reading?].self, from: data)
                } catch {
                    return [:]
                }
            }.value
            for key in ["codex", "agy"] {
                if let reading = results[key] ?? nil {
                    readings[key] = reading
                    failed.remove(key)
                } else {
                    failed.insert(key)
                }
            }
            do {
                try WidgetStore.write(WidgetSnapshot(readings: readings, failed: failed))
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetStore.kind)
            } catch {
                NSLog("Widget snapshot could not be published: %@", error.localizedDescription)
            }
            NSLog("Quota refresh finished. Codex rows: %ld, Antigravity rows: %ld",
                  (results["codex"] ?? nil)?.rows.count ?? 0,
                  (results["agy"] ?? nil)?.rows.count ?? 0)
            refreshing = false
        }
    }
}

@MainActor
final class ApplicationDelegate: NSObject, NSApplicationDelegate {
    private let monitor = Monitor()
    private var timer: Timer?
    private var statusItem: NSStatusItem?
    private var intervalMinutes: Int {
        get { UserDefaults.standard.object(forKey: "refreshMinutes") as? Int ?? 120 }
        set { UserDefaults.standard.set(newValue, forKey: "refreshMinutes") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installStatusMenu()
        monitor.refresh()
        startTimer()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.contains(where: { $0.scheme == "agent-quota-native" && $0.host == "refresh" }) {
            monitor.refresh()
        }
    }

    private func installStatusMenu() {
        let item = statusItem ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        item.button?.image = NSImage(systemSymbolName: "gauge.with.dots.needle.50percent",
                                    accessibilityDescription: "Agent 额度")
        let menu = NSMenu()
        let refresh = menu.addItem(withTitle: "立即刷新 Agent 额度", action: #selector(refreshNow), keyEquivalent: "")
        refresh.target = self
        let interval = menu.addItem(withTitle: "自动刷新频率", action: nil, keyEquivalent: "")
        let choices = NSMenu()
        for minutes in [1, 2, 5, 10, 30, 60, 120] {
            let choice = choices.addItem(withTitle: minutes == 120 ? "每 2 小时" : "每 \(minutes) 分钟",
                                          action: #selector(changeInterval(_:)), keyEquivalent: "")
            choice.tag = minutes
            choice.target = self
            choice.state = minutes == intervalMinutes ? .on : .off
        }
        interval.submenu = choices
        menu.addItem(.separator())
        let login = menu.addItem(withTitle: "登录时启动", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(withTitle: "退出 Agent 额度", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        item.menu = menu
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "无法设置登录启动"
            alert.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
        installStatusMenu()
    }

    @objc private func refreshNow() { monitor.refresh() }

    @objc private func changeInterval(_ item: NSMenuItem) {
        intervalMinutes = item.tag
        installStatusMenu()
        startTimer()
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Double(intervalMinutes * 60), repeats: true) { [weak self] _ in
            Task { @MainActor in self?.monitor.refresh() }
        }
    }
}

@main
struct AgentQuotaApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = ApplicationDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
