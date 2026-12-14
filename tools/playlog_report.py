#!/usr/bin/env python3
"""Summarise a play log copied from a device (user://playlog.json, see ui/playlog.gd).
    python3 tools/playlog_report.py path/to/playlog.json
Godot's user:// folder: Windows %APPDATA%/Godot/app_userdata/<project>, macOS ~/Library/Application Support/Godot/app_userdata/<project>,
Linux ~/.local/share/godot/app_userdata/<project>."""
import json, sys, statistics
from collections import Counter, defaultdict

def main(p):
    entries = json.load(open(p, encoding="utf-8")).get("entries", [])
    if not entries:
        print("no games"); return
    print(f"games: {len(entries)}")
    by = defaultdict(list)
    for e in entries:
        by[(e["mode"], e["players"])].append(e)
    print("\nmode/players     games  win%   median min (fresh sessions)  my accept%  rivals took my offers%")
    for (m, n), es in sorted(by.items()):
        fresh = [e["secs"] / 60 for e in es if not e.get("resumed")]
        c = Counter()
        for e in es:
            c.update(e["counts"])
        acc = c["accepted"] / max(1, c["accepted"] + c["duelCalls"])
        racc = c["rivalAccepts"] / max(1, c["rivalAccepts"] + c["rivalDuels"])
        med = f"{statistics.median(fresh):.1f}" if fresh else "-"
        print(f"{m:8s} {n}p      {len(es):5d}  {100*sum(e['won'] for e in es)/len(es):4.0f}%  {med:>8s}                     {100*acc:5.0f}%      {100*racc:5.0f}%")
    rel = Counter(r for e in entries for r in e.get("relics", []))
    con = Counter()
    for e in entries:
        con.update(e.get("contraband", {}))
    relic_games = [e for e in entries if e["mode"] == "RELIC"]
    print("\nrelics bought (all games):", ", ".join(f"{k} {v}" for k, v in rel.most_common()) or "-")
    print("contraband jobs used:", ", ".join(f"{k} {v}" for k, v in con.most_common()) or "-",
          f"(over {len(relic_games)} relic games)")
    intro = Counter(e.get("intro", "") for e in relic_games)
    print("syndicate-run stage:", dict(intro))

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "playlog.json")
