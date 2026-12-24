"""Lists every rank of the buffs we cast on others, for M.RANKS in Modules/Buffs/Buffs.lua.

Read from the game's own tables for one Forever build (wago.tools). After a patch:
    python dev/data/show_buff_ranks.py 1.60.1.71542
"""
import csv, io, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor

BUILD = sys.argv[1] if len(sys.argv) > 1 else "1.60.1.71542"
NAMES = ["Arcane Intellect", "Arcane Brilliance", "Power Word: Fortitude", "Prayer of Fortitude", "Divine Spirit",
         "Prayer of Spirit", "Shadow Protection", "Prayer of Shadow Protection", "Mark of the Wild", "Gift of the Wild",
         "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings"]

def table(name):
    req = urllib.request.Request(f"https://wago.tools/db2/{name}/csv?build={BUILD}", headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=120) as f:
        return list(csv.DictReader(io.StringIO(f.read().decode("utf-8"))))

with ThreadPoolExecutor(5) as ex:
    names, levels, skill, spell, strings = ex.map(table, ["SpellName", "SpellLevels", "SkillLineAbility", "Spell", "GlobalStrings"])

ids = {}
for r in names:
    if r["Name_lang"] in NAMES: ids.setdefault(r["Name_lang"], []).append(int(r["ID"]))
lv = {}
for r in levels: lv.setdefault(int(r["SpellID"]), []).append((r["BaseLevel"], r["SpellLevel"], r["MaxLevel"], r.get("DifficultyID")))
sk = {int(r["Spell"]): (r["SkillLine"], r["ClassMask"], r["SupercedesSpell"], r["AcquireMethod"]) for r in skill}
sub = {int(r["ID"]): r.get("NameSubtext_lang") for r in spell}
for n in NAMES:
    print(n)
    for i in sorted(ids.get(n, []), key=lambda i: int(lv.get(i, [(0, 0, 0, 0)])[0][1])):
        print("  ", i, sub.get(i), "base/spell/max/diff", lv.get(i), "skill/class/supersedes/how", sk.get(i))
for r in strings:
    if r["BaseTag"].startswith("SPELL_FAILED") and "LEVEL" in r["BaseTag"]: print(r["BaseTag"], "=", r["TagText_lang"])
