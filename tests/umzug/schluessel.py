#!/usr/bin/env python3
"""Jede Einstellung der App muss in Transfer.swift eingeordnet sein (move oder stay), damit beim Umzug nie still etwas fehlt."""
import pathlib, re, sys

src = {p: p.read_text() for p in pathlib.Path("ZeusHUD").rglob("*.swift")}
t = src[pathlib.Path("ZeusHUD/Cloud/Transfer.swift")]
lists = {n: re.findall(r'"([^"]+)"', re.search(r"static let %s = \[(.*?)\]" % n, t, re.S).group(1)) for n in ("move", "stay")}
keys = set()
for p, s in src.items():
    keys |= set(re.findall(r'(?:UserDefaults[^\n]*|\bd\.[a-z]\w*\([^\n]*?)forKey: ?"([^"\\]+)', s)) | set(re.findall(r'AppStorage\("([^"]+)"', s))
    # Schlüssel, die als Konstante im Quelltext stehen
    keys |= set(re.findall(r'(?:[kK]ey)\w* = "((?:zeus|run|home|bp|glucose)\.[^"\\]+)"', s))
keys -= {"beat"}
both = [k for k in keys if any(k.startswith(m) for m in lists["move"]) and any(k.startswith(m) for m in lists["stay"])]
new = sorted(k for k in keys if not any(k.startswith(m) for m in lists["move"] + lists["stay"]))
print(len(keys), "Einstellungen geprüft")
if new: print("Nicht eingeordnet:", ", ".join(new))
if both: print("In beiden Listen:", ", ".join(sorted(both)))
sys.exit(1 if new or both else 0)
