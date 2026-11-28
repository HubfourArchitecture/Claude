# Kompatibilitätsbericht

Stand: 2026-11-28

> **Wichtig:** Teil A beruht auf **Recherche** (Herstellerdokumentation, Fachpresse) und ist **kein Testergebnis**.
> Teil B (Gerätebefund) wird durch `scripts\DIAGNOSTICS.ps1` auf dem Windows-PC mit angeschlossenen Geräten erzeugt und ist noch **leer**. Die Entwicklungssitzung lief in einem Cloud-Container ohne Zugriff auf PC, USB oder Geräte.

## Teil A – Recherche

### A.1 Microsoft HoloLens 2

| Thema | Befund | Quelle |
|---|---|---|
| Lebenszyklus | Produktion eingestellt; Sicherheitsupdates bis **31.12.2027** | [Road to VR](https://roadtovr.com/microsoft-hololens-2-discontinued-support-2027-hololens-3/), [UploadVR](https://www.uploadvr.com/microsoft-discontinuing-hololens-2/) |
| Browser | Neues Microsoft Edge (Chromium), ersetzt Legacy-Edge seit Windows Holographic 21H1; Updates automatisch/manuell | [Microsoft Learn](https://learn.microsoft.com/en-us/hololens/hololens-new-edge) |
| Web-Apps installieren | „Installing web apps to the device“ als unterstützt gelistet | ebd. |
| Bekannte Edge-Probleme | Audio kann aus falschem Fenster kommen; Interaktion mit Edge kann andere 2D-Fenster inaktiv schalten; Raumklang aus mehreren Fenstern nicht unterstützt | ebd. |
| WebView2 | Auftrag: Microsoft hat die aktive Unterstützung eingestellt. Die frühere Learn-Seite zu WebView2 auf HoloLens liefert inzwischen HTTP 404. **Nicht als Grundlage verwenden.** | eigene Prüfung 2026-11-28 |
| Legacy-Web-Komponenten (EdgeHTML-WebView, HWA, Legacy-PWA) | 09/2025 als veraltet markiert | [The Register](https://www.theregister.com/2025/09/11/legacy_edge_components_added_to/) |
| Device Portal über USB | Empfohlen: **UsbNcm**, HTTPS auf `169.254.x.x` (IP unter Einstellungen > Für Entwickler > Ethernet, bei aktivierter Geräteerkennung). IpOverUsb (Port 10080) „no longer recommended“. Selbstsigniertes Gerätezertifikat. | [Microsoft Learn – Device Portal](https://learn.microsoft.com/en-us/windows/mixed-reality/develop/advanced-concepts/using-the-windows-device-portal) |
| Device-Portal-API | `/api/os/info`, `/api/app/packagemanager/packages`, `POST /api/app/packagemanager/package?package=` (multipart), `GET …/state` (204 = läuft), `POST /api/taskmanager/app?appid=&package=` („hex64“) | [Core API](https://learn.microsoft.com/en-us/windows/uwp/debug-test-perf/device-portal-api-core), [HoloLens API](https://learn.microsoft.com/en-us/windows/mixed-reality/develop/advanced-concepts/device-portal-api-reference) |
| **Unsichere Annahmen im Client** | „hex64“ = Base64 (UTF-8), Benutzerpräfix `auto-`, Cookie `CSRF-Token` / Header `X-CSRF-Token`. Das entspricht Microsofts WindowsDevicePortalWrapper, ist in den Learn-Seiten aber **nicht dokumentiert**. Am Gerät verifizieren. | – |

### A.2 WhatsApp Web (relevant für HoloLens 2 und Quest-Fallback)

| Thema | Befund | Quelle |
|---|---|---|
| Verknüpfung ohne QR-Kamera | „Mit Telefonnummer verknüpfen“: 8-stelliger Code am Handy eingeben | [Beebom](https://beebom.com/whatsapp-for-web-will-soon-support-login-via-phone-number), [Gizbot](https://www.gizbot.com/apps/features/whatsapp-web-gets-phone-number-link-how-to-use-new-feature-086235.html) |
| Anrufe im Browser | Sprach- und Videoanrufe (1:1 und Gruppe) seit 2026, schrittweiser Rollout; Chrome/Edge/Firefox/Safari genannt; keine offizielle Browserliste | [Android Headlines](https://www.androidheadlines.com/2026/02/whatsapp-web-voice-video-calling-browser-launch.html), [GSMArena](https://m.gsmarena.com/whatsapp_web_is_finally_getting_voice_and_video_calls-news-71484.php) |
| WhatsApp Desktop (Windows) | seit 2025 WebView2-Wrapper um web.whatsapp.com (UWP-App eingestellt) | [Notebookcheck](https://www.notebookcheck.net/WhatsApp-ditches-native-Windows-11-app-in-favor-of-Microsoft-WebView2.1063682.0.html), [TechSpot](https://www.techspot.com/news/108752-whatsapp-dropping-native-windows-app-favor-web-based.html) |

### A.3 Meta Quest 3

| Thema | Befund | Quelle |
|---|---|---|
| Offizielle App | „WhatsApp on Meta Quest“, Herausgeber Meta Platforms, für Quest 2/Pro/3/3S im Horizon Store | [Meta Help](https://www.meta.com/help/quest/302052619126768/), [Store](https://www.meta.com/experiences/whatsapp/5885952088153609/) |
| Verknüpfung | Telefonnummer eingeben, 8-stelligen Code am Handy unter „Verknüpfte Geräte“ eintragen | ebd. |
| Funktionen laut Meta | Chats lesen und beantworten (Text, Sprache), Sprachanrufe, Sprachnachrichten abspielen, Status, Sticker, Umfragen; Liste „nicht abschließend“ | ebd. |
| Videoanrufe | **nicht gelistet**; ältere Rezension: Videofunktionen entfernt | [PhoneArena](https://www.phonearena.com/news/whatsapp-for-meta-quest_id153009) |
| PC-Streaming offiziell | Windows Mixed Reality Link + Windows App, GA seit 10/2025, Windows 11 ≥ 22H2, Quest 3/3S | [Windows Blog](https://blogs.windows.com/windowsexperience/2025/10/30/immersive-productivity-with-windows-and-meta-quest-now-generally-available/), [Microsoft Support](https://support.microsoft.com/en-us/windows/about-windows-mixed-reality-link-4155d287-182d-4003-b189-b42a4e357fc5) |
| Paketname der Quest-App | unbekannt. `DIAGNOSTICS.ps1` ermittelt ihn per `pm list packages` | – |

## Teil A.4 – Erwartete Funktionsmatrix (Hypothese, kein Test)

`E+` = laut Quellen zu erwarten · `E?` = unklar · `E−` = laut Quellen nicht verfügbar

| Funktion | HoloLens 2 (Edge + WhatsApp Web) | Quest 3 (offizielle App) |
|---|---|---|
| Nachrichten senden/empfangen, Gruppen | E+ | E+ |
| Bilder/Videos anzeigen | E+ | E? |
| Dokumente öffnen | E? (PDF in Edge: E+) | E? |
| Sprachnachrichten abspielen | E+ (Opus in Chromium) | E+ |
| Sprachnachrichten aufnehmen | E? (Mikrofon via Edge) | E? |
| Spracheingabe zur Texterstellung | E+ (Diktat der Holo-Tastatur) | E? (Systemtastatur-Diktat) |
| Sprachanrufe | E? (Rollout, Edge-Version) | E+ |
| Videoanrufe | E? (PV-Kamera als Webcam) | E− |
| Benachrichtigungen | E? (Hintergrundverhalten von Edge auf HoloLens unklar) | E? |
| Persistente Anmeldung | E+ (Edge-Profil) | E+ |
| Fenster verschieben/skalieren | E+ (OS) | E+ (OS) |
| Bluetooth-Tastatur | E+ | E+ |
| Controller | – | E+ |

## Teil B – Gerätebefund (noch auszufüllen)

`.\scripts\DIAGNOSTICS.ps1` ausführen und die Tabelle aus `logs\diagnostics_*.md` hier einfügen. Der Bericht enthält keine personenbezogenen Daten. Seriennummern werden maskiert, Telefonnummern geschwärzt.

| Bereich | Prüfung | Status | Detail |
|---|---|---|---|
| – | Diagnose noch nicht auf dem Zielrechner ausgeführt | NOT TESTED | – |
