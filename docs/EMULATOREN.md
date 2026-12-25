# Emulatoren auf der BC-250 (Stand Dezember 2026)

Alle Emulatoren laufen über ES-DE. Spiele kommen nach `~/games/<system>/`
(Freigabe `\\bc250-konsole\spiele`). Nur eigene Dumps, Keys und Firmware verwenden.

| System | Emulator | Erwartung auf der BC-250 | Ordner |
|---|---|---|---|
| PS5 | KytyPS5-Native | einzelne Titel mit 60 fps, experimentell | `ps5/<Name>.ps5/` |
| PS4 | shadPS4 | Vulkan, wachsende Kompatibilität | `ps4/` |
| Switch 1 | Eden (Alternative: Citron Neo) | gut, CPU-lastig | `switch/` (.nsp/.xci) |
| Switch 2 | Eglantine | sehr experimentell, standardmäßig aus | `switch2/` |
| Xbox (Original) | xemu | gut | `xbox/` (.iso) |
| Xbox 360 | Xenia Canary (Linux-Build) | experimentell, viele Titel starten nicht | `xbox360/` |
| Xbox One / Series | – | kein brauchbarer Emulator | – |
| PS3 | RPCS3 | gut, CPU-lastig → profitiert von 8 Kernen | `ps3/` |
| PS2 | PCSX2 | sehr gut | `ps2/` |

## OC und Governor

- **Kyty (PS5):** Governor aus, festes Profil, wie in Phase 7 beschrieben.
- **Alle anderen:** Sie laufen über die normale Vulkan-Schnittstelle (RADV).
  Der Governor bleibt an und regelt dynamisch. Kein Konflikt.
- CPU-lastige Emulatoren (RPCS3, Eden, Xenia) profitieren vom 8-Kern-Unlock mehr als von 40 CU.

## Ersteinrichtung pro Emulator (einmalig, Maus + Tastatur)

1. Maus und Tastatur per USB anstecken und den Emulator einmal aus ES-DE starten.
   Er öffnet seine eigene Oberfläche in gamescope.
2. Keys/Firmware/BIOS aus `~/bios/<system>/` importieren.
3. Controller-Belegung prüfen. SDL-Controller werden meist automatisch erkannt.
4. Vollbild und Beenden per Hotkey einstellen (z. B. Select+Start).

TODO(Claude Code): Für jeden Emulator die Config-Pfade ermitteln und die
Grundeinstellungen per Skript setzen (Vollbild, Vulkan, Pfade auf `~/bios`).
