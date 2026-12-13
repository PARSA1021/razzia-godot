#!/usr/bin/env python3
"""List an exported .pck by category (v17). Export first:  godot --headless --path . --export-pack "Linux" /tmp/z.pck
    python3 tools/pck_report.py /tmp/z.pck [N biggest files]"""
import struct, sys
from collections import defaultdict
def ls(p):
    f = open(p, "rb"); assert f.read(4) == b"GDPC"
    ver, ma, mi, pa = struct.unpack("<4I", f.read(16))
    flags, base = struct.unpack("<IQ", f.read(12)) if ver >= 2 else (0, 0)
    f.read(64)
    n = struct.unpack("<I", f.read(4))[0]; out = []
    for _ in range(n):
        l = struct.unpack("<I", f.read(4))[0]; path = f.read(l).rstrip(b"\0").decode()
        off, size = struct.unpack("<QQ", f.read(16)); f.read(16)
        if ver >= 2: f.read(4)
        out.append((path, size))
    return out
if __name__ == "__main__":
    ents = ls(sys.argv[1]); groups = defaultdict(int)
    for p, s in ents:
        r = p.replace("res://", "")
        if r.startswith(".godot/imported/"):
            key = "imported:" + r.rsplit(".", 1)[-1]
        else:
            key = r.split("/")[0] if "/" in r else "(root)"
        groups[key] += s
    tot = sum(s for _, s in ents)
    for k, v in sorted(groups.items(), key=lambda x: -x[1]):
        print(f"{v/1048576:8.2f} MB  {k}")
    print(f"{tot/1048576:8.2f} MB  total, {len(ents)} files")
    if len(sys.argv) > 2:
        for p, s in sorted(ents, key=lambda x: -x[1])[:int(sys.argv[2])]: print(s, p)
