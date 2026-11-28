# Meta Quest 3

**Gewählte Lösung: Variante A.** Die offizielle App „WhatsApp on Meta Quest“ von Meta aus dem Horizon Store wird genutzt. Es gibt keinen eigenen Quellcode. Prüfung und Start übernehmen `scripts\DEPLOY_QUEST.ps1` und `START_WHATSAPP_XR.cmd` über adb.

`scripts\DIAGNOSTICS.ps1` ermittelt, welche offiziellen Android-Intents die App auf dem Gerät bedient:

| Intent | Zweck |
|---|---|
| `ACTION_SEND` text/plain | Text an WhatsApp übergeben (Empfänger und Senden wählt die Benutzerin/der Benutzer) |
| `ACTION_SEND` image/*, application/pdf | Bilder und Dokumente teilen |
| `ACTION_VIEW` `https://wa.me/<nummer>?text=` | bestimmten Chat öffnen (offizielles Click-to-Chat) |

Eine Companion-App (Variante B, Kotlin, Paketname `at.hubfour.whatsappxr`, Projekt unter `src/metaquest3/app/`) ist nur sinnvoll, wenn diese Intents auf der Quest bedient werden **und** ein konkreter Bedarf besteht, etwa Fotos aus einer Baustellen-App teilen. `scripts\BUILD_QUEST.ps1` und `DEPLOY_QUEST.ps1` sind dafür bereits vorbereitet.
