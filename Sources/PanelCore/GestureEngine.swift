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
    /// Dairenin başlayabildiği köşe karesi (≈15 mm).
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

    static func isCorner(_ p: CGPoint) -> Bool {
        min(p.x, 1 - p.x) < corner && min(p.y, aspect - p.y) < corner
    }
}

/// Bir kez çalışan işi başlatan hareket.
public enum Trigger: Hashable, Sendable {
    case swipe(Strip, Direction)
    case circle(Turn)
}

/// Ham dokunuşlardan kenar hareketlerini ve köşeden başlayan daireleri çıkarır.
/// Yalnızca tek parmağa bakar; gerisi macOS'e kalır.
public final class GestureEngine {
    public enum Event: Equatable {
        case dialBegan(Strip)
        /// Trackpad boyuna (dikey) ya da enine (yatay) oranla yol; yukarı ve sağ artı.
        case dialMoved(Strip, CGFloat)
        case dialEnded(Strip)
        /// Parmak şeritten uzağa çekildi ya da bağlantı koptu.
        case dialCancelled(Strip)
        /// 0...1. 1 olduğunda parmak kalkarsa iş çalışır.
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
        public var circles: Set<Turn> = []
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
            circles = Set(Turn.allCases.filter { config[$0].isReady })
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

    private struct Pending {
        var id: Int
        var start: CGPoint
        var time: Double
        var strips: [Strip]
        /// Şeritten şimdiye kadarki en büyük sapma. Yay çizip aynı hizaya dönen
        /// parmak düz gitmiş sayılmasın diye o anki değere bakılmaz.
        var across: [Strip: CGFloat] = [:]
        var circle: CircleTracker?
    }

    private enum Phase {
        case idle
        /// Bu dokunuş bizi ilgilendirmiyor; bütün parmaklar kalkana kadar bekle.
        case blocked
        case pending(Pending)
        case dial(Strip, id: Int, start: CGPoint, anchor: CGFloat)
        case swipe(Strip, Direction, id: Int, start: CGPoint, progress: Double)
        case circle(Turn, id: Int, CircleTracker)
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
        case .circle(let turn, _, _): onEvent(.triggerCancelled(.circle(turn)))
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

        case .circle(let turn, let id, var tracker):
            if contacts.isEmpty { return release(.circle(turn), tracker.progress) }
            let before = tracker.progress
            guard contacts.count == 1, contacts[0].id == id else { return stop(.blocked) }
            tracker.add(Pad.point(contacts[0].position))
            guard !tracker.failed else { return stop(.blocked) }
            phase = .circle(turn, id: id, tracker)
            if tracker.progress != before { onEvent(.triggerMoved(.circle(turn), tracker.progress)) }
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
        let circle = !settings.circles.isEmpty && Pad.isCorner(p) ? CircleTracker(start: p) : nil
        if strips.isEmpty, circle == nil { return .blocked }
        return .pending(Pending(id: contact.id, start: contact.position, time: time, strips: strips, circle: circle))
    }

