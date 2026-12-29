-- LootScooper: shared namespace, saved settings, events and commands.
-- Nothing reads the game at file scope: setup waits for PLAYER_LOGIN.
--
-- The files:
--   Compat.lua    the few questions about bags, addons and characters the loot key asks the game
--   Welcome.lua   the small card, and the one a new player gets
--   Keys.lua, Loot*.lua   the loot key itself. The same files run in BagsNasty, which has the master copy: they
--                 are copied by tools/sync-from-bagsnasty.sh and never changed here. LootKey.lua says how it works.
--   Settings.lua  the settings window, the minimap button

local ADDON, ns = ...
local Kit = LibStub("ForeverKit-1")

ns.ADDON = ADDON
ns.TITLE = "LootScooper"
-- Translations: L[english] gives the client's language (Locales/*.lua fill it), or the English.
ns.L, ns.AddLocale = Kit.NewLocale()
local L = ns.L
ns.DB_VERSION = 1

ns.IsSecret = Kit.IsSecret
ns.Known = Kit.Known
ns.Number = Kit.Number
ns.String = Kit.String
ns.InCombat = Kit.InCombat

-- Where the addon's textures and sounds live.
ns.MEDIA = "Interface\\AddOns\\LootScooper\\media\\"
-- The addon's painted icon where the kit has one, else our own copy.
ns.ICON = Kit.BadgeIcon("LootScooper") or (ns.MEDIA .. "icon")

-- -------------------------------------------------------------------- chat

local PREFIX = "|cffffd100LootScooper:|r "

-- A chat line with the LootScooper prefix. Only typed commands answer in chat.
function ns.Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

-- An error, kept for /scoop help (no chat line on its own).
function ns.Fault(text)
	ns.lastError = tostring(text)
end

-- -------------------------------------------------------------------- saved settings

-- Every setting and its default. The loot key's own are added by LootDefaults.lua.
ns.DEFAULTS = {
	minimapHide = false,
}

-- A deep copy of a value.
local function Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = Copy(v)
	end
	return out
end

-- What a player set up in BagsNasty, where the loot key is built in too, comes along the first time LootScooper
-- runs. Not whether it was on there, nor what it borrowed from the game's settings.
local STAYS = { lootKey = true, lootKeyChosen = true, lootKeyKept = true, lootProbe = true }
local function FromBagsNasty()
	local db, theirs = {}, _G.BagsNastyDB
	if type(theirs) == "table" and theirs.version == 1 then
		for key, value in pairs(theirs) do
			if type(key) == "string" and key:find("^lootKey") and not STAYS[key] then
				db[key] = Copy(value)
			end
		end
	end
	return db
end

-- True for a saved color: three numbers.
local function IsColor(c)
	return type(c) == "table" and type(c[1]) == "number" and type(c[2]) == "number" and type(c[3]) == "number"
end

-- Loads the saved settings, fills in what is missing and drops what a damaged file left in the wrong shape. A
-- table from an unknown format is set aside under `previous`.
function ns.InitDB()
	local db = LootScooperDB
	if type(db) ~= "table" then
		db = FromBagsNasty()
	elseif db.version ~= nil and db.version ~= ns.DB_VERSION then
		db = { previous = db }
	end
	db.version = ns.DB_VERSION
	for key, value in pairs(ns.DEFAULTS) do
		local off = key == "lootKeyBind" and db[key] == false -- no key
		if db[key] == nil or type(db[key]) ~= type(value) and not off
			or key:find("Color%d?$") and not IsColor(db[key]) then
			db[key] = Copy(value)
		end
	end
	for _, key in ipairs({ "lootKeyPoint", "lootKeyBackPoint" }) do
		local spot = db[key]
		if spot ~= nil and not (type(spot) == "table" and type(spot[1]) == "string" and tonumber(spot[3])) then
			db[key] = nil
		end
	end
	LootScooperDB = db
	ns.db = db
	return db
end

-- -------------------------------------------------------------------- events

-- ns.On(event, handler): handler(event, ...), errors kept by ns.Fault.
ns.On = Kit.NewEvents(function(text)
	ns.Fault(text)
end)

-- -------------------------------------------------------------------- commands

-- Every command, one line each, in the client's language.
function ns.Help()
	return {
		L["/scoop - open or close the settings"],
		L["/scoop reset - put the popup back at its first spot"],
	}
end

local COMMANDS = {
	[""] = function()
		ns.Settings.Toggle()
	end,
	reset = function()
		ns.LootKey.ResetSpot()
		ns.Print(L["The popup is back at its first spot."])
	end,
	welcome = function()
		ns.Welcome.Show()
	end,
	help = function()
		for _, line in ipairs(ns.Help()) do
			ns.Print(line)
		end
		if ns.lastError then
			ns.Print("|cff999999" .. ns.lastError .. "|r")
		end
	end,
	--@do-not-package@
	-- Test builds only.
	last = function()
		ns.LootKey.PreviewBack()
	end,
	fresh = function()
		ns.LootKey.Fresh()
		ns.db.welcomed = nil
		ns.Welcome.Setup()
	end,
	--@end-do-not-package@
}
ns.COMMANDS = COMMANDS

SLASH_LOOTSCOOPER1 = "/scoop"
SLASH_LOOTSCOOPER2 = "/lootscooper"
SlashCmdList.LOOTSCOOPER = function(text)
	if not ns.db then -- before login, or a client the addon does not start on
		return
	end
	local word = (type(text) == "string" and text or ""):lower():match("^%s*(%S*)")
	local ok, err = pcall(COMMANDS[word] or COMMANDS.help)
	if not ok then
		ns.Fault("command: " .. tostring(err))
	end
end

-- -------------------------------------------------------------------- login

ns.On("PLAYER_LOGIN", function()
	if Kit.IsBlocked() then
		return
	end
	ns.InitDB()
	for _, module in ipairs({ ns.LootKey, ns.Settings, ns.Welcome }) do
		local ok, err = pcall(module.Setup)
		if not ok then
			ns.Fault("setup: " .. tostring(err))
		end
	end
end)
