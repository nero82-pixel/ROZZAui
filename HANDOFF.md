# ROZZAui handoff

ROZZAui is Myles's all-in-one, modular addon for **World of Warcraft: Forever** (WoW's Forever realms, run on the modern "Mainline" client: interface 16001/16000). It replaces most of his other addons with one simple, good-looking, non-intrusive UI that grows a module at a time. This file is everything a new session needs to carry on.

Version at handoff: **0.10.12** (`## Version:` in `ROZZAui.toc`).

---

## 1. Read this first: where the latest code is

GitHub `main` is up to date with 0.10.12 (pushed 5 Dec 2026), and the same build is installed on Myles's PC:

```
C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\ROZZAui\
```

Work from the repo. The Buffs module and the Target finder went out before Myles finished testing them in game, so treat both as unconfirmed until he reports back.

## 2. Working rules (Myles's)

- **Install after every change**: copy the changed files into the AddOns folder above, then tell him what to do in game:
  - `/reload` for changed `.lua` files;
  - a **full restart of WoW** when a file is added to the `.toc` or `Bindings.xml` changes (the game only reads those at start-up).
- Bump `## Version:` in `ROZZAui.toc` for each install, and commit locally with a message like `ROZZAui 0.10.12: what changed`.
- **Push to GitHub only when he says so.** A push to `main` also rebuilds the "latest" release zip (`.github/workflows/release.yml`), which is how other people install it.
- **Buffs module and Target finder still need in-game testing** (ask Myles how it went).
- He tests in game and reports with screenshots. Keep replies short and concrete: what changed, what to do in game, what to look for.
- Licences matter (section 7): never copy code from addons whose licence doesn't allow it.

## 3. Layout

```
ROZZAui.toc            load order (the mock harness loads exactly this list)
Bindings.xml           key bindings (emote wheel, "Cast next buff")
Core/                  Init (namespace R, modules, events, DB), Theme (colours, fonts, money),
                       Widgets (W.*: frames, buttons, toggles, steppers, lists, scroll, tabs),
                       Hub (main window), Dock (right-edge icons), Strip (top info bar),
                       Settings (module cards, roadmap), Boot (slash /rozza, /rui)
Modules/
  InfoStrip/           gold (session ledger, AH money due, all characters), bag space, durability
  Economy/             Prices (vendor, Auctioneer or Goldwright), Tooltip, Recipes, Deals,
                       Disenchant (+ MIT licence file), Shopping (disenchant buy-under list),
                       Sniper + SniperUI (auction house sniper), CraftPanel, Page (tabs), Economy
  Bags/                one bag window, bank window, alts, mail tracking, stacking, junk selling
  Farm/                farming sessions and history
  Nodes/               herb/ore map pins
  Threat/              threat meter, tiny DPS meter, wand sound volume
  Buffs/               missing-buff reminder (secure button), consumables, proc alerts
  Finder/              target finder (ROZZAfind macro)
  Social/              buff thanks, emote wheel
Media/                 icons (TGA), fonts (Inter, Marcellus + licences)
dev/test/              mock WoW API + scenario tests (not shipped)
.github/workflows/     release zip on push to main
```

Patterns:
- `local _, R = ...` everywhere. Modules: `R:NewModule(id, { name, icon, order, desc, defaults = {...} })` with `OnEnable`, `BuildPage(page)`, optional `OnDockClick`. Settings live in `M.db` (per module, account-wide), `R.char` (per character), `R.db` (global).
- Events: `R:On(event, fn)` (unknown events are ignored safely). Internal messages: `R:Listen(name, fn)` / `R:Fire(name)`.
- UI: build with `W.*` and colours from `T.c` / `T.Hex(colour, text)`; money with `T.Money`, signed money with `T.Signed`.
- Always guard Forever "secret" values with `R.IsSecret(v)` before comparing or doing arithmetic (section 5).

## 4. Testing

