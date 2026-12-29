std = "lua51"
max_line_length = 120
-- Libs/ (LibStub, the kit) is checked in its own repository, the tests copied from BagsNasty there.
exclude_files = { "tools/**", ".luacheckrc", "Libs/**", "tests/loot.lua", "tests/mock.lua" }

-- Globals the addon defines.
globals = {
	"LootScooperDB",
	"SLASH_LOOTSCOOPER1",
	"SLASH_LOOTSCOOPER2",
	"SlashCmdList",
}

-- Game API the addon reads.
read_globals = {
	"LibStub",
	"C_AddOns",
	"C_CVar",
	"C_Container",
	"C_NamePlate",
	"C_Timer",
	"ClearOverrideBindings",
	"CreateColor",
	"CreateFrame",
	"DEFAULT_CHAT_FRAME",
	"GetRealmName",
	"GetTime",
	"IsAltKeyDown",
	"IsControlKeyDown",
	"IsShiftKeyDown",
	"RegisterStateDriver",
	"SetOverrideBinding",
	"SetOverrideBindingClick",
	"UIErrorsFrame",
	"UIParent",
	"UISpecialFrames",
	"UnitFullName",
	"UnitName",
	"hooksecurefunc",
}

-- Translations: one text per line, however long. In the code, a translated text stays one
-- string too (the translation table is keyed by it): mark such a line "-- luacheck: no max line length".
files["Locales/**"] = { max_line_length = false }

files["tests/**"] = {
	globals = { "_G", "BagsNastyDB", "BagsNastyAPI" },
	allow_defined_top = true,
	max_line_length = false,
	ignore = { "111", "112", "113", "122", "142", "143", "212" },
}
