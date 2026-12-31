import CoreGraphics
import Foundation
import Testing
@testable import PanelCore

/// Sentetik parmaklarla motoru süren küçük yardımcı. 100 Hz, gerçek trackpad gibi.
private final class Rig {
    let engine = GestureEngine()
    var events: [GestureEngine.Event] = []
    var time = 0.0

    init() { engine.onEvent = { [unowned self] in events.append($0) } }

    func frame(_ points: [CGPoint]) {
        time += 0.01
        engine.process(points.enumerated().map { Contact(id: $0.offset, position: $0.element) }, at: time)
    }

    func drag(_ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), steps: Int = 50) {
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            frame([CGPoint(x: a.0 + (b.0 - a.0) * t, y: a.1 + (b.1 - a.1) * t)])
        }
    }

    func lift() { frame([]) }

    var levelTotal: CGFloat {
        events.reduce(0) { if case .levelMoved(_, let d) = $1 { $0 + d } else { $0 } }
    }
    var fired: [SwipeAction] {
        events.compactMap { if case .actionFired(let a) = $0 { a } else { nil } }
    }
}

@Suite("Yan şeritler") struct LevelTests {
    @Test func leftIsBrightnessRightIsVolume() {
        let rig = Rig()
        rig.drag((0.02, 0.8), (0.02, 0.3))
        rig.lift()
        #expect(rig.events.first == .levelBegan(.brightness))
        #expect(rig.events.last == .levelEnded(.brightness))
        #expect(rig.levelTotal > 0.4 && rig.levelTotal < 0.5)

        rig.events = []
        rig.drag((0.98, 0.3), (0.98, 0.6))
        rig.lift()
        #expect(rig.events.first == .levelBegan(.volume))
        #expect(rig.levelTotal < -0.2)
    }

    @Test func eachSideHasItsOwnSensitivity() {
        let rig = Rig()
        rig.engine.settings.sensitivity = [.brightness: 0.5, .volume: 2]
        rig.drag((0.02, 0.8), (0.02, 0.3))
        rig.lift()
        let slow = rig.levelTotal
        rig.events = []
        rig.drag((0.98, 0.8), (0.98, 0.3))
        rig.lift()
        #expect(abs(rig.levelTotal / slow - 4) < 0.01)
    }

    @Test func restingFingerDoesNotFlicker() {
        let rig = Rig()
        rig.drag((0.02, 0.8), (0.02, 0.5))
        rig.events = []
        for i in 0..<300 { rig.frame([CGPoint(x: 0.02, y: 0.5 + (i % 2 == 0 ? 0.0015 : -0.0015))]) }
        #expect(rig.events.isEmpty)
    }

    @Test func ordinaryUseIsIgnored() {
        let rig = Rig()
        rig.drag((0.5, 0.8), (0.5, 0.2)) // ortada dikey
        rig.lift()
        rig.drag((0.5, 0.5), (0.01, 0.5)) // kenara varan
        rig.lift()
        rig.drag((0.02, 0.5), (0.4, 0.45)) // kenardan içeri
        rig.lift()
        for i in 0..<30 { // iki parmakla sayfa kaydırma
            let y = 0.8 - CGFloat(i) * 0.015
            rig.frame([CGPoint(x: 0.02, y: y), CGPoint(x: 0.2, y: y)])
        }
        rig.lift()
        rig.engine.isTyping = { true }
        rig.drag((0.02, 0.8), (0.02, 0.3))
        rig.lift()
        #expect(rig.events.isEmpty)
    }

    @Test func disabledSideIsIgnored() {
        let rig = Rig()
        rig.engine.settings.levels = [.volume]
        rig.drag((0.02, 0.8), (0.02, 0.3))
        rig.lift()
        #expect(rig.events.isEmpty)
    }
}

@Suite("Alt şerit") struct ActionTests {
    @Test func fullSwipesFireOnRelease() {
        let rig = Rig()
        rig.drag((0.1, 0.97), (0.9, 0.96))
        #expect(rig.fired.isEmpty) // parmak kalkmadan hiçbir şey olmaz
        rig.lift()
        #expect(rig.fired == [.quitApps])

        rig.events = []
        rig.drag((0.9, 0.97), (0.1, 0.96))
        rig.lift()
        #expect(rig.fired == [.shutDown])
    }

