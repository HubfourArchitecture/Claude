# HoloLens 2

**Gewählte Lösung: Variante A.** WhatsApp Web (https://web.whatsapp.com/) läuft im vorinstallierten Chromium-Edge und wird als Web-App installiert. Es gibt keinen eigenen Quellcode. Bereitstellung und Start übernehmen `scripts\DEPLOY_HOLOLENS.ps1` und `START_WHATSAPP_XR.cmd` über das Device Portal.

Variante B (eigene UWP-App) wird nur gebaut, wenn ein Gerätetest einen der Befunde aus `docs/ARCHITECTURE.md` Abschnitt 3 ergibt. Vorgaben dafür:

- Projekt unter `src/hololens2/app/` (C#, UWP, ARM64). Paketname `Hubfour.WhatsAppXR`.
- Keine WebView2 als Grundlage, weil sie auf HoloLens 2 nicht mehr unterstützt wird.
- Ein reiner Launcher (`Windows.System.Launcher.LaunchUriAsync`) darf nicht als WhatsApp-Client bezeichnet werden.
- `scripts\BUILD_HOLOLENS.ps1` erkennt das Projekt automatisch und baut mit MSBuild ARM64 Release SideloadOnly.
