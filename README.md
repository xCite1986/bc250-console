# BC-250 Console

Macht aus einer **AMD BC-250** (Mining-Platine mit beschnittenem PS5-Chip) eine
Wohnzimmer-Konsole: Einschalten → Spielauswahl → spielen. Bedienung komplett mit dem
Controller, ohne Desktop und ohne Steam.

- **Basis:** Arch Linux minimal, eigener Kernel `linux-bc250`, systemd-boot mit UKI, Boot ohne Wartezeit
- **PS5:** [KytyPS5-Native](https://github.com/superkeka/KytyPS5-Native), das Spiele direkt auf der GPU ausführt
- **Weitere Systeme:** PS4 (shadPS4), Switch (Eden), Xbox (xemu), Xbox 360 (Xenia Canary), PS3 (RPCS3), PS2 (PCSX2)
- **Hardware-Unlocks:** 24 / 36 / 40 Compute Units und 8 statt 6 CPU-Kerne, jeweils mit automatischem Rückfall
- **Temperaturabhängiges Übertakten:** Profil je nach Starttemperatur, Temperaturlimit im Chip, Notabschaltung bei 95 °C
- **Bedienung:** ES-DE mit Einstellungs-Menü samt Hilfetexten, Leistungsanzeige, Bildratenbegrenzer
- **Daten:** Samba-Freigaben, Eingangsordner, USB-Import, Webpanel, statische IP mit DHCP-Rückfall

> **Status: experimentell.** Die Skripte sind vollständig, aber noch nicht auf jeder Platine
> erprobt. Stellen mit `TODO(Claude Code)` müssen auf echter Hardware geprüft werden.

## ⚠️ Bevor du anfängst

- **Keine Spiele, Keys, BIOS oder Firmware.** Dieses Projekt enthält nichts davon und lädt nichts davon.
  Verwende nur Dumps von Spielen und Geräten, die dir gehören.
- **Eigenes Risiko.** BIOS-Flash, Übertakten, Unlocks: Die Platine kann instabil werden, überhitzen
  oder sich aufhängen. Nach einem SMU-Hänger hilft **nur Strom trennen**, kein normaler Neustart.
- **Phase 1 löscht den Ziel-Datenträger vollständig.**
- Nicht verbunden mit AMD, Sony, Nintendo oder Microsoft. Markennamen dienen nur der Beschreibung.

## Was du brauchst

| Teil | Hinweis |
|---|---|
| AMD BC-250 | mit Modded BIOS P3.00 |
| Netzteil | ≥ 300 W, 12 V, PCIe 8-Pin |
| Kühlung | Lüfter mit Shroud, frische Wärmeleitpaste. Pflicht bei 36/40 CU |
| NVMe-SSD | 1–2 TB (große Spiele brauchen ~100 GB, zum Entpacken doppelt so viel) |
| USB-Bluetooth-Stick | die BC-250 hat kein Bluetooth und kein WLAN |
| Netzwerkkabel, USB-Stick für das Arch-ISO, Monitor, Controller | |

## Installation

### 0. Handgriffe an der Platine

1. **BIOS:** Modded P3.00 flashen (z. B. [TuxThePenguin0/bc250-bios](https://gitlab.com/TuxThePenguin0/bc250-bios)),
   danach **CMOS löschen**. Einstellungen: VRAM **512 MB (dynamisch)**, IOMMU **Disabled**, Boot UEFI.
2. **Arch-Live-ISO** booten. Bei schwarzem Bild im Bootmenü `e` drücken und `nomodeset` anhängen.
3. Im Live-System: `passwd` setzen, mit `ip -br a` die IP ablesen.
4. Auf dem PC: `ssh-copy-id root@<IP>`.

### 1. Konfiguration

```bash
git clone https://github.com/xCite1986/bc250-console.git && cd bc250-console
cp config/bc250.conf.example config/bc250.conf
$EDITOR config/bc250.conf          # alle <…>-Platzhalter ausfüllen
```

Die statische IP muss **außerhalb des DHCP-Bereichs** deines Routers liegen.
`config/bc250.conf` enthält Passwörter und ist in `.gitignore`.

### 2. Phasen ausführen

Entweder automatisch mit [Claude Code](https://claude.com/claude-code), das `CLAUDE.md` als
Arbeitsanweisung liest:

> Lies CLAUDE.md. Die BC-250 hängt im Live-ISO unter <IP>. Starte mit Phase 1.

Oder von Hand, Phase für Phase:

```bash
CONFIRM_WIPE=/dev/nvme0n1 ./deploy.sh 01   # Arch installieren (LÖSCHT die SSD)
./deploy.sh 02                             # Netzwerk (danach TARGET_HOST = statische IP)
./deploy.sh 03                             # Pakete
./deploy.sh 04                             # Kernel bauen (1–2 h, läuft in tmux)
./deploy.sh 05                             # Boot, Unlocks, Swap → Reboot
./deploy.sh verify
./deploy.sh 06                             # KytyPS5-Native
./deploy.sh 07                             # Governor & OC
./deploy.sh 08                             # Autologin → gamescope → ES-DE
./deploy.sh 08b                            # Menü, Bluetooth, Samba, USB, Webpanel, HUD
./deploy.sh 08c                            # weitere Emulatoren
./deploy.sh 09                             # Härtung
```

Nach jedem Neustart: `./deploy.sh verify`.

### 3. Recheneinheiten freischalten

Der erste Start läuft mit 24 CU (Werkszustand). Danach stufenweise, **mit Zugang zum Stromstecker**:

```bash
ssh root@<IP> bc250-cu-set 36 && ssh root@<IP> reboot   # dann ./deploy.sh verify
ssh root@<IP> bc250-cu-set 40 && ssh root@<IP> reboot   # dann ./deploy.sh verify
```

`bc250-cu-guard` prüft nach jedem Wechsel 120 s lang, ob die SMU antwortet, und schaltet sonst
automatisch auf 24 CU zurück.

| Modus | Wann |
|---|---|
| 24 CU | Werk, am kühlsten |
| 36 CU | PS5-Anzahl, bei Project Ariel stabil getestet, ~20–27 % schneller als 24 |
| 40 CU | alles, bis ~180 W, nicht jede Platine ist stabil |

## Bedienung

| Was | Wie |
|---|---|
| Einstellungen | ES-DE → System **„Einstellungen“**. Jeder Eintrag hat einen Hilfetext |
| Controller koppeln | Einstellungen → „Controller koppeln“, dann den Kopplungsmodus am Controller aktivieren |
| Leistungsanzeige | Einstellungen → Leistungsanzeige aus / kompakt / voll |
| Bildratenbegrenzer | Einstellungen → Bildrate unbegrenzt / 30 / 40 / 60 fps |
| Übertakten | Einstellungen → OC-Modus Auto / Leise / Max |
| Spiele kopieren | `\\bc250-konsole\spiele\<system>\` · USB-Stick mit `SPIELE/<system>/` · rsync/SFTP |
| fPKG | in `\\bc250-konsole\eingang\` legen (Entpacker in `PKG_EXTRACT_CMD` eintragen) |
| Keys / BIOS / Firmware | `\\bc250-konsole\bios\<system>\` (aus eigenen Geräten) |
| Webpanel | `http://<IP>:8080/?t=<TOKEN>`: Status, Meldungen, alle Einstellungen mit Hilfetexten |
| Neustart / Aus | ES-DE → Start → Quit |
| Notfall-Boot (Stock-Kernel, 24 CU) | beim Einschalten Leertaste halten → `zz-stock-fallback` |

PS5-Spiele liegen als Ordner `~/games/ps5/<Name>.ps5/` mit `eboot.bin` und `sce_sys/`.
Weitere Systeme: siehe [docs/EMULATOREN.md](docs/EMULATOREN.md).

## Aufbau

```
CLAUDE.md                  Arbeitsanweisung für Claude Code (Regeln, Phasen, offene Prüfungen)
deploy.sh                  PC → SSH → Phase ausführen
config/bc250.conf.example  alle Einstellungen
scripts/                   01 … 09 Phasen, verify.sh, lib.sh
files/                     installierte Werkzeuge (bc250-*, kyty-run, Webpanel, Menü-Einträge)
docs/                      EMULATOREN.md, GTA5-fpkg.md, PROGRESS.md
```

## Bekannte Einschränkungen

- 8 Kerne erst nach einem **Warm**-Reboot. Ein Kaltstart läuft mit 6 Kernen; einen automatischen Neustart gibt es bewusst nicht (Bootloop-Gefahr).
- `linux-bc250` wird nicht über pacman aktualisiert. Für einen neuen Kernel Phase 4 neu ausführen.
- KytyPS5-Native ist experimentell. Nur wenige Titel sind getestet.
- Xbox 360 unter Linux ist experimentell. Für Xbox One/Series gibt es keinen brauchbaren Emulator.

## Danksagung

Dieses Projekt setzt nur Arbeit anderer zusammen und lädt diese Projekte während der Installation aus ihren eigenen Quellen:

- [KytyPS5-Native](https://github.com/superkeka/KytyPS5-Native) (GPL-2.0), basierend auf [Kyty](https://github.com/InoriRus/Kyty)
- [bc250-40cu-unlock](https://github.com/duggasco/bc250-40cu-unlock) (40-CU-Patch)
- [bc250-core-cu-unlock](https://github.com/GabriWar/bc250-core-cu-unlock) (8 Kerne)
- [bc250_smu_oc](https://github.com/bc250-collective/bc250_smu_oc), [cyan-skillfish-governor](https://github.com/filippor/cyan-skillfish-governor)
- [Project Ariel](https://github.com/Wellinator/project-ariel): CU-Forschung und SMU-Messungen
- [AMD BC-250 Docs](https://elektricm.github.io/amd-bc250-docs/) und die BC-250-Community
- ES-DE, gamescope, MangoHud, shadPS4, Eden, xemu, Xenia Canary, RPCS3, PCSX2

## Lizenz

[MIT](LICENSE) für die Skripte und Dokumente in diesem Repository. Die oben genannten Projekte
stehen unter ihren eigenen Lizenzen und sind hier nicht enthalten.
