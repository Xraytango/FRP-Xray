-- Forever Rank Planner
-- Copyright (C) 2026 AddonsByFranny
-- Licensed under the GNU General Public License v3. See LICENSE.
--
-- Static game data. Rank costs and weekly caps come from the WoW: Forever client;
-- gear prices are the live vendor prices (client 1.60.1, December 2026). Blizzard
-- can change them in any patch. Keep every number in this file so a data patch
-- never touches logic.

local _, ns = ...
ns = ns or {}

local D = {}
ns.Data = D

D.VERSION = "1.1.0"
D.DATA_SOURCE = "WoW: Forever live, client 1.60.1 vendor prices (Dec 2026)"

-- Currency and faction ids read from the Forever client.
D.CURRENCY = {
    HONOR = 1792,        -- Honor Points (spendable, has a wallet cap)
    RANK_POINTS = 3468,  -- Rank Points (raise your rank, never spent)
    RANK_RENOWN = 3473,  -- "Renown - PvP Rank": quantity = rank, max = this week's cap
}
D.RANK_FACTION = 2800    -- "PvP Rank Points" renown track in the reputation pane

-- Names used to find the currencies by name when an id lookup fails.
-- Includes German, French, Spanish, Portuguese and Russian names; ids are always
-- tried first, so these only matter if an id changes.
D.CURRENCY_NAMES = {
    HONOR = { "Honor Points", "Honor", "Ehrenpunkte", "Ehre", "Points d'honneur", "Honneur",
              "Puntos de honor", "Pontos de Honra", "Honra", "Очки чести", "Честь" },
    RANK_POINTS = { "Rank Points", "Rangpunkte", "Points de rang", "Puntos de rango",
                    "Pontos de Patente", "Очки звания" },
}

-- Honor wallet cap. The game reports the live value; this is only a fallback.
-- Beta guides reported 15,000; the Oct 2 client reported 25,000.
D.HONOR_CAP_FALLBACK = 25000

-- The 14 seasonal ranks. cost = Rank Points needed for that rank alone.
-- Rank 14 needs 24,750 cumulative points.
D.RANKS = {
    { cost = 750,  alliance = "Private",              horde = "Scout",              unlock = "Faction tabard" },
    { cost = 900,  alliance = "Corporal",             horde = "Grunt",              unlock = "PvP insignia" },
    { cost = 1050, alliance = "Sergeant",             horde = "Sergeant",           unlock = "Faction cloak",                 legacy = true },
    { cost = 1200, alliance = "Master Sergeant",      horde = "Senior Sergeant",    unlock = "Faction necklace" },
    { cost = 1350, alliance = "Sergeant Major",       horde = "First Sergeant",     unlock = "Combat potions" },
    { cost = 1500, alliance = "Knight",               horde = "Stone Guard",        unlock = "Elite faction tabard" },
    { cost = 1650, alliance = "Knight-Lieutenant",    horde = "Blood Guard",        unlock = "Battle standard",               legacy = true },
    { cost = 1800, alliance = "Knight-Captain",       horde = "Legionnaire",        unlock = "Elite wrist and belt upgrades" },
    { cost = 1950, alliance = "Knight-Champion",      horde = "Centurion",          unlock = "Elite boots upgrade" },
    { cost = 2100, alliance = "Lieutenant Commander", horde = "Champion",           unlock = "Elite gloves upgrade",          legacy = true },
    { cost = 2350, alliance = "Commander",            horde = "Lieutenant General", unlock = "Black War Mount" },
    { cost = 2500, alliance = "Marshal",              horde = "General",            unlock = "Elite legs and shoulders" },
    { cost = 2650, alliance = "Field Marshal",        horde = "Warlord",            unlock = "Elite chest and helm",          legacy = true },
    { cost = 3000, alliance = "Grand Marshal",        horde = "High Warlord",       unlock = "Epic weapon arsenal",           legacy = true },
}
D.MAX_RANK = #D.RANKS

-- Highest rank reachable in each season week (index = week). Week 10 and later = 14.
-- Only a fallback: the addon uses the cap the game reports whenever it reports one.
-- Confirmed in game: week 1 opened ranks 1-3 and week 7 opened ranks 10 and 11
-- (so week 6 stopped at 9). Weeks 8-10 still follow the datamine.
D.WEEK_CAPS = { 3, 5, 6, 7, 8, 9, 11, 12, 13, 14 }

