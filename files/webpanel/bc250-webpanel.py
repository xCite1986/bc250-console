#!/usr/bin/env python3
"""BC-250 Webpanel – nur Python-Stdlib. Läuft als Konsolen-User,
Root-Aktionen ausschließlich über `sudo bc250-admin` (Whitelist).
Zugriff: http://<host>:<port>/?t=<WEBPANEL_TOKEN>  (Token wird als Cookie gespeichert)
"""
import html, json, os, shlex, subprocess, http.server, urllib.parse
from http.cookies import SimpleCookie

def load_conf(path="/etc/bc250/bc250.conf"):
    out = subprocess.run(["bash", "-c", f"source {shlex.quote(path)}; "
                          "echo $WEBPANEL_PORT; echo $WEBPANEL_TOKEN; echo $GAMES_ROOT; echo $INBOX_DIR"],
                         capture_output=True, text=True, check=True).stdout.split("\n")
    return {"port": int(out[0]), "token": out[1], "games": out[2], "inbox": out[3]}

CONF = load_conf()
ACTIONS = {  # Button-ID -> bc250-admin-Argumente
    "bt-pair": ["bt-pair"], "bt-forget": ["bt-forget"], "rescan": ["rescan"],
    "oc-auto": ["oc-mode", "auto"], "oc-quiet": ["oc-mode", "quiet"], "oc-max": ["oc-mode", "max"],
    "cu-40": ["cu-mode", "40"], "cu-24": ["cu-mode", "24"],
    "kyty-update": ["kyty-update"], "reboot": ["reboot"], "poweroff": ["poweroff"],
}
ACTIONS["cu-36"] = ["cu-mode", "36"]
USER_ACTIONS = {  # laufen als Konsolen-User, ohne sudo
    "hud-aus": ["/usr/local/bin/bc250-hud", "aus"], "hud-kompakt": ["/usr/local/bin/bc250-hud", "kompakt"],
    "hud-voll": ["/usr/local/bin/bc250-hud", "voll"],
    "fps-0": ["/usr/local/bin/bc250-fps-limit", "0"], "fps-30": ["/usr/local/bin/bc250-fps-limit", "30"],
    "fps-40": ["/usr/local/bin/bc250-fps-limit", "40"], "fps-60": ["/usr/local/bin/bc250-fps-limit", "60"],
}
# Button-ID -> Menüeintrag in entries.tsv (dort steht der Hilfetext)
GROUPS = [
    ("Controller", [("bt-pair", "Controller koppeln"), ("bt-forget", "Bluetooth-Geraete vergessen")]),
    ("Leistungsanzeige", [("hud-aus", "Leistungsanzeige aus"), ("hud-kompakt", "Leistungsanzeige kompakt"),
                          ("hud-voll", "Leistungsanzeige voll")]),
    ("Bildrate", [("fps-0", "Bildrate unbegrenzt"), ("fps-30", "Bildrate 30 fps"),
                  ("fps-40", "Bildrate 40 fps"), ("fps-60", "Bildrate 60 fps")]),
    ("Übertakten", [("oc-auto", "OC-Modus Auto"), ("oc-quiet", "OC-Modus Leise"), ("oc-max", "OC-Modus Max")]),
    ("Recheneinheiten (nach Neustart)", [("cu-24", "GPU 24 CU (Werk)"), ("cu-36", "GPU 36 CU (PS5-Layout)"),
                                         ("cu-40", "GPU 40 CU (alles)")]),
    ("System", [("rescan", "Bibliothek neu einlesen"), ("kyty-update", "Kyty aktualisieren"),
                ("reboot", "Neustart"), ("poweroff", "Ausschalten")]),
]

def load_help(path="/etc/bc250/entries.tsv"):
    h = {"Neustart": "Startet die Konsole neu.", "Ausschalten": "Fährt die Konsole herunter."}
    try:
        for line in open(path, encoding="utf-8"):
            if line.startswith("#") or "\t" not in line:
                continue
            name, _cmd, text = (line.rstrip("\n").split("\t") + ["", ""])[:3]
            h[name] = text
    except OSError:
        pass
    return h

HELP = load_help()

def sh(cmd):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True).stdout.strip()

def games():
    res = {}
    if os.path.isdir(CONF["games"]):
        for sysname in sorted(os.listdir(CONF["games"])):
            p = os.path.join(CONF["games"], sysname)
            if os.path.isdir(p):
                entries = [e for e in os.listdir(p) if not e.startswith(".")]
                if entries:
                    res[sysname] = sorted(entries)
    return res

