-- The loot key's tests, copied from BagsNasty by tools/sync-from-bagsnasty.sh. Run by tests/run.lua.
-- ---------------------------------------------------------------- loot key

-- A corpse with loot beside you.
local function Corpse(extra)
	local u = { dead = true, loot = true, near = true, hostile = true, name = "Gnoll" }
	for k, v in pairs(extra or {}) do
		u[k] = v
	end
	return u
end

-- One of the loot key's pages in the menu, where they are a guest's (LootScooper) or, in LootScooper's own, not.
local function LootTab(ns, page)
	return ns.Settings.pages["LootScooper:" .. page] or ns.Settings.pages[page]
end

-- Logged in with the loot key on. state is the mock's state.
local function LootKeyOn(state)
	local ns = Mock.Login(state)
	ns.db.lootKey = true
	ns.db.lootKeyCombat, ns.db.lootKeyWait = "on", "off"
	ns.LootKey.Apply()
	return ns
end

-- Into a fight: the event first, then the lockdown, then the secure side wakes up.
local function Fight(state, ns)
	Mock.Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	Mock.Drive()
	ns.LootKey.Poll()
end

test("loot key: turned off, touches no key and no game setting", function()
	local state = Mock.DefaultState()
	state.units = { softinteract = Corpse() }
	state.savedDB = { version = 1, lootKey = false }
	local ns = Mock.Login(state)
	ns.LootKey.Poll()
	Fight(state, ns)
	eq(next(Mock.keys), nil, "no key")
	eq(state.cvars.SoftTargetInteract, "1", "Interact Key option untouched")
	eq(state.cvars.autoInteract, "0", "click-to-move untouched")
end)

test("loot key: lent beside a corpse with loot, given back after", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	eq(state.cvars.SoftTargetInteract, "3", "Interact Key option on")
	state.now = 100
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	state.now = 101
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET")
	eq(state.cvars.autoInteract, "1", "walks")
	eq(state.cvars.autoLootDefault, "1", "auto loot")
	eq(_G.LootScooperLootKey.shown, true, "popup")
	state.units.softinteract.loot = false
	ns.LootKey.Poll()
	eq(Mock.keys.F, nil, "looted: the key is the player's")
	eq(state.cvars.autoInteract, "0", "click-to-move back")
	eq(state.cvars.autoLootDefault, "0", "auto loot back")
	ns.db.lootKey = false
	ns.LootKey.Apply()
	eq(state.cvars.SoftTargetInteract, "1", "Interact Key option back")
end)

test("loot key: quest objects and chests, only when turned on", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local quest = { object = true, near = true, name = "Crate", cursor = "Cursor Crosshair_questinteract_64" }
	local function F(wanted, what)
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	state.units.softinteract = quest
	F(nil, "off by default")
	ns.db.lootKeyObjects = true
	F("INTERACTTARGET", "a quest object")
	eq(state.cvars.autoInteract, "1", "walks")
	state.units.target = { hostile = true, name = "Ogre" }
	F(nil, "the game would go to the target")
	state.units.anyinteract = quest
	F("INTERACTTARGET", "the game would go to the object")
	state.units.target, state.units.anyinteract = nil, nil
	state.channel = "Fishing"
	F(nil, "a fishing bobber may be one")
	state.channel = nil

	for cursor, wanted in pairs({ ["cursor_lootall_32"] = "INTERACTTARGET", ["cursor_unablelootall_32"] = false,
		["cursor_gatherherbs_32"] = false, ["cursor_mine_32"] = false, ["cursor_mail_32"] = false,
		["cursor_interact_32"] = false }) do
		state.units.softinteract = { object = true, near = true, cursor = cursor }
		F(wanted or nil, cursor)
	end
	-- HarvestMate, with its key on chests but not on corpses.
	local loaded = ns.Compat.IsAddOnLoaded
	ns.Compat.IsAddOnLoaded = function(name)
		return name == "HarvestMate"
	end
	_G.HarvestMateDB = { opt = { enabled = true, nearby = true, gatherKey = true, chests = true } }
	state.units.softinteract = { object = true, near = true, cursor = "cursor_lootall_32" }
	F(nil, "HarvestMate has the chests")
	state.units.softinteract = quest
	F("INTERACTTARGET", "but not quest objects")
	_G.HarvestMateDB, ns.Compat.IsAddOnLoaded = nil, loaded
	state.units.softinteract = { object = true, near = false, cursor = "cursor_unablequestinteract_32" }
	F("INTERACTTARGET", "out of reach: it walks up")
	state.units.softinteract = { object = true, near = true, cursor = Mock.SECRET }
	F(nil, "hidden by the game")
	eq(ns.db.lootKeyCount, 0, "no corpse counted")
	state.units.softinteract = quest
	F("INTERACTTARGET", "again")
	Fight(state, ns)
	F(nil, "not in combat")
end)

test("loot key: a side mouse button or the wheel as the key", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local WP = ns.Waypoint
	eq(WP.MouseCombo("Button4"), "BUTTON4")
	eq(WP.MouseCombo("MiddleButton"), "BUTTON3")
	eq(WP.MouseCombo("LeftButton"), nil, "never the left button")
	eq(WP.MouseCombo("RightButton"), nil, "nor the right one")
	eq(WP.MouseCombo(1), "MOUSEWHEELUP")
	eq(WP.MouseCombo(-1), "MOUSEWHEELDOWN")
	eq(WP.ClickCombo("Button4"), nil, "the waypoint key stays as it was")
	eq(WP.Label("SHIFT-BUTTON4"), "Shift + Mouse 4")
	eq(WP.Label("MOUSEWHEELUP"), "Wheel up")
	eq(ns.LootKey.Spare("MOUSEWHEELUP", function(key)
		return key == "MOUSEWHEELUP" and "CAMERAZOOMIN" or ""
	end), nil, "zooming is not moved")
	-- The picker on the page: each button and the wheel only count after a click on it.
	SlashCmdList.LOOTSCOOPER("loot")
	local picker
	for _, f in ipairs(Mock.Frames()) do
		if f.scripts.OnMouseWheel and f.scripts.OnKeyDown and f.scripts.OnClick then
			picker = f
		end
	end
	ok(picker, "the picker")
	picker.scripts.OnMouseWheel(picker, -1)
	eq(ns.db.lootKeyBind, "F", "scrolling past it changes nothing")
	picker.scripts.OnClick(picker, "LeftButton")
	picker.scripts.OnMouseWheel(picker, -1)
	eq(ns.db.lootKeyBind, "MOUSEWHEELDOWN")
	picker.scripts.OnClick(picker, "LeftButton")
	picker.scripts.OnClick(picker, "Button4")
	eq(ns.db.lootKeyBind, "BUTTON4")
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	eq(Mock.keys.BUTTON4, "INTERACTTARGET")
	eq(Mock.keys.F, nil)
end)

test("loot key: which bodies count", function()
	local secret = Mock.SECRET
	for name, case in pairs({
		["straight ahead"] = { Corpse(), "INTERACTTARGET" },
		["a little to the side"] = { Corpse({ aside = true }), "INTERACTTARGET" },
		["too far to loot from here: it walks up"] = { Corpse({ near = false }), "INTERACTTARGET" },
		["only the second question says there is loot"] = { Corpse({ loot = false, canLoot = true }), "INTERACTTARGET" },
		["the first answer is hidden, the second is not"] = { Corpse({ loot = secret, canLoot = true }), "INTERACTTARGET" },
		["a friendly creature that died"] = { Corpse({ hostile = false }), "INTERACTTARGET" },
		["a name the game hides"] = { Corpse({ name = secret }), "INTERACTTARGET" },
		["empty"] = { Corpse({ loot = false }) },
		["whether it is dead is hidden"] = { Corpse({ dead = secret }) },
		["alive"] = { Corpse({ dead = false }) },
		["a player's body"] = { Corpse({ player = true }) },
	}) do
		local state = Mock.DefaultState()
		LootKeyOn(state)
		state.units.softinteract = case[1]
		_G.LootScooperLootKey = nil
		local ns = Mock.Login(state)
		ns.LootKey.Poll()
		eq(Mock.keys.F, case[2], name)
	end
end)

test("loot key: a body beside another target, and after the first one is looted", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local function F(target, soft, wanted, what)
		state.units.target, state.units.softinteract = target, soft
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	F(Corpse(), nil, "INTERACTTARGET", "the body you have targeted, not the one the game picks")
	F(Corpse({ loot = false }), Corpse(), "INTERACTTARGET", "an empty body targeted, a full one beside it")
	F(Corpse({ near = false }), Corpse(), "INTERACTTARGET", "a far body targeted, a near one beside it")
	F({ name = "Ann" }, Corpse(), "INTERACTTARGET", "a friend targeted")
	F({ hostile = true, name = "Ogre" }, Corpse(), "CLICK LootScooperLootPick", "a living enemy targeted: the body first")
	F(nil, Corpse({ loot = false }), nil, "looted")
	F(nil, Corpse({ name = "Second" }), "INTERACTTARGET", "the next body")
end)

test("loot key: the game's wide look around is borrowed, given back, and taken again after a fight", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	eq(state.cvars.SoftTargetInteractArc, "2")
	eq(ns.db.lootKeyKept.SoftTargetInteractArc, "0", "remembered")
	eq(state.cvars.SoftTargetInteractRange, "30", "farther than the game's 10 yards")
	Fight(state, ns)
	state.cvars.SoftTargetInteractArc = "1" -- a fishing addon put back what it remembered
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	eq(state.cvars.SoftTargetInteractArc, "2")
	eq(ns.db.lootKeyKept.SoftTargetInteractArc, "0", "still the player's own")
	ns.LootKey.Choose(false)
	eq(state.cvars.SoftTargetInteractArc, "0", "given back")
	ns.LootKey.Choose(true)
	Mock.Fire("PLAYER_LOGOUT")
	eq(state.cvars.SoftTargetInteractArc, "0")
	eq(state.cvars.SoftTargetInteractRange, "10.000000")
	state = Mock.DefaultState()
	state.cvars = { SoftTargetInteract = "3", SoftTargetInteractArc = "2", SoftTargetInteractRange = "60" }
	ns = LootKeyOn(state)
	eq(next(ns.db.lootKeyKept), nil, "already so: nothing to give back")
	ns.LootKey.Choose(false)
	eq(state.cvars.SoftTargetInteractArc, "2")
end)

test("loot key: a full body beside you while the game has targeted the next enemy", function()
	-- From the log of 2026-12-29: the enemy died, the game targeted another one, the fight ended.
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", false)
	local body, ogre = Corpse(), { hostile = true, name = "Ogre" }
	local function F(wanted, what)
		Mock.Drive()
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	for _, fight in ipairs({ false, true }) do
		local where = fight and " in combat" or " out of combat"
		state.units = { target = ogre, softinteract = body, anyinteract = ogre }
		if fight then
			Fight(state, ns)
		end
		F("CLICK LootScooperLootPick", "the game's own key would go to the enemy" .. where)
		state.units.anyinteract = body
		F("INTERACTTARGET", "it would go to the body: one press" .. where)
		eq(state.cvars.autoInteract, "1")
		state.units.anyinteract, state.units.mouseover = ogre, body
		F("INTERACTMOUSEOVER", "the mouse is on the body: one press" .. where)
		eq(state.cvars.autoInteract, "1")
		state.units.softinteract = nil
		F("INTERACTMOUSEOVER", "even if the game does not point at it" .. where)
		state.units.target = nil
		F("INTERACTMOUSEOVER", "nor anything targeted" .. where)
		state.units.mouseover = nil
		F(nil, "nothing there" .. where)
	end
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	state.units = { target = ogre, softinteract = body, anyinteract = ogre }
	F("CLICK LootScooperLootPick")
	Mock.Click("LootScooperLootPick")
	F("INTERACTTARGET", "the second press")
	state.units = {}
	F(nil, "the ogre is gone: no offer to bring it back")
end)

