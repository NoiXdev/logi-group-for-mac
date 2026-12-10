# Logi Group for Mac

A small macOS menu bar app that brings back the extras of the **Logitech Group** conference
system on the Mac, where no official software exists:

- **Camera control** – pan/tilt (hold the arrows), zoom, home position
- **6 presets** – save and recall camera positions (click, ⌥-click to save, ⌃⌥1–6 hotkeys)
- **Mute button ↔ Microsoft Teams** – the speakerphone's mute button mutes Teams, and the
  mute LED always shows the real Teams state (also when you mute inside Teams)

> Not affiliated with, endorsed by or supported by Logitech. "Logitech" and "Logi" are
> trademarks of their respective owner. This project talks to the device through standard
> USB Video Class and HID requests only.

## Requirements

- macOS 14 or later (Apple silicon or Intel)
- Logitech Group connected via USB (camera `046d:086e`, speakerphone `046d:0882`)
- Microsoft Teams (new Teams) for the mute sync

## Install

Download the DMG from the [releases page](https://github.com/NoiXdev/logi-group-for-mac/releases),
drag the app to *Applications* and start it. It lives in the menu bar (camera / microphone icon).

### Teams setup (once)

1. In Teams open **Settings › Privacy › Manage API** (“Third-party app API”) and enable the API.
2. Join a meeting and press the **mute button** on the Group.
3. Teams asks whether *Logi Group for Mac* may connect – choose **Allow**.

From then on the mute button and LED follow Teams. *Reset pairing* in the menu forgets the
pairing token (stored in your Keychain).

## How presets work

The camera only reports the *last target* it was sent, not where it actually is after a
movement with the remote. The app therefore always moves the camera to absolute positions
itself and knows exactly where it is. **Set up presets with the app, not with the remote.**

## Build from source

```bash
scripts/test.sh                  # unit tests (LogiGroupCore)
scripts/build-app.sh -c debug --open
```

`spike/GroupLab` is the throwaway diagnostic tool used to discover the camera's controls
(needs Homebrew `libusb`); it is not part of the app.

## Technical notes

| What | Where |
|---|---|
| Zoom absolute | UVC Camera Terminal (unit 1), selector `0x0B`, 100–1000 |
| Pan/tilt absolute | Logitech motor XU `{49E40215-F434-47FE-B158-0E885023E51B}` (unit `0x0A`), selector 15, Int16 LE pan −5760…5760 / tilt −2560…1920 |
| Mute button | HID Telephony page `0x0B`, Phone Mute `0x2F` |
| LEDs | HID LED page `0x08`: Mute `0x09`, Off-Hook `0x17` |
| Teams | Third-party app API, `ws://127.0.0.1:8124`, protocol 2.0.0 |

The camera is never opened exclusively, so Teams (or any other app) keeps the video stream.

---

## Deutsch (Kurzfassung)

Menüleisten-App für die Logitech Group am Mac: Kamera schwenken/neigen/zoomen, 6 Presets
(Klick = anfahren, ⌥-Klick = speichern, ⌃⌥1–6), und die Mute-Taste der Freisprecheinheit
schaltet Teams stumm – das Mute-Lämpchen zeigt immer den echten Teams-Zustand.
Teams einmalig einrichten: *Einstellungen › Datenschutz › Drittanbieter-App-API verwalten*
aktivieren, im Meeting die Mute-Taste drücken und in Teams „Zulassen“ wählen.
Presets bitte über die App einrichten, nicht mit der Fernbedienung.

## License

MIT – see [LICENSE](LICENSE).
