import Foundation
import LogiGroupCore

/// WebSocket-Client für die Teams-Drittanbieter-App-API. Verbindet sich selbst neu (Backoff 2…30 s).
@MainActor
final class TeamsClient {
    var onConnectionChange: (Bool) -> Void = { _ in }
    var onState: (TeamsState) -> Void = { _ in }

    private(set) var isConnected = false
    private var task: URLSessionWebSocketTask?
    private var requestId = 0
    private var backoff: TimeInterval = 2
    private var reconnectWork: DispatchWorkItem?
    private let appVersion: String

    init(appVersion: String) { self.appVersion = appVersion }

    func start() { connect() }

    func toggleMute() { send("toggle-mute") }

    /// Vergisst die Kopplung; beim nächsten Druck im Meeting fragt Teams erneut.
    func forgetPairing() {
        Keychain.delete()
        task?.cancel(with: .goingAway, reason: nil)
    }

    private func connect() {
        reconnectWork?.cancel()
        let url = TeamsProtocol.url(token: Keychain.read(), appVersion: appVersion)
        let t = URLSession.shared.webSocketTask(with: url)
        task = t
        t.resume()
        receive(on: t)
    }

    private func receive(on t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.task === t else { return }
                switch result {
                case .success(let msg):
                    if !self.isConnected { self.isConnected = true; self.backoff = 2; self.onConnectionChange(true) }
                    if case .string(let s) = msg { self.handle(s) }
                    self.receive(on: t)
                case .failure:
                    self.dropped()
                }
            }
        }
    }

    private func handle(_ json: String) {
        switch TeamsProtocol.parse(json) {
        case .meetingUpdate(let state): onState(state)
        case .tokenRefresh(let token): Keychain.write(token)
        case .response, .none: break
        }
    }

    private func send(_ action: String) {
        guard let task else { return }
        requestId += 1
        task.send(.string(TeamsProtocol.action(action, requestId: requestId))) { _ in }
    }

    private func dropped() {
        task = nil
        if isConnected { isConnected = false; onConnectionChange(false); onState(TeamsState()) }
        let work = DispatchWorkItem { [weak self] in Task { @MainActor in self?.connect() } }
        reconnectWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + backoff, execute: work)
        backoff = min(backoff * 2, 30)
    }
}
