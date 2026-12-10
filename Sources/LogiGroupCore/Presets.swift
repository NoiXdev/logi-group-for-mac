import Foundation

public struct Preset: Codable, Equatable, Sendable {
    public var name: String
    public var position: CameraPosition
    public init(name: String, position: CameraPosition) { self.name = name; self.position = position }
}

/// Sechs Preset-Plätze, gespeichert in UserDefaults.
public final class PresetStore {
    public static let slotCount = 6
    private let defaults: UserDefaults
    private let key: String
    public private(set) var slots: [Preset?]

    public init(defaults: UserDefaults = .standard, key: String = "presets") {
        self.defaults = defaults
        self.key = key
        var loaded: [Preset?] = []
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode([Preset?].self, from: data) {
            loaded = decoded
        }
        loaded = Array(loaded.prefix(Self.slotCount))
        slots = loaded + Array(repeating: nil, count: Self.slotCount - loaded.count)
    }

    public func save(_ preset: Preset, at index: Int) {
        guard slots.indices.contains(index) else { return }
        slots[index] = Preset(name: preset.name, position: preset.position.clamped())
        persist()
    }

    public func clear(at index: Int) {
        guard slots.indices.contains(index) else { return }
        slots[index] = nil
        persist()
    }

    public func rename(at index: Int, to name: String) {
        guard slots.indices.contains(index), slots[index] != nil else { return }
        slots[index]?.name = name
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(slots) { defaults.set(data, forKey: key) }
    }
}
