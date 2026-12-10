# Logi Group for Mac – Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Menüleisten-App, die Kamera (Bewegung, Zoom, Presets) und die Mute-Taste ↔ Teams der Logitech Group unter macOS steuert, ausgeliefert über die NoiX-Release-Pipeline.

**Architecture:** `LogiGroupCore` (reine Logik, getestet: UVC-Kodierung, Positions-Tracker, Presets, Teams-Protokoll, Mute-Sync-Regeln) + `CUSBControl` (kleines C-Target für IOKit-Control-Requests ohne Gerät zu öffnen) + `LogiGroupForMac` (App: IOKit/HID/WebSocket-Adapter, `MenuBarExtra`, Hotkeys, Anmeldestart).

**Tech Stack:** Swift 6 / SwiftUI, IOKit (USB + HID), URLSessionWebSocketTask, Carbon-Hotkeys, SMAppService, Swift Testing, GitHub Actions (aus NoiXdev/mac-commander).

**Spec:** `docs/superpowers/specs/2026-12-10-logi-group-mac-design.md`

## Global Constraints
- Bundle-ID `dev.noix.LogiGroupForMac`, Produkt-/Executable-Name `LogiGroupForMac`, Anzeigename „Logi Group for Mac“.
- macOS 14+, keine Fremdabhängigkeiten (kein libusb), `LSUIElement` = true.
- Kamera `046d:086e`: Zoom Unit 1/Sel 0x0B (100…1000); Absolutposition XU Unit 0x0A/Sel 15, Int16 LE Pan −5760…5760, Tilt −2560…1920.
- Freisprecher `046d:0882`: Phone Mute = Page 0x0B/Usage 0x2F; LEDs Page 0x08: Mute 0x09, Off-Hook 0x17.
- Teams: `ws://127.0.0.1:8124`, protocol-version 2.0.0, Token im Schlüsselbund.
- UI-Texte deutsch. Kein `@State`/`@Observable`-Makro-Zwang lokal: Build mit `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- Kamera nie exklusiv öffnen (kein `USBDeviceOpen`), damit Teams das Bild behält.

## Review Focus
1. Kamera/Freisprecher werden während des Betriebs ab- und wieder angesteckt → App verbindet sich selbst neu, Menü zeigt Status.
2. Teams läuft nicht / API nicht freigegeben / Token ungültig → keine Fehlerschleife, Wiederverbindung mit Backoff, Hinweis im Menü.
3. Mute-Taste außerhalb eines Meetings → nichts an Teams senden, LEDs aus.
4. Preset mit Werten außerhalb des Bereichs (alte/manipulierte Einstellungen) → beim Anfahren auf Bereich begrenzen.
5. Steuerkreuz am Bereichsende gehalten → Position bleibt an der Grenze, kein Überlauf (Int16).

---

### Task 1: Paket, Core-Logik Kamera & Presets
**Files:** `Package.swift`, `Sources/LogiGroupCore/{UVC.swift,PositionTracker.swift,Presets.swift}`, `Tests/LogiGroupCoreTests/{UVCTests,PositionTrackerTests,PresetsTests}.swift`, `scripts/test.sh`, `.gitignore`

**Produces:**
- `enum UVC { static func encodeAbsolute(pan: Int16, tilt: Int16) -> [UInt8]; static func decodeAbsolute(_: [UInt8]) -> CameraPosition?; static func encodeZoom(_: Int) -> [UInt8]; static func decodeZoom(_: [UInt8]) -> Int? }`
- `struct CameraPosition: Codable, Equatable { var pan: Int; var tilt: Int; var zoom: Int; static let panRange = -5760...5760, tiltRange = -2560...1920, zoomRange = 100...1000; func clamped() -> CameraPosition }`
- `struct PositionTracker { var position: CameraPosition; mutating func step(panDir: Int, tiltDir: Int, speed: Int) -> CameraPosition }` (Schritt = 40 × speed Einheiten, speed 1…10, geklemmt)
- `struct Preset: Codable, Equatable { var name: String; var position: CameraPosition }`, `final class PresetStore { init(defaults: UserDefaults, key: String = "presets"); static let slotCount = 6; var slots: [Preset?]; func save(_: Preset, at: Int); func clear(at: Int); func rename(at: Int, to: String) }`

- [ ] Tests: `encodeAbsolute(pan: 2880, tilt: -2560) == [0x40,0x0b,0x00,0xf6]`; Decode-Roundtrip; `clamped()` begrenzt pan 9000→5760, zoom 50→100; `step` an Grenze bleibt 5760; PresetStore persistiert über neue Instanz mit gleicher Suite und liefert 6 Slots.
- [ ] Rot → implementieren → grün: `scripts/test.sh`
- [ ] Commit `feat(core): camera encoding, position tracker and presets`

### Task 2: Core-Logik Teams & Mute-Sync
**Files:** `Sources/LogiGroupCore/{TeamsProtocol.swift,MuteSync.swift}`, Tests dazu.

**Produces:**
- `enum TeamsProtocol { static func url(token: String?, appVersion: String) -> URL; static func action(_ name: String, requestId: Int) -> String; static func parse(_ json: String) -> TeamsMessage? }`
- `enum TeamsMessage: Equatable { case meetingUpdate(TeamsState); case tokenRefresh(String); case response(requestId: Int, ok: Bool) }`
- `struct TeamsState: Equatable { var isInMeeting = false, isMuted = false, canToggleMute = false, canPair = false }`
- `struct MuteSync { static func onMuteButton(teamsConnected: Bool, state: TeamsState) -> Bool /* toggle senden? */; static func leds(teamsConnected: Bool, state: TeamsState) -> (offHook: Bool, mute: Bool) }`

- [ ] Tests: URL enthält `protocol-version=2.0.0`, `manufacturer=NoiX`, `app=LogiGroupForMac`, Token nur wenn gesetzt; `parse` eines `meetingUpdate`-JSON mit `meetingState.isMuted`/`isInMeeting` und `meetingPermissions.canToggleMute`; `tokenRefresh`; unbekanntes JSON → nil. MuteSync: außerhalb Meeting → kein Toggle, LEDs aus; im Meeting + canToggleMute → Toggle; LEDs = (inMeeting, inMeeting && isMuted).
- [ ] Rot → grün, Commit `feat(core): teams protocol and mute sync rules`

### Task 3: Hardware-Adapter
**Files:** `Sources/CUSBControl/{include/usbcontrol.h,usbcontrol.c}`, `Sources/LogiGroupForMac/{Camera.swift,Speakerphone.swift}`

**Produces:**
- C: `int usbctl_open(uint16_t vid, uint16_t pid, void **out)`, `int usbctl_request(void *h, uint8_t type, uint8_t req, uint16_t value, uint16_t index, void *data, uint16_t len, uint32_t *done)`, `void usbctl_close(void *h)` – IOUSBDeviceInterface + `DeviceRequestTO`, ohne `USBDeviceOpen`.
- `final class Camera { var isConnected: Bool; func connect() -> Bool; func move(to: CameraPosition) -> Bool; func readPosition() -> CameraPosition? }` (Reconnect-Versuch bei Fehler).
- `final class Speakerphone { var onMutePressed: () -> Void; var onConnectionChange: (Bool) -> Void; func start(); func setLEDs(offHook: Bool, mute: Bool) }` (Mute nur auf Flanke 0→1 bzw. Rel-Wert 1).
- [ ] Manuell prüfen mit angeschlossener Group (Build + kurzer Lauf). Commit `feat(app): iokit camera and speakerphone adapters`

### Task 4: Teams-Client & App-Oberfläche
**Files:** `Sources/LogiGroupForMac/{TeamsClient.swift,Keychain.swift,Hotkeys.swift,AppModel.swift,MenuView.swift,App.swift}`, `Resources/Info.plist`, `Resources/AppIcon.iconset`, `scripts/{build-app.sh,make-icon.swift}`

- `TeamsClient`: WebSocket, Reconnect mit Backoff 2→30 s, Token in Schlüsselbund (`service: dev.noix.LogiGroupForMac.teams`), `toggleMute()`, `pair()`.
- `AppModel` verdrahtet Camera/Speakerphone/Teams/PresetStore/MuteSync; Steuerkreuz-Timer 100 ms.
- Menü: Status-Zeile, Steuerkreuz, Zoom, Home (0/0), 6 Presets (Klick = anfahren, ⌥-Klick = speichern, Kontextmenü umbenennen/löschen), „Mit Anmeldung starten“, „Teams koppeln“, Hilfe-Text zur Teams-Freigabe, Beenden. Hotkeys ⌃⌥1…6.
- [ ] `scripts/build-app.sh` baut, `codesign --verify --strict build/LogiGroupForMac.app` ok, App startet. Commit `feat(app): menu bar ui, teams client and hotkeys`

### Task 5: Repo, CI, Release
**Files:** `.github/workflows/{ci.yml,release.yml,announce.yml}`, `README.md`, `LICENSE`
- Workflows aus mac-commander übernehmen; Namen/Bundle-ID/DMG anpassen; Notices-Schritt und Homebrew-Tap entfernen (keine Abhängigkeiten, kein Cask); `MAX_WARNINGS` auf gemessenen Wert.
- [ ] `git init`, Commit, `gh repo create NoiXdev/logi-group-for-mac --public --source . --push`
- [ ] CI grün; Tag `v0.1.0-rc.1` pushen; Release-Workflow beobachten.
