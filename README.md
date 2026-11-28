# WhatsApp XR – HoloLens 2 & Meta Quest 3

Projekt der Hubfour Architecture CT GmbH: WhatsApp im Mixed-Reality-Arbeitsalltag nutzen, ohne die Brille abzunehmen. Eigenständiges Projekt ohne Verbindung zu WhatsApp oder Meta, ausschließlich über offizielle Clients und Schnittstellen.

## Aktueller Stand (2026-11-28)

| Bereich | Stand |
|---|---|
| Architektur | Entschieden auf Basis von Recherche: **Variante A auf beiden Plattformen**. HoloLens 2: WhatsApp Web in Edge als Web-App. Quest 3: offizielle WhatsApp-App von Meta. Kein eigener Streaming-Host. Begründung und Entscheidungstore: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Werkzeuge | Fertig: Diagnose, Setup, Deploy, Start, Deinstallation, Device-Portal-Client mit Zertifikats-Pinning, adb-Hilfen, Browser-Capability-Probe |
| Gerätetests | **Noch keine.** Die Entwicklung lief in einer Cloud-Sitzung ohne Zugriff auf PC, USB und Geräte. Siehe [docs/TEST_REPORT.md](docs/TEST_REPORT.md) |
| Eigene XR-App | **Bewusst nicht gebaut.** Nach aktueller Faktenlage würde sie nur Edge oder die offizielle App umhüllen. Sie wird erst gebaut, wenn ein Gerätetest einen Bedarf belegt |

### Nächster Schritt

Claude Code **lokal auf dem Windows-PC** ausführen, an dem HoloLens 2 und Quest 3 hängen. Dann:

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\SETUP.ps1
```

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\DIAGNOSTICS.ps1
```

Danach die Checkliste in [docs/TEST_REPORT.md](docs/TEST_REPORT.md#3-checkliste-gerätetest-phase-2) abarbeiten und die Ergebnisse eintragen.

## Schnellstart für Anwenderinnen und Anwender

1. Einmalig einrichten: [docs/INSTALLATION.md](docs/INSTALLATION.md) (HoloLens: Abschnitt 5, Quest: Abschnitt 6).
2. Im Alltag: WhatsApp direkt im Headset starten oder am PC `START_WHATSAPP_XR.cmd` doppelklicken. Der Starter erkennt die angeschlossenen Geräte.

## Dokumentation

| Dokument | Inhalt |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Entscheidung, Begründung mit Quellen, Entscheidungstore für Variante B/C, Komponenten |
| [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md) | Recherche je Plattform, erwartete Funktionsmatrix, Platz für den Gerätebefund |
| [docs/SECURITY.md](docs/SECURITY.md) | Umsetzung jeder Sicherheitsvorgabe, Vertrauensgrenzen, bewusste Ausnahmen |
| [docs/INSTALLATION.md](docs/INSTALLATION.md) | Einrichtung PC und Geräte, Kurzanleitung |
| [docs/TEST_REPORT.md](docs/TEST_REPORT.md) | tatsächliches Testprotokoll, Gerätetest-Checkliste |
| [CLAUDE.md](CLAUDE.md) | Arbeitsanweisung für die Weiterentwicklung mit Claude Code |

## Struktur

```
START_WHATSAPP_XR.cmd     zentraler Starter
scripts/                  SETUP, DIAGNOSTICS, BUILD_*, DEPLOY_*, START_HOST, UNINSTALL
src/shared/powershell/    gemeinsame Module (Logging/Schwärzung, Device Portal, adb)
src/shared/ui/            Design-Tokens
src/hololens2/            Plattformnotizen; Platz für Variante B (src/hololens2/app)
src/metaquest3/           Plattformnotizen; Platz für Variante B (src/metaquest3/app)
src/windows_host/         Bewertung Variante C (nicht implementiert)
tests/                    Pester-Tests, Device-Portal-Mock, Browser-Probe
config/                   Beispielkonfiguration (lokale Werte in *.local.json, nicht versioniert)
build/ deployment/ logs/  Ausgaben (nicht versioniert)
```

## Nicht unterstützt bzw. offen (Übersicht)

- **Benachrichtigungen bei geschlossenem Fenster auf HoloLens 2:** offen. Ohne inoffizielle API lässt sich kein eigener Benachrichtigungsdienst bauen.
- **Videoanrufe in der Quest-App:** laut Meta nicht im Funktionsumfang. Fallback WhatsApp Web im Quest-Browser ist zu testen.
- **Eigene Bedienleiste über WhatsApp:** nicht umgesetzt. Sie würde einen Eingriff in die WhatsApp-Oberfläche erfordern; die Fensterverwaltung liefern beide Betriebssysteme selbst.
- **Dauerhafte Überlagerung anderer XR-Apps auf der Quest:** nur so weit, wie Horizon OS Panels neben immersiven Apps zulässt.
- **HoloLens 2:** Sicherheitsupdates enden am 31.12.2027.

## Lizenz

Proprietär, siehe [LICENSE](LICENSE). „WhatsApp“ ist eine Marke der WhatsApp LLC. Die Namensnennung dient nur der Beschreibung der Kompatibilität.
