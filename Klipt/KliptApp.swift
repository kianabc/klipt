import SwiftUI
import AppKit
import os.log

private let logger = Logger(subsystem: "app.klipt.Klipt", category: "App")

@main
struct KliptApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var kliptPanel: KliptPanel?
    private var onboardingWindow: OnboardingWindow?
    private var store = ClipboardStore()
    private var settings = KliptSettings.shared
    private var clipboardMonitor: ClipboardMonitor!
    private var screenshotService: ScreenshotService!
    private var dragMonitor: DragMonitor!
    private var statusItem: NSStatusItem?
    private var updateTimer: Timer?
    private var updateMenuItem: NSMenuItem?
    private var flashTimer: Timer?
    private var expirationTimer: Timer?
    private var activityToken: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Disable App Nap and Automatic Termination
        activityToken = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .idleSystemSleepDisabled],
            reason: "Klipt needs to respond to global hotkeys and monitor clipboard"
        )
        ProcessInfo.processInfo.disableAutomaticTermination("Klipt must remain running for hotkeys and clipboard monitoring")
        // Verification is a refusal path, so it has to be exercised
        // deliberately — nothing about a normal launch would reveal a check
        // that silently stopped refusing.
        if CommandLine.arguments.contains("--menu-shot") {
            MenuShot.start()
            return
        }

        if CommandLine.arguments.contains("--cache-status") {
            CloudKitCacheStatus.report()
            exit(0)
        }

        if CommandLine.arguments.contains("--login-status") {
            LoginItemStatus.print()
            exit(0)
        }

        if CommandLine.arguments.contains("--pin-selftest") {
            PinSelfTest.start()
            return
        }

        if CommandLine.arguments.contains("--sync-test") {
            SyncTest.start()
            return
        }

        if CommandLine.arguments.contains("--arrival-test") {
            ArrivalTest.start()
            return
        }

        if CommandLine.arguments.contains("--updater-selftest") {
            UpdaterSelfTest.start()
            return
        }

        ProcessInfo.processInfo.disableSuddenTermination()
        logger.info("Klipt launched, automatic termination disabled")

        clipboardMonitor = ClipboardMonitor(store: store)
        screenshotService = ScreenshotService(store: store)

        setupStatusBar()
        setupPanel()
        setupHotkeys()
        setupDragMonitor()
        clipboardMonitor.start()
        screenshotService.start()
        // Silent unless something is actually available, and at most once
        // a day — a launch should never wait on the network.
        UpdateCoordinator.shared.checkIfDue()
        // Ask again every hour. The 24-hour rule inside still decides whether
        // anything happens, so this is one request a day — the tick only reads
        // the clock. A menu bar app runs for weeks, so asking once at launch
        // meant checking on day one and never again.
        //
        // Hourly rather than daily on purpose: a 24-hour timer fires a moment
        // before the previous check is 24 hours old, finds it not due, and
        // waits another full day — silently becoming every two days. Hourly
        // also catches up within the hour after the lid is opened.
        updateTimer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { _ in
            MainActor.assumeIsolated { UpdateCoordinator.shared.checkIfDue() }
        }
        // No-op unless the user has turned sync on.
        SyncEngine.shared.start(store: store)
        LoginItem.applyDefaultOnFirstLaunch()

        expirationTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            self?.store.purgeExpired()
        }

        NotificationCenter.default.addObserver(self, selector: #selector(hideKlipt), name: .hideKlipt, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onItemAdded), name: .itemAdded, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(clearUnpinned), name: .clearUnpinned, object: nil)

        cleanupTempFiles()
        showOnboardingIfNeeded()
        checkAccessibilityPermission()
    }

    private func checkAccessibilityPermission() {
        // Check after a short delay so the app finishes launching first
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            guard !AXIsProcessTrusted() else { return }
            let alert = NSAlert()
            alert.messageText = "Accessibility Permission Required"
            alert.informativeText = "Klipt needs Accessibility access to paste items with your keyboard shortcut.\n\nGo to System Settings \u{2192} Privacy & Security \u{2192} Accessibility and enable Klipt."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Open Settings")
            alert.addButton(withTitle: "Later")
            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
        }
    }

    private func cleanupTempFiles() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("KliptDrag")
        try? FileManager.default.removeItem(at: tempDir)
    }

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem?.button {
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
            let image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "Klipt")?.withSymbolConfiguration(config)
            button.image = image
        }

        // setupStatusBar runs from applicationDidFinishLaunching, which is
        // already on the main actor.
        if let statusItem {
            MainActor.assumeIsolated { ArrivalIndicator.shared.attach(to: statusItem) }
        }

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Show Klipt", action: #selector(showKlipt), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ","))
        let update = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        menu.addItem(update)
        updateMenuItem = update
        MainActor.assumeIsolated {
            UpdateCoordinator.shared.onStateChange = { [weak self] in
                MainActor.assumeIsolated { self?.refreshUpdateMenuItem() }
            }
        }
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit Klipt", action: #selector(quitApp), keyEquivalent: "q"))
        menu.delegate = self
        statusItem?.menu = menu
    }

    @objc func openSettings() {
        kliptPanel?.showSettings()
    }

    /// Clicking the menu bar icon counts as seeing it.
    ///
    /// The tint says "something arrived"; looking at the icon and clicking it
    /// is the user acknowledging that. Making them open the tray to clear it
    /// would leave the icon shouting at someone who has already heard.
    func menuWillOpen(_ menu: NSMenu) {
        ArrivalIndicator.shared.trayOpened()
    }

    /// Says "Check for Updates…" until one is found, then offers it by name
    /// with a New badge.
    ///
    /// This is where a background discovery surfaces now. It used to arrive as
    /// a modal alert out of nowhere, which is intrusive for something nobody
    /// asked about at that moment — the menu waits to be looked at instead.
    @MainActor
    private func refreshUpdateMenuItem() {
        guard let item = updateMenuItem else { return }
        UpdateMenuItem.configure(item, target: self,
                                 check: #selector(checkForUpdates),
                                 install: #selector(installUpdate))
    }

    @objc func installUpdate() {
        MainActor.assumeIsolated { UpdateCoordinator.shared.installAvailable() }
    }

    @objc func checkForUpdates() {
        // Menu actions are delivered on the main thread, so this is an
        // assertion of something already true rather than a hop.
        MainActor.assumeIsolated { UpdateCoordinator.shared.checkNow() }
    }

    @objc func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    private func setupPanel() {
        kliptPanel = KliptPanel(
            store: store,
            clipboardMonitor: clipboardMonitor,
            settings: settings,
            onShortcutsChanged: {
                HotkeyManager.shared.reregister()
            }
        )
    }

    private func setupDragMonitor() {
        guard let panel = kliptPanel else { return }
        dragMonitor = DragMonitor(panel: panel)
        dragMonitor.startMonitoring()
    }

    private func setupHotkeys() {
        HotkeyManager.shared.register(
            onToggle: { [weak self] in
                DispatchQueue.main.async {
                    self?.toggleKlipt()
                }
            }
        )
    }

    @objc func showKlipt() {
        flashTimer?.invalidate()
        flashTimer = nil
        guard let panel = kliptPanel else { return }
        kliptLog("showKlipt: isVisible=\(panel.isVisible)")
        panel.showCentered()
    }

    @objc func toggleKlipt() {
        flashTimer?.invalidate()
        flashTimer = nil
        guard let panel = kliptPanel else { return }
        kliptLog("toggleKlipt: isVisible=\(panel.isVisible)")
        if panel.isVisible {
            panel.dismiss()
        } else {
            panel.showCentered()
        }
    }

    func kliptLog(_ message: String) {
        AppDelegate.log(message)
    }

    static func log(_ message: String) {
        let logDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Klipt", isDirectory: true)
        try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        let logFile = logDir.appendingPathComponent("klipt.log")
        let entry = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
        if let data = entry.data(using: .utf8) {
            if let handle = try? FileHandle(forWritingTo: logFile) {
                handle.seekToEndOfFile()
                handle.write(data)
                handle.closeFile()
            } else {
                try? data.write(to: logFile)
            }
        }
    }

    @objc func hideKlipt() {
        kliptPanel?.dismiss()
    }

    @objc func clearUnpinned() {
        store.clearUnpinned()
    }

    @objc func onItemAdded() {
        flashTimer?.invalidate()

        guard let panel = kliptPanel else { return }

        if panel.isVisible {
            // Panel already showing — just switch to latest item
            panel.resetToLatest()
        } else {
            // Flash the panel briefly to show the new item
            panel.showCentered()
            flashTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { [weak self] _ in
                self?.hideKlipt()
            }
        }
    }

    private func showOnboardingIfNeeded() {
        let key = "hasCompletedOnboarding"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let window = OnboardingWindow {
            UserDefaults.standard.set(true, forKey: key)
        }
        window.showCentered()
        self.onboardingWindow = window
    }

    func applicationWillTerminate(_ notification: Notification) {
        clipboardMonitor.stop()
        screenshotService.stop()
        dragMonitor.stopMonitoring()
        HotkeyManager.shared.unregister()
        expirationTimer?.invalidate()
    }
}
