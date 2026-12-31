import AppKit
import Carbon.HIToolbox
import PanelCore

/// Arama çubuğunu, son kopyalananları, ekran görüntüsünü ve klavye kısayollarını ayarlara göre açıp kapatır.
@MainActor
final class Tools {
    let launcher: Launcher
    private let model: AppModel
    private let clipboard: ClipboardStore
    private let screenshots: ScreenshotWatcher
    /// Kullanıcının kısayoluna bağladığı iş.
    var run: (ActionConfig) -> Void = { _ in }
    /// Göstergede kısa bir bilgi.
    var notify: (_ symbol: String, _ text: String) -> Void = { _, _ in }

    init(model: AppModel, clipboard: ClipboardStore, screenshots: ScreenshotWatcher) {
        self.model = model
        self.clipboard = clipboard
        self.screenshots = screenshots
        launcher = Launcher(model: LauncherModel(clipboard: clipboard))
    }

    func start() {
        launcher.model.onPick = { [weak self] in self?.pick($0) }
        screenshots.onShot = { [weak self] in self?.clipboard.add(screenshot: $0) }
        screenshots.onAccessChange = { [weak self] in self?.model.canReadScreenshots = $0 }
        Actions.openLauncher = { [weak self] in self?.launcher.toggle($0) }
        model.onToolsChange = { [weak self] in self?.apply() }
        model.recorder.onChange = { [weak self] in self?.apply() }
        model.clipboardCount = { [weak self] in self?.clipboard.history.entries.count ?? 0 }
        model.clearClipboard = { [weak self] in self?.clipboard.clear() }
        apply()
    }

    func stop() {
        Hotkeys.shared.set([])
        clipboard.stop()
        clipboard.flush()
        clipboard.photo.leave()
        screenshots.stop()
    }

    private func apply() {
        let tools = model.tools
        launcher.model.tools = tools
        clipboard.pastesPhotosOnce = tools.pastesPhotosOnce
        KeepAwake.shared.configure(minutes: tools.awakeMinutes, displayMaySleep: tools.awakeLetsDisplaySleep)
        tools.clipboardEnabled ? clipboard.start() : clipboard.stop()
        tools.copiesScreenshots ? screenshots.start() : screenshots.stop()

        var shortcuts: [(Shortcut, () -> Void)] = []
        if model.recorder.field == nil {
            if tools.searchEnabled, let shortcut = tools.searchShortcut {
                shortcuts.append((shortcut, { [weak self] in self?.launcher.toggle(.search) }))
            }
            if tools.clipboardEnabled, let shortcut = tools.clipboardShortcut {
                shortcuts.append((shortcut, { [weak self] in self?.launcher.toggle(.clipboard) }))
            }
            for hotkey in tools.hotkeys where hotkey.action.isReady {
                if let shortcut = hotkey.shortcut { shortcuts.append((shortcut, { [weak self] in self?.run(hotkey.action) })) }
            }
        }
        Hotkeys.shared.set(shortcuts)
    }

    private func pick(_ entry: ClipEntry) {
        guard clipboard.restore(entry) else { return notify("exclamationmark.triangle.fill", t("Bu kopya artık yok", "This copy is gone")) }
        guard model.tools.pastesDirectly else { return }
        guard AXIsProcessTrusted() else { return notify("hand.raised.fill", t("Kopyalandı. Yapıştırma izni kapalı", "Copied. Pasting isn't allowed")) }
        // Odak eski uygulamaya dönsün, sonra yapıştır.
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            clipboard.photo.expectPaste()
            let key = KeyLayout.key(for: "v") ?? UInt16(kVK_ANSI_V)
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)
                event?.flags = .maskCommand
                event?.post(tap: .cghidEventTap)
            }
        }
    }

    /// Doğrudan yapıştırmak başka uygulamaya tuş göndermek demektir; macOS bunun için izin ister.
    static func requestPasting() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }
}
