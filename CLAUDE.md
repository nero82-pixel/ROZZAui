# ROZZAui

WoW Forever (interface 16001) all-in-one addon. **Read `HANDOFF.md` first**: it has the state, the Forever API quirks and the open items.

- Test: `pip install lupa` then `python3 dev/test/go.py` (good = no FAIL lines, `ERRORS: 0`).
- Install to `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\ROZZAui\`, then tell Myles `/reload` (or restart WoW if the .toc or Bindings.xml changed).
- Bump `## Version:` in `ROZZAui.toc` for each install; commit locally.
- **Never push to GitHub unless Myles says so.** Before the next push, remind him to finish in-game testing of the Buffs module and the Target finder.
- Don't copy code from other addons unless their licence allows it (see HANDOFF.md section 7).
