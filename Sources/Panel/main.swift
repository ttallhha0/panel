import AppKit
import PanelCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let coordinator = Coordinator()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator.onPermissionNeeded = { [weak self] in self?.showControls() }
        coordinator.start()

        let icon = NSImage(systemSymbolName: "rectangle.and.hand.point.up.left.fill", accessibilityDescription: "Panel")
        statusItem.button?.image = icon ?? NSImage(systemSymbolName: "hand.tap.fill", accessibilityDescription: "Panel")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggleControls)

        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = controls()

        // İlk açılışta neyin ne yaptığını göster.
        if UserDefaults.standard.integer(forKey: "welcomed") < 3 {
            UserDefaults.standard.set(3, forKey: "welcomed")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.showControls() }
        }
        requestPermission()
    }

    func applicationWillTerminate(_ notification: Notification) { coordinator.stop() }

    /// Uygulama açıkken simgesine tekrar tıklanırsa ayarlar gelsin.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showControls()
        return false
    }

    /// Hareket anında değil, baştan sor. Güncellemeden sonra macOS izni unutabildiği için
    /// her açılışta bakılır; gerekmiyorsa, verilmişse ya da reddedildiyse bir şey görünmez.
    private func requestPermission() {
        let model = coordinator.model
        guard model.needsPermission, model.permission == .notAsked else { return }
        Task { model.permission = await LoginWindow.requestPermission() }
    }

    private func controls() -> NSViewController {
        let controller = NSHostingController(rootView: ControlsView(model: coordinator.model))
        controller.sizingOptions = [.preferredContentSize]
        return controller
    }

    @objc private func toggleControls() {
        if popover.isShown { popover.performClose(nil) } else { showControls() }
    }

    private func showControls() {
        guard !popover.isShown else { return }
        coordinator.controlsVisible = true
        NSApp.activate()
        if let button = statusItem.button, button.window?.occlusionState.contains(.visible) == true {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            return
        }
        // Menü çubuğu doluysa simge çentiğin arkasında kalabilir; o zaman pencerede göster.
        if window == nil {
            let window = NSWindow(contentViewController: controls())
            window.title = "Panel"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
    }

    /// Uygulama seçme penceresine tıklamak ayar panelini kapatmasın.
    func popoverShouldClose(_ popover: NSPopover) -> Bool { !coordinator.model.isPicking }
    func popoverDidClose(_ notification: Notification) { coordinator.controlsVisible = false }
    func windowWillClose(_ notification: Notification) { coordinator.controlsVisible = false }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    #if DEBUG
    if DevTools.run(CommandLine.arguments) { exit(0) }
    #endif
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
