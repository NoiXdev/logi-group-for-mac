# GroupControl – Logitech Group auf macOS steuern

Stand: 2026-12-10

## Warum
Die Logitech Group läuft am Mac über die Standardtreiber (Bild + Ton gehen), aber Logitech
liefert keine Mac-Software. Es fehlen:
1. die Zusatzfunktionen der Kamera, vor allem **Presets** (gespeicherte Kamerapositionen) und
   bequeme Steuerung vom Rechner aus;
2. dass die **Mute-Taste** der Freisprecheinheit **Teams** stumm schaltet – und Gerät und Teams
   dabei denselben Zustand zeigen.

## Ziele
- Kleine Menüleisten-App (kein Dock-Symbol), startet auf Wunsch mit der Anmeldung.
- Kamera: Steuerkreuz (gedrückt halten), Zoom, Grundstellung, Presets speichern/abrufen.
- Mute-Taste ↔ Teams in beide Richtungen; Mute-Lämpchen zeigt den echten Teams-Zustand.
- Keine Zusatzinstallation (kein Homebrew/libusb), nur die App.

## Nicht-Ziele
- Kein Ersatz für Teams-/Zoom-Funktionen, keine Videobearbeitung, kein virtueller Kameratreiber.
- Kein Firmware-Update, keine Logitech-Sync-Funktionen.
- Andere Konferenz-Apps (Zoom, Meet) – erst später, falls gewünscht.
- Kein App-Store-/Notarisierungs-Vertrieb; die App wird für eure Macs ad hoc signiert.

## Anti-Ziele (wäre ein Fehlschlag, auch wenn es „funktioniert“)
- Mute-Lämpchen und Teams zeigen Unterschiedliches an.
- Presets landen nicht reproduzierbar an derselben Stelle.
- Die App stört Bild oder Ton in Teams (z. B. weil sie die Kamera exklusiv belegt).

## Was der Spike gezeigt hat (GroupLab, `spike/GroupLab`)
- Kamera `046d:086e`, UVC-Steuerung über Interface 0:
  - Zoom absolut: Camera Terminal (Unit 1), Selektor 0x0B, 100–1000.
  - Pan/Tilt relativ: Unit 1, Selektor 0x0E.
  - **Logitech-Motor-XU (Unit 0x0A, GUID 49E40215-…)**:
    - Selektor 15 = **absolute Position** (Int16 Pan −5760…5760, Int16 Tilt −2560…1920).
      Vom Team bestätigt: Positionen werden **zuverlässig wieder angefahren**.
    - Selektor 2 = Pan/Tilt-Reset (Grundstellung).
  - Einschränkung: Selektor 15 liefert beim Lesen nur das **letzte gesetzte Ziel**, nicht die
    tatsächliche Position nach relativen Bewegungen oder Bewegungen mit der Fernbedienung.
- Freisprecheinheit `046d:0882`: HID mit Telefonie-Seite (Hook Switch, **Phone Mute 0x2F**)
  und LEDs (Mute 0x09, Off-Hook 0x17, Ring 0x18, Hold 0x20).
  **Noch nicht bestätigt:** dass ein Druck auf Mute tatsächlich als Phone Mute ankommt
  (Protokoll steht aus) → erster Schritt der Umsetzung.

## Ansätze (entschieden: Variante 1)
1. **Menüleisten-App + offizielle Teams-Schnittstelle (gewählt).** Teams' „Drittanbieter-App-API“
   (lokaler WebSocket, einmal in Teams freigeben und koppeln) liefert Meeting-/Mute-Zustand und
   nimmt „Mute umschalten“ an. Dadurch bleiben Taste, Lämpchen und Teams synchron.
2. Wie 1, aber Teams per Tastenkürzel ⌘⇧M steuern – verworfen: kein Rückkanal, Zustände laufen
   auseinander, Teams muss im Vordergrund sein.

## Entscheidungen zum Wie
- **Swift + SwiftUI, `MenuBarExtra`**, macOS 14+. Anmeldestart über `SMAppService`.
- **USB über IOKit direkt** (IOUSBDeviceInterface, `DeviceRequest`) statt libusb → keine
  Abhängigkeit. Kamera wird nur per Control-Request angesprochen, nie exklusiv geöffnet.
- **Kamerabewegung ausschließlich über absolute Positionen** (unsere Entscheidung, Grund:
  Einschränkung oben). Die App kennt so immer die exakte Position:
  - Steuerkreuz: solange gedrückt, wird das Ziel in kleinen Schritten verschoben und als
    absolute Position gesendet.
  - Preset speichern = aktuelle (bekannte) Pan/Tilt/Zoom-Werte ablegen; abrufen = anfahren.
  - Bekannte Grenze: Wird die Kamera mit der **Fernbedienung** bewegt, kennt die App die neue
    Position nicht. Presets also über die App einrichten. (Später prüfbar, ob ein anderer
    Logitech-Wert die echte Position verrät.)
- **Presets:** 6 Plätze mit frei wählbarem Namen, gespeichert in den App-Einstellungen
  (UserDefaults). Abruf per Klick im Menü und per Tastenkürzel ⌃⌥1…6.
- **Mute/Teams:**
  - HID-Manager auf `046d:0882`; Phone-Mute-Druck → `toggle-mute` an Teams.
  - Teams-Zustand → Mute-LED; „im Meeting“ → Off-Hook-LED (viele Telefonie-Geräte melden Mute
    nur im Gesprächszustand).
  - Teams-API: `ws://127.0.0.1:8124` mit Token; Token aus `tokenRefresh` wird in der
    Schlüsselbund gespeichert. Kopplung einmalig in einem Meeting (Teams fragt nach).
  - Ohne Teams-Verbindung: Mute-Taste bleibt wirkungslos für Teams; Menü zeigt den Status
    („Teams nicht verbunden – so aktivieren …“).
- **Menü-Inhalt:** Status (Kamera/Freisprecher/Teams), Steuerkreuz, Zoom-Regler, Grundstellung,
  Presets (abrufen, ⌥-Klick = an aktueller Position speichern, umbenennen), Einstellungen
  (Anmeldestart, Teams koppeln). Kein Live-Bild im Menü (Kamera gehört Teams).
- Ort: `app/GroupControl` (Swift Package + Build-Skript wie im Spike). Der Spike bleibt als
  Diagnosewerkzeug liegen.

## Dem Umsetzenden überlassen
- Schrittweite/Takt des Steuerkreuzes (Ziel: fühlt sich wie die Fernbedienung an).
- Genaue Gestaltung des Menüs, Fehlermeldungen, Logging.
- Verhalten beim An-/Abstecken (automatisch neu verbinden).
