-- LootScooper test suite. Run from the repository root:  lua5.1 tests/run.lua
-- Exits non-zero when any test fails. The loot key's own tests are in tests/loot.lua, copied from BagsNasty.

package.path = "./tests/?.lua;" .. package.path
local Mock = require("mock")
Mock.root = "./"

-- Tests in loot.lua that are about BagsNasty around the loot key, not the loot key. By the start of the name.
local SKIP = {
	["loot key: a side mouse button or the wheel as the key"] = true, -- BagsNasty's waypoint key; ours is below
	["loot key: the marker's height on the page"] = true, -- its page has everything, ours are four; ours is below
	["/bn loot last"] = true,
	["settings: one Unlock at the bottom"] = true, -- with its loot rolls; ours is below
	["loot key: works in fights for who had the old default"] = true, -- its older saved settings
	["loot key: leaves corpses to HarvestMate"] = true, -- off beside HarvestMate there, on here; ours is below
	["loot key: on by default, off once another addon"] = true,
	["loot key: after six corpses a card"] = true, -- ours has its own first card
	["loot key: a test build can start over"] = true,
	["loot extras: quest mark, crown, kill streak"] = true, -- the quest mark needs its quests
	["settings: LootScooper turns off with a power button in the menu"] = true,
	["loot key: rests while the LootScooper addon"] = true,
	["settings: inside a built-in addon's pages the rest"] = true, -- its menu with PackYerBags and FullSend in it
	["loot marker: team colors"] = true, -- on its page; ours is below
	["loot popup: its settings page, the tiles"] = true,
	["loot key: settings left on by a crash"] = true, -- opens its page; ours is below
}

local passed, failed, skipped = 0, 0, 0

local function test(name, fn)
	for start in pairs(SKIP) do
		if name:sub(1, #start) == start then
			SKIP[start] = "seen"
			skipped = skipped + 1
			return
		end
	end
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL " .. name .. "\n     " .. tostring(err))
	end
end

local function eq(actual, expected, what)
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(what or "value", tostring(expected), tostring(actual)), 2)
	end
end

local function ok(value, what)
	if not value then
		error((what or "expected a true value"), 2)
	end
end

local function has(text, part, what)
	if type(text) ~= "string" or not text:find(part, 1, true) then
		error(("%s: %q not found in:\n%s"):format(what or "text", part, tostring(text)), 2)
	end
end

local function hasnt(text, part, what)
	if type(text) == "string" and text:find(part, 1, true) then
		error(("%s: %q should not appear"):format(what or "text", part), 2)
	end
end

-- ---------------------------------------------------------------- the loot key

local env = setmetatable({ Mock = Mock, test = test, eq = eq, ok = ok, has = has, hasnt = hasnt }, { __index = _G })
setfenv(assert(loadfile("tests/loot.lua")), env)()

-- ---------------------------------------------------------------- LootScooper itself

-- A dead creature with loot beside the player.
local function Corpse()
	return { dead = true, loot = true, name = "Ogre" }
end

-- A saved table of a player who has seen the first card.
local function Known(extra)
	local db = { version = 1, welcomed = true }
	for k, v in pairs(extra or {}) do
		db[k] = v
	end
	return db
end

-- The row of a page whose label is text.
local function Row(ns, page, text)
	for _, item in ipairs(ns.Settings.pages[page].items) do
		local label = item.frame and rawget(item.frame, "label")
		if label and label.text == text then
			return item
		end
	end
end

test("the TOC lists files that exist, and names the version, the settings and the CurseForge project", function()
	for _, file in ipairs(Mock.TocFiles()) do
		local f = io.open((file:gsub("\\", "/")), "r")
		ok(f, "missing file " .. file)
		f:close()
	end
	local toc = io.open("LootScooper.toc"):read("*a")
	has(toc, "\n## SavedVariables: LootScooperDB\n")
	has(toc, "\n## X-Curse-Project-ID: 1916736\n")
	has(toc, "## Interface: 16001")
	has(toc, "media\\badge_LS")
	ok(io.open("Libs/ForeverKit/media/badge_LS.tga"), "the icon")
end)

