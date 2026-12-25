# ROZZAui

WoW Forever (interface 16001) all-in-one addon. **Read `HANDOFF.md` first**: it has the state, the Forever API quirks and the open items.

- Test: `& dev\test\run.ps1` (good = `FAIL: 0`, 8 zero-error sections; needs `pip install lupa`). After a layout change draw it: `python dev/test/drawall.py <folder> hub_<module>`.
- Install with `& dev\install.ps1` (add `-Commit <message file>` to commit locally), then tell Myles to `/reload`. Never ask for a full game restart.
- Bump `## Version:` in `ROZZAui.toc` for each install; commit locally.
- **Never push to GitHub unless Myles says so**; each yes is for one push.
- **Link must keep working between different versions**: Myles and his friend are often not on the same one. Follow the rules at the top of `Modules/Link/Link.lua`; never edit the old messages in the "link: other versions" test, only add to it.
- When something fails in game, read the saved errors first (HANDOFF.md section 2).
- Don't copy code from other addons unless their licence allows it (see HANDOFF.md section 7).
