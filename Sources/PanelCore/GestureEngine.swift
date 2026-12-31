import CoreGraphics
import Foundation

public struct Contact: Equatable, Sendable {
    public var id: Int
    /// 0...1, orijin sol üst.
    public var position: CGPoint

    public init(id: Int, position: CGPoint) {
        self.id = id
        self.position = position
    }
}

/// Trackpad ölçüleri. Uzunluklar trackpad genişliğine oranlıdır (1 ≈ 125 mm).
public enum Pad {
    public static let aspect: CGFloat = 7680 / 12480
    /// Basılı tutulabilen köşe karesi (≈15 mm).
    static let corner: CGFloat = 0.12

    /// Parmak ucu dikeyde daha uzun olduğundan alt şerit biraz daha geniş.
    static func width(of strip: Strip) -> CGFloat { strip == .bottom ? 0.064 : 0.045 }

    /// Dikey ve yatay mesafeleri aynı ölçüye getirir.
    static func point(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: p.y * aspect) }

    static func strips(at p: CGPoint) -> [Strip] {
        Strip.allCases.filter { strip in
            switch strip {
            case .left: p.x < width(of: strip)
            case .right: p.x > 1 - width(of: strip)
            case .top: p.y < width(of: strip)
            case .bottom: p.y > aspect - width(of: strip)
            }
        }
    }

    static func corner(at p: CGPoint) -> Corner? {
        guard min(p.x, 1 - p.x) < corner, min(p.y, aspect - p.y) < corner else { return nil }
        return p.y < corner ? (p.x < corner ? .topLeft : .topRight) : (p.x < corner ? .bottomLeft : .bottomRight)
    }
}

/// Bir kez çalışan işi başlatan hareket.
public enum Trigger: Hashable, Sendable {
    case swipe(Strip, Direction)
    case hold(Corner)
}

/// Ham dokunuşlardan kenar hareketlerini ve köşede basılı tutmayı çıkarır.
/// Yalnızca tek parmağa bakar; gerisi macOS'e kalır.
public final class GestureEngine {
    public enum Event: Equatable {
        case dialBegan(Strip)
        /// Trackpad boyuna (dikey) ya da enine (yatay) oranla yol; yukarı ve sağ artı.
        case dialMoved(Strip, CGFloat)
        case dialEnded(Strip)
        /// Parmak şeritten uzağa çekildi ya da bağlantı koptu.
        case dialCancelled(Strip)
        /// 0...1. Kaydırmada 1 olduktan sonra parmak kalkınca, köşede ise 1 olduğu anda iş çalışır.
        case triggerMoved(Trigger, Double)
        case triggerFired(Trigger)
        case triggerCancelled(Trigger)
    }

    public struct Settings: Equatable {
        public enum Rule: Equatable {
            case dial(sensitivity: CGFloat)
            case actions(Set<Direction>)
        }
        public var strips: [Strip: Rule] = [:]
        /// Köşe → basma süresi.
        public var holds: [Corner: Double] = [:]
        public init() {}

        public init(_ config: PanelConfig) {
            for strip in Strip.allCases {
                let item = config[strip]
                switch item.mode {
                case .off: break
                case .dial: strips[strip] = .dial(sensitivity: item.sensitivity)
                case .actions:
                    let ready = Direction.allCases.filter { item[$0].isReady }
                    if !ready.isEmpty { strips[strip] = .actions(Set(ready)) }
                }
            }
            for corner in Corner.allCases where config[corner].isReady { holds[corner] = config.holdTime(for: corner) }
        }
    }

    public var settings = Settings()
    public var onEvent: (Event) -> Void = { _ in }
    /// Yazı yazarken avuç içi kenara değebilir; o sırada hareket başlatılmaz.
    public var isTyping: () -> Bool = { false }

