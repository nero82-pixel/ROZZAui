# ROZZAui

One addon, many modules, for World of Warcraft: Forever (interface 16001).

## Install

1. Download **ROZZAui.zip** from the [latest release](../../releases/latest). Do not use the green "Code > Download ZIP" button: it names the folder `ROZZAui-main`, and WoW will not load it.
2. Extract it into `World of Warcraft/_forever_/Interface/AddOns/` so you end up with `AddOns/ROZZAui/ROZZAui.toc`.
3. Start the game (or `/reload` if it's running). `/rozza` opens the main window.

If you do use the source ZIP, rename the folder from `ROZZAui-main` to `ROZZAui`.

## Modules

| Module | What it does | Replaces |
|---|---|---|
| Economy | Vendor sell/buy and AH prices on tooltips (Auctioneer or Goldwright, your choice), craft profit panel beside the professions window with the skill levels where a recipe turns yellow, green and grey, Craft profit and Deals tabs, buy flags, disenchant estimates with Goldwright | VendorValue, Craft Flip Forever, BlazeDisenchant |
| Sniper (in Economy) | Watches the AH while it's open for items under vendor price, worth disenchanting, or on your snipe list; one-click buying. Each snipe-list item has a reason (Disenchant, Vendor, Resell), and finds show what it's worth now and how its main mat price has moved. A Disenchant item's max can be a share of what it disenchants for, so it moves with the mat prices | |
| Bags | One bag sorted by type, matching bank window, bag slots, alts' bags/bank/mail, Stack and Fill bank buttons, item counts on tooltips | BagSmith, BankStack |
| Farming | Farm sessions valued as vendor, AH, or crafted by one of your characters; history | Playfulls (farm sessions) |
| Map nodes | Herb and ore spots you gather, pinned on the world map; a golden sparkle on the herb or ore you're near (off until you turn it on) | Playfulls Nodes |
| Threat | Small threat meter in combat, tiny DPS meter | ForeverThreat |
| Social | Thanks people who buff you (limits you set: per person, every N seconds, or "thank everyone" spaced out), emote wheel on the ` key | TFTB, EmoteForever |
| Buffs | Missing-buff reminder for you, your group and your target (lower levels get a rank they can take), plus food, flasks, oils and poisons: click, key or mouse wheel to cast (out of combat only). Bold warning when water breathing is about to run out. Cleanse grid (off until you turn it on): click a party or raid member in combat to remove their debuff | BuffTap |
| Procs | Proc alerts as glowing flank brackets either side of you (burning down as the proc runs out, splitting for charges), or big icons, from your buffs and spell glows, set up for every class, plus any short buff you add yourself. Priest: Shadow Word: Death kill icon with adjustable leeway | MageProcs |
| Class tools | Right-click an enemy to shoot your wand, wand sound volume. Mage: right-click an untranslated scroll in your bags to comprehend it, hold Alt to find them | MeffortSuite (wand) |
| Target finder | Type names, press Find (from a macro on your bar) to target and mark the nearest match | |
| Fishing | With a fishing pole equipped, space casts and space reels in; other sounds go quiet and the splash gets louder | ForeverFishing (one-key fishing) |
| Graphics | Off until you turn it on. More grass, longer views and fuller weather than the game's own sliders go, with four starting points; your FPS in the info strip. Your own settings come back when it's off, and in dungeons | Forever Graphics Enhancer |
| Flight timer | Times each flight path and counts down the next time you take it | |
| Travel time | Distance and time to your map pin or selected quest, in the info strip | |
| ROZZAlink™ | Links by itself with a friend who has ROZZAui when you group up: their XP (red while they fight) and flight with ETA on a small bar under the info strip; flight times and herb and ore spots shared both ways | |
| Info strip | Gold (all characters), session gain, bags, durability, AH scan age, with small health and mana globes either side | minimap buttons |

`/rozza move` lets you drag every piece where you want it; `/rozza reset` puts them all back. `/rozza errors` lists anything that went wrong.

AH prices come from Auctioneer or Goldwright (both optional; pick one in Economy > Options). Disenchant estimates are adapted from [BlazeDisenchant](https://github.com/Blazeflack/BlazeDisenchant) (MIT, see `Modules/Economy/Disenchant-LICENSE.txt`). Each module can be turned off in Settings.

## Layout

- `Core/` window, dock, info strip, settings, theme and widgets shared by every module
- `Modules/<Name>/` one folder per module; each registers itself with `R:NewModule`
- `Media/` icons, frame textures and fonts (Cabin and Almendra, SIL Open Font License, see the license files)
