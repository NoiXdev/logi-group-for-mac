import Foundation
import CLibUSB

/// Minimaler UVC-Zugriff auf die Logi-Group-Kamera (046d:086e) über libusb-Control-Transfers.
/// Alle Anfragen gehen an das VideoControl-Interface 0.
final class UVCCamera {
    static let vendor: UInt16 = 0x046d
    static let product: UInt16 = 0x086e

    // UVC-Requests
    enum Req: UInt8 {
        case setCur = 0x01, getCur = 0x81, getMin = 0x82, getMax = 0x83
        case getRes = 0x84, getLen = 0x85, getInfo = 0x86, getDef = 0x87
    }

    // Einheiten laut Deskriptor der Group
    static let cameraTerminal: UInt8 = 0x01
    static let processingUnit: UInt8 = 0x03
    static let motorXU: UInt8 = 0x0a       // Logitech {49E40215-F434-47FE-B158-0E885023E51B}

    // Selektoren im Camera Terminal
    static let ctZoomAbsolute: UInt8 = 0x0b
    static let ctPanTiltRelative: UInt8 = 0x0e

    private var ctx: OpaquePointer?
    private var handle: OpaquePointer?
    private let q = DispatchQueue(label: "uvc")

    var isOpen: Bool { handle != nil }

    @discardableResult
    func open() -> Bool {
        q.sync {
            if handle != nil { return true }
            if ctx == nil { libusb_init(&ctx) }
            handle = libusb_open_device_with_vid_pid(ctx, Self.vendor, Self.product)
            return handle != nil
        }
    }

    func close() {
        q.sync {
            if let h = handle { libusb_close(h) }
            handle = nil
        }
    }

    /// GET-Anfrage. Liefert die Bytes oder einen libusb-Fehlertext.
    func get(_ req: Req, unit: UInt8, selector: UInt8, length: Int) -> Result<[UInt8], UVCError> {
        q.sync {
            guard let h = handle else { return .failure(.notOpen) }
            var buf = [UInt8](repeating: 0, count: max(length, 1))
            let n = libusb_control_transfer(h, 0xA1, req.rawValue,
                                            UInt16(selector) << 8, UInt16(unit) << 8,
                                            &buf, UInt16(length), 1000)
            if n < 0 { return .failure(.usb(Int(n))) }
            return .success(Array(buf.prefix(Int(n))))
        }
    }

    @discardableResult
    func set(unit: UInt8, selector: UInt8, data: [UInt8]) -> Result<Int, UVCError> {
        q.sync {
            guard let h = handle else { return .failure(.notOpen) }
            var buf = data
            let n = libusb_control_transfer(h, 0x21, Req.setCur.rawValue,
                                            UInt16(selector) << 8, UInt16(unit) << 8,
                                            &buf, UInt16(data.count), 1000)
            if n < 0 { return .failure(.usb(Int(n))) }
            return .success(Int(n))
        }
    }

    /// Länge eines Controls per GET_LEN; fällt auf `fallback` zurück.
    func length(unit: UInt8, selector: UInt8, fallback: Int) -> Int {
        if case .success(let b) = get(.getLen, unit: unit, selector: selector, length: 2), b.count == 2 {
            return Int(UInt16(b[0]) | UInt16(b[1]) << 8)
        }
        return fallback
    }

    // MARK: Komfort

    /// pan/tilt: -1, 0, 1 ; speed 1…?
    func panTiltRelative(pan: Int8, tilt: Int8, speed: UInt8 = 3) {
        set(unit: Self.cameraTerminal, selector: Self.ctPanTiltRelative,
            data: [UInt8(bitPattern: pan), pan == 0 ? 0 : speed,
                   UInt8(bitPattern: tilt), tilt == 0 ? 0 : speed])
    }

    func zoom() -> Int? {
        if case .success(let b) = get(.getCur, unit: Self.cameraTerminal, selector: Self.ctZoomAbsolute, length: 2), b.count == 2 {
            return Int(UInt16(b[0]) | UInt16(b[1]) << 8)
        }
        return nil
    }

    func setZoom(_ v: Int) {
        let u = UInt16(clamping: v)
        set(unit: Self.cameraTerminal, selector: Self.ctZoomAbsolute, data: [UInt8(u & 0xff), UInt8(u >> 8)])
    }

    /// Logitech-Motor-XU Selektor 15: vermutlich absolute Position (Int16 pan, Int16 tilt).
    func setAbsolute(pan: Int16, tilt: Int16) {
        let p = UInt16(bitPattern: pan), t = UInt16(bitPattern: tilt)
        set(unit: Self.motorXU, selector: 15,
            data: [UInt8(p & 0xff), UInt8(p >> 8), UInt8(t & 0xff), UInt8(t >> 8)])
    }

    func absolute() -> (Int16, Int16)? {
        if case .success(let b) = get(.getCur, unit: Self.motorXU, selector: 15, length: 4), b.count == 4 {
            return (Int16(bitPattern: UInt16(b[0]) | UInt16(b[1]) << 8),
                    Int16(bitPattern: UInt16(b[2]) | UInt16(b[3]) << 8))
        }
        return nil
    }

    /// Logitech-Motor-XU Selektor 2: Pan/Tilt-Reset (Grundstellung).
    func resetPanTilt() {
        set(unit: Self.motorXU, selector: 2, data: [1])
    }
}

enum UVCError: Error, CustomStringConvertible {
    case notOpen
    case usb(Int)
    var description: String {
        switch self {
        case .notOpen: return "Kamera nicht geöffnet"
        case .usb(let c): return "USB-Fehler \(c) (\(String(cString: libusb_error_name(Int32(c)))))"
        }
    }
}

extension Array where Element == UInt8 {
    var hex: String { map { String(format: "%02x", $0) }.joined(separator: " ") }
    init?(hexString: String) {
        let clean = hexString.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: "")
        guard clean.count % 2 == 0 else { return nil }
        var out: [UInt8] = []
        var i = clean.startIndex
        while i < clean.endIndex {
            let j = clean.index(i, offsetBy: 2)
            guard let b = UInt8(clean[i..<j], radix: 16) else { return nil }
            out.append(b); i = j
        }
        self = out
    }
}
