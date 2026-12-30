# Changelog

## 1.1.0 (2026-12-23)

New
- BGs tab (tab 5; Alts, Guild and Settings move to 6-8). For each battleground: games, win rate, Honor per game and per hour (queues included, games that ended at the Honor cap left out), Rank Points per hour in regular and bonus weeks, and the best battleground for Honor, with how long until your wallet is full and how many games your gear goal still needs. Below it, your standing with each battleground's faction, the average reputation you earn there per game and per hour, and roughly how many games until the next standing and until Exalted, counting Mark turn-ins (100 reputation per 3 Marks)
- Reputation per game: every match now records the reputation you gained with that battleground's faction, shown in a new Rep column on the History tab. Darkspear Islands' new factions (Theramore Expeditionary Force, Darkspear Raiders) are found by name in the reputation list and remembered
- Bonus week: the Overview shows which battleground has Call to Arms this week (150 Rank Points a win and 35 a loss instead of 100 and 25, plus extra Honor) and how long it lasts, read from the in-game calendar. If the calendar has nothing, it continues the Darkspear Islands, Arathi Basin, Warsong Gulch rotation from the last bonus week it saw, and says so. The BGs tab tags the bonus battleground, and matches played during their bonus week are marked in history
- Bonus games are recognized by their Rank Points too (150 a win, 35 a loss, against 100 and 25), so a game counts as bonus even when the calendar hadn't loaded. Saved history is checked the same way at every login, which sorts bonus games from before 1.1.0. The History tab shows bonus games' Rank Points in green
- Bonus-week Rank Points are averaged separately. Every Rank Points per match and per hour figure (Plan estimates, best battleground, best time of day, History, BGs tab) uses regular weeks only, and History and the BGs tab show the bonus-week rate on its own
- Level limits on rank: below level 60, Rank Points stop at Rank 3 (under 40), Rank 5 (40-49) or Rank 7 (50-59), and the game doesn't say so. The Overview and mini tracker show when your level is what's holding you back and the level that lifts it, a chat message says so when it starts, the Plan tab says when your target rank needs a higher level, and matches played at the limit are left out of Rank Point averages
- `/frp debug` also lists the battleground factions it found, your level and level limit, and the bonus week
- The planner window is 30 pixels wider to fit the eighth tab; tab labels are clipped instead of overflowing

Fixes
- The Plan tab's games-to-go estimate uses every recent game that could earn Rank Points, with bonus games at their regular-week value, and looks further back when there are fewer than 5. Before, a run of bonus or capped games could leave it averaging a single game
- Games played at the weekly cap or level limit no longer pull down the Overview's "this session" Rank Points per hour (the other averages already left them out), and the History tab shows them as "capped" instead of +0
- Best time to play: bonus games count again, at what they would pay in a regular week, so weeks spent on the bonus battleground no longer leave the table nearly empty, and a time of day shows a Rank Points rate only once it has 3 or more games
- Matches left early (no result and no Rank Points) are left out of every Rank Points average
- Inside a battleground the planner could stop updating and show "no rank data yet": the game hides calendar events from addons there, and reading the bonus week raised an error on every refresh. Hidden calendar and reputation data is now skipped (the bonus week keeps what it showed before you zoned in), and if the bonus week or reputations ever fail to read, the rest of the planner keeps updating
- A win at the 30-Mark limit logged 0 Marks, because the Marks went to the mailbox instead of the bags. A match now logs the Marks it earned, 3 for a win and 1 for a loss, wherever they went
- A match could log the wrong number of Marks, for example +2 for a loss. The starting count was read during the loading screen, when your bags can read empty, so the whole Mark count was logged as the gain. The starting count now also uses your Marks from before you zoned in and is corrected during the first minute, a match only ever logs 0, 1 or 3 Marks, and wrong counts already in your history are fixed at login
- Marks you spent could keep showing at the old count until you logged out, once the addon had learned that Mark's item from your bags (this hit Darkspear Islands Marks). The live count is used now, so the Gear tab and win/loss detection stay right after you buy something
- Marks of one battleground stop at 30. A win that ended at or near 30 Marks could be logged as a loss or as unknown; the result is now only worked out from Marks when they had room to land. The Gear tab note says you can hold 30 of each
- Alterac Valley pays no Rank Points at the moment, so its matches are left out of Rank Point averages and no longer slow down the Plan tab's estimates
- The "New week: ranks up to X are open" message and weekly summary line no longer show for a character whose level is the limit
- The Gear tab's totals, Marks line and note no longer overlap when the totals wrap onto three lines
- The weekly summary window remembers where you dragged it
- Demo mode fills the new tab and the bonus-week line, uses the live Rank Point values, and no longer gives Alterac Valley Rank Points

