"""Builds Modules/Economy/SkillUps.lua: when each recipe turns yellow and grey.

The numbers come from the game's own SkillLineAbility table for one Forever
build (read from wago.tools). Run again after a patch:
    python dev/data/make_skillups.py 1.60.1.71542
"""
import csv, io, pathlib, sys, urllib.request

BUILD = sys.argv[1] if len(sys.argv) > 1 else "1.60.1.71542"
# First Aid, Blacksmithing, Leatherworking, Alchemy, Cooking, Mining (smelting),
# Tailoring, Engineering, Enchanting, rogue Poisons, then the ones with only a
# few things to make: Herbalism, Fishing, Skinning, Survival, Comprehension
SKILLS = {129, 164, 165, 171, 185, 186, 197, 202, 333, 40, 182, 356, 393, 142, 3012}

def table(name):
    req = urllib.request.Request(f"https://wago.tools/db2/{name}/csv?build={BUILD}", headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=120) as f:
        return list(csv.DictReader(io.StringIO(f.read().decode("utf-8"))))

out, odd = {}, []
for r in table("SkillLineAbility"):
    low, high, spell = int(r["TrivialSkillLineRankLow"]), int(r["TrivialSkillLineRankHigh"]), int(r["Spell"])
    if int(r["SkillLine"]) not in SKILLS or high <= 1:  # 0 or 1: not a recipe
        continue
    if low > high or high >= 1000 or (spell in out and out[spell] != (low, high)):
        odd.append((spell, r["SkillLine"], low, high))
        continue
    out[spell] = (low, high)

path = pathlib.Path(__file__).resolve().parents[2] / "Modules" / "Economy" / "SkillUps.lua"
lines = [
    "-- When each recipe turns yellow and grey, by recipe spell ID: yellow * 1000 + grey.",
    f"-- Made by dev/data/make_skillups.py from the game's own data, build {BUILD}. Don't edit by hand.",
    "local _, R = ...",
    "R.SkillUps = {",
]
row = []
for spell in sorted(out):
    low, high = out[spell]
    row.append(f"[{spell}]={low * 1000 + high}")
    if len(row) == 10:
        lines.append(",".join(row) + ","); row = []
if row: lines.append(",".join(row) + ",")
lines += ["}", ""]
path.write_text("\n".join(lines), encoding="utf-8", newline="\n")
same = [(s, v) for s, v in out.items() if v[0] == v[1]]
print(len(out), "recipes;", len(same), "with yellow = grey, e.g.", same[:12], "; left out", len(odd), odd[:12])
print("3961:", out.get(3961), " 3955:", out.get(3955), " bytes", path.stat().st_size)
