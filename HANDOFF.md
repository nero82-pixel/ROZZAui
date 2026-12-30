# ROZZAui handoff

ROZZAui is Myles's all-in-one, modular addon for **World of Warcraft: Forever** (WoW's Forever realms, run on the modern "Mainline" client: interface 16001/16000). It replaces most of their other addons with one simple, good-looking, non-intrusive UI that grows a module at a time. Only Myles and a friend use it. This file is everything a new session needs to carry on.

Version at handoff: **2.0.0** (2026-12-25), tested, installed on Myles's PC and pushed to GitHub on their say-so.

---

## 1. Read this first

- **Where it is:** the repo is `Documents\GitHub\ROZZAui` on Myles's PC, branch `main`, GitHub `nero82-pixel/ROZZAui`. Work in the repo and copy into the game with `dev\install.ps1`. At 2.0.0 the PC, the game folder and GitHub are the same; later on, check `git status` for commits not pushed.
- **What 2.0 is:** everything planned for it is built (Fishing 1.19, Class tools and mage scrolls 1.20, Graphics 1.21). 2.0.0 itself only adds the dev scripts and this file.
- **Next up, when Myles raises it:** warlock tools on the Class tools page. They use the WarlockKit addon (soul shards, curses, demons, stones) and will play the warlock first to see what they really use of it: ask that before designing. Section 8 has the rest.
- **How they work:** short requests, often with a screenshot; they test in game and say what happened. They like a mockup before a big visual change. Don't ask again about something they passed over.

## 2. Working rules (Myles's)

- **Never push to GitHub unless Myles says so.** Each yes is for that one push. A push to `main` also rebuilds the "latest" release zip (`.github/workflows/release.yml`), which is how the friend gets it. In between, just say in a plain sentence that the newer versions are only on their PC.
- **Install after every change, then ask for `/reload` only.** Never a full game restart, also not for new files or `.toc` lines (Myles, 2026-12-25: "/reload does everything these days"). Older entries below that say "full restart" are out of date.
- Bump `## Version:` in `ROZZAui.toc` for each install, add an entry to this file (newest first, where the `**2.0.0**` one is), README too if a feature changed, and commit locally.
- Keep replies short, concrete and in plain words: what changed, what to do in game, what to look for, and what hasn't been seen working in game yet.
- Licences matter (section 7): read other addons for facts only unless their licence allows copying. Ask before downloading anything.
- New heavy or surprising features are off by default. Choices that depend on the class or professions are saved per character (`R.char`).
- Not wanted, don't offer: minimap pins, health and mana arcs at the screen edges, a graphics Compare button (for now).

**When something doesn't work in game**
- Myles keeps the **Swatter** addon on for all characters. Its errors are in `WTF\Account\<account>\SavedVariables\!Swatter.lua`, ROZZAui's own in `ROZZAui.lua` beside it (`["errors"]`). The game writes them only at `/reload` or logout, so ask for a `/reload` first.
- Ask for a screenshot of the matching check: `/rozza buffcheck`, `proccheck`, `proctrace`, `mailcheck`, `sparklecheck`, `travelcheck`, `linkcheck`, `cleansecheck`, `fishcheck`, `scrollcheck`, `gfxcheck`.
- If that doesn't settle it, log each step into `R.char` for one version and read it from the file. That found the scroll bug in one try, after a guess had failed.
- Game facts: the client's own UI code is at `https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/...`; its data tables at `https://wago.tools/db2/<Table>/csv?build=1.60.1.71542&filter[Column]=value` (Spell, SpellName, SpellEffect, GlobalStrings...).

## 3. Layout

```
ROZZAui.toc            load order (the mock harness loads exactly this list)
Bindings.xml           key bindings (emote wheel, "Cast next buff")
Core/                  Init (namespace R, modules, events, DB), Theme (colours, fonts, money),
                       Art (the look: W.Skin, W.Window, W.Nine, W.IconFrame, emblems, tooltip),
                       Widgets (W.*: frames, buttons, toggles, steppers, lists, scroll, tabs),
                       Hub (main window), Dock (right-edge icons), Strip (top info bar),
                       Settings (module cards), Boot (slash /rozza, /rui),
                       Game (the game's own settings, borrowed and given back), Move (/rozza move), Errors
Modules/
  InfoStrip/           gold (session ledger, AH money due, all characters), bag space, durability
  Economy/             Prices (vendor, Auctioneer or Goldwright), Tooltip, Recipes, Deals,
                       Disenchant (+ MIT licence file), Shopping (disenchant buy-under list),
                       Sniper + SniperUI (auction house sniper), CraftPanel, Page (tabs), Economy
  Bags/                one bag window, bank window, alts, mail tracking, stacking, junk selling
  Farm/                farming sessions and history
  Nodes/               herb/ore map pins; Sparkle (glow on the nearest node, art from dev/art/make_sparkle.py)
  Threat/              threat meter, tiny DPS meter
  Buffs/               missing-buff reminder (secure button): self, group, nearby; consumables, poisons; Cleanse.lua = cure warning on the stock unit frames
  Combat/              Class tools (id combat): wand right-click + wand sound; Scrolls.lua = mage scrolls
  Procs/               Procs: flank brackets + alert row, buff + glow watching, per-class sections (Mage.lua; Death.lua = priest SW:D)
  Finder/              target finder (ROZZAfind macro)
  Fishing/             space casts and reels in, louder splash
  Flight/              flight timer
  Travel/              distance and time to the pin or quest, in the info strip
  Link/                two ROZZAuis in a group: XP and flight on a bar under the info strip, flight times and nodes shared
  Graphics/            grass, view distance, weather, FPS in the info strip (off by default)
  Social/              buff thanks, emote wheel
Media/Procs/           bracket textures (512x1024 TGA, all Myles's art; clearcast/brainfreeze recoloured from his arcane) + burnmask/spark/ember/pip effects. Sources in dev/art/source; dev/art/process_art.py rebuilds the art and Modules/Procs/Art.lua (traced spines); dev/art/make_fx.py the effects
Media/                 icons (TGA), fonts (Cabin; Almendra for titles only: old-style numbers, no minus sign; + licences)
Media/Skin/            the look: frames, buttons, emblems. All made by dev/art/make_skin.py, don't edit by hand
dev/test/              mock WoW API + scenario tests (not shipped)
dev/install.ps1        copy into the game folder, check, and commit locally with -Commit <message file>
dev/data/              builds data files from the game's tables (skill levels, buff ranks)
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
python3 dev/test/go.py          everything, in full
& dev\test\run.ps1             the same, only the counts and what failed (2.0.0: 484 ok, FAIL 0, 8 zero-error sections)
python dev/test/drawall.py <folder> [scene ...]    pictures of many windows at once
```

It loads every file in `ROZZAui.toc` on top of `dev/test/wow_mock.lua`, then runs the scenarios in `dev/test/run.lua` (bags, bank, tooltips, economy, Goldwright, disenchant, sniper, buffs, finder, farming, gold ledger, social and more). Good = no `FAIL` lines and `ERRORS: 0` at the end. Add a scenario to `run.lua` for anything new; extend `wow_mock.lua` when the mock is missing an API (`Methods.X` adds a frame method).

To see the windows without the game: `python dev/test/draw.py <folder> [scene ...]` (needs pillow, numpy) lays out the real frames and paints them with the real textures and fonts, one PNG per scene in `dev/test/scenes.lua`, and lists words that are cut off or on top of each other. Do this after any layout change and look at the pictures.

Tests run in Lua 5.4, the game is 5.1: use `string.format("%d"/"%g", ...)` for numbers handed to the game. Files have mixed line endings: keep each as it is.

The mock is not the game. Anything secure (clicks, macros, buying, marking) has to be confirmed by Myles in game.

### In-game test checklist

**Paused by Myles ("pause the testing"); with only two users they'd rather report problems as they play. Don't push it, tick off what they mention.** The one check still worth asking for some time: a brand new character with no saved settings.

For Myles and Claude to go through together, the next time the game is running. Procs come first: since 1.12.0 they rest when nothing is happening, and the risk is one showing late or not at all. Tick off here with the date.