test("loot key: out of combat one press loots the body, whoever is targeted, then offers the target back", function()
	local state = Mock.DefaultState()
	state.now, state.padBar = 100, "safe"
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", false)
	local function F(wanted, what)
		state.now = state.now + 0.05
		Mock.Drive()
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	local ogre = { hostile = true, name = "Ogre", id = "Creature-ogre" }
	local body, second = Corpse({ near = false, id = "Creature-1" }), Corpse({ id = "Creature-2" })
	state.lastEnemy = ogre
	state.units = { target = ogre, softinteract = body, anyinteract = ogre, nameplate3 = ogre }
	F("CLICK LootScooperLootSwap")
	eq(state.cvars.autoInteract, "1", "runs there")
	Mock.Click("LootScooperLootSwap")
	eq(state.units.target, body, "targeted")
	eq(Mock.interacted, body, "and looted by the same press")
	F("INTERACTTARGET", "a second press does the same")
	Mock.Fire("LOOT_OPENED")
	F("INTERACTTARGET")
	state.units = { softinteract = second, nameplate3 = ogre }
	Mock.Fire("LOOT_CLOSED")
	F("INTERACTTARGET", "the next body goes first")
	state.units.target = second
	F("INTERACTTARGET")
	Mock.Fire("LOOT_OPENED")
	state.units = { nameplate3 = ogre }
	Mock.Fire("LOOT_CLOSED")
	F("CLICK LootScooperLootBack", "then the target from before")
	Mock.Click("LootScooperLootBack")
	eq(state.units.target, ogre)
	state.now = state.now + 3
	F(nil, "the player's key again")
	-- The game points at something alive by the time of the press.
	state.units.softinteract = body
	F("CLICK LootScooperLootSwap")
	state.units.softinteract = { name = "Vendor" }
	Mock.Click("LootScooperLootSwap")
	eq(Mock.interacted, nil, "nothing happens")
	eq(state.units.target, ogre)
	state.units.softinteract = body
	Fight(state, ns)
	F("CLICK LootScooperLootSwap", "in combat too, with press twice off")
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	F("CLICK LootScooperLootSwap")
	state.binds = { F = "ACTIONBUTTON1" }
	ns.LootKey.Apply()
	Mock.keys = {}
	F(nil, "a spell on the key stays the player's")
	state.binds = nil
	ns.LootKey.Apply()
	F("CLICK LootScooperLootSwap")
	ns.db.lootKeyPast = false
	F(nil, "turned off")
	ns.db.lootKeyPast = true
	Mock.Fire("ADDON_ACTION_BLOCKED", "Other", "InteractUnit()")
	F("CLICK LootScooperLootSwap", "another addon's trouble")
	Mock.Fire("ADDON_ACTION_BLOCKED", "LootScooper", "InteractUnit()")
	F("CLICK LootScooperLootPick", "the game refused it: two presses")
end)

test("loot key: two presses where the game's button was changed by an addon", function()
	local state = Mock.DefaultState()
	state.padBar = "changed"
	local ns = LootKeyOn(state)
	state.units = { target = { hostile = true, name = "Ogre" }, softinteract = Corpse() }
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK LootScooperLootPick")
end)

test("loot key: the last kill behind you, one press, also with the next enemy targeted", function()
	for _, next in ipairs({ false, { hostile = true, name = "Ogre", id = "Creature-ogre" } }) do
		local state = Mock.DefaultState()
		state.now, state.padBar, state.spot = 100, "safe", { 0, 0 }
		local ns = LootKeyOn(state)
		local where = next and " (enemy)" or " (nothing targeted)"
		local function F(wanted, what)
			ns.LootKey.Poll()
			eq(Mock.keys.F, wanted, what .. where)
		end
		state.units.target = { hostile = true, name = "Boar", id = "Creature-9" }
		F(nil, "alive")
		state.units.target, state.fallen = next or nil, { ["Creature-9"] = true }
		F(nil, "just died")
		state.now, state.spot = 101, { 25, 0 }
		F("CLICK LootScooperLootFetch", "25 yards off")
		ns.db.lootKeyRange = 20
		F(nil, "farther than the player's range")
		state.spot = { 12, 12 }
		F("CLICK LootScooperLootFetch", "within it")
		state.units.softinteract = { name = "Vendor", near = true }
		F("CLICK LootScooperLootFetch", "someone beside you")
		state.lastEnemy = Corpse({ id = "Creature-9" })
		Mock.Click("LootScooperLootFetch")
		eq(Mock.interacted, nil, "the button would go to them: two presses" .. where)
		state.units.softinteract, state.units.target = nil, next or nil
		F("CLICK LootScooperLootFetch", "alone")
		Mock.Click("LootScooperLootFetch")
		eq(Mock.interacted, state.lastEnemy, "one press" .. where)
	end
end)

test("loot key: how far away a body may be", function()
	local state = Mock.DefaultState()
	state.cvars = { SoftTargetInteract = "1", SoftTargetInteractArc = "0", SoftTargetInteractRange = "60.000000" }
	local ns = LootKeyOn(state)
	local function Range(yards, wanted, what)
		ns.db.lootKeyRange = yards
		ns.LootKey.Apply()
		eq(tonumber(state.cvars.SoftTargetInteractRange), wanted, what)
	end
	Range(30, 60, "a larger one from elsewhere stays")
	Range(12, 12, "the player's choice")
	Range(3, 10, "never under 10")
	Range(30, 60, "back")
	Range(15, 15)
	Mock.Fire("PLAYER_LOGOUT")
	eq(tonumber(state.cvars.SoftTargetInteractRange), 60, "given back")
end)

test("loot key: a kill the game can't point at (behind you): press once to target it, again to loot it", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local function F(wanted, what)
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	local ogre = { hostile = true, name = "Ogre", id = "Creature-9" }
	state.units.target = ogre
	F(nil, "alive")
	state.units.target, state.fallen = nil, { ["Creature-9"] = true }
	F(nil, "it just died: the game may still find it")
	state.now = 101
	F("CLICK LootScooperLootFetch", "nothing found: offered")
	state.units.softinteract = Corpse()
	F("INTERACTTARGET", "a body the game does point at goes first")
	state.units.softinteract = nil
	state.units.target = { name = "Ann", id = "Player-1" }
	F(nil, "a friend targeted")
	state.units.target = nil
	F(nil, "the game's last target is no longer that kill")
	state.units.target = ogre
	F(nil)
	state.units.target, state.now = nil, 102
	F("CLICK LootScooperLootFetch")
	state.lastEnemy = Corpse({ near = false, id = "Creature-9" })
	Mock.Click("LootScooperLootFetch")
	F("INTERACTTARGET", "targeted now, however far: the next press walks up and loots")
	eq(state.cvars.autoInteract, "1", "walks")
	state.units.target.loot, state.fallen = false, {}
	F(nil, "looted")
	state.units.target = nil
	F(nil, "done")
	state.units.target, state.fallen = ogre, { ["Creature-9"] = true }
	F(nil)
	state.units.target, state.now = nil, 104
	Fight(state, ns)
	eq(Mock.keys.F, nil, "not in a fight")
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	F("CLICK LootScooperLootFetch", "after it")
	state.now = 140
	F(nil, "given up")
end)

test("loot key: the popup stands on the corpse's nameplate, or at its own spot without one", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local plate = CreateFrame("Frame")
	plate:Show()
	plate.IsVisible = function()
		return true
	end
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	eq(state.cvars.SoftTargetNameplateInteract, "1", "nameplate asked for")
	eq(_G.LootScooperLootKey.shown, false, "waits for it")
	eq(Mock.keys.F, "INTERACTTARGET", "the key does not wait")
	state.plates = { softinteract = plate }
	ns.LootKey.Poll()
	eq(_G.LootScooperLootKey.shown, true)
	eq(_G.LootScooperLootKey.anchors[1][2], plate, "on the corpse")
	Fight(state, ns)
	eq(state.cvars.SoftTargetNameplateInteract, "1", "stays on for the fight")
	ns.LootKey.Poll()
	eq(_G.LootScooperLootKey.anchors[1][2], plate, "in the fight too")
	state.plates = nil
	ns.LootKey.Poll()
	state.now = 101
	ns.LootKey.Poll()
	eq(_G.LootScooperLootKey.anchors[1][2], _G.UIParent, "no nameplate: its own spot")
	state.combat = false
	Mock.Drive()
	state.units.softinteract = nil
	Mock.Fire("PLAYER_REGEN_ENABLED")
	eq(state.cvars.SoftTargetNameplateInteract, "1", "stays a moment for the last kill")
	state.now = 105
	ns.LootKey.Poll()
	eq(state.cvars.SoftTargetNameplateInteract, "0", "put back")
end)

test("loot key: the marker never stands on a living target while the last kill behind you has loot", function()
	local state = Mock.DefaultState()
	state.now, state.padBar, state.spot = 100, "safe", { 0, 0 }
	local ns = LootKeyOn(state)
	local plate = CreateFrame("Frame")
	plate:Show()
	plate.IsVisible = function()
		return true
	end
	state.units.target = { hostile = true, name = "Boar", id = "Creature-9" }
	ns.LootKey.Poll()
	state.units.target = { hostile = true, name = "Ogre", id = "Creature-ogre" }
	state.fallen, state.plates = { ["Creature-9"] = true }, { target = plate }
	for now = 101, 102 do
		state.now = now
		ns.LootKey.Poll()
	end
	eq(Mock.keys.F, "CLICK LootScooperLootFetch", "the key still loots the last kill")
	eq(_G.LootScooperLootKey.shown, true, "and the popup says so")
	eq(_G.LootScooperLootKey.anchors[1][2], _G.UIParent, "at its own spot")
	eq(_G.LootScooperLootKey.mark.shown, false, "without the marker")
end)

test("loot key: moving the marker or the popup never stretches the marker", function()
	local ns = Mock.Login(Mock.DefaultState())
	local p = ns.LootPopup.New(_G.UIParent)
	local function Mark(style, reach)
		ns.db.lootKeyMark = style
		ns.LootPopup.Paint(p, "Gnoll", "Loot", "", reach, 1)
		return p.mark.high, p.mark.anchors[1][5]
	end
	for _, style in ipairs({ "fireflies", "snow", "aurora", "beam" }) do
		local high, foot = Mark(style, 60)
		local other, lower = Mark(style, 280)
		eq(high, other, style .. ": same height")
		eq(foot, -60, style)
		eq(lower, -280, style .. ": moved down")
	end
	local short, long = Mark("line", 60), Mark("line", 280)
	eq(long - short, 220, "the line goes up to the popup")
end)

test("loot key: each marker keeps its own height", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.db.lootKeySeason = false
	for mark, drop in pairs({ snow = 55, beam = 160, aurora = 0, fireflies = 110 }) do
		ns.db.lootKeyMark = mark
		eq(ns.LootKey.Drop(), drop, mark)
	end
	for _, def in ipairs(ns.LootPopup.MARKS) do
		eq(type(ns.DEFAULTS["lootKey_" .. def[1] .. "_Drop"]), def[1] == "none" and "nil" or "number", def[1])
	end
	ns.db.lootKey_snow_Drop, ns.db.lootKeyMark = 80, "snow"
	eq(ns.LootKey.Drop(), 80)
	ns.db.lootKeyMark = "none"
	eq(ns.LootKey.Drop(), 0)
end)

test("loot key: the marker's height on the page goes up as it goes up on the corpse", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.db.lootKeySeason, ns.db.lootKeyMark = false, "snow"
	ns.Options.Open("marker")
	local slider
	for _, item in ipairs(LootTab(ns, "marker").items) do
		local label = rawget(item, "slider") and item.frame.label
		if label and label:GetText() == "Adjust marker height" then
			slider = item.slider
		end
	end
	ok(slider, "on the page")
	slider.scripts.OnValueChanged(slider, 105)
	eq(ns.LootKey.Drop(), 55, "snow as it comes")
	slider.scripts.OnValueChanged(slider, 0)
	eq(ns.LootKey.Drop(), ns.LootKey.GROUND, "on the ground")
	eq(ns.db.lootKey_beam_Drop, ns.DEFAULTS.lootKey_beam_Drop, "the others stay")
end)

test("loot key: a corpse the first question says nothing about still counts", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	state.units.softinteract = Corpse({ loot = false, canLoot = true })
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET")
end)

