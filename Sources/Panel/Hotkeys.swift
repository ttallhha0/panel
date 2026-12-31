import AppKit
import Carbon.HIToolbox
import PanelCore
import SwiftUI

/// Hangi uygulama öndeyse çalışan kısayollar. Carbon'un bu parçası izin istemez ve
/// tuş basılmadıkça hiç işlemci kullanmaz.
@MainActor
final class Hotkeys {
    static let shared = Hotkeys()

    private var registered: [EventHotKeyRef] = []
    private var actions: [UInt32: () -> Void] = [:]
    private var handler: EventHandlerRef?

    func set(_ shortcuts: [(Shortcut, () -> Void)]) {
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
        actions = [:]
        install()
        for (index, (shortcut, action)) in shortcuts.enumerated() {
            var reference: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x504E_4C31, id: UInt32(index)) // 'PNL1'
            guard RegisterEventHotKey(UInt32(shortcut.key), shortcut.modifiers.carbon, id, GetApplicationEventTarget(), 0, &reference) == noErr,
                  let reference
            else { continue }
            registered.append(reference)
            actions[id.id] = action
        }
    }

    private func install() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &id
            )
            MainActor.assumeIsolated { Hotkeys.shared.actions[id.id]?() }
            return noErr
        }, 1, &type, nil, &handler)
    }

    /// macOS'in kendisinin kullandığı (Spotlight, ekran görüntüsü…) kısayollar bize hiç ulaşmaz.
    static func isUsedBySystem(_ shortcut: Shortcut) -> Bool {
        if isUnlisted(shortcut) { return true }
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return keys.contains { key in
            (key[kHISymbolicHotKeyEnabled] as? Bool) == true
                && (key[kHISymbolicHotKeyCode] as? Int) == Int(shortcut.key)
                && (key[kHISymbolicHotKeyModifiers] as? Int) == Int(shortcut.modifiers.carbon)
        }
    }
}

private extension Hotkeys {
    /// macOS'in listesinde olmayan ama onun olan tuşlar: kilitle, oturumu kapat, zorla çıkış.
    static func isUnlisted(_ shortcut: Shortcut) -> Bool {
        if Int(shortcut.key) == kVK_Escape { return shortcut.modifiers.isSuperset(of: [.command, .option]) }
        return shortcut.key == KeyLayout.key(for: "q") && [[.control, .command], [.shift, .command], [.option, .shift, .command]].contains(shortcut.modifiers)
    }
}

extension Shortcut.Modifiers {
    var carbon: UInt32 {
        var value = 0
        if contains(.command) { value |= cmdKey }
        if contains(.option) { value |= optionKey }
        if contains(.control) { value |= controlKey }
        if contains(.shift) { value |= shiftKey }
        return UInt32(value)
    }

    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.command) { insert(.command) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.shift) { insert(.shift) }
    }
}

extension Shortcut {
    var title: String {
        let name = KeyLayout.name(of: key)
        return modifiers.symbols + (name.count > 2 ? " " : "") + name
    }
}

/// Tuş kodlarını kullanıcının klavye düzenindeki harflere çevirir.
enum KeyLayout {
    private static let special: [Int: String] = [
        kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
        kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    static func name(of key: UInt16) -> String {
        if Int(key) == kVK_Space { return t("Boşluk", "Space") }
        return special[Int(key)] ?? character(for: key)?.uppercased(with: Localization.shared.language.locale) ?? "?"
    }

    static func key(for character: String) -> UInt16? { (0..<UInt16(127)).first { self.character(for: $0) == character } }

    private static func character(for key: UInt16) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var dead: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes in
            UCKeyTranslate(
                bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress, key, UInt16(kUCKeyActionDisplay), 0,
                UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &characters
            )
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: characters, count: length)
        return text.unicodeScalars.allSatisfy { $0.value > 32 } ? text : nil
    }
}

/// Yeni kısayolun tuşlarını bekler. Durumu görünüm değil bu nesne tutar: panel kayıt sürerken
/// kapansa da kayıt biter. Bitmezse Panel'in kısayolları susmuş, dinleyici açık kalırdı.
@MainActor
@Observable
final class ShortcutRecorder {
    enum Field: Equatable { case search, clipboard, hotkey(UUID) }

    private(set) var field: Field?
    fileprivate(set) var warning: String?
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var observer: NSObjectProtocol?

    func start(_ field: Field, _ handle: @escaping (NSEvent) -> Void) {
        stop()
        self.field = field
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event)
            return nil
        }
        observer = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }
        onChange()
    }

    func stop() {
        guard field != nil else { return }
        field = nil
        warning = nil
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
        onChange()
    }
}

/// Tıkla, tuşlara bas. Kaydederken Panel'in kendi kısayolları susar ki onlar da seçilebilsin.
struct ShortcutField: View {
    let field: ShortcutRecorder.Field
    @Binding var shortcut: Shortcut?
    let taken: Set<Shortcut>
    let recorder: ShortcutRecorder

    private var isRecording: Bool { recorder.field == field }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(t("Kısayol", "Shortcut"))
                Spacer()
                Button { isRecording ? recorder.stop() : recorder.start(field, record) } label: {
                    Text(isRecording ? t("Tuşlara bas…", "Press keys…") : shortcut?.title ?? t("Kısayol seç", "Choose shortcut"))
                        .font(.system(size: 13, weight: .medium))
                        .frame(minWidth: 96)
                }
                .accessibilityLabel(isRecording ? t("Kısayol: tuşlara bas", "Shortcut: press keys") : t("Kısayol: \(shortcut?.title ?? "seçilmedi")", "Shortcut: \(shortcut?.title ?? "not chosen")"))
                if shortcut != nil, !isRecording {
                    Button { shortcut = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(t("Kısayolu kaldır", "Remove shortcut"))
                }
            }
            if isRecording {
                if let warning = recorder.warning {
                    Text(warning).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                } else {
                    // Başkasının aldığı tuşlar bize hiç ulaşmaz, o yüzden basılınca uyarılamaz.
                    Hint(t("Basınca burada bir şey değişmiyorsa o tuşları macOS veya başka bir uygulama kullanıyor.", "If nothing changes here when you press keys, macOS or another app already uses them."))
                }
            }
        }
    }

    private func record(_ event: NSEvent) {
        let new = Shortcut(key: event.keyCode, Shortcut.Modifiers(event.modifierFlags))
        if new.key == UInt16(kVK_Escape), new.modifiers.isEmpty { return recorder.stop() }
        if taken.contains(new) {
            recorder.warning = t("\(new.title) Panel'de başka bir işe bağlı.", "Panel already uses \(new.title) for something else.")
        } else if let problem = new.problem {
            recorder.warning = switch problem {
            case .needsModifier: t("⌘, ⌃ veya ⌥ ile birlikte bas.", "Use it with ⌘, ⌃ or ⌥.")
            case .usedByApps: t("\(new.title) uygulamaların içinde kullanılıyor. ⇧, ⌃ veya ⌥ de ekle.", "Apps use \(new.title) themselves. Add ⇧, ⌃ or ⌥.")
            case .typesCharacter: t("\(new.title) yazarken karakter çıkarır. ⌃ veya ⌘ de ekle.", "\(new.title) types a character. Add ⌃ or ⌘.")
            }
        } else if Hotkeys.isUsedBySystem(new) {
            recorder.warning = t("\(new.title) macOS'e ait. Başka bir kısayol seç.", "macOS uses \(new.title). Choose another shortcut.")
        } else {
            shortcut = new
            recorder.stop()
        }
    }
}
