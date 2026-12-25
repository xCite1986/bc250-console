# Phase 10 – GTA V (fPKG) unter KytyPS5-Native

## Rechtlicher Rahmen

Nur ein **selbst erstellter Dump eines eigenen Exemplars** (Disc oder gekaufte
digitale Lizenz) wird verwendet. Das KytyPS5-Projekt verteilt weder Spiele noch
Systemsoftware. Claude Code lädt **keine** Spiel- oder Firmware-Dateien herunter.
Die Datei wird vom Nutzer auf die Konsole kopiert.

## Offene Punkte – zuerst klären

| # | Frage | Warum |
|---|-------|-------|
| 1 | PS4- (`CUSA…`) oder PS5-Fassung (`PPSA…`)? | KytyPS5-Native ist auf PS5-Titel ausgelegt; PS4-Support im Fork unklar |
| 2 | Welches Eingabeformat akzeptiert `kyty_emulator --game`? | README nennt nur einen Pfad → vermutlich entpackter Ordner (eboot.bin, sce_sys/) |
| 3 | Kompatibilität von GTA V | Steht nicht auf der Liste getesteter Titel (GT7, Astro Bot, Stray, Dead Cells …) |
| 4 | Speicherbedarf > 8 GiB? | Dann zwingend `ttm.pages_limit=3670016` (Phase 5) + Swapfile |

## Ablauf (Claude Code)

1. `kyty_emulator --help` und Issues/Wiki des Repos auf Formate & GTA V prüfen.
2. fPKG-Typ identifizieren: `xxd -l 64 <datei>.pkg` (z. B. Magic `7F 43 4E 54` = PS4-PKG; PS5-Format abweichend – recherchieren).
3. Passendes **Open-Source-Entpack-Tool** für den PKG-Typ wählen und auf der
   Workstation oder der Konsole entpacken (nicht aus unbekannten Binär-Quellen).
4. Zielstruktur:
   ```
   ~/games/ps5/GTA V.ps5/
       eboot.bin
       sce_sys/param.json   (PS5) bzw. param.sfo (PS4)
       ...
   ```
5. Erst **direkt** testen, ohne Frontend und mit Logs:
   ```
   sudo bc250-oc game
   KYTY_NATIVE_GPU=1 kyty_emulator --game "$HOME/games/ps5/GTA V.ps5" 2>&1 | tee gta-native.log
   sudo bc250-oc menu
   ```
6. Bei Fehlern im Native-Modus Vergleichslauf mit `KYTY_NATIVE_GPU=0` (Vulkan-Fallback)
   und mit **24 CU** (`amdgpu.bc250_cc_write_mode=0` über den Fallback-Boot-Eintrag).
   Damit trennen wir Emulator-Probleme von 40-CU-Problemen.
7. Läuft es: In ES-DE neu einlesen (Start → Utilities → Rescan).

## Debug-Checkliste

- `journalctl -t bc250-oc -t bc250-watchdog -b`
- `~/.local/state/kyty/GTA V.ps5.log`
- `dmesg | grep -iE 'amdgpu|gpu reset|ring'` – GPU-Resets → OC-Profil senken
- Hänger beim Laden > 8 GiB → GTT prüfen (`cat /proc/cmdline`)
