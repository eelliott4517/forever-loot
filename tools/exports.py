"""Totals the /fl export lines players paste into GitHub issues, per boss: kills, how often each
item dropped (1 in N), and which drops Data.lua doesn't have yet. A file can hold any number of
lines; anything that isn't an export line is skipped, so whole issue bodies can be pasted in.

    python3 tools/exports.py tools/raw/exports/*.txt

An export line (Learn.lua):
    FL1;<addon version>;<date>;<instance>:<boss>=<kills>:<item>x<times>,<item>x<times>;...
"""
import os
import re
import sys
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "ForeverLoot", "Data.lua")


def known_items():
    """Item ids in Data.lua's ns.Items table."""
    text = open(DATA, encoding="utf-8").read()
    start = text.index("ns.Items = {")
    return {int(m) for m in re.findall(r"^\t\[(\d+)\] = \{", text[start:], re.M)}


def parse(line):
    """[(instance, boss, kills, {item: times})] for one export line, or [] if it isn't one."""
    parts = line.strip().split(";")
    if len(parts) < 3 or parts[0] != "FL1":
        return []
    out = []
    for part in parts[3:]:
        m = re.fullmatch(r"([A-Za-z0-9_]+):([a-z0-9]+)=(\d+)(?::([0-9x,]+))?", part)
        if not m:
            continue
        items = {}
        for pair in (m.group(4) or "").split(","):
            if "x" in pair:
                item, times = pair.split("x", 1)
                items[int(item)] = int(times)
        out.append((m.group(1), m.group(2), int(m.group(3)), items))
    return out


def main(paths):
    kills = defaultdict(int)
    drops = defaultdict(lambda: defaultdict(int))
    lines = 0
    for path in paths:
        for line in open(path, encoding="utf-8"):
            rows = parse(line)
            lines += 1 if rows else 0
            for instance, boss, n, items in rows:
                kills[(instance, boss)] += n
                for item, times in items.items():
                    drops[(instance, boss)][item] += times
    known = known_items()
    print(f"{lines} export lines, {len(kills)} bosses, {sum(kills.values())} kills")
    for key in sorted(kills):
        n = kills[key]
        print(f"\n{key[0]} {key[1]}: {n} kills")
        for item, times in sorted(drops[key].items(), key=lambda kv: -kv[1]):
            rate = f"1 in {n / times:.1f}" if n and times else "?"
            new = "" if item in known else "   not in Data.lua"
            print(f"  {item:>7}  {times:>4}x  {rate}{new}")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1:])
