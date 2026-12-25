# CLAUDE.md – BC-250 Konsole (KytyPS5-Native, ohne Steam)

Du richtest per SSH eine AMD-BC-250-Platine als Selfmade-Konsole ein.
Der Nutzer gibt dir die IP. Du arbeitest die Phasen selbstständig ab, prüfst jede
Phase mit `./deploy.sh verify` bzw. phasenspezifischen Checks und hältst
den Fortschritt in `docs/PROGRESS.md` fest (Datum, Phase, Ergebnis, Abweichungen).

Sprache gegenüber dem Nutzer: Deutsch, knapp, produktionsreif.

## Ziel

Einschalten → Bootlogo-frei in gamescope + ES-DE → PS5-Spielauswahl →
Start über `kyty-run` (temperaturabhängiges OC) → zurück ins Menü.
40 CU + 8 Kerne aktiv. Statische IP mit DHCP-Fallback. **Kein Steam.**

## Architektur

| Ebene | Lösung |
|---|---|
| OS | Arch Linux minimal (kein Desktop), systemd-networkd, kein ZRAM |
| Kernel | `linux-bc250` = Arch-PKGBUILD + duggasco-40CU-Patch + Kyty-amdgpu-Patches |
| Fallback | Stock-`linux` als UKI `zz-stock-fallback.efi` (24 CU, Textmodus) |
| Boot | systemd-boot, UKI, `timeout 0` (Leertaste = Menü) |
| Session | getty-Autologin tty1 → `gamescope` → ES-DE |
| Spiele | `~/games/ps5/<Name>.ps5/` (Ordner = Spiel) |
| OC | Governor im Menü; beim Spiel: Governor aus, festes Profil nach Starttemperatur, SMU-Limit, Watchdog |

## Phasen

| # | Skript | Wo / als | Bestätigung nötig |
|---|---|---|---|
| 0 | Manuell (Nutzer): Hardware, BIOS, Live-ISO, `passwd`, SSH-Key | – | – |
| 1 | `01-install-arch.sh` | Live-ISO, root | **JA – Datenträger wird gelöscht** |
| 2 | `02-network.sh` | root | IP-Wechsel ankündigen |
| 3 | `03-base.sh` | root | – |
| 4 | `04-kernel.sh` (tmux, 1–2 h) | root | – |
| 5 | `05-boot-unlock.sh` + Reboot (startet mit 24 CU) | root | Reboot ankündigen |
| 5b | CU-Stufen: `bc250-cu-set 36` → Reboot → `verify` → `bc250-cu-set 40` → Reboot → `verify` | root | **JA – Nutzer muss am Stromstecker sein** |
| 6 | `06-kyty.sh` | root | – |
| 7 | `07-thermal-oc.sh` | root | – |
| 8 | `08-frontend-autoboot.sh` + Reboot | root | – |
| 8b | `08b-bedienung.sh` (Einstellungs-Menü, Bluetooth, Samba, Eingang, USB, Webpanel) | root | – |
| 8d | in 8b enthalten: Leistungsanzeige (gamescope `--mangoapp`), Bildratenbegrenzer, Hilfetexte | – | – |
| 8c | `08c-emulatoren.sh` (shadPS4, Eden, xemu, Xenia, RPCS3, PCSX2) | root | – |
| 9 | `09-finalize.sh` | root | JA (entfernt NOPASSWD) |
| 10 | `docs/GTA5-fpkg.md` | gamer | Nutzer liefert eigenen Dump |

Vorher: `cp config/bc250.conf.example config/bc250.conf` und ausfüllen (Datei ist in `.gitignore`).
Aufruf von der Workstation: `./deploy.sh 03` (liest `config/bc250.conf`).
Phase 1: `CONFIRM_WIPE=/dev/nvme0n1 ./deploy.sh 01` – **nur nach ausdrücklichem OK vom Nutzer.**
Nach Phase 1 bleibt `TARGET_USER=root` (nur Key-Login); nach Phase 2 `TARGET_HOST` auf die statische IP setzen.

## Harte Regeln

1. **Niemals BIOS/Firmware flashen** und keine SPI-Schreibzugriffe. BIOS macht der Nutzer manuell.
2. Vor jedem destruktiven Schritt (Partitionieren, Bootloader überschreiben,
   Stock-Kernel entfernen) den Nutzer fragen. Stock-Kernel + Fallback-UKI **immer** behalten.
