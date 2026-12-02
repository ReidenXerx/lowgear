import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    var store: Store?
    private var signals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Killed rather than quit (kill, logout, an update): still put every process back first.
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.store?.restoreAll() }
                exit(0)
            }
            source.resume()
            signals.append(source)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { store?.restoreAll() }
    }
}

struct LowgearApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = Store()

    var body: some Scene {
        MenuBarExtra {
            MenuView().environmentObject(store).onAppear { delegate.store = store }
        } label: {
            let n = store.lowered.count
            HStack(spacing: 2) {
                Image(systemName: store.config.paused ? "pause.circle" : n > 0 ? "tortoise.fill" : "tortoise")
                if n > 0 && !store.config.paused { Text("\(n)") }
            }
            .onAppear { delegate.store = store }
        }
        .menuBarExtraStyle(.window)

        Window("Lowgear Rules", id: "rules") {
            RulesView().environmentObject(store)
        }
        .windowResizability(.contentMinSize)
    }
}

/// `Lowgear --snapshot <dir>`: draws the menu panel and the rules window to PNGs after a few scans
/// (for checking the layout and for README images), then exits without changing anything.
@MainActor func snapshot(to dir: String) {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let store = Store(readOnly: true)
    func render<V: View>(_ view: V, size: NSSize, dark: Bool, name: String) {
        let host = NSHostingView(rootView: view.environmentObject(store))
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let fit = host.fittingSize
        if fit.height > 0 { host.setFrameSize(NSSize(width: size.width, height: max(fit.height, 10))); window.setContentSize(host.frame.size) }
        host.layoutSubtreeIfNeeded(); host.display()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
    }
    RunLoop.main.run(until: Date().addingTimeInterval(7))
    render(MenuView().background(Color(nsColor: .windowBackgroundColor)), size: NSSize(width: 360, height: 600), dark: true, name: "menu-dark.png")
    render(MenuView().background(Color(nsColor: .windowBackgroundColor)), size: NSSize(width: 360, height: 600), dark: false, name: "menu-light.png")
    render(RulesView().background(Color(nsColor: .windowBackgroundColor)), size: NSSize(width: 820, height: 560), dark: true, name: "rules-dark.png")
    exit(0)
}

if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
    MainActor.assumeIsolated { snapshot(to: CommandLine.arguments[i + 1]) }
} else {
    LowgearApp.main()
}
