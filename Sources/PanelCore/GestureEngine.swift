import CoreGraphics
import Foundation

public struct Contact: Equatable, Sendable {
    public var id: Int
    /// 0...1, orijin sol üst.
    public var position: CGPoint
    public var major: CGFloat
    public var minor: CGFloat
    public var angle: CGFloat

    public init(id: Int, position: CGPoint, major: CGFloat = 9, minor: CGFloat = 8, angle: CGFloat = 1.57) {
        self.id = id
        self.position = position
        self.major = major
        self.minor = minor
        self.angle = angle
    }
}

/// Trackpad ölçüleri. Uzunluklar trackpad genişliğine oranlıdır (1 ≈ 125 mm).
public enum Pad {
    public static let aspect: CGFloat = 7680 / 12480
    public static let sideStrip: CGFloat = 0.045
    /// Parmak ucu dikeyde daha uzun olduğundan alt şerit biraz daha geniş.
    public static let bottomStrip: CGFloat = 0.064
}

/// Ham dokunuşlardan kenar hareketlerini çıkarır. Yalnızca tek parmakla ve
/// şeridin içinden başlayan hareketler sayılır; gerisi macOS'e kalır.
public final class GestureEngine {
    public enum Event: Equatable {
        case levelBegan(Level)
        case levelMoved(Level, CGFloat)
        case levelEnded(Level)
        /// 0...1. 1 olduğunda parmak kalkarsa eylem çalışır.
        case actionMoved(SwipeAction, Double)
        case actionFired(SwipeAction)
        case actionCancelled(SwipeAction)
    }

    public struct Settings {
        public var levels: Set<Level> = Set(Level.allCases)
        public var actions: Set<SwipeAction> = Set(SwipeAction.allCases)
        public var sensitivity: [Level: CGFloat] = [:]
        public init() {}
    }

    public var settings = Settings()
    public var onEvent: (Event) -> Void = { _ in }
    /// Yazı yazarken avuç içi kenara değebilir; o sırada hareket başlatılmaz.
    public var isTyping: () -> Bool = { false }

    /// Parmak dururken sensör titrer. Bundan küçük oynamalar (≈0,3 mm) değeri değiştirmez.
    private static let deadZone: CGFloat = 0.004
    /// Alt şeritte eylemin dolması için gereken yol: trackpad'in %60'ı.
    private static let actionTravel: CGFloat = 0.6

    private struct Pending {
        var id: Int
        var start: CGPoint
        var time: Double
        var level: Level?
        var action: SwipeAction?
    }

    private enum Phase {
        case idle
        /// Bu dokunuş bizi ilgilendirmiyor; bütün parmaklar kalkana kadar bekle.
        case blocked
        case pending(Pending)
        case level(Level, id: Int, anchor: CGFloat)
        case action(SwipeAction, id: Int, start: CGPoint, progress: Double)
    }

    private var phase = Phase.idle

    public init() {}

    /// Trackpad bağlantısı koparsa çağrılır. Parmak kalkmış sayılmaz: hiçbir eylem çalışmaz.
    public func cancel() {
        let old = phase
        phase = .idle
        switch old {
        case .level(let level, _, _): onEvent(.levelEnded(level))
        case .action(let action, _, _, _): onEvent(.actionCancelled(action))
        default: break
        }
    }

    public func process(_ contacts: [Contact], at time: Double) {
        let resting: Phase = contacts.isEmpty ? .idle : .blocked

        switch phase {
        case .idle:
            guard let contact = contacts.first else { return }
            phase = contacts.count == 1 && !isTyping() ? land(contact, at: time) : .blocked

        case .blocked:
            phase = resting

        case .pending(let pending):
            guard contacts.count == 1, contacts[0].id == pending.id else {
                phase = resting
                return
            }
            resolve(pending, contacts[0].position, at: time)

        case .level(let level, let id, let anchor):
            guard let contact = contacts.first(where: { $0.id == id }) else {
                phase = resting
                onEvent(.levelEnded(level))
                return
            }
            let delta = anchor - contact.position.y
            guard abs(delta) >= Self.deadZone else { return }
            phase = .level(level, id: id, anchor: contact.position.y)
            onEvent(.levelMoved(level, delta * (settings.sensitivity[level] ?? 1)))

        case .action(let action, let id, let start, let progress):
            if contacts.isEmpty {
                phase = .idle
                onEvent(progress >= 1 ? .actionFired(action) : .actionCancelled(action))
                return
            }
            // İkinci bir parmak ya da parmağı yukarı çekmek vazgeçmektir.
            guard contacts.count == 1, contacts[0].id == id,
                  abs(contacts[0].position.y - start.y) * Pad.aspect < 0.12
            else {
                phase = .blocked
                onEvent(.actionCancelled(action))
                return
            }
            let now = Self.progress(action, from: start, to: contacts[0].position)
            guard now != progress else { return }
            phase = .action(action, id: id, start: start, progress: now)
            onEvent(.actionMoved(action, now))
        }
    }

    // MARK: -

    private func land(_ contact: Contact, at time: Double) -> Phase {
        let p = contact.position
        var pending = Pending(id: contact.id, start: p, time: time)

        if p.x < Pad.sideStrip { pending.level = .brightness }
        if p.x > 1 - Pad.sideStrip { pending.level = .volume }
        if let level = pending.level, !settings.levels.contains(level) { pending.level = nil }

        // Eylemler yalnızca kendi uçlarından başlar; ortadan başlayan hareket sayılmaz.
        if (1 - p.y) * Pad.aspect < Pad.bottomStrip {
            if p.x < 0.35 { pending.action = .quitApps }
            if p.x > 0.65 { pending.action = .shutDown }
            if let action = pending.action, !settings.actions.contains(action) { pending.action = nil }
        }
        return pending.level == nil && pending.action == nil ? .blocked : .pending(pending)
    }

    private func resolve(_ pending: Pending, _ point: CGPoint, at time: Double) {
        let horizontal = abs(point.x - pending.start.x)
        let vertical = abs(point.y - pending.start.y) * Pad.aspect

        if let level = pending.level, vertical > 0.02, vertical > horizontal * 1.7 {
            phase = .level(level, id: pending.id, anchor: point.y)
            onEvent(.levelBegan(level))
            return
        }
        if let action = pending.action, horizontal > 0.12, horizontal > vertical * 3 {
            let progress = Self.progress(action, from: pending.start, to: point)
            guard progress > 0 else {
                phase = .blocked
                return
            }
            phase = .action(action, id: pending.id, start: pending.start, progress: progress)
            onEvent(.actionMoved(action, progress))
            return
        }

        let limit: CGFloat = pending.action == nil ? 0.03 : 0.14
        let resting = time - pending.time > 1 && max(horizontal, vertical) < 0.02
        if horizontal > limit || vertical > 0.04 || resting { phase = .blocked }
    }

    private static func progress(_ action: SwipeAction, from start: CGPoint, to point: CGPoint) -> Double {
        let travel = action == .quitApps ? point.x - start.x : start.x - point.x
        return min(1, max(0, travel / actionTravel))
    }
}
