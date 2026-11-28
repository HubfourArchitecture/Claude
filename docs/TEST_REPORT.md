# Testprotokoll

Statuswerte: **PASS** erfolgreich getestet · **FAIL** getestet, funktioniert nicht · **BLOCKED** externe Voraussetzung fehlt · **NOT TESTED** noch nicht geprüft · **UNSUPPORTED** technisch nicht unterstützt.

Grundsatz: Hier steht nur, was tatsächlich ausgeführt wurde. Erwartungen aus der Recherche stehen in [COMPATIBILITY.md](COMPATIBILITY.md) (Teil A.4) und sind keine Ergebnisse.

## 1. Gerätetests (Prüfmatrix des Auftrags)

Stand 2026-11-28. Die bisherige Entwicklung lief in einem Linux-Cloud-Container. Windows-PC, USB, HoloLens 2 und Quest 3 waren von dort **nicht erreichbar**: Es war kein Rechner per Remote Control verbunden, und das Ausführen nachgeladener Werkzeuge war in der Sitzung gesperrt. Deshalb ist kein einziger Gerätetest ausgeführt worden.

| Funktion | HoloLens 2 | Quest 3 |
|---|---|---|
| Installation | BLOCKED | BLOCKED |
| Anwendungsstart | BLOCKED | BLOCKED |
| QR-Anmeldung / Code-Verknüpfung | BLOCKED | BLOCKED |
| Nachrichten empfangen | BLOCKED | BLOCKED |
| Nachrichten senden | BLOCKED | BLOCKED |
| Bilder anzeigen | BLOCKED | BLOCKED |
| Dokumente öffnen | BLOCKED | BLOCKED |
| Sprachnachrichten | BLOCKED | BLOCKED |
| Mikrofon | BLOCKED | BLOCKED |
| Sprachanrufe | BLOCKED | BLOCKED |
| Videoanrufe | BLOCKED | BLOCKED |
| Handtracking | BLOCKED | BLOCKED |
| Fenster verschieben | BLOCKED | BLOCKED |
| Fenster skalieren | BLOCKED | BLOCKED |
| Hintergrundbetrieb | BLOCKED | BLOCKED |
| Benachrichtigungen | BLOCKED | BLOCKED |
| Persistente Anmeldung | BLOCKED | BLOCKED |
| Wiederverbindung | BLOCKED | BLOCKED |
| Performance | NOT TESTED (Messung) | NOT TESTED (Messung) |

**Aufhebung der Blockade:** Claude Code lokal auf dem Windows-PC starten (Claude Desktop oder `claude remote-control` im Projektordner). Danach die Checkliste in Abschnitt 3 abarbeiten.

## 2. Werkzeugtests (ohne Geräte)