    @Test func swipeFromTheVeryCornerWorks() {
        let rig = Rig()
        rig.drag((0.01, 0.98), (0.85, 0.97))
        rig.lift()
        rig.drag((0.99, 0.98), (0.15, 0.97))
        rig.lift()
        #expect(rig.fired == [.quitApps, .shutDown])
    }

    @Test func cornerSwipeUpStillAdjustsTheLevel() {
        let rig = Rig()
        rig.drag((0.02, 0.98), (0.02, 0.5))
        rig.lift()
        #expect(rig.events.first == .levelBegan(.brightness))
        #expect(rig.fired.isEmpty)
    }

    @Test func incompleteSwipeIsCancelled() {
        let rig = Rig()
        rig.drag((0.9, 0.97), (0.4, 0.97))
        rig.lift()
        #expect(rig.fired.isEmpty)
        #expect(rig.events.last == .actionCancelled(.shutDown))
    }

    @Test func slidingBackPullingUpOrASecondFingerCancels() {
        let rig = Rig()
        rig.drag((0.9, 0.97), (0.1, 0.97))
        rig.drag((0.1, 0.97), (0.6, 0.97))
        rig.lift()

        rig.drag((0.9, 0.97), (0.1, 0.97))
        rig.drag((0.1, 0.97), (0.1, 0.6))
        rig.lift()

        rig.drag((0.9, 0.97), (0.1, 0.97))
        rig.frame([CGPoint(x: 0.1, y: 0.97), CGPoint(x: 0.4, y: 0.5)])
        rig.lift()

        #expect(rig.fired.isEmpty)
        #expect(rig.events.filter { $0 == .actionCancelled(.shutDown) }.count == 3)
    }

    @Test func lostConnectionNeverFires() {
        let rig = Rig()
        rig.drag((0.9, 0.97), (0.1, 0.97))
        rig.engine.cancel()
        rig.lift()
        #expect(rig.fired.isEmpty)
        #expect(rig.events.last == .actionCancelled(.shutDown))
    }

    @Test func otherMovesNearTheBottomAreIgnored() {
        let rig = Rig()
        rig.drag((0.5, 0.97), (0.99, 0.97)) // ortadan başlayan
        rig.lift()
        rig.drag((0.1, 0.8), (0.9, 0.8)) // şeridin üstünde
        rig.lift()
        rig.drag((0.1, 0.97), (0.7, 0.4)) // çapraz imleç hareketi
        rig.lift()
        rig.drag((0.3, 0.97), (0.01, 0.97)) // ters yön
        rig.lift()
        rig.drag((0.1, 0.97), (0.2, 0.97)) // kısa
        rig.lift()
        for _ in 0..<200 { rig.frame([CGPoint(x: 0.2, y: 0.97)]) } // dinlenen başparmak
        rig.drag((0.2, 0.97), (0.95, 0.97))
        rig.lift()
        #expect(rig.events.isEmpty)
    }

    @Test func disabledActionIsIgnored() {
        let rig = Rig()
        rig.engine.settings.actions = [.quitApps]
        rig.drag((0.9, 0.97), (0.1, 0.97))
        rig.lift()
        #expect(rig.events.isEmpty)
    }
}

@Suite("Ayarlar") struct ConfigTests {
    @Test func survivesRoundTripAndOldOrBrokenData() throws {
        var config = PanelConfig()
        config.volumeSensitivity = 2
        config.shutDownEnabled = false
        #expect(try JSONDecoder().decode(PanelConfig.self, from: JSONEncoder().encode(config)) == config)

        let old = Data(#"{"summonFingers":5,"theme":"ice","volumeEnabled":"evet","brightnessSensitivity":0.8}"#.utf8)
        let loaded = try JSONDecoder().decode(PanelConfig.self, from: old)
        #expect(loaded.brightnessSensitivity == 0.8)
        #expect(loaded.volumeEnabled)
    }
}
