import Foundation

/// Zustand, den Teams über seine Drittanbieter-App-API meldet.
public struct TeamsState: Equatable, Sendable {
    public var isInMeeting: Bool
    public var isMuted: Bool
    public var canToggleMute: Bool
    public var canPair: Bool
    public init(isInMeeting: Bool = false, isMuted: Bool = false, canToggleMute: Bool = false, canPair: Bool = false) {
        self.isInMeeting = isInMeeting; self.isMuted = isMuted
        self.canToggleMute = canToggleMute; self.canPair = canPair
    }
}

public enum TeamsMessage: Equatable, Sendable {
    case meetingUpdate(TeamsState)
    case tokenRefresh(String)
    case response(requestId: Int, ok: Bool)
}

/// Microsoft Teams „Third-party app API“ (lokaler WebSocket, Protokoll 2.0.0).
public enum TeamsProtocol {
    public static let host = "127.0.0.1"
    public static let port = 8124
    public static let manufacturer = "NoiX"
    public static let device = "Logi Group"
    public static let app = "LogiGroupForMac"

    public static func url(token: String?, appVersion: String) -> URL {
        var c = URLComponents()
        c.scheme = "ws"; c.host = host; c.port = port; c.path = "/"
        var items: [URLQueryItem] = []
        if let token, !token.isEmpty { items.append(URLQueryItem(name: "token", value: token)) }
        items += [
            URLQueryItem(name: "protocol-version", value: "2.0.0"),
            URLQueryItem(name: "manufacturer", value: manufacturer),
            URLQueryItem(name: "device", value: device),
            URLQueryItem(name: "app", value: app),
            URLQueryItem(name: "app-version", value: appVersion),
        ]
        c.queryItems = items
        return c.url!
    }

    public static func action(_ name: String, requestId: Int) -> String {
        let obj: [String: Any] = ["action": name, "parameters": [String: Any](), "requestId": requestId]
        let data = (try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    public static func parse(_ json: String) -> TeamsMessage? {
        guard let obj = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else { return nil }
        if let update = obj["meetingUpdate"] as? [String: Any] {
            let s = update["meetingState"] as? [String: Any] ?? [:]
            let p = update["meetingPermissions"] as? [String: Any] ?? [:]
            return .meetingUpdate(TeamsState(
                isInMeeting: s["isInMeeting"] as? Bool ?? false,
                isMuted: s["isMuted"] as? Bool ?? false,
                canToggleMute: p["canToggleMute"] as? Bool ?? false,
                canPair: p["canPair"] as? Bool ?? false))
        }
        if let token = obj["tokenRefresh"] as? String { return .tokenRefresh(token) }
        if let id = obj["requestId"] as? Int {
            return .response(requestId: id, ok: obj["errorMsg"] == nil && (obj["response"] as? String) != nil)
        }
        return nil
    }
}

/// Regeln, wie Mute-Taste, Lämpchen und Teams zusammenspielen.
public enum MuteSync {
    public struct LEDs: Equatable, Sendable {
        public var offHook: Bool
        public var mute: Bool
        public init(offHook: Bool, mute: Bool) { self.offHook = offHook; self.mute = mute }
        public static let off = LEDs(offHook: false, mute: false)
    }

    /// Soll ein Druck auf die Mute-Taste als `toggle-mute` an Teams gehen?
    /// Auch wenn Teams nur `canPair` meldet: dann löst der Befehl die Kopplungsfrage aus.
    public static func shouldToggle(teamsConnected: Bool, state: TeamsState) -> Bool {
        teamsConnected && state.isInMeeting && (state.canToggleMute || state.canPair)
    }

    public static func leds(teamsConnected: Bool, state: TeamsState) -> LEDs {
        guard teamsConnected, state.isInMeeting else { return .off }
        return LEDs(offHook: true, mute: state.isMuted)
    }
}