    /// Parmak dururken sensör titrer. Bundan küçük oynamalar değeri değiştirmez.
    private static let deadZone: CGFloat = 0.004
    /// İşin dolması için gereken yol: trackpad'in o yöndeki boyunun %60'ı.
    private static let fullSwipe: CGFloat = 0.6
    /// Bir kaydırmadan bu kadar uzaklaşmak (≈15 mm) vazgeçmektir.
    private static let escape: CGFloat = 0.12
    /// Köşede çubuk bu kadar bekledikten sonra görünür; kısa dokunuşlar göstergeyi açmaz.
    private static let holdDelay = 0.15

    private struct Pending {
        var id: Int
        var start: CGPoint
        var time: Double
        var strips: [Strip]
        var corner: Corner?
        /// Parmağın köşede durduğu yer ve durmaya başladığı an.
        var rest: CGPoint
        var restTime: Double
    }

    private enum Phase {
        case idle
        /// Bu dokunuş bizi ilgilendirmiyor; bütün parmaklar kalkana kadar bekle.
        case blocked
        case pending(Pending)
        case dial(Strip, id: Int, start: CGPoint, anchor: CGFloat)
        case swipe(Strip, Direction, id: Int, start: CGPoint, progress: Double)
        case hold(Corner, Pending)
    }

    private var phase = Phase.idle

    public init() {}

    /// Trackpad bağlantısı koparsa çağrılır. Parmak kalkmış sayılmaz: hiçbir iş çalışmaz.
    public func cancel() { stop(.idle) }

    private func stop(_ next: Phase) {
        let old = phase
        phase = next
        switch old {
        case .dial(let strip, _, _, _): onEvent(.dialCancelled(strip))
        case .swipe(let strip, let direction, _, _, _): onEvent(.triggerCancelled(.swipe(strip, direction)))
        case .hold(let corner, _): onEvent(.triggerCancelled(.hold(corner)))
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

        case .dial(let strip, let id, let start, let anchor):
            guard let contact = contacts.first(where: { $0.id == id }) else {
                phase = resting
                onEvent(.dialEnded(strip))
                return
            }
            // Dikeyde yana kayma normaldir; yatayda aşağı çekmek vazgeçmektir.
            if !strip.isVertical, Self.offset(strip, start, contact.position).across > Self.escape { return stop(.blocked) }
            let value = strip.isVertical ? -contact.position.y : contact.position.x
            guard abs(value - anchor) >= Self.deadZone, case .dial(let sensitivity)? = settings.strips[strip] else { return }
            phase = .dial(strip, id: id, start: start, anchor: value)
            onEvent(.dialMoved(strip, (value - anchor) * sensitivity))

        case .swipe(let strip, let direction, let id, let start, let progress):
            if contacts.isEmpty { return release(.swipe(strip, direction), progress) }
            // İkinci bir parmak ya da parmağı şeritten uzağa çekmek vazgeçmektir.
            guard contacts.count == 1, contacts[0].id == id,
                  Self.offset(strip, start, contacts[0].position).across < Self.escape
            else { return stop(.blocked) }
            let now = Self.progress(strip, direction, start, contacts[0].position)
            guard now != progress else { return }
            phase = .swipe(strip, direction, id: id, start: start, progress: now)
            onEvent(.triggerMoved(.swipe(strip, direction), now))

        case .hold(let corner, var pending):
            if contacts.isEmpty { return stop(.idle) }
            guard contacts.count == 1, contacts[0].id == pending.id, let duration = settings.holds[corner] else { return stop(.blocked) }
            let point = contacts[0].position
            if Self.distance(pending.rest, point) > 0.014 {
                // Beklemedi, kaymaya başladı: bu bir şerit hareketi olabilir.
                pending.corner = nil
                stop(.pending(pending))
                return resolve(pending, point, at: time)
            }
            let progress = (time - pending.restTime - Self.holdDelay) / max(0.01, duration - Self.holdDelay)
            if progress < 1 { return onEvent(.triggerMoved(.hold(corner), max(0, progress))) }
            phase = .blocked
            onEvent(.triggerFired(.hold(corner)))
        }
    }

    // MARK: -

    private func release(_ trigger: Trigger, _ progress: Double) {
        phase = .idle
        onEvent(progress >= 1 ? .triggerFired(trigger) : .triggerCancelled(trigger))
    }

