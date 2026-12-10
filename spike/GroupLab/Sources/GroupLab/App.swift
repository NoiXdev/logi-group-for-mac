import SwiftUI
import AVFoundation
import AppKit

@main
struct GroupLabApp: App {
    @StateObject private var model = LabModel()
    var body: some Scene {
        WindowGroup("GroupLab – Logitech Group Testwerkzeug") {
            ContentView().environmentObject(model)
                .frame(minWidth: 1100, minHeight: 720)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    model.start()
                }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var m: LabModel

    var body: some View {
        HSplitView {
            VStack(spacing: 10) {
                CameraPreview().frame(minHeight: 300).background(.black).cornerRadius(6)
                Text(m.readout).font(.system(.body, design: .monospaced))
                LogView()
            }
            .padding(10).frame(minWidth: 520)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    status
                    GroupBox("Bewegen (gedrückt halten)") { dpad }
                    GroupBox("Zoom") {
                        HStack {
                            Slider(value: $m.zoom, in: 100...1000, step: 10) { _ in m.applyZoom() }
                            Text("\(Int(m.zoom))").monospacedDigit().frame(width: 44)
                        }
                    }
                    GroupBox("Direkt anfahren (Logitech XU 0a/15 – experimentell)") { absolute }
                    GroupBox("Freisprecheinheit: Lämpchen") { ledButtons }
                    GroupBox("Logitech-Werte vergleichen") { snapshotBox }
                    GroupBox("Rohzugriff (für Experimente)") { raw }
                }
                .padding(12)
            }
            .frame(minWidth: 460)
        }
    }

    var status: some View {
        HStack(spacing: 16) {
            Label(m.camOpen ? "Kamera verbunden" : "Kamera fehlt", systemImage: m.camOpen ? "video.fill" : "video.slash")
                .foregroundStyle(m.camOpen ? .green : .red)
            Label(m.hidConnected ? "Freisprecher verbunden" : "Freisprecher fehlt",
                  systemImage: m.hidConnected ? "speaker.wave.2.fill" : "speaker.slash")
                .foregroundStyle(m.hidConnected ? .green : .red)
            Spacer()
            Button("Neu verbinden") { m.cam.close(); m.start() }
        }
    }

    var dpad: some View {
        HStack(alignment: .center, spacing: 24) {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow { Color.clear.frame(width: 1, height: 1); HoldButton("arrow.up") { m.move(pan: 0, tilt: 1) } release: { m.stop() }; Color.clear.frame(width: 1, height: 1) }
                GridRow {
                    HoldButton("arrow.left") { m.move(pan: -1, tilt: 0) } release: { m.stop() }
                    Button { m.reset() } label: { Image(systemName: "house").frame(width: 44, height: 44) }.help("Grundstellung (XU 0a/2)")
                    HoldButton("arrow.right") { m.move(pan: 1, tilt: 0) } release: { m.stop() }
                }
                GridRow { Color.clear.frame(width: 1, height: 1); HoldButton("arrow.down") { m.move(pan: 0, tilt: -1) } release: { m.stop() }; Color.clear.frame(width: 1, height: 1) }
            }
            VStack(alignment: .leading) {
                Text("Geschwindigkeit: \(Int(m.speed))")
                Slider(value: $m.speed, in: 1...10, step: 1).frame(width: 160)
                Button("Werte neu lesen") { m.refresh() }
            }
        }
    }

    var absolute: some View {
        VStack(alignment: .leading) {
            HStack { Text("Pan").frame(width: 34, alignment: .leading)
                Slider(value: $m.absPan, in: -5760...5760, step: 160); Text("\(Int(m.absPan))").monospacedDigit().frame(width: 52) }
            HStack { Text("Tilt").frame(width: 34, alignment: .leading)
                Slider(value: $m.absTilt, in: -2560...1920, step: 160); Text("\(Int(m.absTilt))").monospacedDigit().frame(width: 52) }
            HStack {
                Button("Anfahren") { m.applyAbsolute() }.keyboardShortcut(.return, modifiers: [])
                Button("Mitte (0/0)") { m.absPan = 0; m.absTilt = 0; m.applyAbsolute() }
            }
            Text("Bereich laut Kamera: Pan −5760…5760, Tilt −2560…1920").font(.caption).foregroundStyle(.secondary)
        }
    }

    var ledButtons: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                ForEach(SpeakerphoneHID.LED.allCases, id: \.self) { led in
                    Toggle(led.name, isOn: Binding(get: { m.leds[led] ?? false }, set: { _ in m.toggleLED(led) }))
                        .toggleStyle(.button)
                }
            }
            Toggle("Logitech-interne Ereignisse im Protokoll zeigen", isOn: $m.showVendorEvents).font(.caption)
            Text("Tipp: Erst „Gespräch (Off-Hook)“ einschalten, dann Mute-Taste am Gerät drücken und ins Protokoll schauen.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    var snapshotBox: some View {
        VStack(alignment: .leading) {
            HStack {
                Button("1. Schnappschuss") { m.takeSnapshot(compare: false) }
                Button("2. Vergleichen") { m.takeSnapshot(compare: true) }
            }
            Text("Schnappschuss → Kamera z. B. mit der Fernbedienung bewegen → Vergleichen. Zeigt, welche internen Werte sich ändern (Spur zu Presets/Position).")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    var raw: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("Unit (hex)"); TextField("0a", text: $m.rawUnit).frame(width: 44)
                Text("Selektor"); TextField("15", text: $m.rawSelector).frame(width: 44)
            }
            HStack {
                ForEach([("CUR", UVCCamera.Req.getCur), ("MIN", .getMin), ("MAX", .getMax), ("DEF", .getDef), ("RES", .getRes), ("INFO", .getInfo)], id: \.0) { n, r in
                    Button(n) { m.rawGet(r) }
                }
            }
            HStack {
                TextField("Daten hex, z. B. 01 00", text: $m.rawData).font(.system(.body, design: .monospaced))
                Button("SET") { m.rawSet() }
            }
        }
    }
}

