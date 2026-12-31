import Foundation

/// Üst şeritteki yolu süreye çevirir.
public enum Seek {
    /// Trackpad'i boydan boya geçmek kaç saniye sarar. Şarkıda ince ayar,
    /// filmde büyük adım gerektiği için içeriğin uzunluğuna göre değişir.
    public static func span(duration: Double) -> Double { min(600, max(60, duration * 0.25)) }

    public static func target(from origin: Double, travel: Double, duration: Double) -> Double {
        // Sonuna kadar sarmak sıradaki parçaya atlamasın.
        min(max(0, duration - 2), max(0, origin + travel * span(duration: duration)))
    }

    /// 4:05 veya 1:02:09
    public static func clock(_ seconds: Double) -> String {
        let s = Int(max(0, seconds).rounded())
        let tail = String(format: "%02d", s % 60)
        return s >= 3600 ? "\(s / 3600):\(String(format: "%02d", s / 60 % 60)):\(tail)" : "\(s / 60):\(tail)"
    }
}