test("login: on, with F, nothing in chat and no error", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	eq(ns.lastError, nil)
	eq(ns.LootKey.IsOn(), true)
	eq(#Mock.chat, 0)
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET")
end)

test("saved settings: damaged ones go back, no key stays no key, an unknown format is set aside", function()
	local state = Mock.DefaultState()
	state.savedDB = Known({ lootKeyBind = false, lootKeyMark = 7, lootKey_beam_Color1 = { "red" }, lootKeyPoint = { 3 } })
	local ns = Mock.Login(state)
	eq(ns.db.lootKeyBind, false)
	eq(ns.db.lootKeyMark, ns.DEFAULTS.lootKeyMark)
	eq(ns.db.lootKey_beam_Color1[2], ns.DEFAULTS.lootKey_beam_Color1[2])
	ok(ns.db.lootKey_beam_Color1 ~= ns.DEFAULTS.lootKey_beam_Color1, "a copy")
	eq(ns.db.lootKeyPoint, nil)
	state = Mock.DefaultState()
	state.savedDB = { version = 99 }
	Mock.Login(state)
	eq(LootScooperDB.version, 1)
	eq(LootScooperDB.previous.version, 99)
end)

test("the first time it runs, the look and the key set up in BagsNasty come along", function()
	_G.BagsNastyDB = { version = 1, lootKeyBind = "G", lootKeyMark = "snow", lootKey_beam_Color1 = { 1, 0, 0 },
		lootKey = false, lootKeyKept = { autoInteract = "0" }, lootKeyTipSeen = true, wayKey = "X" }
	local ns = Mock.Login(Mock.DefaultState())
	eq(ns.db.lootKeyBind, "G")
	eq(ns.db.lootKeyMark, "snow")
	ok(ns.db.lootKey_beam_Color1 ~= BagsNastyDB.lootKey_beam_Color1, "a copy")
	eq(ns.db.lootKey_beam_Color1[1], 1)
	eq(ns.LootKey.IsOn(), true, "on, also when it was off there")
	eq(ns.db.wayKey, nil)
	eq(ns.db.welcomed, true, "no first card for who knows the key")
	local state = Mock.DefaultState()
	state.savedDB = Known({ lootKeyBind = "H" })
	eq(Mock.Login(state).db.lootKeyBind, "H", "only the first time")
	_G.BagsNastyDB = nil
end)

test("the first card: once, after the fight, names the key and opens the settings", function()
	_G.LootScooperWelcome = nil
	local state = Mock.DefaultState()
	state.combat = true
	local ns = Mock.Login(state)
	Mock.RunTimers()
	eq(ns.Welcome.Showing(), false, "not in a fight")
	state.combat = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	eq(ns.Welcome.Showing(), true)
	local card = _G.LootScooperWelcome
	eq(card.lines[1].text, "Kill something, press |cfff2c259F|r: you run over and loot it")
	card.links[1].scripts.OnClick(card.links[1])
	eq(ns.Welcome.Showing(), false)
	eq(ns.Settings.IsShown(), true)
	eq(ns.db.welcomed, true)
	eq(ns.db.lootKeyTipSeen, true, "and the loot key's own card stays away")
	state.savedDB = ns.db
	ns = Mock.Login(state)
	Mock.RunTimers()
	eq(ns.Welcome.Showing(), false, "only once")
end)

test("commands", function()
	local state = Mock.DefaultState()
	state.savedDB = Known()
	local ns = Mock.Login(state)
	eq(SLASH_LOOTSCOOPER1, "/scoop")
	SlashCmdList.LOOTSCOOPER("")
	eq(ns.Settings.IsShown(), true)
	SlashCmdList.LOOTSCOOPER("")
	eq(ns.Settings.IsShown(), false)
	SlashCmdList.LOOTSCOOPER("what is this")
	eq(#Mock.chat, #ns.Help())
	ns.db.lootKeyPoint = { "CENTER", "CENTER", 5, 5 }
	SlashCmdList.LOOTSCOOPER("RESET")
	eq(ns.db.lootKeyPoint, nil)
	SlashCmdList.LOOTSCOOPER("last")
	SlashCmdList.LOOTSCOOPER("fresh")
	eq(ns.lastError, nil)
end)

test("settings: every page opens, and Reset page works on each", function()
	local state = Mock.DefaultState()
	state.savedDB = Known()
	local ns = Mock.Login(state)
	for _, key in ipairs({ "lootkey", "marker", "popup", "sounds", "options", "help" }) do
		ns.Settings.Open(key)
		eq(ns.Settings.pages[key].scroll.shown, true, key)
		ok(#ns.Settings.pages[key].items > 0, key .. " has rows")
	end
	ns.db.lootKeyBind, ns.db.lootKeyMark = "G", "snow"
	ns.Settings.pages.marker:ResetToDefaults()
	eq(ns.db.lootKeyMark, ns.DEFAULTS.lootKeyMark)
	eq(ns.db.lootKeyBind, "G", "each page has its own")
	ns.Settings.pages.lootkey:ResetToDefaults()
	eq(ns.db.lootKeyBind, "F")
	eq(ns.lastError, nil)
end)

test("settings: the marker's page picks, sizes and colors", function()
	local state = Mock.DefaultState()
	state.savedDB = Known()
	local ns = Mock.Login(state)
	ns.Settings.Open("marker")
	local tiles
	for _, item in ipairs(ns.Settings.pages.marker.items) do
		tiles = tiles or item.tiles
	end
	eq(#tiles, #ns.LootPopup.MARKS)
	for i, def in ipairs(ns.LootPopup.MARKS) do
		tiles[i].scripts.OnClick(tiles[i])
		eq(ns.db.lootKeyMark, def[1])
	end
	ns.LootFun.Pick("beam")
	local team = Row(ns, "marker", "Team colors")
	team.set("greengold")
	eq(#ns.LootPopup.Colors("beam"), 2)
	eq(ns.LootFun.Extras and Row(ns, "marker", "Quest mark"), nil, "no quests here, no quest mark")
	local slider = Row(ns, "marker", "Adjust marker height") or Row(ns, "popup", "Adjust marker height")
	ok(slider, "the height")
end)

test("settings: any mouse button or the wheel can be the key, after a click on the picker", function()
	local state = Mock.DefaultState()
	state.savedDB = Known()
	local ns = Mock.Login(state)
	ns.Settings.Open("lootkey")
	local picker
	for _, f in ipairs(Mock.Frames()) do
		if f.scripts.OnMouseWheel and f.scripts.OnKeyDown and f.scripts.OnClick then
			picker = f
		end
	end
	picker.scripts.OnMouseWheel(picker, -1)
	eq(ns.db.lootKeyBind, "F")
	picker.scripts.OnClick(picker, "LeftButton")
	picker.scripts.OnClick(picker, "Button4")
	eq(ns.db.lootKeyBind, "BUTTON4")
end)

test("settings: Unlock shows the popup to drag, a right-click or a fight locks it", function()
	local state = Mock.DefaultState()
	state.savedDB = Known()
	local ns = Mock.Login(state)
	ns.Settings.Open("popup")
	local b = ns.Settings.frame.footerButtons[1]
	eq(b.label:GetText(), "Unlock")
	b.scripts.OnClick(b)
	eq(b.label:GetText(), "Lock")
	eq(_G.LootScooperLootKey.shown, true)
	_G.LootScooperLootKey.scripts.OnMouseUp(_G.LootScooperLootKey, "RightButton")
	eq(b.label:GetText(), "Unlock")
	b.scripts.OnClick(b)
	state.combat = true
	Mock.Fire("PLAYER_REGEN_DISABLED")
	eq(ns.LootKey.IsUnlocked(), false)
	eq(b.label:GetText(), "Unlock", "the button too")
	b.scripts.OnClick(b)
	eq(ns.LootKey.IsUnlocked(), false, "not in a fight")
end)

test("the power button and a right-click on the minimap button turn it off", function()
	local state = Mock.DefaultState()
	state.savedDB = Known()
	local ns = Mock.Login(state)
	local said
	_G.UIErrorsFrame = { AddMessage = function(_, text)
		said = text
	end }
	ns.Settings.Click("RightButton")
	eq(said, "LootScooper is off")
	eq(ns.LootKey.IsOn(), false)
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	eq(Mock.keys.F, nil)
	ns.Settings.Click("RightButton")
	eq(ns.LootKey.IsOn(), true)
	ns.Settings.Click("LeftButton")
	eq(ns.Settings.IsShown(), true)
	ns.db.minimapHide = true
	ns.Settings.UpdateMinimap()
	eq(ns.lastError, nil)
end)

test("beside BagsNasty its pages are in that menu, with one Unlock for both and no minimap button of its own", function()
	local state = Mock.DefaultState()
	state.savedDB = Known()
	_G.BagsNastyAPI = { HostsLootScooper = true }
	local ns = Mock.Login(state)
	eq(ns.Settings.minimap, nil)
	local Kit = LibStub("ForeverKit-1")
	local db, window, refreshed = {}, nil, 0
	local entry = Kit.SuiteEntry("LootScooper")
	Kit.RegisterSuite({ key = "BagsNasty", title = "BagsNasty", open = function() end, window = function()
		window = window or Kit.NewSettings({ name = "HostSettings", suite = "BagsNasty", db = function()
			return db
		end, defaults = {}, pages = { { group = "BagsNasty" }, { key = "a", label = "A", build = function() end } } })
		return window
	end, setUnlocked = function(on)
		entry.movable.SetUnlocked(on)
	end, refresh = function()
		refreshed = refreshed + 1
	end })
	ns.Settings.Open("marker")
	eq(window:IsShown(), true, "BagsNasty's window")
	eq(window.current, "LootScooper:marker")
	eq(ns.Settings.IsShown(), true)
	eq(window.pages["LootScooper:options"], nil, "no minimap page")
	ns.db.lootKeyMark = "snow"
	window.pages["LootScooper:marker"]:ResetToDefaults()
	eq(ns.db.lootKeyMark, ns.DEFAULTS.lootKeyMark, "Reset page reaches our settings")
	ns.LootKey.SetUnlocked(true)
	_G.LootScooperLootKey.scripts.OnMouseUp(_G.LootScooperLootKey, "RightButton")
	eq(ns.LootKey.IsUnlocked(), false)
	ns.LootKey.SetUnlocked(true)
	local before = refreshed
	state.combat = true
	Mock.Fire("PLAYER_REGEN_DISABLED")
	eq(ns.LootKey.IsUnlocked(), false)
	ok(refreshed > before, "a fight locks it, and its Unlock button follows")
	state.combat = false
	SlashCmdList.LOOTSCOOPER("")
	eq(window:IsShown(), false, "/scoop closes it")
	eq(ns.lastError, nil)
	_G.BagsNastyAPI = nil
end)

test("beside HarvestMate it is on, and loots in fights only", function()
	local state = Mock.DefaultState()
	state.savedDB = Known()
	state.loadedAddons = { HarvestMate = true }
	_G.HarvestMateDB = { opt = { enabled = true, nearby = true, gatherKey = true, lootCorpses = true } }
	local ns = Mock.Login(state)
	eq(ns.LootKey.IsOn(), true)
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	eq(Mock.keys.F, nil, "HarvestMate's")
	_G.HarvestMateDB = nil
end)

test("settings of the game left on by a crash go back at login", function()
	local state = Mock.DefaultState()
	state.cvars = { autoInteract = "1", autoLootDefault = "0", SoftTargetInteract = "3" }
	state.savedDB = Known({ lootKeyKept = { autoInteract = "0" }, lootKeyBind = false })
	Mock.Login(state)
	eq(state.cvars.autoInteract, "0")
end)

for start, seen in pairs(SKIP) do
	if seen ~= "seen" then
		print("FAIL nothing to skip any more: " .. start)
		failed = failed + 1
	end
end

print(("%d passed, %d failed, %d not run: about BagsNasty"):format(passed, failed, skipped))
if failed > 0 then
	os.exit(1)
end
