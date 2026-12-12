# ROZZAui: road to 1.0

Version now: 0.11.7. Tick items off as they're done. Detail for each is in HANDOFF.md (numbers in brackets).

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
- [ ] Buffs: buffing a targeted friendly player outside your group (0.11.7)
- [x] Combat cues: SW:D icon and Leeway slider, wand on right-click, wand sound. Confirmed 2026-12-12 (proc alerts moved to section 3)
- [ ] Target finder: still parked ("enough on the target for now")
- [ ] DPS meter: shows real numbers (field names never checked) (#5)
- [ ] Flight timer: times a flight and counts down the second time
- [ ] Sniper: new taller panel and scrolling, rules (how many finds a broad rule gives), how long "Checking" lasts, how fast you can browse without dropped requests (#2)
- [ ] Disenchant values after the 0.11.3 table fix look right
- [ ] Mail: friend shows in Send to, and mail to them actually arrives
- [ ] AH "Waiting on" 5% lower than the AH window: what the sale mail says (#28)

## 3. Decide: build for 1.0, or later

- [ ] Fishing module (double-click cast, auto lure, catch log)
- [ ] Graphics module (settings and presets in one panel)
- [ ] Proc alerts (Combat cues): not yet checked in game. Missing: the Holy Fire proc that makes the next Holy Nova cost no mana doesn't show; alerts only come from the game's spell glow, and this one probably needs reading from your buffs instead (like Clearcasting)
- [ ] Minimap pins for map nodes (idea only)
- [ ] Sniper "follow DE value" auto-max (idea only)

## 4. Release

- [ ] Every module's status in HANDOFF/README says "working"
- [ ] Settings page: no planned cards left that aren't coming in 1.0
- [ ] Fresh-character test: install on a new character with no saved settings, open every page
- [ ] Licences: Disenchant-LICENSE.txt kept; nothing copied from all-rights-reserved addons
- [ ] Version 1.0.0, README updated, push to GitHub
