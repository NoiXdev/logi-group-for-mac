import Foundation
import Testing
@testable import LogiGroupCore

@Suite struct TeamsProtocolTests {
    @Test func urlCarriesProtocolAndIdentity() {
        let url = TeamsProtocol.url(token: nil, appVersion: "0.1.0").absoluteString
        #expect(url.hasPrefix("ws://127.0.0.1:8124/?"))
        #expect(url.contains("protocol-version=2.0.0"))
        #expect(url.contains("manufacturer=NoiX"))
        #expect(url.contains("app=LogiGroupForMac"))
        #expect(url.contains("app-version=0.1.0"))
        #expect(!url.contains("token="))
        #expect(TeamsProtocol.url(token: "abc", appVersion: "0.1.0").absoluteString.contains("token=abc"))
    }

    @Test func encodesAction() throws {
        let json = TeamsProtocol.action("toggle-mute", requestId: 7)
        let obj = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(obj["action"] as? String == "toggle-mute")
        #expect(obj["requestId"] as? Int == 7)
        #expect(obj["parameters"] is [String: Any])
    }

    @Test func parsesMeetingUpdate() {
        let json = """
        {"meetingUpdate":{"meetingState":{"isMuted":true,"isVideoOn":false,"isInMeeting":true},
         "meetingPermissions":{"canToggleMute":true,"canPair":false}}}
        """
        #expect(TeamsProtocol.parse(json) == .meetingUpdate(
            TeamsState(isInMeeting: true, isMuted: true, canToggleMute: true, canPair: false)))
    }

    @Test func parsesMeetingUpdateWithMissingFields() {
        #expect(TeamsProtocol.parse(#"{"meetingUpdate":{"meetingState":{"isInMeeting":false}}}"#)
                == .meetingUpdate(TeamsState()))
    }

    @Test func parsesTokenRefreshAndResponse() {
        #expect(TeamsProtocol.parse(#"{"tokenRefresh":"t-123"}"#) == .tokenRefresh("t-123"))
        #expect(TeamsProtocol.parse(#"{"requestId":3,"response":"Success"}"#) == .response(requestId: 3, ok: true))
        #expect(TeamsProtocol.parse(#"{"requestId":4,"errorMsg":"nope"}"#) == .response(requestId: 4, ok: false))
    }

    @Test func ignoresUnknownOrBrokenJSON() {
        #expect(TeamsProtocol.parse(#"{"something":1}"#) == nil)
        #expect(TeamsProtocol.parse("not json") == nil)
    }
}

@Suite struct MuteSyncTests {
    let inMeeting = TeamsState(isInMeeting: true, isMuted: false, canToggleMute: true, canPair: false)

    @Test func togglesOnlyInMeetingWithPermission() {
        #expect(MuteSync.shouldToggle(teamsConnected: true, state: inMeeting))
        #expect(!MuteSync.shouldToggle(teamsConnected: false, state: inMeeting))
        #expect(!MuteSync.shouldToggle(teamsConnected: true, state: TeamsState()))
        var noPerm = inMeeting; noPerm.canToggleMute = false
        #expect(!MuteSync.shouldToggle(teamsConnected: true, state: noPerm))
    }

    @Test func pairingPressTogglesWhenTeamsOffersPairing() {
        // Ohne Kopplung meldet Teams canPair; der Druck löst die Kopplungsfrage in Teams aus.
        let pairable = TeamsState(isInMeeting: true, isMuted: false, canToggleMute: false, canPair: true)
        #expect(MuteSync.shouldToggle(teamsConnected: true, state: pairable))
    }

    @Test func ledsFollowTeams() {
        #expect(MuteSync.leds(teamsConnected: true, state: inMeeting) == MuteSync.LEDs(offHook: true, mute: false))
        var muted = inMeeting; muted.isMuted = true
        #expect(MuteSync.leds(teamsConnected: true, state: muted) == MuteSync.LEDs(offHook: true, mute: true))
        #expect(MuteSync.leds(teamsConnected: true, state: TeamsState(isInMeeting: false, isMuted: true)) == MuteSync.LEDs(offHook: false, mute: false))
        #expect(MuteSync.leds(teamsConnected: false, state: muted) == MuteSync.LEDs(offHook: false, mute: false))
    }
}
