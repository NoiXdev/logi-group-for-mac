import AppKit
import Foundation
import LogiGroupCore
import ServiceManagement

/// Verdrahtet Kamera, Freisprecher, Teams und Presets.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var cameraConnected = false
    @Published private(set) var phoneConnected = false
    @Published private(set) var teamsConnected = false
    @Published private(set) var teams = TeamsState()
    @Published private(set) var presets: [Preset?]
    @Published var speed: Double = 4
    @Published var zoom: Double = 100
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    let appVersion = AppModel.bundleVersion
    static let bundleVersion = Bundle.main.object(forInfoDictionaryKey: "NXReleaseVersion") as? String
        ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"

    private let camera = Camera()
    private let phone = Speakerphone()
    private let teamsClient: TeamsClient
    private let store = PresetStore()
    private let hotkeys = Hotkeys()
    private var tracker = PositionTracker(position: .home)
    private var moveTimer: Timer?
    private var pollTimer: Timer?
    private var started = false

    init() {
        presets = store.slots
        teamsClient = TeamsClient(appVersion: AppModel.bundleVersion)
    }

    func start() {
        guard !started else { return }
        started = true
        phone.onConnectionChange = { [weak self] c in self?.phoneConnected = c; self?.syncLEDs() }
        phone.onMutePressed = { [weak self] in self?.mutePressed() }
        phone.start()

        teamsClient.onConnectionChange = { [weak self] c in self?.teamsConnected = c; self?.syncLEDs() }
        teamsClient.onState = { [weak self] s in self?.teams = s; self?.syncLEDs() }
        teamsClient.start()

        hotkeys.registerPresetKeys { [weak self] i in self?.recall(i) }

        checkCamera()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkCamera() }
        }
    }

    // MARK: Kamera

    private func checkCamera() {
        let wasConnected = cameraConnected
        cameraConnected = camera.isConnected || camera.connect()
        if cameraConnected && !wasConnected, let p = camera.readPosition() {
            tracker = PositionTracker(position: p)
            zoom = Double(tracker.position.zoom)
        }
    }

    func startMoving(pan: Int, tilt: Int) {
        moveTimer?.invalidate()
        stepOnce(pan: pan, tilt: tilt)
        moveTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.stepOnce(pan: pan, tilt: tilt) }
        }
    }

    func stopMoving() {
        moveTimer?.invalidate()
        moveTimer = nil
    }

    private func stepOnce(pan: Int, tilt: Int) {
        let p = tracker.step(panDir: pan, tiltDir: tilt, speed: Int(speed))
        cameraConnected = camera.move(to: p)
    }

    func zoomChanged() {
        tracker.position.zoom = Int(zoom)
        cameraConnected = camera.setZoom(Int(zoom))
    }

    func home() { go(to: .home) }

    private func go(to position: CameraPosition) {
        tracker = PositionTracker(position: position)
        zoom = Double(tracker.position.zoom)
        cameraConnected = camera.move(to: tracker.position)
    }

    // MARK: Presets

    func recall(_ i: Int) {
        guard presets.indices.contains(i), let p = presets[i] else { return }
        go(to: p.position)
    }

    func savePreset(_ i: Int) {
        let name = presets[i]?.name ?? "Preset \(i + 1)"
        store.save(Preset(name: name, position: tracker.position), at: i)
        presets = store.slots
    }

    func renamePreset(_ i: Int, to name: String) {
        store.rename(at: i, to: name)
        presets = store.slots
    }

    func clearPreset(_ i: Int) {
        store.clear(at: i)
        presets = store.slots
    }

    // MARK: Mute / Teams

    private func mutePressed() {
        if MuteSync.shouldToggle(teamsConnected: teamsConnected, state: teams) { teamsClient.toggleMute() }
    }

    private func syncLEDs() {
        let leds = MuteSync.leds(teamsConnected: teamsConnected, state: teams)
        phone.setLEDs(offHook: leds.offHook, mute: leds.mute)
    }

    func forgetTeamsPairing() { teamsClient.forgetPairing() }

    // MARK: Einstellungen

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSSound.beep()
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
