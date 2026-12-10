import Foundation
import IOKit.hid

/// HID-Anbindung der Logi Group Speakerphone (046d:0882): Mute-Taste lesen, Telefonie-LEDs setzen.
final class Speakerphone {
    static let vendorID = 0x046d
    static let productID = 0x0882
    private static let pageTelephony: UInt32 = 0x0B
    private static let usagePhoneMute: UInt32 = 0x2F
    private static let pageLED: UInt32 = 0x08
    private static let usageLEDMute: UInt32 = 0x09
    private static let usageLEDOffHook: UInt32 = 0x17

    var onMutePressed: () -> Void = {}
    var onConnectionChange: (Bool) -> Void = { _ in }

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var device: IOHIDDevice?
    private var lastPress = Date.distantPast
    private var leds = (offHook: false, mute: false)

    var isConnected: Bool { device != nil }

    func start() {
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: Self.vendorID, kIOHIDProductIDKey: Self.productID] as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, dev in
            let me = Unmanaged<Speakerphone>.fromOpaque(ctx!).takeUnretainedValue()
            guard me.hasTelephony(dev) else { return }
            me.device = dev
            me.applyLEDs()
            me.onConnectionChange(true)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, dev in
            let me = Unmanaged<Speakerphone>.fromOpaque(ctx!).takeUnretainedValue()
            guard me.device == dev else { return }
            me.device = nil
            me.onConnectionChange(false)
        }, ctx)
        IOHIDManagerRegisterInputValueCallback(manager, { ctx, _, _, value in
            Unmanaged<Speakerphone>.fromOpaque(ctx!).takeUnretainedValue().handle(value)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    func setLEDs(offHook: Bool, mute: Bool) {
        guard leds != (offHook, mute) else { return }
        leds = (offHook, mute)
        applyLEDs()
    }

    private func handle(_ value: IOHIDValue) {
        let el = IOHIDValueGetElement(value)
        guard IOHIDElementGetUsagePage(el) == Self.pageTelephony,
              IOHIDElementGetUsage(el) == Self.usagePhoneMute,
              IOHIDValueGetIntegerValue(value) == 1 else { return }
        // Entprellen: manche Geräte melden einen Druck doppelt.
        guard Date().timeIntervalSince(lastPress) > 0.25 else { return }
        lastPress = Date()
        onMutePressed()
    }

    private func applyLEDs() {
        set(led: Self.usageLEDOffHook, on: leds.offHook)
        set(led: Self.usageLEDMute, on: leds.mute)
    }

    private func set(led usage: UInt32, on: Bool) {
        guard let dev = device,
              let els = IOHIDDeviceCopyMatchingElements(dev, [kIOHIDElementUsagePageKey: Self.pageLED, kIOHIDElementUsageKey: usage] as CFDictionary,
                                                        IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement] else { return }
        for el in els where IOHIDElementGetType(el) == kIOHIDElementTypeOutput {
            IOHIDDeviceSetValue(dev, el, IOHIDValueCreateWithIntegerValue(kCFAllocatorDefault, el, mach_absolute_time(), on ? 1 : 0))
        }
    }

    private func hasTelephony(_ dev: IOHIDDevice) -> Bool {
        let els = IOHIDDeviceCopyMatchingElements(dev, [kIOHIDElementUsagePageKey: Self.pageTelephony] as CFDictionary,
                                                  IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement]
        return !(els ?? []).isEmpty
    }
}