struct LogView: View {
    @EnvironmentObject var m: LabModel
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Protokoll").font(.headline); Spacer()
                Button("Kopieren") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(m.log.joined(separator: "\n"), forType: .string)
                }
                Button("Leeren") { m.log.removeAll() }
            }
            ScrollViewReader { proxy in
                List(Array(m.log.enumerated()), id: \.offset) { i, line in
                    Text(line).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).id(i)
                }
                .onChange(of: m.log.count) { _ in proxy.scrollTo(m.log.count - 1, anchor: .bottom) }
            }
        }
    }
}

/// Button, der beim Drücken `press` und beim Loslassen `release` auslöst.
struct HoldButton: View {
    let symbol: String; let press: () -> Void; let release: () -> Void
    @StateObject private var st = HoldState()
    init(_ symbol: String, press: @escaping () -> Void, release: @escaping () -> Void) {
        self.symbol = symbol; self.press = press; self.release = release
    }
    var body: some View {
        Image(systemName: symbol).font(.title2).frame(width: 44, height: 44)
            .background(RoundedRectangle(cornerRadius: 8).fill(st.down ? Color.accentColor.opacity(0.5) : Color.gray.opacity(0.2)))
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if !st.down { st.down = true; press() } }
                .onEnded { _ in st.down = false; release() })
    }
}

final class HoldState: ObservableObject { @Published var down = false }

/// Live-Bild der Logi-Group-Kamera.
struct CameraPreview: NSViewRepresentable {
    func makeNSView(context: Context) -> PreviewNSView { PreviewNSView() }
    func updateNSView(_ nsView: PreviewNSView, context: Context) {}
}

final class PreviewNSView: NSView {
    private let session = AVCaptureSession()
    private let label = NSTextField(labelWithString: "Kamerabild wird geladen …")

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        label.textColor = .white
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        label.centerXAnchor.constraint(equalTo: centerXAnchor).isActive = true
        label.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        AVCaptureDevice.requestAccess(for: .video) { ok in
            DispatchQueue.main.async { ok ? self.setup() : (self.label.stringValue = "Kein Kamerazugriff – in Systemeinstellungen › Datenschutz erlauben") }
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setup() {
        let devices = AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .video, position: .unspecified).devices
        guard let dev = devices.first(where: { $0.localizedName.contains("Logi Group") }) ?? devices.first,
              let input = try? AVCaptureDeviceInput(device: dev) else {
            label.stringValue = "Logi Group Camera nicht gefunden"; return
        }
        session.beginConfiguration()
        if session.canAddInput(input) { session.addInput(input) }
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        session.commitConfiguration()
        let pl = AVCaptureVideoPreviewLayer(session: session)
        pl.videoGravity = .resizeAspect
        pl.frame = bounds
        pl.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer?.addSublayer(pl)
        label.isHidden = true
        DispatchQueue.global().async { self.session.startRunning() }
    }
}
