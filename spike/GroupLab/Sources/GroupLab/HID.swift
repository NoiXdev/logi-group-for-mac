import Foundation
import IOKit.hid

/// Beobachtet die HID-Ereignisse der Logi-Group-Freisprecheinheit (046d:0882)
/// und kann ihre Telefonie-LEDs (Off-Hook, Mute, Ring, Hold) setzen.
final class SpeakerphoneHID {
    static let vendor = 0x046d
    static let product = 0x0882

    // Usage Pages / Usages (HID Usage Tables)
    static let pageTelephony = 0x0B
    static let pageConsumer = 0x0C
    static let pageLED = 0x08
    enum LED: Int, CaseIterable {
        case mute = 0x09, offHook = 0x17, ring = 0x18, hold = 0x20
        var name: String {
            switch self { case .mute: "Mute"; case .offHook: "Gespräch (Off-Hook)"; case .ring: "Klingeln"; case .hold: "Halten" }
        }
    }

    var onEvent: ((String) -> Void)?
    var onConnection: ((Bool) -> Void)?

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var device: IOHIDDevice?

    func start() {
        let match: [String: Any] = [kIOHIDVendorIDKey: Self.vendor, kIOHIDProductIDKey: Self.product]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()

        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, dev in
            let me = Unmanaged<SpeakerphoneHID>.fromOpaque(ctx!).takeUnretainedValue()
            // Mehrere HID-Collections → mehrere Einträge; wir nehmen das Gerät mit Telefonie-Elementen.
            if me.device == nil || me.hasTelephony(dev) { me.device = dev }
            me.onConnection?(true)
            me.onEvent?("Gerät verbunden: \(me.describe(dev))")
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, dev in
            let me = Unmanaged<SpeakerphoneHID>.fromOpaque(ctx!).takeUnretainedValue()
            if me.device == dev { me.device = nil; me.onConnection?(false) }
            me.onEvent?("Gerät getrennt")
        }, ctx)
        IOHIDManagerRegisterInputValueCallback(manager, { ctx, _, _, value in
            let me = Unmanaged<SpeakerphoneHID>.fromOpaque(ctx!).takeUnretainedValue()
            me.handle(value)
        }, ctx)

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let r = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        onEvent?(r == kIOReturnSuccess
                 ? "HID-Manager geöffnet"
                 : String(format: "HID-Manager konnte nicht öffnen: 0x%08x (evtl. Eingabeüberwachung erlauben)", r))
    }

    private func handle(_ value: IOHIDValue) {
        let el = IOHIDValueGetElement(value)
        let page = Int(IOHIDElementGetUsagePage(el))
        let usage = Int(IOHIDElementGetUsage(el))
        let v = IOHIDValueGetIntegerValue(value)
        // Vendor-Pages und Padding sind laut; nur Telefonie/Consumer ausführlich, Rest knapp.
        if usage == 0 || usage == 0xffffffff { return }
        onEvent?(String(format: "Taste/Wert: %@ (page 0x%02X, usage 0x%02X) = %ld",
                        Self.name(page: page, usage: usage), page, usage, v))
    }

    func setLED(_ led: LED, on: Bool) {
        guard let dev = device else { onEvent?("Kein Gerät für LED"); return }
        guard let els = IOHIDDeviceCopyMatchingElements(dev, [
            kIOHIDElementUsagePageKey: Self.pageLED, kIOHIDElementUsageKey: led.rawValue,
        ] as CFDictionary, IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement], !els.isEmpty else {
            onEvent?("LED \(led.name) nicht gefunden"); return
        }
        for el in els where IOHIDElementGetType(el) == kIOHIDElementTypeOutput {
            let val = IOHIDValueCreateWithIntegerValue(kCFAllocatorDefault, el, mach_absolute_time(), on ? 1 : 0)
            let r = IOHIDDeviceSetValue(dev, el, val)
            onEvent?(String(format: "LED %@ → %@ (0x%08x)", led.name, on ? "an" : "aus", r))
        }
    }

    private func hasTelephony(_ dev: IOHIDDevice) -> Bool {
        let els = IOHIDDeviceCopyMatchingElements(dev, [kIOHIDElementUsagePageKey: Self.pageTelephony] as CFDictionary,
                                                  IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement]
        return !(els ?? []).isEmpty
    }

    private func describe(_ dev: IOHIDDevice) -> String {
        let name = IOHIDDeviceGetProperty(dev, kIOHIDProductKey as CFString) as? String ?? "?"
        let page = IOHIDDeviceGetProperty(dev, kIOHIDPrimaryUsagePageKey as CFString) as? Int ?? 0
        return "\(name), primäre Usage-Page 0x\(String(page, radix: 16))"
    }

    static func name(page: Int, usage: Int) -> String {
        switch (page, usage) {
        case (0x0B, 0x20): return "Hook Switch (Abheben)"
        case (0x0B, 0x21): return "Flash"
        case (0x0B, 0x24): return "Redial"
        case (0x0B, 0x2A): return "Line"
        case (0x0B, 0x2B): return "Speaker Phone"
        case (0x0B, 0x2F): return "PHONE MUTE"
        case (0x0B, 0x97): return "Line Busy Tone"
        case (0x0B, 0x07): return "Programmable Button"
        case (0x0B, _): return "Telefonie"
        case (0x0C, 0xE9): return "Lauter"
        case (0x0C, 0xEA): return "Leiser"
        case (0x0C, _): return "Consumer"
        case (0x09, _): return "Button \(usage)"
        default: return page >= 0xFF00 ? "Logitech-intern" : "Sonstiges"
        }
    }
}
