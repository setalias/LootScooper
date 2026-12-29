-- Settings: LootScooper's settings window (ForeverKit), the minimap button and the entry in the menus of the other
-- addons. The loot key's own rows are in LootPage.lua.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")
local LootPage = ns.LootPage

local Settings = {}
ns.Settings = Settings

-- In an addon that does nothing else, the loot key is on even beside another addon that loots with a key. It
-- leaves the corpses out of combat to that one, as the page says.
ns.DEFAULTS.lootKeyChosen = true

-- ----------------------------------------------------------------- pages

-- A page made of LootPage's sections, with the preview strip on top.
local function Sections(...)
	local names = { ... }
	return function(page)
		LootPage.Follow(page)
		for _, name in ipairs(names) do
			LootPage[name](page)
		end
	end
end

-- The Options page: sounds and the minimap button.
local function BuildOptions(page)
	LootPage.Sounds(page)
	page:Section(L["Minimap"])
	page:Check(L["Show the minimap button"], nil, function()
		return not ns.db.minimapHide
	end, function(on)
		ns.db.minimapHide = not on
		Settings.UpdateMinimap()
	end)
end

-- The Commands page.
local function BuildHelp(page)
	page:Section(L["Commands"])
	for _, line in ipairs(ns.Help()) do
		page:Text(line)
	end
end

-- The pages, top to bottom.
local PAGES = {
	{ group = "LootScooper", power = { get = function()
		return ns.LootKey.IsOn()
	end, set = function(on)
		ns.LootKey.Choose(on)
	end } },
	{ key = "lootkey", label = L["Loot key"], subtitle = L["Run to the corpse and loot it with one key."],
		build = Sections("Key", "Combat"), pinned = LootPage.STAGE },
	{ key = "marker", label = L["Marker"], subtitle = L["What stands on the corpse."],
		build = Sections("Marker", "Extras"), pinned = LootPage.STAGE },
	{ key = "popup", label = L["Popup"], subtitle = L["The words and the key above the corpse."],
		build = Sections("Plaque", "Position"), pinned = LootPage.STAGE },
	{ key = "options", label = L["Options"], subtitle = L["Sounds and the minimap button."], build = BuildOptions },
	{ key = "help", label = L["Commands"], subtitle = L["Every command."], build = BuildHelp, reset = false },
}

-- ----------------------------------------------------------------- the window

local win -- the kit window, made on first use

-- The window, made on first use.
function Settings.Window()
	if not win then
		win = Kit.NewSettings({
			name = "LootScooperSettings",
			db = function()
				return ns.db
			end,
			defaults = ns.DEFAULTS,
			onReset = function()
				ns.LootKey.Apply()
				Settings.UpdateMinimap()
			end,
			pages = PAGES,
			onError = ns.Fault,
			version = Kit.Version(ns.ADDON),
			suite = "LootScooper",
			footer = { { L["Unlock"], 80, function()
				Settings.SetUnlocked(not ns.LootKey.IsUnlocked())
			end } },
		})
		Settings.pages = win.pages -- for tests
	end
	return win
end

-- The footer's button reads Lock while the popups are unlocked.
local function PaintLock()
	local b = win and win.frame and win.frame.footerButtons and win.frame.footerButtons[1]
	if b then
		b.label:SetText(ns.LootKey.IsUnlocked() and L["Lock"] or L["Unlock"])
	end
end

-- Unlock shows the popup and "Target last" with made-up contents, to drag anywhere; lock puts them away. Not in a
-- fight, which also locks them.
function Settings.SetUnlocked(on)
	ns.LootKey.SetUnlocked(on and not ns.InCombat())
	Settings.Refresh()
end

-- A right-click on an unlocked popup locks both, also with the window closed. For OnMouseUp.
function Settings.LockOnRight(_, button)
	if button == "RightButton" and ns.LootKey.IsUnlocked() then
		Settings.SetUnlocked(false)
	end
end

-- Opens the window on page key (or the last page shown).
function Settings.Open(key)
	Settings.Window():Open(key)
	Settings.frame = win.frame -- for tests
	PaintLock()
end

-- True while the window is open.
function Settings.IsShown()
	return win ~= nil and win:IsShown()
end

-- Opens or closes the window.
function Settings.Toggle()
	if Settings.IsShown() then
		win:Close()
	else
		Settings.Open()
	end
end

-- Paints the open page again (a setting changed somewhere else).
function Settings.Refresh()
	if win then
		win:Refresh()
		PaintLock()
	end
end

-- The names the loot key's files know the window by.
ns.Options = { Open = Settings.Open, refresh = Settings.Refresh }

-- ----------------------------------------------------------------- minimap button

-- The minimap tooltip.
local function FillTooltip(tooltip)
	tooltip:AddLine("LootScooper")
	tooltip:AddLine(L["Left-click: settings"], 0.7, 0.7, 0.7)
	tooltip:AddLine(ns.LootKey.IsOn() and L["Right-click: turn it off"] or L["Right-click: turn it on"], 0.7, 0.7, 0.7)
end

-- Left-click opens or closes settings, right-click turns the loot key on or off.
function Settings.Click(button)
	if button == "RightButton" then
		local on = not ns.LootKey.IsOn()
		ns.LootKey.Choose(on)
		Settings.Refresh()
		UIErrorsFrame:AddMessage(on and L["LootScooper is on"] or L["LootScooper is off"], 1, 0.82, 0)
	else
		Settings.Toggle()
	end
end

-- Shows or hides the minimap button per the setting.
function Settings.UpdateMinimap()
	if Settings.minimap then
		Settings.minimap:Update()
	end
end

-- At login: the switcher entry and the minimap button.
function Settings.Setup()
	Kit.RegisterSuite({ key = "LootScooper", title = "LootScooper", icon = ns.ICON, open = function()
		Settings.Open()
	end, window = function()
		return Settings.Window()
	end })
	Settings.minimap = Kit.NewMinimapButton({
		name = "LootScooper",
		icon = ns.ICON,
		db = function()
			return ns.db
		end,
		onClick = Settings.Click,
		tooltip = FillTooltip,
	})
end
