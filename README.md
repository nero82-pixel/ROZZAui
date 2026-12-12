# ROZZAui

One addon, many modules, for World of Warcraft: Forever (interface 16001).

## Install

1. Download **ROZZAui.zip** from the [latest release](../../releases/latest). Do not use the green "Code > Download ZIP" button: it names the folder `ROZZAui-main`, and WoW will not load it.
2. Extract it into `World of Warcraft/_forever_/Interface/AddOns/` so you end up with `AddOns/ROZZAui/ROZZAui.toc`.
3. Restart the game. `/rozza` opens the main window.

If you do use the source ZIP, rename the folder from `ROZZAui-main` to `ROZZAui`.

## Modules

| Module | What it does | Replaces |
|---|---|---|
| Economy | Vendor sell/buy and AH prices on tooltips (Auctioneer or Goldwright, your choice), craft profit panel beside the professions window, Craft profit and Deals tabs, buy flags, disenchant estimates with Goldwright | VendorValue, Craft Flip Forever, BlazeDisenchant |
| Sniper (in Economy) | Watches the AH while it's open for items under vendor price, worth disenchanting, or on your snipe list; one-click buying. Each snipe-list item has a reason (Disenchant, Vendor, Resell), and finds show what it's worth now and how its main mat price has moved | |
| Bags | One bag sorted by type, matching bank window, bag slots, alts' bags/bank/mail, Stack and Fill bank buttons, item counts on tooltips | BagSmith, BankStack |
| Farming | Farm sessions valued as vendor, AH, or crafted by one of your characters; history | Playfulls (farm sessions) |
| Map nodes | Herb and ore spots you gather, pinned on the world map | Playfulls Nodes |
| Threat | Small threat meter in combat, tiny DPS meter | ForeverThreat |
| Social | Thanks people who buff you (limits you set: per person, every N seconds, or "thank everyone" spaced out), emote wheel on the ` key | TFTB, EmoteForever |
| Buffs | Missing-buff reminder for you, your group and your target, plus food, flasks, oils and poisons: click, key or mouse wheel to cast (out of combat only) | BuffTap |
| Procs | Proc alerts as glowing flank brackets either side of you (burning down as the proc runs out, splitting for charges), or big icons, from your buffs and spell glows, set up per class (mage: Clearcasting, Hot Streak, Fingers of Frost, Brain Freeze, Missile Barrage; priest: Shadow Word: Death kill icon with adjustable leeway) | MageProcs |
| Combat cues | Right-click an enemy to shoot your wand, wand sound volume | MeffortSuite (wand) |
| Target finder | Type names, press Find (from a macro on your bar) to target and mark the nearest match | |
| Flight timer | Times each flight path and counts down the next time you take it | |
| Info strip | Gold (all characters), session gain, bags, durability, AH scan age | minimap buttons |

### Coming in 2.0

- Fishing: double-click to cast, auto lure, catch log
- Graphics: extra graphics settings and presets in one panel
- More classes in Procs (e.g. the Holy Fire proc that makes your next Holy Nova free)
- Minimap pins for herb and ore spots
- Sniper max price that follows an item's disenchant value

AH prices come from Auctioneer or Goldwright (both optional; pick one in Economy > Options). Disenchant estimates are adapted from [BlazeDisenchant](https://github.com/Blazeflack/BlazeDisenchant) (MIT, see `Modules/Economy/Disenchant-LICENSE.txt`). Each module can be turned off in Settings.

## Layout

- `Core/` window, dock, info strip, settings, theme and widgets shared by every module
- `Modules/<Name>/` one folder per module; each registers itself with `R:NewModule`
- `Media/` icons and fonts (Inter and Marcellus, SIL Open Font License, see the license files)