-- Highest rank a character can reach at its level, on top of the weekly cap.
-- Not shown anywhere in game: Rank Points simply stop at the limit until you level.
-- From the client data and player reports: Rank 3 below 40, Rank 5 at 40-49,
-- Rank 7 at 50-59, every rank at 60. Listed as { from level, highest rank }.
D.LEVEL_RANK_CAPS = {
    { level = 60, rank = 14 },
    { level = 50, rank = 7 },
    { level = 40, rank = 5 },
    { level = 1,  rank = 3 },
}

-- Field of Honor Journey weeks that award a Legacy Point.
D.FIELD_OF_HONOR_WEEKS = { 4, 7, 10 }

-- Default season start: WoW: Forever global launch, Nov 4 2026 3:00 PM PST (23:00 UTC).
-- Players can change this in Settings once Blizzard confirms the season start.
D.DEFAULT_SEASON_START = 1793833200
D.SECONDS_PER_WEEK = 604800

-- Marks of Honor. Matched by name so they work whether Forever stores them as
-- items or as currencies. keywords identify the battleground in each language.
-- Matching ignores case for Latin letters only (Lua's lower() leaves Cyrillic as it
-- is), so Russian words are written as they appear in game names, or as a fragment
-- that skips the capital letter.
D.MARK_WORDS = { "mark of honor", "ehrenabzeichen", "marque d'honneur", "marca de honor",
                 "marca de honra", "нак почета", "очетный знак", "нак почёта", "очётный знак" }
D.MARKS = {
    { key = "WSG", name = "Warsong Gulch",     keywords = { "warsong", "kriegshymnen", "chanteguerres",
                                                            "grito de guerra", "brado guerreiro", "Песни Войны" } },
    { key = "AB",  name = "Arathi Basin",      keywords = { "arathi", "Арати" } },
    { key = "AV",  name = "Alterac Valley",    keywords = { "alterac", "Альтерак" } },
    { key = "DI",  name = "Darkspear Islands", keywords = { "darkspear", "dunkelspeer", "sombrelance",
                                                            "lanza negra", "lançanegra", "Копь" } },
}
-- Classic item ids for the three original marks, counted in bags and bank.
D.MARK_ITEMS = { WSG = 20558, AB = 20559, AV = 20560 }
D.MARKS_PER_WIN = 3
D.MARKS_PER_LOSS = 1
-- A match pays 3 Marks for a win and 1 for a loss, nothing else. Marks over the 30 limit
-- are mailed, so they are still earned even when the bags don't change.
D.MARK_STACK = 30 -- most Marks of one battleground a character can hold (since Oct 16)

-- Battlegrounds that currently pay no Rank Points. Matches there are left out of
-- Rank Point averages so they don't drag the plan's estimates down.
-- Alterac Valley has paid none since mid-November 2026; remove it if that changes.
D.NO_RANK_POINTS = { AV = true }

-- Battleground reputations, one per side. Classic faction ids are tried first; when an
-- id is missing (Darkspear Islands is new), the faction is found by name in the
-- reputation list, and the id is remembered. `keywords` match the name in any language;
-- `skip` lists ids with similar names that are not the battleground faction.
D.BG_FACTIONS = {
    WSG = { Alliance = { id = 890, keywords = { "silverwing" } },
            Horde    = { id = 889, keywords = { "warsong outriders" } } },
    AB  = { Alliance = { id = 509, keywords = { "league of arathor" } },
            Horde    = { id = 510, keywords = { "defilers" } } },
    AV  = { Alliance = { id = 730, keywords = { "stormpike" } },
            Horde    = { id = 729, keywords = { "frostwolf" } } },
    DI  = { Alliance = { keywords = { "theramore", "Терамор" } },
            Horde    = { keywords = { "darkspear raiders", "darkspear", "dunkelspeer", "sombrelance",
                                      "lanza negra", "lançanegra", "Черного Копья", "Черного копья" },
                         skip = { [530] = true } } }, -- 530 = Darkspear Trolls (city faction)
}

-- Reputation needed from the start of Neutral to reach each standing (standing id = key).
-- Neutral 4, Friendly 5, Honored 6, Revered 7, Exalted 8.
D.REP_THRESHOLDS = { [4] = 0, [5] = 3000, [6] = 9000, [7] = 21000, [8] = 42000 }
D.REP_EXALTED = 42000

-- Repeatable Mark turn-in at the battleground's faction: reputation per 3 Marks.
-- (The first turn-in in each level bracket gives more; this is the repeatable value.)
D.REP_PER_TURNIN = 100
D.MARKS_PER_TURNIN = 3

