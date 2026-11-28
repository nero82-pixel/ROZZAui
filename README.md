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
| Bags | One bag sorted by type, matching bank window, bag slots, alts' bags/bank/mail, Stack and Fill bank buttons, item counts on tooltips | BagSmith, BankStack |
| Farming | Farm sessions valued as vendor, AH, or crafted by one of your characters; history | Playfulls (farm sessions) |
| Map nodes | Herb and ore spots you gather, pinned on the world map | Playfulls Nodes |
| Threat | Small threat meter in combat | ForeverThreat |
| Social | Thanks people who buff you (once per 30s), emote wheel on the ` key | TFTB, EmoteForever |
| Info strip | Gold (all characters), session gain, bags, durability, AH scan age | minimap buttons |

AH prices come from Auctioneer or Goldwright (both optional; pick one in Economy > Options). Disenchant estimates are adapted from [BlazeDisenchant](https://github.com/Blazeflack/BlazeDisenchant) (MIT, see `Modules/Economy/Disenchant-LICENSE.txt`). Each module can be turned off in Settings.

## Layout

- `Core/` window, dock, info strip, settings, theme and widgets shared by every module
- `Modules/<Name>/` one folder per module; each registers itself with `R:NewModule`
- `Media/` icons and fonts (Inter and Marcellus, SIL Open Font License, see the license files)
