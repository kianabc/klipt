import AppKit

/// `Klipt.app/Contents/MacOS/Klipt --menu-shot <out-dir>`
///
/// Pops the menu up and photographs it, in each of the states the update item
/// can be in. The item is configured through the same `UpdateMenuItem.configure`
/// the running app uses, so the picture cannot drift from the real thing.
enum MenuShot {
    static func start() {
        Task { @MainActor in
            let args = CommandLine.arguments
            let outDir = args.firstIndex(of: "--menu-shot")
                .map { $0 + 1 }
                .flatMap { $0 < args.count ? URL(fileURLWithPath: args[$0]) : nil }
                ?? FileManager.default.temporaryDirectory
            try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

            NSApp.setActivationPolicy(.accessory)

            let menu = NSMenu()
            menu.addItem(NSMenuItem(title: "Show Klipt", action: nil, keyEquivalent: ""))
            menu.addItem(NSMenuItem(title: "Settings…", action: nil, keyEquivalent: ","))
            let updateItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            menu.addItem(updateItem)
            menu.addItem(NSMenuItem.separator())
            menu.addItem(NSMenuItem(title: "Quit Klipt", action: nil, keyEquivalent: "q"))

            @MainActor func shoot(_ name: String) {
                UpdateMenuItem.configure(updateItem, target: nil,
                                         check: #selector(NSApplication.terminate(_:)),
                                         install: #selector(NSApplication.terminate(_:)))
                let me = ProcessInfo.processInfo.processIdentifier
                let timer = Timer(timeInterval: 0.6, repeats: false) { _ in
                    let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
                        as? [[String: Any]] ?? []
                    let mine = infos.filter {
                        ($0[kCGWindowOwnerPID as String] as? Int32) == me
                            && (($0[kCGWindowLayer as String] as? Int) ?? 0) > 0
                    }
                    if let number = mine.first?[kCGWindowNumber as String] as? Int {
                        let shot = Process()
                        shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                        shot.arguments = ["-x", "-o", "-l", "\(number)",
                                          outDir.appendingPathComponent(name).path]
                        try? shot.run(); shot.waitUntilExit()
                        print("saved \(name)")
                    } else {
                        print("could not find the menu window for \(name)")
                    }
                    menu.cancelTracking()
                }
                RunLoop.main.add(timer, forMode: .common)
                menu.popUp(positioning: nil, at: NSPoint(x: 400, y: 700), in: nil)
            }

            shoot("menu-idle.png")

            UpdateCoordinator.shared.simulateForShot(
                available: AvailableUpdate(
                    version: SemanticVersion("1.10.0")!,
                    releaseNotes: "",
                    pageURL: URL(string: "https://github.com/kianabc/klipt/releases")!,
                    downloadURL: nil))
            shoot("menu-update.png")

            exit(0)
        }
    }
}