1. [x] Restart the game fully (not `/reload`), log in: no error message in chat, `/rozza errors` is empty. (Myles, 1.16.2, on the priest Darklotus, 2026-12-22; right-click camera and the proc Test there too)
2. [ ] Procs, out of combat: stand still 10 seconds, then get a proc. It shows at once.
3. [ ] Procs, in combat: start a fight after standing still 10 seconds. The first proc shows as fast as before. If one is missed, `/rozza proccheck` while it should be up, and send what it says.
4. [ ] Procs end on time: the art goes when the proc is used, and when it runs out. Missile Barrage's timer counts down.
5. [ ] Change talents or learn a spell: the Procs page and alerts still match.
6. [ ] Your own procs: get a short buff, open Procs, "Show me". It's in the recent list; Add it, change art and side, then get it again both out of combat and in combat. (In combat it may not show if the game hides it: note which buffs do.)
7. [ ] (glow after closing the bags: confirmed 1.16.3; logging out and in not reported) Bags: log in, open the bags: nothing glows but what was still new last time. Loot something: that glows until you point at it, also after closing the bags or logging out.
8. [ ] `/rozza move`: every piece has a box, drags, and stays put after `/reload`. Right-click puts one back.
9. [ ] Sniper: add an item at 80% of its disenchant value. The max looks right, finds are under it, and nothing is bought without a click.
10. [ ] Farming session, info strip and tooltips still update as they should.
11. [ ] The new look (1.16.0, fonts from 1.16.1: titles in a storybook hand, other words in a plain rounded one, not the game's own font): open every page of the main window, the bags, bank, a profession, the auction house, and `/rozza move`. Nothing is a green or white square, no words sit on a frame, everything still drags and clicks (try the close buttons and the tabs), and item tooltips go back to the game's own look after one of ours.
12. [ ] Older, never confirmed: health and mana globes, the water breathing warning, the Battle Shout reminder.
13. [ ] (shows on ore: confirmed 1.17.1; herbs, range, after a fight and untargeted heals not reported) Sparkle (1.17.0; GatherGlow off first): Map nodes, Sparkle tab, Test, then turn on Herbs and walk up to one. It sits on the plant, goes when picked, comes back after a fight, and heals/buffs with no target still land on you. If nothing shows, `/rozza sparklecheck` next to the herb.
14. [ ] Travel time (1.18.1): set a map pin, then try a selected quest. The top bar shows how far it is; run towards it and after a few seconds the time shows too. The slot goes when nothing is tracked. If it doesn't show, `/rozza travelcheck`.
15. [ ] Fishing (1.19.0): equip a pole, stand at water, space casts, space at the splash reels in and the fish goes in the bag, space casts again. Space jumps while running, in a fight, and with the pole away. If not, `/rozza fishcheck` with the line out. While you fish the splash is loud and music is off; your volumes come back 10 seconds after the last cast and at once in a fight.
16. [ ] Buff ranks (1.19.2): target a low-level friendly player (Buff your target on). The icon names a lower rank and it lands. If not, `/rozza buffcheck` with them targeted.
17. [x] (right-click and Alt confirmed 2026-12-25; drag and vendor not reported) Scrolls (1.20.0, mage; turn "Right click mage scrolls" off): right-click a "Scroll: ..." in the bag and it is comprehended; left-click and drag still work on it, the tooltip doesn't flicker, and at a vendor right-click still sells. Hold Alt: only the scrolls stay lit. If not, `/rozza scrollcheck`.
18. [x] (Myles 2026-12-25: "looks pretty good", high 30s to 63 fps; turning it off again not reported) Graphics (1.21.0): turn Forever Graphics Enhancer off, turn Graphics on in Settings, /reload. The world looks as it did; sliders change it after a moment; FPS shows in the top bar; turning it off and /reload puts the old look back. If not, `/rozza gfxcheck`.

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

- **Something laid over our windows.** The hub and bags are `SetToplevel`: the game raises such a window as a whole over anything else on its strata, whatever the frame level. Put an overlay on a higher strata (or make it the window's child). Don't count on `SetPassThroughButtons` / `SetPropagateMouseMotion`.
- **Secure buttons** act on release with `useOnKeyDown=false`; nothing secure can move, show or change binding in a fight. PLAYER_REGEN_DISABLED comes just before the lock. A spell can aim at an item with `target-bag` / `target-slot`.
- **The game's own settings (CVars)** always go through `R.Game:Hold/Release` (Core/Game.lua), so the player's come back.
- **Objects in the world** can't be seen by addons; only the one the game picks as "softinteract" (Sparkle.lua, Fishing.lua).

## 6. What each module does (current state)

| Module | Does | Status |
|---|---|---|
| Info strip | Gold with session spend/earn by source, AH money due (sold, in mail), all characters; bag space; durability | working |
| Economy | Vendor/AH prices on tooltips (Auctioneer or Goldwright switch); craft panel with vendor, AH and craft-then-disenchant routes; Deals; disenchant Shopping list (pay-up-to prices for cloth/leather); Sniper | working (sniper confirmed 2026-12-12; tweaks later) |
| Sniper | Every few seconds while watching: browse the AH, flag snipe-list items, vendor profit, disenchant profit (min profit, min return %, spend cap). Buy (gear 1 click; commodities Buy + Confirm), re-check after each buy and after failures (3 tries), timeouts at every step, tooltip tag "ROZZAsnipe: bought to VENDOR/DISENCHANT", background sound and chime-only while watching | working: panel, Checking speed, no dropped requests confirmed 2026-12-12 |
| Bags | Single bag window by category, bank window, alts, mail tracking, stack/fill bank, junk selling, Buy tab | working |
| Farm | Sessions with vendor / AH / craft values, gold looted, history | working |
| Map nodes | Herb/ore pins; golden sparkle on the nearest node (options per character) | working (sparkle seen on ore; herbs not reported) |
| Threat | Threat meter, DPS meter (2 decimals) | working (DPS confirmed 2026-12-12) |
| Buffs | Missing class buffs for you, your group and your target, and picked consumables (click; class buffs also wheel/key) | working (target buffing confirmed 2026-12-12) |
| Class tools (was Combat cues) | Wand on right-click, wand sound volume; mage scrolls | working (wand confirmed 2026-12-12, scrolls 2026-12-25) |
| Procs | Proc alerts from your buffs and the game's spell glow, per class (page shows your class only). Every class has a file (1.4.0; names from guides, unchecked in game). Mage: Clearcasting, Heating Up, Fingers of Frost, Brain Freeze, Missile Barrage. Priest: Surge of Light, Clearcasting, SW:D kill icon | 1.2.0 adds flank brackets (art per proc, one per side, burn down / charges); mage procs and brackets untested in game; SW:D confirmed 2026-12-12 |
| Target finder | `ROZZAfind` macro on the action bar: targets nearest match, `/tm !N`, drops dead targets, several names step through skull, cross, square... | working as intended, confirmed 2026-12-12 (tweak only if bugs turn up) |
| Graphics | Grass, view distance, weather past the game's sliders; FPS in the info strip; off by default | working (2026-12-25) |
| Fishing | Space casts and reels in with a pole on; other sounds quiet, splash loud | working ("looks good so far", 1.19.1) |
| Travel time | Distance and time to the map pin or selected quest, in the info strip | built 1.18.1, not reported |
| Link | On joining a group, links by itself: the friend's XP% (red in a fight) and flight with ETA on a bar under the info strip; flight times and nodes shared | working (both players, 2026-12-26: XP, combat red, flight, nodes and flight times synced) |
| Flight timer | Times flights, counts down the next time | working |
| Social | Buff thanks (rate limits, per person, "thank everyone" mode, random emote, ignores warrior shouts), emote wheel on ` | working |

## 7. Licences of addons used for reference

| Addon | Licence | What we did |
|---|---|---|
| BlazeDisenchant | MIT | Disenchant tables adapted in `Modules/Economy/Disenchant.lua`; licence kept in `Disenchant-LICENSE.txt` |
| Goldwright | All rights reserved | Read for API facts only; no code copied |
| MageProcs | All rights reserved | Read for facts only |
| BuffTap | MPL-2.0 | Not copied; ROZZAui's own code |
| Mark Your Target | GPL-3.0 | Ideas only (`/tm !N`, `/cleartarget [dead]`, saved macro); not copied |
| MeffortSuite / Wandcraft | not read | Only their CurseForge descriptions (right-click to wand); ROZZAui's own code |

## 8. Open items

**Ideas for after 2.0** (none started; Myles decides)
1. Warlock on Class tools: shards, demons, stones. Waiting for what Myles uses of WarlockKit.
2. Fishing: automatic lure, catch log.
3. Gear upgrades and what to keep (they have CheapUpgrades and KeepOrToss now).
4. Graphics: Shadow Texture Size. Forever Graphics Enhancer had it at 2048, the game's normal looks to be 1024; Myles finds the softer look nice, so it stays out unless they ask.
5. Not planned: action bars, healing frames, quest voices (Bartender, VuhDo and Spoken do those).

**Built, not yet seen working in game**
- Cure warning (2.3.1): the sign on the stock frames in a fight, and that it goes with the debuff. `/rozza cleansecheck`.
- Buffs: a lower rank for low-level targets (1.19.2; the 10-level rule is Classic's), target before food (1.20.6), elixir refused by a stronger buff (1.17.2).
- Sparkle: on herbs, options per character (1.20.1). Untargeted heals with it on: the friend is testing.
- Scrolls: left-click, drag and selling at a vendor (Myles tests with the next scroll). `/rozza scrollcheck` after a click tells whether the direct cast or the macro does it.
- Travel time (1.18.1). Procs: most classes' buff names come from guides; `/rozza proccheck` with one up gives the real one.
- Priest: Holy Purpose (1.20.7), the free Holy Nova. In the data only the talent Searing Light triggers it, though Holy Nova's tooltip promises 5% without. Myles has never seen it and doesn't mind.

**Known, on their characters:** ForeverFishing was still on for the mage on 2026-12-25; it and our Fishing both want the space bar.

### Code review to-do (from the 0.10.12 review)

**Done in 0.10.13** (tests pass; still needs Myles's in-game check): 7 snipe-list ✕ remove; 8 money parsing ("1g 50" = 1g 50s, "2g5" = 2g 5s, "5c 3" rejected); 9 shift-click on an alt's item (now `HandleModifiedItemClick`, pcall'd); 10 `T.Money(copper, colour)` tints the digits (disenchant buy-under line, info strip gold); 19 `/rozza <id>` explains page-less or switched-off modules, and the hub won't open them; 20 farm ignores gear you take off and the results of Disenchant/Milling/Prospecting or a learned recipe (3 s, plus loot windows within 10 s); 21 bag "Free" cell prefers an ordinary bag; 22 the 12-find cap keeps finds being quoted/bought; 23 combat-hide toggle applies at once; 25 README module table; 26 gold tooltip now says "AH net this session" with "spent, collected, still due" under it; 27 snipe-list reasons (see below).
24 checked: BlazeDisenchant has the same rule (its `Data.lua:82`), so it's carried over as intended. No change.

27 as built: the Sniper tab's add row has a "Why:" button (Just want it / Disenchant / Vendor / Resell on AH; remembers the last one), and each list row has a reason button you click to change it, plus "DE ~X" (or vendor/market) after the name, in warning colour when it's below your max. Picking Disenchant snapshots the mats' prices (`snipeAdded`). A list find shows the reason in its tag, how many at that price, how far under your max and the profit for all of them (0.10.14 dropped the mat-price line); the border turns warning colour and the profit goes red when DE value is under the price. Hovering the find lists every mat with chance, price now and then. Not built: the optional "follow DE value" auto-max.

**0.10.14** (local, from Myles's 0.10.13 test): money input, gold tooltip and farm confirmed working; alt shift-click does nothing with chat closed (expected: it links into an open chat box or the snipe item box). Snipe add-row price box widened (hint overflowed); own-search pause cut from 20 s to 10 s; sniper find rows tidied to two lines (price and how many, then how far under your max and the total), the mat price line dropped (it's in the hover tooltip), right note shortened to "DE profit each" / "DE below max". Local repo on his PC: `Documents\GitHub\ROZZAui`; git is GitHub Desktop's (`%LOCALAPPDATA%\GitHubDesktop\app-*\resources\app\git\cmd\git.exe`). Don't rewrite files with PowerShell 5.1 `Get-Content`/`Set-Content` (it mangles UTF-8 and adds a BOM).

**0.10.15** (local): Myles saw finds sit on "Checking" for 10–15 s, so they'd sold by the time Buy showed. Likely cause: browse requests (next pass, more pages) were sent while a find's lookup (`SendSearchQuery`) was waiting for its answer, and the server dropped the search; the watchdog then dropped the find after 10 s and the next pass found it again. Now lookups jump ahead of browse traffic, nothing else is sent until the lookup answers (or 2.5 s), the queue moves on the moment it answers, an unanswered lookup is re-asked once at 4 s and dropped after the second, and an empty first item-search answer with more to come is waited for, not treated as "gone". Needs his in-game check: how long "Checking" lasts now.

**0.10.16** (local): the sniper always starts stopped when the auction house opens, and closing the auction house stops watching (sound settings put back). `snipeOn` is no longer carried between visits; Myles wants it only on when he presses Start watching.

**0.10.17** (local): sniper finds no longer warn "DE below max" (Myles: "profit is profit", he decides on the profit shown). Instead, Disenchant-reason finds warn when the mats are falling: `S.MatTrend` compares the mats' value now with their Goldwright 7-day average (`avg7`), or without one with the prices snapshotted when added; 10% or more lower (`S.FALL_PCT`) gives an orange border and "mats falling ↓N%" instead of "DE profit each". Hover shows each mat now vs 7-day/was with ↑/↓, the overall % and the biggest faller. The "below your max" orange stays on the Sniper tab's snipe list only. Threshold may need tuning after he's used it.

**0.10.18** (local): disenchant Shopping list no longer makes every in-between mat it can. Myles's Medium Hide row (Hillman's Shoulders) was turning Medium Leather into Light Leather into Ruined Leather Scraps when buying Medium Leather was cheaper. `Shopping.lua` now works out each row per target cloth/leather: an in-between mat is made when that's how the target goes in (Cured Medium Hide from Medium Hide), otherwise bought or made, whichever is cheaper (`Cost`, `Raws`). Pushing to GitHub works from this PC now (signed in via Git Credential Manager).

**0.10.19** (local): craft panel (and Craft profit) price each mat as bought or made by one of your characters, whichever is cheaper (`Rec.MatCost`, up to 3 levels, needs to save 1c+; `Rec.Producers` cached, cleared on RECIPES_UPDATED). Myles's case: Cured Medium Hide 5s 44c on the AH vs Medium Hide + Salt. A made mat shows a gold CRAFT tag; hovering it lists what goes in, who makes it and the buying price.

**0.10.20** (local): under a CRAFT mat the craft panel lists its ingredients, indented, each with its own AH/VENDOR tag and price (nested crafts indent further), then "or buy the X" with the buying price. Prices in mat rows are per unit, as before.

**0.10.21** (local): Craft profit tab shows any character's professions, not just the one logged in. A character button left of the profession chips (shown when more than one character has recipes saved) cycles through them, you first (`db().craftChar`; profession chips follow the picked character). Recipes are only saved when each character opens each profession once.

**0.10.22** (local), Target finder: Myles tested range. `nameplateMaxDistance` accepts 100 on Forever (left at 100 on his PC), but the ROZZAfind macro (`/target Name`) still reaches a unit before its nameplate appears, so the macro stays the targeting method; nameplates can't beat it. He heard the alert chime only after pressing Find (the target's plate appearing), then again closer (plate coming back). Fixed: each match chimes once (remembered 5 min by GUID), never for your current target or anything ROZZAfind just targeted; nameplate checks now guard secret values (item 16). Still unknown: whether his enemy nameplates are switched on at all (`nameplateShowEnemies`, V key); with them off the alert can't fire before targeting.

**0.10.23** (local): new **Flight timer** module (`Modules/Flight/Flight.lua`, new `.toc` line: needs a full WoW restart). No page or dock button, just its Settings card. Hooks `TakeTaxiNode(slot)` (destination `TaxiNodeName`, origin = the node `TaxiNodeGetType` calls CURRENT, falling back to `C_TaxiMap.GetAllTaxiNodes`), times from `UnitOnTaxi` true to false, saves `R.db.flightTimes["From > To"] = { secs, at }` account-wide. First flight on a route counts up; later ones count down with a progress line. Draggable bar (`pos`), survives /reload mid-flight (`R.char.flight`). Unverified on Forever: that `TakeTaxiNode`, `TaxiNodeGetType` and the CURRENT node work there.

**0.10.24** (local): craft panel mat rows now show the whole amount and its cost (qty × each), so the top-level rows add up to "Mats cost". Ingredients of a made mat are scaled to how many you need (2 Bolts of Silk = 8 Silk Cloth), and "or buy N× X" shows the price for all N. Before, rows showed one item's price next to the count and ingredients were per single make.

**0.10.25** (local): mail **Send to** list (`Modules/Bags/Mail.lua`). While the To: box has focus, a list beside the mail window suggests your own characters, friends (character list and Battle.net, online ones with a green dot) and Battle.net friends' other characters. Battle.net only shows the character a friend is on now, so every character seen is remembered in `R.db.friendAlts[battleTag]` (on login, friend events, mail open); only friends still on the list are suggested, and only on your server (GUID server number). Typing matches any word of the name or the friend's BattleTag name ("bob" lists all Bob's characters). Click fills To: and moves to Subject. Unverified on Forever: Battle.net field names, and whether `characterName` is the full two-word name.

**0.10.26** (local), Buffs finishing pass (Myles: self buffs work in game):
- **Mouse wheel fix.** A wheel binding only sends a key-down click and the reminder acts on release, so the wheel never cast. The wheel now binds to its own invisible secure button `ROZZAuiBuffWheel` (`AnyDown`, `useOnKeyDown=true`) that mirrors the reminder's attributes.
- **Group buffs** (`group`, on). Buff defs with `others = true` (int, fort, spirit, shadow prot, MotW, paladin blessing) are checked on party/raid members in range after your own buffs (before consumables). The button's `unit` attribute is set to them. Group version (`groupSpells`, on: Arcane Brilliance, Prayer of Fortitude/Spirit/Shadow Protection, Gift of the Wild) is used when 3+ in one subgroup need it, you know it and you have a reagent (17020, 17028/17029, 17021/17026).
- **Nearby** (`nearby`, off): friendly players by nameplate (plus target) not in your group, only while mana ≥ `nearbyMana` (50%). Needs friendly nameplates on. Shown with a plain edge and "nearby  Name". After a click, that GUID is skipped 5 s, and for 10 min after two tries (too low level, etc.).
- Rechecked every 2 s out of combat while grouped or nearby is on, plus on party/raid/nameplate aura events, roster, nameplate add/remove, target change, and mana crossing the line.
- Unverified on Forever: range check (`C_Spell.IsSpellInRange`), whether the nameplate unit tokens still match when the click lands, and whether a too-high rank fails on low-level targets.

**0.10.27** (local): Myles: nearby buffing didn't offer anyone. Cause unknown, so:
- **Range check loosened for strangers.** No answer from the range check now counts as in range: `UnitInRange` only works for group members, so strangers were always "out of range" when `C_Spell.IsSpellInRange` gave nil. It now gets the spell ID. Secret `UnitIsPlayer`/`UnitIsFriend` answers count as yes.
- **`/rozza buffcheck`** prints why: nearby on/off, mana %, combat/mounted/resting pauses, what's first in line, nameplate count, friendly nameplates CVar, and per player the reason they're left out.
- Other-players setting descriptions shortened (they were cut off).

**0.10.28** (local): **Shadow Word: Death indicator** (`Modules/Buffs/Death.lua`, new `.toc` line: full restart). Own code; Myles pointed at the CurseForge "Shadow Word: Death Indicator" for the idea only.
- Priests only, and only once SW:D is known. Settings are on the Buffs page under "Shadow Word: Death" (`swd`, `swdMode`, `swdSound`, `swdPos`).
- A 52 px icon with a red edge lights up while the target is in range, with a pop, a raid-warning sound once per target, and a cooldown swipe.
- **Kill range** (default): target health ≤ SW:D's lowest hit, read from its tooltip ("X to Y"), plus 0.429 × shadow spell power (`GetSpellBonusDamage(6)`). A max health of exactly 100 is treated as a percentage, falling back to 20%. Other modes: under 20/25/35% health.
- If target health is secret: falls back to the % line through `UnitHealthPercent(target, false, colorCurve)`, with a step curve (`C_CurveUtil`) setting the icon's alpha, all in pcall. Unverified on Forever: whether health is secret, the curve API, and whether curve x is 0–1.
- Draggable via the Test button.

**0.10.29** (local): Myles's `/rozza buffcheck` said "mana: can't read it", which blocked all nearby buffing (it found Ladro, who would get Divine Spirit).
- `ManaPct` now tries `UnitPowerPercent`, then `UnitPower/UnitPowerMax(player, 0)`, then the current power type.
- If mana still can't be read, nearby buffing is **not** blocked (`ManaOK`), since it only runs out of combat anyway.
- buffcheck now prints which mana source worked, or which came back secret.
- buffcheck no longer lists your target twice (target + nameplate).
- Next: get the buffcheck mana line from him to see which API is secret on Forever.

**0.10.30** (local): buffcheck showed UnitPower secret, UnitPowerMax a number, and UnitPowerPercent (no curve) secret. So mana can't be read as a number on Forever.
- `ManaFade(b)`: for a nearby suggestion with hidden mana, the button's alpha comes from `UnitPowerPercent("player", 0, false, stepCurve)`: 0 below `nearbyMana`, 1 above. pcall'd. Re-applied on UNIT_POWER_UPDATE (`btn.fading`).
- The wheel isn't bound for nearby suggestions while mana is hidden, so you can't cast blind while it's faded. A click on the faded button still casts.
- Unverified: whether UnitPowerPercent takes a curve as its 4th argument on Forever (the health one takes it 3rd), and whether curve x is 0–1.
- His buffcheck also showed nameplates on screen: 0, so nobody nearby to offer to.

**0.10.31** (local): Myles: the nearby suggestion shows for his target (nameplates off), but clicking it doesn't cast. Cause unknown.
- `M:WatchCast(cur)` (from PostClick, only when the unit isn't "player") prints the game's UI_ERROR_MESSAGE / UNIT_SPELLCAST_FAILED, or after 1.5 s says the click started no cast and gave no error (with the unit token).
- Next: his chat line tells us whether it's a game refusal (range, level, faction) or the secure click not firing.

**0.10.32** (local): his line: "Power Word: Fortitude on Kaybar: the click didn't start a cast, and the game gave no error. (unit nameplate1)". A secure spell click with unit=nameplateN does nothing on Forever.
- `Nearby` now adds "target" first, so your target is used as "target" (and the nameplate copy is deduped).
- Other nameplate strangers: type "macro", macrotext `/target nameplateN` + `/cast [@target] Spell` + `/targetlasttarget`. Unverified that /target nameplateN works on Forever; the WatchCast line will say.

**0.10.33** (local): Myles: the button flashed on and off at the edge of range.
- `Steady(guid, ok)`: group and nearby players must be in range `M.STEADY_IN` (2 s) before being offered; the one on the button stays until out of range `M.STEADY_OUT` (3 s). State in `M.seen[guid]`.
- Range ticker is now every 1 s (was 2).
- Tests set `BU.STEADY_IN = 0` up front; "range edge: no flicker" tests it with a fake clock.

**0.10.34** (local): SW:D leeway slider (Myles asked for one).
- `swdRisk` (default 0, -20 to +50, step 5). `M.DeathLine(dmg)` = lowest hit × (1 + risk/100); kill range uses it. Only affects Kill range mode, not the % modes.
- New `W.Slider(parent, get, set, min, max, step, fmt, width)` in Core/Widgets.lua: thin track, gold fill and thumb, value text left; mouse wheel steps it. First slider in the addon; looks unverified in game.

**0.10.35** (local): Myles: nearby buff kept flashing up for someone, and kept showing when they were out of range.
- Likely cause: `Reachable(..., loose)` counted an unknown spell range (nil, common for strangers) as in range.
- Now: unknown range → `CheckInteractDistance(unit, 4)` (28 yd, out of combat only); still unknown → out of range.
- Risk: if both come back unknown on Forever, nearby buffing finds nobody; buffcheck will list them as "out of range".

**0.11.0** (local, new .toc lines: full restart): **Combat cues** module split out of Buffs (Myles: "split out combat cues", wand muting and wand right-click together).
- `Modules/Combat/Combat.lua` (module id `combat`, icon `Media/Icons/combat.tga`, a generated crosshair): proc alerts (moved from Buffs), wand sound (moved from Threat), wand right-click (new). `Modules/Combat/Death.lua` (git mv from Buffs; `M = R.modules.combat`).
- `M:Migrate()` (once, `db.migrated`): moves procs/procSound/procPos/swd*/ from `R.db.modules.buffs` and wandVolume from `R.db.modules.threat`.
- Shares Buffs' spell helpers: `R.modules.buffs.Known` and new `M.SpellInfo` (the global GetSpellInfo doesn't exist on Mainline; the tests caught the moved code calling it).
- Wand right-click: secure button `ROZZAuiWandShoot` (macro `/target [@mouseover,harm,nodead]` + `/cast [@target,harm,nodead] !Shoot`, AnyDown + useOnKeyDown) and a `SecureHandlerStateTemplate` header with state driver `[@mouseover,harm,nodead] on; off` whose `_onstate-wand` does `SetBindingClick(true, "BUTTON2", ...)` / `ClearBindings()`. Works in combat; set up only out of combat when `wandClick`, Shoot (5019) known and a wand is equipped. Unverified in game: whether BUTTON2 overrides take the world click on Forever, and right-drag camera over an enemy won't turn.
- "Class extras" Planned card removed. README and module tables updated.

**0.11.1** (local): **sniper rules** (Myles: "rather than just adding a single item... all items uncommon and higher within a level range").
- `db().snipeRules` = list of `{ q (2/3/4 min quality), kind ("gear"/"armor"/"weapon"), lo, hi (required level), max (copper each, 0 = none), pct (0 or 50–100: at most this % of market value), on }`. A rule needs max, pct or both.
- `S.RuleFor(itemID, price)` → rule, worth, limit (first matching rule). `S.ItemFacts(id)` caches quality/required level/ilvl/class from `C_Item.GetItemInfo` (requests the load and skips the item this pass if not loaded). Market value via `P.AHAvg`, cached 2 min. With pct but no market value: skipped unless max is set.
- `S.Judge`: snipe list first, then rules (reason "rule", `f.rule`, `f.limit`), then vendor, then disenchant. `Limit(f)` for rules = `f.limit`. Gear only, so never commodities.
- Sniper tab: "Rules" section above the snipe list: Quality / Gear-Armor-Weapons buttons (click to cycle), level from–to, Max each, "≤ N% market" button, Add; rows with on/off toggle and ×. Finds show tag "Rule", the item's level, market value if the rule uses it, "under market"/"under your max". Bought items' tooltip: "bought by a rule" + the rule.
- Unverified in game: how many finds broad rules throw up (the panel keeps 12), and whether item info loads fast enough during a full AH browse (unloaded items are caught on later passes).

**0.11.2** (local): sniper panel rework (Myles: only a few items visible, no scrolling, snipe-list items not always showing when disenchant finds had more profit).
- Panel is anchored to the auction house's top and bottom (same height), 560 wide, rows 58 px (was 7 fixed rows of 76 px, ~600 px tall). Rows are made as needed for the height; mouse wheel scrolls (2 at a time), thin scrollbar.
- Two sections with headers: "Your snipe list and rules", then "Vendor and disenchant profit". Per-find drawing moved to `E.FillRow(r, find)`; `MakeRow`, `Fits` in SniperUI.lua.
- `S.MAX_FINDS = 30` (was 12) and the cap only drops vendor/disenchant finds: snipe-list and rule finds are never pushed out.

**0.11.3** (local): disenchant maths checked (Myles asked).
- Our table (from BlazeDisenchant/Disenchantry) was compared with Goldwright's DisenchantData.lua (the game's own groups, build 1.60.1.70938) for every class/quality/level 1-99: 188 of 500 level pairs differed, now 0. Fixed: green weapons 21-30 gave the wrong essence (Greater Magic instead of Lesser/Greater Astral); blue 56-60 gives only Large Brilliant Shard (no Nexus chance); blue 61+ Nexus chance 1% (was 0.5%); green 66-99, blue 81-99 and purple 89-99 had no estimate at all.
- `R.Disenchant.Value` asks `Goldwright.DisenchantOutcome` and gives nothing for items Goldwright lists as never disenchantable.
- `P.Cut()` with Goldwright as the source uses `Goldwright.CUT[house side]` (measured from sale mails), rounded to a whole percent; the 5%/15% setting is the fallback.
- Price source checked, no change: mats come from `P.AHAvg`/`P.AHMin` through `Goldwright.ItemData`, which already takes the newest of the data pack, your own full scan and your last search of that item. Sniper caches DE values for 2 min.
- To recheck the table: scratchpad script `de_compare.py` (loads both files in lupa and diffs Results against DISENCHANT_GROUPS); the test "disenchant table matches Forever's groups" spot-checks it.

**0.11.4** (local): mail "send to" list wasn't showing friends (Myles: his alts show, friends don't). Not reproduced, guessed causes fixed:
- Order is now online Battle.net friends, character friends, your alts, then friends' alts. Before, alts came first and with 10+ alts filled every row until you typed.
- Battle.net friends (and their remembered alts) on another server number but the same realm name (connected realms) are offered: `MailableServer` in Mail.lua.
- `/rozza mailcheck` prints what the game returns for character and Battle.net friends and why each is or isn't offered. If friends still don't show, get that output.

**0.11.5** (local): mailcheck showed the real cause. Myles is on server 6797, his Battle.net friend's character (same world, Redridge) on 6923, and Forever gives no realm names (GetRealmName and gameAccountInfo.realmName both empty). `MailableServer` now offers a friend when there are no realm names to compare. His character friends list is empty (0); his alts are all under S6797. Confirmed 2026-12-12: mail to the friend works.

**0.11.6** (local): the code bugs from TODO-v1.md section 1 (items 12-15, 18 below), tests pass, not seen in game:
- 12: `FarmValues:Item` caches each item's values 30 s (`V.CACHE_SECS`), not while the vendor price is still loading; cleared on PRICES_CHANGED and RECIPES_UPDATED. The old body is `V:Work`.
- 13: your own `SendBrowseQuery`/`SendSearchQuery` drops the pass in progress (its queued browse/more requests) and pauses 10 s (`S.YouSearched`); `S.browseOurs` marks whose browse results are on screen and `OnBrowse` ignores yours. Watching also waits while the pointer is over the AH's Browse results (`S.YouAreBusy`, `AuctionHouseFrame.BrowseResultsFrame`). It still uses the Browse list for its passes (that's the only whole-AH query).
- 14: `S.ErrorIsOurs`: posting-only errors (`S.POST_ERRORS`) and any error after you post or cancel (hooks on PostItem/PostCommodity/CancelAuction set `S.userActedAt`) since the buy's last step aren't counted against the buy.
- 15: DPS bars use one kind throughout: per second (`amountPerSecond`, full = `maxAmountPerSecond` or the top source's) when the game gives it, else total.
- 18: `Core/Boot.lua` PLAYER_LOGIN calls `R.Sniper.SoundBack()` before modules start, so crash-changed sound settings come back with Economy off too.

**0.11.7** (local): Myles confirmed Buffs click casting, mouse wheel, group buffs and the mana fade. He asked to drop nearby buffing of strangers unless they're targeted: `Nearby()` now only looks at "target" (no nameplate scan, no nameplate events). The setting key is still `nearby`, card renamed "Buff your target". The nameplate macro path in Update stays but is no longer reached.

**1.0.0** (pushed 2026-12-12): every section 2 check in `TODO-v1.md` confirmed in game. The five extras (Fishing, Graphics, buff-based proc alerts, minimap pins, sniper DE-follow max) moved to 2.0: Settings roadmap tag now reads "IN 2.0" (`Core/Widgets.lua` TAGS.planned), README has a "Coming in 2.0" list and a Flight timer row.

**1.0.1** (local): Myles: after targeting someone once, the target-buff icon popped in and out every couple of seconds. Cause not proven. `NextNearby` now takes one range answer per person (any missing buff in reach) instead of feeding each spell's range into `Steady` in turn, which could flip it; buffs they already have no longer count. With `/rozza debug` on, chat says each time the button shows or hides and why (`M.why`: combat, mounted, resting, mana, skipped, has every buff, out of range...). If it still flickers, ask for those debug lines.

**1.1.0** (local, new .toc lines: full restart): new **Procs** module (Myles: "start work on a procs module... sub categories for each class... start with mage"; SW:D moves there as it works like a proc).
- `Modules/Procs/Procs.lua` (id `procs`, order 35, icon `combat`): alert row moved from Combat cues; a proc shows while its buff is on you (`C_UnitAuras.GetPlayerAuraBySpellID` by ID, then `GetAuraDataBySpellName`; a buff with secret details still counts) or one of its listed spells glows. Unlisted glows still show ("Other spell glows" setting). Per-proc on/off (`db.off[key]`). Cooldown swipe when the buff's time is readable. `M:Class(file, def)` registers a class; the page shows only yours. `/rozza proccheck` lists each proc's state and your buffs with IDs (to learn names on Forever).
- `Modules/Procs/Mage.lua`: Clearcasting (12536), Hot Streak (48108, glow Pyroblast), Fingers of Frost (44544/74396, no glow link: Ice Lance glows on any frozen target), Brain Freeze ("Fireball!"/57761, glow Frostfire Bolt), Missile Barrage (44401/79683, glow Arcane Missiles). Names/IDs are the usual ones, not checked on Forever.
- `Modules/Procs/Death.lua` (git mv from Combat; `M = R.modules.procs`), registered as the PRIEST class with SW:D options. Holy Fire → free Holy Nova still to add once its buff name is known (proccheck).
- Settings move: `procs/procSound/procPos` → `on/sound/pos`, `swd*` same names, from Combat cues (and Buffs) db into Procs. Combat cues now wand only.

**1.2.0** (local, new texture files: full restart): proc **flank brackets** (Myles: "flank brackets that empty to show charges or time"; art style from his arcane drawing; "only one side not mirrored": each proc has its own side).
- `Media/Procs/*.tga`: arcane (Myles's drawing, he drew it and OK'd using it), clearcast (white recolour), brainfreeze (violet recolour), fire and frost drawn in code. Sources and scripts in `dev/art/` (`python dev/art/make_textures.py dev/art/arcane_source.png <outdir>`; needs Pillow + numpy). All share one layout: crescent bowing left, tips ~89% across; the right side is the texture flipped with SetTexCoord.
- Procs gain `art`, `side`, `charges`. Mage: Missile Barrage left (arcane), Hot Streak left (fire), Fingers of Frost left (frost, 2 charges), Clearcasting right, Brain Freeze right. Home side taken: the other side; both taken: icon row. Newest proc gets its home side.
- Burn down: visible part = bottom `fill` of the texture (`exp`/`dur` from the buff); charges: `applications / charges`; hidden (secret) or glow-only: full. Ghost copy at 14% shows what's gone. Alpha flicker per art (arcane fast crackle, frost slow).
- Settings: Flank brackets on/off, names under them, size (default 300 px tall), distance (centre to tips, default 70). Test alert shows a pair burning down over 15s; drag between them to move (`bracketPos`).
- Myles may redraw fire/frost in Photoshop; send 2x size transparent PNGs drawn on the same crescent.

**1.2.1** (local, new pip textures: full restart): brackets confirmed showing in game, but too close and low. Defaults now size 320, distance 220, holder CENTER +40 (from Myles's marked screenshot); `bracketLayout = 2` moves existing setups once. New **stack counters** (`def.counters`): pips over your head (holder centre, size/2 - 20 up), lit per stack, pulse at max. Mage: Arcane Blast (debuff on you, 36032, max 4, cyan). Read via GetPlayerAuraBySpellID then by name HARMFUL/HELPFUL; secret stack count hides it (proccheck says "hidden by the game"). Art: `dev/art/pips.py` makes `pip.tga`/`pip_empty.tga` (white, tinted in code). Note: in the test mock, unset frame fields return a function, so module state lives on M (e.g. `M.counter`), not on frames.

**1.3.0** (local, new .toc line `Modules\Procs\Art.lua` + textures: full restart): Myles's reworked art for six schools (arcane, holy, nature, shadow, frost, fire; 512x1024), and a new bracket animation (Myles: the straight horizontal cut "more interactive with the artwork"):
- arrives sweeping up from the bottom with a flash; burns away from the top behind a ragged feathered edge (`burnmask` MaskTexture slid down and swayed sideways, so it licks); ghost at 14%;
- a spark rides the burn line on the art's own curve (`R.ProcArt[art].spine`, 33 rows traced from the alpha), shedding embers per style (fire rises, frost falls, arcane bursts, shadow drifts); glow copy (ADD) breathes, faster under 3s; arcane-family art crackles;
- a charge lost throws a burst; leaving flares and fades over 0.4s instead of vanishing.
- Burn runs over the art's own top..bottom (art fills ~19%-84% of the texture), tips ~75% across. Default size 460 (`bracketLayout = 3` scales existing sizes by 1.45). No MaskTexture in the client: falls back to the straight cut.
- Holy, nature and shadow art are in but unused until those classes get procs.
- Test mock now returns nil for unset lowercase fields (like WoW), not a function.

**1.3.1** (local, /reload): Myles: after Test alert "the whole rozza ui freezes and you cant click anything within rozzaui". Cause not found from here. Made it fail safe: the bracket OnUpdate runs under pcall and on an error stops and prints it once; bracket placement errors print once and fall back to icons; the test's 15s tidy-up hands the mouse back first. The holder (now LOW strata) never takes the mouse; a small "Drag to move" grip shows during the test instead of a 440px drag area. If it recurs, the printed error says where.

**1.3.2** (local, /reload): stack counter pips movable on their own (Myles: "I need the pips movable too"). During Test alert they take the mouse with a "Drag the pips" hint; saved as `counterPos` (relative to UIParent; empty = default spot above you, anchored to the brackets). Procs page: "Stack counter position" Reset button.

**1.3.3** (local, /reload): small reminders (`def.minis`: icon + name + seconds, stacked above a bracket's top tip). Mage: the proc from Scroll of Imbue Quickening (Myles: "it only shows up as a buff... a small reminder, maybe above the right bracket"). Buff name not known (no web source); watching "Quickening"/"Quickened", deliberately not "Imbue Quickening" in case that's the always-on weapon imbue. Waiting on /rozza proccheck with it up for the real name/ID. Shown in Test alert.

**1.4.0** (local, new .toc lines + textures: full restart): procs for every class (Myles: "lets get started on all the other classes procs"). New `Modules/Procs/Warrior, Paladin, Hunter, Rogue, Shaman, Warlock, Druid.lua`; priest procs in Death.lua. Names come from guides to Forever's reworked talents (gamer-guides, conquestcapped, games.gg, warcrafttavern), none checked in game: each class needs a proccheck pass.
- Warrior: Overpower, Revenge (glow only), Victory Rush; small Enrage, Flurry (starts off); Reckless Swings pips (4).
- Paladin: Light's Vigil, Exorcism glow; small Iron Creed (starts off); Unsealed Wrath (3) and Vengeance (5) pips.
- Hunter: Rapid Killing, Quick Shots/Deadly Aspects; Sniper Shot pips (3).
- Rogue: Cutthroat (Ambush glow), Remorseless, Riposte (glow); small Venom, Poised (starts off).
- Shaman: Clearcasting, Stormstrike, Maelstrom at 5 (Lightning Bolt glow); small Flurry (starts off); Maelstrom Weapon pips (5).
- Warlock: Shadow Trance, Decimation, Backlash. Druid: Clearcasting, Eclipse (4 charges); small Nature's Grace. Priest: Surge of Light, Clearcasting; small Spirit Tap (starts off).
- Mage: Hot Streak is Heating Up on Forever (3 stacks speeding Pyroblast): label changed, charges = 3, both names watched.
- `startOff = true` on any entry: off until turned on (`db.off[key] = false` means on). Only the first counter with stacks shows.
- Art: `rage` (from fire) and `steel` (from holy) are recolour stand-ins for physical procs until Myles draws them; `dev/art/process_art.py` RECOLOUR.

**1.5.0** (local, new textures: full restart): Myles's own steel and rage art (dev/art/source/steel.png, rage.png) replace the recolours. **Top arc** (Myles: "for a three bracket proc lets make an upper arc that sits up top of the others... use the least often to proc for the third one"):
- third bracket `side = "top"`: the same texture turned a quarter clockwise via 8-value SetTexCoord (art point (x, y) shows at (1 - y, x)), centred over the holder with its tips level with the side brackets' tops; burns right to left behind `Media/Procs/burnmask_h.tga` (burnmask turned, from make_fx.py). `topArt` on a proc names a piece drawn for the top.
- placement: what's showing stays put (no jumping sides); new procs take home, other side, then top; a fourth is an icon. Test alert fills the top arc too.
- top procs (rarest third): Warrior Victory Rush, Rogue Remorseless, Shaman Clearcasting (Maelstrom at 5 moved to the right), Warlock Backlash. Myles is drawing top art for them.

**1.5.0 pushed** to GitHub (Myles: "push the current build to github"; one-time, as always).

**1.6.0** (local, new textures: full restart): SW:D is now Myles's skull (dev/art/source/swd_skull.png, his drawing based on the icon; `dev/art/make_skull.py` makes `Media/Procs/swd_skull.tga` + `swd_eyes.tga`), placement A from the mockup: above your head, default 160px at 50% (Myles: "A, above my head"; "about 50% opacity so it isnt too obtrusive").
- outer frame takes the hidden-health curve alpha, inner frame our opacity x fade (secret alphas can't be multiplied in Lua, frames multiply them).
- fades in from 160% of the line (`M.DeathFade`, up to 60% of the set opacity), full set opacity in range with the eyes (ADD copy) pulsing; greyed while SW:D is on its own cooldown (not GCD). Pop + sound unchanged.
- Procs page (priest): Skull size 80-300, Skull opacity 20-100%. Test shows "Drag me". Migration `swdLayout` 2 clears the old 52px icon's saved spot.

**1.6.1** (local, /reload): Myles on his mage: "the procs arent working. they are kinda flickering only occasionally". Cause: buffs can't be read in combat, so every UNIT_AURA scan in combat dropped the proc and a glow or lucky read brought it back. Now:
- a hidden read (`C_Secrets.ShouldAurasBeSecret()`) doesn't drop a proc already showing: it's held until UNIT_AURA's `removedAuraInstanceIDs` names its instance (`auraID` kept from the last real read), `GetAuraDataByAuraInstanceID` says it's gone, its known expiry passes, or 20s; held ones are rechecked twice a second from the bracket OnUpdate; PLAYER_REGEN_ENABLED rescans. Hidden details keep the last known exp/stacks of the same instance.
- new source: SPELL_ACTIVATION_OVERLAY_SHOW/HIDE (the game's proc art), matched by the proc's `ids`.
- small reminders held the same way. Pips: stacks can't be read in combat, so counters with `cast`/`resetOn` count your casts (UNIT_SPELLCAST_SUCCEEDED) while hidden; Arcane Blast +1 per cast, cleared by Arcane Missiles/Barrage, lasts the duration last read (default 8s). Real reads correct it.
- still unknown: whether a proc that starts mid-combat is ever readable on Forever (Clearcasting has no glow). If not, only overlay/glow procs can start in combat. Ask Myles which procs still miss.

**1.6.2** (local, /reload): Myles: "pips and clearcasting fine, barrage doesnt pop up until out of combat". So in combat lookups by spell ID work and by name don't, and Forever's Missile Barrage ID isn't 44401/79683. `SeekAura` (shared by procs, pips, reminders) tries learned IDs, then listed IDs, then names; a buff found by name with a readable `spellId` is remembered in `db.learned[key]` (newest first, up to 6, kept between sessions) so later procs are found in combat. /rozza proccheck shows "ID n" per proc. Barrage needs to be seen once out of combat after this, then works in fights. Put the learned IDs into Mage.lua once Myles sends a proccheck.

**1.6.3** (local, /reload): proccheck from Myles: Forever's Missile Barrage is **400589** (now first in Mage.lua `ids`). His buffs then also showed Ice Armor 7302, Arcane Intellect 1461, Mark of the Wild 5234, Might of Stormwind 460939, Rallying Cry of the Dragonslayer 22888. Pips get a countdown (Myles: "a timer on the pips for how much longer till it wears off"): seconds to the right (tenths under 3s) and a thin draining bar under them, ticked from the bracket OnUpdate. In combat the time comes from the cast count: each cast refreshes it to the duration last read (`M.cdur`, default 8s).

**1.6.4** (local, /reload): Myles: Clearcasting "having a similar issue" in combat, though its ID 12536 was already listed (his buffs: Clearcasting (12536)), so GetPlayerAuraBySpellID doesn't see it mid-fight either. Added: `M:FromAdded(info)` matches UNIT_AURA's `addedAuras` (spellId or name, if readable) to procs, used when lookups fail; its auraInstanceID then ends it via `removedAuraInstanceIDs`. And `/rozza proctrace` (Core/Boot.lua): on every player UNIT_AURA prints, when changed, whether buffs are hidden, each added aura's id/name (or ?), and per proc whether lookup by ID / by name found it. Next: get a trace from Myles fighting with Clearcasting procs to see which route the game leaves open.

**1.6.5** (local, /reload): Myles's trace: in combat "buffs hidden; added: hidden" and neither lookup by ID nor by name finds anything: every aura route is closed mid-fight. Out of combat it showed Forever's Arcane Blast ID **400573** (added to the counter). No spell glow line appeared for Barrage. New route: free-spell procs by mana cost (`M.ManaCost` via C_Spell.GetSpellPowerCost, `M:SpellFree`, `M:ScanCosts` every 0.25s from the bracket OnUpdate; a 0 counts only for a spell seen costing mana, `db.costly`). Mage: Clearcasting `free = {Arcane Blast, Fireball, Frostbolt}`; Barrage `free = {Arcane Missiles}`, `freeUnless = "clearcasting"`. A held proc whose spell costs mana again is dropped. proctrace now also prints each watched spell's cost (or why not: hidden/none/no api), spell glows and game proc overlays. If costs are hidden in combat too, the remaining routes are glows/overlays only.

**1.6.6** (local, /reload): Myles's trace in combat: "buffs hidden; ... Arcane Blast costs 190/285/380; Fireball costs 140; Frostbolt costs 65; Arcane Missiles costs 0" with Missile Barrage showing: **mana costs are readable in combat** (Arcane Blast's rises with its stacks). Building on it:
- `freeAll`: Clearcasting (mage, druid) only while every known listed spell is free, so a proc freeing one spell can't pass for it.
- Brain Freeze: Frostfire Bolt free (unless Clearcasting). Priest Surge of Light: Smite or Flash Heal free. Druid Clearcasting: Wrath/Starfire/Healing Touch all free.
- `fast = { spell, ref, step }` (`M.CastTime` from C_Spell.GetSpellInfo castTime, `M:SpellFaster`): Heating Up while Pyroblast casts faster than usual next to Fireball (ratio, so haste cancels out; usual ratio = highest seen, `db.castBase`), a quarter per stack, instant = 3; fills the bracket by those stacks while buffs are hidden. Cast times in combat not yet confirmed: proctrace prints "Pyroblast casts Nms".
- Fingers of Frost has no cost or cast-time tell; it still only shows from a readable buff.

**MageProcs, read for its approach** (all rights reserved: facts and ideas only, no code taken; Myles asked "are you able to see how mageprocs handles it?"). It reads procs in combat from cast times, mana costs, the game's spell alerts, and the game's **Cooldown Manager** (Tracked Buffs rows `BuffIconCooldownViewer` / `BuffBarCooldownViewer`: each icon's `cooldownInfo` (spellID, overrideSpellID, linkedSpellIDs...) is readable; its `auraInstanceID` is secret in combat but whether it holds one isn't; needs CVar `cooldownViewerEnabled`, Options > Gameplay Enhancements). Also: Arcane Blast's debuff raises AB's own cost by base per stack; the debuff lasts 18s from the first stack; `C_Spell.GetSpellCooldown` isActive / isOnGCD are never secret on Forever; the game's spell alerts need CVar `displaySpellActivationOverlays`.

**1.7.0** (local, /reload): Myles: "Yes, build all three".
- Cooldown Manager route (`M:ScanCDM` every 0.25s, source `cdm`; reminders too via `cdmState["m:"..key]`): an icon matched by spell ID (listed/learned) or its spell's name; a hidden row (IsVisible false, not set to show in combat) isn't used; a held proc the Cooldown Manager says is down is dropped. Procs page: "Procs in combat" card, with a Turn on button (sets `cooldownViewerEnabled`, your click, not in combat) when it's off. proccheck: Cooldown Manager on/off and which procs it tracks; warns if the game's spell alerts are off.
- Arcane Blast pips from cost (`costStacks = { "Arcane Blast", "Frostbolt", 1 }`, `CostRatio` / `StacksFromCost` / `CalibrateCost`; usual ratio = lowest seen, set from real reads, reset on PLAYER_LEVEL_UP / SPELLS_CHANGED); `dur = 18, timeFrom = "first"`. Cast counting only when the cost can't be read (e.g. Clearcasting makes it 0).
- SW:D greys from `isActive` and not `isOnGCD` (works in combat); falls back to the duration check.

**1.7.1** (local, /reload): Myles: "should the detection be faster now too?" `M:Quick()` runs ScanCosts + ScanCDM straight away on UNIT_AURA (still fires in combat, details hidden), UNIT_SPELLCAST_SUCCEEDED and SPELL_UPDATE_USABLE, and once more next frame (C_Timer.After 0) in case the Cooldown Manager updates after us. UNIT_POWER_UPDATE (player) rechecks costs. The 0.25s poll stays as a backstop.

**1.7.2** (local, /reload): Myles: "the timer on missile barrage stopped working". Seen by cost / Cooldown Manager / alert in combat there's no expiry, so the timer was blank. `M:Set` now counts down from when it appeared: `db.pdur[key]` (the duration from the last real read, saved) else proc field `dur` (Clearcasting and Missile Barrage 15s, Wowhead via MageProcs notes). An aura read with a hidden instance ID no longer wipes a known time.

1.7.2 pushed to GitHub (b42acfb..b365397) on Myles's say-so.

**1.7.3** (local, /reload): Myles: mailbox friends list "cutting off", and "in testing, typing doesnt narrow it down". Mock typing worked, so in game the box's OnTextChanged hook likely isn't reaching us (the game's name completion). Mail.lua now: `Mail:Typed()` takes only the text before the cursor (the completion's filled-in part is ignored); a watcher frame on SendMailFrame re-runs Suggest every 0.1s while the To box has focus and the text changed (focus loss still left to the delayed hook so clicks land); a footer "N more · type to narrow". Mail.lua is CRLF: edit with LF-normalised text and write back CRLF. Scrolling the list not built (asked, not answered).

**1.7.4** (local, /reload): Myles: "make it scroll too". `Mail:Matches` returns every match; `Mail:Draw` shows MAX_ROWS (10) from `Mail.offset`; mouse wheel on the list (`Mail:Scroll`), clamped; thin gold thumb on a raised2 track; footer "1–10 of 17 · scroll or type"; typing goes back to the top.

1.7.4 pushed to GitHub (b365397..374ace8) on Myles's say-so.

**1.7.5** (local, /reload): Myles: a user with several paladins turned on the Righteous Fury reminder and it came on for all of them. Buffs' on/off (`off`) and spell picks (`pick`) now live per character in `R.char.buffs` (ROZZAuiCharDB) via `M:Mine()`; the first load on each character copies the old account-wide values, so nothing changes until changed there. Page heading "Your buffs (this character)". Proc alert on/off (`Procs db.off`) is still account-wide.

**1.7.6** (local, /reload): Myles: "Yes, per character". Procs' on/off (procs, pips, small reminders) now in `R.char.procs.off` via `M:Off()`, copied from the old account-wide `db.off` on each character's first load. Heading "<Class> procs (this character)". Tests use `CB:Off()`.

1.7.6 pushed to GitHub (374ace8..e6e4c9b) on Myles's say-so.

**1.8.0** (local, FULL RESTART: new toc line and textures): warlock health and mana arcs. Myles asked for "graphical overlay bars similar to our brackets but for health and mana ... top and bottom of the screen", approved a canvas mockup (ROZZAui proc alerts mockup, artboards Vitals / VitalsStates / Arc), drew the arc (`dev/art/source/HnMbars.png`, 2048x512, uploaded via GitHub, commit 3d66061) and said "Build it".
- `dev/art/make_vitals.py` -> `Media/Vitals/`: health, mana (flipped), *_glow, track, track_mana, mask, mask_mana, sheen, bubble, spark; prints the spine parabola (A=-2.12723 B=2.12338 C=0.21396, 0-1 across/down, top arc).
- `Modules/Procs/Vitals.lua`: health is hidden in combat and mana always (0.10.30), so each arc is the game's StatusBar (`SetFillStyle("CENTER")`, drains from both ends) fed hidden values. Flowing light and bubbles live in a frame pinned to the bar's fill texture with `SetClipsChildren`, masked by the arc's shape; sparks pinned to the fill's edges. Warnings: low health (default 30%) pulses the health arc; Life Tap (mana < 35% and health > 70%, if known) pulses the mana arc with a label. Readable numbers first, else `UnitHealthPercent` / `UnitPowerPercent` step curves (two nested frames multiply for Life Tap). Fades out of combat once both are full, out when dead.
- On/off per character (`M:Off().vitals`, default on for warlocks); width, heights, low-health %, Life Tap toggle and Test on the Procs page (warlock section).
- Unverified in game: StatusBar CENTER fill cropping the art, clipping to the fill texture, masks, and the curve API.

**1.8.1** (local, FULL RESTART: new textures): Myles's screenshots of 1.8.0: the arcs worked, cropping (not squashing) the art and animating, but (1) the game ignored `SetFillStyle("CENTER")`, so they drained one way; (2) the end was a hard cut; (3) the mana arc sat behind his action bars. Now each arc is two half bars (`*_l` reverse fill, `*_r` normal), so both ends drain toward the middle; a mask stretched over each half's fill texture (`edge_l/_r`) fades the last 12% so the end is soft, a softer shimmering glow sits on that end, and `SetValue(v, Enum.StatusBarInterpolation.ExponentialEaseOut)` eases the level (pcall, falls back to plain). Mana defaults to 300px up; Test makes both arcs draggable for 15s (`db.vitalsPos`), Reset puts them back. Height sliders gone.

**1.8.2** (/reload): Myles: "you've missed the alignment". In game, reverse fill drains from the right place but maps the texture from its left, so the left half's drawing slid toward the middle (its tapered end showed at the cut, the bubbles floated off it). Now the StatusBars draw nothing (WHITE8X8 at alpha 0) and only measure: a frame pinned to the fill texture clips (`SetClipsChildren`), and the drawing is a plain texture the size of the whole half inside it, so it is trimmed, never moved. The edge mask is stretched over that clip frame.

Myles then found the arcs obtrusive and drew a globe instead: see 1.9.0.

**1.8.3** (/reload): Myles: after targeting someone "the buff icon flashes on and off for ages like its trying to find them" (same complaint as 1.0.1; cause still not proven in game). Every way the target offer could drop for one check and return is closed in Buffs.lua: `M.offer` is held up to 5 s (`M.HOLD`) when auras or the GUID go secret; mana has 5% slack once offered; a buff seen on the target is remembered (`M.has`, until it runs low or the target changes) so an empty read does not bring it back; a cast that lands counts as having it for 5 minutes; a buff whose time is hidden counts as there. The target is offered at once (no 2 s wait); losing range still takes 3 s. `/rozza buffcheck` ends with the icon's last 12 comings and goings and why: ask for that if it still flashes.

**1.9.0** (local, FULL RESTART: new textures): health and mana globes replace the arcs (Myles: "small on either side of the top rozza bar", mockup approved with "Build the globes"; canvas boards Orbs / OrbStates / Orb).
- `dev/art/source/globe.png` (Myles's drawing) -> `dev/art/make_globes.py <root> [preview.png]` -> `Media/Vitals/` (128px on purpose: no mipmaps, about 56px on screen). Arc textures and `make_vitals.py` removed (in git before this).
- `Modules/Procs/Vitals.lua` rewritten: globes pinned to `R.Strip.frame` (health left, mana right), same UI scale, re-placed when the strip gets built. One invisible vertical StatusBar per globe measures; a clip frame pinned to its fill trims the fixed drawing (slowly rotated with `SetRotation`), bubbles inside; a tiling wave texture (`SetTexCoord` scroll, "REPEAT") is pinned to the top of the fill and masked to the ball; glass and rim on top. Always shown while on (no fade out of combat). Warnings as before (low health, Life Tap), as a pulsing halo.
- Settings: on/off per character, low health %, Life Tap, Size (`vitalsSize`, 36-120), Test. Old `vitalsWidth` / `vitalsPos` unused.
- Unverified in game: the wave (tiling + mask) and the turning swirl.

**1.9.1** (/reload): Myles got the game's "large number of errors" popup. `Logs/General.log` in the _forever_ folder records every Lua error (`[E][Lua] Lua Error:`): look there first. Cause: Death.lua's OnUpdate compared `eyes:GetAlpha()`; after `SetAlpha(secret)` on the skull, GetAlpha on its children is secret too. Now a plain `lit` flag. Rule: never read alpha/size back from a frame (or its children) that was given a hidden value.

**1.9.2** (/reload): Battle Shout reminder (still off by default). It lasts 2 minutes, so the 3 minute "Refresh when under" kept it due forever: buff defs can now have `refresh` (seconds; 20 for the shout) and `needPower` (hidden while `C_Spell.IsSpellUsable` says not enough power; a hidden answer still shows it). `M:Ticking()` makes the 1 second look run for these. Unverified in game.

**1.9.3** (/reload): target icon still flashed (Nuj, about 4 times) with only one shows/hides pair in `M.log`, so it was not `M:Next()`. Suspected, not proven: the hidden-mana fade (`ManaFade`), redone every second and on every power update. Now one look per target (`btn.fadeFor`). The log also notes the mana fade and the combat visibility driver (OnHide/OnShow). If it still flashes, read `/rozza buffcheck` again: "out of sight" lines mean combat. Myles: "i think its fixed".

**1.10.0** (FULL RESTART: new file in the toc): craft panel shows the recipe's skill-up numbers (orange / yellow / green / grey). `Modules/Economy/SkillUps.lua` is generated by `dev/data/make_skillups.py <build>` from the game's SkillLineAbility table (wago.tools); rerun after a patch that changes recipes. Yellow = TrivialSkillLineRankLow, grey = High, green = halfway, rounded down (12 of 12 colours matched Myles's Engineering window at 193; rounding of odd halves not checked). The table has no "learn at" level, so orange shows as "under <yellow>".

**1.10.1** (/reload): skill-up numbers for every profession: added the few recipes under Herbalism, Fishing, Skinning, Survival and Comprehension. Checked each skill line against the game data; only rank spells, specialisations and Enchanting 22434 (bad numbers, 320/310) are left out.

**1.10.2** (/reload): without Auctioneer or Goldwright the craft panel is a small box with only the recipe name and skill-up numbers (`CP:LevelsOnly`), as Myles asked; before, it showed "No AH addon" and vendor profit built on unknown mat prices. No numbers for the recipe either: no box.

**1.11.0** (FULL RESTART: new file in the toc): water breathing warning (`Modules/Buffs/Breath.lua`, settings on the Buffs page). Big text at 30 seconds left and when gone, for Unending Breath, Water Breathing and Greater Water Breathing (names from the game data, aura type 82), only while swimming. End time is remembered because buffs are hidden in combat; MIRROR_TIMER_START "BREATH" counts as proof it is gone, and tells you on the next dive if it ran out on land. Unverified in game.

Still open, check in game:
11. **Buffs mouse wheel**: confirmed working 2026-12-12.
12-15, 18: fixed in 0.11.6 (above). 16: fixed in 0.10.22.
17. Event handler errors only show with `/rozza debug` on: have Myles turn it on while testing Buffs and the finder.
28. **Closed 2026-12-12: Myles confirmed "Waiting on" is correct (cut taken off). No change.** **AH "Waiting on" is 5% below the AH window's Incoming Amounts** (1g 85s 92c vs 1g 95s 71c = exactly 95%). `Ledger.lua:111` takes the 5% cut off "Incoming Amount", assuming it's gross. **Waiting on Myles:** when the Greater Mystic Essence sale mail arrives, does the invoice say 22s 92c (cut already taken: remove the extra cut in `ReadOwned` and fix the "after the 5% cut" note) or about 21s 77c (ROZZAui is right: just make the wording clearer)?

**1.12.0** (FULL RESTART: new file in the toc): first part of the audit Myles approved (items 1, 2, 3, 5, 6, 7, 8, 9, 10; minimap pins are NOT wanted).
- **Bag glow**: every item glowed after login because the game's own item button shows `BattlepayItemTexture` until Blizzard's bag code hides it. Hidden for good; "new" is now our own count (`D.NoteNew` in `Bags/Data.lua`), cleared by pointing at the item or closing the bags. Setting: "Glow on new items".
- **Error log**: `R:Error/Try/Guard/After/Every` (Core/Init.lua), last 20 saved, one chat notice a session, `/rozza errors [clear]` (Core/Errors.lua). Use `R:After`/`R:Every`, not `C_Timer`, in new code.
- **Less work**: sniper judges each browse result once per pass (8,000 for 8,000 items; was 68,000). Prices are kept until the source, scan data or a setting changes (`Kept`/`P.Forget` in Prices.lua; `P.gen` tells lists built from them). Tooltips use a shopping list made 2 ms a frame in the background (`Shop.For`); the Shopping page still builds in one go. Info strip slots can say `every = n` and be woken with `R.Strip:Dirty(id)`; only changed cells are redrawn. Farming uses the Bags scan (`BAGS_SCANNED`) and only while a session runs. `R:OnUnit(unit, event, fn)` for unit events: use it instead of `R:On("UNIT_...")`. Threat reads on its timer only.
- **Procs rest**: out of combat with nothing up they look every 2 s instead of 4 times a second (events still act at once; full speed from the first second of a fight). `M.Known` is cached until SPELLS_CHANGED. Several events in one frame: one look now, one next frame. Test setup, 10 idle seconds on a mage: 39 spell calls (was 532).

**1.13.0** (FULL RESTART: `Core/Move.lua` is new in the toc): audit items 1 and 10.
- **Move everything**: `/rozza move` or the button in Settings puts a labelled box over every piece, shown or not (dock, strip, buff reminder, water breathing, proc icons, brackets, pips, skull, finder, flight, farming, threat, DPS). Drag to move, right-click for its default, Done/Esc/combat ends it. `/rozza reset` now resets every piece and window at once, no reload.
- **Shared code**: every draggable frame is declared with `R:Movable(id, {...})` and hooked up with `R.Move.Attach(id, frame [, handle])` (see the top of Move.lua). Don't write drag scripts by hand. Spots are saved as `{ point, point, x, y }` from the nearest edge or corner; the old `{ point =, relPoint =, x =, y = }` form is still read. Settings pages use `W.Page` + `W.Cards` (Widgets.lua). "X is still enabled" messages: `R:Overlaps({ names }, advice)`; `R.AddOnOn(name)`.

**1.14.0** (FULL RESTART: `Modules/Procs/Own.lua` is new in the toc): audit item 3, **your own procs**. Last section of the Procs page: add a buff by name or spell ID, or from "Recent short buffs" (yours, a minute or less, last 12; read from UNIT_AURA when readable, and all your buffs when a fight ends). Pick art (or icon only) and side; each change shows for 5 seconds. Per character, in `R.char.procs.mine` / `.recent`; each is an ordinary proc table added to the class's list, so it follows the same rules in combat (seen by spell ID, or by the Cooldown Manager if that tracks it). `W.Edit` is the shared text box, `scroll:ScrollTo(y)` is new.

**1.15.0** (full restart if coming from before 1.14.0): audit item 5, **sniper max that follows disenchant value**. Type a share like `80%` in the snipe list's price box, or click the max on a Disenchant row to step through 50 to 100% (and your fixed price, if it has one). Max = share of the disenchant value after the AH cut (`S.ListMax`, share in `snipeDEPct`), worked out again when prices change; `Limit()` uses the lower of the find's max and today's, so a find is never bought above what the mats now support. No mat price: max 0, never found ("no price" on the row). Changing the reason keeps the last worked-out max as a fixed price. Still never buys without a click. Also: an item whose details weren't loaded yet is no longer remembered for 2 minutes as "can't be disenchanted". Docs refreshed; minimap pins removed everywhere.

**1.16.0** (FULL RESTART: `Core/Art.lua`, fonts and textures are new): **the new look**, mockup A as approved by Myles 2026-12-22: dark leather, aged bronze, crimson enamel, blue gems.
- Every frame gets its look from `W.Skin(f, role)`: "bg" (panel), "plate" (slim bar), "raised" (card), anything else is a flat fill. Big windows: `W.Window(f, { title, close, crest, alpha })`. Icons: `W.IconFrame`. Change opacity with `W.Alpha` and a card's edge with `W.Tint`, not SetBackdropColor. Keep words about 40 units clear of a window's corners and 9 inside a panel's edge.
- Hub is 912 x 676 (`R.Hub.PAGE_W` = page width). Settings cards grow to two lines when their text is long. Dock is a strap of round sockets; tucked, half the crest shows. The warlock globes sit on the ends of the info strip.
- Bags: small sections share a row while they fit. Threat names are plain text now (class colours couldn't be read on the bars). Profit and loss figures are green and red all through.
- Differs from the mockup: the bags keep the character picker beside the tabs; the info strip keeps its own slots.

**1.16.1** (/reload if already on 1.16.0): from Myles's first screenshot of the new look.
- Craft panel: the skill-up colour the recipe is for you now is lit (`CP:SetUps`; the game's own `relativeDifficulty`, 0 orange to 3 grey, learned recipes only), redrawn on SKILL_LINES_CHANGED.
- **Our fonts had never shown in game**, Inter included: a font object's `SetFont` returns nothing (only a FontString's returns true/false), so `T.Font` always went on to the game's font. It now asks `GetFont()`. The mock's SetFont gives no answer either now.
- Bag glow asked about ("only the single latest item glows"): tested with several new items, all glow. Closing the bags, also when a vendor or mailbox closes them, marks everything seen, so usually only the last thing is left.

**1.16.2** (/reload): Myles: right-click to turn the camera failed about 40% of the time, wand setting off too.
- Cause (since 1.13.0): `Move.Attach` turned the mouse on after the alert frames had turned it off, so the invisible proc row (220 x 64, just above the middle of the screen, always shown) swallowed every click there. Alerts are now `quiet = true` in `R:Movable` (procs, pips, skull, breath): no mouse, except while their test runs.
- Bag glow lasts until you point at the item (Myles's choice): not cleared by closing the bags, kept in the character's record (`rec.fresh`). Turning the setting off and on clears them all.

**2.4.2** (/reload): the friend's heals and buffs with no target went to the NPC in front (red range dots, NPC nameplate with an icon). Known Forever fault with the game's Interact Key (`SoftTargetInteract` 3; forum topics 2402545 and 2405408), which the sparkle turns on. Sparkle.lua now lets go of its settings as soon as the pick isn't an object or a corpse (`StepAside`; looks again 5 seconds later, only once you've moved), in every fight (PLAYER_REGEN_DISABLED, before settings lock) and while resting. `/rozza sparklecheck` says when it's paused and when the player's own Interact Key is on. Fishing still holds the setting while a pole is equipped. Not yet confirmed in game, nor that the friend had the sparkle on.

**2.4.1** (/reload): the Rallying Cry slot says "Ony" (Myles); its tooltip keeps the full name. Pushed to GitHub on Myles's yes, 2026-12-29.

**2.4.0** (/reload): Myles: Rallying Cry of the Dragonslayer shows 2h for ages. New info strip slot `rallyingcry` (InfoStrip.lua) with the real time left from the buff's `expirationTime`, only there while you have it. Spell ids 22888, 355363, 1304452 (all 2 hours), then by name. In a fight, where buffs can be hidden, it counts on from the last end time seen. Not yet seen in game.

**2.3.2** (/reload): Swatter showed `UnitPlayerControlled ... Secret values are only allowed during untainted execution`: Shift (Economy.lua, full-stack column) redrew every tooltip, and on a unit whose identity is hidden the game's own colour code fails when an addon starts it. pcall doesn't help, because the redraw runs through `securecallfunction`, which reports errors itself. Now only item tooltips are redrawn. Never call `GameTooltip:RefreshData()` on a unit.

**2.3.1** (/reload): 2.3.0's cure warning never started: `HookScript(): Cannot assign script handler for 'onshow' (cannot replace a forbidden script handler)`.
- The source of the template is `Interface/AddOns/Blizzard_AuraContainer/` in Gethe/wow-ui-source, branch forever (`Blizzard_CustomAuraContainer.lua`, `Blizzard_CustomAuraButton.lua`, `Blizzard_AuraContainerUtil.lua`). Read that before changing `Cleanse.lua`.
- No scripts on the container or its buttons: the pulse and its OnShow are on a frame of ours around it. The buttons are closed to addons after `initializeFrame` while auras are secret (`DenyTaintedAccessWhenAurasAreSecret`): they are pinned once to a spot frame of ours, and we move that. Errors inside `initializeFrame` don't come back to the caller, so we carry them out.
- `excludeSpellIDs` is ignored for debuffs on friendly units unless the spell is never secret, so Mutating Injection most likely gets a sign after all. No way round it.
- The test stand-in now refuses the same things. Not confirmed in game.

**2.3.0** (/reload): **Cure warning** (`Modules/Buffs/Cleanse.lua`) in place of 2.2.0's cleanse grid, which only ever was on Myles's PC (in git at 986b460). Myles: "the least intrusive way... flash a party member's stock UI frame with a warning sign". They cure with Clique's hover keys, so ours only warns: no frames of its own, no clicks, no casting.
- A pulsing sign (`Media/Procs/warning.tga`, from `dev/art/make_warning.py`) on the portrait of PlayerFrame and `PartyFrame.MemberFrame1-4`, in the corner of raid-style frames (`CompactPartyFrameMember`, `CompactRaidGroupNMember`, `CompactRaidFrame`). Tinted by kind. Two cures (druid, priest, shaman): two signs. On by default, per character (`M:Mine().cureWarn`).
- In combat who has which debuff is hidden, so the game shows the sign: an `AuraContainer` (`CustomAuraContainerTemplate`) with `AddAuraSlot(key, "HARMFUL", { candidateFilters = { includeDispelTypes, excludeSpellIDs }, initializeFrame })` as a child of the unit frame, set up out of combat. Only its enums are in Forever's API docs; the calls were learned from BuffTap (MPL-2.0, read for facts, nothing copied). If one fails, the whole thing stops and `/rozza cleansecheck` says why. Nothing is set on the game's own frames.
- Not confirmed in game.
**2.1.2** (/reload): Settings cards grow to fit their text, row by row (`lay` in `Core/Settings.lua`, measured again each time the page shows); before, long ones were cut off in game, where text runs wider than in our drawings. Link is called ROZZAlink™ wherever the player sees it (module id, files and message prefix are still link / ROZZAui).
**Myles's rule: the link must keep working when he and his friend are on different versions.** The rules are at the top of `Link.lua`; the test "link: other versions" holds the released messages and only ever gets new ones added.

**2.1.1** (/reload): Myles found the top bar too crowded: Link now has its own small bar under the info strip (`M:BuildBar` / `M:Draw`), only while linked. It's a child of the strip, so it moves, scales and hides with it (above it when the strip is at the bottom of the screen). The friend's XP is red while they fight: they send it (last field of `S`), and `UnitAffectingCombat` on their unit counts too. `Strip.lua` is back as it was in 2.0.0. Confirmed in game (Myles, 2026-12-26).

**2.1.0** (/reload): **Link** (`Modules/Link/Link.lua`), Myles's request: his and his friend's ROZZAui talk while grouped, with no button. Hidden addon messages (prefix `ROZZAui`) on the group channel; the message kinds are listed at the top of the file.
- Joining a group or loading in while in one says hello; any ROZZAui in the group answers. Not limited to the one friend. Info strip slot: "Bob 43%" (level at the cap), plus "flying X to Y  ETA: 1:05" ("unknown" when neither has timed the route). Hidden with the strip in combat if "Hide bars in combat" is on.
- Each side asks for what the other learned since last time (`db.got[id]`; `db.id` marks one install, the same on all characters), and anything new found while linked goes over at once. One message per 1.1 s, so the first share of a lot of nodes takes a minute or two. Shared ones carry `shared = name`: they are not passed on, never replace your own, and a node's becomes yours when you gather it. Forgetting a zone's nodes doesn't bring the friend's back later (only what's new is asked for).
- From Forever's API docs: `C_ChatInfo.SendAddonMessage` works on groups and returns a result (3 and 8 too fast, 11 blocked); `InChatMessagingLockdown()` says when messages are blocked, and then they wait. `UnitXP` isn't marked secret. Confirmed in game between the two of them (2026-12-26).
- Other link ideas offered, not asked for yet: shared crafting book, wanted list, "meet me here" pin, shared sniper, combined farming.

**2.0.0** (/reload): the version Myles calls v2. No change in the addon since 1.21.0; the test, draw and install scripts are in `dev/` now, and sections 1, 2 and 8 of this file are new.

**1.21.0** (/reload): **Graphics** (`Modules/Graphics/Graphics.lua`, `defaultOff`, new emblem `ic_graphics` from make_skin.py; the "planned" card is gone from Settings). Eleven game settings held through `R.Game` (grass, view, sun shafts, weather, ripples); starts from Myles's own values in Forever Graphics Enhancer with terrain at 700. Left out: HDR, camera, sharpening, anti-aliasing (the game's menu has it), shadow texture size (that addon says it needs a graphics restart). Rests while `ForeverGraphicsEnhanced` is on and in instances (option). FPS slot in the info strip while the module is on (hidden in combat with the strip if "Hide bars in combat" is on). `/rozza gfxcheck` lists each setting: now, wanted, the player's own. That addon is read for facts only (no licence file): nothing copied.
`R.Game` now remembers what each held setting read as once set (`put`): if the player changes it while it's held, theirs is what goes back (`G:Moved`). Applies to fishing and sparkle too.
Facts: the game's Resample Sharpness 0 is the strongest; Target FPS lowers graphics by itself when under it. Myles: 3440x1440, about 53 fps standing, 48 turning, with terrain 700.

**1.20.7** (/reload): priest proc Holy Purpose (1284536: next Holy Nova free), found in the game's Spell table. Holy Nova's own tooltip: 5% each time Holy Fire deals damage, no talent needed; the talent Searing Light (14909) has the same proc in its text. Never seen in game by Myles.

**1.20.6** (/reload): Myles: the buff for your target now comes before food, flasks, oils and poisons (still after your own and your group's).

**1.20.5** (/reload): right-click on scrolls confirmed in game (Myles, 2026-12-25), so 1.20.3's log is out again. Not known whether the direct cast or the macro did it, so both stay (`/rozza scrollcheck` right after a click tells). Myles leaves Swatter on for all characters: Lua errors are in WTF\Account\...\SavedVariables\!Swatter.lua after a /reload.

**1.20.4** (/reload): found from the 1.20.3 log: the scroll button was shown, mouse on, HIGH level 60 over the item's HIGH level 10, yet the mouse stayed on the item. The bag window is `SetToplevel`, and the game raises such a window as a whole over other frames on the same strata, whatever their level. The button now sits on DIALOG. General rule: anything laid over our windows needs a higher strata (or to be the window's child), not a higher level. The cast itself is still not seen working; the log stays until it is.

**1.20.3** (/reload): 1.20.2's right-click still didn't work: scrollcheck said ready, last right-click "none caught", no Lua error saved. The button now switches its mouse on explicitly, and every step is logged in `R.char.scrollLog` (last 40, saved on /reload; shown by `/rozza scrollcheck`). Take the log out again once it works.

**1.20.2** (/reload): Myles: Alt works, right-click on scrolls does nothing (no Lua error saved). Cause not proven; suspected: 1.20.0 needed `SetPassThroughButtons`/`SetPropagateMouseMotion`, which can be refused on some frames, and then gave up silently. The button now needs neither: it hands left clicks, drags and enter/leave on to the item's own scripts, is placed from the bag button's OnEnter (`Bags/Window.lua`), and no longer cares whether the spell looks known. ROZZAui bags only. A right-click with no cast and no game error within 1.5 s says so in chat and switches to a `/cast` + `/use bag slot` macro. `/rozza scrollcheck` shows what became of the last right-click. Also: Myles says `/reload` picks up new files now, so never ask for a full restart.

**1.20.1** (/reload after 1.20.0): Myles: sparkle options were account-wide. All five (herbs, ore, size, brightness, height) are now per character in `R.char.sparkle`, read through `M:Spark()`; a character starts from the old account values in `M.db`, which nothing writes any more. Learned nodes (`M.db.learned`) stay shared.

**1.20.0** (full restart: new file): "Combat cues" is now **Class tools** (module id still `combat`, settings kept). New `Combat/Scrolls.lua`, Myles's request after seeing the addon "Right click mage scrolls" (only its description was read). Mage: pointing at an untranslated scroll in a bag (post-hook on `GameTooltip:SetBagItem`, so Blizzard's bags work too) lays an invisible secure button over it that takes the right button only: casts Comprehend Scroll (1296017) with `target-bag`/`target-slot`. Not in combat, nor while a vendor, mail, trade, bank or auction window is open. Alt held fades the rest of the ROZZAui bag (`Win:Spotlight`). Scrolls: the 17 items needing skill 3012, or icon 237446 + item class 0/4. Not tried in game: `/rozza scrollcheck`. Idea open: move the warlock globes here from Procs.

**1.19.2** (/reload after 1.19.1): Myles: buffs weren't downranking for low-level targets. They were cast by name, which is always the highest rank. `Buffs.lua` `M.RANKS` lists every rank's ID and level (from the game's data, `dev/data/show_buff_ranks.py`); `M:RankFor` picks the highest known rank learned at most 10 levels above the target, cast by ID; your highest is still cast by name. "Target is too low level" after our click (`M:TooLow`, `M.low`) drops one more rank with no wait. Group versions only when everyone who needs it can take them. The icon says "(rank 2)"; `/rozza buffcheck` shows the target's level and rank. The 10-level rule is Classic's, not confirmed on Forever, nor is any of this in game yet.

**1.19.1** (full restart: new emblem): Myles wanted other sounds down and the splash up while fishing. The splash is an ordinary sound effect with no volume of its own, so from the first cast music, ambience, dialog, emotes, pets and footsteps go off and `Sound_SFXVolume` goes to the slider (100%); the main volume isn't touched. Ends 10 seconds after the last line came in, at PLAYER_REGEN_DISABLED, or with the pole away. Held through `R.Game`. Fishing now has a page (toggle, slider) and an emblem. Not yet confirmed in game.

**1.19.0** (full restart: new files): Fishing, Myles's request, just this: pole equipped, space casts, space reels in. `Fishing/Fishing.lua` binds SPACE with `SetOverrideBindingSpell` and, between UNIT_SPELLCAST_CHANNEL_START and _STOP, to `INTERACTTARGET` (soft interact settings held on while the pole is out, plus auto loot). Released while moving, mounted, swimming, dead or fighting (cleared on PLAYER_REGEN_DISABLED, before keys lock). The borrowed game settings moved from `Sparkle.lua` to `Core/Game.lua` (`R.Game:Hold/Release`, `R.db.gameWas`) since both modules use the same ones. ForeverFishing is all rights reserved: read for facts, nothing copied. The auto lure and catch log ideas are dropped unless Myles asks. Not yet confirmed in game.

**1.18.1** (/reload after 1.18.0): Forever has the floating marker off and its setting removed (`Blizzard_SettingsDefinitions_Frame/Camelot/InterfaceOverrides.lua` makes it a no-op), so 1.18.0 could never show. Myles wanted it in the top bar anyway. `Travel.lua` is now an info strip slot: pin from `C_Map.GetUserWaypoint`, quest from `C_QuestLog.GetNextWaypoint` / `GetQuestsOnMap` / `GetDistanceSqToQuest`, you from `C_Map.GetPlayerMapPosition`, all turned to yards with `GetWorldPosFromMapPos`. `Strip.lua`: a slot text of `false` hides the slot, `hold = true` stops it shrinking while shown. `/rozza travelcheck` says what the game reports. Not yet confirmed in game.

**1.18.0** (full restart: new file): Myles asked for an ETA on the game's map pin / selected quest marker. `Travel/Travel.lua` hangs a text under `SuperTrackedFrame.DistanceText` (the game's own frame; nothing on it is changed) and divides `C_Navigation.GetDistance()` by how fast it dropped over the last 4 seconds. Blank when standing still, not getting closer, over an hour, or while the marker is at the screen edge (the game hides its distance then too). No page, just its Settings card. Not yet confirmed in game.

**1.17.2** (/reload): Arcane Intellect blocks Elixir of Wisdom ("A more powerful spell is already active") and the reminder kept offering it. After that refusal `Consumables.lua` hides the item until one of the long buffs you had then ends (`R.char.refused`, kept over reloads); picking it again clears it. Not yet confirmed in game.

**1.17.1** (/reload after 1.17.0): `/rozza sparklecheck` at a Copper Vein (Myles) said: picked, id and kind right, but no nameplate. Objects only get one with `SoftTargetIconGameObject` on, and `nameplateGameObjectMaxDistance` caps how far; both are now set and put back like the rest. Confirmed in game on ore (Myles, 2026-12-22; they use size 170, brightness 50%, height 0).

**1.17.0** (full restart: new file and texture): herb and ore sparkle, Myles's request (GatherGlow does something like it; all rights reserved, its code was read for facts, nothing copied). `Nodes/Sparkle.lua`: turns on the game's soft interact target (range 40 asked for, the game may cap it near 15), hangs the art on the `softinteract` nameplate, animated by the game's animation groups. The player's CVars are kept in `db.gameWas` and put back when off and on `PLAYER_LOGOUT`. Stands down while GatherGlow is loaded. Off by default. Not yet seen in game: whether herbs always get a nameplate, the range, the default height.

**1.16.4** (/reload): the game's `ItemLocation:IsValid()` raises an error for an item in no bag or slot of yours; the price tooltip (`Economy\Tooltip.lua`, `StackAt`) now guards the whole lookup. Before, that tooltip lost its price block. Found by Myles with `/rozza errors`; fix not yet confirmed in game.

**1.16.3** (/reload): Myles: the scroll bar couldn't be dragged, and wheeling down a page changed any slider that passed under the mouse.
- `W.ScrollBar(host, over, onDrag)` replaces `W.Thumb`: drag the grip or click the groove. Used by `W.Scroll`, `W.List`, the sniper panel and the mail name list.
- Sliders no longer take the mouse wheel (drag them, or click along them).
- 1.16.2's right-click fix, `/rozza errors` and the proc Test are confirmed in game. So are 1.16.3's scrolling, the Shadow Word: Death skull and the bag glow (Darklotus, priest).
- Not testable on Darklotus: Surge of Light and Clearcasting (doesn't have them). Procs in and out of combat (items 2 to 4) need another character.
