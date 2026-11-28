# Sicherheit und Datenschutz

Die Tabelle zeigt, wie jede Vorgabe aus Abschnitt 9 des Auftrags umgesetzt ist.

| Vorgabe | Umsetzung |
|---|---|
| Keine Cloud-Zwischenserver für Nachrichten | Variante A: Nachrichten laufen nur zwischen Headset und WhatsApp-Infrastruktur. Kein eigener Server, kein Streaming-Host. |
| Keine Weitergabe von Zugangsdaten | Device-Portal-Zugangsdaten werden per `Get-Credential` abgefragt, nur im Speicher gehalten und nur per HTTPS an das Gerät gesendet (`Connect-XrWdp` verweigert HTTP). WhatsApp-Zugangsdaten verarbeitet das Projekt gar nicht. |
| Keine Protokollierung von Nachrichteninhalten | Die Werkzeuge lesen keine WhatsApp-Daten. `Get-XrPackageLogcat` liest nur Lifecycle- und Crash-Zeilen des eigenen Pakets (ActivityManager/AndroidRuntime), nie ungefiltertes Logcat. |
| Keine QR-Codes/Sitzungsschlüssel in Logs | Weder QR-Codes noch Sitzungsdaten werden je erfasst. `Protect-XrText` schwärzt zusätzlich jede Logzeile: Telefonnummern, Ziffernfolgen ≥ 9, WhatsApp-JIDs, `password=`/`token=`/`cookie=`, `Authorization`-Header. |
| Keine unverschlüsselten Remote-Verbindungen | Device Portal nur per HTTPS mit **SHA-256-Zertifikats-Pinning** (Trust on First Use: Fingerabdruck wird angezeigt, Benutzer bestätigt ihn nach Abgleich mit `https://<gerät>/devicepair.htm`). Die TLS-Prüfung wird **nie** abgeschaltet. adb läuft lokal über USB. |
| Keine öffentlich erreichbaren Ports | Der Probe-Server (`START_HOST.ps1`) bindet ausschließlich an `http://localhost`. Die Quest erreicht ihn über `adb reverse` (USB); die Weiterleitung wird beim Beenden wieder entfernt. |
| Keine Abschaltung von Sicherheitsmechanismen | Keine Änderungen an Firewall, URL-ACLs, Zertifikatsspeichern des Systems, Gerätesicherheit oder Edge-Flags. |
| Keine unkontrollierten System-/Firewall-Änderungen | `SETUP.ps1` ist ohne `-Install` rein lesend. Mit `-Install` fragt es pro Werkzeug nach und installiert nur über `winget` aus der offiziellen Quelle. `DIAGNOSTICS.ps1` ist rein lesend. |
| Keine Testnachrichten an reale Kontakte | Kein Skript sendet Nachrichten. Die Probe erzeugt nur synthetische lokale Benachrichtigungen. |
| Keine WhatsApp-Kontodaten für Entwicklung | Die Verknüpfung erfolgt ausschließlich durch die Benutzerin/den Benutzer am Gerät. Tests verwenden synthetische Daten. |
| Keine Geheimnisse in Git | `.gitignore` schließt `*.pfx`, `*.p12`, `*.jks`, `*.keystore`, `*.pem`, `*.key`, `*.clixml`, `.env*`, `config/*.local.json`, Logs, Build-Ausgaben, Browser-Profile und HAR-Dateien aus. Ein Pester-Test prüft, dass keine Schlüsseldateien im Repository liegen. |

## Bewusste, transparente Ausnahmen

- **`-ExecutionPolicy Bypass` im Starter (`START_WHATSAPP_XR.cmd`)** gilt nur für den einen gestarteten PowerShell-Prozess. Die Systemrichtlinie (auf Windows-Clients standardmäßig `Restricted`) bleibt unverändert. Alternative: Skripte signieren und `AllSigned` verwenden.
- **Gepinnter Zertifikats-Fingerabdruck und Geräteadresse** werden in `config\whatsapp_xr.local.json` gespeichert. Das ist nicht geheim und von Git ausgeschlossen.
- **Web Speech API (Probe-Test „Spracheingabe“)**: Chromium-basierte Browser können die Spracherkennung an einen Cloud-Dienst des Browserherstellers senden. Der Test läuft nur auf Knopfdruck, und der erkannte Text wird nicht gespeichert.
- **Mixed-Reality-Live-Vorschau** (optional, um einen QR-Code am PC anzuzeigen): nur ansehen, nicht aufnehmen. `DIAGNOSTICS.ps1` startet keine Aufnahme.

## Vertrauensgrenzen

```
[Headset] <== TLS ==> [WhatsApp-Server]          (offiziell, Ende-zu-Ende verschlüsselt)
[PC-Werkzeuge] <== USB + HTTPS, gepinnt ==> [HoloLens Device Portal]
[PC-Werkzeuge] <== USB (adb) ==> [Quest]
```

Die Werkzeuge stehen außerhalb des WhatsApp-Datenpfads. Eine Kompromittierung des PCs gibt Zugriff auf das Device Portal, wenn die Zugangsdaten eingegeben werden. Daher bekommt das Device-Portal-Konto ein eigenes, starkes Passwort (≥ 12 Zeichen), und das Portal wird nach der Entwicklung deaktiviert (Einstellungen > Für Entwickler).

## Datenschutz (DSGVO)

Der Betrieb von WhatsApp im Unternehmen ist eine eigene datenschutzrechtliche Frage (Kontaktabgleich, Auftragsverarbeitung durch Meta). Das Projekt verändert daran nichts. Die Freigabe durch die Datenschutzverantwortlichen der Hubfour Architecture CT GmbH ist **nicht** Teil dieses Repositorys und sollte vor dem produktiven Einsatz vorliegen.
