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

-- The page with the minimap button.
local function BuildOptions(page)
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
	local rows = {}
	for i, line in ipairs(ns.Help()) do
		local command, does = line:match("^(/.-) %- (.+)$")
		rows[i] = { command or line, does or "" }
	end
	page:Table(rows)
end

-- True beside a BagsNasty that lists our pages in its menu, under our own heading and icon. Its minimap button is
-- then the one door, like for the other addons in there.
local function InBagsNasty()
	local api = _G.BagsNastyAPI
	return type(api) == "table" and api.HostsLootScooper == true
end

-- The pages, top to bottom: the loot key's, then ours.
local function Pages()
	local pages = LootPage.Pages()
	if not InBagsNasty() then
		pages[#pages + 1] = { key = "options", icon = "Interface\\Icons\\INV_Gizmo_02",
			label = L["Options"], subtitle = L["The minimap button."],
			build = BuildOptions }
	end
	pages[#pages + 1] = { key = "help", icon = "Interface\\Icons\\INV_Misc_Book_09",
		label = L["Commands"], subtitle = L["Every command."], build = BuildHelp,
		reset = false }
	return pages
end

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
			pages = Pages(),
			onError = ns.Fault,
			version = Kit.Version(ns.ADDON),
			suite = "LootScooper",
			boxes = true,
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

-- BagsNasty's entry in the menu while our pages are in its window, else nil.
local function Host()
	return Kit.HostOf("LootScooper") and Kit.SuiteEntry("BagsNasty") or nil
end

-- A right-click on an unlocked popup locks both, also with the window closed. For OnMouseUp.
function Settings.LockOnRight(_, button)
	if button ~= "RightButton" or not ns.LootKey.IsUnlocked() then
		return
	end
	local host = Host()
	if host and host.setUnlocked then
		host.setUnlocked(false) -- its popups were unlocked with ours
	else
		Settings.SetUnlocked(false)
	end
end

-- Opens the window on page key (or the last page shown): BagsNasty's when it has our pages.
function Settings.Open(key)
	if Kit.OpenHosted("LootScooper", key) then
		return
	end
	Settings.Window():Open(key)
	Settings.frame = win.frame -- for tests
	PaintLock()
end

-- True while our pages are open, here or in BagsNasty's window.
function Settings.IsShown()
	return Kit.HostedShown("LootScooper") or win ~= nil and win:IsShown()
end

-- Opens or closes the window.
function Settings.Toggle()
	if Kit.ToggleHosted("LootScooper") then
		return
	elseif Settings.IsShown() then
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
	local host = Host()
	if host and host.refresh then
		host.refresh()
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
	end, host = InBagsNasty() and "BagsNasty" or nil, pages = Pages(), db = function()
		return ns.db
	end, movable = ns.LootKey })
	if InBagsNasty() then
		return
	end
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
