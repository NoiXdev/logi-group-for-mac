import Foundation
import CUSBControl
import LogiGroupCore

/// Steuert die Logi Group Camera über UVC-Control-Requests (IOKit, ohne exklusiven Zugriff).
final class Camera {
    private var device: OpaquePointer?
    private let queue = DispatchQueue(label: "dev.noix.LogiGroupForMac.camera")

    var isConnected: Bool { queue.sync { device != nil } }

    @discardableResult
    func connect() -> Bool {
        queue.sync { openLocked() }
    }

    func disconnect() {
        queue.sync { closeLocked() }
    }

    /// Fährt die (geklemmte) Position an. Gibt false zurück, wenn die Kamera nicht erreichbar ist.
    @discardableResult
    func move(to position: CameraPosition) -> Bool {
        let p = position.clamped()
        let panTilt = UVC.encodeAbsolute(pan: Int16(p.pan), tilt: Int16(p.tilt))
        return set(unit: UVC.motorUnit, selector: UVC.absolutePositionSelector, data: panTilt)
            && set(unit: UVC.cameraTerminal, selector: UVC.zoomAbsoluteSelector, data: UVC.encodeZoom(p.zoom))
    }

    @discardableResult
    func setZoom(_ zoom: Int) -> Bool {
        set(unit: UVC.cameraTerminal, selector: UVC.zoomAbsoluteSelector,
            data: UVC.encodeZoom(zoom.clamped(to: CameraPosition.zoomRange)))
    }

    /// Liest das zuletzt gesetzte Ziel (die Kamera meldet keine echte Position nach relativen Bewegungen).
    func readPosition() -> CameraPosition? {
        guard let pt = get(unit: UVC.motorUnit, selector: UVC.absolutePositionSelector, length: 4).flatMap(UVC.decodeAbsolute),
              let zoom = get(unit: UVC.cameraTerminal, selector: UVC.zoomAbsoluteSelector, length: 2).flatMap(UVC.decodeZoom)
        else { return nil }
        return CameraPosition(pan: pt.pan, tilt: pt.tilt, zoom: zoom)
    }

    // MARK: - Transport

    private func set(unit: UInt8, selector: UInt8, data: [UInt8]) -> Bool {
        var buf = data
        return request(type: UVC.requestTypeSet, req: UVC.setCur, unit: unit, selector: selector, buf: &buf) != nil
    }

    private func get(unit: UInt8, selector: UInt8, length: Int) -> [UInt8]? {
        var buf = [UInt8](repeating: 0, count: length)
        guard let n = request(type: UVC.requestTypeGet, req: UVC.getCur, unit: unit, selector: selector, buf: &buf) else { return nil }
        return Array(buf.prefix(n))
    }

    /// Ein Versuch, bei Fehler einmal neu verbinden (z. B. nach Ab-/Anstecken).
    private func request(type: UInt8, req: UInt8, unit: UInt8, selector: UInt8, buf: inout [UInt8]) -> Int? {
        queue.sync {
            for attempt in 0..<2 {
                if device == nil && !openLocked() { return nil }
                var done: UInt32 = 0
                let r = buf.withUnsafeMutableBytes { raw in
                    usbctl_request(device, type, req, UInt16(selector) << 8,
                                   UInt16(unit) << 8 | UInt16(UVC.controlInterface),
                                   raw.baseAddress, UInt16(raw.count), 1000, &done)
                }
                if r == 0 { return Int(done) }
                closeLocked()
                if attempt == 1 { return nil }
            }
            return nil
        }
    }

    private func openLocked() -> Bool {
        if device != nil { return true }
        var dev: OpaquePointer?
        guard usbctl_open(UVC.vendorID, UVC.cameraProductID, &dev) == 0, let dev else { return false }
        device = dev
        return true
    }

    private func closeLocked() {
        if let device { usbctl_close(device) }
        device = nil
    }
}

extension Comparable {
    func clamped(to r: ClosedRange<Self>) -> Self { min(max(self, r.lowerBound), r.upperBound) }
}
