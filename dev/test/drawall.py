# Draws many scenes at once, several at a time:
#   python dev/test/drawall.py <folder for the pictures> [scene ...]
# A page is hub_<module id>, its lower end hub_<id>_end, a second tab hub_nodes_2.
import sys, subprocess, os
here, out, only = os.path.dirname(os.path.abspath(__file__)), sys.argv[1], sys.argv[2:]
sets = [["hub_economy", "hub_farm", "hub_bags"], ["hub_nodes", "hub_threat", "hub_buffs", "hub_procs", "hub_graphics"], ["hub_combat", "hub_social", "hub_finder", "hub_fishing", "hub_settings"],
        ["dock", "strip", "craft", "bags", "bank", "sniper", "threat", "dps", "farm", "finder", "flight", "consumables", "suggest", "procs", "wheel", "errors", "move"]]
if only: sets = [only]
ps = [subprocess.Popen([sys.executable, os.path.join(here, "draw.py"), out] + s, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=dict(os.environ, PYTHONIOENCODING="utf8")) for s in sets]
for p in ps: print("\n".join(l for l in p.communicate()[0].decode("utf8", "replace").splitlines() if "|cff" not in l))
