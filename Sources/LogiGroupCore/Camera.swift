import Foundation

/// UVC-Konstanten und Byte-Kodierung für die Logi Group Camera (046d:086e).
public enum UVC {
    public static let vendorID: UInt16 = 0x046d
    public static let cameraProductID: UInt16 = 0x086e

    /// VideoControl-Interface.
    public static let controlInterface: UInt8 = 0
    public static let cameraTerminal: UInt8 = 0x01
    public static let zoomAbsoluteSelector: UInt8 = 0x0b
    /// Logitech-Motor-Extension-Unit {49E40215-F434-47FE-B158-0E885023E51B}.
    public static let motorUnit: UInt8 = 0x0a
    /// Absolute Pan/Tilt-Position (Int16 LE pan, Int16 LE tilt).
    public static let absolutePositionSelector: UInt8 = 15

    public static let setCur: UInt8 = 0x01
    public static let getCur: UInt8 = 0x81
    public static let requestTypeSet: UInt8 = 0x21
    public static let requestTypeGet: UInt8 = 0xA1

    public struct PanTilt: Equatable, Sendable {
        public var pan: Int
        public var tilt: Int
        public init(pan: Int, tilt: Int) { self.pan = pan; self.tilt = tilt }
    }

    public static func encodeAbsolute(pan: Int16, tilt: Int16) -> [UInt8] {
        le16(UInt16(bitPattern: pan)) + le16(UInt16(bitPattern: tilt))
    }

    public static func decodeAbsolute(_ b: [UInt8]) -> PanTilt? {
        guard b.count >= 4 else { return nil }
        return PanTilt(pan: Int(Int16(bitPattern: u16(b[0], b[1]))),
                       tilt: Int(Int16(bitPattern: u16(b[2], b[3]))))
    }

    public static func encodeZoom(_ zoom: Int) -> [UInt8] { le16(UInt16(clamping: zoom)) }

    public static func decodeZoom(_ b: [UInt8]) -> Int? {
        guard b.count >= 2 else { return nil }
        return Int(u16(b[0], b[1]))
    }

    private static func le16(_ v: UInt16) -> [UInt8] { [UInt8(v & 0xff), UInt8(v >> 8)] }
    private static func u16(_ lo: UInt8, _ hi: UInt8) -> UInt16 { UInt16(lo) | UInt16(hi) << 8 }
}

/// Position der Kamera in deren eigenen Einheiten.
public struct CameraPosition: Codable, Equatable, Sendable {
    public var pan: Int
    public var tilt: Int
    public var zoom: Int

    public static let panRange = -5760...5760
    public static let tiltRange = -2560...1920
    public static let zoomRange = 100...1000
    public static let home = CameraPosition(pan: 0, tilt: 0, zoom: 100)

    public init(pan: Int, tilt: Int, zoom: Int) { self.pan = pan; self.tilt = tilt; self.zoom = zoom }

    public func clamped() -> CameraPosition {
        CameraPosition(pan: pan.clamped(to: Self.panRange),
                       tilt: tilt.clamped(to: Self.tiltRange),
                       zoom: zoom.clamped(to: Self.zoomRange))
    }
}

/// Merkt sich die zuletzt angefahrene Position; das Steuerkreuz verschiebt sie schrittweise.
public struct PositionTracker: Sendable {
    public static let unitsPerSpeed = 40
    public static let speedRange = 1...10
    public var position: CameraPosition

    public init(position: CameraPosition) { self.position = position.clamped() }

    @discardableResult
    public mutating func step(panDir: Int, tiltDir: Int, speed: Int) -> CameraPosition {
        let d = Self.unitsPerSpeed * speed.clamped(to: Self.speedRange)
        position = CameraPosition(pan: position.pan + panDir.signum() * d,
                                  tilt: position.tilt + tiltDir.signum() * d,
                                  zoom: position.zoom).clamped()
        return position
    }
}

extension Comparable {
    func clamped(to r: ClosedRange<Self>) -> Self { min(max(self, r.lowerBound), r.upperBound) }
}