## 1.0.1 (2026-12-22)

Fixes
- PvP gear prices were the beta prices. Blizzard raised every Honor price by about half before launch, so the Gear tab, the Overview gear goal, the "you can buy this now" tips and the battleground estimates all showed too little Honor. Every price now matches the live vendors, for example Helm 9,000 Honor and 15 Alterac Valley Marks, and the PvP insignia trinket 5,250 Honor
- Elite seal prices now match the live vendors, and the Helm seal has its price (2,650 Honor at Rank 13) instead of "not published yet"
- The PvP insignia trinket no longer lists an elite upgrade, because it has none
- Added the Rank 4 faction necklace (7,500 Honor and 10 Darkspear Islands Marks), which was missing
- The Rank 14 one-handed weapon line now covers ranged weapons, which cost the same
- Gear costs show the game's Honor icon, so five-figure prices no longer get cut off in Spanish and Portuguese
- The weekly cap source reads "season schedule" instead of "beta schedule"

## 1.0.0 (2026-10-06)

First public release.

- New logo: the addon's own war-standard icon now shows on the minimap button, in the addon list, the addon compartment and data broker displays, and in the weekly summary
- Includes everything from the 0.x test builds: seasonal rank planning, weekly cap tracking, Honor cap warnings and lost-Honor estimates, gear goals with elite upgrades, automatic battleground history, best time to play, weekly summary, guild ladder, group sharing, alts, demo mode, and English, German, French, Spanish, Brazilian Portuguese and Russian

## 0.5.0 (2026-10-03)

New
- Demo mode: `/frp demo` fills every tab with sample data, so you can try the planner before the PvP season opens or before you reach battleground level. Your own data is set aside, not changed, and nothing from the demo is saved, posted or shared. Entering a battleground or logging out leaves demo mode automatically
- Lost Honor: when a battleground ends with your Honor wallet full, the addon estimates how much Honor the cap cost you (from your uncapped matches) and shows the week's total on the Overview and in the weekly summary
- Elite upgrade tips: when your Honor nears the cap, the "you can buy" tip now includes elite upgrades you have unlocked for gear you own
- Reset countdown: at the weekly rank cap, the mini tracker shows when the next rank opens
- Spanish (Spain and Latin America), Brazilian Portuguese and Russian translations, including Mark of Honor and battleground names in those languages

## 0.4.3 (2026-10-03)

Fixes
- When the game reports this week's rank cap, the season week now follows it, so the Plan tab, pace projection and weekly pace stay right even if the season start date in Settings is off
- If the weekly reset time wasn't available at login, the week could end up to 7 days late; it is now corrected as soon as the game reports it
- In 40-player battlegrounds, players joining and leaving no longer trigger a progress share every 15 seconds; roster changes share at most once a minute
- Joining a group now asks the group for their progress, so their tooltips fill in without waiting for a zone change
- "Clear history" no longer stays on "Click to confirm" after the confirmation window runs out

## 0.4.2 (2026-10-03)

Fixes
- If the game briefly reported no Honor (during a loading screen, for example), your whole wallet could be counted as Honor earned this session and this week
- Honor cap warnings now work before the PvP season opens, like Honor tracking already did
- The login reminder about a near-full Honor wallet now waits for real Honor data instead of being skipped
- The weekly summary showed "Unranked" as your starting rank when rank data loaded after the weekly reset was noticed
- The weekly summary no longer pops up inside a battleground or in combat; it waits until you leave
- A brief gap in rank data no longer shows the character as Rank 0 on the Alts tab
- At Rank 14 the progress bar can no longer show a cost for a rank that doesn't exist
- Accented battleground names are shortened on whole letters in History
- "Games" and "now" were not translated
- The planner window is a little taller so the Plan tab fits in German and French

## 0.4.1 (2026-10-03)

Stats
- Rank Points per match and per hour now leave out matches played at the weekly rank cap or before rank data loaded, which pulled the averages toward zero
- Honor per match leaves out matches that ended with the Honor wallet full
- Win rate counts wins and losses only; matches with an unknown result no longer count as losses
- Best time to play uses the hour you started a match, not the hour it ended
- "RP/hr in battlegrounds" on the Overview now includes queue time, like every other hourly rate
- Plan tab: projects the week you reach your target at your actual weekly pace, and flags estimates based on fewer than 5 battlegrounds
- History tab: shows how many Rank Points a win and a loss are worth
- Gear tab: estimates how many battlegrounds of Honor your gear goal still needs

Performance
- The currency list is indexed once instead of walked on every update: about 5x less work per update in the tests, mostly during battlegrounds
- Bags are scanned for Marks only until each Mark's item is known (remembered across sessions), and at most every 2 seconds
- Stats are recalculated only when a match is added, not on every update
- Updates are grouped into one every half second, and your character's saved row is updated in place

