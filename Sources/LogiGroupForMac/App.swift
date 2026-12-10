import AppKit
import SwiftUI

@main
struct LogiGroupForMacApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuView().environmentObject(model)
        } label: {
            Image(systemName: menuSymbol)
                .task { model.start() }
        }
        .menuBarExtraStyle(.window)
    }

    private var menuSymbol: String {
        if model.teams.isInMeeting { return model.teams.isMuted ? "mic.slash.fill" : "mic.fill" }
        return model.cameraConnected ? "video.fill" : "video.slash"
    }
}
