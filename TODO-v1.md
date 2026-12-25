# ROZZAui: road to 1.0

**Finished; kept for the record. What's open now is in HANDOFF.md section 8.**

Version now: 1.0.0 (released 2026-12-12). Tick items off as they're done. Detail for each is in HANDOFF.md (numbers in brackets).

## 1. Bugs to fix (code, no game needed)

All fixed in 0.11.6 (tests pass, not yet seen in game):

- [x] Farm: valuation reruns for every item every second; cache values ~30 s (#12)
- [x] Sniper takes over the AH Browse list every few seconds, and reads your own search as its results (#13)
- [x] Sniper blames any AH error (e.g. from posting) on the pending buy (#14)
- [x] DPS meter bars scaled by total damage but filled by DPS, so they look nearly empty (#15)
- [x] Sniper sound settings left off after a crash aren't put back if Economy is turned off (#18)

## 2. Check in game (Myles)

Turn on `/rozza debug` while testing so errors show.

- [x] Buffs: click casts, mouse wheel casts, group buffs, the mana fade (#3, #11). Confirmed 2026-12-12; nearby strangers dropped, your target only (0.11.7)
- [x] Buffs: buffing a targeted friendly player outside your group (0.11.7). Confirmed 2026-12-12
- [x] Combat cues: SW:D icon and Leeway slider, wand on right-click, wand sound. Confirmed 2026-12-12 (proc alerts moved to section 3)
- [x] Target finder: working as intended. Confirmed 2026-12-12 (tweak only if bugs turn up)
- [x] DPS meter: shows real numbers. Confirmed 2026-12-12 (#5)
- [x] Flight timer: times a flight and counts down the second time. Confirmed 2026-12-12
- [x] Sniper: panel working, "Checking" fast enough, no dropped requests. Confirmed 2026-12-12 (further tweaks later) (#2)
- [x] Disenchant values after the 0.11.3 table fix look right. Confirmed 2026-12-12
- [x] Mail: friend shows in Send to, and mail to them arrives. Confirmed 2026-12-12
- [x] AH "Waiting on" 5% lower than the AH window is correct (the AH cut). Confirmed 2026-12-12 (#28)

## 3. Extras: moved to 2.0 (Myles, 2026-12-12)

Not in 1.0. Fishing and Graphics show in Settings tagged "IN 2.0"; README lists what's left under "Coming in 2.0".

- [x] Fishing module: 1.19.0, space casts and reels in (auto lure and catch log are ideas in HANDOFF.md)
- [x] Graphics module: 1.21.0
- [~] Proc alerts: started in 1.1.0 as the Procs module (mage first, SW:D moved in). Was: not yet checked in game. Missing: the Holy Fire proc that makes the next Holy Nova cost no mana doesn't show; alerts only come from the game's spell glow, and this one probably needs reading from your buffs instead (like Clearcasting)
- Minimap pins for map nodes: dropped, Myles doesn't want them (2026-12-22)
- [x] Sniper "follow DE value" auto-max: built in 1.15.0, not yet checked in game

## 4. Release

- [x] Every module's status in HANDOFF/README says "working"
- [x] Settings page: Fishing and Graphics cards tagged "IN 2.0"
- [ ] Fresh-character test: install on a new character with no saved settings, open every page (skipped for 1.0; do it after)
- [x] Licences: Disenchant-LICENSE.txt kept; nothing copied from all-rights-reserved addons
- [x] Version 1.0.0, README updated, push to GitHub
