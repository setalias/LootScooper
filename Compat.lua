-- Compat: what the loot key asks of the addon around it. In BagsNasty these are parts of larger files.

local _, ns = ...
local Kit = LibStub("ForeverKit-1")

local Compat = {}
ns.Compat = Compat

-- Free slots in a bag and the kind of bag (0: an ordinary one); nil when unknown.
function Compat.FreeSlots(bag)
	local fn = C_Container and C_Container.GetContainerNumFreeSlots
	if type(fn) ~= "function" then
		return nil, nil
	end
	local ok, free, family = pcall(fn, bag)
	if not ok then
		return nil, nil
	end
	return Kit.Number(free), Kit.Number(family)
end

-- True when an addon is loaded.
function Compat.IsAddOnLoaded(name)
	local fn = C_AddOns and C_AddOns.IsAddOnLoaded
	if type(fn) ~= "function" then
		return false
	end
	local ok, loaded = pcall(fn, name)
	return ok and Kit.Known(loaded) == true
end

-- This character's name with its realm, or on Forever its surname. nil when unknown.
function Compat.CharacterKey()
	local name = Kit.String(UnitName("player"))
	if not name or name == "Unknown" then
		return nil
	end
	local realm = Kit.String(type(GetRealmName) == "function" and GetRealmName() or nil)
	if not realm and type(UnitFullName) == "function" then
		local _, surname = UnitFullName("player")
		surname = Kit.String(surname)
		realm = surname ~= "" and surname or nil
	end
	return name .. "-" .. (realm or "?")
end

-- Quests are BagsNasty's: without them there is no quest mark, and its setting is not shown.
ns.QuestData = {}

-- True beside BagsNasty. Versions of it from before LootScooper still have their own loot key on, and that one
-- is no reason for ours to step back (Watch in LootKey.lua).
function ns.LootOurs()
	return Compat.IsAddOnLoaded("BagsNasty")
end
