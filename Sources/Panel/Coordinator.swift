import AppKit
import Bridge
import PanelCore

/// Trackpad → hareket motoru → sistem ve gösterge.
@MainActor
final class Coordinator {
    let model: AppModel
    var perform: (ActionConfig) -> Actions.Outcome = Actions.perform
    var readMedia: () async -> NowPlaying.State = NowPlaying.read
    /// Kapatma izni eksikken kullanıcıyı ayar paneline götürür.
    var onPermissionNeeded: () -> Void = {}

    /// Ayar paneli açıkken seviyeler taze kalır.
    var controlsVisible = false {
        didSet {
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

    private final class SeekSession {
        var travel = 0.0
        var media: (position: Double, duration: Double)?
        var jumped: Double?
        var finished = false
    }
    private var seek: SeekSession?
    private var settle: DispatchWorkItem?

    init(model: AppModel? = nil) { self.model = model ?? AppModel() }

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
        let settings = GestureEngine.Settings(model.config)
        if settings != engine.settings { engine.settings = settings }
    }

    private func refresh() {
        if !sliding { model.refreshLevels() }
        let permission = LoginWindow.permission
        if model.permission != permission { model.permission = permission }
        if model.canPaste != AXIsProcessTrusted() { model.canPaste.toggle() }
        if model.showsPreview != ScreenshotWatcher.showsPreview { model.showsPreview = ScreenshotWatcher.showsPreview }
    }

    // MARK: - Dokunuşlar

    func receive(_ contacts: [Contact]) {
        if !touching, !contacts.isEmpty { touchOrigin = CursorLock.location }
        touching = !contacts.isEmpty
        cursor.hold()
        engine.process(contacts, at: CACurrentMediaTime())
    }

    func lost() {
        touching = false
        engine.cancel()
    }

    private func handle(_ event: GestureEngine.Event) {
        switch event {
        case .dialBegan(let strip):
            // Hareket tanınana kadar imleç biraz kaymış olur; ilk yerine döner.
            cursor.lock(at: touchOrigin)
            let dial = model.config[strip].dial
            if dial == .seek { return beginSeek() }
            model.refreshLevels()
            sliding = true
            show(dial)
        case .dialMoved(let strip, let delta):
            let dial = model.config[strip].dial
            if dial == .seek {
                guard let seek else { return }
                seek.travel += delta
                updateSeek(seek)
            } else {
                model.adjust(dial, by: delta)
                show(dial)
            }
        case .dialEnded(let strip):
            cursor.unlock()
            if model.config[strip].dial == .seek { endSeek() } else { endLevel() }
        case .dialCancelled(let strip):
            cursor.unlock()
            if model.config[strip].dial == .seek { cancelSeek() } else { endLevel() }

        case .triggerMoved(let trigger, let progress):
            cursor.lock(at: touchOrigin)
            let action = action(for: trigger)
            hud.show(.action(trigger, action, progress, progress >= 1 ? t("Bırakınca: \(action.title)", "Release: \(action.title)") : action.title))
        case .triggerCancelled:
            cursor.unlock()
            hud.dismiss(after: 0.1)
        case .triggerFired(let trigger):
            cursor.unlock()
            finish(trigger, perform(action(for: trigger)))
        }
    }

    private func action(for trigger: Trigger) -> ActionConfig {
        switch trigger {
        case .swipe(let strip, let direction): model.config[strip][direction]
        case .hold(let corner): model.config[corner]
        }
    }

    private var confirming: (kind: ActionKind, time: TimeInterval)?

    private func finish(_ trigger: Trigger, _ outcome: Actions.Outcome) {
        switch outcome {
        case .done(nil):
            hud.dismiss(after: 0)
        case .done(let text?):
            hud.show(.action(trigger, action(for: trigger), 1, text))
            hud.dismiss(after: 1.4)
        case .failed, .needsPermission:
            explain(outcome)
        }
    }

    /// Klavye kısayoluyla çalışan iş. Açılan uygulama ya da site zaten görünür, ayrıca yazılmaz.
    func run(_ action: ActionConfig) {
        // Yanlışlıkla basılan bir tuş Mac'i kapatmasın: geri alınamayan işler ikinci basışı bekler.
        if action.kind.isDrastic {
            let now = ProcessInfo.processInfo.systemUptime
            guard let first = confirming, first.kind == action.kind, now - first.time < 2.5 else {
                confirming = (action.kind, now)
                return notify(symbol: action.kind.symbol, t("\(action.title): bir kez daha bas", "\(action.title): press again"))
            }
            confirming = nil
        }
        let outcome = perform(action)
        guard case .done(let text) = outcome else { return explain(outcome) }
        if let text, action.kind.need == .nothing || action.kind.need == .amount || action.kind.need == .shortcut {
            notify(symbol: action.kind.symbol, text)
        }
    }

    private func explain(_ outcome: Actions.Outcome) {
        switch outcome {
        case .done:
            break
        case .failed(let text):
            hud.show(.message(symbol: "exclamationmark.triangle.fill", text))
            hud.dismiss(after: 1.8)
        case .needsPermission:
            hud.show(.message(symbol: "hand.raised.fill", t("Önce izin vermen gerekiyor", "Permission needed first")))
            hud.dismiss(after: 1.8)
            onPermissionNeeded()
        }
    }

    private func show(_ dial: Dial) {
        guard let value = model.levels[dial] else {
            hud.show(.message(symbol: dial.symbol, t("\(dial.title) bu Mac'te ayarlanamıyor", "\(dial.title) can't be adjusted on this Mac")))
            return
        }
        hud.show(.level(dial, value, muted: dial == .volume && model.muted))
    }

    /// Hareket dışındaki kısa bilgiler.
    func notify(symbol: String, _ text: String) {
        guard !sliding, seek == nil else { return }
        hud.show(.message(symbol: symbol, text))
        hud.dismiss(after: 1.4)
    }

    private func endLevel() {
        sliding = false
        hud.dismiss(after: 0.7)
    }

    // MARK: - Sarma

    private func beginSeek() {
        settle?.cancel()
        let session = SeekSession()
        seek = session
        Task {
            let state = await readMedia()
            guard seek === session else { return }
            switch state {
            case .playing(let position, let duration):
                session.media = (position, duration)
                updateSeek(session)
                if session.finished { finishSeek(session) }
            case .nothing, .unseekable:
                // Sarılacak bir şey yoksa bu sıradan bir imleç hareketidir; imleci hemen bırak.
                seek = nil
                cursor.unlock()
                hud.show(.message(symbol: "play.slash.fill", state == .nothing ? t("Çalan bir şey yok", "Nothing is playing") : t("Bu yayın sarılamıyor", "This stream can't be skipped")))
                hud.dismiss(after: 1)
            }
        }
    }

    private func endSeek() {
        guard let seek else { return }
        seek.finished = true
        if seek.media != nil { finishSeek(seek) } // Yoksa konum okununca biter.
    }

    /// Vazgeçildi: parmak dururken atladıysa video eski yerine döner.
    private func cancelSeek() {
        settle?.cancel()
        if let media = seek?.media, seek?.jumped != nil { NowPlaying.seek(to: media.position) }
        seek = nil
        hud.dismiss(after: 0.1)
    }

    private func updateSeek(_ session: SeekSession) {
        guard let media = session.media else { return }
        let target = Seek.target(from: media.position, travel: session.travel, duration: media.duration)
        hud.show(.seek(from: media.position, to: target, duration: media.duration))
        // Her karede değil, parmak durunca atla: video takılmaz ama aradığın sahneyi görürsün.
        settle?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.jump(session) }
        settle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func finishSeek(_ session: SeekSession) {
        settle?.cancel()
        jump(session)
        seek = nil
        hud.dismiss(after: 0.7)
    }

    private func jump(_ session: SeekSession) {
        guard let media = session.media else { return }
        let target = Seek.target(from: media.position, travel: session.travel, duration: media.duration)
        guard abs(target - (session.jumped ?? media.position)) > 0.5 else { return }
        session.jumped = target
        NowPlaying.seek(to: target)
    }
}
