"""Generate deterministic Forever dungeon and T1 gear progressions from the pinned database."""
import json
from pathlib import Path
import sys

root, traces = map(Path, sys.argv[1:])
refs = json.loads(Path("tests/references.json").read_text())
# Use a same-class damage build even for healing sets. Multiple variants share a set ID.
tiers = [
    (181, 1671, {2098:"Mage"}),
    (182, 1675, {2105:"DPS Priest", 2104:"DPS Priest"}),
    (183, 1681, {2100:"Warlock"}),
    (184, 1676, {2099:"Rogue"}),
    (185, 1667, {2115:"Feral Cat", 2113:"Feral Bear", 2114:"Balance", 2112:"Balance"}),
    (186, 1669, {2101:"Hunter"}),
    (187, 1679, {2110:"Enhancement", 2111:"Elemental", 2109:"Elemental"}),
    (188, 1673, {2106:"Retribution", 2108:"Protection", 2107:"Retribution"}),
    (189, 1778, {2102:"DPS Warrior", 2103:"Prot Warrior"}),
]
# One-based WoWSims slot positions. All three tiers share the first six.
slots = (1, 3, 5, 7, 9, 10, 6, 8)
pieces = {}
for item in json.loads((root / "assets/database/db.json").read_text())["items"]:
    if group := item.get("setId"):
        pieces.setdefault(group, {}).setdefault(item["type"], []).append(item["id"])

for t0, half, raid in tiers:
    for group, models in [(t0, set(raid.values())), (half, set(raid.values()))] + [(k, {v}) for k,v in raid.items()]:
        for model in sorted(models):
            suite, key = refs[model]
            path, = traces.glob(f"{suite}-Settings-{key}-NoBuffs-*.request.json")
            # Start in the other dungeon tier to avoid pre-equipped target pieces.
            other = half if group == t0 else t0
            ids = [min(pieces[other][slot]) for slot in slots]
            for count, slot in enumerate(slots[:5 if group >= 2098 else 6], 1):
                ids[count-1] = max(pieces[group][slot]) if group >= 2098 else min(pieces[group][slot])
                print(model, group, count, *ids, path.resolve(), sep="\t")
