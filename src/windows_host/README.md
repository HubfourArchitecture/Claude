# Windows-Host (Variante C) – nicht implementiert

Es gibt bewusst keinen eigenen Streaming-Host. Die Gründe (Details und Quellen in `docs/ARCHITECTURE.md`):

1. WhatsApp Desktop für Windows ist seit 2025 nur ein WebView2-Wrapper um web.whatsapp.com. Das Streamen dieses Fensters liefert keine Funktion, die WhatsApp Web im Headset-Browser nicht auch hat.
2. Für die Quest 3 gibt es mit **Windows Mixed Reality Link** (GA seit 10/2025) bereits offizielles, verschlüsseltes PC-Streaming.
3. Ein eigener Stack wäre ein Projekt von mehreren Wochen: Windows Graphics Capture für genau ein Fenster, Hardware-H.264, WebRTC mit DTLS-SRTP und Pairing, Eingabe-Rückkanal, Audio und Mikrofon, ein UWP-Client für HoloLens und ein Android-Client für die Quest. Dazu kommt der Wartungsaufwand, und HoloLens 2 erhält nur noch bis 31.12.2027 Sicherheitsupdates.

Ein Bau ist erst dann gerechtfertigt, wenn Gerätetests zeigen, dass WhatsApp Web im Headset-Browser unbrauchbar ist **und** offizielle Remote-Werkzeuge nicht genügen. Anforderungen für diesen Fall: nur das WhatsApp-Fenster erfassen (`GraphicsCaptureItem` per HWND), nur LAN bzw. USB, gegenseitige Authentifizierung per Pairing-Code, kein Port ins Internet, Messung gegen die Zielwerte 1080p / 30 FPS / < 100 ms.
