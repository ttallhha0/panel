import AppKit
import Bridge
import PanelCore

/// Trackpad → hareket motoru → sistem ve gösterge.
@MainActor
final class Coordinator {
    let model = AppModel()
    var perform: (SwipeAction) -> String? = Actions.perform
    /// Mac'i kapatma izni eksikken kullanıcıyı ayar paneline götürür.
    var onPermissionNeeded: () -> Void = {}

    /// Ayar paneli açıkken parmaklar haritada görünür ve seviyeler taze kalır.
    var controlsVisible = false {
        didSet {
            model.contacts = []
            timer?.invalidate()
            timer = nil
            guard controlsVisible else { return }
            refresh()
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    private let engine = GestureEngine()
    private let cursor = CursorLock()
    private lazy var hud = HUDWindow()
    private var touching = false
    private var sliding = false
    private var touchOrigin = CGPoint.zero
    private var timer: Timer?

    func start() {
        PBAllowBackgroundCursorControl()
        applyConfig()
        model.onConfigChange = { [weak self] in self?.applyConfig() }
        model.refreshLevels()

        engine.onEvent = { [weak self] in self?.handle($0) }
        engine.isTyping = {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 0.4
        }
        TrackpadReader.shared.onFrame = { [weak self] in self?.receive($0) }
        TrackpadReader.shared.onLost = { [weak self] in self?.lost() }
        TrackpadReader.shared.start()
    }

    func stop() {
        engine.cancel()
        cursor.unlock()
        TrackpadReader.shared.stop()
    }

    private func applyConfig() {
        let config = model.config
        var settings = GestureEngine.Settings()
        settings.levels = Set([config.brightnessEnabled ? .brightness : nil, config.volumeEnabled ? .volume : nil].compactMap { $0 })
        settings.actions = Set([config.quitAppsEnabled ? .quitApps : nil, config.shutDownEnabled ? .shutDown : nil].compactMap { $0 })
        settings.sensitivity = [.brightness: config.brightnessSensitivity, .volume: config.volumeSensitivity]
        engine.settings = settings
    }

    private func refresh() {
        if !sliding { model.refreshLevels() }
        let permission = ShutDown.permission
        if model.shutDownPermission != permission { model.shutDownPermission = permission }
    }

    // MARK: - Dokunuşlar

    func receive(_ contacts: [Contact]) {
        if !touching, !contacts.isEmpty { touchOrigin = CursorLock.location }
        touching = !contacts.isEmpty
        if controlsVisible { model.contacts = contacts }
        cursor.hold()
        engine.process(contacts, at: CACurrentMediaTime())
    }

    func lost() {
        touching = false
        model.contacts = []
        engine.cancel()
    }

    private func handle(_ event: GestureEngine.Event) {
        switch event {
        case .levelBegan(let level):
            model.refreshLevels()
            sliding = true
            // Hareket tanınana kadar imleç biraz kaymış olur; ilk yerine döner.
            cursor.lock(at: touchOrigin)
            show(level)
        case .levelMoved(let level, let delta):
            model.adjust(level, by: delta)
            show(level)
        case .levelEnded:
            sliding = false
            cursor.unlock()
            hud.dismiss(after: 0.7)

        case .actionMoved(let action, let progress):
            cursor.lock(at: touchOrigin)
            hud.show(.action(action, progress, progress >= 1 ? action.armedTitle : action.title))
        case .actionCancelled:
            cursor.unlock()
            hud.dismiss(after: 0.1)
        case .actionFired(let action):
            cursor.unlock()
            let result = perform(action)
            hud.show(.action(action, 1, result ?? "Önce izin vermen gerekiyor"))
            hud.dismiss(after: 1.6)
            if result == nil { onPermissionNeeded() }
        }
    }

    private func show(_ level: Level) {
        guard let value = model.levels[level] else { return }
        hud.show(.level(level, value, muted: level == .volume && model.muted))
    }
}