3. **Kein Auto-Reboot-Loop** für den 8-Kern-Unlock (bekannte Bootloop-Gefahr).
4. Thermik: Bei Tests `sensors` mitloggen. Edge > 90 °C → Test abbrechen, Profil senken.
   Referenz: 40 CU @ 2 GHz ≈ 181 W / 96 °C. Sicherer Default 1500 MHz @ 900 mV.
5. Nie zwei Frequenz-Controller gleichzeitig (Governor + manuelles OD + Kyty).
5a. **CU-Konfiguration nur über `bc250-cu-set` (Presets 24/36/40).** Keine eigenen Register-
    oder Masken-Experimente. Grund (Project Ariel, `research/bc250-cu-count/board-results.md`,
    2026-12-12): ein falsch geschriebenes RLC-Register (`RLC_MAX_PG_WGP`) hängte die SMU auf;
    danach half kein Warm-Reboot, nur Strom trennen. Lücken in Masken waren NICHT die Ursache.
    `DISABLE_CU` nur mit `CU_CUSTOM_OK=1`, nach Health-Test, und nur wenn der Nutzer am Strom ist.
5b. Nach jedem CU-Wechsel prüft `bc250-cu-guard` die SMU (120 s) und fällt sonst auf 24 zurück.
    Meldet er einen Fehler: den Nutzer bitten, den Strom zu trennen – kein `reboot` per SSH versuchen.
6. Keine Spiel-, BIOS-, Key- oder Firmware-Dateien aus dem Netz laden (Ausnahme: offizielles PS3-Update von Sony, nur wenn der Nutzer es verlangt).
7. Vor jedem Kernel-Build prüfen, ob die Patches sauber anwenden (`patch --dry-run`).
8. Wenn eine Annahme in den Skripten nicht stimmt (markiert mit `TODO(Claude Code)`),
   Quelle prüfen, Skript korrigieren, in `PROGRESS.md` dokumentieren.

## Offene Verifikationen (TODOs in den Skripten)

- `KytyPS5-Native/tools/bc250-amdgpu`: Patch-Dateien oder DKMS? Mit 40-CU-Patch kombinierbar?
- Kyty Native-Modus mit 40 statt 24 CU stabil? A/B-Test mit Fallback-Boot.
- Governor-Paketname/Config-Schlüssel (`cyan-skillfish-governor-smu` vs. `-tt`).
- `pp_od_clk_voltage`-Syntax für Cyan Skillfish (`s 1`, `vc 0`, `c`) gegen Kernel-Quellcode prüfen.
- `bc250_smu_oc`: Installation, Temperaturlimit, Boot-Service.
- 8-Kern-ACPI-Fix (`bc250-acpi-fix.sh`) und GPU-Telemetrie-Patch.
- ES-DE-Paketname im AUR; Verhalten von Ordnern mit Endung `.ps5`; Format von `es_settings.xml`.
- ES-DE in gamescope: startet `xterm` aus dem Einstellungs-Menü sichtbar im Vordergrund?
- Phase 8c: Release-Asset-Muster je Emulator, Eden-Bezugsquelle (offiziell, kein Snap), ES-DE-Find-Rules.
- fPKG-Entpacker für `PKG_EXTRACT_CMD` (Open Source, verifiziert) – bis dahin leer lassen.
- Webpanel nur im LAN; kein Port-Forwarding am Router.
- `disable_cu`-Listenformat des duggasco-Patches (für Preset 36: `0.1.4,1.1.4`).
- Kyty Native bei 36 vs. 40 CU: Laufen PS5-Titel mit 36 (PS5-Zahl) stabiler? A/B-Test.
- gamescope: `--mangoapp` vorhanden? Property `GAMESCOPE_FPS_LIMIT` per `xprop` wirksam?
- mangoapp: übernimmt es Config-Änderungen live (sonst Neustart in `bc250-hud` nötig)?
- ES-DE zeigt `<desc>` aus `~/ES-DE/gamelists/einstellungen/gamelist.xml` als Hilfetext?

## Quellen

- KytyPS5-Native: https://github.com/superkeka/KytyPS5-Native
- 40-CU-Patch: https://github.com/duggasco/bc250-40cu-unlock
- 8-Kern / 40-CU-Persistenz: https://github.com/GabriWar/bc250-core-cu-unlock
- BC-250-Doku: https://elektricm.github.io/amd-bc250-docs/
- SMU-OC: https://github.com/bc250-collective/bc250_smu_oc
- Governor: https://github.com/filippor/cyan-skillfish-governor (Branch smu)
- CU-Forschung & SMU-Hänger: https://github.com/Wellinator/project-ariel (`research/bc250-cu-count*`)
