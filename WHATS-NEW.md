# Forever Rank Planner 1.1.0: what changed and why

This update builds on Forever Rank Planner 1.0.1 by AddonsByFranny. Everything in 1.0.1 is kept as released: the live gear prices, the item keys and names (`neck`, "R14 one-hand or ranged"), the Honor icon in prices and the "season schedule" label. Saved data from 1.0.0 and 1.0.1 loads with no migration.

The changes come from playing the live season. Several things the planner relied on changed after launch, and the questions players ask most (where to farm Honor, how far a reputation is from Exalted, whether this week's bonus is worth chasing) had no answer in the addon.

## Why

| What changed in the game | What it did to the planner |
| --- | --- |
| Alterac Valley gives no Rank Points | AV matches counted as 0 Rank Points and pulled the average down, so "matches needed" was too high |
| Characters below level 60 stop ranking at Rank 3 (under 40), Rank 5 (40–49) or Rank 7 (50–59), and the game doesn't say so | Players saw Rank Points stop with no explanation, and the planner still treated those ranks as open |
| A weekly Call to Arms bonus rotates Darkspear Islands → Arathi Basin → Warsong Gulch, paying 150 Rank Points a win and 35 a loss instead of 100 and 25 | Bonus games mixed into the averages made every rate look better than a normal week |
| Marks of one battleground stop at 30 | Near the limit a win adds fewer than 3 Marks, so wins were logged as losses or "?" |
| Darkspear Islands brought two new reputations: Theramore Expeditionary Force and Darkspear Raiders | Nothing tracked battleground reputation at all |

## New

### BGs tab

A new tab between History and Alts, built from the character's own match history (up to the last 200 matches).

- **Honor table:** for each battleground, games, win rate, Honor per game, Honor per hour (queues included), Rank Points per hour in regular weeks, and Rank Points per hour in bonus weeks. The best Honor battleground is highlighted once it has 3 or more games. Below it: how long until the Honor wallet is full, and how many games the gear goal still needs. Matches that ended at the Honor cap are left out, so they don't drag the rate toward zero.
- **Reputation table:** standing with each battleground's faction, average reputation per game and per hour, and rough games left to the next standing and to Exalted. The estimate adds Mark turn-ins (100 reputation per 3 Marks). A battleground with no recorded games yet shows in grey until it has some.

Why: players switch between ranking, Honor farming and reputation farming, and each needs a different battleground. The planner already logged every match, so the answer was already in the data.

### Reputation per match

Each match saves the reputation gained with that battleground's faction (standing on leaving minus standing on entering), and the History tab shows it in a new Rep column. Factions are read by ID. The new Darkspear Islands factions are found by name in the reputation list, and their IDs are saved.

Why: reputation per game varies a lot with objectives, kills and game length, so only a measured average gives an honest "games left".

### Bonus week

- **Overview line:** names this week's Call to Arms battleground, its Rank Points per win and loss, and the time left. It reads the in-game calendar. If the calendar has nothing, it continues the rotation from the last bonus week it saw, and says so.
- **Separate averages:** bonus games are averaged on their own. Every regular Rank Points figure (Plan estimates, best battleground, best time of day, History, BGs tab) uses regular weeks only, and History and the BGs tab show the bonus rate separately.
- **Detection by Rank Points:** every battleground pays exactly 100 / 25, or 150 / 35 in its bonus week, so the amount a match paid identifies a bonus game even when the calendar hadn't loaded. Saved history gets the same check at each login, so older bonus games are sorted too. Bonus games show their Rank Points in green on the History tab.

Why: a plan built on bonus-week rates promises a finish date that normal weeks can't keep.

### Level limits on rank

Below level 60, the Overview and mini tracker say when level is what's stopping Rank Points, and which level lifts it. A chat message says so when it starts. The Plan tab warns when the target rank needs a higher level. Matches played at the limit are left out of Rank Point averages.

Why: this is the most common "my Rank Points stopped" question, and the game gives no hint.

### Smaller additions

- `/frp debug` also lists the battleground factions found, the character's level and level limit, and the bonus week.
- The window is 30 pixels wider (500) to fit eight tabs; tab labels are clipped instead of overflowing.
- Demo mode fills the new tab and the bonus-week line, uses the live Rank Point values, and no longer gives Alterac Valley Rank Points.

## Fixes

| Area | Problem | Fix |
| --- | --- | --- |
| Hidden calendar in battlegrounds (`Core:ReadCallToArms`) | Inside a battleground the game hides calendar events from addons (secret values). Comparing one raised an error on every refresh, so the planner stopped updating and showed "no rank data yet". | Hidden calendar and reputation values are skipped (the bonus week keeps what it showed before zoning in), and the bonus week and reputations are read in isolation, so a failure there can never stop the rank data from updating. |
| Plan tab games-to-go (`Core:Path`) | The estimate averaged regular-week games from the last 20 only, so a run of bonus, capped or Alterac Valley games could leave it averaging a single game. | It uses every recent game that could earn Rank Points, at what each paid with bonus games included (the plan assumes you keep playing the bonus battleground), and looks further back when there are fewer than 5. |
| Session Rank Points per hour (`Core:FinishMatch`) | Games played at the weekly cap or level limit added their time to the Overview's session rate with 0 Rank Points, pulling it down. History showed them as +0. | Only matches that could earn Rank Points count toward the session rate (`Planner.CountsForRP`), and History shows capped games as "capped". |
| Best time to play (`Planner.ByTimeOfDay`) | With bonus games left out, weeks spent on the bonus battleground left times of day with one or two games, or a rate of 0 from a game left early. | Bonus games count at their regular-week value (150 → 100, 35 → 25), a rate shows from 3 games up, and matches left early (no result, no Rank Points) are left out of every Rank Points average. History shows "-" when there's no regular game to average. |
| Marks at the 30-Mark limit (`Planner.MarksForMatch`) | Marks over the limit go to the mailbox, so a win at 30 logged 0 Marks even though 3 were earned. | A match logs the Marks it earned, 3 for a win and 1 for a loss, wherever they went. The bag count is only used when the result is unknown. Saved history is corrected at login. |
| Marks per match (`Core:StartMatch`, `Core:FinishMatch`) | The starting Mark count was read during the loading screen, when the bags can read empty, so the whole Mark count was logged as the gain (for example +2 for a loss that paid 1). That could also turn a loss into a "win" when the result was worked out from Marks. | The starting count also uses the counts from before zoning in and is corrected during the first minute; a match only ever logs 0, 1 or 3 Marks, and wrong counts in saved history are fixed at login. |
| Marks count (`Core:ScanMarks`) | Once a Mark's item ID was learned from the bags, bag scans stopped, but the old bag count was still merged with `max()`. Spent Marks kept showing at the old count until logout. | The bag count is ignored for any Mark with a known item ID; the live item count (bags and bank) is used. |
| Win/loss from Marks (`Core:FinishMatch`) | Near the 30-Mark limit a win adds fewer than 3 Marks, so wins were logged as losses or "?". | No result is inferred from Marks when the starting count was within 3 of the limit. |
| Plan estimates (`Planner.lua`) | Alterac Valley matches counted as 0 Rank Points. | Battlegrounds in `D.NO_RANK_POINTS`, level-capped matches and bonus games are left out of regular Rank Point averages. |
| Honor icon in gear prices (`UI.lua`) | A failed icon lookup was cached for the session; if currency data wasn't loaded when the Gear tab was built, prices showed the word "Honor" until `/reload`. | Only a found icon is cached, and prices are redrawn once it's available. |
| Gear tab layout | Totals, Marks line and note sat at fixed offsets and overlapped when the totals wrapped to three lines. | Each line is anchored to the one above it. The note also says you can hold 30 Marks of each. |
| "New week" chat message | Said "ranks up to X are open" to characters held back by level. | Not shown when level is the limit; the weekly summary does the same. |
| Weekly summary window | Could be dragged, but its position was never restored. | Restored from the saved position. |

## Game data added

All new numbers live in `Data.lua`, each with a comment on where it comes from, so a game change stays a data change.

| Table | Holds |
| --- | --- |
| `D.MARK_STACK` | 30, the most Marks of one battleground a character can hold |
| `D.NO_RANK_POINTS` | Battlegrounds that pay no Rank Points (Alterac Valley) |
| `D.LEVEL_RANK_CAPS` | Highest rank by level |
| `D.CTA_ROTATION` | The Call to Arms rotation |
| `D.RP_PER_WIN`, `D.RP_PER_LOSS`, `D.CTA_RP_PER_WIN`, `D.CTA_RP_PER_LOSS` | Rank Points per match, normal and bonus. Bonus detection depends on these, so they need updating if Blizzard changes them |
| `D.BG_FACTIONS` | The four battleground reputations per side, by ID or by name |
| `D.REP_THRESHOLDS`, `D.REP_EXALTED`, `D.REP_PER_TURNIN`, `D.MARKS_PER_TURNIN` | Standing thresholds and the repeatable Mark turn-in |

The weekly rank cap schedule (`D.WEEK_CAPS`) is unchanged; weeks 1 and 7 were confirmed in game.

## Compatibility

- **Gear goals:** 1.0.1's item keys are unchanged, so saved gear picks still apply.
- **New history fields:** `rep` and `cta` on each match entry. Older matches have no `rep`; they show "-" in the Rep column, and their battlegrounds show in grey on the reputation table until played again.
- **New account fields:** `factionIDs` (Darkspear Islands faction IDs found by name) and `cta` (the last bonus week seen on the calendar).
- **New events:** `PLAYER_LEVEL_UP` and `CALENDAR_UPDATE_EVENT_LIST`. `C_Calendar.OpenCalendar()` is called once at login, inside `pcall`, to load holiday events.
- **Tab order:** BGs is tab 5; Alts, Guild and Settings move to 6–8. `UI:Open(#TABS)` still opens Settings, so the minimap right-click and options panel are unaffected.
- **Translations:** every new string is translated into German, French, Spanish, Brazilian Portuguese and Russian, with placeholders and color codes matching the English. 1.0.1's wording is kept.
- **Version:** `1.1.0` in `ForeverRankPlanner.toc` and `D.VERSION`. `## Interface: 16001` is unchanged.

## Open questions

- **Level limits** come from client data and player reports; Blizzard hasn't confirmed them. They live in one table and are easy to change.
- **Weeks 8–10 of the cap schedule** still follow the datamine; weeks 1 and 7 were confirmed in game.
- **The first Mark turn-in per level bracket** gives more than 100 reputation, so "games left" runs slightly high while leveling.
