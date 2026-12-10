import Carbon.HIToolbox
import Foundation

/// Globale Tastenkürzel ⌃⌥1…6 für die Presets (Carbon, keine Bedienungshilfen-Freigabe nötig).
final class Hotkeys {
    nonisolated(unsafe) private static var handlers: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef?] = []
    private var installed = false

    private static let digitKeyCodes: [UInt32] = [
        UInt32(kVK_ANSI_1), UInt32(kVK_ANSI_2), UInt32(kVK_ANSI_3),
        UInt32(kVK_ANSI_4), UInt32(kVK_ANSI_5), UInt32(kVK_ANSI_6),
    ]

    func registerPresetKeys(_ action: @escaping (Int) -> Void) {
        installHandler()
        for (i, code) in Self.digitKeyCodes.enumerated() {
            let id = UInt32(i + 1)
            Self.handlers[id] = { action(i) }
            var ref: EventHotKeyRef?
            RegisterEventHotKey(code, UInt32(controlKey | optionKey),
                                EventHotKeyID(signature: OSType(0x4C47524D) /* 'LGRM' */, id: id),
                                GetApplicationEventTarget(), 0, &ref)
            refs.append(ref)
        }
    }

    private func installHandler() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            DispatchQueue.main.async { Hotkeys.handlers[hk.id]?() }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
