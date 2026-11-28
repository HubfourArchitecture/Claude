# CLAUDE.md – Arbeitsanweisung für Claude Code

Projekt: WhatsApp XR (HoloLens 2, Meta Quest 3). Zielpfad auf dem Entwicklungsrechner: `D:\Claude\WhatsApp_XR` (die Skripte sind pfadunabhängig).

## Harte Regeln (aus dem Auftrag, nicht verhandelbar)

- Nur offizielle WhatsApp-Clients: offizielle App, WhatsApp Web, WhatsApp Desktop. Kein Reverse Engineering, keine inoffiziellen Bibliotheken (z. B. Baileys, whatsapp-web.js), keine Business API, keine Injektion in web.whatsapp.com.
- Keine Nachrichteninhalte, QR-Codes, Sitzungsdaten oder Zugangsdaten in Logs, Git oder auf fremden Servern. Alles Geloggte läuft über `Write-XrLog` / `Add-XrResult`, die `Protect-XrText` anwenden.
- Keine Testnachrichten an reale Kontakte ohne ausdrückliche Freigabe. Nur synthetische Testdaten.
- Keine Änderungen an Firewall, Execution Policy (nur prozessweit `Bypass`), URL-ACLs, Zertifikatsspeichern oder Gerätesicherheit. TLS-Prüfung nie abschalten: Für das Device Portal gilt SHA-256-Pinning.
- APKs nur selbst gebaut oder aus dem Meta Horizon Store. Nie von Downloadportalen.
- **Keine erfundenen Ergebnisse.** Status nur PASS / FAIL / BLOCKED / NOT TESTED / UNSUPPORTED, und nur für tatsächlich Ausgeführtes. Erwartungen gehören nach `docs/COMPATIBILITY.md` (Teil A.4), Ergebnisse nach `docs/TEST_REPORT.md`.

## Wo wir stehen

Siehe `README.md` („Aktueller Stand“) und `docs/TEST_REPORT.md`. Kurz: Architektur A/A ist entschieden, Werkzeuge sind fertig, **Gerätetests fehlen vollständig**.

## Nächste Schritte (lokal auf Windows)

1. `scripts\SETUP.ps1`, danach `scripts\DIAGNOSTICS.ps1`. Die Tabelle aus `logs\diagnostics_*.md` nach `docs/COMPATIBILITY.md` Teil B übernehmen.
2. Abweichungen der Device-Portal-Annahmen prüfen (Base64 für „hex64“, Präfix `auto-`, `CSRF-Token`). Bei Abweichung `src/shared/powershell/WhatsAppXR.Wdp.psm1` **und** `tests/mocks/wdp_mock.mjs` anpassen.
3. Checkliste Phase 2 aus `docs/TEST_REPORT.md` mit dem Benutzer durchgehen. Verknüpfung, Anrufe und Handtracking erfordern eine Person am Headset.
4. Anhand der Entscheidungstore in `docs/ARCHITECTURE.md` Abschnitt 3 entscheiden, ob B oder C nötig ist. Ohne gemessenen Befund keine eigene App.
5. Nach jedem Schritt `README.md` (Stand), `docs/TEST_REPORT.md` und `CHANGELOG.md` aktualisieren.

## Unterbrechen nur bei

Administrativer Freigabe, physischer Gerätebestätigung (Pairing-PIN, USB-Debugging), WhatsApp-Kontoverknüpfung und sicherheitsrelevanten Systemänderungen. Ist eine Plattform blockiert, an der anderen weiterarbeiten.

## Konventionen

- PowerShell: kompatibel mit 5.1 und 7, **nur ASCII** in `.ps1/.psm1` (5.1 liest BOM-lose Dateien als ANSI), CRLF (über `.gitattributes`). Keine Ternary- oder `??`-Operatoren.
- Neue Funktionen kommen in die Module unter `src/shared/powershell`, mit Pester-Test unter `tests/pester`.
- Tests lokal ausführen:

```bash
pwsh -NoProfile -Command "Invoke-Pester tests/pester -Output Detailed"
```

```bash
node tests/browser_probe/run_headless.mjs
```

- Eigene App-Pakete heißen `Hubfour.WhatsAppXR*` (HoloLens) bzw. `at.hubfour.whatsappxr` (Quest), damit `UNINSTALL.ps1` nur diese entfernt.
- Dokumentation auf Deutsch, Skriptausgaben auf Englisch.
