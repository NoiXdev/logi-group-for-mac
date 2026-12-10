import Foundation
import Testing
@testable import LogiGroupCore

@Suite struct UVCTests {
    @Test func encodesAbsolutePositionLittleEndian() {
        #expect(UVC.encodeAbsolute(pan: 2880, tilt: -2560) == [0x40, 0x0b, 0x00, 0xf6])
    }
    @Test func decodesAbsolutePosition() {
        #expect(UVC.decodeAbsolute([0x40, 0x0b, 0x00, 0xf6]) == UVC.PanTilt(pan: 2880, tilt: -2560))
        #expect(UVC.decodeAbsolute([0x01]) == nil)
    }
    @Test func zoomRoundTrip() {
        #expect(UVC.encodeZoom(400) == [0x90, 0x01])
        #expect(UVC.decodeZoom([0x90, 0x01]) == 400)
        #expect(UVC.decodeZoom([]) == nil)
    }
}

@Suite struct CameraPositionTests {
    @Test func clampsToCameraRanges() {
        let p = CameraPosition(pan: 9000, tilt: -9000, zoom: 50).clamped()
        #expect(p == CameraPosition(pan: 5760, tilt: -2560, zoom: 100))
        #expect(CameraPosition(pan: -9000, tilt: 9000, zoom: 5000).clamped() == CameraPosition(pan: -5760, tilt: 1920, zoom: 1000))
    }
}

@Suite struct PositionTrackerTests {
    @Test func stepsBySpeed() {
        var t = PositionTracker(position: CameraPosition(pan: 0, tilt: 0, zoom: 100))
        #expect(t.step(panDir: 1, tiltDir: -1, speed: 3) == CameraPosition(pan: 120, tilt: -120, zoom: 100))
    }
    @Test func staysAtLimitWhenHeld() {
        var t = PositionTracker(position: CameraPosition(pan: 5700, tilt: 0, zoom: 100))
        _ = t.step(panDir: 1, tiltDir: 0, speed: 10)
        #expect(t.step(panDir: 1, tiltDir: 0, speed: 10).pan == 5760)
    }
    @Test func clampsSpeed() {
        var t = PositionTracker(position: CameraPosition(pan: 0, tilt: 0, zoom: 100))
        #expect(t.step(panDir: 1, tiltDir: 0, speed: 99).pan == 400)
    }
}

@Suite struct PresetStoreTests {
    func defaults() -> UserDefaults {
        let name = "test-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }
    @Test func hasSixEmptySlots() {
        #expect(PresetStore(defaults: defaults()).slots.count == 6)
        #expect(PresetStore(defaults: defaults()).slots.allSatisfy { $0 == nil })
    }
    @Test func persistsAcrossInstances() {
        let d = defaults()
        let store = PresetStore(defaults: d)
        store.save(Preset(name: "Tisch", position: CameraPosition(pan: 100, tilt: -50, zoom: 300)), at: 2)
        store.rename(at: 2, to: "Whiteboard")
        let again = PresetStore(defaults: d)
        #expect(again.slots[2] == Preset(name: "Whiteboard", position: CameraPosition(pan: 100, tilt: -50, zoom: 300)))
        again.clear(at: 2)
        #expect(PresetStore(defaults: d).slots[2] == nil)
    }
    @Test func ignoresOutOfRangeSlots() {
        let store = PresetStore(defaults: defaults())
        store.save(Preset(name: "x", position: CameraPosition(pan: 0, tilt: 0, zoom: 100)), at: 9)
        #expect(store.slots.count == 6)
    }
}
