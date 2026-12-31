import AudioToolbox
import CoreAudio
import Foundation

/// Varsayılan ses çıkışı ve mikrofonu üzerinde ince bir sarmalayıcı.
enum Audio {
    static var volume: Float? {
        get { read(volumeKey, .output) }
        set { if let newValue { write(volumeKey, .output, newValue) } }
    }

    static var muted: Bool {
        get { (read(kAudioDevicePropertyMute, .output) as UInt32?) == 1 }
        set { write(kAudioDevicePropertyMute, .output, UInt32(newValue ? 1 : 0)) }
    }

    static var micMuted: Bool? {
        if let muted: UInt32 = read(kAudioDevicePropertyMute, .input) { return muted == 1 }
        return (read(volumeKey, .input) as Float?).map { $0 <= 0.001 }
    }

    /// Mikrofonun sessize alma anahtarı yoksa giriş seviyesi sıfırlanır, açarken geri verilir.
    static func setMicMuted(_ muted: Bool) -> Bool {
        if write(kAudioDevicePropertyMute, .input, UInt32(muted ? 1 : 0)) { return true }
        guard let current: Float = read(volumeKey, .input) else { return false }
        if muted, current > 0.001 { UserDefaults.standard.set(current, forKey: "micVolume") }
        let stored = UserDefaults.standard.float(forKey: "micVolume")
        return write(volumeKey, .input, muted ? Float(0) : (stored > 0 ? stored : 0.7))
    }

    // MARK: -

    private enum Side {
        case output, input
        var scope: AudioObjectPropertyScope { self == .output ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeInput }
        var device: AudioObjectID? {
            let key = self == .output ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice
            let id: AudioObjectID? = Audio.read(key, of: AudioObjectID(kAudioObjectSystemObject), scope: kAudioObjectPropertyScopeGlobal)
            return id == kAudioObjectUnknown ? nil : id
        }
    }

    private static let volumeKey = kAudioHardwareServiceDeviceProperty_VirtualMainVolume

    private static func read<T: Numeric & BitwiseCopyable>(_ selector: AudioObjectPropertySelector, _ side: Side) -> T? {
        side.device.flatMap { read(selector, of: $0, scope: side.scope) }
    }

    private static func read<T: Numeric & BitwiseCopyable>(
        _ selector: AudioObjectPropertySelector, of device: AudioObjectID, scope: AudioObjectPropertyScope
    ) -> T? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var value: T = 0
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    @discardableResult
    private static func write<T: Numeric & BitwiseCopyable>(
        _ selector: AudioObjectPropertySelector, _ side: Side, _ value: T
    ) -> Bool {
        guard let device = side.device else { return false }
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: side.scope, mElement: kAudioObjectPropertyElementMain)
        var settable: DarwinBoolean = false
        guard AudioObjectHasProperty(device, &address),
              AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue
        else { return false }
        var value = value
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }
}
