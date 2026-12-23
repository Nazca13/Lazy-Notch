import Carbon
import Foundation

/// System-wide shortcuts through Carbon hot keys: no Accessibility permission needed on macOS 12.
final class HotKeyCenter {
    struct Binding {
        let keyCode: UInt32
        let modifiers: UInt32
        let action: () -> Void
    }

    static let shared = HotKeyCenter()

    /// ⌃⌥ for every LazyNotch shortcut, so they rarely clash with other apps.
    static let modifiers = UInt32(controlKey | optionKey)

    private var refs: [EventHotKeyRef] = []
    private var actions: [UInt32: () -> Void] = [:]
    private var handler: EventHandlerRef?

    func register(_ bindings: [Binding]) {
        unregisterAll()
        installHandlerIfNeeded()
        for (index, binding) in bindings.enumerated() {
            let id = UInt32(index + 1)
            let hotKeyID = EventHotKeyID(signature: OSType(0x4C4E_4F54), id: id) // "LNOT"
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(binding.keyCode, binding.modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref = ref {
                refs.append(ref)
                actions[id] = binding.action
            } else {
                NSLog("LazyNotch: shortcut %u is taken by another app (status %d)", binding.keyCode, status)
            }
        }
    }

    func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        actions.removeAll()
    }

    private func installHandlerIfNeeded() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID
            )
            guard status == noErr else { return status }
            DispatchQueue.main.async { HotKeyCenter.shared.actions[hotKeyID.id]?() }
            return noErr
        }, 1, &spec, nil, &handler)
    }
}
