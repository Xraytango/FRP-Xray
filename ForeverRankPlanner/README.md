# Forever Rank Planner

A WoW: Forever addon that plans and tracks your seasonal PvP climb: Rank Points, the weekly rank cap, the Honor wallet cap, Marks of Honor, gear goals and the path to Rank 14.

Version 1.1.0 · Interface 16001 (Forever 1.60.1) · GPLv3 · by AddonsByFranny

## Install

Copy the `ForeverRankPlanner` folder into your AddOns folder and restart the game.

- Use the AddOns folder your launcher or CurseForge shows for WoW: Forever.

## Commands

| Command | What it does |
| --- | --- |
| `/frp` | Open or close the planner |
| `/frp mini` | Show or hide the mini tracker bar |
| `/frp minimap` | Show or hide the minimap button |
| `/frp target 11` | Set your target rank (1-14) |
| `/frp report [party\|guild\|say]` | Post your progress in chat |
| `/frp season 2026-11-04 15:00` | Set the PvP season start (local time), used only if the game doesn't report the weekly cap |
| `/frp reset session` / `/frp reset history` | Clear session stats or match history |
| `/frp week` | Show last week's summary |
| `/frp share` | Copy your progress for Discord |
| `/frp demo` | Fill every tab with sample data to try the planner (nothing is saved or shared; type it again to leave) |
| `/frp debug` | Print everything the game reports, and save it for bug reports |

Minimap button: left-click opens the planner, right-click opens Settings, shift-click posts your progress, drag to move it around the minimap. The addon also appears in the addon list button by the minimap, under Esc > Options > AddOns, and in data broker displays (Titan Panel, ElvUI) when one is installed.

## Files

| File | Purpose |
| --- | --- |
| `Data.lua` | Every game number: rank costs, weekly caps, currency ids, gear prices. Patch data here only. |
| `Locales.lua`, `Locales_*.lua` | Translations (German, French, Spanish, Brazilian Portuguese, Russian). Keys are the English text; untranslated text falls back to English. |
| `Planner.lua` | Pure planning math with no game API calls (path to target, gear totals, rates). |
| `Core.lua` | Reads the game, tracks matches/session/week, group sharing, tooltips, slash commands. |
| `UI.lua` | The planner window (8 tabs), the mini tracker, the minimap button, the data broker launcher and the options entry. |
| `Demo.lua` | Demo mode: sample data for every tab, kept apart from your saved data. |
| `Media/Icon.tga` | The addon icon (64×64), used by the minimap button, the addon list and data broker displays. |

## Translations

German, French, Spanish (one file for Spain and Latin America), Brazilian Portuguese and Russian are included. They were written without a native-speaker review, so corrections from players are welcome. To add a language, copy `Locales_deDE.lua`, change the locale code on its `if ns.LOCALE` line, translate the right-hand side of each line and add the file to the `.toc`. Marks of Honor and battleground names for each language are in `Data.lua`; Russian words there keep their capital letters, because the game's lowercase function only changes Latin letters. Keep every `%s`, `%d`, `%%` and `|r` in the same order.

## How it reads your rank

The addon tries three sources in order and shows which one it used at the bottom of the Overview tab:

1. The "PvP Rank Points" renown track (faction 2800): rank plus progress.
2. The "Renown - PvP Rank" currency (3473) for rank, with the Rank Points currency (3468) for progress.
3. The Rank Points currency alone, treated as a season total (shown as "estimated").

The weekly cap comes from the max quantity the game reports on currency 3473. If the game reports none, the season schedule in `Data.lua` is used with the season start date.

## Updating game data

All game numbers live in `Data.lua`: rank costs, the weekly cap schedule, currency ids and PvP vendor prices (`D.GEAR`). When Blizzard changes a price, update that table only; the Gear tab, the Overview gear goal, the "you can buy this now" tips and the Honor estimates all read from it.

To check what the game reports on a character, run `/frp debug`: it shows which rank source the addon picked, the weekly cap, Honor and the Honor cap, and Marks of Honor.

## Testing outside the game

`Planner.lua` has no game dependencies, so it can be loaded in plain Lua 5.1 and unit tested. Rank costs, totals, the weekly path and gear totals were tested this way, and the full addon was run against a mocked game API.