test("loot key: works in a fight through the secure side", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", true)
	Fight(state, ns)
	eq(Mock.keys.F, nil, "nothing near")
	state.units.softinteract = Corpse()
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK LootScooperLootPick", "press twice")
	eq(state.cvars.autoInteract, "0", "stays put")
	Mock.Click("LootScooperLootPick")
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET", "the second press loots")
	eq(state.cvars.autoInteract, "1", "walks in combat")
	state.units.target = { hostile = true, name = "Ogre" }
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK LootScooperLootPick", "a living enemy targeted: press twice")
	eq(state.cvars.autoInteract, "0", "click-to-move back")
	state.units.target = Corpse()
	state.units.softinteract = nil
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK LootScooperLootWait", "the target just killed: the first press only counts")
	Mock.Click("LootScooperLootWait")
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET", "the second loots it")
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET", "carries on after the fight")
end)

test("loot key: no wait between the kill and the key", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local manager = _G.SecureStateDriverManager
	eq(manager:GetAttribute("updatetime"), 0.05, "the game looks more often")
	eq(Mock.driverEvents.UNIT_HEALTH, "target", "and at once when the target dies")
	eq(Mock.driverEvents.PLAYER_SOFT_INTERACT_CHANGED, true, "or a corpse is closest")
	-- Out of a fight: the very next frame. The nameplate comes a frame after it is asked for.
	local plate = CreateFrame("Frame")
	plate.IsVisible = function()
		return true
	end
	state.plates = { softinteract = plate }
	state.units.softinteract = Corpse()
	ns.LootKey.Tick(0.01)
	eq(Mock.keys.F, "INTERACTTARGET", "next frame")
	ns.LootKey.Tick(0.01)
	eq(_G.LootScooperLootKey.shown, true, "popup with its nameplate")
	state.units.softinteract = nil
	ns.LootKey.Tick(0.01)
	-- The kill that ends the fight: the key is there with the event, before any frame.
	Fight(state, ns)
	state.units.softinteract = Corpse()
	state.combat = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	eq(Mock.keys.F, "INTERACTTARGET", "with the event")
	ns.db.lootKeyCombat = "off"
	ns.LootKey.Apply()
	eq(manager:GetAttribute("updatetime"), 0.2, "back to the game's own pace")
	eq(next(Mock.driverEvents), nil, "nothing left behind")
end)

test("loot key: walks to the corpse in combat too, and combat can be turned off", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", false)
	state.units.softinteract = Corpse()
	Fight(state, ns)
	eq(Mock.keys.F, "INTERACTTARGET")
	eq(state.cvars.autoInteract, "1", "walks there")
	state.combat = false
	Mock.Drive()
	ns.db.lootKeyCombat = "off"
	Mock.Fire("PLAYER_REGEN_ENABLED")
	Fight(state, ns)
	eq(Mock.keys.F, nil, "not in combat")
end)

test("loot key: press twice with a living enemy targeted, unless turned off", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	eq(ns.LootKey.Wants("lootKeyTwice"), false, "off by default")
	state.units = { softinteract = Corpse(), target = { hostile = true, name = "Ogre" } }
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK LootScooperLootPick", "out of combat always")
	Fight(state, ns)
	eq(Mock.keys.F, "CLICK LootScooperLootPick", "off, but the game's button can't be used")
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	ns.db.lootKeyTwice = "on"
	ns.LootKey.Apply()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK LootScooperLootPick", "out of combat")
	Fight(state, ns)
	eq(Mock.keys.F, "CLICK LootScooperLootPick", "in combat")
	eq(_G.LootScooperLootPick:GetAttribute("unit"), "softinteract")
	Mock.Click("LootScooperLootPick")
	Mock.Drive()
	eq(Mock.keys.F, "INTERACTTARGET", "the second press loots")
end)

-- A living enemy, a corpse beside it: press, press, and the target is the corpse, then looted.
-- another: one more corpse is near.
local function PressTwice(state, Step, another)
	local ogre = { hostile = true, name = "Ogre", id = "Creature-ogre" }
	state.lastEnemy = ogre
	state.units = { softinteract = Corpse(), target = ogre, nameplate3 = ogre }
	Step()
	eq(Mock.keys.F, "CLICK LootScooperLootPick")
	Mock.Click("LootScooperLootPick")
	Step()
	eq(Mock.keys.F, "INTERACTTARGET", "the second press loots")
	Mock.Fire("LOOT_OPENED")
	Step()
	state.units = { softinteract = another and Corpse() or nil, nameplate3 = ogre } -- looted: the game lets go of the corpse
	Step()
	eq(Mock.keys.F, another and not state.combat and "INTERACTTARGET" or "CLICK LootScooperLootBack",
		"the third brings the enemy back, out of a fight after the other corpse")
	return ogre
end

test("/bn loot last (test builds): shows Target last for five seconds, not the settings", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local hint, opened, NewHint = nil, 0, ns.LootPopup.NewHint
	ns.LootPopup.NewHint = function(parent)
		hint = NewHint(parent)
		return hint
	end
	ns.Options.Open = function()
		opened = opened + 1
	end
	SlashCmdList.LOOTSCOOPER("loot last")
	ns.LootKey.Poll()
	eq(opened, 0, "the settings stay closed")
	ok(hint and hint:IsShown(), "the popup is up")
	state.now = 106
	ns.LootKey.Poll()
	ok(not hint:IsShown(), "and gone after five seconds")
end)

test("loot key: a third press brings the last target back, for a moment, in a fight and out of one", function()
	for _, fight in ipairs({ true, false }) do
		local state = Mock.DefaultState()
		state.now = 100
		local ns = LootKeyOn(state)
		local where = fight and " (fight)" or " (no fight)"
		ns.LootKey.ChooseWants("lootKeyTwice", true)
		ns.db.lootKeyLook = "none" -- it shows without the F Loot popup too
		local hint, NewHint = nil, ns.LootPopup.NewHint
		ns.LootPopup.NewHint = function(parent)
			hint = NewHint(parent)
			return hint
		end
		local function Step(times)
			for _ = 1, times or 1 do
				state.now = state.now + 0.05
				if fight then
					Mock.Drive()
				end
				ns.LootKey.Poll()
			end
		end
		if fight then
			Fight(state, ns)
		end
		local ogre = PressTwice(state, Step)
		Step(20)
		eq(hint, nil, "not while the loot window is up" .. where)
		Mock.Fire("LOOT_CLOSED")
		Step()
		eq(hint.shown, true, "the time starts now" .. where)
		Step(46)
		eq(hint.shown, true, "more than two seconds later" .. where)
		Mock.Click("LootScooperLootBack")
		eq(state.units.target, ogre)
		Step()
		eq(hint.shown, false, "the enemy is back" .. where)
		eq(Mock.keys.F ~= "CLICK LootScooperLootPick", true)
		state.units.softinteract = Corpse()
		Step()
		eq(Mock.keys.F, "CLICK LootScooperLootPick", "and it starts over" .. where)
		-- Not pressed, and another corpse is near: the key is that one's after two and a half.
		PressTwice(state, Step, true)
		Mock.Fire("LOOT_CLOSED")
		Step(20)
		eq(Mock.keys.F, fight and "CLICK LootScooperLootBack" or "INTERACTTARGET", "a second" .. where)
		Step(70)
		eq(Mock.keys.F, fight and "CLICK LootScooperLootPick" or "INTERACTTARGET", "the next corpse" .. where)
		eq(hint.shown, false)
		-- The game targets the attacker by itself: a third press must not be Assist Target.
		PressTwice(state, Step)
		Mock.Fire("LOOT_CLOSED")
		state.units.target = { hostile = true, name = "Other ogre", id = "Creature-other" }
		Step(4)
		eq(Mock.keys.F, "CLICK LootScooperLootBack", "held" .. where)
		eq(hint.shown, true, "not the enemy from before" .. where)
		Mock.Click("LootScooperLootBack")
		eq(state.units.target.name, "Other ogre", "and it does nothing" .. where)
		Step(90)
		eq(Mock.keys.F, nil, "the player's again" .. where)
		eq(hint.shown, false)
	end
end)

test("loot key: pressing it quickly never offers a last target when no enemy is there", function()
	for _, fight in ipairs({ true, false }) do
		local state = Mock.DefaultState()
		state.now = 100
		local ns = LootKeyOn(state)
		ns.LootKey.ChooseWants("lootKeyTwice", true)
		local hint, NewHint = nil, ns.LootPopup.NewHint
		ns.LootPopup.NewHint = function(parent)
			hint = NewHint(parent)
			return hint
		end
		local where = fight and "fight" or "no fight"
		local function Step(times)
			for _ = 1, times or 1 do
				state.now = state.now + 0.05
				if fight then
					Mock.Drive()
				end
				ns.LootKey.Poll()
				eq(hint and hint.shown or false, false, where)
			end
		end
		if fight then
			Fight(state, ns)
		end
		-- Nothing was targeted.
		state.units = { softinteract = Corpse() }
		Step()
		state.units.target = state.units.softinteract
		Step()
		Mock.Fire("LOOT_OPENED")
		Step()
		state.units = {}
		Mock.Fire("LOOT_CLOSED")
		Step(110)
		-- In a fight: the enemy from before is gone when the loot window closes.
		local ogre = { hostile = true, name = "Ogre", id = "Creature-ogre" }
		if fight then
			state.units = { softinteract = Corpse(), target = ogre, nameplate3 = ogre }
			Step()
			Mock.Click("LootScooperLootPick")
			Mock.Click("LootScooperLootPick") -- again before the key changed
			Step()
			Mock.Fire("LOOT_OPENED")
			Step()
			state.units = {}
			Mock.Fire("LOOT_CLOSED")
			Step(4)
			eq(state.units.target, nil)
			Step(110)
		end
		-- The first press did not reach the corpse. Later the enemy dies and is looted: no first press then.
		state.units = { softinteract = Corpse(), target = ogre, nameplate3 = ogre }
		Step()
		Mock.Click("LootScooperLootPick")
		state.units.target = ogre
		Step(110)
		state.units = { target = Corpse({ id = ogre.id }), softinteract = Corpse({ id = ogre.id }), nameplate4 = { hostile = true, id = "Creature-other" } }
		Step()
		Mock.Fire("LOOT_OPENED")
		Step()
		state.units = { nameplate4 = state.units.nameplate4 }
		Mock.Fire("LOOT_CLOSED")
		Step(4)
		eq(Mock.keys.F, nil)
	end
end)

test("loot key: Target last can be dragged somewhere while unlocked, apart from the popup", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local hint, NewHint = nil, ns.LootPopup.NewHint
	ns.LootPopup.NewHint = function(parent)
		hint = NewHint(parent)
		return hint
	end
	ns.LootKey.SetUnlocked(true)
	eq(hint.shown, true, "up while unlocked")
	ns.LootKey.Poll()
	eq(hint.shown, true, "and stays")
	eq(hint.anchors[1][5], 130, "over the character")
	hint.GetCenter = function()
		return 700, 300
	end
	hint.GetScale = function()
		return 1
	end
	_G.UIParent.GetCenter = function()
		return 500, 400
	end
	hint.GetPoint = function(self)
		local p = self.anchors[1]
		return p[1], p[2], p[3], p[4], p[5]
	end
	hint.scripts.OnDragStop(hint)
	eq(type(ns.db.lootKeyBackPoint), "table", "saved")
	eq(ns.db.lootKeyPoint, nil, "the popup's own spot is untouched")
	ns.LootKey.SetUnlocked(false)
	eq(hint.shown, false, "gone when locked")
	ns.LootKey.ResetSpot()
	eq(ns.db.lootKeyBackPoint, nil, "reset")
	eq(hint.anchors[1][5], 130)
end)

test("loot key: the size of Target last is a setting, 12 unless changed, and shows while it is set", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local hint, height, strata, NewHint = nil, nil, nil, ns.LootPopup.NewHint
	ns.LootPopup.NewHint = function(parent)
		hint = NewHint(parent)
		hint.SetSize = function(_, _, h)
			height = h
		end
		hint.SetFrameStrata = function(_, to)
			strata = to
		end
		return hint
	end
	ns.LootKey.PreviewBack()
	eq(hint.shown, true, "up")
	eq(height, 12 + 8 + 12, "12 to begin with")
	ns.db.lootKeyBackSize = 20
	ns.LootKey.PreviewBack()
	eq(height, 20 + 8 + 12, "follows the setting at once")
	eq(strata, "FULLSCREEN_DIALOG", "over the settings window")
	state.now = 106
	ns.LootKey.Poll()
	eq(hint.shown, false, "gone after a few seconds")
end)