-- Call to Arms (holiday week): one battleground a week pays bonus Honor and Rank Points.
-- Read from the in-game calendar; when the calendar has nothing, the addon continues this
-- rotation from the last Call to Arms it saw. Alterac Valley is not in the rotation.
D.CTA_ROTATION = { "DI", "AB", "WSG" }
-- Rank Points per match: normal battleground, and the Call to Arms battleground.
-- Every battleground pays exactly these amounts, so a match's Rank Points also tell
-- whether it was a bonus game (Planner.IsBonusGame); keep them current.
D.RP_PER_WIN, D.RP_PER_LOSS = 100, 25
D.CTA_RP_PER_WIN, D.CTA_RP_PER_LOSS = 150, 35

-- Instance name keywords used to label battlegrounds in match history.
D.BATTLEGROUND_KEYWORDS = {
    { keyword = "warsong",      key = "WSG" },
    { keyword = "kriegshymnen", key = "WSG" },
    { keyword = "chanteguerres", key = "WSG" },
    { keyword = "arathi",       key = "AB" },
    { keyword = "alterac",      key = "AV" },
    { keyword = "darkspear",    key = "DI" },
    { keyword = "dunkelspeer",  key = "DI" },
    { keyword = "sombrelance",  key = "DI" },
    { keyword = "grito de guerra", key = "WSG" },
    { keyword = "brado guerreiro", key = "WSG" },
    { keyword = "Песни Войны",  key = "WSG" },
    { keyword = "Арати",        key = "AB" },
    { keyword = "Альтерак",     key = "AV" },
    { keyword = "lanza negra",  key = "DI" },
    { keyword = "lançanegra",   key = "DI" },
    { keyword = "Копь",         key = "DI" },
    { keyword = "gilneas",      key = "BFG" }, -- in the Forever client files, not announced
    { keyword = "Гилнеас",      key = "BFG" },
}

-- Game title ids for the 14 ranks (same in every language), used to show rank
-- titles in the player's own language: Alliance 1-14, Horde 15-28.
D.TITLE_IDS = { Alliance = 1, Horde = 15 }

-- PvP gear: rare item cost, the elite seal that upgrades it and the rank that unlocks the seal.
-- Live vendor prices (client 1.60.1, December 2026). Blizzard raised every Honor
-- price by about half between the beta and launch, so beta-era guides are out of date.
-- marks = { [mark key] = count }. The PvP trinket also costs about 1.5 gold.
-- Rare armor has no rank requirement (level 55+); `rank` is the vendor rank for the rest.
D.GEAR = {
    { key = "helm",      name = "Helm",             honor = 9000,  marks = { AV = 15 },  eliteHonor = 2650, eliteRank = 13 },
    { key = "shoulders", name = "Shoulders",        honor = 6350,  marks = { AB = 10 },  eliteHonor = 2250, eliteRank = 12 },
    { key = "chest",     name = "Chest",            honor = 9350,  marks = { AB = 15 },  eliteHonor = 2650, eliteRank = 13 },
    { key = "wrist",     name = "Wrist",            honor = 4500,  marks = { WSG = 10 }, eliteHonor = 1200, eliteRank = 8 },
    { key = "gloves",    name = "Gloves",           honor = 7500,  marks = { WSG = 10 }, eliteHonor = 2250, eliteRank = 10 },
    { key = "belt",      name = "Belt",             honor = 6000,  marks = { AB = 10 },  eliteHonor = 1500, eliteRank = 8 },
    { key = "legs",      name = "Legs",             honor = 9000,  marks = { WSG = 15 }, eliteHonor = 2650, eliteRank = 12 },
    { key = "boots",     name = "Boots",            honor = 7500,  marks = { DI = 10 },  eliteHonor = 1500, eliteRank = 9 },
    { key = "cloak",     name = "Cloak",            honor = 4500,  marks = { AB = 10 },  rank = 3 },
    { key = "insignia",  name = "PvP insignia",     honor = 5250,  marks = {},           rank = 2 },
    { key = "neck",      name = "Faction necklace", honor = 7500,  marks = { DI = 10 },  rank = 4 },
    { key = "r14_2h",    name = "R14 two-handed weapon",          honor = 22500, marks = { AV = 20 }, rank = 14 },
    { key = "r14_1h",    name = "R14 one-hand or ranged",          honor = 12000, marks = { DI = 10 }, rank = 14 },
    { key = "r14_oh",    name = "R14 off-hand or shield",         honor = 10500, marks = { DI = 10 }, rank = 14 },
}

ForeverRankPlannerData = D -- exposed for other addons and for testing
