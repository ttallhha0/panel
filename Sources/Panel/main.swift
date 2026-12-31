import AppKit
import PanelCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let coordinator = Coordinator()
    private lazy var tools = Tools(model: coordinator.model, clipboard: ClipboardStore(), screenshots: ScreenshotWatcher())
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Focus.start()
        coordinator.onPermissionNeeded = { [weak self] in self?.showControls() }
        coordinator.start()
        tools.notify = { [weak self] in self?.coordinator.notify(symbol: $0, $1) }
        tools.run = { [weak self] in self?.coordinator.run($0) }
        tools.start()
        NSApp.mainMenu = Self.editMenu()

        showIcon()
        KeepAwake.shared.onChange = { [weak self] in self?.showIcon() }
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggleControls)

        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = controls()

        // Yenilikleri bir kez göster; kopyalama kısayolunu da kullanıcı burada seçer.
        if UserDefaults.standard.integer(forKey: "welcomed") < 6 {
            let isNew = UserDefaults.standard.object(forKey: "welcomed") == nil
            UserDefaults.standard.set(6, forKey: "welcomed")
            coordinator.model.tab = isNew ? .gestures : .tools
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.showControls() }
        }
        requestPermission()
    }

    /// Mac uyanık tutulurken fincan görünür ki açık unutulmasın.
    private func showIcon() {
        let names = KeepAwake.shared.isOn ? ["cup.and.saucer.fill"] : ["rectangle.and.hand.point.up.left.fill", "hand.tap.fill"]
        statusItem.button?.image = names.lazy.compactMap { NSImage(systemSymbolName: $0, accessibilityDescription: "Panel") }.first
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
        tools.stop()
    }

    /// Menü çubuğunda görünmez ama ⌘C, ⌘V ve ⌘A metin alanlarında onun sayesinde çalışır.
    static func editMenu() -> NSMenu {
        let edit = NSMenu(title: t("Düzen", "Edit"))
        edit.addItem(withTitle: t("Geri Al", "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: t("Yinele", "Redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: t("Kes", "Cut"), action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: t("Kopyala", "Copy"), action: #selector(NSText.copy), keyEquivalent: "c")
        edit.addItem(withTitle: t("Yapıştır", "Paste"), action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: t("Tümünü Seç", "Select All"), action: #selector(NSText.selectAll), keyEquivalent: "a")
        let menu = NSMenu()
        menu.addItem(NSMenuItem())
        let item = NSMenuItem()
        item.submenu = edit
        menu.addItem(item)
        return menu
    }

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
    func popoverDidClose(_ notification: Notification) { controlsClosed() }
    func windowWillClose(_ notification: Notification) { controlsClosed() }

    private func controlsClosed() {
        coordinator.controlsVisible = false
        coordinator.model.recorder.stop()
        coordinator.model.showsHotkeys = false
        Focus.giveBack()
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    #if DEBUG
    if DevTools.run(CommandLine.arguments) { exit(0) }
    #endif
    Localization.shared.save()
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