test("settings: one Unlock at the bottom shows everything that can be dragged", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	ns.db.lootKeyLook, ns.db.lootKeyLookChosen = "none", true
	local reach = "none"
	local Paint = ns.LootPopup.Paint
	ns.LootPopup.Paint = function(p, name, word, space, far, ...)
		if p == _G.LootScooperLootKey then
			reach = far
		end
		return Paint(p, name, word, space, far, ...)
	end
	ns.Settings.Open("lootkey")
	local b = ns.Settings.frame.footerButtons[1]
	eq(b.label:GetText(), "Unlock")
	b.scripts.OnClick(b)
	eq(b.label:GetText(), "Lock")
	eq(ns.LootKey.IsUnlocked() and ns.Rolls.IsUnlocked(), true, "all of them")
	eq(_G.LootScooperLootKey.shown, true)
	eq(_G.LootScooperRolls.shown, true)
	eq(reach, nil, "without the marker")
	_G.LootScooperRolls.scripts.OnMouseUp(_G.LootScooperRolls, "RightButton")
	eq(b.label:GetText(), "Unlock", "locked by a right-click")
	eq(ns.LootKey.IsUnlocked() or ns.Rolls.IsUnlocked(), false)
	b.scripts.OnClick(b)
	Mock.Fire("PLAYER_REGEN_DISABLED")
	eq(b.label:GetText(), "Unlock", "locked by a fight")
	state.combat = true
	b.scripts.OnClick(b)
	eq(ns.Settings.IsUnlocked(), false, "not in combat")
end)

test("loot key: the last target is offered though it went out of sight on the way to the body", function()
	for _, how in ipairs({ "swap", "mouse" }) do
		local state = Mock.DefaultState()
		state.now, state.padBar = 100, "safe"
		local ns = LootKeyOn(state)
		local hint, NewHint = nil, ns.LootPopup.NewHint
		ns.LootPopup.NewHint = function(parent)
			hint = NewHint(parent)
			return hint
		end
		local function Step(seconds)
			state.now = state.now + (seconds or 0.05)
			ns.LootKey.Poll()
		end
		local ogre, body = { hostile = true, name = "Ogre", id = "Creature-ogre" }, Corpse({ id = "Creature-1" })
		state.lastEnemy = ogre
		state.units = { target = ogre, softinteract = body, mouseover = how == "mouse" and body or nil }
		Step()
		if how == "swap" then
			Mock.Click("LootScooperLootSwap")
		else
			eq(Mock.keys.F, "INTERACTMOUSEOVER")
			state.units.target = body -- what the game does with it
		end
		Step()
		Step(3)
		Mock.Fire("LOOT_OPENED")
		Step()
		state.units = {}
		Mock.Fire("LOOT_CLOSED")
		Step()
		eq(Mock.keys.F, "CLICK LootScooperLootBack", how)
		eq(hint and hint.shown, true, how .. ": popup")
		Step(3)
		eq(hint.shown, false)
		eq(Mock.keys.F, nil)
	end
end)

test("loot key: press twice is off for who had the default of 2.20.0, and stays on when chosen", function()
	for from, to in pairs({ auto = "off", on = "on", off = "off" }) do
		local state = Mock.DefaultState()
		state.savedDB = { version = 1, lootKeyTwice = from }
		eq(Mock.Login(state).db.lootKeyTwice, to, from)
	end
end)

test("loot key: one press loots in a fight too, unless told otherwise", function()
	local state = Mock.DefaultState()
	state.now, state.padBar = 100, "safe"
	local ns = LootKeyOn(state)
	local function F(wanted, what)
		Mock.Drive()
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	local body = Corpse()
	Fight(state, ns)
	state.units = { target = body }
	F("INTERACTTARGET", "the kill, before the game ends the fight")
	state.units = { softinteract = body }
	F("INTERACTTARGET", "a body, nothing targeted")
	state.units.target = { hostile = true, name = "Ogre" }
	F("CLICK LootScooperLootSwap", "the next enemy is targeted already")
	eq(state.cvars.autoInteract, "1", "runs there")
	Mock.Click("LootScooperLootSwap")
	eq(Mock.interacted, body, "looted by that press")
end)

test("loot key: with press twice, one press never leaves a living enemy in a fight", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", true)
	Fight(state, ns)
	local body = Corpse()
	local function F(wanted, what)
		Mock.Drive()
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	state.units = { target = { hostile = true, name = "Ogre" }, softinteract = body, anyinteract = body }
	F("CLICK LootScooperLootPick", "the game would go to the body at once")
	eq(state.cvars.autoInteract, "0", "and does not walk")
	state.units.mouseover = body
	F("CLICK LootScooperLootPick", "the mouse is on it")
	state.units.softinteract = nil
	F(nil, "the mouse is on one out of reach")
	state.units.target = nil
	F(nil, "no enemy targeted, the same")
	state.units.softinteract = body
	F("CLICK LootScooperLootPick", "a body in reach")
	Mock.Click("LootScooperLootPick")
	F("INTERACTTARGET", "the second press")
	state.units = { softinteract = Corpse() }
	F("CLICK LootScooperLootPick", "the next body takes two again")
	state.units = {}
	F(nil, "nothing there")
	ns.LootKey.ChooseWants("lootKeyTwice", false)
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	state.units.softinteract = body
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET", "out of combat one press")
	Fight(state, ns)
	F("INTERACTTARGET", "in combat too once it is off")
end)

test("loot key: works in fights for who had the old default, and for who turned it on", function()
	for from, to in pairs({ [false] = "auto", [true] = "on", off = "off" }) do
		local state = Mock.DefaultState()
		state.savedDB = { version = 1, lootKeyCombat = from, lootKeyCombatMoved = true, lootKeyWaitMoved = true }
		local ns = Mock.Login(state)
		eq(ns.db.lootKeyCombat, to)
		eq(ns.LootKey.InFights(), to ~= "off")
	end
end)

test("loot key: loots in fights; turned off there, it is kept ready near a corpse", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	eq(ns.LootKey.IsOn(), true)
	eq(ns.LootKey.InFights(), true, "on by default")
	eq(ns.LootKey.Waits(), false, "nothing to wait for")
	Fight(state, ns)
	state.units.softinteract = Corpse()
	Mock.Drive()
	eq(Mock.keys.F, "INTERACTTARGET", "loots in the fight")
	state.units.target = { hostile = true, name = "Ogre" }
	Mock.Drive()
	eq(Mock.keys.F, "CLICK LootScooperLootPick", "a living enemy targeted: the game's button can't be used")
	state.units, state.combat = {}, false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	ns.LootKey.ChooseCombat(false)
	eq(ns.LootKey.Waits(), true, "ready by default")
	Fight(state, ns)
	eq(Mock.keys.F, nil, "no corpse: the player's")
	state.units.target = { hostile = true, name = "Ogre" }
	state.units.softinteract = Corpse()
	Mock.Drive()
	eq(Mock.keys.F, "CLICK LootScooperLootWait", "a living enemy targeted: no Assist Target beside a corpse")
	state.units.target = { friend = true, name = "Ann" }
	Mock.Drive()
	eq(Mock.keys.F, nil, "a friend targeted: the player's, for a heal")
	state.units.target = nil
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK LootScooperLootWait")
	eq(state.cvars.SoftTargetNameplateInteract, "1", "the popup needs no wait after the fight")
	eq(_G.LootScooperLootWait:GetAttribute("type"), nil, "does nothing")
	eq(state.cvars.autoInteract, "0")
	state.combat = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	eq(Mock.keys.F, "INTERACTTARGET", "with the end of the fight")
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET")
end)

test("loot key: the steps of pressing twice", function()
	local After = LootKeyOn(Mock.DefaultState()).LootKey.After
	eq(After(nil, "none"), nil)
	eq(After("aim", "none"), nil, "the enemy died before the press took")
	eq(After("loot", "none"), "back")
	eq(After("loot", "alive"), "back", "the game picked an enemy")
	eq(After("back", "alive", true), nil, "another corpse goes first")
	eq(After("back", "dead"), nil)
end)

test("loot key: leaves corpses to HarvestMate out of combat, works in combat", function()
	local state = Mock.DefaultState()
	state.addons = { HarvestMate = true }
	local ns = LootKeyOn(state)
	ns.Compat.IsAddOnLoaded = function(name)
		return name == "HarvestMate"
	end
	_G.HarvestMateDB = { opt = { enabled = true, nearby = true, gatherKey = true, lootCorpses = true } }
	eq(ns.LootKey.IsOn(), false, "off beside HarvestMate, until the player turns it on")
	ns.LootKey.Choose(true)
	eq(ns.LootKey.IsOn(), true)
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	eq(Mock.keys.F, nil, "HarvestMate's")
	eq(state.cvars.autoInteract, "0")
	Fight(state, ns)
	eq(Mock.keys.F, "INTERACTTARGET", "ours")
	state.combat = false
	Mock.Drive()
	_G.HarvestMateDB.opt.lootCorpses = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET", "HarvestMate does not loot corpses: ours again")
	_G.HarvestMateDB = nil
end)

test("loot key: secret answers and names, every look, unlock and bag space", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	state.units.softinteract = Corpse({ loot = Mock.SECRET })
	ns.LootKey.Poll()
	eq(Mock.keys.F, nil, "unknown counts as no loot")
	state.units.softinteract = Corpse({ name = Mock.SECRET })
	for _, look in ipairs(ns.LootPopup.LOOKS) do
		ns.db.lootKeyLook = look[1]
		ns.LootKey.Poll()
	end
	eq(Mock.keys.F, "INTERACTTARGET")
	ns.LootKey.SetUnlocked(true)
	eq(_G.LootScooperLootKey.shown, true, "sample")
	Fight(state, ns)
	eq(ns.LootKey.IsUnlocked(), false, "a fight locks it")
	eq(ns.LootKey.SlotText(5), "")
	eq(ns.LootKey.SlotText(2), "2 free slots")
	eq(ns.LootKey.SlotText(1), "1 free slot")
	eq(ns.LootKey.SlotText(0), "Bags full")
end)

test("loot key: on by default, off once another addon lends a key beside a corpse", function()
	local state = Mock.DefaultState()
	local hooks = {}
	_G.hooksecurefunc = function(name, fn)
		if type(name) == "string" then
			hooks[name] = fn
		end
	end
	local ns = Mock.Login(state)
	_G.hooksecurefunc = nil
	local set = _G.SetOverrideBinding
	_G.SetOverrideBinding = function(...)
		set(...)
		hooks.SetOverrideBinding(...)
	end
	eq(ns.LootKey.IsOn(), true, "on by default")
	eq(ns.db.lootKeyMark, "fireflies")
	_G.SetOverrideBinding({}, true, "G", "INTERACTTARGET")
	Mock.RunTimers()
	eq(ns.LootKey.IsOn(), true, "no corpse there: something else")
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	eq(ns.LootKey.IsOn(), true, "our own key is not another addon")
	for i = 1, 4 do
		eq(ns.LootKey.IsOn(), true, "one corpse, or two, can be chance")
		state.units.softinteract.id = "Creature-softinteract" .. (i > 2 and i or "")
		_G.SetOverrideBinding({}, true, "G", "INTERACTTARGET")
		Mock.RunTimers()
	end
	eq(ns.LootKey.IsOn(), false, "caught")
	ns.LootKey.Choose(true)
	eq(ns.LootKey.IsOn(), true, "the player has the last word")
end)

test("loot key: it works in fights when that is on, whatever is on the key", function()
	local state = Mock.DefaultState()
	state.binds = { F = "ACTIONBUTTON5" }
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", false)
	eq(ns.LootKey.InFights(), true)
	state.units.softinteract = Corpse()
	Fight(state, ns)
	eq(Mock.keys.F, "INTERACTTARGET", "in combat too")
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	ns.LootKey.ChooseCombat(false)
	Fight(state, ns)
	eq(Mock.keys.F, nil, "off: F stays the player's in combat")
end)