def status():
    return {
        "info": sh("/usr/local/bin/bc250-sysinfo 2>/dev/null | sed '/Letzte Meldungen/,$d'"),
        "log": sh("tail -25 /run/bc250/status 2>/dev/null"),
        "inbox": sorted(os.listdir(CONF["inbox"])) if os.path.isdir(CONF["inbox"]) else [],
        "games": games(),
    }

PAGE = """<!doctype html><html lang=de><meta charset=utf-8>
<meta name=viewport content="width=device-width,initial-scale=1"><title>BC-250</title>
<style>body{{font-family:system-ui;background:#101418;color:#e6e6e6;margin:0;padding:16px;max-width:760px}}
h1{{font-size:1.3em}}h2{{font-size:1em;margin-top:24px;color:#9ab}}pre{{background:#1b2128;padding:10px;border-radius:8px;white-space:pre-wrap}}
.g{{display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));gap:10px}}
.c{{background:#1b2128;border-radius:8px;padding:10px}}.c p{{font-size:.85em;color:#9ab;margin:8px 0 0}}
button{{padding:12px;border:0;border-radius:8px;background:#2b6cb0;color:#fff;font-size:1em}}
button.d{{background:#9b2c2c}}li{{margin:2px 0}}</style>
<h1>BC-250 Konsole</h1><pre id=info>{info}</pre>
<h2>Einstellungen</h2>{buttons}
<h2>Meldungen</h2><pre id=log>{log}</pre>
<h2>Eingang</h2><pre>{inbox}</pre>
<h2>Bibliothek</h2>{games}
<script>
async function act(a){{if(['reboot','poweroff'].includes(a)&&!confirm(a+'?'))return;
 await fetch('/action',{{method:'POST',body:new URLSearchParams({{a}})}});setTimeout(r,1500)}}
async function r(){{const s=await (await fetch('/api/status')).json();
 document.getElementById('info').textContent=s.info;document.getElementById('log').textContent=s.log}}
setInterval(r,5000)</script></html>"""

class H(http.server.BaseHTTPRequestHandler):
    def authed(self):
        q = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
        if q.get("t", [""])[0] == CONF["token"]:
            self.set_cookie = True
            return True
        c = SimpleCookie(self.headers.get("Cookie", ""))
        return "bc250" in c and c["bc250"].value == CONF["token"]

    def send(self, code, body, ctype="text/html; charset=utf-8"):
        b = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(b)))
        if getattr(self, "set_cookie", False):
            self.send_header("Set-Cookie", f"bc250={CONF['token']}; HttpOnly; SameSite=Strict; Max-Age=31536000")
        self.end_headers()
        self.wfile.write(b)

    def do_GET(self):
        if not self.authed():
            return self.send(403, "Token fehlt")
        path = urllib.parse.urlparse(self.path).path
        s = status()
        if path == "/api/status":
            return self.send(200, json.dumps(s), "application/json")
        buttons = "".join(
            f"<h3>{html.escape(grp)}</h3><div class=g>" + "".join(
                f'<div class=c><button class="{"d" if a in ("reboot", "poweroff") else ""}" '
                f'onclick="act(\'{a}\')">{html.escape(n)}</button><p>{html.escape(HELP.get(n, ""))}</p></div>'
                for a, n in items) + "</div>"
            for grp, items in GROUPS)
        g = "".join(f"<h3>{html.escape(k)} ({len(v)})</h3><ul>" +
                    "".join(f"<li>{html.escape(x)}</li>" for x in v) + "</ul>"
                    for k, v in s["games"].items()) or "<p>leer</p>"
        self.send(200, PAGE.format(info=html.escape(s["info"]), log=html.escape(s["log"]),
                                   inbox=html.escape("\n".join(s["inbox"]) or "leer"),
                                   buttons=buttons, games=g))

    def do_POST(self):
        if not self.authed():
            return self.send(403, "Token fehlt")
        n = int(self.headers.get("Content-Length", 0))
        a = urllib.parse.parse_qs(self.rfile.read(n).decode()).get("a", [""])[0]
        if a in USER_ACTIONS:
            cmd = USER_ACTIONS[a]
        elif a in ACTIONS:
            cmd = ["sudo", "/usr/local/bin/bc250-admin", *ACTIONS[a]]
        else:
            return self.send(400, "unbekannte Aktion")
        try:
            subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError as e:
            return self.send(500, f"Aktion fehlgeschlagen: {e.strerror}", "text/plain")
        self.send(202, "ok", "text/plain")

    def log_message(self, *args):
        pass

if __name__ == "__main__":
    http.server.ThreadingHTTPServer(("0.0.0.0", CONF["port"]), H).serve_forever()