There is no way to run WoW here, so changes are tested against a mock API, then in game by Myles.

```
pip install lupa
python3 dev/test/go.py
```

It loads every file in `ROZZAui.toc` on top of `dev/test/wow_mock.lua`, then runs the scenarios in `dev/test/run.lua` (bags, bank, tooltips, economy, Goldwright, disenchant, sniper, buffs, finder, farming, gold ledger, social and more). Good = no `FAIL` lines and `ERRORS: 0` at the end. Add a scenario to `run.lua` for anything new; extend `wow_mock.lua` when the mock is missing an API (`Methods.X` adds a frame method).

The mock is not the game. Anything secure (clicks, macros, buying, marking) has to be confirmed by Myles in game.

## 5. Forever quirks learned the hard way

- **Secret values.** Many numbers and strings (auras in combat, threat, some unit info) are "secret": you can display them but not compare or calculate. Use `R.IsSecret`. `C_Secrets.ShouldAurasBeSecret()` says whether auras are hidden right now; buffs can't be read in combat. `COMBAT_LOG_EVENT_UNFILTERED` is forbidden.
- **Names.** Forever characters have first and last names; `GetRealmName()` can be empty. Characters are stored under their full name and grouped by the server number in their GUID.
- **Bank.** Tab-based (`C_Bank`). Blizzard's bank frame is hidden by moving it off screen at alpha 0, never `Hide()` (that ends the bank session). Buying a tab goes through Blizzard's own prompt: the Buy tab button brings its frame back on screen.
- **Raid markers.** Addons may not place markers themselves: `SetRaidTarget` from addon code is blocked. Markers can only be placed by a macro line the player triggers (`/tm`). Use `/tm !8`: the `!` sets the marker without toggling it off. Which marker a unit has (`GetRaidTargetIndex`) is hidden.
- **Targeting by name.** A secure button made by an addon does **not** run `/target Name` on Forever (tested several ways). A real macro pressed from the player's action bar does. So the finder keeps a character macro called `ROZZAfind` (`CreateMacro` / `EditMacro`, out of combat only) and watches for it being pressed with `hooksecurefunc("UseAction", ...)`. Friendly NPC nameplates aren't visible to addons (`nameplateN` doesn't exist for them).
- **Auction house** is the modern `C_AuctionHouse` (no pages, no "newest first"):
  - `SendBrowseQuery` with an empty search returns every item's lowest buyout (`minPrice`), paged with `RequestMoreBrowseResults`.
  - Identical non-stacking auctions are grouped: an item search result's `quantity` is how many identical auctions there are, not a stack. One `PlaceBid(auctionID, buyoutAmount)` buys one.
  - Commodities: `StartCommoditiesPurchase(itemID, qty)` → `COMMODITY_PRICE_UPDATED(unit, total)` → `ConfirmCommoditiesPurchase` on a second click.
  - Buying must come from the player's click. Errors come as `AUCTION_HOUSE_SHOW_ERROR`.
  - A sold owned auction's `buyoutAmount` is the whole sale, not per unit.
  - Pace requests with `IsThrottledMessageSystemReady()`; back off on `AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED`.
- **Shift-click links.** `ChatEdit_InsertLink` may not exist under that name; hook `HandleModifiedItemClick` too (see `SniperUI.lua`).
- **Goldwright** (price source): global `Goldwright`; `Goldwright.House()` gives `{ side }`, `Goldwright.ItemData(id)[side]` gives `mv`, `min`, `units`, `avg7`, `boughtPerDay`, `soldPerDay`; `Goldwright.pack.snapshotAt` is the data time.
- **Auctioneer**: `AucAdvanced.API.QueryImage({ itemId })` rows indexed by `AucAdvanced.Const` (`BUYOUT`, `COUNT`, `SELLER`, `ITEMID`), `GetMarketValue(link)`.

## 6. What each module does (current state)

| Module | Does | Status |
|---|---|---|
| Info strip | Gold with session spend/earn by source, AH money due (sold, in mail), all characters; bag space; durability | working |
| Economy | Vendor/AH prices on tooltips (Auctioneer or Goldwright switch); craft panel with vendor, AH and craft-then-disenchant routes; Deals; disenchant Shopping list (pay-up-to prices for cloth/leather); Sniper | sniper 0.10.x being tested now |
| Sniper | Every few seconds while watching: browse the AH, flag snipe-list items, vendor profit, disenchant profit (min profit, min return %, spend cap). Buy (gear 1 click; commodities Buy + Confirm), re-check after each buy and after failures (3 tries), timeouts at every step, tooltip tag "ROZZAsnipe: bought to VENDOR/DISENCHANT", background sound and chime-only while watching | in testing |
| Bags | Single bag window by category, bank window, alts, mail tracking, stack/fill bank, junk selling, Buy tab | working |
| Farm | Sessions with vendor / AH / craft values, gold looted, history | working |
| Map nodes | Herb/ore pins | working |
| Threat | Threat meter, DPS meter (2 decimals), wand-shooting sound volume | DPS field names unverified |
| Buffs | Missing class buffs and picked consumables (click; class buffs also wheel/key), proc alerts from the game's spell glow | **needs in-game test** |
| Target finder | `ROZZAfind` macro on the action bar: targets nearest match, `/tm !N`, drops dead targets, several names step through skull, cross, square... | **needs in-game test**; Myles parked it ("enough on the target for now") |
| Social | Buff thanks (rate limits, per person, "thank everyone" mode, random emote, ignores warrior shouts), emote wheel on ` | working |

## 7. Licences of addons used for reference

| Addon | Licence | What we did |
|---|---|---|
| BlazeDisenchant | MIT | Disenchant tables adapted in `Modules/Economy/Disenchant.lua`; licence kept in `Disenchant-LICENSE.txt` |
| Goldwright | All rights reserved | Read for API facts only; no code copied |
| MageProcs | All rights reserved | Read for facts only |
| BuffTap | MPL-2.0 | Not copied; ROZZAui's own code |
| Mark Your Target | GPL-3.0 | Ideas only (`/tm !N`, `/cleartarget [dead]`, saved macro); not copied |

## 8. Open items

1. Get Myles's in-game results for the Buffs module and the Target finder (pushed before testing was finished).
2. Sniper: real-world limits on Forever (how often the AH can be browsed without dropped requests) are unknown; default 5 s. Watch for his reports.
3. Buffs: confirm the reminder button casts on click (it uses `LeftButtonUp` + `useOnKeyDown=false`; addon secure buttons have been unreliable on Forever, see the finder).
4. Roadmap card "Class extras": group buffing, rogue poisons, deeper mage procs, wand on right-click. Also planned: Fishing, Graphics.
5. DPS meter: `C_DamageMeter` field names were never verified.
6. Ideas offered but not asked for: minimap pins for map nodes.

### Code review to-do (from the 0.10.12 review; Myles is testing, work through one by one when he says go)

Confirmed bugs:
7. **Snipe list ✕ (remove) errors**: `SniperUI.lua:238` uses `list` inside its own `local list = W.List(...)`, so it's a nil global there. Declare `local list` first.
8. **Money parsing**: `Sniper.ParseMoney` (`Sniper.lua:585`) reads a bare number as gold even after a unit: "1g 50" = 51g, "2g5" = 7g. That's the snipe max price, so it can overpay. Treat a trailing bare number as the next unit down, or reject it.
9. **Shift-click on an alt's item in the bag window**: `Window.lua:103` calls `ChatEdit_InsertLink` without checking it exists (Forever may not have it). Guard it like `SniperUI.lua` does / use `ChatFrameUtil.InsertLink`.
10. **Colour highlights that never show**: `T.Hex(colour, "")` closes the colour at once. Affects the green "good price" on the disenchant buy-under line (`Tooltip.lua:195`) and the gold tint in the info strip (`InfoStrip.lua:52`, `:117`).

Check in game:
11. **Buffs mouse wheel** probably never fires: the button only listens for `LeftButtonUp` (`Buffs.lua:179`) and a wheel binding only sends a key-down. The key binding should work. Test the wheel and the key separately.
12. **Farm performance**: the tracker, the strip and the page tick every second and each re-runs the whole session's valuation (every item, every recipe using it, every mat, disenchant estimate, each a price lookup; with Auctioneer that's QueryImage each time). Cache per-item values for ~30 s.
13. **Sniper overwrites the AH Browse list** every few seconds (own searches only pause it 20 s), and a search Myles makes during a pass gets read as the pass's results.
14. **AH errors blamed on a sniper buy**: any `AUCTION_HOUSE_SHOW_ERROR` while a buy is pending counts as that buy failing (`Sniper.lua:640`), e.g. an error from posting.
15. **DPS bar lengths**: `Threat.lua:343` scales bars with `maxAmount` (total) but fills them with `amountPerSecond`; bars would look nearly empty. Field names are unverified anyway (item 5).
16. **Finder nameplate check** (`Finder.lua:236`) tests `UnitExists`/`UnitIsDead` without the secret-value guard Threat uses; could error if those are secret.
17. Event handler errors only show with `/rozza debug` on: have Myles turn it on while testing Buffs and the finder.
18. Sniper sound settings left changed by a crash are only restored when the Economy module starts (`Sniper.lua:609`); with Economy off, music/effects stay off.

Smaller:
19. `/rozza infostrip` shows "This page hit an error" (no page); `/rozza <id>` also opens pages of disabled modules.
20. Farm counts unequipped gear, and crafting/disenchanting with the professions window closed, as loot.
21. Bag window "Free" cell can be a profession-bag slot, so dropping a normal item there fails.
22. Sniper's 12-find cap can drop a find that's mid-purchase.
23. "Hide dock + strip in combat" toggle only applies at the next combat.
24. `Disenchant.lua:86`: uncommon weapons at levels 21–30 give Greater Magic Essence. Check against BlazeDisenchant that this is intended.
25. `README.md` is out of date: module table is missing Buffs, Target finder and Sniper; Social still says "once per 30s".

New requests from Myles:
26. **Gold tooltip "Short by" is unclear** (`InfoStrip.lua:96`). It's AH money due minus AH spend this session, so "Short by" plus a minus sign reads as a double negative. It also leaves out AH sales already collected this session, and "due" can include older sales. Replace with one line, e.g. `AH net this session −3g 20s 37c (spent 5g 87s, collected 81s, still due 1g 85s)`.
27. **Snipe list: why each item is on it.** When adding, pick a reason (Disenchant / Vendor / Resell on AH / Just want it; existing entries default to "Just want it"). When a Disenchant item pops up, show: disenchant value after cut vs price and profit each; the main mat's price now with an up/down arrow since the item was added (e.g. "Soul Dust 4s 50c ▲ (was 3s 90c)"); total profit if buying all listed at that price; a warning tint if DE value has dropped below the snipe max. Optional: "follow DE value" so the max moves with mat prices. Example: Hillman's Leather Shoulders at 11s, profit depends on Soul Dust 3s 90c → 4s 50c.
28. **AH "Waiting on" is 5% below the AH window's Incoming Amounts** (1g 85s 92c vs 1g 95s 71c = exactly 95%). `Ledger.lua:111` takes the 5% cut off "Incoming Amount", assuming it's gross. **Waiting on Myles:** when the Greater Mystic Essence sale mail arrives, does the invoice say 22s 92c (cut already taken: remove the extra cut in `ReadOwned` and fix the "after the 5% cut" note) or about 21s 77c (ROZZAui is right: just make the wording clearer)?
