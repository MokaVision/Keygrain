import AppKit
import CoreServices
import SwiftUI
import WebKit

@main
struct KeygrainApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = KeygrainDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
private final class KeygrainDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandler {
    private let model = KeygrainModel()
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var mixerWindow: NSWindow?
    private var practiceWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenuBarItem()
        model.isTuningWindowFocused = { [weak self] in self?.mixerWindow?.isKeyWindow == true }
        model.onStatusChange = { [weak self] in self?.updateMenuBarItem() }
        model.start()
        if shouldShowMixerAtLaunch { showMixer() }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.refreshInput()
        model.refreshLoginItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMixer()
        return false
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "closeTypingTest", message.frameInfo.isMainFrame,
              let webView = message.webView, webView === practiceWindow?.contentView else { return }
        practiceWindow?.performClose(nil)
    }

    private var shouldShowMixerAtLaunch: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else {
            // A launch from Service Management can arrive without an open-application event.
            return model.loginStatus != .enabled
        }
        let loginLaunch = event.eventID == kAEOpenApplication &&
            event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        return !loginLaunch
    }

    private func configureMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        statusItem = item

        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.contentViewController = NSHostingController(rootView: MenuView(
            model: model,
            openSettings: { [weak self] in self?.showMixer() },
            openPractice: { [weak self] in self?.showPractice() },
            quit: { NSApp.terminate(nil) }
        ))
    }

    private func updateMenuBarItem() {
        guard let button = statusItem?.button else { return }
        let title = model.enabled ? "Keygrain" : "Keygrain (paused)"
        let image = NSImage(systemSymbolName: model.enabled ? "keyboard.fill" : "keyboard", accessibilityDescription: title)
        image?.isTemplate = true
        button.image = image
        button.toolTip = title
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem?.button else { return }
        model.refreshInput()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func showMixer() {
        popover.performClose(nil)
        model.refreshInput()
        model.refreshLoginItem()
        let window = mixerWindow ?? makeMixerWindow()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeMixerWindow() -> NSWindow {
        let controller = NSHostingController(rootView: TuningView(model: model, openPractice: { [weak self] in
            self?.showPractice()
        }))
        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.title = "Keygrain"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.backgroundColor = NSColor(srgbRed: 0.075, green: 0.082, blue: 0.085, alpha: 1)
        window.setFrame(NSRect(origin: .zero, size: TuningView.windowSize), display: false)
        window.center()
        mixerWindow = window
        return window
    }

    private func showPractice() {
        popover.performClose(nil)
        if practiceWindow == nil,
           let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Practice") {
            let config = WKWebViewConfiguration()
            config.websiteDataStore = .nonPersistent()
            config.userContentController.add(self, name: "closeTypingTest")
            let webView = WKWebView(frame: .zero, configuration: config)
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 748, height: 480),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.title = "Typing Test — Keygrain"
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = webView
            window.center()
            practiceWindow = window
        }
        NSApp.activate()
        practiceWindow?.makeKeyAndOrderFront(nil)
    }
}
