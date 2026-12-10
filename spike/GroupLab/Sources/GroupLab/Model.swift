import Foundation
import SwiftUI

@MainActor
final class LabModel: ObservableObject {
    let cam = UVCCamera()
    let hid = SpeakerphoneHID()

    @Published var camOpen = false
    @Published var hidConnected = false
    @Published var log: [String] = []
    @Published var showVendorEvents = false

    @Published var speed: Double = 3
    @Published var zoom: Double = 100
    @Published var absPan: Double = 0
    @Published var absTilt: Double = 0
    @Published var readout = "–"

    @Published var leds: [SpeakerphoneHID.LED: Bool] = [:]

    // Rohzugriff
    @Published var rawUnit = "0a"
    @Published var rawSelector = "15"
    @Published var rawData = ""

    /// Alle Extension-Unit-Controls laut Deskriptor (Unit → Selektoren).
    static let xuControls: [(UInt8, [UInt8])] = [
        (0x06, [2, 5, 7, 8, 9, 10]),
        (0x08, [1, 2, 3, 4, 5, 6, 9, 10, 11, 12]),
        (0x09, Array(1...18) + [23, 24]),
        (0x0a, [2, 4, 6, 8, 9, 10, 11, 12, 13, 14, 15, 16]),
        (0x0b, [1, 2, 9, 12, 15, 17, 18, 19, 20, 21, 22, 23, 24]),
        (0x0c, [1, 2, 3, 9, 10, 11, 12, 13, 14, 15]),
        (0x0d, [2]),
    ]
    private var snapshot: [String: [UInt8]] = [:]

    init() {
        hid.onEvent = { [weak self] s in
            Task { @MainActor in
                guard let self else { return }
                if !self.showVendorEvents && s.contains("Logitech-intern") { return }
                self.append("🎛️ " + s)
            }
        }
        hid.onConnection = { [weak self] c in Task { @MainActor in self?.hidConnected = c } }
    }

    func start() {
        camOpen = cam.open()
        append(camOpen ? "📷 Kamera geöffnet" : "📷 Kamera nicht gefunden (046d:086e)")
        if let z = cam.zoom() { zoom = Double(z) }
        refresh()
        hid.start()
    }

    func append(_ s: String) {
        let t = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        log.append("\(t)  \(s)")
        if log.count > 500 { log.removeFirst(log.count - 500) }
    }

    func refresh() {
        let z = cam.zoom().map(String.init) ?? "?"
        let a = cam.absolute().map { "pan \($0.0), tilt \($0.1)" } ?? "?"
        readout = "Zoom \(z) · XU0a/15: \(a)"
    }

    // MARK: Bewegung
    func move(pan: Int8, tilt: Int8) { cam.panTiltRelative(pan: pan, tilt: tilt, speed: UInt8(speed)) }
    func stop() { cam.panTiltRelative(pan: 0, tilt: 0); refresh() }
    func applyZoom() { cam.setZoom(Int(zoom)); refresh() }
    func applyAbsolute() {
        cam.setAbsolute(pan: Int16(absPan), tilt: Int16(absTilt))
        append("➡️ Absolut: pan \(Int(absPan)), tilt \(Int(absTilt))")
        refresh()
    }
    func reset() { cam.resetPanTilt(); append("🏠 Pan/Tilt-Reset gesendet"); refresh() }

    // MARK: Rohzugriff
    private var unitSel: (UInt8, UInt8)? {
        guard let u = UInt8(rawUnit, radix: 16), let s = UInt8(rawSelector) else {
            append("⚠️ Unit (hex) oder Selektor (dezimal) ungültig"); return nil
        }
        return (u, s)
    }

    func rawGet(_ r: UVCCamera.Req) {
        guard let (u, s) = unitSel else { return }
        let len = cam.length(unit: u, selector: s, fallback: 8)
        switch cam.get(r, unit: u, selector: s, length: len) {
        case .success(let b): append("GET \(r) u\(rawUnit)/s\(s) [\(len)] = \(b.hex)")
            if r == .getCur { rawData = b.hex }
        case .failure(let e): append("GET \(r) u\(rawUnit)/s\(s): \(e)")
        }
    }

    func rawSet() {
        guard let (u, s) = unitSel else { return }
        guard let data = [UInt8](hexString: rawData), !data.isEmpty else { append("⚠️ Daten als Hex eingeben, z. B. 01 00"); return }
        switch cam.set(unit: u, selector: s, data: data) {
        case .success(let n): append("SET u\(rawUnit)/s\(s) = \(data.hex) → ok (\(n) Bytes)")
        case .failure(let e): append("SET u\(rawUnit)/s\(s) = \(data.hex) → \(e)")
        }
        refresh()
    }

    /// Liest alle XU-Werte; beim zweiten Mal werden nur Änderungen protokolliert.
    func takeSnapshot(compare: Bool) {
        var now: [String: [UInt8]] = [:]
        for (u, sels) in Self.xuControls {
            for s in sels {
                let len = cam.length(unit: u, selector: s, fallback: 8)
                if case .success(let b) = cam.get(.getCur, unit: u, selector: s, length: len) {
                    now[String(format: "u%02x/s%02d", u, s)] = b
                }
            }
        }
        if compare {
            var changed = 0
            for k in now.keys.sorted() where snapshot[k] != now[k] {
                append("Δ \(k): \(snapshot[k]?.hex ?? "–")  →  \(now[k]!.hex)"); changed += 1
            }
            append(changed == 0 ? "Δ keine Änderungen" : "Δ \(changed) Werte geändert")
        } else {
            append("📸 Schnappschuss von \(now.count) Logitech-Werten gespeichert")
        }
        snapshot = now
    }

    func toggleLED(_ led: SpeakerphoneHID.LED) {
        let on = !(leds[led] ?? false)
        leds[led] = on
        hid.setLED(led, on: on)
    }
}