    private func resolve(_ pending: Pending, _ point: CGPoint, at time: Double) {
        var pending = pending
        pending.circle?.add(Pad.point(point))
        if pending.circle?.failed == true || time - pending.time > 4 { pending.circle = nil }

        for strip in pending.strips {
            let (along, drift) = Self.offset(strip, pending.start, point)
            let across = max(drift, pending.across[strip] ?? 0)
            pending.across[strip] = across
            let distance = abs(along)
            let direction: Direction = along > 0 ? .forward : .backward

            // Köşede daire de başlayabilir. Orada şerit sayılmak için yön dönmemiş olmalı;
            // başı biraz kıvrık bir kaydırma, uzun ve düz devam ederse yine sayılır.
            func isStraight(_ threshold: CGFloat, _ ratio: CGFloat) -> Bool {
                guard let circle = pending.circle else { return distance > threshold && distance > across * ratio }
                return (distance > max(threshold, 0.1) && distance > across * 4 && abs(circle.turned) < 0.3)
                    || (distance > 0.2 && distance > across * 6 && abs(circle.turned) < 0.8)
            }

            switch settings.strips[strip] {
            case .dial?:
                let threshold: CGFloat = strip.isVertical ? 0.02 : 0.06
                if isStraight(threshold, strip.isVertical ? 1.7 : 3) {
                    // Köşede kararı beklerken geçen yol kaybolmasın: değer, eşiğin aşıldığı yerden sayılır.
                    let passed = along > 0 ? threshold : -threshold
                    let anchor = strip.isVertical ? passed / Pad.aspect - pending.start.y : pending.start.x + passed
                    phase = .dial(strip, id: pending.id, start: pending.start, anchor: anchor)
                    onEvent(.dialBegan(strip))
                    return
                }
            case .actions(let directions)?:
                if isStraight(strip.isVertical ? 0.07 : 0.12, 3) {
                    guard directions.contains(direction), Self.startsAtItsEnd(strip, direction, pending.start) else { break }
                    let progress = Self.progress(strip, direction, pending.start, point)
                    phase = .swipe(strip, direction, id: pending.id, start: pending.start, progress: progress)
                    onEvent(.triggerMoved(.swipe(strip, direction), progress))
                    return
                }
            case nil:
                break
            }
            if across > 0.035 || distance > (pending.circle == nil ? 0.2 : 0.3) { pending.strips.removeAll { $0 == strip } }
        }

        if let circle = pending.circle, let turn = circle.turn {
            if settings.circles.contains(turn) {
                phase = .circle(turn, id: pending.id, circle)
                onEvent(.triggerMoved(.circle(turn), circle.progress))
            } else {
                phase = .blocked
            }
            return
        }

        let moved = hypot(point.x - pending.start.x, (point.y - pending.start.y) * Pad.aspect)
        let resting = time - pending.time > 1 && moved < 0.02 && (pending.circle?.path ?? 0) < 0.05
        phase = resting || (pending.strips.isEmpty && pending.circle == nil) ? .blocked : .pending(pending)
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

/// Parmağın gidiş yönündeki dönüşü biriktirir. Merkeze bakmadığı için
/// yamuk çizilen daire de sayılır; bir tam tur 360 derece dönüştür.
struct CircleTracker {
    private(set) var path: CGFloat = 0
    private(set) var failed = false
    /// Radyan, saat yönü artı.
    private(set) var turned: CGFloat = 0
    private var peak: CGFloat = 0
    private var last: CGPoint
    private var heading: CGFloat?
    private var bounds: CGRect

    init(start: CGPoint) {
        last = start
        bounds = CGRect(origin: start, size: .zero)
    }

    /// Yarım turu geçip yönü belli olduysa.
    var turn: Turn? {
        guard abs(turned) > 3.5, min(bounds.width, bounds.height) > 0.06 else { return nil }
        return turned > 0 ? .clockwise : .counterclockwise
    }

    /// İnsan eli turu tam kapatmaz; yaklaşık 300 derece yeter.
    var progress: Double { min(1, Double(abs(turned)) / (2 * .pi * 0.85)) }

    mutating func add(_ point: CGPoint) {
        let dx = point.x - last.x
        let dy = point.y - last.y
        let step = hypot(dx, dy)
        guard step >= 0.016 else { return } // ≈2 mm: sensör titremesi yönü bozmasın
        path += step
        last = point
        bounds = bounds.union(CGRect(origin: point, size: .zero))

        let now = atan2(dy, dx)
        if let heading {
            let change = remainder(now - heading, 2 * .pi)
            // Keskin geri dönüş daire değil, ileri geri harekettir.
            if abs(change) > 1.75 { failed = true }
            turned += change
        }
        heading = now
        if abs(turned) > abs(peak) { peak = turned }
        if abs(peak) - abs(turned) > 0.9 { failed = true } // ters yöne döndü
        if path > 0.5, abs(turned) < 1.5 { failed = true } // düz gidiyor
    }
}
