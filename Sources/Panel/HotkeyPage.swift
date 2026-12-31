import PanelCore
import SwiftUI

/// Araçlar'daki listede bir kısayol.
struct HotkeyRow: View {
    let hotkey: Hotkey
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ActionIcon(action: hotkey.action, size: 13).frame(width: 22)
                Text(hotkey.action.title).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 8)
                Text(hotkey.shortcut?.title ?? t("tuş seçilmedi", "no keys")).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .opacity(hotkey.isReady ? 1 : 0.6)
            .padding(.horizontal, 6)
            .frame(height: 28)
            .background(.primary.opacity(hovering ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Bir kısayolun tuşları ve yapacağı iş.
struct HotkeyPage: View {
    @Bindable var model: AppModel
    let id: UUID
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(title: t("Klavye kısayolu", "Keyboard shortcut"), back: back) {
                Button(t("Sil", "Delete"), role: .destructive) {
                    back()
                    model.tools.hotkeys.removeAll { $0.id == id }
                }
                .controlSize(.small)
            }
            if let index = model.tools.hotkeys.firstIndex(where: { $0.id == id }) {
                let hotkey = model.tools.hotkeys[index]
                ShortcutField(
                    field: .hotkey(id), shortcut: binding(\.shortcut, hotkey.shortcut),
                    taken: model.tools.usedShortcuts(except: hotkey.shortcut), recorder: model.recorder
                )
                .modifier(CardStyle())
                ActionEditor(model: model, title: t("Basınca", "When pressed"), symbol: "keyboard", action: binding(\.action, hotkey.action))
            }
            Hint(t("Hangi uygulamada olursan ol çalışır ve o tuşları uygulamalardan alır. ⌃⌥ ile başlayanları uygulamalar pek kullanmaz.",
                   "Works in every app and takes those keys away from apps. Apps rarely use keys that start with ⌃⌥."))
        }
    }

    /// Sıra değişse ya da öğe silinse de doğru kısayola yazar.
    private func binding<T>(_ path: WritableKeyPath<Hotkey, T>, _ current: T) -> Binding<T> {
        Binding(
            get: { model.tools.hotkeys.first { $0.id == id }?[keyPath: path] ?? current },
            set: { new in
                guard let index = model.tools.hotkeys.firstIndex(where: { $0.id == id }) else { return }
                model.tools.hotkeys[index][keyPath: path] = new
            }
        )
    }
}
