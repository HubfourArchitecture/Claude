# Architektur – WhatsApp XR

Stand: 2026-11-28 · Status: **Entscheidung auf Basis von Recherche, noch nicht durch Gerätetests bestätigt** (siehe [TEST_REPORT.md](TEST_REPORT.md)).

## 1. Ausgangslage und Rahmenbedingungen

| Vorgabe | Konsequenz |
|---|---|
| Offizielle WhatsApp-Infrastruktur unverändert, kein Reverse Engineering, keine inoffiziellen APIs, keine Business API | Es bleiben genau drei legitime Clients: die **offizielle WhatsApp-App**, **WhatsApp Web** im Browser und **WhatsApp Desktop** (Windows). |
| Keine Speicherung von Sitzungsdaten oder Nachrichten auf eigenen Servern | Jede Lösung läuft ausschließlich auf den Geräten und im lokalen Netz. |
| Originale WhatsApp-Oberfläche nicht unnötig verändern | Keine Browser-Erweiterung, die UI in web.whatsapp.com injiziert. Fensterverwaltung erfolgt über das Betriebssystem. |

### Recherchierte Fakten, die die Architektur bestimmen

1. **WhatsApp Desktop für Windows ist seit 2025 selbst nur noch ein WebView2-Wrapper um web.whatsapp.com.** Die native UWP/WinUI-App wurde ersetzt ([Notebookcheck](https://www.notebookcheck.net/WhatsApp-ditches-native-Windows-11-app-in-favor-of-Microsoft-WebView2.1063682.0.html), [Neowin](https://www.neowin.net/amp/whatsapp-for-windows-is-ditching-uwp-for-a-web-app/)).
   → Das Streaming der PC-App (Variante C) bietet **funktional nichts**, was WhatsApp Web direkt im Headset-Browser nicht auch bietet. C ist nur sinnvoll, wenn der Browser im Headset an etwas scheitert.
2. **WhatsApp Web unterstützt seit 2026 Sprach- und Videoanrufe im Browser** (schrittweiser Rollout, Chromium-Browser inkl. Edge genannt; WhatsApp veröffentlicht keine offizielle Browserliste) ([Android Headlines](https://www.androidheadlines.com/2026/02/whatsapp-web-voice-video-calling-browser-launch.html), [GSMArena](https://m.gsmarena.com/whatsapp_web_is_finally_getting_voice_and_video_calls-news-71484.php)).
3. **HoloLens 2 nutzt das neue, Chromium-basierte Microsoft Edge**; Microsoft listet „Installing web apps to the device“ als unterstützt ([Microsoft Learn – new Edge on HoloLens](https://learn.microsoft.com/en-us/hololens/hololens-new-edge)).
4. **Für die Meta Quest gibt es eine offizielle WhatsApp-App von Meta im Horizon Store.** Verknüpfung per 8-stelligem Code, Chats, Sprachanrufe, Sprachnachrichten-Wiedergabe ([Meta Help](https://www.meta.com/help/quest/302052619126768/), [Store-Eintrag](https://www.meta.com/experiences/whatsapp/5885952088153609/)). **Videoanrufe sind dort nicht gelistet**; ein älterer Test berichtet, Videofunktionen seien entfernt ([PhoneArena](https://www.phonearena.com/news/whatsapp-for-meta-quest_id153009)).
5. **Windows Mixed Reality Link + Windows App für Meta Quest 3 ist seit Oktober 2025 allgemein verfügbar** (Windows 11 ≥ 22H2, bis zu drei virtuelle Monitore) ([Windows Blog](https://blogs.windows.com/windowsexperience/2025/10/30/immersive-productivity-with-windows-and-meta-quest-now-generally-available/), [Microsoft Support](https://support.microsoft.com/en-us/windows/about-windows-mixed-reality-link-4155d287-182d-4003-b189-b42a4e357fc5)). Das ist bereits eine offizielle, verschlüsselte PC-Streaming-Lösung für die Quest.
6. **HoloLens 2 ist abgekündigt; Sicherheitsupdates nur noch bis 31.12.2027** ([Road to VR](https://roadtovr.com/microsoft-hololens-2-discontinued-support-2027-hololens-3/), [UploadVR](https://www.uploadvr.com/microsoft-discontinuing-hololens-2/)). Jede HoloLens-spezifische Eigenentwicklung hat also eine Restlaufzeit von rund 13 Monaten.
7. **QR-Code-Problem:** Ein Hologramm auf dem HoloLens-Display ist für eine Smartphone-Kamera nicht sichtbar. Die Anmeldung erfolgt daher über **„Mit Telefonnummer verknüpfen“** (8-stelliger Code, den man am Handy eingibt). Alternative: QR-Code über die Mixed-Reality-Live-Vorschau des Device Portal am PC-Monitor anzeigen (wird nicht gespeichert).
8. **Device Portal über USB:** Die im Auftrag genannten Endpunkte `localhost:10080/10443` gehören zum alten IpOverUsb-Weg, den Microsoft als „no longer recommended“ bezeichnet. Empfohlen ist **UsbNcm** mit HTTPS auf der Link-Local-Adresse `169.254.x.x` des Geräts ([Microsoft Learn – Device Portal](https://learn.microsoft.com/en-us/windows/mixed-reality/develop/advanced-concepts/using-the-windows-device-portal)). Die Skripte prüfen beide Wege.

## 2. Entscheidung

| Plattform | Gewählte Variante | Begründung |
|---|---|---|
| **HoloLens 2** | **A – WhatsApp Web in Edge, als Web-App installiert** | Voller Funktionsumfang von WhatsApp Web (inkl. Anrufen, sofern Rollout und Gerät mitspielen), keine Eigenentwicklung, kein Wartungsrisiko, offizielle Wege. Fensterverwaltung (verschieben, skalieren, „Follow me“) durch das HoloLens-OS. |
| **Meta Quest 3** | **A – Offizielle WhatsApp-App von Meta** | Vom Hersteller gepflegt, Sprachanrufe und Benachrichtigungen im System. Für Funktionen, die die App nicht kann (Video), ist der Fallback zu prüfen: WhatsApp Web im Quest-Browser, danach Mixed Reality Link. |
| **Windows-Host** | **Kein eigener Streaming-Host** | WhatsApp Desktop = Web-Wrapper (Fakt 1); für die Quest existiert Mixed Reality Link (Fakt 5). Ein eigener Stack (Fenster-Capture, H.264, WebRTC, Eingabe-Rückkanal, Audio und Mikrofon, zwei Clients) wäre ein Projekt von mehreren Wochen, mit Wartungs- und Sicherheitsaufwand, ohne erkennbaren Mehrwert. |

**Kritische Einordnung:** Damit entsteht bewusst **keine eigene XR-Anwendung**. Das widerspricht dem Wortlaut „installierbare Anwendung entwickeln“. Es entspricht aber den Prioritäten des Auftrags selbst: A bevorzugen, keine unnötige Duplikation, Variante B/C nur bei Bedarf. Eigene Clients würden hier entweder nur Edge oder die offizielle App umhüllen (ein Launcher ist kein WhatsApp-Client) oder in die WhatsApp-Oberfläche eingreifen. Beides wäre schlechter als der Status quo.

Was tatsächlich gebaut wurde: reproduzierbare **Diagnose-, Deploy-, Start- und Deinstallationswerkzeuge** für beide Geräte, ein **Device-Portal-Client mit Zertifikats-Pinning**, eine **Browser-Capability-Probe** für die Gerätetests und die Testinfrastruktur.

## 3. Entscheidungstore – wann B oder C doch gebaut werden

Die Gerätetests (Phase 2) entscheiden. Erst wenn eine Bedingung **gemessen** eintritt, wird die jeweilige Variante gebaut:

| Befund im Gerätetest | Reaktion |
|---|---|
| HoloLens: web.whatsapp.com lädt nicht / meldet „Browser nicht unterstützt“ | Edge-Update prüfen (Store) → sonst C mit offiziellem Werkzeug (Remote Desktop auf HoloLens, falls verfügbar) evaluieren → erst danach eigener Host |
| HoloLens: Web-App-Installation fehlt, Fenster geht beim Wechsel verloren | Variante B **nur als Launcher** (UWP, `Launcher.LaunchUriAsync`) – ausdrücklich nicht als „WhatsApp-Client“ bezeichnet |
| HoloLens: Benachrichtigungen im Hintergrund funktionieren nicht | dokumentieren (UNSUPPORTED). Ein eigener Benachrichtigungsdienst ist ohne inoffizielle API **nicht möglich**. |
| Quest: Videoanruf in der App nicht verfügbar | WhatsApp Web im Quest-Browser testen; danach Mixed Reality Link + WhatsApp Desktop |
| Quest: App nicht im Store der Region verfügbar | WhatsApp Web im Meta Quest Browser als Web-App |
| Quest-Intents (`ACTION_SEND`, `wa.me`) werden von WhatsApp bedient **und** es gibt einen konkreten Bedarf (z. B. Fotos aus der Baustellen-App teilen) | Companion-App (Kotlin, Teilen über offizielle Android-Intents) |

## 4. Komponenten im Repository

```
START_WHATSAPP_XR.cmd          zentraler Starter (erkennt Geräte, startet Edge bzw. WhatsApp)
scripts/
  SETUP.ps1                    Voraussetzungen prüfen, optional per winget installieren (mit Rückfrage)
  DIAGNOSTICS.ps1              Phase 1: PC, HoloLens (Device Portal), Quest (adb) – rein lesend
  BUILD_*.ps1                  bauen eigene Apps, falls vorhanden (aktuell: nichts zu bauen)
  DEPLOY_HOLOLENS.ps1          Device Portal: Edge starten bzw. eigenes Paket installieren und starten
  DEPLOY_QUEST.ps1             adb: offizielle App prüfen bzw. Store-Seite öffnen / eigenes APK
  START_HOST.ps1               lokaler Probe-Server (localhost); Streaming-Host: nicht implementiert
  UNINSTALL.ps1                entfernt nur projekteigene Artefakte
src/shared/powershell/
  WhatsAppXR.Common.psm1       Logging mit Schwärzung, Ergebnisse, Berichte, Konfiguration
  WhatsAppXR.Wdp.psm1          Device-Portal-Client (C#-HttpClient, SHA-256-Pinning, CSRF, Multipart)
  WhatsAppXR.Adb.psm1          adb-Wrapper und Parser (Geräte, getprop, Pakete, Intents, gefiltertes Logcat)
src/shared/ui/design-tokens.json   gemeinsame Gestaltungswerte für spätere eigene Oberflächen
tests/browser_probe/           synthetische Browser-Capability-Probe (keine externen Requests)
tests/pester/                  Unit- und Integrationstests (Device-Portal-Mock über HTTPS)
tests/mocks/wdp_mock.mjs       Device-Portal-Mock
```

### Datenflüsse

```
Variante A HoloLens 2:   HoloLens Edge ──TLS──> web.whatsapp.com (WhatsApp-Server, Ende-zu-Ende verschlüsselt)
Variante A Quest 3:      WhatsApp-App (Meta) ──TLS──> WhatsApp-Server
Werkzeuge:               PC ──USB/UsbNcm, HTTPS, gepinntes Zertifikat──> HoloLens Device Portal
                         PC ──USB/adb──> Quest
Nachrichteninhalte berühren die Werkzeuge zu keinem Zeitpunkt.
```

## 5. Bedienleiste und Corporate Design

Die gewünschte eigene Bedienleiste (Öffnen, Mikrofon, Audio, Fenstergröße/-position, Minimieren, Verbindung, Einstellungen) lässt sich bei Variante A nur durch Eingriffe in die WhatsApp-Oberfläche oder als zusätzliches schwebendes Fenster umsetzen. Das Erste ist ausgeschlossen. Das Zweite verdeckt mehr Arbeitsfläche, als es spart. Die Fensterfunktionen liefern beide Betriebssysteme nativ:

- HoloLens 2: Fenster greifen und verschieben, Ecken ziehen zum Skalieren, „Follow me“, Schließen; Edge-Zoom (Strg +/−) für die Textgröße.
- Quest 3: Panel-Leiste zum Verschieben und Skalieren, Andocken neben anderen Panels.

Die Gestaltungswerte (Anthrazit, dezentes Grün, große Trefferflächen ≥ 56 px) liegen in `src/shared/ui/design-tokens.json` und werden von der Probe-Oberfläche verwendet. Sie dienen als Vorgabe, falls nach den Tests doch eine eigene Oberfläche nötig wird.
