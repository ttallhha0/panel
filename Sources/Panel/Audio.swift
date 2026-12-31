import AudioToolbox
import CoreAudio

/// Varsayılan ses çıkışı üzerinde ince bir sarmalayıcı.
enum Audio {
    static var volume: Float? {
        get { read(kAudioHardwareServiceDeviceProperty_VirtualMainVolume) }
        set { if let newValue { write(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, newValue) } }
    }

    static var muted: Bool {
        get { (read(kAudioDevicePropertyMute) as UInt32?) == 1 }
        set { write(kAudioDevicePropertyMute, UInt32(newValue ? 1 : 0)) }
    }

    private static var output: AudioObjectID? {
        let id: AudioObjectID? = read(
            kAudioHardwarePropertyDefaultOutputDevice, of: AudioObjectID(kAudioObjectSystemObject),
            scope: kAudioObjectPropertyScopeGlobal
        )
        return id == kAudioObjectUnknown ? nil : id
    }

    private static func read<T: Numeric & BitwiseCopyable>(_ selector: AudioObjectPropertySelector) -> T? {
        output.flatMap { read(selector, of: $0, scope: kAudioObjectPropertyScopeOutput) }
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

    private static func write<T: Numeric & BitwiseCopyable>(_ selector: AudioObjectPropertySelector, _ value: T) {
        guard let device = output else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain
        )
        var settable: DarwinBoolean = false
        guard AudioObjectHasProperty(device, &address),
              AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue
        else { return }
        var value = value
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }
}
