# Installation und Benutzeranleitung

## 1. Repository auf den Entwicklungsrechner holen

```bash
git clone https://github.com/hubfourarchitecture/claude.git D:\Claude\WhatsApp_XR
```

Danach im Ordner `D:\Claude\WhatsApp_XR` arbeiten. Die Skripte ermitteln ihren Pfad selbst; der Ordner kann auch woanders liegen. Alle Skripte laufen mit Windows PowerShell 5.1 oder PowerShell 7.

## 2. Voraussetzungen prüfen

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\SETUP.ps1
```

Fehlendes nachinstallieren (fragt pro Werkzeug nach, nur `winget` aus der offiziellen Quelle):

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\SETUP.ps1 -Install
```

Visual Studio wird **nicht** automatisch installiert. Es ist nur für Variante B (eigene UWP-App) nötig.

## 3. Geräte vorbereiten (physische Bestätigung nötig)

**HoloLens 2**
1. Einstellungen > Update & Sicherheit > Für Entwickler: **Entwicklermodus**, **Device Portal** und **Geräteerkennung** einschalten.
2. USB-C-Kabel zum PC anschließen, Gerät entsperrt lassen.
3. Unten auf derselben Seite steht unter **Ethernet** die USB-Adresse (`169.254.x.x`). Diese ggf. an `-HoloLensAddress` übergeben.
4. Beim ersten Aufruf im PC-Browser `https://169.254.x.x` öffnen, **Pair** wählen, die PIN vom Headset eingeben und einen Benutzer mit eigenem, starkem Passwort anlegen.

**Meta Quest 3**
1. In der Meta-Horizon-App am Handy: Geräte > Headset > Entwicklermodus einschalten (erfordert eine Entwickler-Organisation bei Meta).
2. USB-C zum PC anschließen, im Headset „USB-Debugging zulassen“ bestätigen.

## 4. Diagnose (Phase 1)

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\DIAGNOSTICS.ps1
```

Beim ersten Kontakt zeigt das Skript den SHA-256-Fingerabdruck des HoloLens-Zertifikats an. Gleiche ihn mit der Zertifikatsanzeige im Device Portal ab (System > Preferences > Device Security) und bestätige nur bei Übereinstimmung. Das Ergebnis steht unter `logs\diagnostics_*.md`.

## 5. HoloLens 2 – WhatsApp einrichten (Variante A)

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\DEPLOY_HOLOLENS.ps1
```

Das Skript prüft Edge auf dem Gerät und startet es. Danach am Headset:

1. In Edge `https://web.whatsapp.com/` öffnen.
2. **„Mit Telefonnummer verknüpfen“** wählen. Den QR-Code kann das Handy nicht scannen, weil Hologramme für Kameras unsichtbar sind.
3. Am Handy: WhatsApp > Verknüpfte Geräte > Gerät hinzufügen > „Stattdessen mit Telefonnummer verknüpfen“, dann den 8-stelligen Code eingeben.
4. Edge-Menü (…) > Apps > **Diese Website als App installieren**. Danach liegt „WhatsApp“ als Kachel im Startmenü und läuft in einem eigenen Fenster.
5. Das Fenster mit der Hand greifen und neben dem Arbeitsbereich platzieren; zum Skalieren eine Ecke ziehen. Textgröße: Edge-Zoom.
6. Mikrofon und Kamera: Bei der ersten Anfrage im Browser zulassen.

Alternative zum Verknüpfen per Telefonnummer: Im Device Portal am PC unter *Mixed Reality Capture > Live preview* das Headset-Bild anzeigen und den QR-Code am Monitor scannen. Nur ansehen, nicht aufnehmen.

## 6. Meta Quest 3 – WhatsApp einrichten (Variante A)

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\DEPLOY_QUEST.ps1
```

Ist die App nicht installiert, öffnet das Skript ihre Seite im Meta Horizon Store auf dem Headset. Die Installation selbst erfolgt dort. Andere Bezugsquellen für APKs werden nicht verwendet. Danach in der App die Telefonnummer eingeben und den angezeigten 8-stelligen Code am Handy unter „Verknüpfte Geräte“ eintragen.

## 7. Täglicher Start

Doppelklick auf **`START_WHATSAPP_XR.cmd`**. Der Starter erkennt die angeschlossenen Geräte und startet Edge auf der HoloLens bzw. WhatsApp auf der Quest. Ist nichts angeschlossen, verweist er auf die Diagnose.

Für den Alltag ist der PC **nicht** nötig: WhatsApp-Web-App bzw. Quest-App lassen sich direkt am Headset starten.

## 8. Browser-Probe (Gerätetest Phase 2)

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\START_HOST.ps1 -Quest
```

- **Quest:** Im Quest-Browser `http://localhost:8765/` öffnen (über USB mit `adb reverse` weitergeleitet, gilt als sicherer Kontext).
- **HoloLens:** Die Probe braucht für Service Worker, Mikrofon und Benachrichtigungen HTTPS oder `localhost`. Ein `adb reverse` gibt es auf der HoloLens nicht. Entweder die Dateien aus `tests\browser_probe\` auf einen internen HTTPS-Webserver legen oder diese Punkte direkt in WhatsApp Web prüfen (Checkliste in [TEST_REPORT.md](TEST_REPORT.md)).
- „An PC senden“ speichert das Ergebnis als `logs\browser_probe_*.json`.

## 9. Deinstallation

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\UNINSTALL.ps1
```

Das Skript entfernt nur projekteigene Pakete und Port-Weiterleitungen. WhatsApp selbst, Edge und die Web-App bleiben erhalten. Die Kontoverknüpfung trennt man am Handy unter WhatsApp > Verknüpfte Geräte > Gerät > Abmelden. Mit `-PurgeLocal` werden zusätzlich lokale Logs und die Gerätekonfiguration gelöscht.

## Kurzanleitung für Anwenderinnen und Anwender

| Aufgabe | HoloLens 2 | Quest 3 |
|---|---|---|
| WhatsApp öffnen | Startmenü (Handgelenk antippen) > Kachel „WhatsApp“ | App-Bibliothek > WhatsApp |
| Fenster verschieben | Titelleiste greifen und ziehen | Leiste unter dem Panel greifen |
| Fenster vergrößern | Ecke greifen und ziehen | Panel-Ecke ziehen |
| Text größer | Edge-Zoom (…-Menü oder Strg +) | Panel näher holen / vergrößern |
| Antworten per Sprache | Mikrofon-Taste der Holo-Tastatur (Diktat) | Mikrofon-Taste der Tastatur |
| Fenster mitnehmen | „Follow me“ in der Fensterleiste | Panel anheften |
| Bluetooth-Tastatur | Einstellungen > Geräte > Bluetooth | Einstellungen > Geräte > Bluetooth |
