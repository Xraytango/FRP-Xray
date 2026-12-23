-- Forever Rank Planner
-- Copyright (C) 2026 AddonsByFranny
-- Licensed under the GNU General Public License v3. See LICENSE.
--
-- Translations. Keys are the English text; a missing translation falls back to
-- English. Placeholders (%s, %d, %%) and colour codes (|cff...|r) must stay in the
-- same order in every translation.

local _, ns = ...
ns = ns or {}

local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local locale = GetLocale and GetLocale() or "enUS"
ns.LOCALE = locale

-- Each language lives in its own file (Locales_deDE.lua, Locales_frFR.lua) that
-- only fills L when the game runs in that language.