test("loot key: after six corpses a card offers the settings, once", function()
	_G.LootScooperLootTip = nil
	local state = Mock.DefaultState()
	state.savedDB = { version = 1, welcomed = true, notesSeen = 99 }
	local ns = Mock.Login(state)
	ns.db.lootKeyPin = false
	local realGUID, n = _G.UnitGUID, 0
	_G.UnitGUID = function(unit)
		return state.units[unit] and "Corpse-" .. n or nil
	end
	_G.CanLootUnit = nil
	local function Up()
		return _G.LootScooperLootTip ~= nil and _G.LootScooperLootTip.shown == true
	end
	-- Walks up to a corpse (a new one each time, unless same) and loots it.
	local function Loot(same)
		n = same and n or n + 1
		state.units.softinteract = Corpse()
		ns.LootKey.Poll()
		Mock.Fire("LOOT_OPENED")
		Mock.Fire("LOOT_CLOSED")
		state.units.softinteract = nil
		ns.LootKey.Poll()
		Mock.RunTimers()
	end
	Loot()
	Loot(true)
	Loot(true)
	state.units.softinteract = Corpse()
	n = n + 1
	ns.LootKey.Poll()
	state.units.softinteract = nil
	ns.LootKey.Poll()
	eq(ns.db.lootKeyCount, 1, "one corpse opened three times, and one passed without looting")
	ok(not Up())
	Mock.Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	ns.db.lootKeyCount = 6
	ns.LootKey.Poll()
	Mock.RunTimers()
	ok(not Up(), "never in combat")
	state.combat = false
	ns.db.lootKeyCount = 5
	Mock.Fire("PLAYER_REGEN_ENABLED")
	Loot()
	ok(Up(), "after the sixth")
	eq(_G.LootScooperLootTip.lines[1].text, "New: tap |cfff2c259F|r to autoloot nearby corpses")
	eq(_G.LootScooperLootTip.lines[2].text, "Change keybind/look, or turn it off, in settings")
	eq(#_G.LootScooperLootTip.links, 1)
	_G.LootScooperLootTip:Hide()
	Loot()
	ok(not Up(), "only once")
	SlashCmdList.LOOTSCOOPER("loot tip")
	ok(Up(), "/bn loot tip shows it again")
	_G.LootScooperLootTip.links[1].scripts.OnClick(_G.LootScooperLootTip.links[1])
	eq(LootTab(ns, "lootkey").scroll.shown, true, "the one button opens the menu")
	ok(not Up(), "and the card closes")
	_G.UnitGUID = realGUID
end)

test("loot popup: after three corpses it goes, and the fireflies get brighter, once", function()
	local realGUID, n = _G.UnitGUID, 0
	local function Three(chosen)
		local state = Mock.DefaultState()
		state.now = 100
		local ns = LootKeyOn(state)
		_G.UnitGUID = function(unit)
			return state.units[unit] and "Corpse-" .. n or nil
		end
		if chosen then
			chosen(ns.db)
		end
		for i = 1, 3 do
			eq(ns.db.lootKeyLook, "key", "corpse " .. i)
			n = n + 1
			state.units.softinteract = Corpse()
			ns.LootKey.Tick(1)
			state.now = state.now + 1
			ns.LootKey.Tick(1)
			Mock.Fire("LOOT_OPENED")
			Mock.Fire("LOOT_CLOSED")
			state.units.softinteract = nil
			ns.LootKey.Tick(1)
		end
		return ns
	end
	local ns = Three()
	eq(ns.db.lootKeyCount, 3)
	eq(ns.db.lootKeyLook, "none")
	eq(ns.db.lootKey_fireflies_Opacity, 90)
	ns.db.lootKeyLook = "key"
	Mock.Fire("LOOT_CLOSED")
	eq(ns.db.lootKeyLook, "key", "only once")
	ns = Three(function(db)
		db.lootKeyLookChosen = true
	end)
	eq(ns.db.lootKeyLook, "key", "the player's own popup stays")
	eq(ns.db.lootKey_fireflies_Opacity, 50)
	ns = Three(function(db)
		db.lootKeyMark = "none"
	end)
	eq(ns.db.lootKeyLook, "key", "without a marker there would be no sign at all")
	ns = Three(function(db)
		db.lootKey_fireflies_Opacity = 30
	end)
	eq(ns.db.lootKeyLook, "none")
	eq(ns.db.lootKey_fireflies_Opacity, 30, "the player's own opacity stays")
	_G.UnitGUID = realGUID
end)

test("loot key: a friend targeted keeps the key the player's in a fight, a fallen player out of one too", function()
	for _, combat in ipairs({ true, false }) do
		local state = Mock.DefaultState()
		local ns = LootKeyOn(state)
		ns.LootKey.ChooseCombat(combat)
		ns.db.lootKeyWait = "on"
		ns.LootKey.Apply()
		state.units.softinteract = Corpse()
		state.units.target = { name = "Tank", player = true }
		Fight(state, ns)
		eq(Mock.keys.F, nil, "a healer's key still heals")
		state.units.target = nil
		Mock.Drive()
		ok(Mock.keys.F ~= nil, "without the friend it is taken")
	end
	local ns = Mock.Login()
	eq(ns.LootKey.Decide({ targetFallen = true, softLoot = true }, true), false)
end)

test("loot key: the Interact Key option goes back at logout", function()
	local state = Mock.DefaultState()
	state.cvars = state.cvars or {}
	state.cvars.SoftTargetInteract = "1"
	LootKeyOn(state)
	eq(state.cvars.SoftTargetInteract, "3")
	Mock.Fire("PLAYER_LOGOUT")
	eq(state.cvars.SoftTargetInteract, "1")
end)

test("loot popup: gone after three corpses, it comes back where there is no nameplate for the marker", function()
	local ns = LootKeyOn(Mock.DefaultState())
	local p = ns.LootPopup.New(_G.UIParent)
	ns.db.lootKeyLook = "none"
	ns.LootPopup.Paint(p, "Gnoll", "Loot", "", nil, 1)
	eq(p.row.shown, true)
	ns.LootPopup.Paint(p, "Gnoll", "Loot", "", 140, 1)
	eq(p.row.shown, false)
	ns.db.lootKeyLookChosen = true
	ns.LootPopup.Paint(p, "Gnoll", "Loot", "", nil, 1)
	eq(p.row.shown, false, "the player wants nothing")
end)

test("loot popup: Questie's icons leave the nameplates, not the target frame", function()
	local state = Mock.DefaultState()
	local plate, target
	local module = { GetIcon = function(guid)
		return "bag " .. guid
	end }
	function module.NameplateCreated()
		plate = module.GetIcon("a")
	end
	function module:UpdateNameplate()
		plate = plate and self.GetIcon("a")
	end
	function module:DrawTargetFrame()
		target = self.GetIcon("b")
	end
	state.questieLoader = { ImportModule = function(_, name)
		return name == "QuestieNameplate" and module or {}
	end }
	module.NameplateCreated()
	eq(plate, "bag a")
	local ns = LootKeyOn(state)
	eq(plate, "bag a", "they stay at first")
	ns.db.lootKeyQuestie = "hide"
	ns.LootKey.Apply()
	eq(plate, nil, "one that was up goes")
	module.NameplateCreated()
	module:DrawTargetFrame()
	eq(plate, nil)
	eq(target, "bag b", "the target frame keeps it")
	ns.db.lootKeyQuestie = "show"
	module.NameplateCreated()
	eq(plate, "bag a", "the player wants them")
	ns.db.lootKeyQuestie = "hide"
	ns.LootKey.Choose(false)
	module.NameplateCreated()
	eq(plate, "bag a", "loot key off")
	ns.Settings.Open("lootkey")
	ns.LootKey.Choose(true)
	ns.db.lootKeyQuestie = "auto"
	state.loadedAddons = { EllesmereUINameplates = true }
	module.NameplateCreated()
	eq(plate, nil, "beside EllesmereUI they would double up")
	ns.db.lootKeyQuestie = "show"
	module.NameplateCreated()
	eq(plate, "bag a", "the player's choice wins")
end)

test("loot key: a key with a spell on it stays the player's in fights and at a living enemy", function()
	for action, mine in pairs({ ACTIONBUTTON4 = true, ["CLICK BarButton7:LeftButton"] = true, ["SPELL Frost Shock"] = true,
		ASSISTTARGET = false }) do
		local state = Mock.DefaultState()
		state.binds = { F = action }
		local ns = Mock.Login(state)
		state.units = { softinteract = Corpse() }
		ns.LootKey.Poll()
		eq(Mock.keys.F, "INTERACTTARGET", action .. ": out of combat it loots")
		state.units.target = { hostile = true, name = "Ogre" }
		ns.LootKey.Poll()
		eq(Mock.keys.F == nil, mine, action .. ": living enemy")
		state.units.target = nil
		ns.LootKey.Poll()
		Fight(state, ns)
		eq(Mock.keys.F == nil, mine, action .. ": in combat")
		eq(ns.LootKey.InFights(), not mine, action)
		eq(ns.LootKey.Waits(), false, action)
		state.combat = false
		Mock.Drive()
		Mock.Fire("PLAYER_REGEN_ENABLED")
		ns.LootKey.ChooseCombat(false)
		ns.LootKey.ChooseWants("lootKeyWait", true)
		Fight(state, ns)
		ok(Mock.keys.F ~= nil, action .. ": the player's choice wins")
		state.units.target = { hostile = true, name = "Ogre" }
		Mock.Drive()
		eq(Mock.keys.F == nil, mine, action .. ": a spell still hits a living enemy beside a corpse")
	end
end)

test("loot key: what to do with the player's own keybind on it", function()
	local ns = Mock.Login(Mock.DefaultState())
	local function Plan(key, binds)
		local how, action, to = ns.LootKey.Spare(key, function(k)
			return binds[k] or ""
		end)
		return how and how .. " " .. action .. " " .. to
	end
	eq(Plan("F", {}), nil, "nothing on it")
	eq(Plan("F", { F = "INTERACTTARGET" }), nil, "loots anyway")
	eq(Plan("F", { F = "ASSISTTARGET" }), "move ASSISTTARGET SHIFT-F", "the default")
	eq(Plan("F", { F = "ASSISTTARGET", ["SHIFT-F"] = "JUMP" }), "offer ASSISTTARGET CTRL-F", "Shift+F is taken: ask")
	eq(Plan("F", { F = "ACTIONBUTTON5" }), "offer ACTIONBUTTON5 SHIFT-F", "the player's own: ask")
	eq(Plan("G", { G = "ASSISTTARGET" }), "offer ASSISTTARGET SHIFT-G", "not where the game has it: ask")
	eq(Plan("F", { F = "JUMP", ["SHIFT-F"] = "A", ["CTRL-F"] = "B", ["ALT-F"] = "C" }), nil, "nowhere to go")
	eq(Plan("SHIFT-F", { ["SHIFT-F"] = "JUMP" }), nil)
	eq(Plan(false, {}), nil, "no loot key")
end)

test("loot key: Assist Target moves off F after the first loot, once; anything else is only offered", function()
	-- Loots one corpse, then lets the card come.
	local function Loot(state, ns)
		state.units.softinteract = Corpse()
		ns.LootKey.Tick(1)
		state.now = state.now + 1
		ns.LootKey.Tick(1)
		Mock.Fire("LOOT_OPENED")
		Mock.Fire("LOOT_CLOSED")
		state.units = {}
		ns.LootKey.Tick(1)
		ns.LootKey.Tick(1)
		Mock.RunTimers()
	end
	local function Start(binds, db)
		local state = Mock.DefaultState()
		_G.LootScooperFreeCard = nil
		state.now, state.binds = 100, binds
		state.savedDB = db or { version = 1, welcomed = true, notesSeen = 99, lootKeyTipSeen = true }
		local ns = Mock.Login(state)
		ns.LootKey.Tick(1)
		Mock.RunTimers()
		return state, ns
	end
	local function Click(n)
		local link = _G.LootScooperFreeCard.links[n]
		link.scripts.OnClick(link)
	end
	local state, ns = Start({ F = "ASSISTTARGET" })
	eq(state.binds.F, "ASSISTTARGET", "nothing before a loot")
	Loot(state, ns)
	eq(state.binds.F, nil)
	eq(state.binds["SHIFT-F"], "ASSISTTARGET", "moved")
	eq(state.savedBinds, 1, "saved")
	has(_G.LootScooperFreeCard.lines[1].text, "Assist Target moved to")
	Click(1)
	eq(state.binds.F, "ASSISTTARGET", "undone")
	eq(state.binds["SHIFT-F"], nil)
	local db = ns.db
	state, ns = Start({ F = "ASSISTTARGET" }, db)
	Loot(state, ns)
	eq(state.binds.F, "ASSISTTARGET", "never a second time")
	eq(_G.LootScooperFreeCard, nil)

	state, ns = Start({ F = "ACTIONBUTTON5" })
	Loot(state, ns)
	eq(state.binds.F, "ACTIONBUTTON5", "only asked")
	eq(#_G.LootScooperFreeCard.lines, 2)
	Click(2)
	eq(state.binds.F, "ACTIONBUTTON5", "kept")
	state, ns = Start({ F = "ACTIONBUTTON5" })
	Loot(state, ns)
	Click(1)
	eq(state.binds["SHIFT-F"], "ACTIONBUTTON5", "moved when the player says so")
	eq(state.binds.F, nil)
	state, ns = Start({ F = "ACTIONBUTTON5" })
	Loot(state, ns)
	state.binds["SHIFT-F"] = "JUMP"
	Click(1)
	eq(state.binds["SHIFT-F"], "JUMP", "never over another keybind")
	eq(state.binds.F, "ACTIONBUTTON5")
	state, ns = Start({})
	Loot(state, ns)
	eq(_G.LootScooperFreeCard, nil, "nothing on F: nothing to say")
end)

test("loot popup: what a new player sees, corpse by corpse", function()
	local realGUID = _G.UnitGUID
	local function Loots(times, change, later)
		local state = Mock.DefaultState()
		_G.LootScooperLootTip, _G.LootScooperLookCard = nil, nil
		state.now, state.today = 100, { year = 2026, month = 12, monthDay = 28 }
		state.savedDB = { version = 1, welcomed = true, notesSeen = 99 }
		local ns = Mock.Login(state)
		local n = 0
		_G.UnitGUID = function(unit)
			return state.units[unit] and "Corpse-" .. n or nil
		end
		for i = 1, times do
			if not later or i <= 18 then
				local snow = i >= 17 and i <= 21 and not change
				eq(ns.LootFun.Style(), snow and "snow" or "fireflies", "corpse " .. i)
				eq(ns.db.lootKey_fireflies_Opacity, i <= 3 and 50 or 90, "corpse " .. i)
				eq(ns.db.lootKeyLook, i <= 3 and "key" or "none", "corpse " .. i)
				eq(ns.db.lootKeyTipSeen or false, i > 6, "corpse " .. i)
				eq(ns.db.lootKey_snow_Opacity, 75)
			end
			n = i
			state.units.softinteract = Corpse()
			ns.LootKey.Tick(1)
			state.now = state.now + 1
			ns.LootKey.Tick(1)
			Mock.Fire("LOOT_OPENED")
			Mock.Fire("LOOT_CLOSED")
			state.units.softinteract = nil
			ns.LootKey.Tick(1)
			Mock.RunTimers()
			if i == 7 and change then
				change(ns)
			elseif i == 18 and later then
				later(ns)
			end
		end
		return ns
	end
	Loots(6)
	eq(_G.LootScooperLootTip.shown, true, "the first card")
	local ns = Loots(25, function(it)
		it.db.lootKeyMarkSize = 120
	end)
	eq(ns.db.lootKeySeason, false, "the player changed something: no holidays, and the page says so")
	ns = Loots(25)
	eq(ns.db.lootKeySeason, true)
	-- Then each holiday brings its own marker.
	eq(ns.LootFun.Style(), "fireflies")
	Mock.state.today = { year = 2026, month = 12, monthDay = 31 }
	eq(ns.LootFun.Style(), "fireworks")
	Mock.state.today = { year = 2027, month = 1, monthDay = 1 }
	eq(ns.LootFun.Style(), "fireflies")
	-- Changes while the snow is up: it stays when it was set up, and goes when another marker is picked.
	ns = Loots(30, nil, function(it)
		it.db.lootKey_snow_Opacity = 40
	end)
	eq(ns.LootFun.Style(), "snow")
	eq(ns.db.lootKeyMark, "snow")
	ns = Loots(30, nil, function(it)
		it.LootFun.Pick("frogs")
		eq(it.LootFun.Style(), "frogs", "at once")
	end)
	eq(ns.LootFun.Style(), "frogs")
	ns = Loots(30, nil, function(it)
		it.LootFun.ChooseSeason(false)
		eq(it.LootFun.Style(), "fireflies", "at once")
	end)
	eq(ns.LootFun.Style(), "fireflies")
	-- The second card.
	local function Card()
		return _G.LootScooperLookCard ~= nil and _G.LootScooperLookCard.shown == true
	end
	Loots(49)
	ok(not Card(), "not yet")
	ns = Loots(50)
	ok(Card(), "after fifty")
	eq(_G.LootScooperLookCard.lines[1].text, "Want a different look? Select from 32 loot markers")
	_G.LootScooperLookCard.links[1].scripts.OnClick(_G.LootScooperLookCard.links[1])
	ok(not Card())
	eq(LootTab(ns, "marker").scroll.shown, true, "its one button opens the menu")
	eq(#_G.LootScooperLookCard.links, 1)
	eq(ns.LootFun.Style(), "fireflies", "nothing changes by itself")
	_G.LootScooperLookCard = nil
	for _, change in ipairs({ function(it) it.db.lootKey_snow_Opacity = 40 end,
		function(it) it.LootFun.Pick("frogs") end }) do
		Loots(60, nil, change)
		ok(not Card(), "the player changed something")
	end
	_G.UnitGUID = realGUID
end)

test("loot key: a test build can start over as a new player", function()
	local ns = LootKeyOn(Mock.DefaultState())
	ns.db.lootKeyLook, ns.db.lootKeyLookChosen, ns.db.lootKeyCount, ns.db.lootKeyTipSeen = "none", true, 6, true
	ns.db.lootKey_fireflies_Opacity, ns.db.lootKeyQuiet, ns.db.lootKeySeasonPick = 90, true, "winter2026"
	local kept = ns.db.lootKeyKept
	SlashCmdList.LOOTSCOOPER("loot fresh")
	for key, value in pairs(ns.DEFAULTS) do
		if key:find("^lootKey") then
			eq(ns.db[key], value, key)
		end
	end
	eq(ns.db.lootKeyCount, nil)
	eq(ns.db.lootKeyTipSeen, nil)
	eq(ns.db.lootKeyQuiet, nil)
	eq(ns.db.lootKeyLookChosen, nil)
	eq(ns.db.lootKeyKept, kept, "what the game had is not forgotten")
end)

test("loot popup: every marker draws, stays within its lights, and only shows on a corpse", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local plate = CreateFrame("Frame")
	plate.IsVisible = function()
		return true
	end
	state.plates = { softinteract = plate }
	state.units.softinteract = Corpse()
	ns.LootKey.Tick(0.1)
	_G.LootScooperLootKey.mark.SetAlpha = function(self, alpha)
		self.seen = alpha
	end
	for _, def in ipairs(ns.LootPopup.MARKS) do
		ns.db.lootKeyMark = def[1]
		ns.LootKey.Apply()
		for _ = 1, 3 do
			state.now = state.now + 0.37
			ns.LootKey.Tick(0.37)
		end
		local mark = _G.LootScooperLootKey.mark
		eq(mark.style, def[1])
		eq(mark.seen, ({ line = 0.5, pin = 0.5, ring = 0.5, beam = 0.5, sparkles = 1, fireflies = 0.5, none = 1 })[def[1]]
			or ns.DEFAULTS["lootKey_" .. def[1] .. "_Opacity"] / 100, def[1] .. " opacity")
		eq(mark.shown, def[1] ~= "none", def[1] .. " shown")
		eq(mark.count, ({ beam = 6, sparkles = 6, fireflies = 6, butterflies = 6, ghosts = 6, fireworks = 3,
			wisps = 6, moths = 6, frogs = 5, snow = 12, aurora = 2, hearts = 6, bats = 6,
			snail = 1, bubbles = 6, felfire = 4, runes = 3, spirit = 1, shadow = 6, coin = 1, bang = 1, d20 = 1, glitch = 1,
			confetti = 48, spotlight = 1, sparklers = 2, shamrocks = 6, eggs = 5, feathers = 6 })[def[1]] or 0, def[1])
		local fixed = ({ runes = true, coin = true, bang = true, d20 = true, glitch = true, spotlight = true })[def[1]]
		eq(ns.LootPopup.Counts(def[1]), mark.count > 0 and not fixed)
	end
	ns.db.lootKeyMark = "beam"
	state.plates = nil
	for _ = 1, 3 do
		state.now = state.now + 1
		ns.LootKey.Tick(1)
	end
	eq(_G.LootScooperLootKey.shown, true)
	eq(_G.LootScooperLootKey.mark.shown, false, "nobody knows where the body is: no marker")
end)

test("loot extras: the seasons, and the player's own pick", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local Fun = ns.LootFun
	for date, holiday in pairs({ [214] = "love", [317] = "patrick", [704] = "july", [1031] = "hallow", [1225] = "winter",
		[1231] = "newyear" }) do
		local month, day = math.floor(date / 100), date % 100
		eq(Fun.SeasonOn(month, day, 2027), holiday)
		eq(Fun.SeasonOn(month, day - 1, 2027), nil, holiday .. ": not the day before")
		eq(Fun.SeasonOn(month, day + 1, 2027), nil, holiday .. ": not the day after")
	end
	eq(Fun.SeasonOn(1, 1, 2027), nil)
	for year, date in pairs({ [2026] = { 4, 5 }, [2027] = { 3, 28 }, [2028] = { 4, 16 } }) do
		eq(Fun.SeasonOn(date[1], date[2], year), "easter")
		eq(Fun.SeasonOn(date[1], date[2] - 1, year), nil)
		eq(Fun.SeasonOn(date[1], date[2] + 1, year), nil)
	end
	-- 1 November is a Sunday, Monday and Wednesday in these years.
	for year, day in pairs({ [2026] = 26, [2027] = 25, [2028] = 23 }) do
		for other = 1, 30 do
			eq(Fun.SeasonOn(11, other, year), other == day and "thanks" or nil, year .. "-11-" .. other)
		end
	end
	eq(Fun.Style(), "fireflies")
	state.today = { year = 2026, month = 12, monthDay = 25 }
	eq(Fun.Style(), "fireflies", "new to the key")
	ns.db.lootKeySettled = true
	eq(Fun.Style(), "snow")
	eq(ns.db.lootKeyMark, "fireflies", "the player's marker is kept")
	Fun.Pick("frogs")
	eq(Fun.Style(), "frogs", "a pick wins")
	state.today = { year = 2027, month = 2, monthDay = 14 }
	eq(Fun.Style(), "hearts", "until the next event")
	Fun.ChooseSeason(false)
	eq(Fun.Style(), "frogs")
	Fun.ChooseSeason(true)
	Fun.Pick("none")
	state.today = { year = 2027, month = 10, monthDay = 31 }
	eq(Fun.Style(), "none", "no marker means no marker")
end)

test("loot extras: a holiday's marker shows for five corpses, then the player's own is back", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local Fun, realGUID, n = ns.LootFun, _G.UnitGUID, 0
	_G.UnitGUID = function(unit)
		return state.units[unit] and "Corpse-" .. n or nil
	end
	local function Loot(times)
		for _ = 1, times do
			n = n + 1
			state.units.softinteract = Corpse()
			ns.LootKey.Tick(1)
			state.now = state.now + 1
			ns.LootKey.Tick(1)
			for _ = 1, 2 do -- opened twice, counted once
				Mock.Fire("LOOT_OPENED")
				Mock.Fire("LOOT_CLOSED")
			end
			state.units.softinteract = nil
			ns.LootKey.Tick(1)
		end
	end
	ns.db.lootKeySettled, ns.db.lootKeyMark = true, "frogs"
	state.today = { year = 2026, month = 12, monthDay = 30 }
	Loot(12)
	state.today = { year = 2026, month = 12, monthDay = 31 }
	eq(Fun.Style(), "fireworks", "corpses of the day before don't count")
	Loot(4)
	eq(Fun.Style(), "fireworks", "the fifth corpse still has it")
	Loot(1)
	eq(Fun.Style(), "frogs", "the player's own marker is back")
	eq(ns.db.lootKeyMark, "frogs")
	Loot(3)
	eq(Fun.Style(), "frogs", "and stays")
	Fun.ChooseSeason(true)
	eq(Fun.Style(), "fireworks", "turned on again: five more")
	Loot(5)
	eq(Fun.Style(), "frogs")
	state.today = { year = 2027, month = 2, monthDay = 14 }
	eq(Fun.Style(), "hearts", "the next holiday has its own five")
	state.today = { year = 2027, month = 12, monthDay = 31 }
	eq(Fun.Style(), "fireworks", "and so does next year's")
	_G.UnitGUID = realGUID
end)

test("loot extras: quest mark, crown, kill streak", function()
	local state = Mock.DefaultState()
	state.questieData = {
		quests = { [7] = { name = "Ogre Teeth", objectives = { nil, nil, { { 500 } } } } },
		items = { [500] = { name = "Ogre Tooth", npcDrops = { 42 } } },
	}
	local ns = LootKeyOn(state)
	local realGUID = _G.UnitGUID
	_G.UnitGUID = function(unit)
		return unit == "player" and "Player-1" or unit == "a" and "Creature-0-1-2-3-42-0001" or "Creature-0-1-2-3-43-0002"
	end
	state.units.a, state.units.b = Corpse(), Corpse()
	local objective = { itemName = "Ogre Tooth", finished = false }
	ns.snapshot = { questLog = { quests = { { questID = 7, objectives = { objective } } } } }
	eq(ns.LootFun.Extras("a").quest, false, "off by default")
	ns.db.lootKeyQuest = true
	eq(ns.LootFun.Extras("a").quest, true)
	eq(ns.LootFun.Extras("b").quest, false, "drops nothing we need")
	objective.finished = true
	ns.snapshot = { questLog = ns.snapshot.questLog }
	eq(ns.LootFun.Extras("a").quest, false, "all collected")

	eq(ns.LootFun.Extras("a").crown, false)
	state.units.a.rank = "elite"
	eq(ns.LootFun.Extras("a").crown, true)
	state.instance = "party"
	eq(ns.LootFun.Extras("a").crown, false, "everything is elite in a dungeon")
	state.units.a.rank = "rareelite"
	eq(ns.LootFun.Extras("a").crown, true)

	for _ = 1, 10 do
		Mock.Fire("PARTY_KILL", "Player-1", "x")
	end
	eq(ns.LootFun.Heat(), 0, "off by default")
	ns.db.lootKeyStreak = true
	eq(ns.LootFun.Heat(), 2)
	for _ = 1, 10 do
		Mock.Fire("PARTY_KILL", "Player-2", "x")
	end
	eq(ns.LootFun.Heat(), 2, "somebody else's kills")
	Mock.Fire("PLAYER_DEAD")
	eq(ns.LootFun.Heat(), 0)
	_G.UnitGUID = realGUID
end)

test("loot extras: rarity colors and sounds", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local Popup, bursts = ns.LootPopup, {}
	Popup.StartBurst = function(_, _, quality, quiet)
		bursts[#bursts + 1] = quality .. (quiet and "q" or "")
	end
	local realGUID = _G.UnitGUID
	local guid = "Creature-0-1-2-3-42-0001"
	_G.UnitGUID = function(unit)
		return unit == "player" and "Player-1" or guid
	end
	state.items[901] = { name = "Green Hat", quality = 2 }
	state.items[902] = { name = "Purple Hat", quality = 4 }
	-- Walks up to a corpse, opens it, takes the slots in `takes` and closes it.
	local function Loot(items, takes)
		state.now = state.now + 5
		ns.db.lootKeyPin = false
		state.units.softinteract = Corpse()
		ns.LootKey.Tick(0.1)
		state.loot = items
		Mock.Fire("LOOT_READY", true)
		Mock.Fire("LOOT_OPENED", true, false)
		for _, slot in ipairs(takes) do
			Mock.Fire("LOOT_SLOT_CLEARED", slot)
		end
		Mock.Fire("LOOT_CLOSED")
	end
	Loot({ { itemID = 902 } }, { 1 })
	eq(#bursts, 0, "off by default")
	eq(#Mock.sounds, 0, "silent by default")
	ns.db.lootKeyRarity, ns.db.lootKeySound = true, "coin"
	guid = "Creature-0-1-2-3-42-0002"
	Loot({ { itemID = 901 }, { itemID = 902 } }, { 1 })
	eq(table.concat(bursts, ","), "4", "once, for the best item")
	eq(table.concat(Mock.sounds, ","), "coin,coin-big")
	eq(ns.LootFun.Extras("softinteract").color, ns.LootFun.QUALITY[4], "it is still there")
	Loot({ { itemID = 902 } }, { 1 })
	eq(ns.LootFun.Extras("softinteract").color, nil, "taken")
	bursts = {}
	Loot({ { itemID = 901 } }, { 1 })
	eq(#bursts, 0, "nothing for green")
	state.instance = "raid"
	Loot({ { itemID = 902 } }, { 1 })
	eq(table.concat(bursts, ","), "4q", "quiet in a raid")
	-- A clam opened far from any corpse.
	state.units.softinteract = nil
	ns.LootKey.Tick(0.1)
	state.now = state.now + 10
	state.loot = { { itemID = 902 } }
	bursts = {}
	Mock.Fire("LOOT_OPENED", true, true)
	eq(#bursts, 0, "not a corpse")
	_G.UnitGUID = realGUID
end)

test("loot popup: the game's loot bag icon hides under the popup and comes back", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local function See(self, a)
		self.alpha = a
	end
	local icon = { alpha = 1, SetAlpha = See, Icon = { alpha = 1, SetAlpha = See, GetAtlas = function(self)
		return self.atlas
	end } }
	local plate = _G.CreateFrame("Frame")
	plate.UnitFrame = { SoftTargetFrame = icon }
	plate.IsVisible = function()
		return true
	end
	local function Ticks()
		for _ = 1, 4 do
			state.now = state.now + 0.3
			ns.LootKey.Tick(0.3)
		end
	end
	state.now = 10
	state.plates = { softinteract = plate }
	state.units.softinteract = Corpse()
	Ticks()
	eq(icon.alpha, 0)
	state.units.softinteract = nil
	Ticks()
	eq(icon.alpha, 1, "the nameplate may be a mailbox next")
	state.units.softinteract = Corpse()
	Ticks()
	eq(icon.alpha, 0)
	ns.db.lootKeyNoIcon = false
	ns.LootKey.Apply()
	eq(icon.alpha, 1, "the player wants to keep it")
	ns.db.lootKeyNoIcon = true
	ns.LootKey.Apply()
	eq(icon.alpha, 0)
	ns.LootKey.Choose(false)
	eq(icon.alpha, 1, "loot key off")
	ns.LootKey.Choose(true)
	ns.LootKey.ChooseCombat(false)
	ns.db.lootKeyWait = "on" -- kept ready there, so the corpse has its nameplate
	state.units.softinteract = nil
	Ticks()
	Fight(state, ns)
	eq(icon.alpha, 1)
	state.units.softinteract = Corpse()
	Ticks()
	eq(icon.alpha, 0, "in a fight too, where the popup is not up")
	state.units.softinteract.loot = false
	Ticks()
	eq(icon.alpha, 0, "the game leaves its bag on a looted corpse")
	eq(icon.Icon.alpha, 0)
	icon:SetAlpha(1) -- a nameplate addon takes the frame over
	eq(icon.Icon.alpha, 0, "the picture itself stays hidden")
	ns.LootKey.Tick(0)
	eq(icon.alpha, 0)
	icon.Icon.atlas = "cursor_skin_32"
	Ticks()
	eq(icon.Icon.alpha, 1, "the skinning knife stays")
	icon.Icon.atlas = nil
	state.units.softinteract = { name = "Mailbox" }
	Ticks()
	eq(icon.alpha, 1)
end)

test("settings: inside a built-in addon's pages the rest of the menu steps back", function()
	local ns = Mock.Login(Mock.DefaultState())
	local win = ns.Settings.Window()
	local function Head(name)
		for _, it in ipairs(win.navItems) do
			if it.group and it.group.group == name then
				return it.heading
			end
		end
	end
	ns.Settings.Open("sell")
	eq(win:InGuest(), false, "a LootScooper page")
	eq(Head("PackYerBags").alpha, 1)
	eq(Head("FullSend").alpha, 1, "nothing steps back on LootScooper's own pages")
	eq(win:Outside(win:PageDef("display")), false)
	local K = LibStub("ForeverKit-1")
	win:Open(K.GuestKey("PackYerBags", "swap"))
	eq(win:InGuest(), true, "a PackYerBags page")
	eq(Head("PackYerBags").alpha, 1, "its own heading leads")
	ok(Head("FullSend").alpha < 0.5 and Head("LootScooper").alpha < 0.5, "the other addons' headings are faint")
	eq(win:Outside(win:PageDef("display")), true, "LootScooper's own pages are outside")
	eq(win:Outside(win:PageDef(K.GuestKey("PackYerBags", "offer"))), false, "PackYerBags' other pages are not")
	ns.Settings.Open("display")
	eq(Head("FullSend").alpha, 1, "back to normal")
end)

test("settings: LootScooper turns off with a power button in the menu, Loot rolls on its page", function()
	local ns = LootKeyOn(Mock.DefaultState())
	ns.Settings.Open("lootkey")
	local win = LootTab(ns, "lootkey").window
	local function Item(key)
		for _, it in ipairs(win.navItems) do
			if it.def and it.def.key == key or it.group and it.group.group == key then
				return it
			end
		end
	end
	local loot, rolls = Item("LootScooper"), Item("rolls")
	loot.power.scripts.OnClick(loot.power)
	eq(ns.LootKey.IsOn(), false)
	eq(win:IsOff(LootTab(ns, "lootkey").def), true, "its page is greyed out")
	loot.power.scripts.OnClick(loot.power)
	eq(ns.LootKey.IsOn(), true)
	eq(rolls.power, nil, "no power button on Loot rolls")
	ns.Settings.Open("rolls")
	local function Box(text)
		for _, it in ipairs(ns.Settings.pages.rolls.items) do
			if it.frame and rawget(it.frame, "label") and it.frame.label.text == text then
				return it
			end
		end
	end
	local switch = Box("Show the loot roll popup").control
	eq(switch.get(), true, "on by default")
	switch.scripts.OnClick(switch)
	eq(ns.db.rolls, false)
	switch.scripts.OnClick(switch)
	eq(ns.db.rolls, true)
	eq(Item("display").power, nil)
	-- The popup's look is the first row of the popup's page, and Nothing leaves no empty Plaque section.
	ns.Settings.Open("popup")
	local plaque
	for _, section in ipairs(LootTab(ns, "popup").sections) do
		plaque = section.label == "Plaque" and section or plaque
	end
	local function Look(page)
		for _, it in ipairs(LootTab(ns, page).items) do
			if it.frame and rawget(it.frame, "label") and it.frame.label.text == "Popup" then
				return it
			end
		end
	end
	ok(Look("popup"), "the look, on the popup's page")
	eq(Look("lootkey"), nil, "not on the key's")
	eq(plaque.shown(), true)
	eq(plaque.item.place(100, 400), 134)
	ns.db.lootKeyLook = "none"
	eq(plaque.shown(), false)
	eq(plaque.item.place(100, 400), 100)
	ns.Settings.Refresh()
end)

test("loot key: rests while the LootScooper addon is installed", function()
	local state = Mock.DefaultState()
	state.units = { softinteract = Corpse() }
	state.loadedAddons = { LootScooper = true }
	state.savedDB = { version = 1, lootKey = true, lootKeyChosen = true, lootKeyKill = true }
	local ns = Mock.Login(state)
	ns.LootKey.Poll()
	eq(ns.LootKey.IsOn(), false)
	eq(ns.LootKill.NeedsPlates(), false)
	Fight(state, ns)
	eq(next(Mock.keys), nil, "no key")
	eq(state.cvars.SoftTargetInteract, "1", "Interact Key option untouched")
	local Kit = LibStub("ForeverKit-1")
	eq(Kit.SuiteEntry("LootScooper"), nil, "not in the menu: the addon lists itself")
	-- As that addon does.
	local shown
	Kit.RegisterSuite({ key = "LootScooper", title = "LootScooper", open = function() end, host = "LootScooper",
		pages = { { group = "LootScooper" }, { key = "lootkey", label = "Loot key", build = function() end } },
		movable = { IsUnlocked = function()
			return shown
		end, SetUnlocked = function(on)
			shown = on
		end } })
	ns.Settings.Open("lootkey")
	ok(LootTab(ns, "lootkey"), "its pages are in our menu")
	eq(ns.Settings.pages.lootkey, nil)
	state.combat = false
	ns.Settings.SetUnlocked(true)
	eq(shown, true, "our Unlock shows its popup")
	eq(ns.LootKey.IsUnlocked(), false, "not ours")
	eq(ns.db.lootKey, true, "the setting stays")
end)

test("loot marker: team colors", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	ns.LootFun.Pick("beam")
	ns.Settings.Open("marker")
	local page, row = LootTab(ns, "marker"), nil
	for _, it in ipairs(page.items) do
		if it.frame and rawget(it.frame, "label") and it.frame.label.text == "Team colors" then
			row = it
		end
	end
	eq(row ~= nil, true)
	row.set("greengold")
	eq(#ns.LootPopup.Colors("beam"), 2)
	eq(ns.LootPopup.Colors("beam")[1][2], 0.55)
	eq(row.list()[2][1], "greengold", "no custom entry")
	ns.db.lootKey_beam_Color1 = { 0.5, 0.5, 0.5 }
	eq(row.list()[2][1], "custom")
	row.set("own")
	eq(ns.db.lootKey_beam_Color1[2], ns.DEFAULTS.lootKey_beam_Color1[2])
end)

test("loot marker: the die shows 20 only for epic loot", function()
	local ns = LootKeyOn(Mock.DefaultState())
	local mark = ns.LootPopup.NewMark(_G.UIParent)
	ns.LootPopup.SetMark(mark, "d20", 1, 6, 100)
	for t = 0, 300, 0.5 do
		ns.LootPopup.DrawMark(mark, t)
		local number = tonumber(mark.number.text)
		eq(number >= 1 and number <= 19, true, "rolled " .. number)
	end
	ns.LootPopup.SetMark(mark, "d20", 1, 6, 100, { epic = true })
	ns.LootPopup.DrawMark(mark, 3)
	eq(tonumber(mark.number.text), 20)
	ns.LootPopup.SetMark(mark, "beam", 1, 6, 100)
	eq(mark.number.shown, false)
end)

test("loot extras: the sparkle over what just died", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local made, NewMark = {}, ns.LootPopup.NewMark
	ns.LootPopup.NewMark = function(parent)
		made[#made + 1] = NewMark(parent)
		return made[#made]
	end
	local plate = _G.CreateFrame("Frame")
	plate.IsVisible = function()
		return true
	end
	plate.GetCenter = function()
		return 400, 300
	end
	plate.GetEffectiveScale = function()
		return 1
	end
	_G.UIParent.GetEffectiveScale = plate.GetEffectiveScale
	state.cvars.SoftTargetNameplateInteract = "1"
	local function Enemy(unit, fields)
		state.units[unit] = { hostile = true }
		for k, v in pairs(fields or {}) do
			state.units[unit][k] = v
		end
		state.plates = state.plates or {}
		state.plates[unit] = plate
		Mock.Fire("NAME_PLATE_UNIT_ADDED", unit)
	end
	local function Kill(unit)
		state.units[unit].dead = true
		Mock.Fire("UNIT_DIED", "Creature-" .. unit)
	end
	Enemy("nameplate1")
	Kill("nameplate1")
	eq(#made, 0, "off by default")
	ns.db.lootKeyKill = true
	Enemy("nameplate2")
	Kill("nameplate2")
	eq(#made, 1)
	eq(made[1].live, true)
	eq(made[1].style, "kill")
	Mock.Fire("PARTY_KILL", "Player-1", "Creature-nameplate2")
	eq(#made, 1, "once for each corpse")
	-- Somebody else's kill, and a corpse that was dead when its nameplate came.
	Enemy("nameplate3", { tapped = true })
	Kill("nameplate3")
	Enemy("nameplate4", { dead = true })
	Mock.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate4")
	eq(#made, 1)
	-- The nameplate goes before the game says that it died.
	Enemy("nameplate5")
	state.units.nameplate5.dead = true
	Mock.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate5")
	eq(#made, 2)
	-- The loot marker takes over at once.
	ns.LootKill.End("Creature-nameplate2")
	state.now = 100.3
	Mock.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate2")
	Enemy("nameplate6")
	Kill("nameplate6")
	eq(made[1].guid, "Creature-nameplate2")
	eq(#made, 3, "a third while two are out")
	-- Hidden IDs: nothing, and no error.
	Mock.Fire("UNIT_DIED", Mock.SECRET)
	Mock.Fire("PARTY_KILL", Mock.SECRET, Mock.SECRET)
	eq(#made, 3)
end)

test("loot extras: the kill sparkle when the game is slow or hides things, and never twice", function()
	local state = Mock.DefaultState()
	state.now = 100
	local frames = {}
	local ns = LootKeyOn(state)
	local Create = _G.CreateFrame
	_G.CreateFrame = function(...)
		local f = Create(...)
		frames[#frames + 1] = f
		return f
	end
	local made, NewMark = {}, ns.LootPopup.NewMark
	ns.LootPopup.NewMark = function(parent)
		made[#made + 1] = NewMark(parent)
		return made[#made]
	end
	ns.LootKill.Setup() -- again, to get hold of its frames
	_G.CreateFrame = Create
	local driver, watch = frames[1], frames[2]
	local function Go(seconds)
		for _ = 1, math.ceil(seconds / 0.1) do
			state.now = state.now + 0.1
			watch.scripts.OnUpdate(watch, 0.1)
			driver.scripts.OnUpdate(driver, 0.1)
		end
	end
	ns.db.lootKeyKill = true
	ns.db.lootKeyCombat = "off"
	Mock.Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	eq(state.cvars.SoftTargetNameplateInteract, "1", "corpses need nameplates in the fight")
	local plate = Create("Frame")
	plate.IsVisible = function()
		return true
	end
	plate.GetCenter = function()
		return Mock.SECRET, Mock.SECRET
	end
	state.plates = { nameplate1 = plate }
	state.units.nameplate1 = { hostile = true }
	Mock.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	-- The event comes while the unit still counts as alive.
	Mock.Fire("UNIT_DIED", "Creature-nameplate1")
	eq(#made, 0)
	state.units.nameplate1.dead = true
	Go(0.1)
	eq(#made, 1, "seen a moment later")
	eq(made[1].live, true)
	eq(made[1].spot, false, "the game hides where the nameplate is")
	-- The nameplate goes: gone soon.
	state.plates = {}
	Go(2)
	eq(made[1].live, false)
	-- The next enemy is fought beside it, loot and all: it stays dark, the game's own sparkles are there.
	state.plates = { softinteract = plate }
	state.units.softinteract = Corpse()
	state.units.softinteract.hostile = true
	Go(2)
	eq(made[1].live, false, "once per death")
end)

test("loot extras: the burst draws and goes", function()
	local state = Mock.DefaultState()
	state.now = 50
	local ns = LootKeyOn(state)
	local b = ns.LootPopup.NewBurst()
	ns.LootPopup.StartBurst(b, { 1, 0, 1 }, 5)
	eq(b.shown, true)
	state.now = 50.6
	b.scripts.OnUpdate(b)
	eq(b.shown, true)
	state.now = 52
	b.scripts.OnUpdate(b)
	eq(b.shown, false)
end)

test("loot popup: looks without words show a dot or nothing, and the marker stays", function()
	local ns = LootKeyOn(Mock.DefaultState())
	local p = ns.LootPopup.New(_G.UIParent)
	for _, look in ipairs({ "dot", "none", "key" }) do
		ns.db.lootKeyLook = look
		ns.LootPopup.Paint(p, "Gnoll", "Loot", "", 140, 1)
		eq(p.dot.shown, look == "dot", look)
		eq(p.row.shown, look == "key", look)
		eq(p.name.shown, false, look)
		eq(p.mark.style, "fireflies", look)
	end
end)

test("loot popup: Just the key has the same key and word as Name and key", function()
	local ns = LootKeyOn(Mock.DefaultState())
	local p = ns.LootPopup.New(_G.UIParent)
	local function Fonts(look)
		local seen = {}
		for _, part in ipairs({ "key", "word" }) do
			p[part].SetFont = function(_, file, size)
				seen[#seen + 1] = file .. size
			end
		end
		ns.db.lootKeyLook = look
		ns.LootPopup.Paint(p, "Ogre", "Loot", "", nil, 1)
		return table.concat(seen, " ")
	end
	eq(Fonts("key"), Fonts("name"))
end)

test("loot popup: its settings page, the tiles and Reset page", function()
	local state = Mock.DefaultState()
	state.savedDB = { version = 1, lootKey_beam_Color1 = { "red" } }
	local ns = LootKeyOn(state)
	eq(ns.db.lootKey_beam_Color1[2], 0.80, "a damaged color goes back")
	ns.Settings.Open("marker")
	local page = LootTab(ns, "marker")
	local tiles
	for _, it in ipairs(page.items) do
		tiles = tiles or it.tiles
	end
	eq(#tiles, #ns.LootPopup.MARKS)
	eq(ns.LootPopup.MARKS[#tiles][1], "none", "none is last")
	local function Click(mark)
		for i, def in ipairs(ns.LootPopup.MARKS) do
			if def[1] == mark then
				tiles[i].scripts.OnClick(tiles[i])
			end
		end
	end
	Click("pin")
	eq(ns.db.lootKeyMark, "pin")
	ns.db.lootKeyCapColor = { 0, 1, 0 }
	ns.db.lootKeyPin = false
	ns.LootKey.Apply()
	Click("ring")
	eq(ns.db.lootKeyMark, "pin", "greyed out without the pin")
	ns.db.lootKeyPin = true
	-- Each marker keeps its own colors, and a row shows only while the picked marker uses it.
	local rows = {}
	for _, it in ipairs(page.items) do
		if it.control and rawget(it.control, "counts") then
			rows.colors = rows.colors or it
		end
	end
	for i, def in ipairs(ns.LootPopup.MARKS) do
		if def[1] == "fireworks" or def[1] == "none" then
			tiles[i].scripts.OnClick(tiles[i])
			eq(rows.colors.frame.shown, def[1] == "fireworks", def[1])
		end
		if def[1] == "fireworks" then
			eq(#ns.LootPopup.Colors("fireworks"), 3)
			local counts = rows.colors.control.counts
			counts[0].scripts.OnClick(counts[0])
			eq(ns.LootPopup.Colors("fireworks")[1][1], 1)
			eq(ns.LootPopup.Colors("fireworks")[1][3], 1, "without color it is white")
			eq(#ns.LootPopup.Colors("line"), 1, "the others keep theirs")
		end
	end
	page:ResetToDefaults()
	eq(ns.db.lootKeyMark, "fireflies")
	eq(ns.db.lootKey_fireworks_Colors, 3, "Reset page also reaches the markers not picked")
	eq(ns.db.lootKeyPin, true)
	eq(ns.db.lootKeyCapColor[1], 0, "the popup's, on its own page")
	ns.Settings.Open("popup")
	LootTab(ns, "popup"):ResetToDefaults()
	eq(ns.db.lootKeyCapColor[1], 1)
	eq(ns.DEFAULTS.lootKeyCapColor[2], 0.80, "the defaults stay as they were")
end)

test("loot key: the old default font moves to the new one, a chosen one stays", function()
	local state = Mock.DefaultState()
	state.savedDB = { lootKeyFont = "alegreya", lootKeyFontSize = 20 }
	local ns = Mock.Login(state)
	eq(ns.db.lootKeyFont, "game")
	eq(ns.db.lootKeyFontSize, 12)
	state = Mock.DefaultState()
	state.savedDB = { lootKeyFont = "skurri", lootKeyFontSize = 20 }
	ns = Mock.Login(state)
	eq(ns.db.lootKeyFont, "skurri")
	eq(ns.db.lootKeyFontSize, 20)
end)

test("loot key: settings left on by a crash go back at login", function()
	local state = Mock.DefaultState()
	state.cvars = { autoInteract = "1", autoLootDefault = "0", SoftTargetInteract = "3" }
	state.savedDB = { version = 1, lootKeyKept = { autoInteract = "0" }, lootKeyBind = false }
	local ns = Mock.Login(state)
	eq(state.cvars.autoInteract, "0")
	eq(ns.db.lootKeyBind, false, "a key turned off stays off")
	SlashCmdList.LOOTSCOOPER("loot")
	ok(LootTab(ns, "lootkey"), "page")
	eq(#Mock.KeyboardTraps(), 0, "no frame swallows keys")
end)