| Datum | Test | Umgebung | Status | Detail |
|---|---|---|---|---|
| 2026-11-28 | Browser-Probe Selbsttest (`tests/browser_probe/run_headless.mjs`) | Linux, Headless Chromium 158 | PASS | 48 Prüfungen; alle Pflichtprüfungen PASS (Secure Context, WebSocket-Echo, IndexedDB, Cache, Service Worker, Notification, WebRTC-Loopback, MediaRecorder, getUserMedia-API); keine externen Requests; Report-Endpunkt schreibt Datei |
| 2026-11-28 | Device-Portal-Mock Smoke-Test (curl gegen `tests/mocks/wdp_mock.mjs`) | Linux, Node 22 | PASS | 401 ohne bzw. mit falschem Benutzer, 403 ohne CSRF-Token, Start mit Base64-Parametern 200, Multipart-Install 200, State 204 → 200 |
| 2026-11-28 | Gefundene und behobene Fehler | – | – | (1) `probe.js`: lokale Variable `caches` verdeckte `window.caches` und brach die Prüfkette ab. (2) Headless Chromium lehnt `showNotification` im Service Worker ab; die Probe fällt jetzt auf `new Notification` zurück und meldet den Weg. (3) Schwärzung: Die JID-Regel lief nach der Ziffern-Regel, `…@s.whatsapp.net` wäre stehen geblieben. (4) Arrays aus `return ,$x` wurden in der Pipeline verschachtelt; korrigiert und per Test abgesichert. |
| 2026-11-28 | Modulimport (Kompilierung des C#-Pinning-Clients) | GitHub Actions `windows-latest` (Windows Server 2025), Windows PowerShell 5.1.26100 **und** PowerShell 7.6 | PASS | [CI-Lauf](https://github.com/HubfourArchitecture/Claude/actions/runs/46115689408) |
| 2026-11-28 | PSScriptAnalyzer (Fehler-Schweregrad) | wie oben | PASS | 0 Fehler |
| 2026-11-28 | Pester: 66 Tests, davon 5 Integrationstests gegen den HTTPS-Device-Portal-Mock mit echtem selbstsigniertem Zertifikat (Pinning, falscher Pin, falsches Passwort, `auto-`-Präfix, CSRF, Multipart-Install mit Abhängigkeit, Statusabfrage, Start, Deinstallation) | wie oben | PASS | 66 bestanden, 0 fehlgeschlagen, 0 übersprungen (in 5.1 und 7) |
| 2026-11-28 | Probelauf `DIAGNOSTICS -SkipHoloLens`, `BUILD_ALL`, `SETUP` ohne Geräte | wie oben | PASS | Skripte laufen durch und erzeugen Berichte. Erwartungsgemäß: USB-Gerät FAIL, Quest BLOCKED (keine Geräte am Runner) |
| 2026-11-28 | Browser-Probe Selbsttest | GitHub Actions `ubuntu-latest`, Headless Chromium 131 | PASS | 48 Prüfungen, Pflichtprüfungen PASS |
| 2026-11-28 | In der CI gefundener Fehler | – | behoben | `DIAGNOSTICS.ps1` meldete auf Windows **Server** 2025 „Windows 11 ≥ 22H2“ als PASS, weil nur die Buildnummer geprüft wurde. Jetzt wird zusätzlich Client-Edition und „Windows 11“ geprüft. |
| 2026-11-28 | Bekannte Eigenheit | – | – | Die Schwärzung maskiert auch lange Ziffernfolgen in Pfaden (z. B. JDK-Build im Java-Pfad). Das geht bewusst in die datenschutzfreundliche Richtung. |

## 3. Checkliste Gerätetest Phase 2

Nur synthetische Inhalte verwenden: einen Testchat mit einem eigenen Zweitgerät oder einem eingeweihten Kollegen. Keine Nachrichten an reale Kontakte ohne Freigabe.

### HoloLens 2 – WhatsApp Web in Edge
1. `scripts\DIAGNOSTICS.ps1` → Edge-Version, OS-Build notieren.
2. web.whatsapp.com lädt ohne Hinweis „Browser nicht unterstützt“ → *Anwendungsstart*.
3. „Mit Telefonnummer verknüpfen“ → Chatliste erscheint → *Code-Verknüpfung*.
4. Testnachricht empfangen (vom Zweitgerät) und beantworten (Holo-Tastatur, Diktat, Bluetooth-Tastatur) → *Empfangen/Senden*.
5. Bild, Video und PDF vom Zweitgerät senden und öffnen → *Bilder/Dokumente*.
6. Sprachnachricht abspielen und aufnehmen → *Sprachnachrichten/Mikrofon*.
7. Sprach- und Videoanruf zum Zweitgerät; Latenz und Bildqualität notieren → *Anrufe*.
8. Als App installieren, Kachel im Startmenü starten → *Installation*.
9. Fenster verschieben und skalieren, eine andere App öffnen; 5 Minuten später eine Nachricht vom Zweitgerät schicken: kommt eine Benachrichtigung? Ist das Fenster noch aktiv? → *Hintergrund/Benachrichtigungen*.
10. HoloLens neu starten → Ist man noch angemeldet? → *Persistente Anmeldung*.
11. WLAN aus und wieder ein → Verbindet sich die Seite selbst neu? → *Wiederverbindung*.
12. Performance: Device Portal > Performance: CPU/GPU/Arbeitsspeicher während Chat und Anruf notieren.

### Meta Quest 3 – offizielle WhatsApp-App
1. `scripts\DIAGNOSTICS.ps1` → Horizon-OS-Build, Paketname, Intent-Handler notieren.
2. Installation aus dem Horizon Store, Code-Verknüpfung.
3. Schritte 4 bis 11 wie oben, zusätzlich Controller-Bedienung.
4. Videoanruf: in der App vorhanden? Falls nicht → UNSUPPORTED und denselben Test in WhatsApp Web im Quest-Browser wiederholen.
5. Performance: `adb shell dumpsys gfxinfo <paket>` sowie das OVR-Metrics-Tool, falls installiert.

Ergebnisse in Abschnitt 1 eintragen: Datum, Gerätestand (OS-Build), Status, kurze Begründung.
