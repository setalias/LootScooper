-- Welcome: the small card LootScooper speaks with, and the one a new player gets.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Welcome = {}
ns.Welcome = Welcome

local GOLD = "|cfff2c259"
local PAD, LINE = 14, 18
local FOOT = 34 -- the row of buttons
local DELAY = 5 -- seconds after login
local X, Y = 390, 25 -- where the first card stands, from the middle of the screen: beside the player's character

-- An alpha animation on frame, or nil where the client has none.
local function Alpha(frame, from, to, seconds, smoothing, done)
	local group = frame.CreateAnimationGroup and frame:CreateAnimationGroup()
	if type(group) ~= "table" then
		return nil
	end
	local a = group:CreateAnimation("Alpha")
	a:SetFromAlpha(from)
	a:SetToAlpha(to)
	a:SetDuration(seconds)
	a:SetSmoothing(smoothing)
	group:SetScript("OnFinished", done)
	return group
end

-- What every card is: draggable, closed by Escape.
local function CardFrame(name)
	local card = CreateFrame("Frame", name, UIParent)
	card:SetPoint("TOP", UIParent, "TOP", 0, -140)
	card:SetFrameStrata("MEDIUM")
	card:SetClampedToScreen(true)
	card:SetMovable(true)
	card:EnableMouse(true)
	card:RegisterForDrag("LeftButton")
	card:SetScript("OnDragStart", card.StartMoving)
	card:SetScript("OnDragStop", card.StopMovingOrSizing)
	if UISpecialFrames then
		local listed = false
		for _, known in ipairs(UISpecialFrames) do
			listed = listed or known == name
		end
		if not listed then
			table.insert(UISpecialFrames, name)
		end
	end
	return card
end

-- The shell of a plain card: a small brown panel with a thin edge and an X, in the look of our
-- settings. No name, no title.
local function PlainShell(name, onClose)
	local C = Kit.COLORS
	local card = CardFrame(name)
	local ground = Kit.Tex(card, C.panel)
	ground:SetPoint("TOPLEFT", 3, -3)
	ground:SetPoint("BOTTOMRIGHT", -3, 3)
	Kit.DressInset(card, C, 0)
	local close = CreateFrame("Button", nil, card)
	close:SetSize(18, 18)
	close:SetPoint("TOPRIGHT", -5, -5)
	Kit.DressClose(close, C, 8)
	close:SetScript("OnClick", onClose)
	return card
end

local cards = {} -- by name

-- A small card: opts = { name = global frame name, lines = { text, ... } (one line each, never wrapped),
-- links = { { label, onClick }, ... } (its buttons, left to right) }. Fades in and out. Builds it once per name,
-- shows it, and returns the frame (frame.lines, frame.links, frame.Close).
function Welcome.Card(opts)
	local C = Kit.COLORS
	local card = cards[opts.name]
	if not card then
		card = PlainShell(opts.name, function()
			cards[opts.name].Close()
		end)
		cards[opts.name] = card
		Kit.footers[card] = true -- its links are red buttons
		card:SetFrameStrata("DIALOG")
		card.lines, card.links = {}, {}
		local y, widest = 12, 0
		for i, text in ipairs(opts.lines) do
			local dot = card:CreateTexture(nil, "ARTWORK")
			dot:SetTexture(Kit.MEDIA .. "dot")
			dot:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
			dot:SetSize(5, 5)
			dot:SetPoint("CENTER", card, "TOPLEFT", PAD + 3, -(y + 6))
			local line = Kit.Text(card, 11, C.text)
			line:SetWordWrap(false)
			line:SetPoint("TOPLEFT", PAD + 13, -y)
			line:SetText(text)
			card.lines[i] = line
			widest = math.max(widest, PAD + 13 + math.ceil(tonumber((line:GetStringWidth())) or 300) + PAD + 4
				+ (i == 1 and 14 or 0)) -- the X is beside the first line
			y = y + LINE
		end
		local previous
		for i = #opts.links, 1, -1 do
			local link = Kit.TextLink(card, opts.links[i][1], opts.links[i][2])
			if previous then
				local bar = Kit.Bar(card)
				bar:SetPoint("RIGHT", previous, "LEFT", -6, 0)
				link:SetPoint("RIGHT", bar, "LEFT", -6, 0)
			else
				link:SetPoint("BOTTOMRIGHT", -PAD + 2, 8)
			end
			card.links[i], previous = link, link
		end
		card:SetSize(widest, y + FOOT)
		card.fades = {
			into = Alpha(card, 0, 1, 0.4, "OUT", function()
				card:SetAlpha(1)
			end),
			out = Alpha(card, 1, 0, 0.3, "IN", function()
				card:Hide()
				card:SetAlpha(1)
			end),
		}
		card.Close = function()
			if card.fades.out then
				card.fades.out:Play()
			else
				card:Hide()
			end
		end
	end
	if card.fades.out then
		card.fades.out:Stop()
	end
	card:Show()
	if card.fades.into then
		card:SetAlpha(0)
		card.fades.into:Play()
	end
	return card
end

local first -- the new player's card

-- True while the first card is on screen, so another card can wait its turn.
function Welcome.Showing()
	return first ~= nil and first:IsShown() == true
end

-- The new player's card: the key and where to change it.
function Welcome.Show()
	local db = ns.db
	db.welcomed = true
	-- The loot key has a card much like this one, for players who don't know they have it. Not needed here.
	db.lootKeyTipSeen, db.lootKeyTipAt = true, tonumber(db.lootKeyTipAt) or 0
	local key = GOLD .. ns.Keys.Label(db.lootKeyBind or "F") .. "|r"
	local lines = {
		L["Kill something, press %s: you run over and loot it"]:format(key),
		L["Works in combat too. Change the key or the look in settings"],
	}
	first = Welcome.Card({ name = "LootScooperWelcome", lines = lines, links = {
		{ L["Open settings"], function()
			first:Hide()
			ns.Settings.Open()
		end },
	} })
	first.lines[1]:SetText(lines[1]) -- the key may have changed since the card was built
	first:ClearAllPoints()
	first:SetPoint("CENTER", UIParent, "CENTER", X, Y)
end

-- Shows the card if it is still due, out of a fight.
local function ShowDue()
	if ns.db.welcomed then
		return
	elseif ns.InCombat() then
		Welcome.waits = true
	else
		Welcome.Show()
	end
end

-- At login. The card comes once per account, and not to who had the loot key in BagsNasty and knows it.
function Welcome.Setup()
	if ns.db.lootKeyTipSeen then
		ns.db.welcomed = true
	end
	if ns.db.welcomed then
		return
	end
	C_Timer.After(DELAY, ShowDue)
	if not Welcome.listens then
		Welcome.listens = true
		ns.On("PLAYER_REGEN_ENABLED", function()
			if Welcome.waits then
				Welcome.waits = nil
				ShowDue()
			end
		end)
	end
end
