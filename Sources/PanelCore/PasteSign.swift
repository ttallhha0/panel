/// Panodan bir okumanın ⌘V olup olmadığını tuşların zamanından anlar. Zamanlar saniye, hepsi aynı saatten.
public struct PasteSign: Equatable, Sendable {
    public var time: Double
    /// Son tuşa ve son ⌘ ⇧ ⌃ ⌥ değişikliğine basılan an.
    public var key: Double
    public var modifier: Double
    public var commandDown: Bool

    public init(time: Double, key: Double, modifier: Double, commandDown: Bool) {
        self.time = time
        self.key = key
        self.modifier = modifier
        self.commandDown = commandDown
    }

    /// - placed: Fotoğrafın panoya konduğu an. Ekran görüntüsünü alan ⇧⌘3 yapıştırma sayılmasın.
    /// - activated: Son uygulama değişimi. ⌘⇥ ile gelinen uygulama panoya kendiliğinden bakabilir.
    public func isPaste(placed: Double, activated: Double) -> Bool {
        key > placed && time - key < 0.3 && (commandDown || time - modifier < 0.3) && abs(time - activated) > 0.5
    }
}