Fixes
- Copy for Discord closes after Cmd+C on Mac as well as Ctrl+C

## 0.4.0 (2026-10-03)

New
- German and French translations. Rank titles come from the game in your own language, and Marks of Honor and battlegrounds are recognised by their German and French names
- Weekly summary: after each weekly reset, a window shows last week's Rank Points, rank change, battlegrounds, win rate, most played map and Honor (`/frp week`; can be turned off in Settings)
- Best time to play: the Plan tab compares Rank Points per hour, queue length and win rate by morning, afternoon, evening and night
- Copy for Discord: a ready-made progress line to paste anywhere, from the Overview tab, the weekly summary or `/frp share`
- History now records the hour each match ended

## 0.3.2 (2026-10-03)

Fixes
- Queuing straight from one battleground into the next merged both into one history entry; each match is now logged separately
- Season weeks now turn over at the weekly reset instead of exactly 7 days after launch, so the weekly rank cap schedule no longer runs a day late
- When the game reports this week's rank cap, the Plan tab now uses it for the current week instead of the beta schedule
- "RP/hr in battlegrounds" on the Overview counted Rank Points from outside battlegrounds too
- Progress shared during combat was silently dropped; it is now sent when combat ends
- When many guildmates logged in at once, the addon could answer each of them; it now answers at most once a minute
- The Guild tab said "No guildmates found yet" when guildmates were listed but your own rank had not loaded
- In large guilds you are always shown on the Guild tab, with your place, even below the top 20

Improvements
- Uses LibDBIcon for the minimap button when another addon has loaded it, so minimap button bags and minimap skins pick it up
- Reminder at login when your Honor is near or at the cap
- Battle for Gilneas is labelled BFG in History if Forever opens it

## 0.3.1 (2026-10-03)

Fixes
- The Guild tab listed you twice: your own guild message came back with a server suffix on your name and was saved as a guildmate. Messages now carry your character ID, names are compared without suffixes, and the duplicate saved by 0.3.0 is removed automatically
- A guildmate seen under two name forms is merged into one row
- "Seen" shows "6m ago" instead of "0h 6m"

## 0.3.0 (2026-10-02)

New
- Minimap button: left-click planner, right-click settings, shift-click post progress, drag to move; works on round and square minimaps; `/frp minimap` hides it
- Guild tab: a PvP ladder of guildmates who run the addon, kept for 14 days
- Data broker launcher for Titan Panel, ElvUI and similar displays
- Entry under Esc > Options > AddOns
- Optional screenshot on rank-up
- Window scale setting
- Welcome message on first install and a note after updates

Fixes
- Queue time was lost when a queue popped, because the queue was cleared before the match started
- Honor gains were not tracked until the rank track had data
- A match that started before rank data was available could log your whole season total as one match
- "This week" Rank Points stopped counting after a season reset until the next weekly reset
- Group sharing no longer sends empty data before the season opens

## 0.2.0 (2026-10-02)

Fixes
- A /reload or logout inside a battleground no longer splits one match into two history entries; the match resumes and is logged once
- Logging out inside a battleground and returning later no longer logs a match many hours long
- Match Rank Points and Honor are measured from the values at the start of the match, so rewards that land after a reload still count
- "This week" Rank Points come from your season total, so they stay right after playing on another computer
- Legacy Points are checked account-wide: a rank another character already reached no longer shows as missing or announces a duplicate Legacy Point
- Rank-up alerts list every rank passed when a big turn-in skips ranks
- Text that wraps no longer overlaps the next line on the Overview, Plan and History tabs
- "Post progress" when solo shows the line to you instead of posting in /say
- Alt list no longer writes extra fields into saved data
- Bags are scanned for Marks only when bags change, not on every currency or reputation update

Improvements
- Queue time is tracked, so matches-per-hour and hour estimates include queues
- When Honor is near or at the cap, the addon names a wanted item you can buy right now
- A "new week" message shows when the weekly rank cap rises
- `/frp debug` also shows any match in progress

## 0.1.0 (2026-10-02)

First version.

- Rank, progress and title from the Forever renown track, with two fallbacks
- Weekly rank cap from the game, or the beta schedule from the season start date
- Week-by-week path to a target rank, with match and hour estimates from your own games
- Honor wallet cap warnings
- Marks of Honor count for all four battlegrounds
- Automatic battleground history with win/loss, Rank Points, Honor and Marks
- PvP gear planner with Honor, Marks and minimum wins
- PvP Legacy Point and Field of Honor milestones
- Alt overview, group sharing with tooltip display, chat report
- Mini tracker bar, addon compartment button, `/frp debug` report