    private func land(_ contact: Contact, at time: Double) -> Phase {
        let p = Pad.point(contact.position)
        let strips = Pad.strips(at: p).filter { settings.strips[$0] != nil }
        let corner = Pad.corner(at: p).flatMap { settings.holds[$0] == nil ? nil : $0 }
        if strips.isEmpty, corner == nil { return .blocked }
        return .pending(Pending(
            id: contact.id, start: contact.position, time: time, strips: strips,
            corner: corner, rest: contact.position, restTime: time
        ))
    }

    private func resolve(_ pending: Pending, _ point: CGPoint, at time: Double) {
        var pending = pending
        let moved = Self.distance(pending.start, point)

        if let corner = pending.corner {
            // Parmak yere basılırken biraz yuvarlanır; süre, durduğu yerden sayılır.
            if Self.distance(pending.rest, point) > 0.008 {
                pending.rest = point
                pending.restTime = time
            }
            if moved > 0.04 {
                pending.corner = nil
            } else if time - pending.restTime >= Self.holdDelay {
                phase = .hold(corner, pending)
                onEvent(.triggerMoved(.hold(corner), 0))
                return
            }
        }

        for strip in pending.strips {
            let (along, across) = Self.offset(strip, pending.start, point)
            let distance = abs(along)
            let direction: Direction = along > 0 ? .forward : .backward

            switch settings.strips[strip] {
            case .dial?:
                // Köşede, parmağın yuvarlanması kaydırma sanılmasın diye biraz daha yol beklenir.
                let usual: CGFloat = strip.isVertical ? 0.02 : 0.06
                let threshold = pending.corner == nil ? usual : max(usual, 0.04)
                if distance > threshold, distance > across * (strip.isVertical ? 1.7 : 3) {
                    phase = .dial(strip, id: pending.id, start: pending.start, anchor: strip.isVertical ? -point.y : point.x)
                    onEvent(.dialBegan(strip))
                    return
                }
            case .actions(let directions)?:
                if distance > (strip.isVertical ? 0.07 : 0.12), distance > across * 3 {
                    guard directions.contains(direction), Self.startsAtItsEnd(strip, direction, pending.start) else { break }
                    let progress = Self.progress(strip, direction, pending.start, point)
                    phase = .swipe(strip, direction, id: pending.id, start: pending.start, progress: progress)
                    onEvent(.triggerMoved(.swipe(strip, direction), progress))
                    return
                }
            case nil:
                break
            }
            if across > 0.035 || distance > 0.2 { pending.strips.removeAll { $0 == strip } }
        }

        // Kenarda dinlenen parmak sonradan kayarsa hareket sayılmaz.
        let resting = pending.corner == nil && time - pending.time > 1 && moved < 0.02
        phase = resting || (pending.strips.isEmpty && pending.corner == nil) ? .blocked : .pending(pending)
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, (a.y - b.y) * Pad.aspect)
    }

    /// Şerit boyunca (ileri artı) ve şeride dik yol.
    private static func offset(_ strip: Strip, _ start: CGPoint, _ point: CGPoint) -> (along: CGFloat, across: CGFloat) {
        let dx = point.x - start.x
        let dy = (point.y - start.y) * Pad.aspect
        return strip.isVertical ? (-dy, abs(dx)) : (dx, abs(dy))
    }

    /// İşler yalnızca kendi uçlarından başlar; ortadan başlayan hareket sayılmaz.
    private static func startsAtItsEnd(_ strip: Strip, _ direction: Direction, _ start: CGPoint) -> Bool {
        let position = strip.isVertical ? 1 - start.y : start.x
        return direction == .forward ? position < 0.38 : position > 0.62
    }

    private static func progress(_ strip: Strip, _ direction: Direction, _ start: CGPoint, _ point: CGPoint) -> Double {
        let along = strip.isVertical ? start.y - point.y : point.x - start.x
        return min(1, max(0, (direction == .forward ? along : -along) / fullSwipe))
    }
}
