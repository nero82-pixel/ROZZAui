# ROZZAui

One addon, many modules, for World of Warcraft: Forever (interface 16001).

## Install

Put this folder in `World of Warcraft/_forever_/Interface/AddOns/` so it sits at `Interface/AddOns/ROZZAui/ROZZAui.toc`, then restart the game. `/rozza` opens the main window.

## Modules

| Module | What it does | Replaces |
|---|---|---|
| Economy | Vendor sell/buy and AH lowest prices on tooltips, craft profit panel beside the professions window, Craft profit and Deals tabs, buy flags | VendorValue, Craft Flip Forever |
| Bags | One bag sorted by type, matching bank window, bag slots, alts' bags/bank/mail, Stack and Fill bank buttons, item counts on tooltips | BagSmith, BankStack |
| Farming | Farm sessions valued as vendor, AH, or crafted by one of your characters; history | Playfulls (farm sessions) |
| Map nodes | Herb and ore spots you gather, pinned on the world map | Playfulls Nodes |
| Threat | Small threat meter in combat | ForeverThreat |
| Social | Thanks people who buff you (once per 30s), emote wheel on the ` key | TFTB, EmoteForever |
| Info strip | Gold (all characters), session gain, bags, durability, AH scan age | minimap buttons |

Auctioneer is used for AH prices (optional). Each module can be turned off in Settings.

## Layout

- `Core/` window, dock, info strip, settings, theme and widgets shared by every module
- `Modules/<Name>/` one folder per module; each registers itself with `R:NewModule`
- `Media/` icons and fonts (Inter and Marcellus, SIL Open Font License, see the license files)
