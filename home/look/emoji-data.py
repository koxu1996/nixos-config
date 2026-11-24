"""emoji.json for the launcher's emoji picker (Launcher.qml, ':' prefix).

Usage: emoji-data.py <emoji-test.txt> <cldr annotations dir> > emoji.json

Every fully-qualified emoji from Unicode's emoji-test.txt, in its order (grouped as in
emoji pickers), without skin-tone variants, with CLDR's English search keywords:
[[emoji, name, "keyword keyword ..."], ...].
"""
import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

test_file, annotations_dir = sys.argv[1], Path(sys.argv[2])

keywords = {}
for name in ("annotations/en.xml", "annotationsDerived/en.xml"):
    path = annotations_dir / name
    if not path.exists():
        continue
    for a in ET.parse(path).getroot().iter("annotation"):
        if a.get("type") == "tts":
            continue
        words = [w.strip() for w in (a.text or "").split("|") if w.strip()]
        keywords.setdefault(a.get("cp"), []).extend(words)

out = []
for line in Path(test_file).read_text(encoding="utf-8").splitlines():
    if not line or line.startswith("#"):
        continue
    codes, _, rest = line.partition(";")
    status, _, comment = rest.partition("#")
    if status.strip() != "fully-qualified":
        continue
    # "# 😀 E1.0 grinning face"
    emoji, _version, name = comment.strip().split(" ", 2)
    if "skin tone" in name:
        continue
    words = keywords.get(emoji) or keywords.get(emoji.replace("️", "")) or []
    words = [w for w in dict.fromkeys(words) if w != name]
    out.append([emoji, name, " ".join(words)])

json.dump(out, sys.stdout, ensure_ascii=False, separators=(",", ":"))
