import AppKit
import LogiGroupCore
import SwiftUI

struct MenuView: View {
    @EnvironmentObject var model: AppModel
    @State private var showTeamsHelp = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()
            HStack(alignment: .center, spacing: 18) {
                dpad
                VStack(alignment: .leading, spacing: 6) {
                    Text("Tempo").font(.caption).foregroundStyle(.secondary)
                    Slider(value: $model.speed, in: 1...10, step: 1).frame(width: 130)
                    Text("Zoom").font(.caption).foregroundStyle(.secondary)
                    Slider(value: $model.zoom, in: 100...1000, step: 10).frame(width: 130)
                        .onChange(of: model.zoom) { model.zoomChanged() }
                }
            }
            .disabled(!model.cameraConnected)
            Divider()
            presets
            Divider()
            teams
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 330)
    }

    // MARK: Teile

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Logi Group for Mac").font(.headline)
            HStack(spacing: 12) {
                status("Kamera", model.cameraConnected)
                status("Freisprecher", model.phoneConnected)
                status("Teams", model.teamsConnected)
            }
            .font(.caption)
        }
    }

    private func status(_ name: String, _ ok: Bool) -> some View {
        HStack(spacing: 4) {
            Circle().fill(ok ? Color.green : Color.secondary.opacity(0.4)).frame(width: 7, height: 7)
            Text(name).foregroundStyle(ok ? .primary : .secondary)
        }
    }

    private var dpad: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                HoldButton(symbol: "chevron.up") { model.startMoving(pan: 0, tilt: 1) } release: { model.stopMoving() }
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
            }
            GridRow {
                HoldButton(symbol: "chevron.left") { model.startMoving(pan: -1, tilt: 0) } release: { model.stopMoving() }
                Button { model.home() } label: {
                    Image(systemName: "house").frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.15)))
                .help("Grundstellung")
                HoldButton(symbol: "chevron.right") { model.startMoving(pan: 1, tilt: 0) } release: { model.stopMoving() }
            }
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                HoldButton(symbol: "chevron.down") { model.startMoving(pan: 0, tilt: -1) } release: { model.stopMoving() }
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
            }
        }
    }

    private var presets: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Presets").font(.subheadline.bold())
                Spacer()
                Text("⌥-Klick speichert · ⌃⌥1–6").font(.caption2).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                ForEach(0..<PresetStore.slotCount, id: \.self) { i in presetButton(i) }
            }
            .disabled(!model.cameraConnected)
        }
    }

    private func presetButton(_ i: Int) -> some View {
        let preset = model.presets[i]
        return Button {
            if NSEvent.modifierFlags.contains(.option) || preset == nil { model.savePreset(i) } else { model.recall(i) }
        } label: {
            VStack(spacing: 1) {
                Text("\(i + 1)").font(.caption2).foregroundStyle(.secondary)
                Text(preset?.name ?? "leer – speichern").font(.caption).lineLimit(1)
                    .foregroundStyle(preset == nil ? .secondary : .primary)
            }
            .frame(maxWidth: .infinity, minHeight: 34)
        }
        .contextMenu {
            Button("Aktuelle Position hier speichern") { model.savePreset(i) }
            if preset != nil {
                Button("Umbenennen …") { rename(i) }
                Button("Löschen", role: .destructive) { model.clearPreset(i) }
            }
        }
        .help(preset == nil ? "Klicken, um die aktuelle Position zu speichern" : "Klicken zum Anfahren, ⌥-Klick zum Überschreiben, Rechtsklick für mehr")
    }

    private var teams: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Teams").font(.subheadline.bold())
                Spacer()
                Text(teamsStatus).font(.caption).foregroundStyle(.secondary)
            }
            if !model.teamsConnected || showTeamsHelp {
                Text("Einmalig einrichten: In Teams › Einstellungen › Datenschutz › „Drittanbieter-App-API verwalten“ die API aktivieren. Dann in einem Meeting die Mute-Taste der Group drücken und in Teams „Zulassen“ wählen.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button(showTeamsHelp ? "Hilfe ausblenden" : "Hilfe") { showTeamsHelp.toggle() }
                Button("Kopplung zurücksetzen") { model.forgetTeamsPairing() }
            }
            .controlSize(.small)
        }
    }

    private var teamsStatus: String {
        guard model.teamsConnected else { return "nicht verbunden" }
        guard model.teams.isInMeeting else { return "verbunden, kein Meeting" }
        if !model.teams.canToggleMute && model.teams.canPair { return "im Meeting – Mute drücken zum Koppeln" }
        return model.teams.isMuted ? "im Meeting · stumm" : "im Meeting · Mikro an"
    }

    private var footer: some View {
        HStack {
            Toggle("Mit Anmeldung starten", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                .toggleStyle(.checkbox).font(.caption)
            Spacer()
            Text(model.appVersion).font(.caption2).foregroundStyle(.secondary)
            Button("Beenden") { NSApp.terminate(nil) }.controlSize(.small)
        }
    }

    private func rename(_ i: Int) {
        let alert = NSAlert()
        alert.messageText = "Preset \(i + 1) umbenennen"
        let field = NSTextField(string: model.presets[i]?.name ?? "")
        field.frame = NSRect(x: 0, y: 0, width: 220, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: "Umbenennen")
        alert.addButton(withTitle: "Abbrechen")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            let name = field.stringValue.trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { model.renamePreset(i, to: String(name.prefix(24))) }
        }
    }
}

/// Löst beim Drücken `press` und beim Loslassen `release` aus.
struct HoldButton: View {
    let symbol: String
    let press: () -> Void
    let release: () -> Void
    @State private var down = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .frame(width: 38, height: 38)
            .background(RoundedRectangle(cornerRadius: 8).fill(down ? Color.accentColor.opacity(0.45) : Color.secondary.opacity(0.15)))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if !down { down = true; press() } }
                .onEnded { _ in down = false; release() })
    }
}
