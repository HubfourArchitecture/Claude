# Changelog

Format nach [Keep a Changelog](https://keepachangelog.com/de/1.1.0/).

## [Unreleased]

### Added
- Projektstruktur nach Auftrag (Abschnitt 7), `.gitignore` ohne Schlüssel, Sitzungsdaten oder lokale Konfiguration, `.gitattributes` (CRLF für Windows-Skripte).
- Architekturentscheidung „Variante A auf beiden Plattformen“ mit Quellen und Entscheidungstoren (`docs/ARCHITECTURE.md`).
- PowerShell-Module: Logging mit Datenschutz-Schwärzung, Device-Portal-Client mit SHA-256-Zertifikats-Pinning, CSRF, Multipart-Install und Statusabfrage, adb-Wrapper mit Parsern und gefiltertem Logcat.
- Skripte `SETUP`, `DIAGNOSTICS`, `BUILD_ALL`/`_HOLOLENS`/`_QUEST`, `DEPLOY_HOLOLENS`/`_QUEST`, `START_HOST`, `UNINSTALL` sowie der zentrale Starter `START_WHATSAPP_XR.cmd`.
- Browser-Capability-Probe (`tests/browser_probe`) mit Headless-Selbsttest.
- Pester-Tests (Unit und Integration gegen einen HTTPS-Device-Portal-Mock) und GitHub-Actions-CI auf Windows (PowerShell 5.1 und 7) sowie Ubuntu (Probe).
- Dokumentation: Kompatibilität (Recherche), Sicherheit, Installation und Anleitung, Testprotokoll.

### Noch nicht erledigt
- Sämtliche Gerätetests auf HoloLens 2 und Quest 3. Sie waren aus der Cloud-Sitzung nicht möglich, siehe `docs/TEST_REPORT.md`.
