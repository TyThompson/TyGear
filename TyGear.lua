-- TyGear
-- Fork of AutoGear by Synthetikaryote and BujuArena.
-- Original: https://github.com/BujuArena/AutoGear
-- License: Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International
-- https://creativecommons.org/licenses/by-nc-sa/4.0/
-- This copy is modified so the addon, saved variables, and slash commands
-- use the TyGear name. The original authors retain credit for the work.

-- to do:
-- implement classic direct % crit and direct % hit
-- Don't roll on loot I already have in my bag
-- Greeded in something within 5 levels that was an upgrade.  Specifically, Gauntlets of Divinity versus equipped Algae Fists.

-- accomodate for "no item link received"
-- other non-gear it should let you roll
-- add rolling on offset
-- factor in racial weapon bonuses
-- eye of arachnida slot nil error

---@type TyGearAddon
local _, T = ...

-- Key Bindings section title. Forever reads category="BINDING_HEADER_TYGEAR"
-- as _G[category] when it builds the list, which is after this file loads.
_G["BINDING_HEADER_TYGEAR"] = "TyGear"

---Current TOC version
---you should know how this versions works to compare.
---Example WoW Version to TOC Version:
--- - v1.2.0 -> 10200
--- - v3.4.3 -> 30403
--- - v9.7.2 -> 90702
--- - v10.0.1 -> 100001
---
---Start numbers for every expansion:
--- - Vanilla: 10000
--- - TBC: 20000
--- - WotLK: 30000
--- - Cata: 40000
--- - MoP: 50000
--- - WoD: 60000
--- - Legion: 70000
--- - BfA: 80000
--- - SL: 90000
--- - DF: 100000
--- - TWW: 110000
--- - Midnight: 120000
local TOC_VERSION_CURRENT = select(4, GetBuildInfo())
local TOC_VERSION_TBC = 20000
local TOC_VERSION_WOTLK = 30000
local TOC_VERSION_CATA = 40000
local TOC_VERSION_MOP = 50000
local TOC_VERSION_WOD = 60000
local TOC_VERSION_LEGION = 70000
local TOC_VERSION_BFA = 80000
local TOC_VERSION_SL = 90000
local TOC_VERSION_DF = 100000
local TOC_VERSION_TWW = 110000
local TOC_VERSION_MIDNIGHT = 120000

---WoW Forever runs the modern (Mainline) UI engine and API but reports a 1.x interface number (16001),
---so TOC_VERSION_CURRENT alone must not be used to decide which API family is present.
---The TOC range is a fallback in case the project constant is renamed before launch.
local IS_WOW_FOREVER = (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)
	or (type(TOC_VERSION_CURRENT) == "number" and TOC_VERSION_CURRENT >= 16000 and TOC_VERSION_CURRENT < TOC_VERSION_TBC)

local _ --prevent taint when using throwaway variable
local next = next -- bind next locally for speed
--local lastlink
TyGearActionQueue = {}
local queueQueueRebuild
local weapons
local tUpdate = 0
local TyGearMainLoopActive
local TyGearCachedPawnScaleName
local TyGearCachedPawnScaleLocalizedName
local TyGearPawnScaleCacheKey
local TyGearScoreCache = {}
-- Cache tables are globals (like TyGearActionQueue) so they do not burn main-chunk locals.
-- Lua 5.1 allows only 200 active locals in the file's main chunk. Group related values
-- into one table (OPTIONS, optionsTabs, vendorMarks) instead of adding file-scope locals.
-- Parsed gear info keyed by full item link (enchants/gems/suffixes included).
TyGearItemInfoByLink = {}
-- Real equipped parses before the 2H tabard shuffle; lets UpdateEquippedItems skip unchanged slots.
TyGearEquippedParsedBySlot = {}
-- When true, vendor-junk / sell context must rebuild BestItems. Cleared by UpdateBestItems.
TyGearBestItemsDirty = true
local TyGearCachedClassLocalized
local TyGearCachedClass
local TyGearCachedSpec
local TyGearCachedClassID
local TyGearClassSpecCacheKey
local TyGearValidGearSlotsCache = {}
local TyGearSetSlotsCache = {}
local TyGearWeaponSlotCacheKey
local TyGearWeightingCacheKey
local TyGearColorizeClassNamesCache
local TyGearLootPatterns
local EMPTY_SLOT_INFO = { name = "nothing", empty = 1 }

-- Prefer Blizzard wipe/table.wipe (no pairs iterator). Callers must pass a table.
local function TyGearWipeTable(t)
	if type(t) ~= "table" then return t end
	if wipe then
		return wipe(t)
	elseif table and table.wipe then
		return table.wipe(t)
	end
	for k in pairs(t) do
		t[k] = nil
	end
	return t
end

-- Item mixin constructors error unless args match their Usage: type checks.
-- CreateFromItemLink throws on nil/empty/non-string, often from async item-info callbacks
-- or select(3, ExtractHyperlinkString(link)) when that API returns one value or nil.
-- These are globals so they do not burn main-chunk locals (Lua 5.1 200-local limit).
-- tygear-item-create:begin
function TyGearItemLinkString(link)
	if type(link) ~= "string" or link == "" then
		return nil
	end
	if ExtractHyperlinkString then
		local a, b, c = ExtractHyperlinkString(link)
		if type(c) == "string" and c ~= "" then
			return c
		end
		if type(a) == "string" and a ~= "" then
			return a
		end
	end
	return link
end

function TyGearCreateFromItemLink(link)
	if not (Item and Item.CreateFromItemLink) then return nil end
	local itemLink = TyGearItemLinkString(link)
	if not itemLink then return nil end
	return Item:CreateFromItemLink(itemLink)
end

function TyGearCreateFromItemID(itemID)
	if not (Item and Item.CreateFromItemID) then return nil end
	itemID = tonumber(itemID)
	if not itemID then return nil end
	return Item:CreateFromItemID(itemID)
end

function TyGearCreateFromBagAndSlot(bag, slot)
	if not (Item and Item.CreateFromBagAndSlot) then return nil end
	if type(bag) ~= "number" or type(slot) ~= "number" then return nil end
	return Item:CreateFromBagAndSlot(bag, slot)
end

function TyGearCreateFromEquipmentSlot(inventoryID)
	if not (Item and Item.CreateFromEquipmentSlot) then return nil end
	if type(inventoryID) ~= "number" then return nil end
	return Item:CreateFromEquipmentSlot(inventoryID)
end

function TyGearCreateFromItemLocation(location)
	if not (Item and Item.CreateFromItemLocation) then return nil end
	if location == nil then return nil end
	local kind = type(location)
	if kind ~= "table" and kind ~= "userdata" then return nil end
	return Item:CreateFromItemLocation(location)
end

function TyGearItemLocationFromBagAndSlot(bag, slot)
	if not (ItemLocation and ItemLocation.CreateFromBagAndSlot) then return nil end
	if type(bag) ~= "number" or type(slot) ~= "number" then return nil end
	return ItemLocation:CreateFromBagAndSlot(bag, slot)
end

function TyGearPlayerLocationFromUnit(unit)
	if not (PlayerLocation and PlayerLocation.CreateFromUnit) then return nil end
	if type(unit) ~= "string" or unit == "" then return nil end
	return PlayerLocation:CreateFromUnit(unit)
end
-- tygear-item-create:end

-- Globals avoid burning main-chunk locals (Lua 5.1 200-local limit).
TyGearScratchItemInfo = {}
WEAPON_HAND_SLOTS = { INVSLOT_MAINHAND, INVSLOT_OFFHAND }
-- Shared immutable slot lists for GetValidGearSlots / GetSetSlots cache entries.
TyGearStaticSlotLists = {
	MAINHAND = { INVSLOT_MAINHAND },
	OFFHAND = { INVSLOT_OFFHAND },
	TABARD = { INVSLOT_TABARD },
	HEAD = { INVSLOT_HEAD },
	NECK = { INVSLOT_NECK },
	SHOULDER = { INVSLOT_SHOULDER },
	CHEST = { INVSLOT_CHEST },
	WAIST = { INVSLOT_WAIST },
	LEGS = { INVSLOT_LEGS },
	FEET = { INVSLOT_FEET },
	WRIST = { INVSLOT_WRIST },
	HAND = { INVSLOT_HAND },
	FINGER = { INVSLOT_FINGER1, INVSLOT_FINGER2 },
	TRINKET = { INVSLOT_TRINKET1, INVSLOT_TRINKET2 },
	BACK = { INVSLOT_BACK },
	RANGED = { INVSLOT_RANGED },
}
SLOT_MAINHAND = TyGearStaticSlotLists.MAINHAND
SLOT_OFFHAND = TyGearStaticSlotLists.OFFHAND
SLOT_TABARD = TyGearStaticSlotLists.TABARD
SLOT_HEAD = TyGearStaticSlotLists.HEAD
SLOT_NECK = TyGearStaticSlotLists.NECK
SLOT_SHOULDER = TyGearStaticSlotLists.SHOULDER
SLOT_CHEST = TyGearStaticSlotLists.CHEST
SLOT_WAIST = TyGearStaticSlotLists.WAIST
SLOT_LEGS = TyGearStaticSlotLists.LEGS
SLOT_FEET = TyGearStaticSlotLists.FEET
SLOT_WRIST = TyGearStaticSlotLists.WRIST
SLOT_HAND = TyGearStaticSlotLists.HAND
SLOT_FINGER = TyGearStaticSlotLists.FINGER
SLOT_TRINKET = TyGearStaticSlotLists.TRINKET
SLOT_BACK = TyGearStaticSlotLists.BACK
SLOT_RANGED = TyGearStaticSlotLists.RANGED
TyGearVendorKeepListCacheText = nil
TyGearVendorKeepListCacheIDs = {}
TyGearBaganatorUpgradeRefreshReason = nil
TyGearLastTooltipScoreLink = nil
TyGearCraftedGearPromptDialogRegistered = nil
TyGearFakeLootRollOnUpdateAccum = 0
TyGearFakeLootRollTimerMax = nil
-- Copy fields from src into dst (wiped first). Skips live Item/ItemLocation objects.
function TyGearCopyItemInfoInto(dst, src)
	if not dst or not src then return dst end
	-- Equipped parse cache may alias the live slot table; wiping dst would empty src too.
	if dst == src then return dst end
	local reusedSlots = dst.validGearSlots
	TyGearWipeTable(dst)
	for k, v in pairs(src) do
		if k == "item" or k == "itemLocation" then
			-- location-specific; caller fills these in
		elseif k == "validGearSlots" and type(v) == "table" then
			local slots = reusedSlots
			if type(slots) ~= "table" then
				slots = {}
			else
				TyGearWipeTable(slots)
			end
			for i = 1, #v do
				slots[i] = v[i]
			end
			for i, slot in pairs(v) do
				if type(i) ~= "number" or i < 1 or i > #v then
					slots[i] = slot
				end
			end
			dst.validGearSlots = slots
		else
			dst[k] = v
		end
	end
	return dst
end

function TyGearMarkBestItemsDirty()
	TyGearBestItemsDirty = true
end

function TyGearItemInfoIsIncomplete(info)
	if not info or info.empty then return true end
	local reason = info.reason
	return reason == "(this item's tooltip is not yet available)"
		or reason == "(item data is restricted right now)"
end

-- Shallow copy of parsed item info. Skips live Item/ItemLocation objects.
function TyGearCloneItemInfo(src)
	if not src then return end
	return TyGearCopyItemInfoInto({}, src)
end

function TyGearCacheStoreItemInfo(info)
	if not info or not info.link or info.empty or TyGearItemInfoIsIncomplete(info) then
		return
	end
	-- Store before ignore/protected flags so toggles do not require a full invalidate.
	local copy = TyGearCloneItemInfo(info)
	copy.ignored = nil
	TyGearItemInfoByLink[info.link] = copy
end

-- Returns a clone by default. Pass into (table) to copy into a caller-owned buffer
-- without allocating. Pass peek=true to return the shared cache entry (read-only).
function TyGearCacheGetItemInfo(link, into, peek)
	if not link then return end
	local cached = TyGearItemInfoByLink[link]
	if not cached or TyGearItemInfoIsIncomplete(cached) then return end
	if peek then return cached end
	if into then return TyGearCopyItemInfoInto(into, cached) end
	return TyGearCloneItemInfo(cached)
end

function TyGearRefreshOwnedBindFromLocation(info)
	if type(info) ~= "table" or not info.itemLocation or not (C_Item and C_Item.IsBound) then
		return
	end
	local ok, bound = pcall(C_Item.IsBound, info.itemLocation)
	if not ok then return end
	if bound == true then
		info.soulbound = 1
		info.bop = info.bop or 1
	else
		info.soulbound = nil
	end
end

-- Ignore list and locked slots change without the link changing; re-apply on every read.
function TyGearApplyIgnoreAndProtectedFlags(info)
	if not info or info.empty then return info end
	info.ignored = nil
	if TyGearIsItemIgnored and TyGearIsItemIgnored(info) then
		info.ignored = 1
		info.unusable = 1
		info.usable = nil
		info.reason = "("..(L and L["ignored"] or "ignored")..")"
	elseif info.isGear and TyGearAllValidGearSlotsProtected and TyGearAllValidGearSlotsProtected(info) then
		info.unusable = 1
		info.usable = nil
		info.reason = "("..(L and L["every slot this item can use is ignored"] or "every slot this item can use is ignored")..")"
	elseif info.isGear and not info.unusable then
		info.usable = 1
	end
	return info
end

function TyGearInvalidatePerformanceCaches()
	TyGearCachedPawnScaleName = nil
	TyGearCachedPawnScaleLocalizedName = nil
	TyGearPawnScaleCacheKey = nil
	TyGearWipeTable(TyGearScoreCache)
	TyGearWipeTable(TyGearItemInfoByLink)
	TyGearWipeTable(TyGearEquippedParsedBySlot)
	TyGearClassSpecCacheKey = nil
	TyGearCachedClassLocalized = nil
	TyGearCachedClass = nil
	TyGearCachedSpec = nil
	TyGearCachedClassID = nil
	TyGearWipeTable(TyGearValidGearSlotsCache)
	TyGearWipeTable(TyGearSetSlotsCache)
	TyGearWeaponSlotCacheKey = nil
	TyGearWeightingCacheKey = nil
	TyGearMarkBestItemsDirty()
end

function TyGearEnsureMainLoop()
	if not TyGearMainLoopActive and TyGearFrame then
		TyGearFrame:SetScript("OnUpdate", TyGearMain)
		TyGearMainLoopActive = true
	end
end

function TyGearStopMainLoopIfIdle()
	if TyGearMainLoopActive and (#TyGearActionQueue == 0) and TyGearFrame then
		TyGearFrame:SetScript("OnUpdate", nil)
		TyGearMainLoopActive = nil
	end
end

function TyGearQueueAction(action)
	table.insert(TyGearActionQueue, action)
	TyGearEnsureMainLoop()
end

function TyGearGetLootPatterns()
	if TyGearLootPatterns then return TyGearLootPatterns end
	-- Forever's self-loot line has no required trailing period:
	-- "You receive loot: [Raw Rockscale Cod]".
	local function lootPattern(fmt)
		if type(fmt) ~= "string" or fmt == "" then return "^$" end
		fmt = fmt:gsub("%.$", "")
		return "^"..fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
	end
	TyGearLootPatterns = {
		lootPattern(LOOT_ITEM_SELF_MULTIPLE),
		lootPattern(LOOT_ITEM_PUSHED_SELF_MULTIPLE),
		lootPattern(LOOT_ITEM_CREATED_SELF_MULTIPLE),
		lootPattern(LOOT_ITEM_SELF),
		lootPattern(LOOT_ITEM_PUSHED_SELF),
		lootPattern(LOOT_ITEM_CREATED_SELF),
	}
	return TyGearLootPatterns
end
local shouldPrintHelp = false
local maxPlayerLevel = (GetMaxPlayerLevel and GetMaxPlayerLevel())
	or (GetMaxLevelForExpansionLevel and GetExpansionLevel and GetMaxLevelForExpansionLevel(GetExpansionLevel()))
	or 60
local L = T.Localization
--Key Bindings action labels (Bindings.xml). The section title is set above.
_G["BINDING_NAME_TYGEAR_TOGGLE_NEED"] = L["Toggle hovered item on need list"]
_G["BINDING_NAME_TYGEAR_TOGGLE_GREED"] = L["Toggle hovered item on greed list"]
_G["BINDING_NAME_TYGEAR_TOGGLE_IGNORE"] = L["Toggle hovered item on ignore list"]
local ContainerIDToInventoryID = ContainerIDToInventoryID or (C_Container and C_Container.ContainerIDToInventoryID)
local GetContainerNumFreeSlots = GetContainerNumFreeSlots or (C_Container and C_Container.GetContainerNumFreeSlots)
local GetContainerNumSlots = GetContainerNumSlots or (C_Container and C_Container.GetContainerNumSlots)
local GetContainerItemID = GetContainerItemID or (C_Container and C_Container.GetContainerItemID)
local GetContainerItemLink = GetContainerItemLink or (C_Container and C_Container.GetContainerItemLink)
local GetDetailedItemLevelInfo = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
local GetItemCount = (C_Item and function(info, includeBank, includeUses, includeReagentBank, includeAccountBank)
	if info then
		return C_Item.GetItemCount(info, includeBank or false, includeUses or false, includeReagentBank or true, includeAccountBank or true)
	end
end) or GetItemCount
local GetItemInfo = GetItemInfo or (C_Item and C_Item.GetItemInfo)
local GetItemInfoInstant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)
local GetItemInventorySlotInfo = GetItemInventorySlotInfo or (C_Item and C_Item.GetItemInventorySlotInfo)
local GetItemSpell = GetItemSpell or (C_Item and C_Item.GetItemSpell)
local GetMouseFocus = GetMouseFocus or (GetMouseFoci and (function()
	local frames = GetMouseFoci()
	return frames and frames[1];
end))
local GetNumTalentTabs = GetNumTalentTabs or GetNumSpecializations
local GetSpecialization = GetSpecialization or (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization)
local GetSpecializationInfo = GetSpecializationInfo or (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo)
local InterfaceOptions_AddCategory = InterfaceOptions_AddCategory or function(frame, addOn, position)
	frame.OnCommit = frame.okay
	frame.OnDefault = frame.default
	frame.OnRefresh = frame.refresh

	if frame.parent then
		local category = Settings.GetCategory(frame.parent)
		local subcategory, layout = Settings.RegisterCanvasLayoutSubcategory(category, frame, frame.name)
		return subcategory, category
	else
		local category, layout = Settings.RegisterCanvasLayoutCategory(frame, frame.name, frame.name)
		Settings.RegisterAddOnCategory(category)
		return category
	end
end
local InterfaceOptionsFrame_OpenToCategory = InterfaceOptionsFrame_OpenToCategory or Settings.OpenToCategory
local IsPlayerSpell = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell
local PickupContainerItem = PickupContainerItem or (C_Container and C_Container.PickupContainerItem)
local UseContainerItem = UseContainerItem or (C_Container and C_Container.UseContainerItem)
ITEM_UNIQUE_EQUIPPABLE_SANITIZED_PATTERN = select(1,string.gsub(ITEM_UNIQUE_EQUIPPABLE,"%-","%%-"))
TyGearWouldRoll = "nil"
TyGearSomeItemDataIsMissing = nil
TyGearFirstEquippableBagSlot = ContainerIDToInventoryID(1) or 20
TyGearLastEquippableBagSlot = ContainerIDToInventoryID(math.min(NUM_BAG_SLOTS or 4, 4)) or (TyGearFirstEquippableBagSlot + 3)
-- Dedicated reagent bags (INVTYPE_REAGENTBAG / subclass 11) only fit the reagent bag slot.
-- Profession and soul bags (subclass 1..10) may fill that slot or a normal bag slot.
-- PutItemInBag needs the reagent bag button's id: GetInventorySlotInfo("ReagentBag0Slot"),
-- CONTAINER_BAG_OFFSET+5, 24 when the offset is still 19, or 35 after bag slots moved to 31-35.
-- A classic ContainerIDToInventoryID(5) is a bank bag and must not be passed to PutItemInBag.
local function TyGearInventorySlotIsBankBag(slot)
	if not slot then return false end
	local bankOffset = BANK_CONTAINER_INVENTORY_OFFSET
	local bankCount = (NUM_BANKBAGSLOTS or 7) + 2
	if type(bankOffset) == "number" and bankOffset >= 40 and slot >= bankOffset and slot < bankOffset + bankCount then
		return true
	end
	return slot >= 63 and slot <= 98
end

local function TyGearInventorySlotIsGear(slot)
	return type(slot) == "number"
		and INVSLOT_FIRST_EQUIPPED
		and INVSLOT_LAST_EQUIPPED
		and slot >= INVSLOT_FIRST_EQUIPPED
		and slot <= INVSLOT_LAST_EQUIPPED
end

local function TyGearSlotIsOneOfFourNormalBags(slot)
	local first = TyGearFirstEquippableBagSlot
	return type(slot) == "number" and type(first) == "number" and slot >= first and slot <= first + 3
end

-- Character bag inventory ids. Classic uses 20-23. Current clients use 31-34. The reagent slot is the one after those.
local function TyGearSlotIsKnownNormalBag(slot)
	if TyGearSlotIsOneOfFourNormalBags(slot) then return true end
	return type(slot) == "number" and ((slot >= 20 and slot <= 23) or (slot >= 31 and slot <= 34))
end

TyGearReagentBagContainer = nil
TyGearReagentBagSlot = nil
TyGearReagentBagButtonID = nil
TyGearReagentBagSlotOverride = nil
TyGearEquippableBagSlots = {}

local function TyGearButtonPutID(button)
	if not button or not button.GetID then return nil end
	local id = button:GetID()
	if type(id) ~= "number" or id <= 0 then return nil end
	if issecretvalue and issecretvalue(id) then return nil end
	return id
end

local function TyGearFrameName(frame)
	local name = frame and frame.GetName and frame:GetName()
	if type(name) ~= "string" or name == "" then return nil end
	if issecretvalue and issecretvalue(name) then return nil end
	return name
end

local function TyGearButtonBagID(button)
	if not button or not button.GetBagID then return nil end
	local bagID = button:GetBagID()
	if type(bagID) ~= "number" or bagID <= 0 then return nil end
	if issecretvalue and issecretvalue(bagID) then return nil end
	return bagID
end

-- Lower is better. The bag bar button is what a click passes to PutItemInBag.
local function TyGearReagentButtonRank(button)
	if not button or not button.GetID then return nil end
	local name = TyGearFrameName(button) or ""
	if string.find(name, "CharacterReagentBag", 1, true) then return 1 end
	if string.find(name, "ReagentBag", 1, true) then return 2 end
	if button.commandName == "TOGGLEREAGENTBAG1" then return 3 end
	if string.find(name, "Reagent", 1, true) then return 4 end
	if TyGearButtonBagID(button) == 5 then return 5 end
end

local function TyGearConsiderReagentButton(button, bestRank, bestButton, bestID, bestBag)
	local rank = TyGearReagentButtonRank(button)
	if not rank then return bestRank, bestButton, bestID, bestBag end
	local id = TyGearButtonPutID(button)
	if not id then return bestRank, bestButton, bestID, bestBag end
	local bagID = TyGearButtonBagID(button)
	local better = (not bestRank) or rank < bestRank
	if (not better) and rank == bestRank and TyGearSlotIsOneOfFourNormalBags(bestID) and not TyGearSlotIsOneOfFourNormalBags(id) then
		better = true
	end
	if better then
		return rank, button, id, bagID
	end
	return bestRank, bestButton, bestID, bestBag
end

-- The id Blizzard passes to PutItemInBag when the reagent bag button is clicked.
local function TyGearFindReagentBagButton()
	local bestRank, bestButton, bestID, bestBag
	local function consider(button)
		bestRank, bestButton, bestID, bestBag = TyGearConsiderReagentButton(button, bestRank, bestButton, bestID, bestBag)
	end
	local names = {
		"CharacterReagentBag0Slot",
		"CharacterReagentBagSlot",
		"ReagentBag0Slot",
		"MainMenuBarReagentBagButton",
	}
	for _, name in ipairs(names) do
		consider(_G[name])
	end
	if bestButton and bestRank <= 2 then
		return bestButton, bestID, bestBag
	end
	local roots = {
		_G.BagsBar,
		_G.MainMenuBarBagButtons,
		_G.MainMenuBarArtFrame,
		_G.CharacterBag0Slot and _G.CharacterBag0Slot.GetParent and _G.CharacterBag0Slot:GetParent(),
		_G.MainMenuBarBackpackButton and _G.MainMenuBarBackpackButton.GetParent and _G.MainMenuBarBackpackButton:GetParent(),
	}
	local function walk(frame, depth)
		if not frame or depth > 5 or not frame.GetChildren then return end
		local children = { frame:GetChildren() }
		for _, child in ipairs(children) do
			consider(child)
			walk(child, depth + 1)
		end
	end
	local seen = {}
	for _, root in ipairs(roots) do
		if root and not seen[root] then
			seen[root] = true
			consider(root)
			walk(root, 1)
		end
	end
	if not bestButton and EnumerateFrames then
		local frame = EnumerateFrames()
		local n = 0
		while frame and n < 5000 do
			n = n + 1
			consider(frame)
			if bestRank and bestRank <= 2 then break end
			frame = EnumerateFrames(frame)
		end
	end
	if bestButton then
		return bestButton, bestID, bestBag
	end
end

local function TyGearInventorySlotInfoID(slotName)
	if type(slotName) ~= "string" then return nil end
	local getters = {}
	if C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo then
		table.insert(getters, C_PaperDollInfo.GetInventorySlotInfo)
	end
	if GetInventorySlotInfo then
		table.insert(getters, GetInventorySlotInfo)
	end
	for _, getter in ipairs(getters) do
		local ok, id = pcall(getter, slotName)
		if ok and type(id) == "number" and id > 0 and not (issecretvalue and issecretvalue(id)) then
			return id
		end
	end
end

-- The global may be nil at file load. Look it up again once the container API exists.
local function TyGearContainerToInventoryID(container)
	local fn = ContainerIDToInventoryID
	if (not fn) and C_Container and C_Container.ContainerIDToInventoryID then
		fn = C_Container.ContainerIDToInventoryID
	end
	if not fn or not container then return nil end
	local ok, slot = pcall(fn, container)
	if ok and type(slot) == "number" and slot > 0 and not (issecretvalue and issecretvalue(slot)) then
		return slot
	end
end

local function TyGearRefreshNormalBagSlotRange()
	local normalBags = math.min(NUM_BAG_SLOTS or 4, 4)
	local first = TyGearContainerToInventoryID(1)
	local last = TyGearContainerToInventoryID(normalBags)
	if not first or not last then return false end
	if TyGearInventorySlotIsBankBag(first) or TyGearInventorySlotIsBankBag(last) then return false end
	if TyGearInventorySlotIsGear(first) or last < first then return false end
	local changed = first ~= TyGearFirstEquippableBagSlot or last ~= TyGearLastEquippableBagSlot
	TyGearFirstEquippableBagSlot = first
	TyGearLastEquippableBagSlot = last
	return changed
end

local function TyGearRebuildEquippableBagSlots()
	TyGearEquippableBagSlots = {}
	local normalBags = math.min(NUM_BAG_SLOTS or 4, 4)
	for i = 1, normalBags do
		if i ~= TyGearReagentBagContainer then
			local invSlot = TyGearFirstEquippableBagSlot + i - 1
			if invSlot ~= TyGearReagentBagSlot and not TyGearInventorySlotIsGear(invSlot) then
				table.insert(TyGearEquippableBagSlots, invSlot)
			end
		end
	end
	TyGearLastManagedGearSlot = (TyGearReagentBagSlot and math.max(TyGearLastEquippableBagSlot, TyGearReagentBagSlot)) or TyGearLastEquippableBagSlot
end

-- Ids worth giving to PutItemInBag, best first. The button id is what a click on the reagent slot uses.
-- Classic offset 19 makes that id 24. After bag slots moved, it is 35. Try each one that is not a normal or bank bag.
local function TyGearCollectReagentBagSlotCandidates()
	local list = {}
	local seen = {}
	local function add(id, trustButton)
		if type(id) ~= "number" or id <= 0 or seen[id] then return end
		if issecretvalue and issecretvalue(id) then return end
		if TyGearInventorySlotIsGear(id) then return end
		if not trustButton then
			if TyGearInventorySlotIsBankBag(id) then return end
			if TyGearSlotIsKnownNormalBag(id) then return end
		end
		seen[id] = true
		table.insert(list, id)
	end
	-- Confirmed in game on WoW Forever: PutItemInBag(35) equips the cursor item into the reagent bag slot.
	add(35, true)
	if TyGearReagentBagSlotOverride and not (IS_WOW_FOREVER and TyGearReagentBagSlotOverride ~= 35) then
		add(TyGearReagentBagSlotOverride, true)
	end
	if TyGearReagentBagButtonID then
		add(TyGearReagentBagButtonID, true)
	end
	add(TyGearInventorySlotInfoID("ReagentBag0Slot"), false)
	add(TyGearInventorySlotInfoID("REAGENTBAG0SLOT"), false)
	local container = TyGearReagentBagContainer or 5
	local offset = (type(CONTAINER_BAG_OFFSET) == "number" and CONTAINER_BAG_OFFSET) or 19
	add(offset + container, false)
	add(19 + container, false)
	add(30 + container, false)
	if container == 5 then
		add(35, false)
	end
	add(TyGearContainerToInventoryID(container), false)
	return list
end

function TyGearReagentBagSlotCandidates()
	return TyGearCollectReagentBagSlotCandidates()
end

-- Bag buttons and ContainerIDToInventoryID can be missing while this file loads. Resolve again at login and before each scan.
function TyGearRefreshReagentBagSlot()
	local hasReagentSlot = IS_WOW_FOREVER
		or (type(TOC_VERSION_CURRENT) == "number" and TOC_VERSION_CURRENT >= TOC_VERSION_DF)
		or (NUM_REAGENTBAG_SLOTS and NUM_REAGENTBAG_SLOTS > 0)
	if not hasReagentSlot then
		TyGearReagentBagContainer = nil
		TyGearReagentBagSlot = nil
		TyGearRebuildEquippableBagSlots()
		return
	end
	local rangeChanged = TyGearRefreshNormalBagSlotRange()
	local button, buttonID, buttonBag = TyGearFindReagentBagButton()
	TyGearReagentBagButton = button
	local previousButton = TyGearReagentBagButtonID
	local previousContainer = TyGearReagentBagContainer
	local previousSlot = TyGearReagentBagSlot
	TyGearReagentBagButtonID = buttonID
	-- Forever's reagent bag is container 5. An Enum.BagIndex.ReagentBag that points at a bank bag is not it.
	local container = 5
	if type(buttonBag) == "number" and buttonBag >= 1 and buttonBag <= 6 then
		container = buttonBag
	elseif (not IS_WOW_FOREVER) and Enum and Enum.BagIndex and type(Enum.BagIndex.ReagentBag) == "number" then
		container = Enum.BagIndex.ReagentBag
	end
	TyGearReagentBagContainer = container
	local candidates = TyGearCollectReagentBagSlotCandidates()
	local slot
	for _, id in ipairs(candidates) do
		if not TyGearSlotIsKnownNormalBag(id) then
			slot = id
			break
		end
	end
	slot = slot or candidates[1]
	-- Forever's reagent bag button takes PutItemInBag(35). Use that id for reads and equips.
	if IS_WOW_FOREVER then
		slot = 35
	end
	local slotChanged = slot ~= previousSlot or container ~= previousContainer or buttonID ~= previousButton or rangeChanged
	if not slotChanged and TyGearEquippableBagSlots[1] then
		return
	end
	TyGearReagentBagSlot = slot
	TyGearRebuildEquippableBagSlots()
	if slotChanged then
		TyGearWipeTable(TyGearValidGearSlotsCache)
		TyGearWipeTable(TyGearSetSlotsCache)
	end
end

function TyGearAdoptReagentBagSlot(id)
	if type(id) ~= "number" or id <= 0 then return end
	if TyGearSlotIsKnownNormalBag(id) then return end
	if id == TyGearReagentBagSlot and id == TyGearReagentBagSlotOverride then return end
	TyGearReagentBagSlotOverride = id
	TyGearRefreshReagentBagSlot()
end

TyGearRefreshReagentBagSlot()

-- Container (class 1) subclasses from GetItemInfoInstant / Enum.ItemContainerSubclass.
local REAGENT_BAG_SUBCLASS_ID = 11 -- Enum.ItemContainerSubclass.ReagentBag
local SOUL_BAG_SUBCLASS_ID = 1 -- Soul Bag (Warlock soul shards)
local FIRST_PROFESSION_BAG_SUBCLASS_ID = 1 -- Soul .. Cooking / Tackle (1..10)
local LAST_PROFESSION_BAG_SUBCLASS_ID = 10

function TyGearIsSoulBag(info)
	if not info then return nil end
	if info.isSoulBag then return 1 end
	if info.classID == Enum.ItemClass.Container and info.subclassID == SOUL_BAG_SUBCLASS_ID then
		return 1
	end
end

-- Dedicated reagent bags: INVTYPE_REAGENTBAG and/or container subclass 11.
function TyGearIsDedicatedReagentBag(classID, subclassID, equipLoc)
	if classID ~= (Enum and Enum.ItemClass and Enum.ItemClass.Container) then return nil end
	if equipLoc == "INVTYPE_REAGENTBAG" then return 1 end
	if subclassID == REAGENT_BAG_SUBCLASS_ID then return 1 end
	local reagentSubclass = Enum and Enum.ItemContainerSubclass and (Enum.ItemContainerSubclass.ReagentBag or Enum.ItemContainerSubclass.Reagent)
	if reagentSubclass and subclassID == reagentSubclass then return 1 end
end

-- Profession and soul bags Forever allows in the reagent slot (subclass 1..10).
function TyGearIsProfessionOrSoulBag(classID, subclassID)
	if classID ~= (Enum and Enum.ItemClass and Enum.ItemClass.Container) then return nil end
	if subclassID and subclassID >= FIRST_PROFESSION_BAG_SUBCLASS_ID and subclassID <= LAST_PROFESSION_BAG_SUBCLASS_ID then
		return 1
	end
end

function TyGearIsReagentBag(info)
	if not info then return nil end
	if info.isReagentBag then return 1 end
	return TyGearIsDedicatedReagentBag(info.classID, info.subclassID, info.equipLoc)
end

-- Profession/soul bags that may fill an empty reagent slot. Dedicated reagent bags use TyGearIsReagentBag.
function TyGearUsesReagentBagSlot(info)
	if not TyGearReagentBagSlot or not info or TyGearIsReagentBag(info) then return nil end
	if IS_WOW_FOREVER and TyGearIsProfessionOrSoulBag(info.classID, info.subclassID) then
		return 1
	end
end

-- Reagent slot first, then the normal bag slots. The first empty slot wins a tie, so the reagent slot is preferred.
function TyGearReagentAndNormalBagSlots()
	if not TyGearReagentBagSlot then
		return TyGearEquippableBagSlots
	end
	local slots = { TyGearReagentBagSlot }
	for _, slot in ipairs(TyGearEquippableBagSlots) do
		if slot ~= TyGearReagentBagSlot then
			table.insert(slots, slot)
		end
	end
	return slots
end

function TyGearBagSlotsForItem(info)
	-- INVTYPE_REAGENTBAG is restricted to the reagent slot.
	if TyGearIsReagentBag(info) then
		return TyGearReagentBagSlot and { TyGearReagentBagSlot } or nil
	end
	-- Profession/soul bags fill an empty reagent slot; they are not scored as general bags.
	if TyGearUsesReagentBagSlot(info) then
		return TyGearReagentBagSlot and { TyGearReagentBagSlot } or nil
	end
	return TyGearEquippableBagSlots
end

function TyGearIsManagedGearSlot(slot)
	if not slot then return nil end
	if slot >= INVSLOT_FIRST_EQUIPPED and slot <= INVSLOT_LAST_EQUIPPED then
		return 1
	end
	if slot >= TyGearFirstEquippableBagSlot and slot <= TyGearLastEquippableBagSlot then
		return 1
	end
	if TyGearReagentBagSlot and slot == TyGearReagentBagSlot then
		return 1
	end
end

--equipment slots offered in Locked gear slots; tabard is the virtual 2H slot, shirts are not scored, and bags are not lockable there
function TyGearIsLockableGearSlot(slot)
	if not slot then return nil end
	if slot == INVSLOT_TABARD or slot == INVSLOT_BODY then return nil end
	if slot >= INVSLOT_FIRST_EQUIPPED and slot <= INVSLOT_LAST_EQUIPPED then
		return 1
	end
end

-- bag index (container id) for an equipped bag inventory slot, or nil for non-bags
function TyGearGetContainerForEquippedBagSlot(invSlot)
	if TyGearReagentBagSlot and invSlot == TyGearReagentBagSlot then
		return TyGearReagentBagContainer
	end
	if invSlot and invSlot >= TyGearFirstEquippableBagSlot and invSlot <= TyGearLastEquippableBagSlot then
		return invSlot - TyGearFirstEquippableBagSlot + 1
	end
end

-- backpack through the normal bags, plus the reagent bag when it is the next container
function TyGearGetLastBagToScan()
	local lastBag = NUM_BAG_SLOTS or 0
	if TyGearReagentBagContainer == lastBag + 1 then
		return TyGearReagentBagContainer
	end
	return lastBag
end

function TyGearGetReagentBagSlotName()
	if GetItemSubClassInfo and Enum and Enum.ItemClass and Enum.ItemClass.Container then
		local ok, name = pcall(GetItemSubClassInfo, Enum.ItemClass.Container, REAGENT_BAG_SUBCLASS_ID)
		if ok and type(name) == "string" and name ~= "" then
			return name
		end
	end
	return "Reagent Bag"
end

function TyGearAssignReagentBagSlots(info)
	if not info or not TyGearIsReagentBag(info) then return end
	info.isReagentBag = 1
	info.isGear = 1
	if info.invType == 0 and Enum and Enum.InventoryType and Enum.InventoryType.IndexBagType then
		info.invType = Enum.InventoryType.IndexBagType
	end
	TyGearRefreshReagentBagSlot()
	info.validGearSlots = TyGearBagSlotsForItem(info)
	info.numValidGearSlots = 0
	if info.validGearSlots then
		for _ in pairs(info.validGearSlots) do
			info.numValidGearSlots = info.numValidGearSlots + 1
		end
	end
	if info.numValidGearSlots == 0 then
		info.validGearSlots = nil
		info.usable = nil
		return
	end
	-- Keep-list bags may still fill an empty reagent slot; only true ignores stay unusable.
	if not info.ignored and not TyGearIsItemIgnored(info) then
		local reason = info.reason
		local tooltipBlocked = type(reason) == "string" and (
			string.find(reason, "invalid item", 1, true)
			or string.find(reason, "restricted", 1, true)
			or string.find(reason, "not yet available", 1, true)
		)
		if (not info.unusable) or (not reason) or tooltipBlocked then
			info.unusable = nil
			info.usable = 1
			if tooltipBlocked then
				info.reason = nil
			end
		end
	end
end

--initialize gear slot names table
TyGearSlotNames = {}
--PaperDollItemsFrame may not exist yet when this file loads (e.g. on WoW Forever)
for _,v in pairs(PaperDollItemsFrame and {PaperDollItemsFrame:GetChildren()} or {}) do
	if v.GetID and v.GetName then
		local slotID = v:GetID()
		if slotID >= INVSLOT_FIRST_EQUIPPED and slotID <= INVSLOT_LAST_EQUIPPED then
			TyGearSlotNames[slotID] = _G[strupper(strsub(v:GetName(), 10))]
		end
	end
end

function TyGearSerializeTable(val, name, skipnewlines, depth)
	skipnewlines = skipnewlines or false
	depth = depth or 0

	local tmp = string.rep(" ", depth)

	if name then tmp = tmp .. name .. " = " end

	if type(val) == "table" then
		tmp = tmp .. "{" .. (not skipnewlines and "\n" or "")

		for k, v in pairs(val) do
			tmp =  tmp .. TyGearSerializeTable(v, k, skipnewlines, depth + 1) .. "," .. (not skipnewlines and "\n" or "")
		end

		tmp = tmp .. string.rep(" ", depth) .. "}"
	elseif type(val) == "number" then
		tmp = tmp .. tostring(val)
	elseif type(val) == "string" then
		tmp = tmp .. string.format("%q", val)
	elseif type(val) == "boolean" then
		tmp = tmp .. (val and "true" or "false")
	else
		tmp = tmp .. "\"[inserializeable datatype:" .. type(val) .. "]\""
	end

	return tmp
end

function TyGearStringHash(text)
	local counter = 1
	local len = string.len(text)
	for i = 1, len, 3 do
		counter = math.fmod(counter*8161, 4294967279) +  -- 2^32 - 17: Prime!
		(string.byte(text,i)*16776193) +
		((string.byte(text,i+1) or (len-i+256))*8372226) +
		((string.byte(text,i+2) or (len-i+256))*3932164)
	end
	return math.fmod(counter, 4294967291) -- 2^32 - 5: Prime (and different from the prime in the loop)
end

--names of verbosity levels
local verbosityNames = {
	[0] = "errors",
	"info",
	"details",
	"debug",
}
-- set default value if key unknown
setmetatable(verbosityNames, {__index = function () return "funky" end})

function TyGearGetAllowedVerbosityName(allowedverbosity)
	return verbosityNames[allowedverbosity]
end

function TyGearGetAllowedVerbosityLabel(allowedverbosity)
	local name = verbosityNames[allowedverbosity]
	if name == "funky" then
		return tostring(allowedverbosity)
	end
	return L[string.format("%d: %s", allowedverbosity, name)]
end

function TyGearGetAllowedVerbosityOptions()
	local options = {}
	for level = 0, 3 do
		table.insert(options, {
			["label"] = TyGearGetAllowedVerbosityLabel(level),
			["value"] = level,
		})
	end
	return options
end

local QUALITY_COLOR_HEX = {
	[0] = "9d9d9d", -- poor
	[1] = "ffffff", -- common
	[2] = "1eff00", -- uncommon
	[3] = "0070dd", -- rare
	[4] = "a335ee", -- epic
	[5] = "ff8000", -- legendary
	[6] = "e6cc80", -- artifact
	[7] = "00ccff", -- heirloom
}

local ENGLISH_CLASS_NAMES = {
	WARRIOR = "Warrior",
	PALADIN = "Paladin",
	HUNTER = "Hunter",
	ROGUE = "Rogue",
	PRIEST = "Priest",
	DEATHKNIGHT = "Death Knight",
	SHAMAN = "Shaman",
	MAGE = "Mage",
	WARLOCK = "Warlock",
	MONK = "Monk",
	DRUID = "Druid",
	DEMONHUNTER = "Demon Hunter",
	EVOKER = "Evoker",
}

--longer rarity words first so "greens" is not split into a colored "green"
local QUALITY_WORDS = {
	{ quality = 2, words = { "uncommons", "uncommon", "ungewöhnlich", "ungewoehnlich", "greens", "green", "grüne", "gruene", "grün", "gruen" } },
	{ quality = 3, words = { "rares", "rare", "selten", "blues", "blue", "blaue", "blau" } },
	{ quality = 4, words = { "purples", "purple", "lila", "epics", "epic", "epische", "episch" } },
	{ quality = 0, words = { "greys", "grey", "gray", "graue", "grau" } },
	{ quality = 1, words = { "commons", "common", "gewöhnlich", "gewoehnlich", "whites", "white", "weiße", "weisse", "weiß", "weiss" } },
	{ gold = true, words = { "golds", "gold" } },
}

local function colorMarkup(color, fallbackHex)
	if color then
		if color.GenerateHexColorMarkup then
			return color:GenerateHexColorMarkup()
		end
		if type(color.colorStr) == "string" then
			local hex = color.colorStr
			if hex:sub(1, 2) == "|c" then return hex end
			if #hex == 6 then hex = "ff"..hex end
			return "|c"..hex
		end
		if color.r ~= nil and color.g ~= nil and color.b ~= nil then
			return string.format("|cff%02x%02x%02x", math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5), math.floor(color.b * 255 + 0.5))
		end
	end
	if fallbackHex then
		return "|cff"..fallbackHex
	end
end

local function qualityMarkup(quality)
	local entry = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	local color = entry and (entry.color or entry) or nil
	if entry and entry.hex then return entry.hex end
	return colorMarkup(color, QUALITY_COLOR_HEX[quality] or "ffffff")
end

local function asciiLetterAt(text, index)
	if index < 1 or index > #text then return false end
	local byte = text:byte(index)
	return (byte >= 65 and byte <= 90) or (byte >= 97 and byte <= 122)
end

local function insideColorCode(text, position)
	local last = nil
	local i = 1
	while i < position do
		local colorStart = text:find("|c", i, true)
		local colorEnd = text:find("|r", i, true)
		if colorStart and colorStart < position and (not colorEnd or colorStart < colorEnd) then
			last = "c"
			i = colorStart + 2
		elseif colorEnd and colorEnd < position then
			last = "r"
			i = colorEnd + 2
		else
			break
		end
	end
	return last == "c"
end

local function colorizeWord(text, word, markup)
	if not text or text == "" or not word or word == "" then return text end
	local lowerText = text:lower()
	local lowerWord = word:lower()
	local parts = {}
	local i = 1
	while i <= #text do
		local startAt, endAt = lowerText:find(lowerWord, i, true)
		if not startAt then
			parts[#parts + 1] = text:sub(i)
			break
		end
		if not asciiLetterAt(text, startAt - 1) and not asciiLetterAt(text, endAt + 1) and not insideColorCode(text, startAt) then
			parts[#parts + 1] = text:sub(i, startAt - 1)
			parts[#parts + 1] = markup
			parts[#parts + 1] = text:sub(startAt, endAt)
			parts[#parts + 1] = "|r"
			i = endAt + 1
		else
			parts[#parts + 1] = text:sub(i, endAt)
			i = endAt + 1
		end
	end
	return table.concat(parts)
end

---Colors class names and item-quality words the way the WoW UI does.
function TyGearColorize(text)
	if type(text) ~= "string" or text == "" then return text end
	local classNames = TyGearColorizeClassNamesCache
	if not classNames then
		classNames = {}
		for token, english in pairs(ENGLISH_CLASS_NAMES) do
			classNames[#classNames + 1] = { token = token, name = english }
			local localized = TyGearClassList and TyGearClassList[token]
			if localized and localized ~= english then
				classNames[#classNames + 1] = { token = token, name = localized }
			end
		end
		table.sort(classNames, function(a, b) return #a.name > #b.name end)
		TyGearColorizeClassNamesCache = classNames
	end
	for _, entry in ipairs(classNames) do
		local markup = colorMarkup(RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.token], nil)
		if markup then
			text = colorizeWord(text, entry.name, markup)
		end
	end
	for _, group in ipairs(QUALITY_WORDS) do
		local markup = group.gold and "|cffffd100" or qualityMarkup(group.quality)
		for _, word in ipairs(group.words) do
			text = colorizeWord(text, word, markup)
		end
	end
	return text
end

--printing function to check allowed verbosity level
function TyGearPrint(text, verbosity)
	if verbosity == nil then verbosity = 0 end
	if TyGearDB.AllowedVerbosity ~= nil and verbosity > TyGearDB.AllowedVerbosity then
		return
	end
	-- The fishing-hold sentence is the chat line Ty sees. Gate it here so a scan,
	-- cast, loot, or any later caller cannot reprint it inside the 15-minute window.
	if type(text) == "string" and TyGearFishingHoldWarningMessage and TyGearShouldPrintFishingHoldWarning then
		if string.find(text, TyGearFishingHoldWarningMessage, 1, true) and (not TyGearShouldPrintFishingHoldWarning()) then
			return
		end
	end
	print(TyGearColorize(text))
end

--Map ping, by file id. Forever plays this id, and it is not the level-up, quest, or loot cue.
local TyGearUpgradeChimeFile = 567416
local TyGearUpgradeChimeFileName = "MapPing"

function TyGearGetUpgradeChimeFileName()
	return TyGearUpgradeChimeFileName
end

--Pleasant confirmation chime when TyGear finishes equipping an upgrade (e.g. after winning a party loot roll).
function TyGearPlayUpgradeEquippedChime(force)
	if not force and TyGearDB and TyGearDB.PlayUpgradeChime == false then return end
	if PlaySoundFile then
		pcall(PlaySoundFile, TyGearUpgradeChimeFile, "Master")
	end
end

--initialize table for storing saved variables
--TyGearDB is shared by every character. Specialization override is stored separately
--in TyGearCharDB so an alt does not inherit the main's spec.
if (not TyGearDB) then TyGearDB = {} end
if (not TyGearCharDB) then TyGearCharDB = {} end

function TyGearSettingsTable(optionName)
	if optionName == "Override" or optionName == "OverrideSpec"
	or optionName == "SecondarySpec" or optionName == "SecondarySpecName" then
		return TyGearCharDB
	end
	return TyGearDB
end

function TyGearInitializeCharacterSettings()
	if not TyGearCharDB then TyGearCharDB = {} end
	-- Copy a spec saved by an older build in the shared table before that copy is dropped.
	-- Do this before filling defaults, or a missing character key is stuck at the default
	-- and the saved choice is deleted.
	if TyGearDB then
		TyGearAdoptCharacterSpecSettings(TyGearCharDB, TyGearDB)
	end
	if TyGearCharDB.Override == nil then
		TyGearCharDB.Override = false
	end
	if TyGearCharDB.OverrideSpec == nil or TyGearCharDB.OverrideSpec == "" then
		TyGearCharDB.OverrideSpec = TyGearGetDefaultOverrideSpec()
	else
		TyGearCharDB.OverrideSpec = TyGearEnsurePlayerClassSpecSetting(TyGearCharDB.OverrideSpec, TyGearGetDefaultOverrideSpec())
	end
	if TyGearCharDB.SecondarySpec == nil then
		TyGearCharDB.SecondarySpec = false
	end
	if TyGearCharDB.SecondarySpecName == nil or TyGearCharDB.SecondarySpecName == "" then
		TyGearCharDB.SecondarySpecName = TyGearGetDefaultSecondarySpec()
	else
		TyGearCharDB.SecondarySpecName = TyGearEnsurePlayerClassSpecSetting(TyGearCharDB.SecondarySpecName, TyGearGetDefaultSecondarySpec())
	end
	if not TyGearCharDB.IgnoredGearSlots then
		TyGearCharDB.IgnoredGearSlots = TyGearGetDefaultIgnoredGearSlots()
	end
	if not TyGearCharDB.IgnoredItemIDs then TyGearCharDB.IgnoredItemIDs = {} end
	--older builds could opt unmeasurable Forever gear back into evaluation; that toggle is gone
	TyGearCharDB.UnmeasurableGearDisabled = nil
	if not TyGearCharDB.DiscoveredUnmeasurableGear then TyGearCharDB.DiscoveredUnmeasurableGear = {} end
end

--fill class lists for lookups later
local playerIsFemale = (function()
	local loc = TyGearPlayerLocationFromUnit("player")
	if not loc or not C_PlayerInfo or not C_PlayerInfo.GetSex then return false end
	return C_PlayerInfo.GetSex(loc) == 1
end)()
if _G.FillLocalizedClassList then
	TyGearClassList = {}
	FillLocalizedClassList(TyGearClassList, playerIsFemale)
else
	TyGearClassList = LocalizedClassList(playerIsFemale)
end
if not TyGearClassList["DEATHKNIGHT"] then TyGearClassList["DEATHKNIGHT"] = "Death Knight" end
if not TyGearClassList["DEMONHUNTER"] then TyGearClassList["DEMONHUNTER"] = "Demon Hunter" end
if not TyGearClassList["EVOKER"] then TyGearClassList["EVOKER"] = "Evoker" end
if not TyGearClassList["MONK"] then TyGearClassList["MONK"] = "Monk" end
TyGearReverseClassList = {}
for k, v in pairs(TyGearClassList) do
	TyGearReverseClassList[v] = k
end

TyGearClassIDList = {
	[1] = {
		fileName="WARRIOR",
		localizedName=TyGearClassList["WARRIOR"]
	},
	[2] = {
		fileName="PALADIN",
		localizedName=TyGearClassList["PALADIN"]
	},
	[3] = {
		fileName="HUNTER",
		localizedName=TyGearClassList["HUNTER"]
	},
	[4] = {
		fileName="ROGUE",
		localizedName=TyGearClassList["ROGUE"]
	},
	[5] = {
		fileName="PRIEST",
		localizedName=TyGearClassList["PRIEST"]
	},
	[6] = {
		fileName="DEATHKNIGHT",
		localizedName=TyGearClassList["DEATHKNIGHT"]
	},
	[7] = {
		fileName="SHAMAN",
		localizedName=TyGearClassList["SHAMAN"]
	},
	[8] = {
		fileName="MAGE",
		localizedName=TyGearClassList["MAGE"]
	},
	[9] = {
		fileName="WARLOCK",
		localizedName=TyGearClassList["WARLOCK"]
	},
	[10] = {
		fileName="MONK",
		localizedName=TyGearClassList["MONK"]
	},
	[11] = {
		fileName="DRUID",
		localizedName=TyGearClassList["DRUID"]
	},
	[12] = {
		fileName="DEMONHUNTER",
		localizedName=TyGearClassList["DEMONHUNTER"]
	},
	[13] = {
		fileName="EVOKER",
		localizedName=TyGearClassList["EVOKER"]
	}
}
TyGearReverseClassIDList = {}
for k, v in pairs(TyGearClassIDList) do
	TyGearReverseClassIDList[v.fileName] = {}
	TyGearReverseClassIDList[v.fileName].id = k
	TyGearReverseClassIDList[v.fileName].localizedName = v.localizedName
end

--initialize missing saved variables with default values; call only after PLAYER_ENTERING_WORLD
function TyGearInitializeDB(defaults, reset)
	if TyGearDB == nil or reset ~= nil then TyGearDB = {} end
	for k,v in pairs(defaults) do
		if _G["TyGearDB"][k] == nil then
			_G["TyGearDB"][k] = v
		end
	end
end

-- AutoLootRoll used to cover greens (and lower) and BoP blues together.
-- Copy that saved choice onto the split settings before defaults fill any gaps.
function TyGearMigrateAutoLootRoll()
	if type(TyGearDB) ~= "table" or TyGearDB.AutoLootRoll == nil then return end
	if TyGearDB.AutoRollOnGreens == nil then
		TyGearDB.AutoRollOnGreens = TyGearDB.AutoLootRoll
	end
	if TyGearDB.AutoRollOnBoPBlues == nil then
		TyGearDB.AutoRollOnBoPBlues = TyGearDB.AutoLootRoll
	end
	TyGearDB.AutoLootRoll = nil
end

-- tygear-bindroll:begin
TyGearBoERollModeOff = "off"
TyGearBoERollModeEvaluate = "evaluate"
TyGearBoERollModeNeed = "need"

-- AutoRollOnEpics and the rarity-only soulbind toggles used to cover both bind types.
-- BoE auto-roll checkboxes fold into BoEBlueRollMode / BoEEpicRollMode (off / evaluate / need).
function TyGearMigrateBindRollOptions()
	if type(TyGearDB) ~= "table" then return end
	local function copyOnce(oldKey, newKey)
		if TyGearDB[oldKey] ~= nil and TyGearDB[newKey] == nil then
			TyGearDB[newKey] = TyGearDB[oldKey]
		end
	end
	if TyGearDB.AutoRollOnEpics ~= nil then
		copyOnce("AutoRollOnEpics", "AutoRollOnBoPEpics")
		copyOnce("AutoRollOnEpics", "AutoRollOnBoEEpics")
		TyGearDB.AutoRollOnEpics = nil
	end
	if TyGearDB.AutoConfirmBindingBlues ~= nil then
		copyOnce("AutoConfirmBindingBlues", "AutoConfirmBindingBoPBlues")
		copyOnce("AutoConfirmBindingBlues", "AutoConfirmBindingBoEBlues")
		TyGearDB.AutoConfirmBindingBlues = nil
	end
	if TyGearDB.AutoConfirmBindingEpics ~= nil then
		copyOnce("AutoConfirmBindingEpics", "AutoConfirmBindingBoPEpics")
		copyOnce("AutoConfirmBindingEpics", "AutoConfirmBindingBoEEpics")
		TyGearDB.AutoConfirmBindingEpics = nil
	end
	local function foldBoEAutoRoll(autoKey, modeKey)
		local autoRoll = TyGearDB[autoKey]
		local mode = TyGearDB[modeKey]
		if autoRoll ~= nil then
			if autoRoll == true then
				if mode == nil then
					TyGearDB[modeKey] = TyGearBoERollModeEvaluate
				else
					TyGearDB[modeKey] = TyGearNormalizeBoERollMode(mode)
					if TyGearDB[modeKey] == TyGearBoERollModeOff then
						TyGearDB[modeKey] = TyGearBoERollModeEvaluate
					end
				end
			else
				TyGearDB[modeKey] = TyGearBoERollModeOff
			end
			TyGearDB[autoKey] = nil
		elseif mode ~= nil then
			TyGearDB[modeKey] = TyGearNormalizeBoERollMode(mode)
		end
	end
	foldBoEAutoRoll("AutoRollOnGreens", "GreenRollMode")
	foldBoEAutoRoll("AutoRollOnBoEBlues", "BoEBlueRollMode")
	foldBoEAutoRoll("AutoRollOnBoEEpics", "BoEEpicRollMode")
end

function TyGearNormalizeBoERollMode(mode)
	if mode == TyGearBoERollModeOff or mode == TyGearBoERollModeNeed or mode == TyGearBoERollModeEvaluate then
		return mode
	end
	-- Clicks used to store the radio label; map those back to the saved value.
	if type(mode) == "string" then
		local lowered = string.lower(mode)
		if lowered == "off" or lowered == "none" or lowered == "manual" or lowered == "don't roll" or lowered == "dont roll" or lowered == "do not roll" or lowered == "noroll" or lowered == "no roll" then
			return TyGearBoERollModeOff
		end
		if lowered == "need" or lowered == "always need" or lowered == "alwaysneed" then
			return TyGearBoERollModeNeed
		end
		if lowered == "evaluate" or lowered == "upgrade" or lowered == "need if upgrade" then
			return TyGearBoERollModeEvaluate
		end
		if L then
			if mode == L["Don't roll"] then return TyGearBoERollModeOff end
			if mode == L["Always Need"] then return TyGearBoERollModeNeed end
			if mode == L["Need if upgrade"] then return TyGearBoERollModeEvaluate end
		end
	end
	return TyGearBoERollModeEvaluate
end

function TyGearBoERollModeIsSelected(current, value)
	return TyGearNormalizeBoERollMode(current) == TyGearNormalizeBoERollMode(value)
end

function TyGearBoERollModeAutoRolls(mode)
	mode = TyGearNormalizeBoERollMode(mode)
	return mode == TyGearBoERollModeEvaluate or mode == TyGearBoERollModeNeed
end

-- Green gear, BoE blues, and BoE epics use the three-way menu. Other loot returns nil.
function TyGearGearRollModeForItem(rollItemInfo, db)
	db = db or TyGearDB
	if not rollItemInfo or type(db) ~= "table" then return end
	if rollItemInfo.isGear and rollItemInfo.rarity == 2 then
		return TyGearNormalizeBoERollMode(db.GreenRollMode)
	end
	if rollItemInfo.boe then
		if rollItemInfo.rarity == 3 then
			return TyGearNormalizeBoERollMode(db.BoEBlueRollMode)
		end
		if rollItemInfo.rarity == 4 then
			return TyGearNormalizeBoERollMode(db.BoEEpicRollMode)
		end
	end
end

function TyGearBoERollModeForItem(rollItemInfo, db)
	if not rollItemInfo or not rollItemInfo.boe then return end
	return TyGearGearRollModeForItem(rollItemInfo, db)
end

function TyGearShouldAlwaysNeedByRollMode(rollItemInfo, db)
	return TyGearGearRollModeForItem(rollItemInfo, db) == TyGearBoERollModeNeed
end

function TyGearShouldAlwaysNeedBoE(rollItemInfo, db)
	return TyGearShouldAlwaysNeedByRollMode(rollItemInfo, db)
end

-- BoE Need if upgrade NEEDs upgrades only. When the item is not an upgrade, leave the roll open
-- instead of greeding or passing. Uncommon gear always greeds non-upgrades, including BoE greens
-- (TyGearBoERollModeForItem would otherwise treat those like BoE blues/epics).
function TyGearShouldLeaveNonUpgradeByRollMode(rollItemInfo, db)
	if not rollItemInfo or rollItemInfo.rarity == 2 then
		return false
	end
	return TyGearBoERollModeForItem(rollItemInfo, db) == TyGearBoERollModeEvaluate
end

function TyGearShouldLeaveBoENonUpgradeRoll(rollItemInfo, db)
	return TyGearShouldLeaveNonUpgradeByRollMode(rollItemInfo, db)
end

-- Equip-bind confirmation by rarity and BoP vs BoE.
-- Unknown bind type uses the BoE checkbox: this dialog is the "binds when equipped" prompt.
-- The same cells also gate automatic equipping for uncommon/rare/epic gear.
-- Already-soulbound rares and epics that cannot be traded skip the cell: equipping them
-- does not bind them or end a loot-trade window.
function TyGearShouldAutoConfirmBinding(rarity, boe, bop, db)
	db = db or TyGearDB
	if type(db) ~= "table" or rarity == nil then return false end
	local useBoP = bop and not boe
	if rarity == 2 then
		if useBoP then return db.AutoConfirmBindingBoPGreens == true end
		return db.AutoConfirmBindingBoEGreens == true
	end
	if rarity == 3 then
		if useBoP then return db.AutoConfirmBindingBoPBlues == true end
		return db.AutoConfirmBindingBoEBlues == true
	end
	if rarity == 4 then
		if useBoP then return db.AutoConfirmBindingBoPEpics == true end
		return db.AutoConfirmBindingBoEEpics == true
	end
	return false
end

TyGearAutoEquipBindingOptions = {
	"AutoConfirmBindingBoPGreens",
	"AutoConfirmBindingBoEGreens",
	"AutoConfirmBindingCraftedGreens",
	"AutoConfirmBindingBoPBlues",
	"AutoConfirmBindingBoEBlues",
	"AutoConfirmBindingCraftedBlues",
	"AutoConfirmBindingBoPEpics",
	"AutoConfirmBindingBoEEpics",
	"AutoConfirmBindingCraftedEpics",
}

-- Login session only. Not written to SavedVariables, so a relog asks again.
TyGearCraftedGearLeftInBags = TyGearCraftedGearLeftInBags or {}
TyGearCraftedGearEquipAllowed = TyGearCraftedGearEquipAllowed or {}
TyGearCraftedGearAnnounced = TyGearCraftedGearAnnounced or {}

-- Lines after "Soulbound" that can still be the loot-trade timer.
TyGearOwnedBindTradeScan = 2

-- Static text before the %s in a global like BIND_TRADE_TIME_REMAINING.
function TyGearBindingFormatPrefix(pattern)
	if type(pattern) ~= "string" or pattern == "" then return nil end
	local prefix = string.match(pattern, "^(.-)%%[0-9%$]*s")
	if not prefix or prefix == "" then return nil end
	prefix = string.gsub(prefix, "%s+$", "")
	if prefix == "" then return nil end
	return prefix
end

function TyGearTextHasBindingPrefix(text, pattern)
	if type(text) ~= "string" or text == "" then return false end
	local prefix = TyGearBindingFormatPrefix(pattern)
	if not prefix then return false end
	return string.find(text, prefix, 1, true) ~= nil
end

function TyGearTextIsSoulbound(text)
	if type(text) ~= "string" or text == "" then return false end
	if type(ITEM_SOULBOUND) ~= "string" or ITEM_SOULBOUND == "" then return false end
	return string.find(text, ITEM_SOULBOUND, 1, true) ~= nil
end

function TyGearTextIsTradeableBind(text)
	return TyGearTextHasBindingPrefix(text, BIND_TRADE_TIME_REMAINING)
end

-- One tooltip line from an item the player already has. A secret line inside the
-- two lines after "Soulbound" hides the trade timer, so the item stays gated.
function TyGearNoteOwnedBindLine(info, text, secret)
	if type(info) ~= "table" then return end
	info._bindLines = (info._bindLines or 0) + 1
	local inBindArea = info._bindLines <= 8
	if secret then
		if inBindArea then
			info._secretBindLine = 1
		end
		if info._tradeLinesLeft and info._tradeLinesLeft > 0 then
			info.tradeableUnknown = 1
			info._tradeLinesLeft = 0
		end
		return
	end
	if inBindArea then
		info._readableBindLines = (info._readableBindLines or 0) + 1
	end
	if type(text) ~= "string" or text == "" then return end
	local soulbound = TyGearTextIsSoulbound(text)
	if soulbound then
		info.soulbound = 1
		info.bop = 1
		info._sawSoulboundText = 1
		info._tradeLinesLeft = TyGearOwnedBindTradeScan
	end
	if TyGearTextIsTradeableBind(text) then
		info.tradeable = 1
		info.tradeableUnknown = nil
	end
	if (not soulbound) and info._tradeLinesLeft and info._tradeLinesLeft > 0 then
		info._tradeLinesLeft = info._tradeLinesLeft - 1
	end
end

-- C_Item.IsBound covers a readable tooltip that never printed "Soulbound".
-- A secret or empty tooltip cannot prove the loot-trade line is absent.
function TyGearFinishOwnedBindFlags(info)
	if type(info) ~= "table" then return end
	local bindAreaReadable = (not info._secretBindLine)
		and info._readableBindLines and info._readableBindLines >= 3
	if (not info.soulbound) and (not info.boe) and info.itemLocation and C_Item and C_Item.IsBound then
		local ok, bound = pcall(C_Item.IsBound, info.itemLocation)
		if ok and bound == true then
			info.soulbound = 1
			info.bop = 1
			if not bindAreaReadable then
				info.tradeableUnknown = 1
			end
		end
	end
	info._bindLines = nil
	info._secretBindLine = nil
	info._readableBindLines = nil
	info._tradeLinesLeft = nil
	info._sawSoulboundText = nil
end

-- Rare/epic, already soulbound, and no loot-trade timer. Greens stay on their cells.
function TyGearItemIsBoundUntradeableBlueOrEpic(info)
	if not info or info.empty then return false end
	local rarity = info.rarity
	if rarity ~= 3 and rarity ~= 4 then return false end
	if not info.soulbound then return false end
	if info.tradeable or info.tradeableUnknown then return false end
	return true
end

function TyGearPlainTooltipText(text)
	if type(text) ~= "string" then return text end
	if TyGearStripTooltipMarkup then
		return TyGearStripTooltipMarkup(text)
	end
	text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
	text = string.gsub(text, "|r", "")
	return text
end

-- "<Made by Name>" from ITEM_CREATED_BY. The name can be more than one word.
function TyGearMadeByNameFromText(text)
	if type(text) ~= "string" or text == "" then return nil end
	local pattern = ITEM_CREATED_BY
	if type(pattern) ~= "string" or pattern == "" then
		pattern = "<Made by %s>"
	end
	pattern = TyGearPlainTooltipText(pattern)
	text = TyGearPlainTooltipText(text)
	local prefix = TyGearBindingFormatPrefix(pattern)
	if not prefix then return nil end
	local at = string.find(text, prefix, 1, true)
	if not at then return nil end
	local nameStart = at + string.len(prefix)
	local suffix = string.match(pattern, "%%[0-9%$]*s(.*)$") or ""
	local name
	if suffix ~= "" then
		local suffixAt = string.find(text, suffix, nameStart, true)
		if not suffixAt then return nil end
		name = string.sub(text, nameStart, suffixAt - 1)
	else
		name = string.sub(text, nameStart)
	end
	name = string.gsub(name, "^%s+", "")
	name = string.gsub(name, "%s+$", "")
	if name == "" or string.len(name) > 64 then return nil end
	return name
end

function TyGearNoteMadeByLine(info, text)
	if type(info) ~= "table" or info.madeBy then return end
	local name = TyGearMadeByNameFromText(text)
	if name then
		info.madeBy = name
	end
end

function TyGearCraftedGearItemID(info)
	if type(info) == "number" then return info end
	if type(info) == "string" then return tonumber(info) end
	if type(info) == "table" then return tonumber(info.id) end
end

-- Unbound bind-on-equip gear with a maker line. Already soulbound gear is not this.
function TyGearItemIsUnboundCraftedGear(info)
	if not info or info.empty or info.soulbound then return false end
	if not info.boe then return false end
	if type(info.madeBy) ~= "string" or info.madeBy == "" then return false end
	local rarity = info.rarity
	return rarity == 2 or rarity == 3 or rarity == 4
end

function TyGearCraftedBindingOption(rarity)
	if rarity == 2 then return "AutoConfirmBindingCraftedGreens" end
	if rarity == 3 then return "AutoConfirmBindingCraftedBlues" end
	if rarity == 4 then return "AutoConfirmBindingCraftedEpics" end
end

function TyGearShouldAutoConfirmCrafted(rarity, db)
	db = db or TyGearDB
	if type(db) ~= "table" then return false end
	local option = TyGearCraftedBindingOption(rarity)
	if not option then return false end
	return db[option] == true
end

-- EQUIP_BIND_* candidate: unbound BoE with a maker line (same rules as the Crafted column).
function TyGearIsUnboundCraftedBindCandidate(rarity, boe, madeBy)
	if not boe then return false end
	if type(madeBy) ~= "string" or madeBy == "" then return false end
	return rarity == 2 or rarity == 3 or rarity == 4
end

-- Session tables mean TyGear already treated this item id as crafted BoE this login.
function TyGearItemIDKnownAsCraftedSession(itemID)
	itemID = TyGearCraftedGearItemID(itemID)
	if not itemID then return false end
	if TyGearCraftedGearEquipAllowed[itemID] then return true end
	if TyGearCraftedGearLeftInBags[itemID] then return true end
	if TyGearCraftedGearAnnounced[itemID] then return true end
	return false
end

-- Pending equip bind confirm: crafted BoE uses the Crafted cell only, never BoE/BoP.
-- Prompt "Equip" sets EquipAllowed and still confirms. Unchecked Crafted refuses even when BoE is on.
-- Poor/common always auto-equip (no soulbind cell), so their bind dialogs confirm too.
function TyGearShouldAutoConfirmEquipBind(rarity, boe, bop, isUnboundCrafted, itemID, db)
	if TyGearCraftedGearEquipIsAllowed(itemID) then
		return true
	end
	if rarity ~= nil and rarity <= 1 then
		return true
	end
	if isUnboundCrafted then
		return TyGearShouldAutoConfirmCrafted(rarity, db)
	end
	return TyGearShouldAutoConfirmBinding(rarity, boe, bop, db)
end

function TyGearCraftedGearWasLeftInBags(info)
	local itemID = TyGearCraftedGearItemID(info)
	return itemID and TyGearCraftedGearLeftInBags[itemID] and true or false
end

function TyGearRememberCraftedGearLeftInBags(info)
	local itemID = TyGearCraftedGearItemID(info)
	if not itemID then return end
	TyGearCraftedGearLeftInBags[itemID] = true
	TyGearCraftedGearEquipAllowed[itemID] = nil
end

function TyGearAllowCraftedGearEquip(info)
	local itemID = TyGearCraftedGearItemID(info)
	if not itemID then return end
	TyGearCraftedGearEquipAllowed[itemID] = true
	TyGearCraftedGearLeftInBags[itemID] = nil
end

function TyGearClearCraftedGearEquipAllow(info)
	local itemID = TyGearCraftedGearItemID(info)
	if itemID then TyGearCraftedGearEquipAllowed[itemID] = nil end
end

function TyGearCraftedGearEquipIsAllowed(info)
	local itemID = TyGearCraftedGearItemID(info)
	return itemID and TyGearCraftedGearEquipAllowed[itemID] and true or false
end

-- Ask only when the crafted cell is unchecked and this item id was not left in bags.
-- Below the item's required level: no equip prompt (auto-equip waits for UnitLevel).
function TyGearShouldPromptForCraftedGear(info, db)
	if not TyGearItemIsUnboundCraftedGear(info) then return false end
	if info.belowRequiredLevel or info.rollDespiteLevelRequirement then return false end
	if TyGearCraftedGearWasLeftInBags(info) then return false end
	if TyGearCraftedGearEquipIsAllowed(info) then return false end
	if TyGearShouldAutoConfirmCrafted(info.rarity, db) then return false end
	return true
end

-- Uncommon/rare/epic follow the soul-binding grid. Poor/common gear always auto-equips
-- (no bind-grid cell). Empty slots never equip. Already-soulbound untradeable rares and
-- epics equip even when their cell is unchecked.
-- Unbound crafted bind-on-equip gear uses the Crafted column instead of Bind on Equip.
-- Below the item's required level never auto-equips (loot rolls still allowed).
function TyGearShouldAutoEquipItem(info, db)
	if not info or info.empty then return false end
	if info.belowRequiredLevel or info.rollDespiteLevelRequirement then return false end
	local rarity = info.rarity
	if rarity == nil then return false end
	if rarity <= 1 then return true end
	if TyGearItemIsBoundUntradeableBlueOrEpic(info) then return true end
	if TyGearItemIsUnboundCraftedGear(info) then
		if TyGearCraftedGearEquipIsAllowed(info) then return true end
		if TyGearShouldAutoConfirmCrafted(rarity, db) then return true end
		return false
	end
	return TyGearShouldAutoConfirmBinding(rarity, info.boe, info.bop, db)
end

-- True when equipping this item would open a soul-bind / tradeable-bind confirm.
-- Already-soulbound untradeable gear does not prompt; tradeable or unbound gear does.
function TyGearItemWouldNeedEquipBindConfirm(info)
	if not info or info.empty then return false end
	if info.soulbound and not info.tradeable and not info.tradeableUnknown then
		return false
	end
	if info.boe or info.bop or info.tradeable or info.tradeableUnknown then
		return true
	end
	local rarity = info.rarity
	return rarity ~= nil and rarity >= 2
end

-- Auto-equip is allowed only when the soul-binding cell covers this piece, including
-- confirming the bind dialog when one will appear. Used to drop blocked BoP blues from
-- a mixed equipbatch so greens and other allowed upgrades still equip.
-- Poor/common always auto-equip (no bind-grid cell), even when equipping opens a bind dialog.
function TyGearMayAutoEquipWithoutBlockedBind(info, db)
	if not TyGearShouldAutoEquipItem(info, db) then return false end
	local rarity = info.rarity
	if rarity ~= nil and rarity <= 1 then return true end
	if not TyGearItemWouldNeedEquipBindConfirm(info) then return true end
	db = db or TyGearDB
	if TyGearCraftedGearEquipIsAllowed(info) then return true end
	if TyGearItemIsUnboundCraftedGear(info) then
		return TyGearShouldAutoConfirmCrafted(info.rarity, db)
	end
	return TyGearShouldAutoConfirmBinding(info.rarity, info.boe, info.bop, db)
end

-- Keep only pieces that will both auto-equip and accept any bind confirm. Skipped
-- pieces are marked so an equipbatch can finish the rest instead of stalling.
function TyGearSelectAutoEquipBatchPieces(pieces, db)
	local kept, skipped = {}, {}
	if type(pieces) ~= "table" then return kept, skipped end
	for i = 1, #pieces do
		local piece = pieces[i]
		if piece and piece.info and TyGearMayAutoEquipWithoutBlockedBind(piece.info, db) then
			kept[#kept + 1] = piece
		elseif piece then
			piece.skipped = 1
			piece.skipReason = "binding"
			skipped[#skipped + 1] = piece
		end
	end
	return kept, skipped
end

function TyGearDescribeAutoEquipDecision(info, isLocked, lockedSlot, db)
	if info and (info.belowRequiredLevel or info.rollDespiteLevelRequirement) then
		local minLevel = info.itemMinLevel or info.requiredLevel
		if minLevel then
			return "Waiting until level "..tostring(minLevel).." to equip."
		end
		return "Waiting until you meet the item's level requirement to equip."
	end
	local asking = TyGearShouldPromptForCraftedGear(info, db)
	if isLocked and (asking or TyGearShouldAutoEquipItem(info, db)) then
		return "Would equip, but slot "..tostring(lockedSlot or "nil").." is locked."
	end
	if asking then
		return "Asking before equipping this crafted bind-on-equip item."
	end
	-- Match the equipbatch gate (May), not only Should, so chat never says Equipping
	-- for a piece that bind-filtering will drop.
	if not TyGearMayAutoEquipWithoutBlockedBind(info, db) then
		if TyGearItemIsUnboundCraftedGear(info) and TyGearCraftedGearWasLeftInBags(info) then
			return "Staying in your bags for this login."
		end
		return "Would equip if automatic equipping for this rarity and bind type was enabled."
	end
	return "Equipping."
end

-- A main-hand and off-hand are printed as one decision. Either item equipping is enough
-- for "Equipping."; both staying gated keeps the bind-cell message.
function TyGearDescribePairAutoEquipDecision(mainInfo, offInfo, isLocked, lockedSlot, db)
	local asking = TyGearShouldPromptForCraftedGear(mainInfo, db) or TyGearShouldPromptForCraftedGear(offInfo, db)
	if TyGearMayAutoEquipWithoutBlockedBind(mainInfo, db) or TyGearMayAutoEquipWithoutBlockedBind(offInfo, db) then
		if isLocked then
			return "Would equip, but slot "..tostring(lockedSlot or "nil").." is locked."
		end
		return "Equipping."
	end
	if isLocked and asking then
		return "Would equip, but slot "..tostring(lockedSlot or "nil").." is locked."
	end
	if asking then
		return "Asking before equipping this crafted bind-on-equip item."
	end
	if (TyGearItemIsUnboundCraftedGear(mainInfo) and TyGearCraftedGearWasLeftInBags(mainInfo))
	or (TyGearItemIsUnboundCraftedGear(offInfo) and TyGearCraftedGearWasLeftInBags(offInfo)) then
		return "Staying in your bags for this login."
	end
	return "Would equip if automatic equipping for this rarity and bind type was enabled."
end

function TyGearAnyAutoEquipBindingEnabled(db)
	db = db or TyGearDB
	if type(db) ~= "table" then return false end
	for _, option in ipairs(TyGearAutoEquipBindingOptions) do
		if db[option] == true then return true end
	end
	return false
end

function TyGearSetAutoEquipBindingOptions(enabled, db)
	db = db or TyGearDB
	if type(db) ~= "table" then return end
	enabled = enabled and true or false
	for _, option in ipairs(TyGearAutoEquipBindingOptions) do
		db[option] = enabled
		local checkButton = _G["TyGear"..option.."CheckButton"]
		if checkButton then
			checkButton:SetChecked(enabled)
		end
	end
end

-- /tg toggle|gear|equip: no separate Enabled switch. Off clears every grid cell;
-- on restores the default uncommon cells (blues/epics stay as the player left them when enabling).
function TyGearToggleEnabled(force)
	if type(TyGearDB) ~= "table" then return end
	local enable
	if force ~= nil then
		enable = force and true or false
	else
		enable = not TyGearAnyAutoEquipBindingEnabled()
	end
	if enable then
		TyGearDB.AutoConfirmBindingBoPGreens = true
		TyGearDB.AutoConfirmBindingBoEGreens = true
		local bopCheck = _G["TyGearAutoConfirmBindingBoPGreensCheckButton"]
		local boeCheck = _G["TyGearAutoConfirmBindingBoEGreensCheckButton"]
		if bopCheck then bopCheck:SetChecked(true) end
		if boeCheck then boeCheck:SetChecked(true) end
		TyGearPrint("TyGear: "..L["Automatic gearing is now enabled."], 0)
	else
		TyGearSetAutoEquipBindingOptions(false)
		TyGearPrint("TyGear: "..L["Automatic gearing is now disabled.  You can still manually scan bags for upgrades with the options menu button or \"/tg scan\"."], 0)
	end
	if TyGearUpdateBestItems then TyGearUpdateBestItems() end
end

-- Old master Enabled switch folded into the soul-binding grid.
function TyGearMigrateEnabledIntoBindingGrid()
	if type(TyGearDB) ~= "table" or TyGearDB.Enabled == nil then return end
	if TyGearDB.Enabled == false then
		TyGearSetAutoEquipBindingOptions(false)
	end
	TyGearDB.Enabled = nil
end
-- tygear-bindroll:end

-- tygear-whitesell:begin
TyGearWhiteGearSellOff = "off"
TyGearWhiteGearSellUnsuitable = "unsuitable"
TyGearWhiteGearSellAll = "all"

-- AutoSellUnsuitableWhites / AutoSellAllWhiteGear fold into WhiteGearSellMode.
-- AutoConfirmBinding / AutoConfirmBindingGreens become BoP and BoE green soulbind toggles.
function TyGearMigrateVendorAndBindingOptions()
	if type(TyGearDB) ~= "table" then return end
	if TyGearDB.AutoConfirmBinding ~= nil then
		if TyGearDB.AutoConfirmBindingGreens == nil
			and TyGearDB.AutoConfirmBindingBoPGreens == nil
			and TyGearDB.AutoConfirmBindingBoEGreens == nil then
			TyGearDB.AutoConfirmBindingGreens = TyGearDB.AutoConfirmBinding
		end
		TyGearDB.AutoConfirmBinding = nil
	end
	if TyGearDB.AutoConfirmBindingGreens ~= nil then
		if TyGearDB.AutoConfirmBindingBoPGreens == nil then
			TyGearDB.AutoConfirmBindingBoPGreens = TyGearDB.AutoConfirmBindingGreens
		end
		if TyGearDB.AutoConfirmBindingBoEGreens == nil then
			TyGearDB.AutoConfirmBindingBoEGreens = TyGearDB.AutoConfirmBindingGreens
		end
		TyGearDB.AutoConfirmBindingGreens = nil
	end
	if TyGearDB.WhiteGearSellMode == nil then
		if TyGearDB.AutoSellAllWhiteGear == true then
			TyGearDB.WhiteGearSellMode = TyGearWhiteGearSellAll
		elseif TyGearDB.AutoSellUnsuitableWhites == true then
			TyGearDB.WhiteGearSellMode = TyGearWhiteGearSellUnsuitable
		elseif TyGearDB.AutoSellAllWhiteGear ~= nil or TyGearDB.AutoSellUnsuitableWhites ~= nil then
			TyGearDB.WhiteGearSellMode = TyGearWhiteGearSellOff
		end
	else
		TyGearDB.WhiteGearSellMode = TyGearNormalizeWhiteGearSellMode(TyGearDB.WhiteGearSellMode)
	end
	TyGearDB.AutoSellAllWhiteGear = nil
	TyGearDB.AutoSellUnsuitableWhites = nil
end

function TyGearNormalizeWhiteGearSellMode(mode)
	if mode == TyGearWhiteGearSellOff or mode == TyGearWhiteGearSellUnsuitable or mode == TyGearWhiteGearSellAll then
		return mode
	end
	if type(mode) == "string" then
		local lowered = string.lower(mode)
		if lowered == "all" or lowered == "all common gear" or lowered == "all white gear" or lowered == "allwhite" then
			return TyGearWhiteGearSellAll
		end
		if lowered == "unsuitable" or lowered == "unsuitable only" or lowered == "unsuitableonly" then
			return TyGearWhiteGearSellUnsuitable
		end
		if lowered == "off" or lowered == "none" or lowered == "don't sell" or lowered == "dont sell" or lowered == "do not sell" then
			return TyGearWhiteGearSellOff
		end
		if L then
			if mode == L["All common gear"] then return TyGearWhiteGearSellAll end
			if mode == L["Unsuitable only"] then return TyGearWhiteGearSellUnsuitable end
			if mode == L["Don't sell"] then return TyGearWhiteGearSellOff end
		end
	end
	return TyGearWhiteGearSellOff
end

function TyGearWhiteGearSellModeIsSelected(current, value)
	return TyGearNormalizeWhiteGearSellMode(current) == TyGearNormalizeWhiteGearSellMode(value)
end

function TyGearWhiteGearSellModeSells(mode)
	mode = TyGearNormalizeWhiteGearSellMode(mode)
	return mode == TyGearWhiteGearSellUnsuitable or mode == TyGearWhiteGearSellAll
end

function TyGearWhiteGearSellModeSellsAll(mode)
	return TyGearNormalizeWhiteGearSellMode(mode) == TyGearWhiteGearSellAll
end
-- tygear-whitesell:end

function TyGearWhiteGearSellModeChoices()
	return {
		{ ["value"] = TyGearWhiteGearSellOff, ["label"] = L["Don't sell"] },
		{ ["value"] = TyGearWhiteGearSellUnsuitable, ["label"] = L["Unsuitable only"] },
		{ ["value"] = TyGearWhiteGearSellAll, ["label"] = L["All common gear"] },
	}
end

function TyGearWhiteGearSellModeLabel(mode)
	mode = TyGearNormalizeWhiteGearSellMode(mode)
	for _, entry in ipairs(TyGearWhiteGearSellModeChoices()) do
		if entry["value"] == mode then
			return entry["label"]
		end
	end
	return mode
end

function TyGearBoERollModeChoices()
	return {
		{ ["value"] = TyGearBoERollModeEvaluate, ["label"] = L["Need if upgrade"] },
		{ ["value"] = TyGearBoERollModeNeed, ["label"] = L["Always Need"] },
		{ ["value"] = TyGearBoERollModeOff, ["label"] = L["Don't roll"] },
	}
end

function TyGearBoERollModeLabel(mode)
	mode = TyGearNormalizeBoERollMode(mode)
	for _, entry in ipairs(TyGearBoERollModeChoices()) do
		if entry["value"] == mode then
			return entry["label"]
		end
	end
	return mode
end

-- Bind lines from the first tooltip rows. Used when confirming an equip bind, where a
-- full item read would also score the piece. Missing bind text leaves both flags unset.
function TyGearBindFlagsFromLink(link)
	if type(link) ~= "string" or link == "" or not TyGearTooltip or not TyGearTooltip.SetHyperlink then
		return nil, nil
	end
	TyGearTooltip:SetOwner(UIParent, "ANCHOR_NONE")
	TyGearTooltip:ClearLines()
	TyGearTooltip:SetHyperlink(link)
	local boe, bop
	local numLines = TyGearTooltip.NumLines and TyGearTooltip:NumLines() or 0
	local last = math.min(numLines, 4)
	for i = 2, last do
		local fontString = _G["TyGearTooltipTextLeft"..i]
		local text = fontString and fontString.GetText and fontString:GetText()
		if type(text) == "string" then
			if (ITEM_BIND_ON_EQUIP and string.find(text, ITEM_BIND_ON_EQUIP, 1, true))
			or (ITEM_BIND_ON_USE and string.find(text, ITEM_BIND_ON_USE, 1, true)) then
				boe = true
			end
			if (ITEM_SOULBOUND and string.find(text, ITEM_SOULBOUND, 1, true))
			or (ITEM_BIND_ON_PICKUP and string.find(text, ITEM_BIND_ON_PICKUP, 1, true))
			or (ITEM_BIND_TO_ACCOUNT and string.find(text, ITEM_BIND_TO_ACCOUNT, 1, true))
			or (ITEM_BIND_TO_BNETACCOUNT and string.find(text, ITEM_BIND_TO_BNETACCOUNT, 1, true))
			or (ITEM_BIND_QUEST and string.find(text, ITEM_BIND_QUEST, 1, true)) then
				bop = true
			end
		end
	end
	if TyGearTooltip.Hide then TyGearTooltip:Hide() end
	return boe, bop
end

-- Maker line lives on the bag/cursor instance, not a generic hyperlink. Scan every line.
function TyGearMadeByFromItemLocation(location)
	if not location or not TyGearTooltip or not TyGearTooltip.SetBagItem then return nil end
	if not location.GetBagAndSlot then return nil end
	local ok, bag, slot = pcall(function()
		return location:GetBagAndSlot()
	end)
	if not ok or type(bag) ~= "number" or type(slot) ~= "number" then return nil end
	TyGearTooltip:SetOwner(UIParent, "ANCHOR_NONE")
	TyGearTooltip:ClearLines()
	TyGearTooltip:SetBagItem(bag, slot)
	local madeBy
	local numLines = TyGearTooltip.NumLines and TyGearTooltip:NumLines() or 0
	for i = 1, numLines do
		local fontString = _G["TyGearTooltipTextLeft"..i]
		local text = fontString and fontString.GetText and fontString:GetText()
		if type(text) == "string" then
			madeBy = TyGearMadeByNameFromText(text)
			if madeBy then break end
		end
	end
	if TyGearTooltip.Hide then TyGearTooltip:Hide() end
	return madeBy
end

-- Talent tab info. WotLK-style returns id, name, description, icon, pointsSpent.
-- Vanilla returns name, icon, pointsSpent. Use the global, not GetNumSpecializations.
local function TyGearReadTalentTab(index)
	if not _G.GetTalentTabInfo then return nil end
	local ok, a, b, c, _, e = pcall(_G.GetTalentTabInfo, index)
	if not ok then return nil end
	if type(b) == "string" and type(e) == "number" then
		return b, e
	end
	if type(a) == "string" and type(c) == "number" then
		return a, c
	end
end

-- Classic talent tabs, left to right. WoW Forever draws these as trait tabs, in this order.
local TyGearForeverTalentTabOrder = {
	DRUID = { "Balance", "Feral Combat", "Restoration" },
	HUNTER = { "Beast Mastery", "Marksmanship", "Survival" },
	MAGE = { "Arcane", "Fire", "Frost" },
	PALADIN = { "Holy", "Protection", "Retribution" },
	PRIEST = { "Discipline", "Holy", "Shadow" },
	ROGUE = { "Assassination", "Combat", "Subtlety" },
	SHAMAN = { "Elemental", "Enhancement", "Restoration" },
	WARLOCK = { "Affliction", "Demonology", "Destruction" },
	WARRIOR = { "Arms", "Fury", "Protection" },
}

local function TyGearPlainNumber(value)
	if type(issecretvalue) == "function" and issecretvalue(value) then
		return nil
	end
	return tonumber(value)
end

local function TyGearTraitNodePoints(info)
	if type(info) ~= "table" then return 0 end
	local purchased = TyGearPlainNumber(info.ranksPurchased)
	if purchased and purchased > 0 then
		return purchased
	end
	if type(info.activeEntry) == "table" then
		local rank = TyGearPlainNumber(info.activeEntry.rank)
		if rank and rank > 0 then
			return rank
		end
	end
	return 0
end

local function TyGearSpecNamedInText(className, text)
	if type(text) ~= "string" or text == "" or not className or not TyGearGetWeightSpecNames then
		return nil
	end
	local lower = string.lower(text)
	local best
	for specName in pairs(TyGearGetWeightSpecNames(className)) do
		if specName ~= "None" and string.find(lower, string.lower(specName), 1, true) then
			if not best or #specName > #best then
				best = specName
			end
		end
	end
	return best
end

local function TyGearClusterTraitNodes(nodes)
	local items = {}
	for _, info in ipairs(nodes) do
		local x = TyGearPlainNumber(info.posX)
		if x then
			table.insert(items, { x = x, points = TyGearTraitNodePoints(info), info = info })
		end
	end
	table.sort(items, function(a, b) return a.x < b.x end)
	if #items == 0 then return {} end
	local unique = {}
	local seen
	for _, item in ipairs(items) do
		local key = math.floor(item.x + 0.5)
		if key ~= seen then
			table.insert(unique, key)
			seen = key
		end
	end
	local gaps = {}
	for i = 1, #unique - 1 do
		table.insert(gaps, { index = i, gap = unique[i + 1] - unique[i] })
	end
	table.sort(gaps, function(a, b) return a.gap > b.gap end)
	local splitAfter = {}
	if #unique >= 6 and #gaps >= 2 then
		local small = {}
		for i = 3, #gaps do
			table.insert(small, gaps[i].gap)
		end
		table.sort(small)
		local median = small[math.ceil(#small / 2)] or 0
		local threshold = median * 1.5
		for n = 1, 2 do
			if gaps[n].gap > threshold then
				splitAfter[gaps[n].index] = true
			end
		end
	end
	local clusters = {}
	local current
	local uniqueIndex = 0
	seen = nil
	for _, item in ipairs(items) do
		local key = math.floor(item.x + 0.5)
		if key ~= seen then
			if seen ~= nil then
				uniqueIndex = uniqueIndex + 1
				if splitAfter[uniqueIndex] then
					current = nil
				end
			end
			seen = key
		end
		if not current then
			current = { minX = item.x, points = 0, nodes = {} }
			table.insert(clusters, current)
		end
		current.points = current.points + item.points
		table.insert(current.nodes, item.info)
	end
	return clusters
end

local function TyGearTraitTabName(className, cluster, index, tabOrder)
	if cluster.subTreeName and cluster.subTreeName ~= "" then
		return cluster.subTreeName
	end
	local traits = C_Traits
	if traits and traits.GetConditionInfo and cluster.configID then
		for _, info in ipairs(cluster.nodes) do
			if type(info.conditionIDs) == "table" then
				for _, condID in ipairs(info.conditionIDs) do
					local ok, cond = pcall(traits.GetConditionInfo, cluster.configID, condID)
					if ok and type(cond) == "table" then
						local named = TyGearSpecNamedInText(className, cond.tooltipFormat)
						if named then return named end
					end
				end
			end
		end
	end
	return tabOrder and tabOrder[index] or nil
end

-- WoW Forever spends talent points on trait nodes, grouped into the three classic tabs.
function TyGearHighestTraitTalentTabName()
	local classTalents = C_ClassTalents
	local traits = C_Traits
	if not (classTalents and classTalents.GetActiveConfigID and traits and traits.GetConfigInfo and traits.GetTreeNodes and traits.GetNodeInfo) then
		return nil
	end
	local configID = classTalents.GetActiveConfigID()
	if not configID then return nil end
	local ok, config = pcall(traits.GetConfigInfo, configID)
	if not ok or type(config) ~= "table" or type(config.treeIDs) ~= "table" then
		return nil
	end
	local className = UnitClassBase and UnitClassBase("player")
	local tabOrder = className and TyGearForeverTalentTabOrder[className]
	local tabs = {}
	for _, treeID in ipairs(config.treeIDs) do
		local nodesOK, nodeIDs = pcall(traits.GetTreeNodes, treeID)
		if not nodesOK or type(nodeIDs) ~= "table" then
			nodesOK, nodeIDs = pcall(traits.GetTreeNodes, configID, treeID)
		end
		local nodes = {}
		if nodesOK and type(nodeIDs) == "table" then
			for _, nodeID in ipairs(nodeIDs) do
				local nodeOK, info = pcall(traits.GetNodeInfo, configID, nodeID)
				if nodeOK and type(info) == "table" and (info.ID == nil or info.ID ~= 0) then
					table.insert(nodes, info)
				end
			end
		end
		local groups
		local subtreeSeen = {}
		local subtreeOrder = {}
		for _, info in ipairs(nodes) do
			if info.subTreeID then
				local id = info.subTreeID
				local group = subtreeSeen[id]
				if not group then
					group = { points = 0, nodes = {}, subTreeID = id, configID = configID, minX = TyGearPlainNumber(info.posX) or 0 }
					subtreeSeen[id] = group
					table.insert(subtreeOrder, group)
					if traits.GetSubTreeInfo then
						local subOK, sub = pcall(traits.GetSubTreeInfo, configID, id)
						if subOK and type(sub) == "table" and type(sub.name) == "string" then
							group.subTreeName = sub.name
						end
					end
				end
				group.points = group.points + TyGearTraitNodePoints(info)
				table.insert(group.nodes, info)
			end
		end
		if #subtreeOrder > 0 then
			table.sort(subtreeOrder, function(a, b) return a.minX < b.minX end)
			groups = subtreeOrder
		else
			groups = TyGearClusterTraitNodes(nodes)
			for _, group in ipairs(groups) do
				group.configID = configID
			end
		end
		for _, group in ipairs(groups) do
			table.insert(tabs, group)
		end
	end
	local bestName, bestPoints
	local useTabOrder = tabOrder and #tabs == #tabOrder
	for index, tab in ipairs(tabs) do
		local name = TyGearTraitTabName(className, tab, index, useTabOrder and tabOrder or nil)
		if name and tab.points and (bestPoints == nil or tab.points > bestPoints) then
			bestPoints = tab.points
			bestName = name
		end
	end
	if not bestPoints or bestPoints <= 0 or not bestName then
		return nil
	end
	return bestName
end

-- The talent tree with the most points. Equal totals keep the earlier tree. Nil when every tree has 0.
function TyGearHighestClassicTalentTabName()
	if not _G.GetNumTalentTabs or not _G.GetTalentTabInfo then return nil end
	local numTalentTabs = _G.GetNumTalentTabs()
	if type(numTalentTabs) ~= "number" or numTalentTabs < 1 then return nil end
	local bestName, bestPoints
	for i = 1, numTalentTabs do
		local name, points = TyGearReadTalentTab(i)
		if type(name) == "string" and type(points) == "number" and (bestPoints == nil or points > bestPoints) then
			bestPoints = points
			bestName = name
		end
	end
	if not bestPoints or bestPoints <= 0 or type(bestName) ~= "string" then return nil end
	bestName = string.gsub(bestName, "^%s+", "")
	bestName = string.gsub(bestName, "%s+$", "")
	if bestName == "" then return nil end
	return bestName
end

function TyGearHighestTalentTabName()
	return TyGearHighestClassicTalentTabName() or TyGearHighestTraitTalentTabName()
end

-- Match a talent-tab name to a weight-table spec. Unknown names are returned as-is.
function TyGearMatchWeightSpecName(className, talentName)
	if type(talentName) ~= "string" or talentName == "" then return nil end
	local wanted = string.lower(talentName)
	if className and TyGearGetWeightSpecNames then
		-- Forever's feral tree is Feral Combat. The shorter Feral row is a later rename.
		if IS_WOW_FOREVER and wanted == "feral" then
			for specName in pairs(TyGearGetWeightSpecNames(className)) do
				if specName == "Feral Combat" then
					return specName
				end
			end
		end
		for specName in pairs(TyGearGetWeightSpecNames(className)) do
			if string.lower(specName) == wanted then
				return specName
			end
		end
		local aliases = {
			["feral"] = "Feral Combat",
			["outlaw"] = "Combat",
		}
		local alias = aliases[wanted]
		if alias then
			for specName in pairs(TyGearGetWeightSpecNames(className)) do
				if specName == alias then
					return specName
				end
			end
		end
	end
	return talentName
end

function TyGearActiveSpecializationLine()
	local localizedClass, class, spec
	if TyGearDetectClassAndSpec then
		local ok, a, b, c = pcall(TyGearDetectClassAndSpec)
		if ok then
			localizedClass, class, spec = a, b, c
		end
	end
	spec = spec or "None"
	local specText = (class and TyGearSpecColoredText(class, spec)) or spec
	local classText = (class and localizedClass and TyGearClassColoredText(class, localizedClass)) or (localizedClass or "")
	if classText ~= "" then
		specText = specText.." "..classText
	end
	return L["Active specialization: "]..specText
end

function TyGearRefreshActiveSpecCallout()
	if TyGearActiveSpecCallout and TyGearActiveSpecCallout.SetText then
		TyGearActiveSpecCallout:SetText(TyGearActiveSpecializationLine())
	end
end

-- Specializations appeared only in Mists Of Pandaria. We also have make changes to Cataclysm with preferred talent tree
-- later
if IS_WOW_FOREVER then
	function TyGearDetectSpec()
		-- The active spec is the talent tree with the most points. No points spent uses the general profile.
		local className = UnitClassBase and UnitClassBase("player")
		local tab = TyGearHighestTalentTabName()
		if not tab then return "None" end
		return TyGearMatchWeightSpecName(className, tab) or "None"
	end
elseif TOC_VERSION_CURRENT < TOC_VERSION_MOP then
	function TyGearDetectSpec()
		-- GetSpecialization() doesn't exist until MoP
		-- Instead, this finds the talent tree where the most points are allocated.
		local highestSpec = nil
		local highestPointsSpent = nil
		local numTalentTabs = GetNumTalentTabs()
		if (not numTalentTabs) or (numTalentTabs < 2) then
			TyGearPrint("TyGear: numTalentTabs in TyGearGetSpec() is "..tostring(numTalentTabs),0)
		end
		-- It needs a condition of being above 0 or else it will assign highestSpec to the first talent tree even if there are 0 points in it.
		local _, spec, _, _, pointsSpent = GetTalentTabInfo(1)
		if pointsSpent and pointsSpent >= 0 then
			highestPointsSpent = pointsSpent
			if pointsSpent > 0 then highestSpec = spec end
			for i = 2, numTalentTabs do
				local _, spec, _, _, pointsSpent = GetTalentTabInfo(i)
				if (pointsSpent > highestPointsSpent) then
					highestPointsSpent = pointsSpent
					highestSpec = spec
				end
			end
		else
			for i = 1, numTalentTabs do
				local spec, _, pointsSpent = GetTalentTabInfo(i)
				if (highestPointsSpent == nil or pointsSpent > highestPointsSpent) then
					highestPointsSpent = pointsSpent
					highestSpec = spec
				end
			end
		end
		if (highestPointsSpent == 0) then
			return "None"
		end

		-- If they're feral, determine if they're a tank and call it Guardian.
		if (highestSpec == "Feral" or highestSpec == "Feral Combat") then
			local tankiness = 0
			if TOC_VERSION_CURRENT < TOC_VERSION_WOTLK then
				tankiness = tankiness + select(5, GetTalentInfo(2, 3)) * 1.0 --Feral Instinct
				tankiness = tankiness + select(5, GetTalentInfo(2, 7)) * 5 --Feral Charge
				tankiness = tankiness + select(5, GetTalentInfo(2, 5)) * 0.5 --Thick Hide
				tankiness = tankiness + select(5, GetTalentInfo(2, 9)) * -100 --Improved Shred
				tankiness = tankiness + select(5, GetTalentInfo(2, 12)) * 100 --Primal Fury
			else
				tankiness = tankiness + select(5, GetTalentInfo(2, 15)) * 3 --Survival Instincts
				tankiness = tankiness + select(5, GetTalentInfo(2, 10)) * 1 --Feral Charge
				tankiness = tankiness + select(5, GetTalentInfo(2, 22)) * 1 --Primal Precision
				tankiness = tankiness + select(5, GetTalentInfo(2, 1)) * 1 --Thick Hide
				tankiness = tankiness + select(5, GetTalentInfo(2, 19)) * -100 --Predatory Instincts
				tankiness = tankiness + select(5, GetTalentInfo(2, 28)) * 100 --Protector of the Pack
			end
			if (tankiness >= 5) then return "Guardian" end
		end

		return highestSpec
	end
else
	function TyGearDetectSpec()
		local currentSpec = GetSpecialization()
		local currentSpecName = currentSpec and select(2, GetSpecializationInfo(currentSpec)) or "None"
		if (currentSpec == 5) then
			return "None"
		else
			return currentSpecName
		end
	end
end

function TyGearGetDefaultOverrideSpec()
	local className = UnitClass("player")
	local spec = TyGearDetectSpec()
	if spec then
		return className..": "..spec
	end
end

-- Prefer a different talent tree of this class so offspec rolling starts useful (e.g. Holy when detected as Ret).
function TyGearGetDefaultSecondarySpec()
	local classToken = UnitClassBase and UnitClassBase("player")
	local localizedClass = classToken and TyGearClassList and TyGearClassList[classToken]
	if not (classToken and localizedClass) then
		return TyGearGetDefaultOverrideSpec()
	end
	local mainSpec = TyGearDetectSpec()
	local hiddenSpecs = IS_WOW_FOREVER and TyGearSpecsHiddenOnForever and TyGearSpecsHiddenOnForever[classToken]
	local specOrder = {}
	for specName in pairs(TyGearGetWeightSpecNames(classToken)) do
		if not (hiddenSpecs and hiddenSpecs[specName]) and specName ~= "None" and specName ~= mainSpec then
			table.insert(specOrder, specName)
		end
	end
	table.sort(specOrder)
	if specOrder[1] then
		return localizedClass..": "..specOrder[1]
	end
	if mainSpec then
		return localizedClass..": "..mainSpec
	end
	return TyGearGetDefaultOverrideSpec()
end

-- Rings and trinkets share one localized name for both slots; append the inventory slot id.
local function TyGearGearSlotNeedsSlotId(slot)
	return slot == INVSLOT_FINGER1 or slot == INVSLOT_FINGER2
		or slot == INVSLOT_TRINKET1 or slot == INVSLOT_TRINKET2
end

local function TyGearGetGearSlotBaseName(slot)
	if slot >= INVSLOT_FIRST_EQUIPPED and slot <= INVSLOT_LAST_EQUIPPED then
		return TyGearSlotNames[slot] or GetItemInventorySlotInfo(slot) or tostring(slot)
	elseif TyGearReagentBagSlot and slot == TyGearReagentBagSlot then
		return TyGearGetReagentBagSlotName()
	elseif slot >= TyGearFirstEquippableBagSlot and slot <= TyGearLastEquippableBagSlot then
		local slotNumber = slot - TyGearFirstEquippableBagSlot + 1
		return (BAGSLOT or "Bag").." "..tostring(slotNumber)
	else
		return tostring(slot)
	end
end

function TyGearGetGearSlotShortLabel(slot)
	local name = TyGearGetGearSlotBaseName(slot)
	if slot >= INVSLOT_FIRST_EQUIPPED and slot <= INVSLOT_LAST_EQUIPPED and TyGearGearSlotNeedsSlotId(slot) then
		return name.." "..tostring(slot)
	end
	return name
end

function TyGearGetLockedGearSlotLabel(slot)
	if slot >= INVSLOT_FIRST_EQUIPPED and slot <= INVSLOT_LAST_EQUIPPED then
		local slotName = TyGearGetGearSlotBaseName(slot)
		return tostring(slot)..(slotName and ": "..slotName or "")
	elseif TyGearReagentBagSlot and slot == TyGearReagentBagSlot then
		return tostring(slot)..": "..TyGearGetReagentBagSlotName()
	elseif slot >= TyGearFirstEquippableBagSlot and slot <= TyGearLastEquippableBagSlot then
		local slotName = TyGearGetGearSlotBaseName(slot)
		return tostring(slot)..(slotName and ": "..slotName or "")
	else
		return tostring(slot)
	end
end

function TyGearGetDefaultLockedGearSlots()
	local lockedGearSlots = {}
	for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
		if TyGearIsLockableGearSlot(slot) then
			lockedGearSlots[slot] = {
				["label"] = TyGearGetLockedGearSlotLabel(slot),
				["enabled"] = false
			}
		end
	end
	return lockedGearSlots
end

function TyGearGetLockedGearSlots()
	if not TyGearDB.LockedGearSlots then
		TyGearDB.LockedGearSlots = TyGearGetDefaultLockedGearSlots()
	end
	return TyGearDB.LockedGearSlots
end

--checked slots are locked; there is no separate master lock toggle
function TyGearIsGearSlotLocked(invSlot)
	if not invSlot or not TyGearDB or not TyGearDB.LockedGearSlots then return false end
	local slotData = TyGearDB.LockedGearSlots[invSlot]
	return slotData and slotData.enabled and true or false
end

--old LockGearSlots master toggle gated per-slot locks; drop it and preserve "off" as no slots locked
function TyGearMigrateLockGearSlots()
	if not TyGearDB or TyGearDB.LockGearSlots == nil then return end
	if TyGearDB.LockGearSlots == false and TyGearDB.LockedGearSlots then
		for _, slotData in pairs(TyGearDB.LockedGearSlots) do
			if type(slotData) == "table" then
				slotData.enabled = false
			end
		end
	end
	TyGearDB.LockGearSlots = nil
end

--equipment slots only: bags are outside INVSLOT_LAST_EQUIPPED
function TyGearGetDefaultIgnoredGearSlots()
	local ignoredGearSlots = {}
	for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
		ignoredGearSlots[slot] = false
	end
	return ignoredGearSlots
end

function TyGearItemHasMeasurableStats(info)
	if not info then return false end
	if info.flbStats and TyGearCurrentWeighting and TyGearCurrentWeighting.flb and next(info.flbStats) ~= nil then return true end
	local fields = {
		"Strength", "Agility", "Stamina", "Intellect", "Spirit", "Armor",
		"Dodge", "Parry", "Block", "Defense", "SpellPower", "SpellPenetration",
		"Haste", "Mp5", "AttackPower", "ArmorPenetration", "Crit", "SpellCrit",
		"Hit", "SpellHit", "Expertise", "RedSockets", "YellowSockets", "BlueSockets",
		"MetaSockets", "Mastery", "Multistrike", "Versatility", "DPS", "Damage",
		"WeaponSpeed", "MinDamage", "MaxDamage",
		"ExperienceGained", "numBagSlots", "ammoBagRangedAttackSpeed",
		"RangedAttackPower",
	}
	for _, field in ipairs(fields) do
		local value = info[field]
		if type(value) == "number" and value > 0 then
			return true
		end
	end
	-- School damage is scored on its own only under Personal weights. MythicSim still
	-- treats an ungated school-only item the way it did before those fields existed.
	if TyGearGetStatWeightSystem and TyGearGetStatWeightSystem() == TyGearStatWeightSystemPersonal then
		local schools = TyGearPersonalSchoolStatKeys
		if schools then
			for i = 1, #schools do
				local value = info[schools[i]]
				if type(value) == "number" and value > 0 then
					return true
				end
			end
		end
	end
end

-- Fill average damage and weapon DPS from whichever of min-max, DPS, or speed the tooltip provided.
-- GetItemStats does not include base weapon damage or swing speed on Classic/Forever.
-- "Equip: +X Weapon Damage" is not inside the listed range or the printed DPS. Sharpened Cutlery
-- is 18-35 (14.7 DPS) and also +1. That bonus adds X to the average swing, so DPS rises by X / speed.
function TyGearNormalizeWeaponDamageStats(info)
	if not info or info.classID ~= Enum.ItemClass.Weapon then return end
	local bonus = info.WeaponDamageBonus or 0
	if info.MinDamage and info.MaxDamage then
		info.Damage = (info.MinDamage + info.MaxDamage) / 2 + bonus
	end
	-- Rebuild DPS when the bonus is present. The tooltip's "damage per second" line omits it.
	if info.Damage and info.WeaponSpeed and info.WeaponSpeed > 0
	and (bonus > 0 or not info.DPS or info.DPS <= 0) then
		info.DPS = info.Damage / info.WeaponSpeed
	elseif info.DPS and info.DPS > 0 and info.WeaponSpeed and info.WeaponSpeed > 0
	and (not info.Damage or info.Damage <= 0) then
		info.Damage = info.DPS * info.WeaponSpeed + bonus
		if bonus > 0 then
			info.DPS = info.Damage / info.WeaponSpeed
		end
	end
end

-- Parse one lowered tooltip line (left+right already joined) for base weapon damage and speed.
function TyGearParseWeaponTooltipLine(info, text)
	if not info or not text or info.classID ~= Enum.ItemClass.Weapon then return end
	local dpsVal = tonumber(string.match(text, "([0-9]+%.?[0-9]*)%s*damage per second"))
	if dpsVal and dpsVal > 0 then
		info.DPS = math.max(info.DPS or 0, dpsVal)
	end
	local minDamage, maxDamage = string.match(text, "([0-9]+%.?[0-9]*)%s*%-%s*([0-9]+%.?[0-9]*)%s*damage")
	if minDamage and maxDamage then
		info.MinDamage = tonumber(minDamage)
		info.MaxDamage = tonumber(maxDamage)
		info.Damage = (info.MinDamage + info.MaxDamage) / 2
	end
	local speed = string.match(text, "speed%s+([0-9]+%.?[0-9]*)")
	if speed then
		info.WeaponSpeed = tonumber(speed)
	end
	-- "+1 weapon damage" sits on its own equip line, after the 18-35 range.
	local weaponDamage = string.match(text, "([0-9]+%.?[0-9]*)%s*weapon damage")
	if weaponDamage then
		info.WeaponDamageBonus = (info.WeaponDamageBonus or 0) + tonumber(weaponDamage)
	end
end

-- Ranged attack power only increases ranged shots. Hunters score it as attack power.
-- Rogues and warriors do not use those shots for damage.
function TyGearRangedAttackPowerWeight()
	local _, class = TyGearGetClassAndSpec()
	if class == "HUNTER" and TyGearCurrentWeighting then
		return TyGearCurrentWeighting.AttackPower or 0
	end
	return 0
end

-- Split melee attack power from ranged attack power. "ranged attack power" contains "attack power".
function TyGearReadAttackPowerLine(info, text, value, class)
	if not info or not text or not value or value <= 0 then return end
	if string.find(text, "when fighting") then return end
	if string.find(text, "ranged attack power") then
		info.RangedAttackPower = (info.RangedAttackPower or 0) + value
		info.sawRangedAttackPowerLine = true
		return
	end
	if string.find(text, "attack power") and (not string.find(text, "forms only") or class == "DRUID") then
		info.AttackPower = (info.AttackPower or 0) + value
		info.sawMeleeAttackPowerLine = true
	end
end

-- GetItemStats sometimes reports a ranged-only bonus under the attack power key too.
-- A tooltip that listed ranged attack power and no melee attack power keeps the points ranged.
function TyGearPreferRangedAttackPowerOverDuplicate(info)
	if not info or not info.sawRangedAttackPowerLine or info.sawMeleeAttackPowerLine then return end
	local rap = info.RangedAttackPower or 0
	local ap = info.AttackPower or 0
	if rap > 0 and ap == rap then
		info.AttackPower = nil
	end
end

--true when a tooltip line is an equip, use, or proc effect rather than a scored stat
function TyGearLineIsItemEffect(text)
	if not text or text == "" then return false end
	local prefixes = {
		ITEM_SPELL_TRIGGER_ONEQUIP,
		ITEM_SPELL_TRIGGER_ONUSE,
		ITEM_SPELL_TRIGGER_ONPROC,
		"Equip:",
		"Use:",
		"Chance on hit:",
		"Chance on",
	}
	for _, prefix in ipairs(prefixes) do
		if prefix and string.sub(text, 1, string.len(prefix)) == prefix:lower() then
			return true
		end
	end
end

function TyGearIsKnownUnmeasurableGear(itemID)
	return IS_WOW_FOREVER and itemID and TyGearUnmeasurableGear and TyGearUnmeasurableGear[itemID]
end

--true when this equipment should be left out of rolling, scoring, and equipping
function TyGearIsItemIgnored(info)
	if not info then return false end
	local itemID
	if type(info) == "number" or type(info) == "string" then
		itemID = tonumber(info)
	else
		itemID = tonumber(info.id)
	end
	if not itemID then return false end
	--gear TyGear cannot score is always ignored; there is no toggle to evaluate it
	if TyGearIsKnownUnmeasurableGear(itemID) then
		return true
	end
	if IS_WOW_FOREVER and TyGearCharDB and TyGearCharDB.DiscoveredUnmeasurableGear and TyGearCharDB.DiscoveredUnmeasurableGear[itemID]
	and not (type(info) == "table" and info.flbStats and TyGearCurrentWeighting and TyGearCurrentWeighting.flb and next(info.flbStats) ~= nil) then
		return true
	end
	if type(info) == "table" and info.unmeasurableOnly then
		return true
	end
	--any item on the ignore list is kept and left out of evaluation, gear or not
	if TyGearCharDB and TyGearCharDB.IgnoredItemIDs and TyGearCharDB.IgnoredItemIDs[itemID] then
		return true
	end
end

--the tabard id is also the virtual slot for two-hand weapons, so a tabard checkbox is not offered
function TyGearIsGearSlotProtected(invSlot)
	if not invSlot or not TyGearCharDB then return false end
	local function equippedInfo(slot)
		local equipped = TyGearEquippedItems and TyGearEquippedItems[slot]
		if equipped and equipped.info and not equipped.info.empty then
			return equipped.info
		end
	end
	local function itemProtects(slot)
		local info = equippedInfo(slot)
		return info and TyGearIsItemIgnored(info)
	end
	local parked = equippedInfo(INVSLOT_TABARD)
	local parkedTwoHand = parked and parked.classID == Enum.ItemClass.Weapon and TyGearIsItemIgnored(parked)
	if invSlot ~= INVSLOT_TABARD and TyGearCharDB.IgnoredGearSlots and TyGearCharDB.IgnoredGearSlots[invSlot] then
		return true
	end
	if not TyGearEquippedItems then return false end
	if invSlot == INVSLOT_TABARD then
		if parkedTwoHand then return true end
		if TyGearCharDB.IgnoredGearSlots and (TyGearCharDB.IgnoredGearSlots[INVSLOT_MAINHAND] or TyGearCharDB.IgnoredGearSlots[INVSLOT_OFFHAND]) then
			return true
		end
		if itemProtects(INVSLOT_MAINHAND) or itemProtects(INVSLOT_OFFHAND) then
			return true
		end
		return false
	end
	if itemProtects(invSlot) then return true end
	if (invSlot == INVSLOT_MAINHAND or invSlot == INVSLOT_OFFHAND) and parkedTwoHand then
		return true
	end
end

function TyGearIsAutoUnmeasurable(itemID)
	if not IS_WOW_FOREVER or not itemID then return false end
	if TyGearUnmeasurableGear and TyGearUnmeasurableGear[itemID] then return true end
	if TyGearCharDB and TyGearCharDB.DiscoveredUnmeasurableGear and TyGearCharDB.DiscoveredUnmeasurableGear[itemID] then return true end
end

function TyGearGetIgnoredItemIDOrder()
	if not TyGearCharDB then TyGearCharDB = {} end
	TyGearCharDB.IgnoredItemIDs = TyGearCharDB.IgnoredItemIDs or {}
	local order = TyGearCharDB.IgnoredItemIDOrder
	if type(order) ~= "table" then
		order = {}
		TyGearCharDB.IgnoredItemIDOrder = order
	end
	--drop stale IDs and append any set members missing from the order
	local seen, cleaned = {}, {}
	for _, itemID in ipairs(order) do
		itemID = tonumber(itemID)
		if itemID and TyGearCharDB.IgnoredItemIDs[itemID] and not seen[itemID] then
			seen[itemID] = true
			table.insert(cleaned, itemID)
		end
	end
	local missing = {}
	for itemID, ignored in pairs(TyGearCharDB.IgnoredItemIDs) do
		itemID = tonumber(itemID)
		if ignored and itemID and not seen[itemID] then
			table.insert(missing, itemID)
		end
	end
	table.sort(missing)
	for _, itemID in ipairs(missing) do
		table.insert(cleaned, itemID)
	end
	TyGearCharDB.IgnoredItemIDOrder = cleaned
	return cleaned
end

function TyGearSetItemIgnored(itemID, shouldIgnore)
	itemID = tonumber(itemID)
	if not itemID then return end
	--unmeasurable Forever gear stays ignored; only manual Item IDs are toggled here
	if TyGearIsAutoUnmeasurable(itemID) then return end
	if not TyGearCharDB then TyGearCharDB = {} end
	TyGearCharDB.IgnoredItemIDs = TyGearCharDB.IgnoredItemIDs or {}
	local order = TyGearGetIgnoredItemIDOrder()
	for index = #order, 1, -1 do
		if order[index] == itemID then
			table.remove(order, index)
		end
	end
	if shouldIgnore then
		TyGearCharDB.IgnoredItemIDs[itemID] = true
		table.insert(order, 1, itemID)
	else
		TyGearCharDB.IgnoredItemIDs[itemID] = nil
	end
	if TyGearUpdateBestItems then TyGearUpdateBestItems() end
end

-- tygear-gamepad:begin
-- Item id from an item link. Shared by the mouse tooltip path and the gamepad focus path.
function TyGearItemIDFromLink(link)
	if type(link) ~= "string" then return nil end
	return tonumber(string.match(link, "item:(%d+)"))
end

-- snapshot is a plain table: itemID, link, and an optional name.
function TyGearItemFromFocusedSnapshot(snapshot)
	if type(snapshot) ~= "table" then return nil end
	local itemID = tonumber(snapshot.itemID)
	local link = snapshot.link
	if (not itemID) and type(link) == "string" then
		itemID = TyGearItemIDFromLink(link)
	end
	if not itemID then return nil end
	if type(link) ~= "string" or link == "" then
		link = "item:"..tostring(itemID)
	end
	return itemID, link, snapshot.name
end

-- bindingText is GetBindingText's result when the client has one. Empty text keeps the raw key.
function TyGearFormatBindingKeyText(key, bindingText)
	if type(key) ~= "string" or key == "" then return nil end
	if type(bindingText) == "string" and bindingText ~= "" then
		return bindingText
	end
	return key
end

-- buttons is GamePadMappedState.buttons. index is ButtonBindingToIndex's lua index.
function TyGearGamepadButtonDown(buttons, index)
	if type(buttons) ~= "table" or type(index) ~= "number" then return false end
	return buttons[index] == true
end

-- Shift skips a vendor pass for keyboard play. The left bumper does the same while gamepad UI is on.
function TyGearVendorSkipKind(shiftDown, bumperDown, gamepadUI)
	if shiftDown then return "shift" end
	if gamepadUI and bumperDown then return "bumper" end
	return nil
end

-- Frames are userdata. Plain tables are the prompted-binding objects.
function TyGearIsUIObject(value)
	local kind = type(value)
	return kind == "table" or kind == "userdata"
end

function TyGearIsSecret(value)
	if not issecretvalue then return false end
	local ok, secret = pcall(issecretvalue, value)
	return ok and secret and true or false
end

-- Numbers and numeric strings only. Secret values are not item ids.
function TyGearReadableItemID(value)
	if TyGearIsSecret(value) then return nil end
	if type(value) == "number" then return value end
	if type(value) == "string" then return tonumber(value) end
	return nil
end

-- Item APIs can throw or return a secret. Callers get nil instead.
function TyGearCallItemAPI(func, ...)
	if type(func) ~= "function" then return nil end
	local ok, value = pcall(func, ...)
	if not ok or TyGearIsSecret(value) then return nil end
	return value
end

-- CreateMoreActionsPromptedBinding names the binding this. Select and Back use another name.
function TyGearIsMoreActionsBinding(binding)
	return type(binding) == "table"
		and binding.debugName == "MoreActionsPromptedBinding"
		and type(binding.AddMoreActionsEntry) == "function"
end

-- True when this binding is already listed for the key.
function TyGearFooterIncludesBinding(byKey, key, binding)
	if type(byKey) ~= "table" or key == nil then return false end
	local list = byKey[key]
	if type(list) ~= "table" then return false end
	for index = 1, #list do
		if list[index] == binding then return true end
	end
	return false
end

-- GetObjectType kinds that settings canvas widgets should mark for smart navigation.
-- Buttons/EditBoxes are usually auto-focusable; DropdownButton and Slider are not.
function TyGearOptionsGamepadFocusableKind(kind)
	return kind == "Button"
		or kind == "CheckButton"
		or kind == "EditBox"
		or kind == "DropdownButton"
		or kind == "Slider"
end

-- Forever maps the right stick to the "Camera" config name in OnGamepadStick.
function TyGearOptionsGamepadIsRightStick(stick)
	if type(stick) ~= "string" or stick == "" then return false end
	return stick == "Camera" or stick == GAMEPAD_STICK_RIGHT
end

-- Deadzone keeps a resting stick from creeping the options page.
function TyGearOptionsGamepadStickScrollSpeed(stickY, maxSpeed, deadzone)
	stickY = tonumber(stickY) or 0
	maxSpeed = tonumber(maxSpeed) or 0
	deadzone = tonumber(deadzone) or 0.15
	if deadzone < 0 then deadzone = 0 end
	if stickY > -deadzone and stickY < deadzone then return 0 end
	return stickY * maxSpeed
end

-- scrollSpeed is stickY * maxSpeed (Forever SmartNavigation style). Positive speed
-- moves the view up, so the classic ScrollFrame offset decreases.
function TyGearOptionsGamepadScrollOffset(current, scrollSpeed, elapsed, maxOffset)
	current = tonumber(current) or 0
	scrollSpeed = tonumber(scrollSpeed) or 0
	elapsed = tonumber(elapsed) or 0
	maxOffset = tonumber(maxOffset) or 0
	if maxOffset < 0 then maxOffset = 0 end
	if elapsed <= 0 or scrollSpeed == 0 then
		if current < 0 then return 0 end
		if current > maxOffset then return maxOffset end
		return current
	end
	local nextOffset = current - (scrollSpeed * elapsed)
	if nextOffset < 0 then return 0 end
	if nextOffset > maxOffset then return maxOffset end
	return nextOffset
end
-- tygear-gamepad:end

function TyGearFormatBindingKey(key)
	local bindingText
	if GetBindingText and type(key) == "string" then
		bindingText = GetBindingText(key)
	end
	return TyGearFormatBindingKeyText(key, bindingText)
end

function TyGearGamepadUIEnabled()
	if InputUtil and InputUtil.IsGamepadUIEnabled then
		local ok, enabled = pcall(InputUtil.IsGamepadUIEnabled)
		if ok then return enabled and true or false end
	end
	if C_GamePad and C_GamePad.IsEnabled then
		local ok, enabled = pcall(C_GamePad.IsEnabled)
		if ok then return enabled and true or false end
	end
	return false
end

function TyGearGamepadButtonHeld(bindingName)
	if type(bindingName) ~= "string" or bindingName == "" then return false end
	if not (C_GamePad and C_GamePad.GetDeviceMappedState and C_GamePad.ButtonBindingToIndex) then
		return false
	end
	local ok, index = pcall(C_GamePad.ButtonBindingToIndex, bindingName)
	if not ok then return false end
	local stateOk, state = pcall(C_GamePad.GetDeviceMappedState)
	if not stateOk or type(state) ~= "table" then return false end
	return TyGearGamepadButtonDown(state.buttons, index)
end

function TyGearLeftBumperHeld()
	local bindingName = GAMEPAD_SHOULDER_LEFT or "PADLSHOULDER"
	return TyGearGamepadButtonHeld(bindingName)
end

-- Bag, paperdoll, and loot-roll buttons the gamepad cursor can focus.
-- Returns a plain snapshot, or nil when the button is not holding an item.
function TyGearSnapshotFocusedButton(button)
	-- Item buttons and the loot-roll frame are userdata, not tables.
	if not TyGearIsUIObject(button) then return nil end
	local snapshot = {}

	-- Fake drop frames (and children) carry the item directly so a key binding can see it.
	local function snapshotFromFakeFields(owner)
		-- The fake roll frame is a frame, not a plain table.
		if not TyGearIsUIObject(owner) then return nil end
		local itemID = TyGearReadableItemID(owner.tyGearItemID)
		local link = owner.tyGearLink
		if TyGearIsSecret(link) then link = nil end
		if (not itemID) and type(link) == "string" then
			itemID = TyGearItemIDFromLink(link)
		end
		if not itemID then return nil end
		snapshot.itemID = itemID
		snapshot.link = link
		snapshot.name = owner.tyGearItemName
		return snapshot
	end
	if snapshotFromFakeFields(button) then
		return snapshot
	end
	if button.GetParent then
		local parentOk, parent = pcall(button.GetParent, button)
		if parentOk and snapshotFromFakeFields(parent) then
			return snapshot
		end
	end

	if button.GetBagID and button.GetID then
		local bagOk, bag = pcall(button.GetBagID, button)
		local slotOk, slot = pcall(button.GetID, button)
		if bagOk and slotOk and type(bag) == "number" and type(slot) == "number" then
			local itemID = TyGearReadableItemID(TyGearCallItemAPI(GetContainerItemID, bag, slot))
			local link = TyGearCallItemAPI(C_Container and C_Container.GetContainerItemLink, bag, slot)
			if type(link) ~= "string" then
				link = TyGearCallItemAPI(GetContainerItemLink, bag, slot)
			end
			if type(link) ~= "string" then link = nil end
			if (not itemID) and link then
				itemID = TyGearItemIDFromLink(link)
			end
			if itemID then
				snapshot.itemID = itemID
				snapshot.link = link
				return snapshot
			end
		end
	end

	local rollID = button.rollID
	if TyGearIsSecret(rollID) then rollID = nil end
	if (not rollID) and button.GetParent then
		local parentOk, parent = pcall(button.GetParent, button)
		if parentOk and TyGearIsUIObject(parent) and not TyGearIsSecret(parent.rollID) then
			rollID = parent.rollID
		end
	end
	if rollID then
		local link = TyGearGetLootRollItemLinkSafe and TyGearGetLootRollItemLinkSafe(rollID) or TyGearCallItemAPI(GetLootRollItemLink, rollID)
		if TyGearIsSecret(link) then link = nil end
		if type(link) == "string" then
			local itemID = TyGearItemIDFromLink(link)
			if itemID then
				snapshot.itemID = itemID
				snapshot.link = link
				return snapshot
			end
		end
	end

	local slot
	if button.GetID then
		local slotOk, slotID = pcall(button.GetID, button)
		if slotOk then slot = TyGearReadableItemID(slotID) end
	end
	local name
	if button.GetName then
		local nameOk, buttonName = pcall(button.GetName, button)
		if nameOk and type(buttonName) == "string" then name = buttonName end
	end
	local parentName
	if button.GetParent then
		local parentOk, parent = pcall(button.GetParent, button)
		if parentOk and TyGearIsUIObject(parent) and parent.GetName then
			local parentNameOk, resolved = pcall(parent.GetName, parent)
			if parentNameOk and type(resolved) == "string" then parentName = resolved end
		end
	end
	if type(name) == "string" and string.find(name, "MerchantItem", 1, true) and type(slot) == "number" then
		local link = TyGearCallItemAPI(GetMerchantItemLink, slot)
		if type(link) == "string" then
			local itemID = TyGearItemIDFromLink(link)
			if itemID then
				snapshot.itemID = itemID
				snapshot.link = link
				return snapshot
			end
		end
	end

	local equippedName = (type(name) == "string" and string.find(name, "Slot", 1, true) and (string.find(name, "Character", 1, true) or string.find(name, "PaperDoll", 1, true)))
		or (type(parentName) == "string" and string.find(parentName, "PaperDoll", 1, true))
	if equippedName and type(slot) == "number" then
		local itemID = TyGearReadableItemID(TyGearCallItemAPI(GetInventoryItemID, "player", slot))
		if itemID then
			local link = TyGearCallItemAPI(GetInventoryItemLink, "player", slot)
			snapshot.itemID = itemID
			snapshot.link = type(link) == "string" and link or nil
			return snapshot
		end
	end
	return nil
end

-- The item the gamepad cursor is focusing, when it is holding one.
function TyGearGamepadFocusedButton()
	if SmartNavigation and SmartNavigation.GetCurrentButton then
		local ok, button = pcall(SmartNavigation.GetCurrentButton, SmartNavigation)
		if ok and TyGearSnapshotFocusedButton(button) then
			return button
		end
	end
end

--item ID and link from the item tooltip under the mouse, a pinned ItemRefTooltip,
--or the item the gamepad cursor is focusing
function TyGearGetHoveredItem()
	local function plain(value)
		if TyGearIsSecret(value) then return nil end
		return value
	end
	local function fromTooltip(tooltip)
		if not tooltip or not tooltip.IsShown or not tooltip:IsShown() then return end
		local name, link
		if tooltip.GetItem then
			local ok, gotName, gotLink = pcall(tooltip.GetItem, tooltip)
			if ok then
				name, link = plain(gotName), plain(gotLink)
			end
		end
		if (not link) and (tooltip.GetPrimaryTooltipData or tooltip.GetTooltipData) then
			local dataOk, tooltipData = pcall(tooltip.GetPrimaryTooltipData or tooltip.GetTooltipData, tooltip)
			if dataOk and type(tooltipData) == "table" then
				link = plain(tooltipData.hyperlink)
				if (not link) and tooltipData.guid and C_Item and C_Item.GetItemLinkByGUID then
					link = plain(TyGearCallItemAPI(C_Item.GetItemLinkByGUID, tooltipData.guid))
				end
				if (not link) and tooltipData.id and not TyGearIsSecret(tooltipData.id) then
					link = "item:"..tostring(tooltipData.id)
				end
				if (not name) and tooltipData.lines and tooltipData.lines[1] then
					name = plain(tooltipData.lines[1].leftText)
				end
			end
		end
		if type(link) ~= "string" or link == "" then return end
		local itemID = TyGearItemIDFromLink(link)
		if not itemID then return end
		return itemID, link, name
	end

	-- Gamepad UI: the cursor's item wins over a tooltip left open from another item.
	if TyGearGamepadUIEnabled() then
		local focusedID, focusedLink, focusedName = TyGearItemFromFocusedSnapshot(TyGearSnapshotFocusedButton(TyGearGamepadFocusedButton()))
		if focusedID then return focusedID, focusedLink, focusedName end
	end

	local itemID, link, name = fromTooltip(GameTooltip)
	if itemID then return itemID, link, name end
	itemID, link, name = fromTooltip(ItemRefTooltip)
	if itemID then return itemID, link, name end

	--bags / character pane: resolve from the button under the mouse, or the gamepad cursor,
	--when the tooltip has no link yet
	local guid = TyGearDetectHoveredItemGUID and TyGearDetectHoveredItemGUID()
	if guid and C_Item then
		if C_Item.GetItemIDByGUID then
			itemID = C_Item.GetItemIDByGUID(guid)
		end
		if C_Item.GetItemLinkByGUID then
			link = C_Item.GetItemLinkByGUID(guid)
		end
		if itemID then
			return itemID, link or ("item:"..tostring(itemID)), name
		end
	end

	return TyGearItemFromFocusedSnapshot(TyGearSnapshotFocusedButton(TyGearGamepadFocusedButton()))
end

-- One table so the keep-list parse cache does not burn two main-chunk locals.
local vendorKeepListCache = { key = nil, ids = nil }

function TyGearIsOnVendorKeepList(itemID)
	itemID = tonumber(itemID)
	if not itemID then return false end
	--profession weapon tools (Skinning Knife, Mining Pick, fishing poles, …) stay kept even if the saved list was cleared
	if TyGearCraftingToolItemIDSet and TyGearCraftingToolItemIDSet[itemID] then
		return true
	end
	if not TyGearDB then return false end
	local text = TyGearDB.VendorKeepList or ""
	if vendorKeepListCache.key ~= text then
		vendorKeepListCache.key = text
		vendorKeepListCache.ids = {}
		for _, listedID in ipairs(TyGearParseItemIDList(text)) do
			vendorKeepListCache.ids[listedID] = true
		end
	end
	return vendorKeepListCache.ids[itemID] and true or false
end

-- Resolve an item ID from a number, string, or info table.
local function TyGearItemIDFrom(info)
	if type(info) == "number" or type(info) == "string" then
		return tonumber(info)
	elseif type(info) == "table" then
		return tonumber(info.id)
	end
end

-- Keep-list / hard-kept crafting tools that are not on the true ignore list.
-- These stay unsold, but may still fill an empty gear slot (something > nothing).
function TyGearIsVendorKeepOnly(info)
	if TyGearIsItemIgnored(info) then return false end
	local itemID = TyGearItemIDFrom(info)
	return itemID and TyGearIsOnVendorKeepList(itemID) and true or false
end

-- Left out of selling. True ignore-list / unmeasurable items are also left out of all
-- evaluation and equipping. Keep-list items are unsold but may fill empty slots.
-- Slot protection stays on TyGearIsItemIgnored so a kept crafting tool does not lock its slot.
function TyGearIsLeftOut(info)
	if TyGearIsItemIgnored(info) then return true end
	local itemID = TyGearItemIDFrom(info)
	if itemID and TyGearIsOnVendorKeepList(itemID) then return true end
end

function TyGearIsOnNeedList(itemID)
	itemID = tonumber(itemID)
	if not itemID or not TyGearDB then return false end
	for _, listedID in ipairs(TyGearParseItemIDList(TyGearDB.NeedList or "")) do
		if listedID == itemID then return true end
	end
	return false
end

function TyGearIsOnGreedList(itemID)
	itemID = tonumber(itemID)
	if not itemID or not TyGearDB then return false end
	for _, listedID in ipairs(TyGearParseItemIDList(TyGearDB.GreedList or "")) do
		if listedID == itemID then return true end
	end
	return false
end

function TyGearRefreshVendorKeepListEditBox()
	local editBox = _G["TyGearVendorKeepListEditBox"]
	if editBox and editBox.SetText and not editBox:HasFocus() then
		editBox:SetText((TyGearDB and TyGearDB.VendorKeepList) or "")
		editBox:SetCursorPosition(0)
	end
	if TyGearRefreshKeepList then TyGearRefreshKeepList() end
end

function TyGearRefreshNeedListEditBox()
	local editBox = _G["TyGearNeedListEditBox"]
	if editBox and editBox.SetText and not editBox:HasFocus() then
		editBox:SetText((TyGearDB and TyGearDB.NeedList) or "")
		editBox:SetCursorPosition(0)
	end
	if TyGearRefreshNeedList then TyGearRefreshNeedList() end
end

function TyGearRefreshGreedListEditBox()
	local editBox = _G["TyGearGreedListEditBox"]
	if editBox and editBox.SetText and not editBox:HasFocus() then
		editBox:SetText((TyGearDB and TyGearDB.GreedList) or "")
		editBox:SetCursorPosition(0)
	end
	if TyGearRefreshGreedList then TyGearRefreshGreedList() end
end

function TyGearSetVendorKeepListItem(itemID, shouldKeep)
	itemID = tonumber(itemID)
	if not itemID then return end
	--default profession weapon tools are hard-kept and stay out of the editable keep-list text
	if TyGearCraftingToolItemIDSet and TyGearCraftingToolItemIDSet[itemID] then
		return
	end
	if not TyGearDB then TyGearDB = {} end
	local ordered, seen = {}, {}
	for _, listedID in ipairs(TyGearParseItemIDList(TyGearDB.VendorKeepList or "")) do
		if listedID ~= itemID and not seen[listedID] then
			seen[listedID] = true
			table.insert(ordered, listedID)
		end
	end
	if shouldKeep then
		--newest entries stay near the top of the saved list
		table.insert(ordered, 1, itemID)
	end
	TyGearDB.VendorKeepList = table.concat(ordered, ", ")
	TyGearRefreshVendorKeepListEditBox()
	if TyGearQueueVendorJunkRefresh then TyGearQueueVendorJunkRefresh() end
	if TyGearUpdateBestItems then TyGearUpdateBestItems() end
end

function TyGearSetNeedListItem(itemID, shouldNeed)
	itemID = tonumber(itemID)
	if not itemID then return end
	if not TyGearDB then TyGearDB = {} end
	local ordered, seen = {}, {}
	for _, listedID in ipairs(TyGearParseItemIDList(TyGearDB.NeedList or "")) do
		if listedID ~= itemID and not seen[listedID] then
			seen[listedID] = true
			table.insert(ordered, listedID)
		end
	end
	if shouldNeed then
		--newest entries stay near the top of the saved list
		table.insert(ordered, 1, itemID)
		--need list wins over greed list when both would apply
		if TyGearIsOnGreedList(itemID) then
			TyGearSetGreedListItem(itemID, false)
		end
	end
	TyGearDB.NeedList = table.concat(ordered, ", ")
	TyGearRefreshNeedListEditBox()
end

function TyGearSetGreedListItem(itemID, shouldGreed)
	itemID = tonumber(itemID)
	if not itemID then return end
	if not TyGearDB then TyGearDB = {} end
	local ordered, seen = {}, {}
	for _, listedID in ipairs(TyGearParseItemIDList(TyGearDB.GreedList or "")) do
		if listedID ~= itemID and not seen[listedID] then
			seen[listedID] = true
			table.insert(ordered, listedID)
		end
	end
	if shouldGreed then
		--newest entries stay near the top of the saved list
		table.insert(ordered, 1, itemID)
		--need list wins; drop from need when forcing greed
		if TyGearIsOnNeedList(itemID) then
			TyGearSetNeedListItem(itemID, false)
		end
	end
	TyGearDB.GreedList = table.concat(ordered, ", ")
	TyGearRefreshGreedListEditBox()
end

function TyGearItemDisplay(link, itemID, name)
	if link and not (issecretvalue and issecretvalue(link)) and string.find(link, "|H") then
		return link
	end
	if name and name ~= "" then
		return name.." ("..tostring(itemID)..")"
	end
	return "item "..tostring(itemID)
end

--Key Bindings → TyGear: hover an item, then press the assigned key
function TyGearBindingToggleNeed()
	local itemID, link, name = TyGearGetHoveredItem()
	if not itemID then
		TyGearPrint("TyGear: "..L["Hover an item, then press this key to toggle it on the need list."], 0)
		return
	end
	local need = not TyGearIsOnNeedList(itemID)
	TyGearSetNeedListItem(itemID, need)
	local display = TyGearItemDisplay(link, itemID, name)
	if need then
		TyGearPrint("TyGear: "..string.format(L["Added %s to the need list."], display), 0)
	else
		TyGearPrint("TyGear: "..string.format(L["Removed %s from the need list."], display), 0)
	end
end

function TyGearBindingToggleGreed()
	local itemID, link, name = TyGearGetHoveredItem()
	if not itemID then
		TyGearPrint("TyGear: "..L["Hover an item, then press this key to toggle it on the greed list."], 0)
		return
	end
	local greed = not TyGearIsOnGreedList(itemID)
	TyGearSetGreedListItem(itemID, greed)
	local display = TyGearItemDisplay(link, itemID, name)
	if greed then
		TyGearPrint("TyGear: "..string.format(L["Added %s to the greed list."], display), 0)
	else
		TyGearPrint("TyGear: "..string.format(L["Removed %s from the greed list."], display), 0)
	end
end

--keep list: the item is not sold, including when white gear is sold. It is still evaluated.
function TyGearBindingToggleKeep()
	local itemID, link, name = TyGearGetHoveredItem()
	if not itemID then
		TyGearPrint("TyGear: "..L["Hover an item, then press this key to toggle it on the keep list."], 0)
		return
	end
	local wasKept = TyGearIsOnVendorKeepList(itemID)
	TyGearSetVendorKeepListItem(itemID, not wasKept)
	local display = TyGearItemDisplay(link, itemID, name)
	if TyGearIsOnVendorKeepList(itemID) then
		TyGearPrint("TyGear: "..string.format(L["Added %s to the keep list."], display), 0)
	else
		TyGearPrint("TyGear: "..string.format(L["Removed %s from the keep list."], display), 0)
	end
end

--one binding: the ignore list leaves the item out of evaluation. It is also not sold.
function TyGearBindingToggleIgnore()
	local itemID, link, name = TyGearGetHoveredItem()
	if not itemID then
		TyGearPrint("TyGear: "..L["Hover an item, then press this key to keep it and skip evaluation."], 0)
		return
	end
	if TyGearIsAutoUnmeasurable(itemID) then
		TyGearPrint("TyGear: "..L["TyGear cannot score this item, so it stays ignored."], 0)
		return
	end
	local ignored = TyGearCharDB and TyGearCharDB.IgnoredItemIDs and TyGearCharDB.IgnoredItemIDs[itemID] and true or false
	TyGearSetItemIgnored(itemID, not ignored)
	if TyGearRefreshIgnoreSection then TyGearRefreshIgnoreSection() end
	local display = TyGearItemDisplay(link, itemID, name)
	if not ignored then
		TyGearPrint("TyGear: "..string.format(L["Added %s to the ignore list. It will be kept and not evaluated."], display), 0)
	else
		TyGearPrint("TyGear: "..string.format(L["Removed %s from the ignore list."], display), 0)
	end
end

function TyGearAddListBindingHintsToTooltip(tooltip)
	if TyGearDB and TyGearDB.ShowBindingHintsInTooltips == false then return end
	if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
	local needKey = GetBindingKey and GetBindingKey("TYGEAR_TOGGLE_NEED")
	local greedKey = GetBindingKey and GetBindingKey("TYGEAR_TOGGLE_GREED")
	local ignoreKey = GetBindingKey and GetBindingKey("TYGEAR_TOGGLE_IGNORE")
	if not needKey and not greedKey and not ignoreKey then return end
	local hasItem = false
	if tooltip.GetItem then
		local _, link = tooltip:GetItem()
		hasItem = link and not (issecretvalue and issecretvalue(link))
	end
	if (not hasItem) and (tooltip.GetPrimaryTooltipData or tooltip.GetTooltipData) then
		local tooltipData = tooltip.GetPrimaryTooltipData and tooltip:GetPrimaryTooltipData() or tooltip:GetTooltipData()
		hasItem = tooltipData and (tooltipData.hyperlink or tooltipData.guid or tooltipData.id) and true or false
	end
	if not hasItem then return end
	local parts = {}
	if ignoreKey then
		table.insert(parts, TyGearFormatBindingKey(ignoreKey)..": "..L["keep and ignore"])
	end
	if needKey then
		table.insert(parts, TyGearFormatBindingKey(needKey)..": "..L["need list"])
	end
	if greedKey then
		table.insert(parts, TyGearFormatBindingKey(greedKey)..": "..L["greed list"])
	end
	if #parts > 0 then
		tooltip:AddLine(table.concat(parts, "  "), 1, 1, 1, true)
	end
end

function TyGearAllValidGearSlotsProtected(info)
	if not info or not info.validGearSlots then return false end
	local any = false
	for _, gearSlot in pairs(info.validGearSlots) do
		any = true
		if not TyGearIsGearSlotProtected(gearSlot) then
			return false
		end
	end
	return any
end

function TyGearRememberUnmeasurableGear(info)
	if not IS_WOW_FOREVER or not info or not info.id or not info.unmeasurableOnly then return end
	if TyGearUnmeasurableGear and TyGearUnmeasurableGear[info.id] then return end
	if not TyGearCharDB then TyGearCharDB = {} end
	TyGearCharDB.DiscoveredUnmeasurableGear = TyGearCharDB.DiscoveredUnmeasurableGear or {}
	if not TyGearCharDB.DiscoveredUnmeasurableGear[info.id] then
		TyGearCharDB.DiscoveredUnmeasurableGear[info.id] = true
		if TyGearRefreshIgnoreSection then TyGearRefreshIgnoreSection() end
		if TyGearRefreshIgnoredGearList then TyGearRefreshIgnoredGearList() end
	end
end

function TyGearFixLockedGearSlots() -- finds missing slots and adds them, in case Blizzard changed them around
	if not TyGearDB.LockedGearSlots then TyGearDB.LockedGearSlots = TyGearGetDefaultLockedGearSlots() return end
	for slot = INVSLOT_FIRST_EQUIPPED, TyGearLastManagedGearSlot do
		if TyGearIsLockableGearSlot(slot) then
			if not TyGearDB.LockedGearSlots[slot] then
				TyGearDB.LockedGearSlots[slot] = {
					["label"] = TyGearGetLockedGearSlotLabel(slot),
					["enabled"] = false
				}
			elseif TyGearDB.LockedGearSlots[slot].label then
				TyGearDB.LockedGearSlots[slot].label = TyGearGetLockedGearSlotLabel(slot)
			end
		elseif TyGearDB.LockedGearSlots[slot] then
			--drop tabard, shirt, and bag entries left over from older defaults
			TyGearDB.LockedGearSlots[slot] = nil
		end
	end
end

--an invisible tooltip that TyGear can scan for various information
local tooltipFrame = CreateFrame("GameTooltip", "TyGearTooltip", UIParent, "GameTooltipTemplate")

--the main frame
TyGearFrame = CreateFrame("Frame", nil, UIParent)
TyGearFrame:SetWidth(1) TyGearFrame:SetHeight(1)
TyGearFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)

local E = 0.000001 --epsilon; non-zero value that's insignificantly different from 0, used here for the purpose of valuing gear that has higher stats that give the player "almost no benefit"
-- regex for finding 0 in this block to replace with E: (?<=[^ ] = )0(?=[^\.0-9])
if TOC_VERSION_CURRENT < TOC_VERSION_CATA then
	TyGearDefaultWeights = {
		["DEATHKNIGHT"] = {
			["None"] = {
				Strength = 1.05, Agility = E, Stamina = 0.5, Intellect = E, Spirit = E,
				Armor = 1, Dodge = 0.5, Parry = 0.5, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.005, Crit = 1, SpellCrit = 1, Hit = 0.15, SpellHit = E,
				Expertise = 0.3, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.25, MeleeProc = 0.25, RangedProc = E,
				DPS = 1.2, Damage = 0.8
			},
			["Blood"] = {
				weapons = "2h",
				Strength = 1.05, Agility = E, Stamina = 0.5, Intellect = E, Spirit = E,
				Armor = 1, Dodge = 0.5, Parry = 0.5, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.005, Crit = 1, SpellCrit = 1, Hit = 0.15, SpellHit = E,
				Expertise = 0.3, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.2, MeleeProc = 0.25, RangedProc = E,
				DPS = 1, Damage = 1
			},
			["Frost"] = {
				weapons = "dual wield",
				Strength = 1.05, Agility = E, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 1, Dodge = 0.5, Parry = 0.5, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.22, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.005, Crit = 1, SpellCrit = 1, Hit = 0.15, SpellHit = E,
				Expertise = 0.3, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.25, MeleeProc = 0.33, RangedProc = E,
				DPS = 1.2, Damage = 0.8
			},
			["Unholy"] = {
				weapons = "2h",
				Strength = 1.05, Agility = E, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 1, Dodge = 0.5, Parry = 0.5, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.005, Crit = 1, SpellCrit = 1, Hit = 0.15, SpellHit = E,
				Expertise = 0.3, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = 0.2, RangedProc = E,
				DPS = 1.33333, Damage = 0.66667
			}
		},
		["DEMONHUNTER"] = {
			["None"] = {
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = 1.1, Hit = 1.75, SpellHit = E,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.1, MeleeProc = 0.33, RangedProc = E,
				DPS = 3.075
			},
			["Havoc"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = 1.1, Hit = 1.75, SpellHit = E,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.2, MeleeProc = 0.33, RangedProc = E,
				DPS = 3.075
			},
			["Vengeance"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.05, Stamina = 1, Intellect = E, Spirit = E,
				Armor = 0.8, Dodge = 0.4, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = 1.1, Hit = 0.3, SpellHit = E,
				Expertise = 0.4, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.1, MeleeProc = 0.25, RangedProc = E,
				DPS = 2
			},
			["Devourer"] = {
				weapons = "dual wield",
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1.05, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1, SpellPenetration = E, Haste = 1.5, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 1.1, SpellCrit = 1.1, Hit = 1.75, SpellHit = 1.75,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = E
			}
		},
		["DRUID"] = {
			["None"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.26, Spirit = 0.5,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.5, SpellPenetration = E, Haste = 0.5, Mp5 = 0.05,
				AttackPower = E, ArmorPenetration = E, Crit = 0.9, SpellCrit = 0.9, Hit = 0.9, SpellHit = 0.9,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.45, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.33, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = 0.33, RangedProc = E,
				DPS = 1
			},
			["Balance"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.26, Spirit = 0.1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.8, SpellPenetration = 0.1, Haste = 0.8, Mp5 = 0.01,
				AttackPower = E, ArmorPenetration = E, Crit = 0.1, SpellCrit = 1, Hit = 0.1, SpellHit = 1,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.6, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.05, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Feral"] = {
				Strength = 0.3, Agility = 1.05, Stamina = 1, Intellect = 0.1, Spirit = 0.2,
				Armor = 0.08, Dodge = 0.4, Parry = E, Block = E, Defense = 0.05,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = E, Hit = 0.3, SpellHit = E,
				Expertise = 0.4, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.05, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 0.8
			},
			["Feral Combat"] = { -- Classic spec name
				Strength = 0.3, Agility = 1.05, Stamina = 1, Intellect = 0.1, Spirit = 0.2,
				Armor = 0.08, Dodge = 0.4, Parry = E, Block = E, Defense = 0.05,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = E, Hit = 0.3, SpellHit = E,
				Expertise = 0.4, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.05, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 0.8
			},
			["Guardian"] = {
				Strength = E, Agility = 1.05, Stamina = 1, Intellect = E, Spirit = E,
				Armor = 0.08, Dodge = 0.4, Parry = E, Block = E, Defense = 1.33,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = E, Hit = 0.3, SpellHit = E,
				Expertise = 0.4, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.05, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 0.8
			},
			["Restoration"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.6, Spirit = 1.0,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.85, SpellPenetration = E, Haste = 0.8, Mp5 = 3,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 0.5, Hit = E, SpellHit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.65, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.33, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			}
		},
		["EVOKER"] = {
			["None"] = {
				Strength = E, Agility = E, Stamina = E, Intellect = 4.14, Spirit = E,
				Armor = E, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 4, SpellPenetration = E, Haste = 3.47, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 2.65, Hit = E,
				Expertise = E, Versatility = 2.89, Multistrike = E, Mastery = 0.24, ExperienceGained = E,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 1.33, DamageProc = 1.33, DamageSpellProc = 1.33, MeleeProc = E, RangedProc = E,
				DPS = E
			},
			["Devastation"] = {
				Strength = E, Agility = E, Stamina = E, Intellect = 4.14, Spirit = E,
				Armor = E, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 4, SpellPenetration = E, Haste = 3.47, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 2.65, Hit = E,
				Expertise = E, Versatility = 2.89, Multistrike = E, Mastery = 0.24, ExperienceGained = E,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1.33, DamageSpellProc = 1.33, MeleeProc = E, RangedProc = E,
				DPS = E
			},
			["Preservation"] = {
				Strength = E, Agility = E, Stamina = E, Intellect = 4.14, Spirit = E,
				Armor = E, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 4, SpellPenetration = E, Haste = 3.47, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 2.65, Hit = E,
				Expertise = E, Versatility = 2.89, Multistrike = E, Mastery = 0.24, ExperienceGained = E,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 1.33, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = E
			},
			["Augmentation"] = {
				Strength = E, Agility = E, Stamina = E, Intellect = 4.14, Spirit = E,
				Armor = E, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 4, SpellPenetration = E, Haste = 3.47, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 2.65, Hit = E,
				Expertise = E, Versatility = 2.89, Multistrike = E, Mastery = 0.24, ExperienceGained = E,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1.33, DamageSpellProc = 1.33, MeleeProc = E, RangedProc = E,
				DPS = E
			}
		},
		["HUNTER"] = {
			["None"] = {
				Strength = 0.3, Agility = 1.05, Stamina = 0.15, Intellect = E, Spirit = 0.2,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.8, Crit = 0.8, SpellCrit = E, Hit = 0.4, SpellHit = E,
				Expertise = 0.1, Versatility = 0.8, Multistrike = 1, Mastery = E, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.1, RangedProc = 0.33,
				DPS = 2
			},
			["Beast Mastery"] = {
				Strength = 0.3, Agility = 1.05, Stamina = 0.15, Intellect = E, Spirit = 0.2,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.9, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.8, Crit = 2, SpellCrit = E, Hit = 1.4, SpellHit = E,
				Expertise = 0.1, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = E, RangedProc = 0.33,
				DPS = 2
			},
			["Marksmanship"] = {
				Strength = 0.3, Agility = 1.05, Stamina = 0.15, Intellect = E, Spirit = 0.2,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.61, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.66, SpellCrit = E, Hit = 3.49, SpellHit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.38, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = E, RangedProc = 0.33,
				DPS = 2
			},
			["Survival"] = {
				Strength = 0.3, Agility = 1.05, Stamina = 0.15, Intellect = E, Spirit = 0.2,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.33, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.37, SpellCrit = E, Hit = 3.19, SpellHit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.27, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.1, MeleeProc = 0.25, RangedProc = 0.1,
				DPS = 2
			}
		},
		["MAGE"] = {
			["None"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.40, Spirit = 0.9,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 2.8, SpellPenetration = 0.005, Haste = 1.28, Mp5 = .005,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 1.3, Hit = E, SpellHit = 1.25,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.4, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Arcane"] = {
				Strength = E, Agility = E, Stamina = 0.01, Intellect = 0.40, Spirit = 0.9,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1.1, SpellPenetration = 0.2, Haste = 0.5, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 1.3, Hit = E, SpellHit = 1.25,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = 10, YellowSockets = 8, BlueSockets = 7, MetaSockets = 20,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Fire"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 0.9,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1.1, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 2.4, Hit = E, SpellHit = 1.75,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Frost"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.40, Spirit = 0.8,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1, SpellPenetration = 0.3, Haste = 0.8, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 1.3, Hit = E, SpellHit = 1.25,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			}
		},
		["MONK"] = {
			["None"] = {
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = 1.1, Hit = 1.75, SpellHit = 1.75,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.1, DamageProc = 0.33, DamageSpellProc = 0.1, MeleeProc = 0.33, RangedProc = E,
				DPS = 3.075
			},
			["Brewmaster"] = {
				weapons = "2h",
				Strength = E, Agility = 1.05, Stamina = 1, Intellect = E, Spirit = E,
				Armor = 0.8, Dodge = 0.4, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = 1.1, Hit = 0.3, SpellHit = 0.3,
				Expertise = 0.4, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 1, Damage = 1
			},
			["Windwalker"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = 1.1, Hit = 1.75, SpellHit = 1.75,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.05, DamageProc = 0.33, DamageSpellProc = 0.05, MeleeProc = 0.33, RangedProc = E,
				DPS = 3.075
			},
			["Mistweaver"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.26, Spirit = 0.60,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.85, SpellPenetration = E, Haste = 0.8, Mp5 = 0.05,
				AttackPower = E, ArmorPenetration = E, Crit = 0.6, SpellCrit = 0.6, Hit = E, SpellHit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.65, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.33, DamageProc = 0.05, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.13333, Damage = 0.06667
			}
		},
		["PALADIN"] = {
			["None"] = {
				Strength = 2.33, Agility = E, Stamina = 0.05, Intellect = E, Spirit = 1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.79, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 0.98, SpellCrit = 0.98, Hit = 1.77, SpellHit = 0.77,
				Expertise = 1.3, Versatility = 0.8, Multistrike = 1, Mastery = 1.13, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.33, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = 0.33, RangedProc = E,
				DPS = 1.33333, Damage = 0.66667
			},
			["Holy"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.26, Spirit = 1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.7, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 0.1, Hit = E, SpellHit = 0.1,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.3, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.33, DamageProc = 0.1, DamageSpellProc = 0.1, MeleeProc = 0.05, RangedProc = E,
				DPS = 0.01
			},
			["Protection"] = {
				weapons = "weapon and shield",
				Strength = 1, Agility = 0.3, Stamina = 0.65, Intellect = 0.1, Spirit = 0.3,
				Armor = 0.05, Dodge = 0.8, Parry = 0.75, Block = 0.8, Defense = 3,
				SpellPower = 0.05, SpellPenetration = E, Haste = 0.5, Mp5 = E,
				AttackPower = 0.4, ArmorPenetration = 0.1, Crit = 0.25, SpellCrit = E, Hit = E,
				Expertise = 0.2, Versatility = 0.8, Multistrike = 1, Mastery = 0.05, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.05, DamageProc = 0.33, DamageSpellProc = 0.25, SpellProc = 0.25, MeleeProc = 0.1, RangedProc = E,
				DPS = 1.33333, Damage = 0.66667
			},
			["Retribution"] = {
				weapons = "2h",
				Strength = 2.33, Agility = E, Stamina = 0.05, Intellect = 0.1, Spirit = 0.3,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.79, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 0.98, SpellCrit = 0.1, Hit = 1.77, SpellHit = 0.1,
				Expertise = 1.3, Versatility = 0.8, Multistrike = 1, Mastery = 1.13, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.05, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.25, RangedProc = E,
				DPS = 1, Damage = 1
			}
		},
		["PRIEST"] = {
			["None"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.26, Spirit = 1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 2.75, SpellPenetration = E, Haste = 2, Mp5 = 4,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 1.6, Hit = E, SpellHit = 1.95,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.7, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.33, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Discipline"] = {
				Strength = E, Agility = E, Stamina = E, Intellect = 0.26, Spirit = 1,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.8, SpellPenetration = E, Haste = 1, Mp5 = 4,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 0.25, Hit = E, SpellHit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.33, DamageProc = 0.1, DamageSpellProc = 0.1, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Holy"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.26, Spirit = 1.8,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.7, SpellPenetration = E, Haste = 0.47, Mp5 = 4,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 0.47, Hit = E, SpellHit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.36, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.33, DamageProc = 0.1, DamageSpellProc = 0.1, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Shadow"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.26, Spirit = 1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1, SpellPenetration = E, Haste = 1, Mp5 = 3,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 1, Hit = E, SpellHit = 1,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.1, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			}
		},
		["ROGUE"] = {
			["None"] = {
				weapons = "dagger and any",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = E, Hit = 1.75, SpellHit = E,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 3.075
			},
			["Assassination"] = {
				weapons = "dagger and any",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = E, Hit = 1.75, SpellHit = E,
				Expertise = 1.1, Versatility = 0.8, Multistrike = 1, Mastery = 1.3, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 2
			},
			["Outlaw"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = E, Hit = 1.75, SpellHit = E,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 3.075
			},
			["Combat"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, SpellCrit = E, Hit = 1.75, SpellHit = E,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 3.075
			},
			["Subtlety"] = {
				weapons = "dagger and any",
				Strength = 0.3, Agility = 1.1, Stamina = 0.2, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = 0.1, Parry = 0.1, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.5, Mp5 = E,
				AttackPower = 0.4, ArmorPenetration = E, Crit = 1.1, SpellCrit = E, Hit = 0.6, SpellHit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 2
			}
		},
		["SHAMAN"] = {
			["None"] = {
				Strength = E, Agility = 1, Stamina = 0.05, Intellect = 0.26, Spirit = 1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1, SpellPenetration = 1, Haste = 1, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 1, Crit = 1.11, SpellCrit = 1.11, Hit = 2.7, SpellHit = 2.7,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.62, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = 0.33, RangedProc = E,
				DPS = 1.2, Damage = 0.8
			},
			["Elemental"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.26, Spirit = 1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.6, SpellPenetration = 0.1, Haste = 0.9, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 0.9, SpellCrit = 0.9, Hit = E, SpellHit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.13333, Damage = 0.06667
			},
			["Enhancement"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.05, Stamina = 0.1, Intellect = E, Spirit = 1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.95, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.4, Crit = 1, SpellCrit = 1, Hit = 0.8, SpellHit = 0.8,
				Expertise = 0.3, Versatility = 0.8, Multistrike = 0.95, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 1.2, Damage = 0.8
			},
			["Restoration"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.26, Spirit = 1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.75, SpellPenetration = E, Haste = 0.6, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 0.4, SpellCrit = 0.4, Hit = E, SpellHit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.55, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 0.33, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			}
		},
		["WARLOCK"] = {
			["None"] = {
				Strength = E, Agility = E, Stamina = 0.4, Intellect = 0.2, Spirit = 0.7,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1, SpellPenetration = 0.05, Haste = 2.32, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 4, Hit = E, SpellHit = 7,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.24, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Affliction"] = {
				Strength = E, Agility = E, Stamina = 0.4, Intellect = 0.2, Spirit = 0.7,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1, SpellPenetration = 0.05, Haste = 2.32, Mp5 = 1.5,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 4, Hit = E, SpellHit = 7,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.24, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Demonology"] = {
				Strength = E, Agility = E, Stamina = 0.4, Intellect = 0.2, Spirit = 0.7,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1, SpellPenetration = 0.05, Haste = 2.37, Mp5 = 1.5,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 4, Hit = E, SpellHit = 7,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 2.57, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Destruction"] = {
				Strength = E, Agility = E, Stamina = 0.4, Intellect = 0.2, Spirit = 0.7,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1, SpellPenetration = 0.05, Haste = 2.08, Mp5 = 1.5,
				AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = 6, Hit = E, SpellHit = 7,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.4, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = 0.33, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			}
		},
		["WARRIOR"] = {
			["None"] = {
				Strength = 2.02, Agility = 0.5, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = 0.5, Defense = 4,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 0.88, ArmorPenetration = E, Crit = 1.34, SpellCrit = E, Hit = 2, SpellHit = E,
				Expertise = 1.46, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 1.33333, Damage = 0.66667
			},
			["Arms"] = {
				weapons = "2h",
				Strength = 2.02, Agility = 0.5, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 0.88, ArmorPenetration = E, Crit = 1.34, SpellCrit = E, Hit = 2, SpellHit = E,
				Expertise = 1.46, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 1, Damage = 1
			},
			["Fury"] = {
				weapons = ((TOC_VERSION_CURRENT >= TOC_VERSION_WOTLK) and "2hDW" or "dual wield"),
				Strength = 2.98, Agility = 0.5, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.37, Mp5 = E,
				AttackPower = 1.36, ArmorPenetration = E, Crit = 1.98, SpellCrit = E, Hit = 2.47, SpellHit = E,
				Expertise = 2.47, Versatility = 0.8, Multistrike = 1, Mastery = 1.57, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 1.2, Damage = 0.8
			},
			["Protection"] = {
				weapons = "weapon and shield",
				Strength = 1.2, Agility = 0.5, Stamina = 1.5, Intellect = E, Spirit = E,
				Armor = 0.13, Dodge = 1, Parry = 1.03, Block = 0.5, Defense = 4,
				SpellPower = E, SpellPenetration = E, Haste = E, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 0.4, SpellCrit = E, Hit = 0.02, SpellHit = E,
				Expertise = 0.04, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 0.33, DamageSpellProc = E, MeleeProc = 0.33, RangedProc = E,
				DPS = 1.33333, Damage = 0.66667
			}
		}
	}
else
	TyGearDefaultWeights = {
		["DEATHKNIGHT"] = {
			["None"] = {
				Strength = 1.05, Agility = E, Stamina = 0.5, Intellect = E, Spirit = E,
				Armor = 1, Dodge = 0.5, Parry = 0.5, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.005, Crit = 1, Hit = 0.15,
				Expertise = 0.3, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			},
			["Blood"] = {
				weapons = "2h",
				Strength = 1.05, Agility = E, Stamina = 0.5, Intellect = E, Spirit = E,
				Armor = 1, Dodge = 0.5, Parry = 0.5, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.005, Crit = 1, Hit = 0.15,
				Expertise = 0.3, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			},
			["Frost"] = {
				weapons = "dual wield",
				Strength = 1.05, Agility = E, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 1, Dodge = 0.5, Parry = 0.5, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.22, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.005, Crit = 1, Hit = 0.15,
				Expertise = 0.3, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			},
			["Unholy"] = {
				weapons = "2h",
				Strength = 1.05, Agility = E, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 1, Dodge = 0.5, Parry = 0.5, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.005, Crit = 1, Hit = 0.15,
				Expertise = 0.3, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			}
		},
		["DEMONHUNTER"] = {
			["None"] = {
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 1.75,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = 1, RangedProc = E,
				DPS = 3.075
			},
			["Havoc"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 1.75,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = 1, RangedProc = E,
				DPS = 3.075
			},
			["Vengeance"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.05, Stamina = 1, Intellect = E, Spirit = E,
				Armor = 0.8, Dodge = 0.4, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 0.3,
				Expertise = 0.4, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = 1, RangedProc = E,
				DPS = 2
			},
			["Devourer"] = {
				weapons = "dual wield",
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1.05, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1, SpellPenetration = E, Haste = 1.5, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 1.1, SpellCrit = 1.1, Hit = 1.75, SpellHit = 1.75,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = 0.9, MeleeProc = 1, RangedProc = E,
				DPS = E
			}
		},
		["DRUID"] = {
			["None"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 0.5,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = 0.5, SpellPenetration = E, Haste = 0.5, Mp5 = 0.05,
				AttackPower = E, ArmorPenetration = E, Crit = 0.9, Hit = 0.9,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.45, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 1, DamageProc = 1, DamageSpellProc = 1, MeleeProc = E, RangedProc = E,
				DPS = 1
			},
			["Balance"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 0.1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = 0.8, SpellPenetration = 0.1, Haste = 0.8, Mp5 = 0.01,
				AttackPower = E, ArmorPenetration = E, Crit = 0.4, Hit = 0.05,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.6, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1.0, DamageSpellProc = 1.0, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Feral"] = {
				Strength = E, Agility = 1.05, Stamina = 1, Intellect = E, Spirit = E,
				Armor = 0.8, Dodge = 0.4, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 0.3,
				Expertise = 0.4, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = 1, RangedProc = E,
				DPS = 0.8
			},
			["Feral Combat"] = { -- Cataclysm Classic spec name
				Strength = E, Agility = 1.05, Stamina = 1, Intellect = E, Spirit = E,
				Armor = 0.8, Dodge = 0.4, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 0.3,
				Expertise = 0.4, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = 1, RangedProc = E,
				DPS = 0.8
			},
			["Guardian"] = {
				Strength = E, Agility = 1.05, Stamina = 1, Intellect = E, Spirit = E,
				Armor = 0.8, Dodge = 0.4, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 0.3,
				Expertise = 0.4, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = 1, RangedProc = E,
				DPS = 0.8
			},
			["Restoration"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 0.60,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = 0.85, SpellPenetration = E, Haste = 0.8, Mp5 = 0.05,
				AttackPower = E, ArmorPenetration = E, Crit = 0.6, Hit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.65, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 1, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			}
		},
		["EVOKER"] = {
			["None"] = {
				Strength = E, Agility = E, Stamina = E, Intellect = 4.14, Spirit = E,
				Armor = E, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 3.47, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 2.65, Hit = E,
				Expertise = E, Versatility = 2.89, Multistrike = E, Mastery = 0.24, ExperienceGained = E,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = E
			},
			["Devastation"] = {
				Strength = E, Agility = E, Stamina = E, Intellect = 4.14, Spirit = E,
				Armor = E, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 3.47, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 2.65, Hit = E,
				Expertise = E, Versatility = 2.89, Multistrike = E, Mastery = 0.24, ExperienceGained = E,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = E
			},
			["Preservation"] = {
				Strength = E, Agility = E, Stamina = E, Intellect = 4.14, Spirit = E,
				Armor = E, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 3.47, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 2.65, Hit = E,
				Expertise = E, Versatility = 2.89, Multistrike = E, Mastery = 0.24, ExperienceGained = E,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = E
			},
			["Augmentation"] = {
				Strength = E, Agility = E, Stamina = E, Intellect = 4.14, Spirit = E,
				Armor = E, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 3.47, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 2.65, Hit = E,
				Expertise = E, Versatility = 2.89, Multistrike = E, Mastery = 0.24, ExperienceGained = E,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = E
			}
		},
		["HUNTER"] = {
			["None"] = {
				weapons = "ranged",
				Strength = 0.5, Agility = 1.05, Stamina = 0.1, Intellect = E, Spirit = E,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.8, Crit = 0.8, Hit = 0.4,
				Expertise = 0.1, Versatility = 0.8, Multistrike = 1, Mastery = E, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1.0, DamageSpellProc = E, MeleeProc = E, RangedProc = 1,
				DPS = 2
			},
			["Beast Mastery"] = {
				weapons = "ranged",
				Strength = 0.5, Agility = 1.05, Stamina = 0.1, Intellect = E, Spirit = E,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.9, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.8, Crit = 1.1, Hit = 0.4,
				Expertise = 0.1, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1.0, DamageSpellProc = E, MeleeProc = E, RangedProc = 1,
				DPS = 2
			},
			["Marksmanship"] = {
				weapons = "ranged",
				Strength = E, Agility = 1.05, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.005, Dodge = E, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.61, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.66, Hit = 3.49,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.38, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			},
			["Survival"] = {
				Strength = E, Agility = 1.05, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.005, Dodge = E, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.33, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.37, Hit = 3.19,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.27, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			}
		},
		["MAGE"] = {
			["None"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 5.16, Spirit = 0.05,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 2.8, SpellPenetration = 0.005, Haste = 1.28, Mp5 = .005,
				AttackPower = E, ArmorPenetration = E, Crit = 1.34, Hit = 3.21,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.4, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Arcane"] = {
				Strength = E, Agility = E, Stamina = 0.01, Intellect = 1, Spirit = E,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.6, SpellPenetration = 0.2, Haste = 0.5, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 0.9, Hit = 0.7,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = 1, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Fire"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 0.05,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.8, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 1.2, Hit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = 1, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Frost"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 0.05,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.9, SpellPenetration = 0.3, Haste = 0.8, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 0.8, Hit = 0.7,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = 1, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			}
		},
		["MONK"] = {
			["None"] = {
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 1.75,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = 1, RangedProc = E,
				DPS = 3.075
			},
			["Brewmaster"] = {
				weapons = "2h",
				Strength = E, Agility = 1.05, Stamina = 1, Intellect = E, Spirit = E,
				Armor = 0.8, Dodge = 0.4, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 0.3,
				Expertise = 0.4, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = 1, RangedProc = E,
				DPS = 2
			},
			["Windwalker"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 1.75,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = 1, RangedProc = E,
				DPS = 3.075
			},
			["Mistweaver"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 0.60,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.85, SpellPenetration = E, Haste = 0.8, Mp5 = 0.05,
				AttackPower = E, ArmorPenetration = E, Crit = 0.6, Hit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.65, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 1, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 1
			}
		},
		["PALADIN"] = {
			["None"] = {
				Strength = 2.33, Agility = E, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.79, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 0.98, Hit = 1.77,
				Expertise = 1.3, Versatility = 0.8, Multistrike = 1, Mastery = 1.13, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			},
			["Holy"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 0.8, Spirit = 0.9,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = 0.7, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 1, Hit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.3, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 1, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Protection"] = {
				weapons = "weapon and shield",
				Strength = 1, Agility = 0.3, Stamina = 0.65, Intellect = 0.05, Spirit = E,
				Armor = 0.05, Dodge = 0.8, Parry = 0.75, Block = 0.8, SpellPower = 0.05,
				AttackPower = 0.4, Haste = 0.5, ArmorPenetration = 0.1,
				Crit = 0.25, Hit = E, Expertise = 0.2, Versatility = 0.8, Multistrike = 1, Mastery = 0.05, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				MeleeProc = 1.0, SpellProc = 0.5, DamageProc = 1.0,
				DPS = 2
			},
			["Retribution"] = {
				weapons = "2h",
				Strength = 2.33, Agility = E, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.79, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 0.98, Hit = 1.77,
				Expertise = 1.3, Versatility = 0.8, Multistrike = 1, Mastery = 1.13, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			}
		},
		["PRIEST"] = {
			["None"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = 2.75, SpellPenetration = E, Haste = 2, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 1.6, Hit = 1.95,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.7, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Discipline"] = {
				Strength = E, Agility = E, Stamina = E, Intellect = 1, Spirit = 1,
				Armor = 0.0001, Dodge = E, Parry = E, Block = E,
				SpellPower = 0.8, SpellPenetration = E, Haste = 1, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 0.25, Hit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 1.0, DamageProc = 0.5, DamageSpellProc = 0.5, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Holy"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = 1, SpellPenetration = E, Haste = 0.47, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 0.47, Hit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.36, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = 1, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Shadow"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 0.1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = 1, SpellPenetration = E, Haste = 1, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 1, Hit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			}
		},
		["ROGUE"] = {
			["None"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 1.75,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 3.075
			},
			["Assassination"] = {
				weapons = "dagger",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 1.75,
				Expertise = 1.1, Versatility = 0.8, Multistrike = 1, Mastery = 1.3, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			},
			["Outlaw"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 1.75,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 3.075
			},
			["Combat"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.1, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.05, Mp5 = E,
				AttackPower = 1, ArmorPenetration = E, Crit = 1.1, Hit = 1.75,
				Expertise = 1.85, Versatility = 0.8, Multistrike = 1, Mastery = 1.5, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 3.075
			},
			["Subtlety"] = {
				weapons = "dagger and any",
				Strength = 0.3, Agility = 1.1, Stamina = 0.2, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = 0.1, Parry = 0.1, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.5, Mp5 = E,
				AttackPower = 0.4, ArmorPenetration = E, Crit = 1.1, Hit = 0.6,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = 1, RangedProc = E,
				DPS = 2
			}
		},
		["SHAMAN"] = {
			["None"] = {
				Strength = E, Agility = 1, Stamina = 0.05, Intellect = 1, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 1, SpellPenetration = 1, Haste = 1, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 1, Crit = 1.11, Hit = 2.7,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.62, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			},
			["Elemental"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 1,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.6, SpellPenetration = 0.1, Haste = 0.9, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 0.9, Hit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = 1, MeleeProc = E, RangedProc = E,
				DPS = 2
			},
			["Enhancement"] = {
				weapons = "dual wield",
				Strength = E, Agility = 1.05, Stamina = 0.1, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.95, Mp5 = E,
				AttackPower = 1, ArmorPenetration = 0.4, Crit = 1, Hit = 0.8,
				Expertise = 0.3, Versatility = 0.8, Multistrike = 0.95, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = 1, DamageSpellProc = E, MeleeProc = 1, RangedProc = E,
				DPS = 2
			},
			["Restoration"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 1, Spirit = 0.65,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 0.75, SpellPenetration = E, Haste = 0.6, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 0.4, Hit = E,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 0.55, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			}
		},
		["WARLOCK"] = {
			["None"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 3.68, Spirit = 0.005,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 2.81, SpellPenetration = 0.05, Haste = 2.32, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 1.79, Hit = 2.78,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.24, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Affliction"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 3.68, Spirit = 0.005,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 2.81, SpellPenetration = 0.05, Haste = 2.32, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 1.79, Hit = 2.78,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.24, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Demonology"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 3.79, Spirit = 0.005,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 2.91, SpellPenetration = 0.05, Haste = 2.37, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 1.95, Hit = 3.74,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 2.57, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			},
			["Destruction"] = {
				Strength = E, Agility = E, Stamina = 0.05, Intellect = 3.3, Spirit = 0.005,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = 2.62, SpellPenetration = 0.05, Haste = 2.08, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 1.4, Hit = 2.83,
				Expertise = E, Versatility = 0.8, Multistrike = 1, Mastery = 1.4, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 0.01
			}
		},
		["WARRIOR"] = {
			["None"] = {
				Strength = 2.02, Agility = E, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 0.88, ArmorPenetration = E, Crit = 1.34, Hit = 2,
				Expertise = 1.46, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			},
			["Arms"] = {
				weapons = "2h",
				Strength = 2.02, Agility = E, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E, Defense = E,
				SpellPower = E, SpellPenetration = E, Haste = 0.8, Mp5 = E,
				AttackPower = 0.88, ArmorPenetration = E, Crit = 1.34, Hit = 2,
				Expertise = 1.46, Versatility = 0.8, Multistrike = 1, Mastery = 0.9, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			},
			["Fury"] = {
				weapons = "2hDW",
				Strength = 2.98, Agility = E, Stamina = 0.05, Intellect = E, Spirit = E,
				Armor = 0.001, Dodge = E, Parry = E, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = 1.37, Mp5 = E,
				AttackPower = 1.36, ArmorPenetration = E, Crit = 1.98, Hit = 2.47,
				Expertise = 2.47, Versatility = 0.8, Multistrike = 1, Mastery = 1.57, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			},
			["Protection"] = {
				weapons = "weapon and shield",
				Strength = 1.2, Agility = E, Stamina = 1.5, Intellect = E, Spirit = E,
				Armor = 0.16, Dodge = 1, Parry = 1.03, Block = E,
				SpellPower = E, SpellPenetration = E, Haste = E, Mp5 = E,
				AttackPower = E, ArmorPenetration = E, Crit = 0.4, Hit = 0.02,
				Expertise = 0.04, Versatility = 0.8, Multistrike = 1, Mastery = 1, ExperienceGained = 100,
				RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
				HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
				DPS = 2
			}
		}
	}
end

TyGearOverrideSpecs = {
	{
		["label"] = TyGearClassList["DEATHKNIGHT"],
		["subLabels"] = {"None", "Blood", "Frost", "Unholy"}
	},
	{
		["label"] = TyGearClassList["DEMONHUNTER"],
		["subLabels"] = {"None", "Havoc", "Vengeance", "Devourer"}
	},
	{
		["label"] = TyGearClassList["DRUID"],
		["subLabels"] = {"None", "Balance", "Feral", "Guardian", "Restoration"}
	},
	{
		["label"] = TyGearClassList["EVOKER"],
		["subLabels"] = {"None", "Devastation", "Preservation", "Augmentation"}
	},
	{
		["label"] = TyGearClassList["HUNTER"],
		["subLabels"] = {"None", "Beast Mastery", "Marksmanship", "Survival"}
	},
	{
		["label"] = TyGearClassList["MAGE"],
		["subLabels"] = {"None", "Arcane", "Fire", "Frost"}
	},
	{
		["label"] = TyGearClassList["MONK"],
		["subLabels"] = {"None", "Brewmaster", "Mistweaver", "Windwalker"}
	},
	{
		["label"] = TyGearClassList["PALADIN"],
		["subLabels"] = {"None", "Holy", "Protection", "Retribution"}
	},
	{
		["label"] = TyGearClassList["PRIEST"],
		["subLabels"] = {"None", "Discipline", "Holy", "Shadow"}
	},
	{
		["label"] = TyGearClassList["ROGUE"],
		["subLabels"] = {"None", "Assassination", "Combat", "Outlaw", "Subtlety"}
	},
	{
		["label"] = TyGearClassList["SHAMAN"],
		["subLabels"] = {"None", "Enhancement", "Elemental", "Restoration"}
	},
	{
		["label"] = TyGearClassList["WARLOCK"],
		["subLabels"] = {"None", "Affliction", "Demonology", "Destruction"}
	},
	{
		["label"] = TyGearClassList["WARRIOR"],
		["subLabels"] = {"None", "Arms", "Fury", "Protection"}
	}
}

-- Specs with a color of their own. Specs not listed here use their class color.
-- Chosen only where the spec has a clear identity, such as Frost mage being blue.
TyGearSpecColors = {
	["DEATHKNIGHT"] = {
		["Blood"] = {0.80, 0.08, 0.08},
		["Frost"] = {0.40, 0.75, 1.00},
		["Unholy"] = {0.35, 0.85, 0.25},
	},
	["DRUID"] = {
		["Balance"] = {0.68, 0.48, 1.00},
		["Guardian"] = {0.72, 0.52, 0.28},
		["Restoration"] = {0.25, 0.85, 0.40},
	},
	["EVOKER"] = {
		["Devastation"] = {0.92, 0.28, 0.24},
		["Preservation"] = {0.30, 0.82, 0.40},
		["Augmentation"] = {0.85, 0.60, 0.28},
	},
	["MAGE"] = {
		["Arcane"] = {0.75, 0.42, 1.00},
		["Fire"] = {1.00, 0.38, 0.10},
		["Frost"] = {0.30, 0.62, 1.00},
	},
	["MONK"] = {
		["Brewmaster"] = {0.90, 0.60, 0.20},
		["Mistweaver"] = {0.35, 0.85, 0.75},
	},
	["PALADIN"] = {
		["Holy"] = {1.00, 0.86, 0.30},
	},
	["PRIEST"] = {
		["Holy"] = {1.00, 0.86, 0.30},
		["Shadow"] = {0.62, 0.38, 0.95},
	},
	["ROGUE"] = {
		["Assassination"] = {0.25, 0.78, 0.30},
		["Subtlety"] = {0.55, 0.40, 0.95},
	},
	["SHAMAN"] = {
		["Restoration"] = {0.25, 0.80, 0.65},
	},
	["WARLOCK"] = {
		["Demonology"] = {0.30, 0.85, 0.22},
		["Destruction"] = {1.00, 0.38, 0.10},
	},
}

-- These classes are not playable on WoW Forever, so they stay out of the override spec list there.
local TyGearClassesHiddenOnForever = {
	["DEATHKNIGHT"] = true,
	["DEMONHUNTER"] = true,
	["EVOKER"] = true,
	["MONK"] = true,
}

-- Spec names that are not Forever talent trees (modern renames or later splits).
-- Weights stay in TyGearDefaultWeights for other clients and legacy saved overrides.
local TyGearSpecsHiddenOnForever = {
	["DRUID"] = {
		["Feral"] = true, -- Forever tree is "Feral Combat"
		["Guardian"] = true, -- bear tank is still Feral Combat
	},
	["ROGUE"] = {
		["Outlaw"] = true, -- Forever tree is "Combat"
	},
}

-- Weapon subclasses each Forever class can learn (including skills not yet trained).
-- Untrained-but-learnable weapons still get tooltip scores; class-incompatible ones are skipped.
-- Built lazily so Enum.ItemWeaponSubclass is available when first needed.
local TyGearForeverClassWeapons
local TyGearForeverKnownWeaponSubclasses

local function TyGearAddForeverWeapon(allowed, known, subclassID)
	if not subclassID then return end
	allowed[subclassID] = true
	known[subclassID] = true
end

local function TyGearEnsureForeverWeaponTables()
	if TyGearForeverClassWeapons then return true end
	local W = Enum and Enum.ItemWeaponSubclass
	if not W then return false end
	-- Fist weapons use Unarmed in the item subclass enum
	local fist = W.Unarmed or W.FistWeapon
	local known = {}
	local function weapons(...)
		local allowed = {}
		for i = 1, select("#", ...) do
			TyGearAddForeverWeapon(allowed, known, select(i, ...))
		end
		return allowed
	end
	TyGearForeverClassWeapons = {
		["DRUID"] = weapons(W.Dagger, fist, W.Mace1H, W.Polearm, W.Staff, W.Mace2H),
		["HUNTER"] = weapons(W.Bows, W.Crossbow, W.Dagger, fist, W.Guns, W.Axe1H, W.Sword1H, W.Polearm, W.Staff, W.Thrown, W.Axe2H, W.Sword2H),
		["MAGE"] = weapons(W.Dagger, W.Sword1H, W.Staff, W.Wand),
		["PALADIN"] = weapons(W.Axe1H, W.Mace1H, W.Sword1H, W.Polearm, W.Axe2H, W.Mace2H, W.Sword2H),
		["PRIEST"] = weapons(W.Dagger, W.Mace1H, W.Staff, W.Wand),
		["ROGUE"] = weapons(W.Bows, W.Crossbow, W.Dagger, fist, W.Guns, W.Axe1H, W.Mace1H, W.Sword1H, W.Thrown),
		["SHAMAN"] = weapons(W.Dagger, fist, W.Axe1H, W.Mace1H, W.Staff, W.Axe2H, W.Mace2H),
		["WARLOCK"] = weapons(W.Dagger, W.Sword1H, W.Staff, W.Wand),
		["WARRIOR"] = weapons(W.Bows, W.Crossbow, W.Dagger, fist, W.Guns, W.Axe1H, W.Mace1H, W.Sword1H, W.Polearm, W.Staff, W.Thrown, W.Axe2H, W.Mace2H, W.Sword2H),
	}
	if W.Fishingpole then known[W.Fishingpole] = true end
	TyGearForeverKnownWeaponSubclasses = known
	return true
end

--true when this Forever class can learn the weapon subclass (trained or not).
--nil when the client/tables can't answer; false when the class can never use it.
--Fishing poles are usable by every class. Uses the real player class, not override weights.
function TyGearForeverClassCanUseWeapon(subclassID)
	if not IS_WOW_FOREVER or not subclassID then return nil end
	if not TyGearEnsureForeverWeaponTables() then return nil end
	local W = Enum.ItemWeaponSubclass
	if W.Fishingpole and subclassID == W.Fishingpole then return true end
	if not TyGearForeverKnownWeaponSubclasses[subclassID] then return nil end
	local class = UnitClassBase("player")
	local allowed = TyGearForeverClassWeapons[class]
	if not allowed then return nil end
	return allowed[subclassID] and true or false
end

-- Classic weapon-skill spells. GetSpellInfo supplies the client locale; English names
-- cover a tooltip read before that spell is cached. 2H entries also accept the merged
-- 1H skill name ("Swords") in case the client does not split one- and two-hand skills.
-- One table keeps these helpers off the file-scope local limit (Lua 5.1 allows 200).
local TyGearWeaponSkill = { cache = {} }

function TyGearWeaponSkill.SpellNameLower(spellID)
	local cached = TyGearWeaponSkill.cache[spellID]
	if cached ~= nil then
		return cached ~= false and cached or nil
	end
	local name
	if C_Spell and C_Spell.GetSpellInfo then
		local info = C_Spell.GetSpellInfo(spellID)
		if type(info) == "table" then
			name = info.name
		elseif type(info) == "string" then
			name = info
		end
	end
	if (type(name) ~= "string" or name == "") and GetSpellInfo then
		local spellName = GetSpellInfo(spellID)
		if type(spellName) == "string" then name = spellName end
	end
	if type(name) ~= "string" or name == "" or (issecretvalue and issecretvalue(name)) then
		return nil
	end
	name = name:lower()
	TyGearWeaponSkill.cache[spellID] = name
	return name
end

function TyGearWeaponSkill.AddName(list, seen, name)
	if type(name) ~= "string" or name == "" then return end
	name = name:lower()
	if seen[name] then return end
	seen[name] = true
	list[#list + 1] = name
end

function TyGearWeaponSkill.Candidates(subclassID)
	local W = Enum and Enum.ItemWeaponSubclass
	if not W or not subclassID then return {} end
	local specs = {}
	local function addSpec(key, spells, names)
		if key then
			specs[key] = { spells = spells, names = names }
		end
	end
	addSpec(W.Axe1H, {196}, {"axes"})
	addSpec(W.Axe2H, {197, 196}, {"two-handed axes", "axes"})
	addSpec(W.Mace1H, {198}, {"maces"})
	addSpec(W.Mace2H, {199, 198}, {"two-handed maces", "maces"})
	addSpec(W.Sword1H, {201}, {"swords"})
	addSpec(W.Sword2H, {202, 201}, {"two-handed swords", "swords"})
	addSpec(W.Dagger, {1180}, {"daggers"})
	addSpec(W.Staff, {227}, {"staves", "staff"})
	addSpec(W.Polearm, {200}, {"polearms"})
	addSpec(W.Bows, {264}, {"bows"})
	addSpec(W.Crossbow, {5011}, {"crossbows"})
	addSpec(W.Guns, {266}, {"guns"})
	addSpec(W.Thrown, {2567}, {"thrown"})
	addSpec(W.Wand, {5009}, {"wands"})
	local fist = W.Unarmed or W.FistWeapon
	addSpec(fist, {15590, 203}, {"fist weapons", "unarmed"})
	if W.FistWeapon and W.FistWeapon ~= fist then
		addSpec(W.FistWeapon, {15590, 203}, {"fist weapons", "unarmed"})
	end
	local entry = specs[subclassID]
	if not entry then return {} end
	local list, seen = {}, {}
	for i = 1, #entry.spells do
		TyGearWeaponSkill.AddName(list, seen, TyGearWeaponSkill.SpellNameLower(entry.spells[i]))
	end
	for i = 1, #entry.names do
		TyGearWeaponSkill.AddName(list, seen, entry.names[i])
	end
	return list
end

-- Whole-word match so "bows" does not match inside "crossbows".
function TyGearWeaponSkill.LineHasName(lowerText, name)
	if lowerText == name then return true end
	local startAt = 1
	while true do
		local first, last = string.find(lowerText, name, startAt, true)
		if not first then return false end
		local before = (first > 1) and string.sub(lowerText, first - 1, first - 1) or ""
		local after = string.sub(lowerText, last + 1, last + 1)
		local beforeOk = (before == "") or (not string.match(before, "%a"))
		local afterOk = (after == "") or (not string.match(after, "%a"))
		if beforeOk and afterOk then return true end
		startAt = first + 1
	end
end

function TyGearWeaponSkill.NameEquals(lowerText, names)
	for i = 1, #names do
		if lowerText == names[i] then return true end
	end
	return false
end

function TyGearWeaponSkill.RequirementPrefix()
	local req = ITEM_REQ_SKILL
	if type(req) == "string" then
		local prefix = string.match(string.lower(req), "^(.-)%%s")
		if prefix and prefix ~= "" then return prefix end
	end
	return "requires "
end

-- True when this lowered tooltip line is an item level requirement ("Requires Level 60").
-- Uses the English phrase plus ITEM_MIN_LEVEL's localized prefix so DE/etc. match too.
-- Class, reputation, and skill requirement lines must not match.
function TyGearLineIsLevelRequirement(lowerText)
	if type(lowerText) ~= "string" or lowerText == "" then return false end
	if string.find(lowerText, "requires level", 1, true) then return true end
	local fmt = ITEM_MIN_LEVEL
	if type(fmt) ~= "string" then return false end
	-- ITEM_MIN_LEVEL is e.g. "Requires Level %d"; %%d matches the literal "%d" in that format.
	local prefix = string.match(string.lower(fmt), "^(.-)%%d")
	if not prefix or prefix == "" then return false end
	if string.find(lowerText, prefix, 1, true) ~= 1 then return false end
	return string.match(string.sub(lowerText, #prefix + 1), "^%s*%d+") ~= nil
end

-- Required character level digit from a lowered level-requirement line, or nil.
function TyGearLevelRequirementFromLine(lowerText)
	if not TyGearLineIsLevelRequirement(lowerText) then return nil end
	local n = tonumber(string.match(lowerText, "(%d+)"))
	if not n or n <= 0 then return nil end
	return n
end

-- GetItemInfo's 5th return is itemMinLevel (required character level). Nil when unknown.
function TyGearGetItemMinLevel(itemID, link)
	if not GetItemInfo then return nil end
	local minLevel = select(5, GetItemInfo(link or itemID))
	minLevel = tonumber(minLevel)
	if not minLevel or minLevel <= 0 then return nil end
	return minLevel
end

-- Equip gate only: below itemMinLevel / requiredLevel marks unusable with a clear reason
-- and rollDespiteLevelRequirement so loot rolls still consider the item. Does not use
-- generic "found red text" — level-requirement tooltip lines stay ignored for that path.
function TyGearApplyBelowRequiredLevelEquipGate(info)
	if not info or info.unusable then return info end
	local minLevel = tonumber(info.itemMinLevel) or tonumber(info.requiredLevel)
	if not minLevel or minLevel <= 0 then
		minLevel = TyGearGetItemMinLevel(info.id, info.link)
	end
	minLevel = tonumber(minLevel)
	if not minLevel or minLevel <= 0 then return info end
	info.itemMinLevel = minLevel
	local playerLevel = UnitLevel and UnitLevel("player")
	playerLevel = tonumber(playerLevel)
	if not playerLevel or playerLevel >= minLevel then return info end
	info.belowRequiredLevel = 1
	if minLevel - playerLevel <= 5 then
		info.Within5levels = 1
	end
	info.rollDespiteLevelRequirement = 1
	info.unusable = 1
	info.reason = "(requires level "..tostring(minLevel)..")"
	return info
end

--true when this lowered tooltip line is an untrained weapon skill the class can still learn.
--Fishing poles and weapons the class can never learn stay ordinary unusable lines.
function TyGearLineIsLearnableWeaponSkillRequirement(info, lowerText)
	if type(lowerText) ~= "string" or lowerText == "" then return false end
	if not info or not Enum or not Enum.ItemClass or info.classID ~= Enum.ItemClass.Weapon then return false end
	if TyGearIsFishingPole and TyGearIsFishingPole(info.classID, info.subclassID) then return false end
	if TyGearForeverClassCanUseWeapon(info.subclassID) ~= true then return false end
	if TyGearLineIsLevelRequirement(lowerText) then return false end
	local names = TyGearWeaponSkill.Candidates(info.subclassID)
	if #names == 0 then return false end
	local prefix = TyGearWeaponSkill.RequirementPrefix()
	if not string.find(lowerText, prefix, 1, true) and not TyGearWeaponSkill.NameEquals(lowerText, names) then
		return false
	end
	for i = 1, #names do
		if TyGearWeaponSkill.LineHasName(lowerText, names[i]) then
			return true
		end
	end
	return false
end

local function TyGearWrapRGB(text, r, g, b)
	if CreateColor then
		return CreateColor(r, g, b):WrapTextInColorCode(text)
	end
	return string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), text)
end

function TyGearClassColoredText(classToken, text)
	local color = RAID_CLASS_COLORS and classToken and RAID_CLASS_COLORS[classToken]
	if not (color and text) then return text end
	if color.WrapTextInColorCode then
		return color:WrapTextInColorCode(text)
	end
	if color.colorStr then
		return color.colorStr..text.."|r"
	end
	if color.r then
		return TyGearWrapRGB(text, color.r, color.g, color.b)
	end
	return text
end

function TyGearSpecColoredText(classToken, specName)
	local rgb = classToken and TyGearSpecColors[classToken] and TyGearSpecColors[classToken][specName]
	if rgb then
		return TyGearWrapRGB(specName, rgb[1], rgb[2], rgb[3])
	end
	return TyGearClassColoredText(classToken, specName)
end

-- Colors a saved "Class: Spec" value for the closed dropdown. The player's class shows only the spec.
function TyGearColorizeSpecChoice(value)
	if type(value) ~= "string" then return value end
	local localizedClass, spec = string.match(value, "^(.-): (.+)$")
	if not (localizedClass and spec and TyGearReverseClassList) then return value end
	local classToken = TyGearReverseClassList[localizedClass]
	if not classToken then return value end
	local playerClass = UnitClassBase and UnitClassBase("player")
	if classToken == playerClass then
		return TyGearSpecColoredText(classToken, spec)
	end
	return TyGearClassColoredText(classToken, localizedClass)..": "..TyGearSpecColoredText(classToken, spec)
end

function TyGearGetWeightSpecNames(className)
	local specs = {}
	if TyGearDefaultWeights[className] then
		for specName in pairs(TyGearDefaultWeights[className]) do
			specs[specName] = true
		end
	end
	if TyGearMythicSimWeights and TyGearMythicSimWeights[className] then
		for specName in pairs(TyGearMythicSimWeights[className]) do
			specs[specName] = true
		end
	end
	return specs
end

function TyGearSortSpecNames(specOrder)
	table.sort(specOrder, function(a, b)
		if a == "None" then
			return true
		elseif b == "None" then
			return false
		else
			return a < b
		end
	end)
	return specOrder
end

-- tygear-persist:begin
function TyGearStripInlineColorCodes(text)
	if type(text) ~= "string" then return nil end
	text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
	text = string.gsub(text, "|r", "")
	text = string.gsub(text, "^%s+", "")
	text = string.gsub(text, "%s+$", "")
	if text == "" then return nil end
	return text
end

-- "LocalizedClass: Spec", a bare spec name, or the same text with UI color codes.
-- Returns nil when this character's class is unknown or the spec is not one of its weights.
-- Does not substitute a default; callers decide what to do with nil.
function TyGearCanonicalPlayerSpecSetting(specString)
	local playerClass = UnitClassBase and UnitClassBase("player")
	local playerLocalized = playerClass and TyGearClassList and TyGearClassList[playerClass]
	if not (playerClass and playerLocalized and TyGearGetWeightSpecNames) then return nil end
	local stripped = TyGearStripInlineColorCodes(specString)
	if not stripped then return nil end
	local spec = string.match(stripped, "^.-:%s*(.+)$")
	if not spec or spec == "" then
		spec = stripped
	end
	spec = string.gsub(spec, "^%s+", "")
	spec = string.gsub(spec, "%s+$", "")
	local names = TyGearGetWeightSpecNames(playerClass)
	local canonical = names[spec] and spec or nil
	if not canonical then
		local lower = string.lower(spec)
		for name in pairs(names) do
			if string.lower(name) == lower then
				canonical = name
				break
			end
		end
	end
	if not canonical then return nil end
	local hiddenSpecs = IS_WOW_FOREVER and TyGearSpecsHiddenOnForever and TyGearSpecsHiddenOnForever[playerClass]
	if hiddenSpecs and hiddenSpecs[canonical] then return nil end
	return playerLocalized..": "..canonical
end

-- Keep a saved "Class: Spec" on this character's class; migrate older cross-class picks.
-- A saved spec is kept when it is one of this class's specs, even if the class label
-- no longer matches (color codes, gender, or a previous locale). When the player is not
-- ready yet, the saved text is returned unchanged instead of the fallback: login used
-- to replace SecondarySpecName with the default whenever the class list was not ready.
function TyGearEnsurePlayerClassSpecSetting(specString, fallback)
	local canonical = TyGearCanonicalPlayerSpecSetting(specString)
	if canonical then return canonical end
	local playerClass = UnitClassBase and UnitClassBase("player")
	local playerLocalized = playerClass and TyGearClassList and TyGearClassList[playerClass]
	if not playerLocalized then
		local stripped = TyGearStripInlineColorCodes(specString)
		if stripped then return stripped end
	end
	if fallback ~= nil then return fallback end
	if playerLocalized then
		return TyGearGetDefaultOverrideSpec() or (playerLocalized..": None")
	end
end

function TyGearSpecChoiceIsSelected(current, value, label)
	if current == value or (label and current == label) then return true end
	local canonical = TyGearCanonicalPlayerSpecSetting(current)
	if not canonical then return false end
	if canonical == value then return true end
	if label and TyGearCanonicalPlayerSpecSetting(label) == canonical then return true end
	return false
end

-- Per-character spec keys used to be written into the shared saved table.
-- Move them once, then drop the shared copy so the next logout cannot resurrect it.
function TyGearAdoptCharacterSpecSettings(charDB, accountDB)
	if type(charDB) ~= "table" or type(accountDB) ~= "table" then return end
	local keys = { "Override", "OverrideSpec", "SecondarySpec", "SecondarySpecName" }
	for _, key in ipairs(keys) do
		if charDB[key] == nil and accountDB[key] ~= nil then
			charDB[key] = accountDB[key]
		end
		accountDB[key] = nil
	end
end

-- Menu radios call the responder as responder(data, menuInput). data is the spec
-- string. menuInput is a click-context table. A truthy table must not win over the
-- spec, or the dropdown writes the previous choice back and the selection never changes.
function TyGearMenuSpecSelection(selected, closureValue)
	if type(selected) == "string" and selected ~= "" then
		return selected
	end
	if type(closureValue) == "string" and closureValue ~= "" then
		return closureValue
	end
end
-- tygear-persist:end

-- Flat list of this character's specs only (None, Assassination, Combat, Subtlety, ...).
-- Stored values stay "LocalizedClass: Spec" for weighting lookups.
function TyGearGetOverrideSpecs()
	local className = UnitClassBase and UnitClassBase("player")
	local localizedClassName = className and TyGearClassList and TyGearClassList[className]
	local overrideSpecs = {}
	if not (className and localizedClassName) then
		TyGearOverrideSpecs = overrideSpecs
		return overrideSpecs
	end
	local specOrder = {}
	local hiddenSpecs = IS_WOW_FOREVER and TyGearSpecsHiddenOnForever and TyGearSpecsHiddenOnForever[className]
	for specName in pairs(TyGearGetWeightSpecNames(className)) do
		if not (hiddenSpecs and hiddenSpecs[specName]) then
			table.insert(specOrder, specName)
		end
	end
	TyGearSortSpecNames(specOrder)
	for i = 1, #specOrder do
		local specName = specOrder[i]
		table.insert(overrideSpecs, {
			["label"] = specName,
			["class"] = className,
			["value"] = localizedClassName..": "..specName,
		})
	end
	TyGearOverrideSpecs = overrideSpecs
	return TyGearOverrideSpecs
end

-- Temporary class/spec while scoring an offspec loot roll (does not change saved Override).
TyGearTemporarySpecOverride = nil

function TyGearParseClassSpecString(specString)
	specString = TyGearStripInlineColorCodes(specString)
	if type(specString) ~= "string" or specString == "" then return end
	local localizedClass, spec = string.match(specString, "(.+): ?(.+)")
	if not (localizedClass and spec) then return end
	local classToken = TyGearReverseClassList and TyGearReverseClassList[localizedClass]
	if not (classToken and TyGearReverseClassIDList and TyGearReverseClassIDList[classToken]) then return end
	return localizedClass, classToken, spec, TyGearReverseClassIDList[classToken].id
end

function TyGearGetClassAndSpec()
	if TyGearTemporarySpecOverride then
		local t = TyGearTemporarySpecOverride
		return t.localizedClass, t.class, t.spec, t.classID
	end
	local cacheKey = (TyGearCharDB and TyGearCharDB.Override and (TyGearCharDB.OverrideSpec or "1")) or "0"
	if TyGearClassSpecCacheKey == cacheKey and TyGearCachedClass then
		return TyGearCachedClassLocalized, TyGearCachedClass, TyGearCachedSpec, TyGearCachedClassID
	end
	local localizedClass, class, spec, classID

	-- Override가 켜져 있고 저장된 OverrideSpec 이 있으면 거기서 먼저 시도
	if TyGearCharDB.Override and TyGearCharDB.OverrideSpec then
		-- "죽음의 기사: Blood" / "악마사냥꾼: Havoc" 같은 형식 가정
		localizedClass, class, spec, classID = TyGearParseClassSpecString(TyGearCharDB.OverrideSpec)
	end

	-- 위에서 제대로 못 구했으면 실제 캐릭 정보로 fallback
	if (localizedClass == nil) or (class == nil) or (spec == nil) or (classID == nil) then
		localizedClass, class, spec, classID = TyGearDetectClassAndSpec()
	end

	TyGearClassSpecCacheKey = cacheKey
	TyGearCachedClassLocalized, TyGearCachedClass, TyGearCachedSpec, TyGearCachedClassID = localizedClass, class, spec, classID
	return localizedClass, class, spec, classID
end


function TyGearDetectClassAndSpec()
	local localizedClass, class, spec, classID
	class, classID = UnitClassBase("player")
	localizedClass = TyGearClassIDList[classID].localizedName
	spec = TyGearDetectSpec()
	return localizedClass, class, spec, classID
end

TyGearStatWeightSystemMythicSim = "MythicSim"
TyGearStatWeightSystemPawn = "Pawn"
TyGearStatWeightSystemForeverLevelingBIS = "ForeverLevelingBIS"
TyGearStatWeightSystemPersonal = "Personal"
TyGearPersonalStatWeightsExportHeader = "TyGear Personal Stat Weights v1"
TyGearFLBOnChangedRegistered = false

-- Forever Leveling BiS API → TyGear weight-table keys. Missing FLB keys stay at E.
-- Weapon DPS/speed from GetWeights become TyGearCurrentWeighting.weapon; TyGear still scores items itself.
TyGearFLBStatKeyMap = {
	str = "Strength",
	agi = "Agility",
	sta = "Stamina",
	int = "Intellect",
	spi = "Spirit",
	exprtng = "Expertise",
	splpen = "SpellPenetration",
	defrtng = "Defense",
	block = "Block",
	manargn = "Mp5",
	critPct = "Crit",
	hitPct = "Hit",
	dodgePct = "Dodge",
	parryPct = "Parry",
}

TyGearFLBSpecKeyByClass = {
	WARRIOR = { Arms = "arms", Fury = "fury", Protection = "protection" },
	PALADIN = { Holy = "holy", Protection = "protection", Retribution = "retribution" },
	HUNTER = { ["Beast Mastery"] = "beastmastery", Marksmanship = "marksmanship", Survival = "survival" },
	ROGUE = { Assassination = "assassination", Combat = "combat", Subtlety = "subtlety" },
	PRIEST = { Discipline = "discipline", Holy = "holy", Shadow = "shadow" },
	SHAMAN = { Elemental = "elemental", Enhancement = "enhancement", Restoration = "restoration" },
	MAGE = { Arcane = "arcane", Fire = "fire", Frost = "frost" },
	WARLOCK = { Affliction = "affliction", Demonology = "demonology", Destruction = "destruction" },
	DRUID = {
		Balance = "balance",
		Feral = "feral",
		["Feral Combat"] = "feral",
		["Feral (Bear)"] = "bear",
		Guardian = "bear",
		Restoration = "restoration",
	},
}

TyGearFLBWeaponsBySetup = {
	twohand = "2h",
	dualwield = "dual wield",
	shield = "weapon and shield",
	held = "any",
	onehand = "any",
}

-- Editable EP weights. forever = false stays out of the Forever tab (those stats are not on gear there).
-- code is the short token used by the TG2 import/export string. localeKey reuses the lowercase tooltip word.
TyGearPersonalStatFields = {
	{ key = "Strength", code = "Str", label = "Strength", localeKey = "strength" },
	{ key = "Agility", code = "Agi", label = "Agility", localeKey = "agility" },
	{ key = "Stamina", code = "Sta", label = "Stamina", localeKey = "stamina" },
	{ key = "Intellect", code = "Int", label = "Intellect", localeKey = "intellect" },
	{ key = "Spirit", code = "Spi", label = "Spirit", localeKey = "spirit" },
	{ key = "Armor", code = "Arm", label = "Armor", localeKey = "armor" },
	{ key = "Dodge", code = "Dod", label = "Dodge" },
	{ key = "Parry", code = "Par", label = "Parry" },
	{ key = "Block", code = "Blk", label = "Block", localeKey = "block" },
	{ key = "Defense", code = "Def", label = "Defense" },
	{ key = "AttackPower", code = "AP", label = "Attack Power" },
	{ key = "SpellPower", code = "SP", label = "Spell Power" },
	{ key = "ArcaneDamage", code = "Arc", label = "Arcane Damage", school = true },
	{ key = "FireDamage", code = "Fir", label = "Fire Damage", school = true },
	{ key = "FrostDamage", code = "Fro", label = "Frost Damage", school = true },
	{ key = "HolyDamage", code = "Hol", label = "Holy Damage", school = true },
	{ key = "NatureDamage", code = "Nat", label = "Nature Damage", school = true },
	{ key = "ShadowDamage", code = "Sha", label = "Shadow Damage", school = true },
	{ key = "Crit", code = "Cri", label = "Crit" },
	{ key = "SpellCrit", code = "SC", label = "Spell Crit" },
	{ key = "Hit", code = "Hit", label = "Hit" },
	{ key = "SpellHit", code = "SH", label = "Spell Hit" },
	{ key = "Haste", code = "Has", label = "Haste" },
	{ key = "Expertise", code = "Exp", label = "Expertise" },
	{ key = "ArmorPenetration", code = "ArP", label = "Armor Penetration" },
	{ key = "SpellPenetration", code = "SpP", label = "Spell Penetration" },
	{ key = "Mp5", code = "Mp5", label = "Mana per 5" },
	{ key = "DPS", code = "DPS", label = "Weapon DPS" },
	{ key = "Damage", code = "Dmg", label = "Weapon Damage" },
	{ key = "HealingProc", code = "HP", label = "Healing Proc" },
	{ key = "DamageProc", code = "DP", label = "Damage Proc" },
	{ key = "DamageSpellProc", code = "DSP", label = "Spell Damage Proc" },
	{ key = "MeleeProc", code = "MP", label = "Melee Proc" },
	{ key = "RangedProc", code = "RP", label = "Ranged Proc" },
	{ key = "Mastery", code = "Mas", label = "Mastery", forever = false },
	{ key = "Versatility", code = "Ver", label = "Versatility", forever = false },
	{ key = "Multistrike", code = "MS", label = "Multistrike", forever = false },
	{ key = "RedSockets", code = "RS", label = "Red Socket", forever = false },
	{ key = "YellowSockets", code = "YS", label = "Yellow Socket", forever = false },
	{ key = "BlueSockets", code = "BS", label = "Blue Socket", forever = false },
	{ key = "MetaSockets", code = "Meta", label = "Meta Socket", forever = false },
	{ key = "ExperienceGained", code = "XP", label = "Experience Gained" },
}

function TyGearIsPawnReady()
	return (PawnIsReady ~= nil) and PawnIsReady()
end

-- Forever Leveling BiS API v2+ exposes GetWeights. TyGear only reads weights; scoring stays internal.
function TyGearIsForeverLevelingBISReady()
	local api = ForeverLevelingBiS_API
	return api ~= nil and (api.version or 1) >= 2 and type(api.GetWeights) == "function"
end

-- Gray label used when a dropdown choice exists but cannot be selected (e.g. Pawn not loaded).
function TyGearFadeDisabledOptionLabel(label)
	if type(label) ~= "string" then return label end
	if GRAY_FONT_COLOR and GRAY_FONT_COLOR.WrapTextInColorCode then
		return GRAY_FONT_COLOR:WrapTextInColorCode(label)
	end
	if GRAY_FONT_COLOR_CODE and FONT_COLOR_CODE_CLOSE then
		return GRAY_FONT_COLOR_CODE..label..FONT_COLOR_CODE_CLOSE
	end
	return "|cff808080"..label.."|r"
end

-- Stat weight system dropdown entries. Optional engines stay visible when unloaded, but faded and not selectable.
function TyGearGetStatWeightSystemDropdownOptions()
	local pawnReady = TyGearIsPawnReady()
	local pawnLabel = pawnReady and L["Pawn"] or TyGearFadeDisabledOptionLabel(L["Pawn (not loaded)"])
	local flbReady = TyGearIsForeverLevelingBISReady()
	local flbLabel = flbReady and L["Forever Leveling BiS"] or TyGearFadeDisabledOptionLabel(L["Forever Leveling BiS (not loaded)"])
	return {
		{ ["label"] = L["MythicSim"], ["value"] = TyGearStatWeightSystemMythicSim },
		{ ["label"] = pawnLabel, ["value"] = TyGearStatWeightSystemPawn, ["disabled"] = not pawnReady },
		{ ["label"] = flbLabel, ["value"] = TyGearStatWeightSystemForeverLevelingBIS, ["disabled"] = not flbReady },
		{ ["label"] = L["Personal Stat Weights"], ["value"] = TyGearStatWeightSystemPersonal },
	}
end

function TyGearGetStatWeightSystem()
	local system = TyGearDB and TyGearDB.StatWeightSystem
	if system == TyGearStatWeightSystemPawn
	or system == TyGearStatWeightSystemForeverLevelingBIS
	or system == TyGearStatWeightSystemPersonal then
		return system
	end
	return TyGearStatWeightSystemMythicSim
end

function TyGearSetStatWeightSystem(system)
	if not TyGearDB then return false end
	if system == TyGearStatWeightSystemPawn then
		if not TyGearIsPawnReady() then
			return false
		end
		TyGearDB.StatWeightSystem = TyGearStatWeightSystemPawn
		TyGearDB.UsePawn = true
	elseif system == TyGearStatWeightSystemForeverLevelingBIS then
		if not TyGearIsForeverLevelingBISReady() then
			return false
		end
		TyGearDB.StatWeightSystem = TyGearStatWeightSystemForeverLevelingBIS
		TyGearDB.UsePawn = false
		TyGearEnsureForeverLevelingBISOnChanged()
	elseif system == TyGearStatWeightSystemPersonal then
		TyGearDB.StatWeightSystem = TyGearStatWeightSystemPersonal
		TyGearDB.UsePawn = false
	else
		TyGearDB.StatWeightSystem = TyGearStatWeightSystemMythicSim
		TyGearDB.UsePawn = false
	end
	TyGearWeightingCacheKey = nil
	if TyGearSetStatWeights then TyGearSetStatWeights() end
	if TyGearUpdateBestItems then TyGearUpdateBestItems() end
	if TyGearRefreshPawnOptionsVisibility then TyGearRefreshPawnOptionsVisibility() end
	if TyGearRefreshPersonalStatWeightEditors then TyGearRefreshPersonalStatWeightEditors() end
	return true
end

-- Override Pawn scale (and its dropdown) only belong in the menu while Pawn is loaded and selected.
function TyGearRefreshPawnOptionsVisibility()
	local show = TyGearGetStatWeightSystem() == TyGearStatWeightSystemPawn and TyGearIsPawnReady()
	local check = _G["TyGearOverridePawnScaleCheckButton"]
	local dropDown = _G["TyGearPawnScaleDropdown"]
	-- Block rows own the checkbox; hide the whole row so Relayout can collapse the gap.
	local row = check and check:GetParent()
	if row and row.tyGearMeasure then
		row:SetShown(show)
	else
		if check then check:SetShown(show) end
		if dropDown then dropDown:SetShown(show) end
	end
	if TyGearOptionsPage and TyGearOptionsPage.Relayout then
		TyGearOptionsPage:Relayout()
	end
end

-- Older installs only had UsePawn. Prefer MythicSim unless the player had already enabled Pawn.
-- If an optional engine was saved but is not loaded, fall back to MythicSim.
function TyGearMigrateStatWeightSystem()
	if not TyGearDB then return end
	if TyGearDB.StatWeightSystem ~= TyGearStatWeightSystemMythicSim
	and TyGearDB.StatWeightSystem ~= TyGearStatWeightSystemPawn
	and TyGearDB.StatWeightSystem ~= TyGearStatWeightSystemForeverLevelingBIS
	and TyGearDB.StatWeightSystem ~= TyGearStatWeightSystemPersonal then
		if TyGearDB.UsePawn and TyGearIsPawnReady() then
			TyGearDB.StatWeightSystem = TyGearStatWeightSystemPawn
		else
			TyGearDB.StatWeightSystem = TyGearStatWeightSystemMythicSim
		end
	end
	if TyGearDB.StatWeightSystem == TyGearStatWeightSystemPawn and not TyGearIsPawnReady() then
		TyGearDB.StatWeightSystem = TyGearStatWeightSystemMythicSim
	end
	if TyGearDB.StatWeightSystem == TyGearStatWeightSystemForeverLevelingBIS and not TyGearIsForeverLevelingBISReady() then
		TyGearDB.StatWeightSystem = TyGearStatWeightSystemMythicSim
	end
	TyGearDB.UsePawn = (TyGearDB.StatWeightSystem == TyGearStatWeightSystemPawn)
end

function TyGearMapSpecToForeverLevelingBIS(class, spec)
	if not class or not spec or spec == "None" then return nil end
	local byClass = TyGearFLBSpecKeyByClass[class]
	return byClass and byClass[spec] or nil
end

-- Map Forever Leveling BiS GetWeights() into a TyGear weight table. Does not call ScoreItem/GetGain/IsUpgrade.
function TyGearConvertForeverLevelingBISWeights(weights, setup, flbSpec)
	if type(weights) ~= "table" then return nil end
	local function num(value)
		return tonumber(value) or 0
	end
	local out = {
		Strength = E, Agility = E, Stamina = E, Intellect = E, Spirit = E,
		Armor = E, Dodge = E, Parry = E, Block = E, Defense = E,
		SpellPower = E, SpellPenetration = E, Haste = E, Mp5 = E,
		AttackPower = E, ArmorPenetration = E, Crit = E, SpellCrit = E, Hit = E, SpellHit = E,
		Expertise = E, Versatility = E, Multistrike = E, Mastery = E, ExperienceGained = E,
		RedSockets = E, YellowSockets = E, BlueSockets = E, MetaSockets = E,
		HealingProc = E, DamageProc = E, DamageSpellProc = E, MeleeProc = E, RangedProc = E,
		DPS = E, Damage = E,
	}
	for flbKey, tyGearKey in pairs(TyGearFLBStatKeyMap) do
		local value = num(weights[flbKey])
		if value ~= 0 then
			out[tyGearKey] = value
		end
	end
	local armor = num(weights.armor) + num(weights.armorbonus)
	if armor ~= 0 then
		out.Armor = armor
	end
	if num(weights.block) == 0 and num(weights.blockPct) ~= 0 then
		out.Block = num(weights.blockPct)
	end
	out.AttackPower = math.max(num(weights.atkpwr), num(weights.rgdatkpwr), num(weights.feratkpwr))
	if out.AttackPower == 0 then out.AttackPower = E end
	out.SpellPower = math.max(
		num(weights.splpwr), num(weights.spldmg), num(weights.splheal),
		num(weights.arcsplpwr), num(weights.firsplpwr), num(weights.frosplpwr),
		num(weights.holsplpwr), num(weights.natsplpwr), num(weights.shasplpwr)
	)
	if out.SpellPower == 0 then out.SpellPower = E end
	-- Personal baselines can weight each school. A missing FLB school key stays unset so
	-- the personal row can default that school to Spell Power. FLB scoring uses the raw table.
	if weights.arcsplpwr ~= nil then out.ArcaneDamage = num(weights.arcsplpwr) end
	if weights.firsplpwr ~= nil then out.FireDamage = num(weights.firsplpwr) end
	if weights.frosplpwr ~= nil then out.FrostDamage = num(weights.frosplpwr) end
	if weights.holsplpwr ~= nil then out.HolyDamage = num(weights.holsplpwr) end
	if weights.natsplpwr ~= nil then out.NatureDamage = num(weights.natsplpwr) end
	if weights.shasplpwr ~= nil then out.ShadowDamage = num(weights.shasplpwr) end

	-- Prefer FLB's hand setup (twohand/held/…). Do not let wand/bow rangedDps redefine it.
	local setupWeapons = setup and TyGearFLBWeaponsBySetup[setup]
	out.weapons = setupWeapons or "any"
	local dps = num(weights.dps)
	local ohDps = num(weights.ohDps)
	local rangedDps = num(weights.rangedDps)
	-- FLB speed weights are per 0.1s slower than the reference; TyGear multiplies by (speed - norm) in seconds.
	local speedBonus = num(weights.speed) * 10
	local rangedSpeedBonus = num(weights.rangedSpeed) * 10
	local speedRef = tonumber(weights.speedRef)
	local rangedSpeedRef = tonumber(weights.rangedSpeedRef) or 2.8

	if flbSpec == "feral" or flbSpec == "bear" then
		out.weapon = {
			feral = true,
			mh_dps = (dps > E) and dps or 0,
			oh_dps = 0,
		}
	elseif rangedDps > E and dps <= E then
		-- Casters publish rangedDps for wands while still using 2H or 1H+frill.
		-- Forever/pre-MoP keeps ranged in its own slot, so wand EP must not set weapons="ranged"
		-- (that rejected holdables as "invalid item" for Shadow Priest under FLB).
		if setupWeapons or IS_WOW_FOREVER or TOC_VERSION_CURRENT < TOC_VERSION_MOP then
			out.weapon = { mh_dps = 0, oh_dps = 0 }
		else
			out.weapons = "ranged"
			out.weapon = {
				ranged = true,
				mh_dps = rangedDps,
				oh_dps = 0,
				norm_speed = rangedSpeedRef,
				speed_bonus = rangedSpeedBonus,
			}
		end
	elseif dps > E or ohDps > E or speedBonus > E then
		local pref = out.weapons
		out.weapon = {
			mh_dps = dps,
			oh_dps = ohDps,
			norm_speed = speedRef or ((pref == "2h") and 3.3 or 2.4),
			speed_bonus = speedBonus,
		}
	else
		out.weapon = { mh_dps = 0, oh_dps = 0 }
	end
	-- Keep ranged DPS/speed even when melee weights drove the primary weapon table (rogue/warrior thrown, hunter with both).
	if out.weapon and (rangedDps > E or rangedSpeedBonus ~= 0) then
		out.weapon.ranged_dps = rangedDps
		out.weapon.ranged_norm_speed = rangedSpeedRef
		out.weapon.ranged_speed_bonus = rangedSpeedBonus
	end
	return out
end

-- True when FLB's picked spec is a build of flbSpec (Shadow PvP, Shockadin, ...).
function TyGearIsForeverLevelingBISBuildOf(api, class, mainSpec, flbSpec)
	if type(api.GetBuild) ~= "function" then return false end
	local ok, build = pcall(api.GetBuild, class, mainSpec)
	return ok and type(build) == "table" and build.parent == flbSpec
end

-- forScoring: the weights TyGear scores with. Personal baselines keep the legacy conversion.
function TyGearGetForeverLevelingBISWeighting(class, spec, forScoring)
	if not TyGearIsForeverLevelingBISReady() then
		return nil, nil
	end
	local api = ForeverLevelingBiS_API
	local flbSpec = TyGearMapSpecToForeverLevelingBIS(class, spec)
	local setup
	local mainSpec, mainSetup, classFile
	if type(api.GetSpec) == "function" then
		local ok
		ok, mainSpec, mainSetup, classFile = pcall(api.GetSpec)
		if not ok then mainSpec, mainSetup, classFile = nil, nil, nil end
	end
	local ok, weights
	if (not flbSpec) or spec == "None" then
		-- No TyGear talent tree yet: use the main spec/setup the player picked in Forever Leveling BiS.
		ok, weights = pcall(api.GetWeights)
		flbSpec = mainSpec
		setup = mainSetup
	else
		if classFile == class and mainSpec then
			if mainSpec == flbSpec or (flbSpec == "survival" and mainSpec == "survivalmelee")
			or (forScoring and TyGearIsForeverLevelingBISBuildOf(api, class, mainSpec, flbSpec)) then
				flbSpec = mainSpec
				setup = mainSetup
			end
		end
		ok, weights = pcall(api.GetWeights, class, flbSpec, nil, setup)
	end
	if not ok then
		return nil, nil
	end
	if forScoring and (type(weights) ~= "table" or next(weights) == nil) then
		return nil, nil
	end
	local converted = TyGearConvertForeverLevelingBISWeights(weights, setup, flbSpec)
	if not converted then
		return nil, nil
	end
	if forScoring then
		-- TyGearDetermineItemScore scores each FLB key directly from this table.
		local formSpec = flbSpec
		if class == "DRUID" and flbSpec and type(api.GetBuild) == "function" then
			local buildOk, build = pcall(api.GetBuild, class, flbSpec)
			if buildOk and type(build) == "table" and build.parent then formSpec = build.parent end
		end
		converted.flb = TyGearFLBCreateScoring(weights, class, formSpec)
		converted.flb.spec = flbSpec
	end
	return converted, TyGearStatWeightSystemForeverLevelingBIS
end

-- Refresh TyGear weights when Forever Leveling BiS changes its model, profile, or gear context.
function TyGearEnsureForeverLevelingBISOnChanged()
	if TyGearFLBOnChangedRegistered then return end
	local api = ForeverLevelingBiS_API
	if not (api and type(api.OnChanged) == "function") then return end
	TyGearFLBOnChangedRegistered = true
	api.OnChanged(function()
		if TyGearGetStatWeightSystem() ~= TyGearStatWeightSystemForeverLevelingBIS then
			return
		end
		TyGearWeightingCacheKey = nil
		if TyGearSetStatWeights then TyGearSetStatWeights() end
		if TyGearUpdateBestItems then TyGearUpdateBestItems() end
	end)
end

function TyGearPersonalStatFieldsForUI()
	local fields = {}
	for _, field in ipairs(TyGearPersonalStatFields) do
		if (not IS_WOW_FOREVER) or field.forever ~= false then
			table.insert(fields, field)
		end
	end
	return fields
end

function TyGearPersonalStatLabel(field)
	local named = L[field.label]
	if named ~= field.label then
		return named
	end
	if field.localeKey then
		local lower = L[field.localeKey]
		if lower ~= field.localeKey then
			local first = string.sub(lower, 1, 1)
			if string.byte(first) < 128 then
				return string.upper(first)..string.sub(lower, 2)
			end
			return lower
		end
	end
	return field.label
end

function TyGearFormatPersonalStatWeight(value)
	value = tonumber(value) or 0
	if math.abs(value) <= 0.0000005 then
		return "0"
	end
	local text = string.format("%.4f", value)
	text = string.gsub(text, "(%..-)0+$", "%1")
	text = string.gsub(text, "%.$", "")
	return text
end

-- Edit boxes created while the tab is hidden keep a bad scroll offset and look empty until clicked.
function TyGearSetPersonalWeightEditText(edit, value)
	if not edit or (edit.HasFocus and edit:HasFocus()) then return end
	edit:SetText(TyGearFormatPersonalStatWeight(value))
	if edit.SetCursorPosition then
		edit:SetCursorPosition(0)
	end
end

function TyGearNormalizePersonalStatWeight(value)
	value = tonumber(value)
	if not value or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	-- MythicSim stores unused stats as a tiny epsilon. Treat that as zero in the editor.
	if math.abs(value) <= 0.000001 then
		return 0
	end
	return value
end

function TyGearPersonalWeightsRoot()
	if not TyGearDB then TyGearDB = {} end
	if type(TyGearDB.PersonalStatWeights) ~= "table" then
		TyGearDB.PersonalStatWeights = {}
	end
	return TyGearDB.PersonalStatWeights
end

function TyGearGetPersonalSpecNames(className)
	local names = {}
	if not className then return names end
	local hidden = IS_WOW_FOREVER and TyGearSpecsHiddenOnForever[className]
	for specName in pairs(TyGearGetWeightSpecNames(className)) do
		if not (hidden and hidden[specName]) then
			table.insert(names, specName)
		end
	end
	table.sort(names, function(a, b)
		if a == "None" then
			return true
		elseif b == "None" then
			return false
		end
		return a < b
	end)
	return names
end

function TyGearFindPersonalSpecName(className, text)
	if not className or type(text) ~= "string" then return nil end
	text = string.gsub(text, "^%s+", "")
	text = string.gsub(text, "%s+$", "")
	if text == "" then return nil end
	local wanted = string.lower(text)
	for _, specName in ipairs(TyGearGetPersonalSpecNames(className)) do
		if string.lower(specName) == wanted then
			return specName
		end
	end
	return nil
end

function TyGearFindPersonalStatKey(name)
	if type(name) ~= "string" then return nil end
	local wanted = string.lower(name)
	if wanted == "weapons" or wanted == "w" then
		return "weapons"
	end
	for _, field in ipairs(TyGearPersonalStatFields) do
		if string.lower(field.key) == wanted or (field.code and string.lower(field.code) == wanted) then
			return field.key
		end
	end
	return nil
end

function TyGearNormalizePersonalClassToken(text)
	if type(text) ~= "string" then return nil end
	text = string.gsub(text, "^%s+", "")
	text = string.gsub(text, "%s+$", "")
	text = string.gsub(text, "^\"", "")
	text = string.gsub(text, "\"$", "")
	if text == "" then return nil end
	local upper = string.upper(text)
	if TyGearClassList and TyGearClassList[upper] then
		return upper
	end
	if TyGearReverseClassList then
		if TyGearReverseClassList[text] then
			return TyGearReverseClassList[text]
		end
		for localized, token in pairs(TyGearReverseClassList) do
			if string.lower(localized) == string.lower(text) then
				return token
			end
		end
	end
	return nil
end

-- School keys scored by Personal weights. A school weight of 0 ignores that school;
-- it does not fall back to the Spell Power weight.
TyGearPersonalSchoolStatKeys = {
	"ArcaneDamage", "FireDamage", "FrostDamage", "HolyDamage", "NatureDamage", "ShadowDamage",
}

function TyGearPersonalRowFromWeighting(source)
	local row = {}
	for _, field in ipairs(TyGearPersonalStatFields) do
		local value = source and source[field.key]
		-- MythicSim and older rows have no school weights. Start each school at Spell Power
		-- so school damage still scores until the player sets that box.
		if value == nil and field.school then
			value = source and source.SpellPower
		end
		row[field.key] = TyGearNormalizePersonalStatWeight(value) or 0
	end
	if source and type(source.weapons) == "string" and source.weapons ~= "" then
		row.weapons = source.weapons
	end
	-- Forever Leveling BiS (and a Pawn scale with its own swing weights) scores weapons
	-- from this table. Copy it so a reset matches that source until the player edits stats.
	if source and type(source.weapon) == "table" then
		local weapon = {}
		for key, value in pairs(source.weapon) do
			weapon[key] = value
		end
		row.weapon = weapon
	end
	return row
end

-- MythicSim, or TyGear's built-in profile when MythicSim has no row for this spec.
-- Import and export always diff against this, so a shared string does not depend on
-- which starting source the other player picked.
function TyGearMythicSimPersonalSpecWeights(className, specName)
	local source = TyGearGetMythicSimWeighting(className, specName) or TyGearGetBuiltInWeighting(className, specName)
	return TyGearPersonalRowFromWeighting(source)
end

function TyGearGetPersonalStatWeightBaseline()
	local baseline = TyGearDB and TyGearDB.PersonalStatWeightBaseline
	if baseline == TyGearStatWeightSystemPawn or baseline == TyGearStatWeightSystemForeverLevelingBIS then
		return baseline
	end
	return TyGearStatWeightSystemMythicSim
end

function TyGearPersonalBaselineIsReady(baseline)
	if baseline == TyGearStatWeightSystemPawn then
		return TyGearIsPawnReady()
	end
	if baseline == TyGearStatWeightSystemForeverLevelingBIS then
		return TyGearIsForeverLevelingBISReady()
	end
	return true
end

function TyGearPersonalBaselineLabel(baseline)
	baseline = baseline or TyGearGetPersonalStatWeightBaseline()
	if baseline == TyGearStatWeightSystemPawn then
		return L["Pawn"]
	end
	if baseline == TyGearStatWeightSystemForeverLevelingBIS then
		return L["Forever Leveling BiS"]
	end
	return L["MythicSim"]
end

function TyGearSetPersonalStatWeightBaseline(baseline)
	if not TyGearDB then return false end
	if baseline == TyGearStatWeightSystemPawn then
		if not TyGearIsPawnReady() then
			return false
		end
		TyGearDB.PersonalStatWeightBaseline = TyGearStatWeightSystemPawn
	elseif baseline == TyGearStatWeightSystemForeverLevelingBIS then
		if not TyGearIsForeverLevelingBISReady() then
			return false
		end
		TyGearDB.PersonalStatWeightBaseline = TyGearStatWeightSystemForeverLevelingBIS
	else
		TyGearDB.PersonalStatWeightBaseline = TyGearStatWeightSystemMythicSim
	end
	return true
end

function TyGearGetPersonalStatWeightBaselineOptions()
	local pawnReady = TyGearIsPawnReady()
	local pawnLabel = pawnReady and L["Pawn"] or TyGearFadeDisabledOptionLabel(L["Pawn (not loaded)"])
	local flbReady = TyGearIsForeverLevelingBISReady()
	local flbLabel = flbReady and L["Forever Leveling BiS"] or TyGearFadeDisabledOptionLabel(L["Forever Leveling BiS (not loaded)"])
	return {
		{ ["label"] = L["MythicSim"], ["value"] = TyGearStatWeightSystemMythicSim },
		{ ["label"] = pawnLabel, ["value"] = TyGearStatWeightSystemPawn, ["disabled"] = not pawnReady },
		{ ["label"] = flbLabel, ["value"] = TyGearStatWeightSystemForeverLevelingBIS, ["disabled"] = not flbReady },
	}
end

local function tyGearNormalizePawnScaleName(text)
	if type(text) ~= "string" then return "" end
	text = string.gsub(text, "^%s+", "")
	text = string.gsub(text, "%s+$", "")
	text = string.gsub(text, "^\"", "")
	text = string.gsub(text, "\"$", "")
	return string.lower(text)
end

-- Pawn scale values for this class and spec. Visible scales named "Class: Spec" win.
-- A shorter name wins when several scales only contain the spec (Feral before Feral (Bear)).
function TyGearPawnScaleValuesForSpec(className, specName)
	if not TyGearIsPawnReady() or not PawnCommon or type(PawnCommon.Scales) ~= "table" or not PawnIsScaleVisible then
		return nil
	end
	local classInfo = TyGearReverseClassIDList and TyGearReverseClassIDList[className]
	local classID = classInfo and classInfo.id
	local localizedClass = (TyGearClassList and TyGearClassList[className]) or className or ""
	local function usable(scale)
		return type(scale) == "table" and type(scale.Values) == "table" and next(scale.Values) ~= nil
	end
	local function namesMatch(scaleName, scale, wanted)
		if wanted == "" then return false end
		local scaleText = tyGearNormalizePawnScaleName(scaleName)
		local localized = tyGearNormalizePawnScaleName(scale.LocalizedName)
		return scaleText == wanted or localized == wanted
	end
	local function findBest(predicate, visibleOnly)
		local bestScale, bestLen
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if usable(scale) and (not visibleOnly or PawnIsScaleVisible(scaleName)) and predicate(scaleName, scale) then
				local label = scale.LocalizedName or scaleName
				local len = string.len(label)
				if not bestLen or len < bestLen then
					bestLen = len
					bestScale = scale
				end
			end
		end
		return bestScale and bestScale.Values or nil
	end
	local function find(predicate)
		return findBest(predicate, true) or findBest(predicate, false)
	end
	if specName and specName ~= "None" then
		local wanted = tyGearNormalizePawnScaleName(localizedClass..": "..specName)
		local values = find(function(scaleName, scale)
			return namesMatch(scaleName, scale, wanted)
		end)
		if values then return values end
		local specWanted = tyGearNormalizePawnScaleName(specName)
		values = find(function(scaleName, scale)
			if classID and scale.ClassID ~= classID then return false end
			local localized = tyGearNormalizePawnScaleName(scale.LocalizedName)
			local scaleText = tyGearNormalizePawnScaleName(scaleName)
			return (localized ~= "" and string.find(localized, specWanted, 1, true) ~= nil)
				or string.find(scaleText, specWanted, 1, true) ~= nil
		end)
		if values then return values end
		values = find(function(scaleName, scale)
			return namesMatch(scaleName, scale, specWanted)
		end)
		if values then return values end
	end
	local classWanted = tyGearNormalizePawnScaleName(localizedClass)
	return find(function(scaleName, scale)
		if namesMatch(scaleName, scale, classWanted) or namesMatch(scaleName, scale, tyGearNormalizePawnScaleName(className)) then
			return true
		end
		return classID and scale.ClassID == classID and namesMatch(scaleName, scale, classWanted)
	end)
end

-- Pawn scale Values use Pawn's stat names. Map the ones the personal editor can store.
function TyGearConvertPawnValuesToWeighting(values)
	if type(values) ~= "table" then return nil end
	local function num(key)
		return tonumber(values[key]) or 0
	end
	local function strongest(...)
		local best, bestAbs = 0, 0
		for index = 1, select("#", ...) do
			local value = num(select(index, ...))
			local magnitude = math.abs(value)
			if magnitude > bestAbs then
				best = value
				bestAbs = magnitude
			end
		end
		return best
	end
	local out = {}
	for _, field in ipairs(TyGearPersonalStatFields) do
		out[field.key] = 0
	end
	out.Strength = num("Strength")
	out.Agility = num("Agility")
	out.Stamina = num("Stamina")
	out.Intellect = num("Intellect")
	out.Spirit = num("Spirit")
	out.Armor = num("Armor")
	out.Dodge = num("DodgeRating")
	out.Parry = num("ParryRating")
	out.Block = strongest("BlockRating", "BlockValue")
	out.Defense = num("DefenseRating")
	out.AttackPower = strongest("AttackPower", "RangedAttackPower", "FeralAttackPower")
	out.SpellPower = strongest("SpellPower", "SpellDamage", "Healing")
	-- Leave a school unset when the scale has no school stat, so the personal row
	-- can default that school to Spell Power. A present school weight, including 0, is kept.
	local pawnSchools = {
		ArcaneDamage = "ArcaneSpellDamage",
		FireDamage = "FireSpellDamage",
		FrostDamage = "FrostSpellDamage",
		HolyDamage = "HolySpellDamage",
		NatureDamage = "NatureSpellDamage",
		ShadowDamage = "ShadowSpellDamage",
	}
	for field, pawnKey in pairs(pawnSchools) do
		if values[pawnKey] ~= nil then
			out[field] = num(pawnKey)
		else
			out[field] = nil
		end
	end
	out.Crit = strongest("CritRating", "Crit")
	out.SpellCrit = num("SpellCritRating")
	out.Hit = strongest("HitRating", "Hit")
	out.SpellHit = num("SpellHitRating")
	out.Haste = strongest("HasteRating", "SpellHasteRating", "Haste")
	out.Expertise = num("ExpertiseRating")
	out.ArmorPenetration = num("ArmorPenetration")
	out.SpellPenetration = num("SpellPenetration")
	out.Mp5 = num("Mp5")
	out.Mastery = strongest("MasteryRating", "Mastery")
	out.Versatility = num("Versatility")
	out.Multistrike = num("Multistrike")
	out.RedSockets = num("RedSocket")
	out.YellowSockets = num("YellowSocket")
	out.BlueSockets = num("BlueSocket")
	out.MetaSockets = num("MetaSocket")
	local meleeDps = strongest("MeleeDps", "Dps")
	local rangedDps = num("RangedDps")
	out.DPS = meleeDps
	if meleeDps == 0 and rangedDps ~= 0 then
		out.DPS = rangedDps
	end
	local minDamage = num("MeleeMinDamage")
	local maxDamage = num("MeleeMaxDamage")
	if minDamage ~= 0 and maxDamage ~= 0 then
		out.Damage = (minDamage + maxDamage) / 2
	elseif minDamage ~= 0 then
		out.Damage = minDamage
	else
		out.Damage = maxDamage
	end
	if meleeDps ~= 0 or rangedDps ~= 0 then
		out.weapon = {
			mh_dps = (meleeDps ~= 0) and meleeDps or rangedDps,
			oh_dps = (meleeDps ~= 0) and (meleeDps * 0.5) or 0,
			norm_speed = 2.4,
			speed_bonus = 0,
		}
		if rangedDps ~= 0 and meleeDps == 0 then
			out.weapons = "ranged"
			out.weapon.ranged = true
			out.weapon.ranged_dps = rangedDps
		elseif rangedDps ~= 0 then
			out.weapon.ranged_dps = rangedDps
		end
	end
	for _, field in ipairs(TyGearPersonalStatFields) do
		if out[field.key] ~= 0 then
			return out
		end
	end
	if out.weapon then
		return out
	end
	return nil
end

function TyGearPawnPersonalSpecWeights(className, specName)
	local values = TyGearPawnScaleValuesForSpec(className, specName)
	local source = TyGearConvertPawnValuesToWeighting(values)
	if not source then return nil end
	-- Pawn does not say 2H vs dual wield. Keep MythicSim's weapon preference unless this scale is ranged-only.
	if source.weapons ~= "ranged" then
		local mythic = TyGearMythicSimPersonalSpecWeights(className, specName)
		if mythic and type(mythic.weapons) == "string" and mythic.weapons ~= "" then
			source.weapons = mythic.weapons
		end
	end
	local pref = source.weapons
	local offHand = pref == "dual wield" or pref == "dagger" or pref == "dagger and any" or pref == "2hDW" or pref == "any"
	if source.weapon and not offHand then
		source.weapon.oh_dps = 0
	end
	return TyGearPersonalRowFromWeighting(source)
end

-- Weights a new spec starts from, and the weights Reset writes back.
-- Pawn or Forever Leveling BiS falls back to MythicSim for a spec that source does not cover.
function TyGearNewPersonalSpecWeights(className, specName)
	local baseline = TyGearGetPersonalStatWeightBaseline()
	if baseline == TyGearStatWeightSystemPawn and TyGearIsPawnReady() then
		local pawn = TyGearPawnPersonalSpecWeights(className, specName)
		if pawn then return pawn end
	elseif baseline == TyGearStatWeightSystemForeverLevelingBIS and TyGearIsForeverLevelingBISReady() then
		local forever = TyGearGetForeverLevelingBISWeighting(className, specName)
		if forever then
			return TyGearPersonalRowFromWeighting(forever)
		end
	end
	return TyGearMythicSimPersonalSpecWeights(className, specName)
end

-- True when this saved spec has no real weight yet (missing, or every stat still 0 with no weapon preference).
function TyGearPersonalSpecRowIsBlank(row)
	if type(row) ~= "table" then return true end
	for _, field in ipairs(TyGearPersonalStatFields) do
		local value = tonumber(row[field.key])
		if value and math.abs(value) > 0.000001 then
			return false
		end
	end
	return not (type(row.weapons) == "string" and row.weapons ~= "")
end

function TyGearCopyMissingPersonalStatWeights(row, defaults)
	if type(row) ~= "table" or type(defaults) ~= "table" then return end
	for _, field in ipairs(TyGearPersonalStatFields) do
		if row[field.key] == nil then
			if field.school and row.SpellPower ~= nil then
				row[field.key] = row.SpellPower
			else
				row[field.key] = defaults[field.key]
			end
		end
	end
	if row.weapons == nil and type(defaults.weapons) == "string" and defaults.weapons ~= "" then
		row.weapons = defaults.weapons
	end
end

-- Saved rows from the first version could be empty. Fill those once from the starting weights.
-- A spec the player later sets entirely to 0 stays 0, because this does not run again.
function TyGearMigrateBlankPersonalWeights()
	if not TyGearDB or TyGearDB.PersonalStatWeightsBlankMigrated then return end
	local root = TyGearDB.PersonalStatWeights
	if type(root) == "table" then
		for className, classWeights in pairs(root) do
			if type(classWeights) == "table" and type(className) == "string" then
				for specName, row in pairs(classWeights) do
					if type(specName) == "string" and TyGearPersonalSpecRowIsBlank(row) then
						classWeights[specName] = TyGearNewPersonalSpecWeights(className, specName)
					elseif type(row) == "table" then
						TyGearCopyMissingPersonalStatWeights(row, TyGearNewPersonalSpecWeights(className, specName))
					end
				end
			end
		end
	end
	TyGearDB.PersonalStatWeightsBlankMigrated = true
end

-- Fill any missing spec for this class from the chosen starting weights.
-- Existing edits are left alone. Missing stats inside an edited spec are filled from that same default.
function TyGearEnsurePersonalClassWeights(className)
	if not className or className == "" then return nil end
	TyGearMigrateBlankPersonalWeights()
	local root = TyGearPersonalWeightsRoot()
	local classWeights = root[className]
	if type(classWeights) ~= "table" then
		classWeights = {}
		root[className] = classWeights
	end
	for _, specName in ipairs(TyGearGetPersonalSpecNames(className)) do
		local defaults = TyGearNewPersonalSpecWeights(className, specName)
		local row = classWeights[specName]
		if type(row) ~= "table" then
			classWeights[specName] = defaults
		else
			TyGearCopyMissingPersonalStatWeights(row, defaults)
		end
	end
	return classWeights
end

function TyGearResetPersonalClassWeights(className)
	if not className or className == "" then return nil end
	local root = TyGearPersonalWeightsRoot()
	root[className] = nil
	local classWeights = TyGearEnsurePersonalClassWeights(className)
	TyGearWeightingCacheKey = nil
	if TyGearSetStatWeights then TyGearSetStatWeights() end
	if TyGearUpdateBestItems then TyGearUpdateBestItems() end
	if TyGearRefreshPersonalStatWeightEditors then TyGearRefreshPersonalStatWeightEditors() end
	return classWeights
end

function TyGearGetPersonalWeighting(className, specName)
	if not className or not specName or className == "" or specName == "" then
		return nil
	end
	local classWeights = TyGearEnsurePersonalClassWeights(className)
	return classWeights and classWeights[specName] or nil
end

-- Saved weights for this spec, or the chosen starting weights when nothing is saved yet.
-- Reading does not write saved variables. Opening the tab stores any spec that is still missing.
function TyGearPeekPersonalSpecWeights(className, specName)
	local saved = TyGearDB and TyGearDB.PersonalStatWeights
		and TyGearDB.PersonalStatWeights[className]
		and TyGearDB.PersonalStatWeights[className][specName]
	if type(saved) == "table" then
		return saved
	end
	return TyGearNewPersonalSpecWeights(className, specName)
end

function TyGearSetPersonalStatWeight(className, specName, statKey, value)
	local row = TyGearGetPersonalWeighting(className, specName)
	if not row or not statKey then return end
	if statKey == "weapons" then
		if type(value) ~= "string" or value == "" or row.weapons == value then return end
		row.weapons = value
	else
		value = TyGearNormalizePersonalStatWeight(value)
		if value == nil or row[statKey] == value then return end
		row[statKey] = value
		-- Weapon DPS and Weapon Damage live in the boxes. Drop a copied swing table so those edits score.
		if statKey == "DPS" or statKey == "Damage" then
			row.weapon = nil
		end
	end
	TyGearWeightingCacheKey = nil
	if TyGearSetStatWeights then TyGearSetStatWeights() end
	if TyGearUpdateBestItems then TyGearUpdateBestItems() end
end

-- TG2 is one line: the class, then only the stats that differ from that spec's MythicSim (or built-in) start.
-- TG2:MAGE@engine|Frost:Int=2,Has=-0.04|Fire:W=any
function TyGearPersonalStatWeightsDiffer(current, starting)
	return TyGearFormatPersonalStatWeight(current) ~= TyGearFormatPersonalStatWeight(starting)
end

function TyGearExportPersonalStatWeights(className)
	local classWeights = TyGearEnsurePersonalClassWeights(className)
	local header = "TG2:"..tostring(className)
	local engine = TyGearMythicSimMeta and TyGearMythicSimMeta.engine
	if type(engine) == "string" and engine ~= "" then
		header = header.."@"..engine
	end
	local parts = { header }
	for _, specName in ipairs(TyGearGetPersonalSpecNames(className)) do
		local row = classWeights and classWeights[specName]
		local base = TyGearMythicSimPersonalSpecWeights(className, specName)
		local bits = {}
		for _, field in ipairs(TyGearPersonalStatFields) do
			local current = row and row[field.key] or 0
			local starting = base and base[field.key] or 0
			if TyGearPersonalStatWeightsDiffer(current, starting) then
				table.insert(bits, field.code.."="..TyGearFormatPersonalStatWeight(current))
			end
		end
		local currentWeapons = (row and row.weapons) or ""
		local baseWeapons = (base and base.weapons) or ""
		if currentWeapons ~= baseWeapons then
			table.insert(bits, "W="..currentWeapons)
		end
		if #bits > 0 then
			table.insert(parts, specName..":"..table.concat(bits, ","))
		end
	end
	return table.concat(parts, "|")
end

function TyGearImportPersonalStatWeightsV2(text, currentClass)
	local body = string.match(text, "^TG2:(.*)$")
	if not body or body == "" then
		return false, L["Could not find any specs in that text."]
	end
	local segments = {}
	for segment in string.gmatch(body, "[^|]+") do
		segment = string.gsub(segment, "^%s+", "")
		segment = string.gsub(segment, "%s+$", "")
		if segment ~= "" then
			table.insert(segments, segment)
		end
	end
	if #segments == 0 then
		return false, L["Could not find any specs in that text."]
	end
	local classText, engine = string.match(segments[1], "^([^@]+)@(.+)$")
	if not classText then
		classText = segments[1]
	end
	local parsedClass = TyGearNormalizePersonalClassToken(classText)
	if not parsedClass then
		return false, string.format(L["Unrecognized class in that export: %s"], classText)
	end
	if currentClass and parsedClass ~= currentClass then
		local parsedName = (TyGearClassList and TyGearClassList[parsedClass]) or parsedClass
		local currentName = (TyGearClassList and TyGearClassList[currentClass]) or currentClass
		return false, string.format(L["That export is for %s. This tab edits %s."], parsedName, currentName)
	end
	local parsed = {}
	local unknownSpecs = {}
	local badPairs = 0
	for index = 2, #segments do
		local specText, pairsText = string.match(segments[index], "^(.-):(.+)$")
		if not specText or specText == "" or not pairsText then
			badPairs = badPairs + 1
		else
			local specName = TyGearFindPersonalSpecName(parsedClass, specText)
			if not specName then
				table.insert(unknownSpecs, specText)
			else
				parsed[specName] = parsed[specName] or {}
				for pair in string.gmatch(pairsText, "[^,]+") do
					local code, valueText = string.match(pair, "^%s*([^=]+)%s*=%s*(.*)$")
					if not code then
						badPairs = badPairs + 1
					else
						local statKey = TyGearFindPersonalStatKey(code)
						if statKey == "weapons" then
							valueText = string.gsub(valueText or "", "^%s+", "")
							valueText = string.gsub(valueText, "%s+$", "")
							parsed[specName].weapons = valueText
						elseif statKey then
							local value = TyGearNormalizePersonalStatWeight(valueText)
							if value == nil then
								badPairs = badPairs + 1
							else
								parsed[specName][statKey] = value
							end
						else
							badPairs = badPairs + 1
						end
					end
				end
			end
		end
	end
	-- The string lists only changes, so start from MythicSim and then apply those changes.
	local root = TyGearPersonalWeightsRoot()
	local classWeights = {}
	root[parsedClass] = classWeights
	for _, specName in ipairs(TyGearGetPersonalSpecNames(parsedClass)) do
		local row = TyGearMythicSimPersonalSpecWeights(parsedClass, specName)
		classWeights[specName] = row
		local incoming = parsed[specName]
		if incoming then
			for statKey, value in pairs(incoming) do
				if statKey == "weapons" then
					if value ~= "" then
						row.weapons = value
					else
						row.weapons = nil
					end
				else
					row[statKey] = value
				end
			end
		end
	end
	TyGearWeightingCacheKey = nil
	if TyGearSetStatWeights then TyGearSetStatWeights() end
	if TyGearUpdateBestItems then TyGearUpdateBestItems() end
	local message = L["Imported personal stat weights."]
	if type(engine) == "string" and engine ~= "" and TyGearMythicSimMeta and TyGearMythicSimMeta.engine and engine ~= TyGearMythicSimMeta.engine then
		message = message.." "..L["Those changes were applied on top of the current MythicSim weights. The MythicSim baseline in that string is older."]
	end
	if #unknownSpecs > 0 then
		message = message.." "..string.format(L["Skipped unknown spec: %s."], table.concat(unknownSpecs, ", "))
	end
	if badPairs > 0 then
		message = message.." "..string.format(L["Skipped %d unreadable lines."], badPairs)
	end
	return true, message
end

function TyGearImportPersonalStatWeights(text, currentClass)
	if type(text) == "string" then
		local trimmed = string.gsub(text, "^%s+", "")
		trimmed = string.gsub(trimmed, "%s+$", "")
		if string.sub(trimmed, 1, 4) == "TG2:" then
			return TyGearImportPersonalStatWeightsV2(trimmed, currentClass)
		end
	end
	return TyGearImportPersonalStatWeightsV1(text, currentClass)
end

function TyGearImportPersonalStatWeightsV1(text, currentClass)
	if type(text) ~= "string" then
		return false, L["Paste exported weights into the box, then click Import."]
	end
	text = string.gsub(text, "\r\n", "\n")
	text = string.gsub(text, "\r", "\n")
	if string.gsub(text, "%s", "") == "" then
		return false, L["Paste exported weights into the box, then click Import."]
	end
	local parsedClass
	local specs = {}
	local order = {}
	local currentSpec
	local unknownSpecs = {}
	local badLines = 0
	for line in string.gmatch(text, "[^\n]+") do
		line = string.gsub(line, "^%s+", "")
		line = string.gsub(line, "%s+$", "")
		if line ~= "" and line ~= TyGearPersonalStatWeightsExportHeader and not string.find(line, "^TyGear Personal Stat Weights") then
			local classText = string.match(line, "^[Cc]lass:%s*(.+)$")
			local specText = string.match(line, "^[Ss]pec:%s*(.+)$")
			local keyText, valueText = string.match(line, "^([^:]+):%s*(.+)$")
			if classText and not specText then
				parsedClass = TyGearNormalizePersonalClassToken(classText)
				if not parsedClass then
					return false, string.format(L["Unrecognized class in that export: %s"], classText)
				end
			elseif specText then
				local specName = TyGearFindPersonalSpecName(parsedClass or currentClass, specText)
				if not specName then
					currentSpec = nil
					table.insert(unknownSpecs, specText)
				else
					currentSpec = specName
					if not specs[specName] then
						specs[specName] = {}
						table.insert(order, specName)
					end
				end
			elseif keyText and valueText and currentSpec then
				local statKey = TyGearFindPersonalStatKey(keyText)
				if statKey == "weapons" then
					valueText = string.gsub(valueText, "^%s+", "")
					valueText = string.gsub(valueText, "%s+$", "")
					if valueText ~= "" then
						specs[currentSpec].weapons = valueText
					else
						badLines = badLines + 1
					end
				elseif statKey then
					local value = TyGearNormalizePersonalStatWeight(valueText)
					if value == nil then
						badLines = badLines + 1
					else
						specs[currentSpec][statKey] = value
					end
				else
					badLines = badLines + 1
				end
			elseif not classText then
				badLines = badLines + 1
			end
		end
	end
	if parsedClass and currentClass and parsedClass ~= currentClass then
		local parsedName = (TyGearClassList and TyGearClassList[parsedClass]) or parsedClass
		local currentName = (TyGearClassList and TyGearClassList[currentClass]) or currentClass
		return false, string.format(L["That export is for %s. This tab edits %s."], parsedName, currentName)
	end
	local className = parsedClass or currentClass
	if not className or #order == 0 then
		return false, L["Could not find any specs in that text."]
	end
	for _, specName in ipairs(order) do
		local row = TyGearGetPersonalWeighting(className, specName)
		local incoming = specs[specName]
		for statKey, value in pairs(incoming) do
			row[statKey] = value
		end
	end
	TyGearWeightingCacheKey = nil
	if TyGearSetStatWeights then TyGearSetStatWeights() end
	if TyGearUpdateBestItems then TyGearUpdateBestItems() end
	local message = L["Imported personal stat weights."]
	if #unknownSpecs > 0 then
		message = message.." "..string.format(L["Skipped unknown spec: %s."], table.concat(unknownSpecs, ", "))
	end
	if badLines > 0 then
		message = message.." "..string.format(L["Skipped %d unreadable lines."], badLines)
	end
	return true, message
end

function TyGearGetMythicSimWeighting(class, spec)
	return TyGearMythicSimWeights and TyGearMythicSimWeights[class] and TyGearMythicSimWeights[class][spec] or nil
end

function TyGearGetBuiltInWeighting(class, spec)
	return TyGearDefaultWeights[class] and TyGearDefaultWeights[class][spec] or nil
end

-- Prefer MythicSim EP weights; fall back to built-in healer/legacy profiles when MythicSim has no row.
function TyGearGetInternalWeighting(class, spec)
	local mythic = TyGearGetMythicSimWeighting(class, spec)
	if mythic then
		return mythic, TyGearStatWeightSystemMythicSim
	end
	local builtIn = TyGearGetBuiltInWeighting(class, spec)
	if builtIn then
		return builtIn, "BuiltIn"
	end
	return nil, nil
end

-- True when item scores should come from Pawn instead of internal weights.
function TyGearUsingPawn()
	if TyGearGetStatWeightSystem() == TyGearStatWeightSystemPersonal then
		return false
	end
	if TyGearGetStatWeightSystem() == TyGearStatWeightSystemForeverLevelingBIS then
		return false
	end
	if not TyGearIsPawnReady() then
		return false
	end
	if TyGearGetStatWeightSystem() == TyGearStatWeightSystemPawn then
		return true
	end
	-- MythicSim is selected: fall back to Pawn only when this class/spec has no internal weights.
	local _, class, spec = TyGearGetClassAndSpec()
	local weighting = TyGearGetInternalWeighting(class, spec)
	return weighting == nil
end

function TyGearGetWeightSourceLabel()
	if TyGearUsingPawn() then
		local pawnScaleName, pawnScaleLocalizedName = TyGearGetPawnScaleName()
		local pawnScaleColor = PawnGetScaleColor and PawnGetScaleColor(pawnScaleName)
		if (pawnScaleLocalizedName or pawnScaleName) and pawnScaleColor then
			return "Pawn \""..pawnScaleColor..(pawnScaleLocalizedName or pawnScaleName)..FONT_COLOR_CODE_CLOSE.."\""
		end
		return "Pawn"
	end
	if TyGearGetStatWeightSystem() == TyGearStatWeightSystemPersonal
	or TyGearCurrentWeightSource == TyGearStatWeightSystemPersonal then
		return "Personal"
	end
	if TyGearCurrentWeightSource == TyGearStatWeightSystemForeverLevelingBIS
	or (TyGearGetStatWeightSystem() == TyGearStatWeightSystemForeverLevelingBIS and not TyGearCurrentWeightSource) then
		return "Forever Leveling BiS"
	end
	if TyGearCurrentWeightSource == TyGearStatWeightSystemMythicSim then
		return "MythicSim"
	end
	return "TyGear"
end

-- Item tooltips. Personal weights use "TyGear: Personal score:" rather than the system name.
function TyGearGetTooltipScorePrefix()
	if TyGearGetStatWeightSystem() == TyGearStatWeightSystemPersonal and not TyGearUsingPawn() then
		return "TyGear: Personal"
	end
	return "TyGear: "..TyGearGetWeightSourceLabel()
end

-- Resolve the weapons preference used for slot validity. Dual-wield profiles must not
-- leave the off-hand empty before Dual Wield is learned (shields stay valid via "any").
function TyGearApplyWeaponsPreference()
	local pref = TyGearCurrentWeighting and (TyGearCurrentWeighting.weapons or "any") or "any"
	if (pref == "dual wield" or pref == "2hDW") and not (CanDualWield and CanDualWield()) then
		pref = "any"
	end
	if weapons ~= pref then
		TyGearWipeTable(TyGearValidGearSlotsCache)
		TyGearWipeTable(TyGearSetSlotsCache)
		-- Item info embeds weapons-dependent usable/unusable and validGearSlots.
		TyGearWipeTable(TyGearItemInfoByLink)
		TyGearWipeTable(TyGearEquippedParsedBySlot)
		TyGearMarkBestItemsDirty()
	end
	weapons = pref
end

-- Offline weapon swing EP (GetItemStats omits base damage/speed). 1 AP ≈ 1 EP baseline;
-- Classic: 14 AP ≈ 1 Weapon DPS. Spec multipliers discount yellow-hit share and OH penalty.
-- Profiles may set weighting.weapon explicitly; otherwise defaults come from weapons preference.
function TyGearEnsureWeaponWeights()
	local w = TyGearCurrentWeighting
	if not w or w.weapon then return end
	local _, class, spec = TyGearGetClassAndSpec()
	local pref = w.weapons or "any"
	local ap = w.AttackPower or 0
	local publishedDps = w.DPS or 0

	-- Casters/healers: tooltip green stats only; ignore swing DPS/speed.
	if ap <= E then
		w.weapon = { mh_dps = 0, oh_dps = 0 }
		return
	end

	-- Feral: only Weapon DPS matters (form swing timer); keep MythicSim DPS EP if present.
	if class == "DRUID" and spec and (string.find(spec, "Feral") or spec == "Guardian") then
		w.weapon = {
			feral = true,
			mh_dps = (publishedDps > E) and publishedDps or 3.31,
			oh_dps = 0,
		}
		w.DPS = E
		w.Damage = E
		return
	end

	-- Already-calibrated EP-per-DPS from MythicSim (Rogue ~7+, etc.): promote as-is.
	if publishedDps >= 3 then
		w.weapon = {
			mh_dps = publishedDps,
			oh_dps = publishedDps * 0.5,
			norm_speed = (pref == "dagger" or pref == "dagger and any") and 1.7
				or ((pref == "2h" or pref == "2hDW") and 3.3 or 2.4),
			speed_bonus = 0,
		}
		w.DPS = E
		w.Damage = E
		return
	end

	-- Hunter ranged: published DPS is already EP per weapon DPS.
	if pref == "ranged" then
		w.weapon = {
			ranged = true,
			mh_dps = (publishedDps > E) and publishedDps or 1.2,
			oh_dps = 0,
		}
		w.DPS = E
		w.Damage = E
		return
	end

	-- Physical swingers: EP per DPS ≈ (11–13.5) * AttackPowerWeight when AP=1 → 12.5 EP/DPS.
	-- speed is extra EP per second slower than the normalized swing, before AttackPower scaling.
	-- Shield specs leave it at 0. Specials use the normalized 2.4s 1H speed, and white-hit
	-- threat per second is weapon DPS, so a slow low-DPS axe must not beat a faster hammer.
	-- 2h speed stays modest so a higher-DPS 1H (e.g. Defender Axe) can still beat a junk
	-- slow 2H (e.g. Driftwood Branch); equal-DPS 2H still win via the remaining speed bump.
	local scale = ap
	local defaults = {
		["2h"] = { mh = 12.5, oh = 0, norm = 3.3, speed = 100 },
		["2hDW"] = { mh = 12.0, oh = 6.0, norm = 3.3, speed = 150 },
		["weapon and shield"] = { mh = 11.0, oh = 0, norm = 2.4, speed = 0 },
		["dual wield"] = { mh = 11.0, oh = 6.0, norm = 2.4, speed = 50 },
		["dagger"] = { mh = 11.0, oh = 6.0, norm = 1.7, speed = 0 },
		["dagger and any"] = { mh = 11.0, oh = 6.0, norm = 1.7, speed = 0 },
		["any"] = { mh = 12.0, oh = 6.0, norm = 2.4, speed = 100 },
	}
	local d = defaults[pref] or defaults["any"]
	w.weapon = {
		mh_dps = d.mh * scale,
		oh_dps = d.oh * scale,
		norm_speed = d.norm,
		speed_bonus = d.speed * scale,
	}
	w.DPS = E
	w.Damage = E
end

-- +X Weapon Damage adds X to each melee swing. That is X / speed DPS on those weapons.
-- The off-hand weight already includes the dual-wield penalty. Ranged shots are not included.
function TyGearMeleeWeaponDamageBonusEP(info, breakdown)
	local bonus = info and info.WeaponDamageBonus or 0
	if bonus <= 0 then return 0 end
	local weapon = TyGearCurrentWeighting and TyGearCurrentWeighting.weapon
	if not weapon then return 0 end
	local norm = weapon.norm_speed
	if not norm or norm <= 0 then
		norm = 2.4
	end
	local ep = 0
	if (weapon.mh_dps or 0) > E then
		ep = ep + (bonus / norm) * weapon.mh_dps
		if breakdown then TyGearAddScorePart(breakdown, "WeaponDamageBonus", bonus / norm, weapon.mh_dps) end
	end
	if (weapon.oh_dps or 0) > E then
		ep = ep + (bonus / norm) * weapon.oh_dps
		if breakdown then TyGearAddScorePart(breakdown, "WeaponDamageBonusOffHand", bonus / norm, weapon.oh_dps) end
	end
	if ep < 0 then
		return 0
	end
	return ep
end

-- Weapon swing contribution for a candidate slot. OH uses oh_dps; MH/2H use mh_dps + speed.
-- Hunters score the ranged swing. Rogues and warriors do not: the listed bow or thrown damage is a pull.
-- Floor at 0 (FLB ScoreItem parity).
function TyGearGetWeaponSwingEP(info, gearSlot, breakdown)
	local weapon = TyGearCurrentWeighting and TyGearCurrentWeighting.weapon
	if not weapon or not info or info.classID ~= Enum.ItemClass.Weapon then return 0 end
	if Enum.ItemWeaponSubclass and info.subclassID == Enum.ItemWeaponSubclass.Wand then
		if breakdown and (info.DPS or 0) > 0 then TyGearAddScorePart(breakdown, "WandDPS", info.DPS, 0) end
		return 0
	end

	local isRangedItem = info.isRangedWeapon or TyGearIsInvTypeRanged(info.invType)
	local _, class = TyGearGetClassAndSpec()
	if isRangedItem and (class == "ROGUE" or class == "WARRIOR") then
		return TyGearMeleeWeaponDamageBonusEP(info, breakdown)
	end

	local dps = info.DPS or 0
	if dps <= 0 and info.Damage and info.WeaponSpeed and info.WeaponSpeed > 0 then
		dps = info.Damage / info.WeaponSpeed
	end
	if dps <= 0 then return 0 end

	if weapon.feral and not isRangedItem then
		local feralWeight = weapon.mh_dps or 0
		if feralWeight <= E then return 0 end
		if breakdown then TyGearAddScorePart(breakdown, "WeaponDPS", dps, feralWeight) end
		return dps * feralWeight
	end

	if isRangedItem then
		local dpsWeight = (weapon.ranged_dps and weapon.ranged_dps > E) and weapon.ranged_dps or (weapon.mh_dps or 0)
		if dpsWeight <= E then return 0 end
		local ep = dps * dpsWeight
		if breakdown then TyGearAddScorePart(breakdown, "RangedDPS", dps, dpsWeight) end
		-- Only hunters care about ranged weapon speed.
		if class == "HUNTER" then
			local speed = info.WeaponSpeed
			local norm = weapon.ranged_norm_speed or weapon.norm_speed
			local speedBonus = weapon.ranged_speed_bonus
			if speedBonus == nil then
				speedBonus = weapon.speed_bonus or 0
			end
			if speed and norm and speedBonus > E then
				ep = ep + (speed - norm) * speedBonus
				if breakdown then TyGearAddScorePart(breakdown, "WeaponSpeed", speed - norm, speedBonus) end
			end
		end
		if ep < 0 then
			if breakdown then TyGearAddScorePart(breakdown, "weaponFloor", nil, nil, -ep) end
			return 0
		end
		return ep
	end

	local forOffHand = gearSlot == INVSLOT_OFFHAND
	local dpsWeight = forOffHand and (weapon.oh_dps or 0) or (weapon.mh_dps or 0)
	if dpsWeight <= E then return 0 end
	local ep = dps * dpsWeight
	if breakdown then TyGearAddScorePart(breakdown, forOffHand and "OffHandDPS" or "WeaponDPS", dps, dpsWeight) end
	local speed = info.WeaponSpeed
	local norm = weapon.norm_speed
	local speedBonus = weapon.speed_bonus or 0
	-- Only true two-handers get Slam-style speed EP. A 1H scored under a 2h preference
	-- must not be crushed for being "too fast" vs the 3.3s 2H norm (Defender Axe vs Driftwood).
	-- Shield profiles leave speed_bonus at 0; normalized specials ignore speed.
	if (not forOffHand) and info.is2hWeapon and speed and norm and speedBonus > E then
		ep = ep + (speed - norm) * speedBonus
		if breakdown then TyGearAddScorePart(breakdown, "WeaponSpeed", speed - norm, speedBonus) end
	end
	if ep < 0 then
		if breakdown then TyGearAddScorePart(breakdown, "weaponFloor", nil, nil, -ep) end
		return 0
	end
	return ep
end

function TyGearSetStatWeights()
	local localizedClass, class, spec, classID = TyGearGetClassAndSpec()
	local weightingKey
	if TyGearTemporarySpecOverride then
		weightingKey = "temp|"..class.."|"..spec
	else
		weightingKey = ((TyGearCharDB and TyGearCharDB.Override and (TyGearCharDB.OverrideSpec or "")) or (class.."|"..spec))
	end
	weightingKey = weightingKey.."|"..tostring(TyGearGetStatWeightSystem()).."|"..tostring(TyGearDB and TyGearDB.OverridePawnScale and TyGearDB.PawnScale or "")
	if TyGearWeightingCacheKey == weightingKey then
		local flbBack = TyGearCurrentWeightSource ~= TyGearStatWeightSystemForeverLevelingBIS
			and TyGearGetStatWeightSystem() == TyGearStatWeightSystemForeverLevelingBIS
			and TyGearGetForeverLevelingBISWeighting(class, spec, true)
		if not flbBack then
			-- CanDualWield can change after learning the skill; refresh weapons even on a cache hit.
			TyGearApplyWeaponsPreference()
			return
		end
	end
	TyGearInvalidatePerformanceCaches()
	TyGearCachedClassLocalized, TyGearCachedClass, TyGearCachedSpec, TyGearCachedClassID = localizedClass, class, spec, classID
	if TyGearTemporarySpecOverride then
		TyGearClassSpecCacheKey = "temp|"..class.."|"..spec
	else
		TyGearClassSpecCacheKey = (TyGearCharDB and TyGearCharDB.Override and (TyGearCharDB.OverrideSpec or "")) or (class.."|"..spec)
	end
	local baseWeighting, weightSource
	if TyGearGetStatWeightSystem() == TyGearStatWeightSystemPersonal then
		baseWeighting = TyGearGetPersonalWeighting(class, spec)
		weightSource = baseWeighting and TyGearStatWeightSystemPersonal or nil
	elseif TyGearGetStatWeightSystem() == TyGearStatWeightSystemForeverLevelingBIS then
		baseWeighting, weightSource = TyGearGetForeverLevelingBISWeighting(class, spec, true)
		if not baseWeighting then
			-- Keep the saved choice and switch back once FLB's weights load.
			baseWeighting, weightSource = TyGearGetInternalWeighting(class, spec)
		end
	else
		baseWeighting, weightSource = TyGearGetInternalWeighting(class, spec)
	end
	TyGearCurrentWeightSource = weightSource
	if baseWeighting then
		-- shallow copy so Crit/Hit merges do not mutate the shared defaults table
		TyGearCurrentWeighting = {}
		for k, v in pairs(baseWeighting) do
			TyGearCurrentWeighting[k] = v
		end
	else
		TyGearCurrentWeighting = nil
	end
	TyGearWeightingCacheKey = weightingKey
	if (not TyGearCurrentWeighting) then
		TyGearApplyWeaponsPreference()
		if not TyGearUsingPawn() then
			TyGearPrint("TyGear: No weighting set for "..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass)..".", 0)
		end
		return
	end
	if (IS_WOW_FOREVER or TOC_VERSION_CURRENT >= TOC_VERSION_WOTLK) and (not TyGearUsingPawn()) then
		TyGearCurrentWeighting.Crit = math.max(TyGearCurrentWeighting.Crit or 0, TyGearCurrentWeighting.SpellCrit or 0)
		if IS_WOW_FOREVER then
			-- WoW Forever combines melee, ranged and spell hit on gear
			TyGearCurrentWeighting.Hit = math.max(TyGearCurrentWeighting.Hit or 0, TyGearCurrentWeighting.SpellHit or 0)
		end
	end
	-- Personal weights keep the numbers the player typed, including zero.
	-- MythicSim (and some built-ins) omit Armor. Keep a tiny floor so better armor
	-- still upgrades otherwise-equal low-level pieces without competing with real EPs.
	-- Forever Leveling BiS already publishes Armor when it matters; still floor unused primaries.
	if TyGearCurrentWeightSource ~= TyGearStatWeightSystemPersonal then
		if (TyGearCurrentWeighting.Armor or 0) <= E then
			TyGearCurrentWeighting.Armor = 0.001
		end
		-- MythicSim sets unused primaries to E (e.g. Warrior Spirit/Stamina). Rings, necks,
		-- and trinkets that only have those stats then score as 0 (Lookie's Spyglass = +1 Spirit).
		-- A small floor keeps jewelry comparable without competing with real EPs (Str/Agi/etc.).
		for _, stat in ipairs({ "Strength", "Agility", "Stamina", "Intellect", "Spirit" }) do
			if (TyGearCurrentWeighting[stat] or 0) <= E then
				TyGearCurrentWeighting[stat] = 0.01
			end
		end
	end
	TyGearEnsureWeaponWeights()
	TyGearApplyWeaponsPreference()
end

local function newCheckbox(dbname, label, description, onClick, optionsMenu)
	label = TyGearColorize(label)
	description = TyGearColorize(description)
	local check = CreateFrame("CheckButton", "TyGear"..dbname.."CheckButton", optionsMenu, "InterfaceOptionsCheckButtonTemplate")
	check:SetScript("OnClick", function(self)
		local tick = self:GetChecked()
		onClick(self, tick and true or false)
		if tick then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		else
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		end
	end)
	check.label = _G[check:GetName().."Text"]
	check.label:SetText(label)
	check.tooltipText = label
	check:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_NONE")
		GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
		GameTooltip:AddLine(label,NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b,true)
		GameTooltip:AddLine(description,HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,true)
		GameTooltip:Show()
	end)
	check:SetScript("OnLeave", function() GameTooltip:Hide() end)
	check.tooltipRequirement = description
	return check
end

--compact multi-column gear-slot checkbox grid (Ignore and Lock slots)
--plain=true skips the nested backdrop when the grid already sits inside a section block
local function createGearSlotCheckboxGrid(parent, frameName, checkNamePrefix, slotList, isChecked, setChecked, description, enableWheel, plain)
	local columns = 4
	local cellWidth = 118
	local cellHeight = 20
	local padX, padY = plain and 4 or 10, plain and 2 or 8
	local rows = math.max(math.ceil(#slotList / columns), 1)
	local slotGrid
	if plain then
		slotGrid = CreateFrame("Frame", frameName, parent)
	else
		slotGrid = CreateFrame("Frame", frameName, parent, "BackdropTemplate")
		slotGrid:SetBackdrop({
			bgFile = "Interface/ChatFrame/ChatFrameBackground",
			edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		slotGrid:SetBackdropColor(0.08, 0.08, 0.08, 0.45)
		slotGrid:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.9)
	end
	slotGrid:SetSize(padX * 2 + columns * cellWidth, padY * 2 + rows * cellHeight)
	for index, gearSlot in ipairs(slotList) do
		local column = (index - 1) % columns
		local rowIndex = math.floor((index - 1) / columns)
		local shortLabel = TyGearGetGearSlotShortLabel(gearSlot)
		local check = CreateFrame("CheckButton", checkNamePrefix..gearSlot.."CheckButton", slotGrid, "UICheckButtonTemplate")
		check:SetSize(20, 20)
		check:SetPoint("TOPLEFT", slotGrid, "TOPLEFT", padX + column * cellWidth, -(padY + rowIndex * cellHeight))
		local label = _G[check:GetName().."Text"]
		if label then
			label:SetFontObject(GameFontHighlightSmall)
			label:SetText(shortLabel)
			label:SetWordWrap(false)
			label:ClearAllPoints()
			label:SetPoint("LEFT", check, "RIGHT", 2, 0)
			label:SetWidth(cellWidth - 26)
			label:SetJustifyH("LEFT")
		end
		check:SetHitRectInsets(0, -(cellWidth - 24), 2, 2)
		check:SetChecked(isChecked(gearSlot) and true or false)
		check:SetScript("OnClick", function(self)
			local tick = self:GetChecked() and true or false
			setChecked(gearSlot, tick)
			if tick then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			else
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
			end
		end)
		check:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_NONE")
			GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
			GameTooltip:AddLine(shortLabel, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
			GameTooltip:AddLine(description, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
			GameTooltip:Show()
		end)
		check:SetScript("OnLeave", function() GameTooltip:Hide() end)
		if enableWheel then enableWheel(check) end
	end
	return slotGrid
end

--all modern clients have the modern menu system (Blizzard_Menu); older clients only have UIDropDownMenu, which taints the default UI in Classic without TaintLess
local useModernDropdowns = (MenuUtil ~= nil) and (WowStyle1DropdownMixin ~= nil)

local function setDropdownText(dropdown, text)
	text = TyGearColorize(TyGearColorizeSpecChoice(text))
	if useModernDropdowns then
		--OverrideText ignores nil, and it stops the menu from replacing the text with its own selection text
		dropdown:OverrideText(text or "")
	else
		UIDropDownMenu_SetText(dropdown, text)
	end
end

-- Class rows use the class color. Spec rows use a spec color where one is defined, otherwise the class color.
-- Flat player-spec rows (value = "Class: Spec") color the spec name in label.
-- Entries that are not a class or spec, such as Pawn scales, keep the general colorizer.
local function dropdownEntryText(entry, specName)
	if entry["class"] then
		if specName then
			return TyGearSpecColoredText(entry["class"], specName)
		end
		if entry["value"] then
			return TyGearSpecColoredText(entry["class"], entry["label"])
		end
		return TyGearClassColoredText(entry["class"], entry["label"])
	end
	return TyGearColorize(specName or entry["label"])
end

local function closeDropdownMenu(dropdown)
	if useModernDropdowns then
		dropdown:CloseMenu()
	else
		CloseDropDownMenus()
	end
end

local function setDropdownEnabled(dropdown, enabled)
	if not dropdown then return end
	if useModernDropdowns then
		if dropdown.SetEnabled then dropdown:SetEnabled(enabled and true or false) end
		return
	end
	if enabled and UIDropDownMenu_EnableDropDown then
		UIDropDownMenu_EnableDropDown(dropdown)
	elseif (not enabled) and UIDropDownMenu_DisableDropDown then
		UIDropDownMenu_DisableDropDown(dropdown)
	end
end

-- Options window layout in pixels. One table so these do not each burn a
-- main-chunk local (Lua 5.1 allows 200 active locals in the file's main chunk).
local OPTIONS = {
	CONTAINER_TOP = -46, -- below the TyGear title and the AutoGear credit line
	CONTAINER_LEFT_OFFSET = 8,
	-- Room for the scroll bar inside the Settings canvas (not on the gold window chrome).
	CONTAINER_RIGHT_MARGIN = 36,
	SCROLLBAR_WIDTH = 18,
	-- Distance from the scroll frame's right edge to the scrollbar's left edge.
	SCROLLBAR_INSET = 28,
	CONTAINER_BOTTOM_MARGIN = 16,
	PAGE_PADDING = 12,
	ROW_SPACING = 2,
	SECTION_SPACING = 12,
	SECTION_HEADER_HEIGHT = 20,
	BUTTON_SPACING = 10,
	BLOCK_PAD = 12,
	BLOCK_ROW_GAP = 6,
	BLOCK_WIDTH_INSET = 8,
	-- Waypoint-style section host for Forever list tabs (Ignored / Need / Personal).
	LIST_SECTION_GAP = 14,
	LIST_BLOCK_PAD = 12,
	LIST_BLOCK_INNER_GAP = 6,
}

---Keep UIPanelScrollFrameTemplate's bar in the content gutter, not on the outer Settings border.
local function tyGearAnchorOptionsScrollBar(scrollFrame)
	if not scrollFrame then return end
	local scrollBar = scrollFrame.ScrollBar or _G[scrollFrame:GetName().."ScrollBar"]
	if not scrollBar then return end
	local function apply()
		scrollBar:ClearAllPoints()
		scrollBar:SetWidth(OPTIONS.SCROLLBAR_WIDTH)
		scrollBar:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", -OPTIONS.SCROLLBAR_INSET, -18)
		scrollBar:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", -OPTIONS.SCROLLBAR_INSET, 18)
	end
	apply()
	if not scrollBar.tyGearAnchorHooked then
		scrollBar.tyGearAnchorHooked = true
		scrollFrame:HookScript("OnShow", apply)
		scrollFrame:HookScript("OnSizeChanged", apply)
	end
end

local function tyGearApplySectionBlockBackdrop(frame)
	frame:SetBackdrop({
		bgFile = "Interface/ChatFrame/ChatFrameBackground",
		edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	-- Waypoint-like dark charcoal panel
	frame:SetBackdropColor(0.11, 0.11, 0.12, 0.92)
	frame:SetBackdropBorderColor(0.48, 0.48, 0.48, 0.95)
end

---Light gray row highlight while the cursor is over the row or its controls.
local function tyGearHookBlockRowHoverChild(row, frame)
	local highlight = row and row.tyGearHoverHighlight
	if not highlight or not frame or not frame.HookScript then return end
	frame:HookScript("OnEnter", function()
		highlight:Show()
	end)
	frame:HookScript("OnLeave", function()
		if row:IsMouseOver() then return end
		highlight:Hide()
	end)
end

local function tyGearAttachBlockRowHover(row, ...)
	local highlight = row:CreateTexture(nil, "BACKGROUND")
	highlight:SetPoint("TOPLEFT", 1, -1)
	highlight:SetPoint("BOTTOMRIGHT", -1, 1)
	if highlight.SetColorTexture then
		highlight:SetColorTexture(1, 1, 1, 0.12)
	else
		highlight:SetTexture("Interface/Buttons/WHITE8X8")
		highlight:SetVertexColor(1, 1, 1, 0.12)
	end
	highlight:Hide()
	row.tyGearHoverHighlight = highlight

	local function showHover()
		highlight:Show()
	end
	local function hideHover()
		-- Moving onto a child control fires OnLeave on the row; keep the highlight
		-- while the cursor is still somewhere over this row.
		if row:IsMouseOver() then return end
		highlight:Hide()
	end

	row:EnableMouse(true)
	row:HookScript("OnEnter", showHover)
	row:HookScript("OnLeave", hideHover)
	for i = 1, select("#", ...) do
		tyGearHookBlockRowHoverChild(row, select(i, ...))
	end
	return highlight
end

---Compact "i" button; description lives in its tooltip so setting rows stay short.
local function tyGearCreateInfoButton(parent, title, description)
	local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
	btn:SetSize(18, 18)
	btn:EnableMouse(true)
	btn:SetBackdrop({
		bgFile = "Interface/ChatFrame/ChatFrameBackground",
		edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
		tile = true, tileSize = 8, edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	btn:SetBackdropColor(0.12, 0.12, 0.14, 0.95)
	btn:SetBackdropBorderColor(0.55, 0.55, 0.55, 0.95)

	local mark = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	mark:SetPoint("CENTER", 0, 0)
	mark:SetText("i")
	btn.mark = mark

	btn:SetScript("OnEnter", function(self)
		self:SetBackdropBorderColor(0.85, 0.75, 0.35, 1)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(title, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
		if description and description ~= "" then
			GameTooltip:AddLine(description, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
		end
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", function(self)
		self:SetBackdropBorderColor(0.55, 0.55, 0.55, 0.95)
		GameTooltip:Hide()
	end)
	return btn
end

---Waypoint-style setting row: compact title on the left, info + control on the right.
local function newBlockSettingRow(parent, dbname, label, description, onClick)
	label = TyGearColorize(label)
	description = TyGearColorize(description)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(500, 28)

	local check = CreateFrame("CheckButton", "TyGear"..dbname.."CheckButton", row, "InterfaceOptionsCheckButtonTemplate")
	check:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	local templateText = _G[check:GetName().."Text"]
	if templateText then
		templateText:SetText("")
		templateText:Hide()
	end
	check:SetHitRectInsets(0, 0, 0, 0)
	check:SetScript("OnClick", function(self)
		local tick = self:GetChecked()
		onClick(self, tick and true or false)
		if tick then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		else
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		end
	end)

	local info
	if description and description ~= "" then
		info = tyGearCreateInfoButton(row, label, description)
	end

	local title = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	title:SetPoint("LEFT", 4, 0)
	title:SetJustifyH("LEFT")
	title:SetWordWrap(false)
	title:SetText(label)

	-- Keep the title clear of whatever control sits farthest left (check, dropdown, play).
	local function setTextRightEdge(leftmostControl)
		if not leftmostControl then leftmostControl = check end
		if info then
			info:ClearAllPoints()
			info:SetPoint("RIGHT", leftmostControl, "LEFT", -6, 0)
			title:ClearAllPoints()
			title:SetPoint("LEFT", 4, 0)
			title:SetPoint("RIGHT", info, "LEFT", -8, 0)
		else
			title:ClearAllPoints()
			title:SetPoint("LEFT", 4, 0)
			title:SetPoint("RIGHT", leftmostControl, "LEFT", -14, 0)
		end
	end
	setTextRightEdge(check)

	local function measure()
		local titleH = title:GetStringHeight() or 14
		row:SetHeight(math.max(titleH + 10, 28))
		check:ClearAllPoints()
		check:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	end
	measure()
	row.tyGearMeasure = measure
	row.tyGearSetTextRightEdge = setTextRightEdge

	check.tooltipText = label
	check.tooltipRequirement = description
	check.label = title
	row.check = check
	row.title = title
	row.infoButton = info
	tyGearAttachBlockRowHover(row, check, info)
	-- Clicking the text toggles the checkbox, matching the dense Waypoint rows.
	row:SetScript("OnMouseUp", function(_, button)
		if button and button ~= "LeftButton" then return end
		if not check:IsEnabled() then return end
		if check.IsMouseOver and check:IsMouseOver() then return end
		if info and info.IsMouseOver and info:IsMouseOver() then return end
		check:Click()
	end)

	return row
end

-- Soul-binding matrix: rarity rows × BoP / BoE / Crafted columns, nested in the section block.
-- Each cell also gates automatic equipping for that rarity and bind type.
-- Already-soulbound untradeable rares and epics equip even when their cell is unchecked.
local function createSoulBindingCheckboxGrid(parent, rows, columnLabels, title, description, enableWheel)
	local labelWidth = 118
	local columnWidth = 128
	local rowHeight = 28
	local headerHeight = 28
	local titleHeight = 22
	local padX, padY = 6, 4
	local gridWidth = padX * 2 + labelWidth + (#columnLabels * columnWidth)
	local gridHeight = padY * 2 + titleHeight + headerHeight + (#rows * rowHeight)
	local grid = CreateFrame("Frame", "TyGearSoulBindingGrid", parent)
	grid:SetSize(gridWidth, gridHeight)

	local titleText = grid:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	titleText:SetPoint("TOPLEFT", padX, -padY)
	titleText:SetJustifyH("LEFT")
	titleText:SetWordWrap(false)
	titleText:SetText(TyGearColorize(title))

	local info
	if description and description ~= "" then
		info = tyGearCreateInfoButton(grid, TyGearColorize(title), TyGearColorize(description))
		info:SetPoint("LEFT", titleText, "RIGHT", 8, 0)
		if enableWheel then enableWheel(info) end
	end

	local headerY = -(padY + titleHeight)
	for columnIndex, columnLabel in ipairs(columnLabels) do
		local header = grid:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
		header:SetPoint("TOPLEFT", padX + labelWidth + (columnIndex - 1) * columnWidth, headerY)
		header:SetSize(columnWidth, headerHeight)
		header:SetJustifyH("CENTER")
		header:SetJustifyV("MIDDLE")
		header:SetWordWrap(true)
		header:SetText(TyGearColorize(columnLabel))
	end

	local headerRule = grid:CreateTexture(nil, "ARTWORK")
	headerRule:SetPoint("TOPLEFT", padX, headerY - headerHeight + 2)
	headerRule:SetPoint("TOPRIGHT", -padX, headerY - headerHeight + 2)
	headerRule:SetHeight(1)
	if headerRule.SetColorTexture then
		headerRule:SetColorTexture(1, 1, 1, 0.18)
	else
		headerRule:SetTexture("Interface/Buttons/WHITE8X8")
		headerRule:SetVertexColor(1, 1, 1, 0.18)
	end

	local checksByOption = {}
	for rowIndex, row in ipairs(rows) do
		local rowTop = padY + titleHeight + headerHeight + (rowIndex - 1) * rowHeight
		local rowFrame = CreateFrame("Frame", nil, grid)
		rowFrame:SetPoint("TOPLEFT", 0, -rowTop)
		rowFrame:SetSize(gridWidth, rowHeight)
		tyGearAttachBlockRowHover(rowFrame)

		if rowIndex > 1 then
			local divider = rowFrame:CreateTexture(nil, "ARTWORK")
			divider:SetPoint("TOPLEFT", padX, 0)
			divider:SetPoint("TOPRIGHT", -padX, 0)
			divider:SetHeight(1)
			if divider.SetColorTexture then
				divider:SetColorTexture(1, 1, 1, 0.12)
			else
				divider:SetTexture("Interface/Buttons/WHITE8X8")
				divider:SetVertexColor(1, 1, 1, 0.12)
			end
		end

		local rarityLabel = rowFrame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		rarityLabel:SetPoint("LEFT", padX, 0)
		rarityLabel:SetSize(labelWidth - 4, rowHeight)
		rarityLabel:SetJustifyH("LEFT")
		rarityLabel:SetJustifyV("MIDDLE")
		rarityLabel:SetWordWrap(false)
		rarityLabel:SetText(TyGearColorize(row.label))

		for columnIndex, cell in ipairs(row.cells) do
			local check = CreateFrame("CheckButton", "TyGear"..cell.option.."CheckButton", rowFrame, "UICheckButtonTemplate")
			check:SetSize(24, 24)
			local columnCenter = padX + labelWidth + (columnIndex - 0.5) * columnWidth
			check:SetPoint("CENTER", rowFrame, "TOPLEFT", columnCenter, -rowHeight / 2)
			local templateText = _G[check:GetName().."Text"]
			if templateText then
				templateText:SetText("")
				templateText:Hide()
			end
			check:SetHitRectInsets(-10, -10, -2, -2)
			check:SetChecked(TyGearSettingsTable(cell.option)[cell.option] and true or false)
			check:SetScript("OnClick", function(self)
				local tick = self:GetChecked() and true or false
				local toggle = _G["TyGearSimpleToggle"..cell.option]
				if toggle then
					toggle(self, tick)
				else
					TyGearSettingsTable(cell.option)[cell.option] = tick
				end
				if tick then
					PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				else
					PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
				end
			end)
			local cellLabel = TyGearColorize(row.label.." · "..columnLabels[columnIndex])
			local cellDescription = TyGearColorize(cell.description or description or "")
			check:SetScript("OnEnter", function(self)
				if rowFrame.tyGearHoverHighlight then rowFrame.tyGearHoverHighlight:Show() end
				GameTooltip:SetOwner(self, "ANCHOR_NONE")
				GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
				GameTooltip:AddLine(cellLabel, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
				if cellDescription ~= "" then
					GameTooltip:AddLine(cellDescription, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
				end
				GameTooltip:Show()
			end)
			check:SetScript("OnLeave", function()
				if rowFrame.tyGearHoverHighlight and not rowFrame:IsMouseOver() then
					rowFrame.tyGearHoverHighlight:Hide()
				end
				GameTooltip:Hide()
			end)
			tyGearHookBlockRowHoverChild(rowFrame, check)
			if enableWheel then enableWheel(check) end
			checksByOption[cell.option] = check
		end
	end

	grid.checksByOption = checksByOption
	if enableWheel then enableWheel(grid) end
	return grid
end

---One scrolling options page. The mouse wheel moves through every section
---because they are all on this page.
---@param optionsMenu table the scroll child of the options scroll frame
---@return table optionsPage with BeginOption, AddRow, AddScanButton and Finish
local function newOptionsPage(optionsMenu)
	local scrollFrame = optionsMenu:GetParent()
	local optionsPage = {}

	local container = CreateFrame("Frame", "TyGearOptionsContainer", optionsMenu, "BackdropTemplate")
	container:SetBackdrop({
		bgFile = "Interface/ChatFrame/ChatFrameBackground",
		edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 14,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	})
	container:SetBackdropColor(0.1, 0.1, 0.1, 0.3)
	container:SetBackdropBorderColor(0.5, 0.5, 0.5)
	container:SetPoint("TOPLEFT", optionsMenu, "TOPLEFT", OPTIONS.CONTAINER_LEFT_OFFSET, OPTIONS.CONTAINER_TOP)

	local page = CreateFrame("Frame", nil, container)
	page:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
	page:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, 0)
	page.height = OPTIONS.PAGE_PADDING
	optionsPage.page = page

	local function scrollRange()
		if scrollFrame.GetVerticalScrollRange then
			local range = scrollFrame:GetVerticalScrollRange()
			if range and range > 0 then return range end
		end
		return math.max(0, (optionsMenu:GetHeight() or 0) - (scrollFrame:GetHeight() or 0))
	end

	local function onWheel(_, delta)
		if ScrollFrameTemplate_OnMouseWheel then
			ScrollFrameTemplate_OnMouseWheel(scrollFrame, delta)
			return
		end
		local range = scrollRange()
		local nextScroll = (scrollFrame:GetVerticalScroll() or 0) - (delta * 60)
		if nextScroll < 0 then nextScroll = 0 end
		if nextScroll > range then nextScroll = range end
		scrollFrame:SetVerticalScroll(nextScroll)
	end

	-- Guard against DropdownButton's intrinsic OnMouseWheel_Intrinsic and its
	-- SetScript handler both firing for the same wheel tick (double scroll).
	local function pageWheel(self, delta)
		if self._tyGearWheelLock then return end
		self._tyGearWheelLock = true
		onWheel(self, delta)
		self._tyGearWheelLock = nil
	end

	local function enableWheel(frame)
		if not frame or not frame.EnableMouseWheel then return end
		if frame.EnableMouse and not frame:IsMouseEnabled() then
			frame:EnableMouse(true)
		end
		frame:EnableMouseWheel(true)
		-- WowStyle1DropdownTemplate / DropdownButton cycles radio selections from
		-- OnMouseWheel_Intrinsic -> Rotate (Override specialization, Override Pawn
		-- scale, etc.). Override the intrinsic method, the script, and
		-- Rotate/Increment/Decrement so the wheel only scrolls this options page
		-- when the cursor is over a dropdown.
		if frame.OnMouseWheel_Intrinsic then
			frame.OnMouseWheel_Intrinsic = pageWheel
		end
		if frame.Rotate then
			frame.Rotate = function() end
			frame.Increment = function() end
			frame.Decrement = function() end
		end
		frame.OnMouseWheel = pageWheel
		frame:SetScript("OnMouseWheel", pageWheel)
		frame.tyGearWheel = true
	end

	function optionsPage:EnableWheel(frame)
		enableWheel(frame)
	end
	enableWheel(optionsMenu)
	enableWheel(scrollFrame)
	enableWheel(container)
	enableWheel(page)

	page.rows = {}

	local function placeRow(row, spacing, offsetX, afterRow)
		row:SetParent(page)
		row:ClearAllPoints()
		local left = OPTIONS.PAGE_PADDING + offsetX
		if afterRow then
			row:SetPoint("TOP", afterRow, "BOTTOM", 0, -spacing)
			row:SetPoint("LEFT", page, "LEFT", left, 0)
		else
			row:SetPoint("TOPLEFT", page, "TOPLEFT", left, -OPTIONS.PAGE_PADDING)
		end
		-- Stretch section blocks so child rows can wrap against a real width during build.
		if row.tyGearBlock then
			row:SetPoint("RIGHT", page, "RIGHT", -left, 0)
		end
		enableWheel(row)
	end

	local function placeBlockRow(block, row, spacing, afterRow)
		row:SetParent(block)
		row:ClearAllPoints()
		local left = OPTIONS.BLOCK_PAD
		if afterRow then
			row:SetPoint("TOP", afterRow, "BOTTOM", 0, -spacing)
			row:SetPoint("LEFT", block, "LEFT", left, 0)
			row:SetPoint("RIGHT", block, "RIGHT", -OPTIONS.BLOCK_PAD, 0)
		else
			row:SetPoint("TOPLEFT", block, "TOPLEFT", left, -OPTIONS.BLOCK_PAD)
			row:SetPoint("TOPRIGHT", block, "TOPRIGHT", -OPTIONS.BLOCK_PAD, -OPTIONS.BLOCK_PAD)
		end
		enableWheel(row)
		if row.tyGearMeasure then row.tyGearMeasure() end
	end

	local function reflowBlock(block)
		if not block or not block.tyGearBlock then return 0 end
		block.lastRow = nil
		local height = OPTIONS.BLOCK_PAD
		for _, entry in ipairs(block.blockRows) do
			local row = entry.row
			if row:IsShown() then
				local gap = block.lastRow and entry.spacing or 0
				placeBlockRow(block, row, gap, block.lastRow)
				height = height + gap + (row:GetHeight() or 0)
				block.lastRow = row
			else
				row:ClearAllPoints()
			end
		end
		height = height + OPTIONS.BLOCK_PAD
		block:SetHeight(math.max(height, OPTIONS.BLOCK_PAD * 2))
		return block:GetHeight() or height
	end

	function optionsPage:AddRow(row, spacing, offsetX)
		-- When a section block is open, legacy callers (Ignore builders, notes, grids)
		-- should land inside it. The block frame itself still uses the page path below.
		if page.block and row ~= page.block and not row.tyGearBlock then
			self:AddBlockRow(row, spacing)
			return
		end
		--offsetX is always from the page's left padding, not relative to the previous row,
		--so a one-off indent (Scan Bags, slot grids) does not shove later rows sideways
		offsetX = offsetX or 0
		local storedSpacing = spacing or OPTIONS.ROW_SPACING
		local appliedSpacing = page.lastRow and storedSpacing or 0
		placeRow(row, appliedSpacing, offsetX, page.lastRow)
		page.height = page.height + appliedSpacing + (row:GetHeight() or 0)
		page.lastRow = row
		table.insert(page.rows, {
			row = row,
			spacing = storedSpacing,
			offsetX = offsetX,
		})
	end

	function optionsPage:CloseBlock()
		if not page.block then return end
		reflowBlock(page.block)
		page.block = nil
	end

	function optionsPage:OpenBlock()
		self:CloseBlock()
		local block = CreateFrame("Frame", nil, page, "BackdropTemplate")
		tyGearApplySectionBlockBackdrop(block)
		block.tyGearBlock = true
		block.blockRows = {}
		block.lastRow = nil
		block:SetHeight(OPTIONS.BLOCK_PAD * 2)
		-- Provisional width so description wrap/measure works before Finish layout.
		local provisional = math.max((scrollFrame:GetWidth() or 0) - OPTIONS.CONTAINER_RIGHT_MARGIN - OPTIONS.PAGE_PADDING * 2 - OPTIONS.BLOCK_WIDTH_INSET, 420)
		block:SetWidth(provisional)
		page.block = block
		self:AddRow(block, OPTIONS.SECTION_SPACING, OPTIONS.BLOCK_WIDTH_INSET)
		return block
	end

	---Add a row inside the active Waypoint-style section block (opens one if needed).
	function optionsPage:AddBlockRow(row, spacing)
		if not page.block then
			self:OpenBlock()
		end
		local block = page.block
		local storedSpacing = spacing or OPTIONS.BLOCK_ROW_GAP
		table.insert(block.blockRows, { row = row, spacing = storedSpacing })
		local oldHeight = block:GetHeight() or 0
		local newHeight = reflowBlock(block)
		page.height = page.height + (newHeight - oldHeight)
	end

	-- Re-chain visible rows after Show/Hide so hidden options leave no gap.
	function optionsPage:Relayout()
		page.lastRow = nil
		page.height = OPTIONS.PAGE_PADDING
		for _, entry in ipairs(page.rows) do
			local row = entry.row
			if row.tyGearBlock then
				reflowBlock(row)
				local anyVisible = false
				for _, blockEntry in ipairs(row.blockRows) do
					if blockEntry.row:IsShown() then
						anyVisible = true
						break
					end
				end
				row:SetShown(anyVisible)
			end
			if row:IsShown() then
				local appliedSpacing = page.lastRow and entry.spacing or 0
				placeRow(row, appliedSpacing, entry.offsetX, page.lastRow)
				page.height = page.height + appliedSpacing + (row:GetHeight() or 0)
				page.lastRow = row
			else
				row:ClearAllPoints()
			end
		end
		self:UpdateHeight()
		-- Relayout can create or reshuffle controls while the page stays shown; re-mark
		-- so Forever's canvas focus pass sees DropdownButton / Slider widgets too.
		if TyGearMarkOptionsGamepadFocus and TyGearGamepadUIEnabled and TyGearGamepadUIEnabled() then
			TyGearMarkOptionsGamepadFocus(page, 0)
		end
	end

	function optionsPage:AddHeader(label, isMajor)
		self:CloseBlock()
		local header = CreateFrame("Frame", nil, page)
		header:SetSize(400, isMajor and 26 or OPTIONS.SECTION_HEADER_HEIGHT)
		local headerText = header:CreateFontString(nil, "ARTWORK", isMajor and "GameFontNormalLarge" or "GameFontNormal")
		headerText:SetPoint("BOTTOMLEFT", 4, 2)
		headerText:SetText(TyGearColorize(label))
		self:AddRow(header, isMajor and OPTIONS.SECTION_SPACING or 6)
	end

	---Groups options onto this page. Section labels open a Waypoint-style block underneath.
	function optionsPage:BeginOption(tabLabel, sectionLabel)
		if tabLabel ~= page.tab then
			self:CloseBlock()
			page.tab = tabLabel
			page.section = nil
			self:AddHeader(tabLabel, true)
		end
		if sectionLabel and sectionLabel ~= page.section then
			self:CloseBlock()
			page.section = sectionLabel
			self:AddHeader(sectionLabel, false)
			self:OpenBlock()
		elseif not sectionLabel then
			-- Tab-only groups (Ignore) open blocks around their own subheaders
			-- so we do not leave an empty panel under the major header.
			if page.section then
				self:CloseBlock()
				page.section = nil
			end
		end
		return page
	end

	function optionsPage:AddScanButton()
		if self.scanAdded then return end
		self.scanAdded = true
		self:CloseBlock()
		local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
		button:SetHeight(30)
		button:SetText(L["Scan Bags"])
		local fontString = button.GetFontString and button:GetFontString()
		local textWidth = fontString and fontString:GetStringWidth() or 0
		if not textWidth or textWidth < 8 then
			textWidth = #L["Scan Bags"] * 7
		end
		button:SetWidth(math.max(100, textWidth + 28))
		button:SetScript("OnClick", function() TyGearScan() end)
		button:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_NONE")
			GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
			GameTooltip:AddLine(TyGearColorize(L["Click this button to force a bag scan, the same way that TyGear scans for gear upgrades in your bags whenever new gear is looted.\n\nTip: By equipping your old item, you can use this to help determine how TyGear decided an item was an upgrade."]), nil, nil, nil, true)
			GameTooltip:Show()
		end)
		button:SetScript("OnLeave", function() GameTooltip:Hide() end)
		enableWheel(button)
		self:AddRow(button, OPTIONS.BUTTON_SPACING)
	end

	function optionsPage:Finish()
		self:CloseBlock()
		local function layout()
			tyGearAnchorOptionsScrollBar(scrollFrame)
			local width = math.max((scrollFrame:GetWidth() or 0) - OPTIONS.CONTAINER_RIGHT_MARGIN, 1)
			container:SetWidth(width)
			page:SetWidth(width)
			optionsMenu:SetWidth(width + OPTIONS.CONTAINER_LEFT_OFFSET)
			local innerWidth = math.max(width - OPTIONS.PAGE_PADDING * 2 - OPTIONS.BLOCK_WIDTH_INSET, 1)
			for _, entry in ipairs(page.rows) do
				local row = entry.row
				if row.tyGearBlock then
					row:SetWidth(innerWidth)
					reflowBlock(row)
				end
			end
			-- Recompute page height after block widths change wrapped text height.
			page.lastRow = nil
			page.height = OPTIONS.PAGE_PADDING
			for _, entry in ipairs(page.rows) do
				local row = entry.row
				if row:IsShown() then
					local appliedSpacing = page.lastRow and entry.spacing or 0
					placeRow(row, appliedSpacing, entry.offsetX, page.lastRow)
					page.height = page.height + appliedSpacing + (row:GetHeight() or 0)
					page.lastRow = row
				end
			end
			local pageHeight = page.height + OPTIONS.PAGE_PADDING
			container:SetHeight(pageHeight)
			page:SetHeight(pageHeight)
			optionsMenu:SetHeight(-OPTIONS.CONTAINER_TOP + pageHeight + OPTIONS.CONTAINER_BOTTOM_MARGIN)
			if scrollFrame.UpdateScrollChildRect then
				scrollFrame:UpdateScrollChildRect()
			end
		end
		if not self.layoutHooked then
			self.layoutHooked = true
			scrollFrame:HookScript("OnSizeChanged", layout)
		end
		self.layout = layout
		layout()
	end

	function optionsPage:UpdateHeight()
		if self.layout then self.layout() end
	end

	return optionsPage
end

local function buildIgnoreSection(optionsPage)
	local page = optionsPage:BeginOption(L["Ignore"])

	local function addNote(text)
		local holder = CreateFrame("Frame", nil, page)
		local font = holder:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
		font:SetPoint("TOPLEFT", 4, -2)
		font:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -4, -2)
		font:SetJustifyH("LEFT")
		if font.SetWordWrap then font:SetWordWrap(true) end
		font:SetText(TyGearColorize(text))
		local height = font:GetStringHeight()
		local estimate = math.ceil(math.max(#text, 1) / 80) * 14
		if not height or height < estimate then height = estimate end
		holder:SetHeight(height + 8)
		optionsPage:AddBlockRow(holder)
	end

	-- Gold section title outside the panel, then a fresh block for that subsection.
	local function addSubheader(text)
		optionsPage:CloseBlock()
		local header = CreateFrame("Frame", nil, page)
		header:SetSize(400, OPTIONS.SECTION_HEADER_HEIGHT)
		local font = header:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		font:SetPoint("BOTTOMLEFT", 4, 2)
		font:SetText(TyGearColorize(text))
		optionsPage:AddRow(header, OPTIONS.SECTION_SPACING)
		optionsPage:OpenBlock()
	end

	local function trackHeight(container, height)
		height = math.max(height, 20)
		container:SetHeight(height)
		if container.appliedHeight then
			page.height = page.height + (height - container.appliedHeight)
			optionsPage:UpdateHeight()
		end
		container.appliedHeight = height
	end

	local addItemsHelp = L["Item names or IDs separated by commas. Items on this list are kept and not evaluated. Shift-click an item while this box is focused to add it, or assign \"Toggle hovered item on ignore list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."]

	local function manualIDText()
		local parts = {}
		for _, itemID in ipairs(TyGearGetIgnoredItemIDOrder()) do
			table.insert(parts, tostring(itemID))
		end
		return table.concat(parts, ", ")
	end

	local function saveManualIDs(text)
		local previous = TyGearCharDB.IgnoredItemIDs or {}
		local parsed = TyGearParseItemIDList(text)
		local nextIDs, seen, newOnes, rest = {}, {}, {}, {}
		for _, itemID in ipairs(parsed) do
			if not seen[itemID] and not TyGearIsAutoUnmeasurable(itemID) then
				seen[itemID] = true
				nextIDs[itemID] = true
				if previous[itemID] then
					table.insert(rest, itemID)
				else
					table.insert(newOnes, itemID)
				end
			end
		end
		local ordered = {}
		for _, itemID in ipairs(newOnes) do
			table.insert(ordered, itemID)
		end
		for _, itemID in ipairs(rest) do
			table.insert(ordered, itemID)
		end
		TyGearCharDB.IgnoredItemIDs = nextIDs
		TyGearCharDB.IgnoredItemIDOrder = ordered
		if TyGearUpdateBestItems then TyGearUpdateBestItems() end
	end

	addSubheader(L["Gear slots"])
	addNote(L["Ignored slots are left out of rolling, scoring, and equipping."])
	do
		local slotList = {}
		for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
			--tabard is the virtual 2H slot; shirts are not scored, so neither is listed here
			if slot ~= INVSLOT_TABARD and slot ~= INVSLOT_BODY then
				table.insert(slotList, slot)
			end
		end
		local slotGrid = createGearSlotCheckboxGrid(
			page,
			"TyGearIgnoredGearSlotsGrid",
			"TyGearIgnoreSlot",
			slotList,
			function(gearSlot)
				return TyGearCharDB.IgnoredGearSlots[gearSlot]
			end,
			function(gearSlot, tick)
				TyGearCharDB.IgnoredGearSlots[gearSlot] = tick
				if TyGearUpdateBestItems then TyGearUpdateBestItems() end
			end,
			L["Ignored slots are left out of rolling, scoring, and equipping."],
			function(frame) optionsPage:EnableWheel(frame) end
		)
		optionsPage:AddRow(slotGrid, 4, 4)
	end

	addSubheader(L["Equipped items"])
	addNote(L["Check an equipped item to leave that item out of selling, rolling, scoring, and equipping."])
	local equippedContainer = CreateFrame("Frame", nil, page)
	equippedContainer:SetSize(500, 20)
	equippedContainer.emptyText = equippedContainer:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	equippedContainer.emptyText:SetPoint("TOPLEFT", 8, -2)
	equippedContainer.emptyText:SetText(L["Nothing is equipped."])
	local equippedRows = {}
	local equippedSerial = 0

	local function acquireEquippedRow()
		equippedSerial = equippedSerial + 1
		local row = CreateFrame("Frame", nil, equippedContainer)
		row:SetSize(500, 28)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(24, 24)
		row.icon:SetPoint("LEFT", 2, 0)
		row.check = CreateFrame("CheckButton", "TyGearIgnoreEquipped"..equippedSerial.."CheckButton", row, "InterfaceOptionsCheckButtonTemplate")
		row.check:SetPoint("LEFT", row.icon, "RIGHT", 2, 0)
		local templateText = _G[row.check:GetName().."Text"]
		if templateText then templateText:SetText("") end
		row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		row.name:SetPoint("LEFT", row.check, "RIGHT", 2, 0)
		row.name:SetPoint("RIGHT", row, "RIGHT", -4, 0)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.check:SetScript("OnClick", function(self)
			local itemID = self:GetParent().itemID
			if TyGearIsAutoUnmeasurable(itemID) then
				self:SetChecked(true)
				return
			end
			local tick = self:GetChecked() and true or false
			TyGearSetItemIgnored(itemID, tick)
			if tick then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			else
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
			end
			if TyGearRefreshIgnoreSection then TyGearRefreshIgnoreSection() end
		end)
		row.check:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..self:GetParent().itemID)
			if TyGearIsAutoUnmeasurable(self:GetParent().itemID) then
				GameTooltip:AddLine(L["TyGear cannot score this item, so it stays ignored."], 1, 0.82, 0, true)
			end
			GameTooltip:Show()
		end)
		row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
		optionsPage:EnableWheel(row.check)
		return row
	end

	local function rebuildEquipped()
		local shown = 0
		for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
			local itemID = GetInventoryItemID("player", slot)
			if itemID then
				shown = shown + 1
				local row = equippedRows[shown]
				if not row then
					row = acquireEquippedRow()
					equippedRows[shown] = row
				end
				row.itemID = itemID
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", equippedContainer, "TOPLEFT", 0, -((shown - 1) * 28))
				row.icon:SetTexture(GetInventoryItemTexture("player", slot) or "Interface\\Icons\\INV_Misc_QuestionMark")
				local autoIgnored = TyGearIsAutoUnmeasurable(itemID)
				row.check:SetChecked(TyGearIsItemIgnored({ id = itemID, isGear = true }) and true or false)
				if row.check.SetEnabled then
					row.check:SetEnabled(not autoIgnored)
				elseif autoIgnored then
					row.check:Disable()
				else
					row.check:Enable()
				end
				local link = GetInventoryItemLink("player", slot)
				row.name:SetText((link or ("item "..itemID)).."   "..(TyGearGetLockedGearSlotLabel(slot) or ""))
				row:Show()
			end
		end
		for index = shown + 1, #equippedRows do
			equippedRows[index]:Hide()
		end
		equippedContainer.emptyText:SetShown(shown == 0)
		trackHeight(equippedContainer, shown == 0 and 20 or (shown * 28))
	end

	local editRow = CreateFrame("Frame", nil, page)
	editRow:SetSize(500, 24)
	local editBox = CreateFrame("EditBox", "TyGearIgnoredItemIDsEditBox", editRow, "InputBoxTemplate")
	editBox:SetAutoFocus(false)
	editBox:SetSize(320, 20)
	editBox:SetPoint("LEFT", 12, 0)
	local suppressEditBoxSave = false
	local function showManualIDs()
		suppressEditBoxSave = true
		editBox:SetText(manualIDText())
		editBox:SetCursorPosition(0)
		suppressEditBoxSave = false
	end
	editBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	editBox:SetScript("OnEscapePressed", function(self)
		showManualIDs()
		self:ClearFocus()
	end)
	editBox:SetScript("OnEditFocusLost", function(self)
		if suppressEditBoxSave then return end
		saveManualIDs(self:GetText())
		if TyGearRefreshIgnoreSection then TyGearRefreshIgnoreSection() end
	end)
	editBox:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_NONE")
		GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
		GameTooltip:AddLine(L["Add items"], NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
		GameTooltip:AddLine(addItemsHelp, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
		GameTooltip:Show()
	end)
	editBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
	optionsPage:EnableWheel(editBox)
	local function insertItemLink(text)
		if editBox:HasFocus() and text and string.find(text, "item:%d+") then
			editBox:Insert(" "..text)
		end
	end
	if ChatFrameUtil and ChatFrameUtil.InsertLink then
		hooksecurefunc(ChatFrameUtil, "InsertLink", insertItemLink)
	elseif ChatEdit_InsertLink then
		hooksecurefunc("ChatEdit_InsertLink", insertItemLink)
	end

	function TyGearRefreshIgnoreSection()
		rebuildEquipped()
		if not editBox:HasFocus() then
			showManualIDs()
		end
	end

	rebuildEquipped()
	optionsPage:AddRow(equippedContainer)
	addSubheader(L["Add items"])
	addNote(addItemsHelp)
	optionsPage:AddRow(editRow)
	showManualIDs()

	--keep list and its options live on the ignore list; items here are not sold (empty slots may still be filled)
	addSubheader(L["Keep List"])
	local keepListDescription = L["Item names or IDs separated by commas.  Greys and common items listed here are not sold. They can still fill an empty gear slot, but they are not treated as upgrades over gear you already wear.\n\nCommon selling only covers weapons and armor, so non-gear common items do not need to be listed. Profession weapons such as Skinning Knife, Mining Pick, Blacksmith Hammer, Arclight Spanner, and Herbalist's Spade are always kept and do not need to be listed. Every fishing pole is kept even if it is not listed here.\n\nShift-click an item while this box has focus to add it, or assign \"Toggle hovered item on ignore list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."]
	addNote(keepListDescription)

	local unboundRow = newBlockSettingRow(
		page,
		"KeepUnboundGreyGear",
		L["Keep unbound grey gear"],
		L["Don't sell grey weapons and armor which aren't soulbound, for example to sell them on the auction house instead."],
		function(_, value)
			if not TyGearDB then TyGearDB = {} end
			TyGearDB.KeepUnboundGreyGear = value and true or false
			TyGearPrint("TyGear: "..(TyGearDB.KeepUnboundGreyGear and L["Keeping unbound grey gear is now enabled."] or L["Keeping unbound grey gear is now disabled."]), 0)
			if TyGearQueueVendorJunkRefresh then TyGearQueueVendorJunkRefresh() end
		end
	)
	unboundRow.check:SetChecked(TyGearDB and TyGearDB.KeepUnboundGreyGear)
	optionsPage:AddBlockRow(unboundRow)

	local tahultRow = newBlockSettingRow(
		page,
		"KeepKeeperTahultPetItems",
		L["Keep greys needed for Keeper Ta'hult's pets"],
		L["Don't sell the grey items that Keeper Ta'hult in Oribos takes as payment for the Baubleworm pets."],
		function(_, value)
			if not TyGearDB then TyGearDB = {} end
			TyGearDB.KeepKeeperTahultPetItems = value and true or false
			TyGearPrint("TyGear: "..(TyGearDB.KeepKeeperTahultPetItems and L["Keeping greys needed for Keeper Ta'hult's pets is now enabled."] or L["Keeping greys needed for Keeper Ta'hult's pets is now disabled."]), 0)
			if TyGearQueueVendorJunkRefresh then TyGearQueueVendorJunkRefresh() end
		end
	)
	tahultRow.check:SetChecked(TyGearDB and TyGearDB.KeepKeeperTahultPetItems)
	optionsPage:AddBlockRow(tahultRow)

	local keepEditRow = CreateFrame("Frame", nil, page)
	keepEditRow:SetSize(500, 24)
	local keepEditBox = CreateFrame("EditBox", "TyGearVendorKeepListEditBox", keepEditRow, "InputBoxTemplate")
	keepEditBox:SetAutoFocus(false)
	keepEditBox:SetSize(320, 20)
	keepEditBox:SetPoint("LEFT", 12, 0)
	local suppressKeepEditBoxSave = false
	local function showKeepListText()
		suppressKeepEditBoxSave = true
		keepEditBox:SetText((TyGearDB and TyGearDB.VendorKeepList) or "")
		keepEditBox:SetCursorPosition(0)
		suppressKeepEditBoxSave = false
	end
	local function saveKeepListText(text)
		if not TyGearDB then TyGearDB = {} end
		local previous = {}
		for _, itemID in ipairs(TyGearParseItemIDList(TyGearDB.VendorKeepList or "")) do
			previous[itemID] = true
		end
		local parsed = TyGearParseItemIDList(text or "")
		local seen, newOnes, rest = {}, {}, {}
		for _, itemID in ipairs(parsed) do
			--hard-kept profession tools stay out of the editable text box
			if not seen[itemID] and not (TyGearCraftingToolItemIDSet and TyGearCraftingToolItemIDSet[itemID]) then
				seen[itemID] = true
				if previous[itemID] then
					table.insert(rest, itemID)
				else
					table.insert(newOnes, itemID)
				end
			end
		end
		local ordered = {}
		for _, itemID in ipairs(newOnes) do
			table.insert(ordered, itemID)
		end
		for _, itemID in ipairs(rest) do
			table.insert(ordered, itemID)
		end
		TyGearDB.VendorKeepList = table.concat(ordered, ", ")
		showKeepListText()
		if TyGearQueueVendorJunkRefresh then TyGearQueueVendorJunkRefresh() end
		if TyGearUpdateBestItems then TyGearUpdateBestItems() end
		if TyGearRefreshKeepList then TyGearRefreshKeepList() end
	end
	keepEditBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	keepEditBox:SetScript("OnEscapePressed", function(self)
		showKeepListText()
		self:ClearFocus()
	end)
	keepEditBox:SetScript("OnEditFocusLost", function(self)
		if suppressKeepEditBoxSave then return end
		saveKeepListText(self:GetText())
	end)
	keepEditBox:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_NONE")
		GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
		GameTooltip:AddLine(L["Keep List"], NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
		GameTooltip:AddLine(keepListDescription, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
		GameTooltip:Show()
	end)
	keepEditBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
	optionsPage:EnableWheel(keepEditBox)
	local function insertKeepItemLink(text)
		if keepEditBox:HasFocus() and text and string.find(text, "item:%d+") then
			keepEditBox:Insert(" "..text)
		end
	end
	if ChatFrameUtil and ChatFrameUtil.InsertLink then
		hooksecurefunc(ChatFrameUtil, "InsertLink", insertKeepItemLink)
	elseif ChatEdit_InsertLink then
		hooksecurefunc("ChatEdit_InsertLink", insertKeepItemLink)
	end
	optionsPage:AddRow(keepEditRow)
	showKeepListText()
end

local function tyGearNewListSectionBuilder(listMenu, startAnchor)
	local builder = {
		menu = listMenu,
		anchor = startAnchor,
		block = nil,
		firstSection = true,
	}

	function builder:AddSection(title, description)
		local headerRow = CreateFrame("Frame", nil, self.menu)
		headerRow:SetHeight(OPTIONS.SECTION_HEADER_HEIGHT)
		local spacing = self.firstSection and 10 or OPTIONS.LIST_SECTION_GAP
		self.firstSection = false
		headerRow:SetPoint("TOPLEFT", self.anchor, "BOTTOMLEFT", 0, -spacing)
		headerRow:SetPoint("RIGHT", self.menu, "RIGHT", -8, 0)
		local header = headerRow:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		header:SetPoint("LEFT", 0, 0)
		header:SetText(TyGearColorize(title))
		if description and description ~= "" then
			local info = tyGearCreateInfoButton(headerRow, TyGearColorize(title), TyGearColorize(description))
			info:SetPoint("LEFT", header, "RIGHT", 6, 0)
			headerRow.infoButton = info
		end

		local block = CreateFrame("Frame", nil, self.menu, "BackdropTemplate")
		tyGearApplySectionBlockBackdrop(block)
		block:SetPoint("TOPLEFT", headerRow, "BOTTOMLEFT", 0, -6)
		block:SetPoint("RIGHT", self.menu, "RIGHT", -8, 0)
		block:SetHeight(OPTIONS.LIST_BLOCK_PAD * 2)
		block.lastChild = nil
		block.innerHeight = OPTIONS.LIST_BLOCK_PAD
		self.block = block
		self.anchor = block
		return block, headerRow
	end

	---Add a child inside the open section block. height should match the child's laid-out size.
	function builder:Add(frame, height, spacing)
		local block = self.block
		height = height or frame:GetHeight() or 24
		spacing = spacing or OPTIONS.LIST_BLOCK_INNER_GAP
		if not block then
			frame:SetParent(self.menu)
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", self.anchor, "BOTTOMLEFT", 0, -(spacing or 8))
			frame:SetPoint("RIGHT", self.menu, "RIGHT", -8, 0)
			self.anchor = frame
			return frame
		end
		frame:SetParent(block)
		frame:ClearAllPoints()
		local gap = block.lastChild and spacing or 0
		if block.lastChild then
			frame:SetPoint("TOPLEFT", block.lastChild, "BOTTOMLEFT", 0, -spacing)
			frame:SetPoint("RIGHT", block, "RIGHT", -OPTIONS.LIST_BLOCK_PAD, 0)
		else
			frame:SetPoint("TOPLEFT", block, "TOPLEFT", OPTIONS.LIST_BLOCK_PAD, -OPTIONS.LIST_BLOCK_PAD)
			frame:SetPoint("RIGHT", block, "RIGHT", -OPTIONS.LIST_BLOCK_PAD, 0)
		end
		block.lastChild = frame
		block.innerHeight = block.innerHeight + gap + height
		block:SetHeight(block.innerHeight + OPTIONS.LIST_BLOCK_PAD)
		self.anchor = block
		return frame
	end

	function builder:SetBlockContentHeight(contentHeight)
		local block = self.block
		if not block then return end
		block.innerHeight = OPTIONS.LIST_BLOCK_PAD + (contentHeight or 0)
		block:SetHeight(block.innerHeight + OPTIONS.LIST_BLOCK_PAD)
	end

	function builder:Bottom()
		return self.anchor
	end

	return builder
end

--Ignore controls for the Forever Ignored List Settings tab (slots, equipped, manual IDs)
local function buildIgnoreSectionOntoListMenu(listMenu, anchorBelow)
	local builder = tyGearNewListSectionBuilder(listMenu, anchorBelow)
	local slotsHelp = L["Ignored slots are left out of rolling, scoring, and equipping."]
	local equippedHelp = L["Check an equipped item to leave that item out of selling, rolling, scoring, and equipping."]
	local addItemsHelp = L["Item names or IDs separated by commas. Items on this list are kept and not evaluated. Shift-click an item while this box is focused to add it, or assign \"Toggle hovered item on ignore list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."]

	builder:AddSection(L["Gear slots"], slotsHelp)
	local slotList = {}
	for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
		if slot ~= INVSLOT_TABARD and slot ~= INVSLOT_BODY then
			table.insert(slotList, slot)
		end
	end
	local slotGrid = createGearSlotCheckboxGrid(
		listMenu,
		"TyGearIgnoredGearSlotsGrid",
		"TyGearIgnoreSlot",
		slotList,
		function(gearSlot)
			return TyGearCharDB.IgnoredGearSlots[gearSlot]
		end,
		function(gearSlot, tick)
			TyGearCharDB.IgnoredGearSlots[gearSlot] = tick
			if TyGearUpdateBestItems then TyGearUpdateBestItems() end
		end,
		slotsHelp,
		nil,
		true
	)
	builder:Add(slotGrid, slotGrid:GetHeight(), 0)

	local equippedBlock = builder:AddSection(L["Equipped items"], equippedHelp)
	local equippedContainer = CreateFrame("Frame", nil, listMenu)
	equippedContainer:SetHeight(20)
	equippedContainer.emptyText = equippedContainer:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	equippedContainer.emptyText:SetPoint("TOPLEFT", 0, 0)
	equippedContainer.emptyText:SetText(L["Nothing is equipped."])
	builder:Add(equippedContainer, 20, 0)
	local equippedRows = {}
	local equippedSerial = 0

	local function acquireEquippedRow()
		equippedSerial = equippedSerial + 1
		local row = CreateFrame("Frame", nil, equippedContainer)
		row:SetSize(500, 28)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(24, 24)
		row.icon:SetPoint("LEFT", 2, 0)
		row.check = CreateFrame("CheckButton", "TyGearIgnoreEquipped"..equippedSerial.."CheckButton", row, "InterfaceOptionsCheckButtonTemplate")
		row.check:SetPoint("LEFT", row.icon, "RIGHT", 2, 0)
		local templateText = _G[row.check:GetName().."Text"]
		if templateText then templateText:SetText("") end
		row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		row.name:SetPoint("LEFT", row.check, "RIGHT", 2, 0)
		row.name:SetPoint("RIGHT", row, "RIGHT", -4, 0)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.check:SetScript("OnClick", function(self)
			local itemID = self:GetParent().itemID
			if TyGearIsAutoUnmeasurable(itemID) then
				self:SetChecked(true)
				return
			end
			local tick = self:GetChecked() and true or false
			TyGearSetItemIgnored(itemID, tick)
			if tick then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			else
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
			end
			if TyGearRefreshIgnoreSection then TyGearRefreshIgnoreSection() end
		end)
		row.check:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..self:GetParent().itemID)
			if TyGearIsAutoUnmeasurable(self:GetParent().itemID) then
				GameTooltip:AddLine(L["TyGear cannot score this item, so it stays ignored."], 1, 0.82, 0, true)
			end
			GameTooltip:Show()
		end)
		row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:SetScript("OnEnter", function(self)
			if not self.itemID then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..self.itemID)
			if TyGearIsAutoUnmeasurable(self.itemID) then
				GameTooltip:AddLine(L["TyGear cannot score this item, so it stays ignored."], 1, 0.82, 0, true)
			end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function()
			if row:IsMouseOver() then return end
			GameTooltip:Hide()
		end)
		tyGearAttachBlockRowHover(row, row.check)
		return row
	end

	local function rebuildEquipped()
		local shown = 0
		for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
			local itemID = GetInventoryItemID("player", slot)
			if itemID then
				shown = shown + 1
				local row = equippedRows[shown]
				if not row then
					row = acquireEquippedRow()
					equippedRows[shown] = row
				end
				row.itemID = itemID
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", equippedContainer, "TOPLEFT", 0, -((shown - 1) * 28))
				row:SetPoint("TOPRIGHT", equippedContainer, "TOPRIGHT", 0, -((shown - 1) * 28))
				row.icon:SetTexture(GetInventoryItemTexture("player", slot) or "Interface\\Icons\\INV_Misc_QuestionMark")
				local autoIgnored = TyGearIsAutoUnmeasurable(itemID)
				row.check:SetChecked(TyGearIsItemIgnored({ id = itemID, isGear = true }) and true or false)
				if row.check.SetEnabled then
					row.check:SetEnabled(not autoIgnored)
				elseif autoIgnored then
					row.check:Disable()
				else
					row.check:Enable()
				end
				local link = GetInventoryItemLink("player", slot)
				row.name:SetText((link or ("item "..itemID)).."   "..(TyGearGetLockedGearSlotLabel(slot) or ""))
				row:Show()
			end
		end
		for index = shown + 1, #equippedRows do
			equippedRows[index]:Hide()
		end
		equippedContainer.emptyText:SetShown(shown == 0)
		local height = shown == 0 and 20 or (shown * 28)
		equippedContainer:SetHeight(height)
		builder.block = equippedBlock
		builder:SetBlockContentHeight(height)
	end

	local function manualIDText()
		local parts = {}
		for _, itemID in ipairs(TyGearGetIgnoredItemIDOrder()) do
			table.insert(parts, tostring(itemID))
		end
		return table.concat(parts, ", ")
	end

	local function saveManualIDs(text)
		local previous = TyGearCharDB.IgnoredItemIDs or {}
		local parsed = TyGearParseItemIDList(text)
		local nextIDs, seen, newOnes, rest = {}, {}, {}, {}
		for _, itemID in ipairs(parsed) do
			if not seen[itemID] and not TyGearIsAutoUnmeasurable(itemID) then
				seen[itemID] = true
				nextIDs[itemID] = true
				if previous[itemID] then
					table.insert(rest, itemID)
				else
					table.insert(newOnes, itemID)
				end
			end
		end
		local ordered = {}
		for _, itemID in ipairs(newOnes) do
			table.insert(ordered, itemID)
		end
		for _, itemID in ipairs(rest) do
			table.insert(ordered, itemID)
		end
		TyGearCharDB.IgnoredItemIDs = nextIDs
		TyGearCharDB.IgnoredItemIDOrder = ordered
		if TyGearUpdateBestItems then TyGearUpdateBestItems() end
	end

	builder:AddSection(L["Add ignored items"], addItemsHelp)
	local editRow = CreateFrame("Frame", nil, listMenu)
	editRow:SetHeight(24)
	local editBox = CreateFrame("EditBox", "TyGearIgnoredItemIDsEditBox", editRow, "InputBoxTemplate")
	editBox:SetAutoFocus(false)
	editBox:SetHeight(20)
	editBox:SetPoint("LEFT", 4, 0)
	editBox:SetPoint("RIGHT", editRow, "RIGHT", -4, 0)
	builder:Add(editRow, 24, 0)
	local suppressEditBoxSave = false
	local function showManualIDs()
		suppressEditBoxSave = true
		editBox:SetText(manualIDText())
		editBox:SetCursorPosition(0)
		suppressEditBoxSave = false
	end
	editBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	editBox:SetScript("OnEscapePressed", function(self)
		showManualIDs()
		self:ClearFocus()
	end)
	editBox:SetScript("OnEditFocusLost", function(self)
		if suppressEditBoxSave then return end
		saveManualIDs(self:GetText())
		if TyGearRefreshIgnoreSection then TyGearRefreshIgnoreSection() end
	end)
	editBox:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_NONE")
		GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
		GameTooltip:AddLine(L["Add ignored items"], NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
		GameTooltip:AddLine(addItemsHelp, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
		GameTooltip:Show()
	end)
	editBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local function insertItemLink(text)
		if editBox:HasFocus() and text and string.find(text, "item:%d+") then
			editBox:Insert(" "..text)
		end
	end
	if ChatFrameUtil and ChatFrameUtil.InsertLink then
		hooksecurefunc(ChatFrameUtil, "InsertLink", insertItemLink)
	elseif ChatEdit_InsertLink then
		hooksecurefunc("ChatEdit_InsertLink", insertItemLink)
	end

	function TyGearRefreshIgnoreSection()
		rebuildEquipped()
		if not editBox:HasFocus() then
			showManualIDs()
		end
		--equipped rows change height; refresh the unmeasurable list layout once without re-entering
		if (not TyGearIgnoreSectionRefreshingList) and TyGearRefreshIgnoredGearList then
			TyGearIgnoreSectionRefreshingList = true
			TyGearRefreshIgnoredGearList()
			TyGearIgnoreSectionRefreshingList = nil
		end
	end

	rebuildEquipped()
	showManualIDs()
	return builder:Bottom()
end

--Forever Ignored List tab: ignore controls, then ignored items (after the add box)
local function buildIgnoredGearListPage(listMenu)
	local title = listMenu:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 8, -8)
	title:SetText(L["Ignored List"])

	local ignoreBottom = buildIgnoreSectionOntoListMenu(listMenu, title)

	local ignoredHelp = L["Disclaimer: items TyGear cannot score (for example a 4% chance for Fear to miss) are listed below without checkboxes and stay ignored automatically. Gear that also has a scored stat stays in normal evaluation. Use Add ignored items above for anything else you want ignored; those appear at the top with checkboxes."]
	local listBuilder = tyGearNewListSectionBuilder(listMenu, ignoreBottom)
	local ignoredBlock = listBuilder:AddSection(L["Ignored items"], ignoredHelp)

	local listContainer = CreateFrame("Frame", "TyGearIgnoredGearListContainer", listMenu)
	listContainer:SetHeight(20)
	listBuilder:Add(listContainer, 20, 0)

	local emptyText = listContainer:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	emptyText:SetPoint("TOPLEFT", 0, 0)
	emptyText:SetText(L["No items are on the ignored list."])

	local rows = {}
	local rowHeight = 28
	local rowSerial = 0

	local function acquireRow()
		rowSerial = rowSerial + 1
		local row = CreateFrame("Frame", nil, listContainer)
		row:SetSize(500, rowHeight)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(24, 24)
		row.icon:SetPoint("LEFT", 0, 0)
		--checkbox only for user-added items; out-of-the-box unmeasurable gear stays listed without a toggle
		row.check = CreateFrame("CheckButton", "TyGearIgnoredGearRow"..rowSerial.."CheckButton", row, "InterfaceOptionsCheckButtonTemplate")
		row.check:SetPoint("LEFT", row.icon, "RIGHT", 2, 0)
		local templateText = _G[row.check:GetName().."Text"]
		if templateText then templateText:SetText("") end
		row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.check:SetScript("OnClick", function(self)
			local parent = self:GetParent()
			if parent.builtIn then
				self:SetChecked(true)
				return
			end
			local itemID = parent.itemID
			local keep = self:GetChecked() and true or false
			TyGearSetItemIgnored(itemID, keep)
			if keep then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			else
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
			end
			if TyGearRefreshIgnoreSection then TyGearRefreshIgnoreSection() end
		end)
		row.check:SetScript("OnEnter", function(self)
			local parent = self:GetParent()
			if not parent.itemID then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..parent.itemID)
			GameTooltip:AddLine(L["Uncheck to remove this item from the ignored list."], 1, 0.82, 0, true)
			GameTooltip:Show()
		end)
		row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:EnableMouse(true)
		row:SetScript("OnEnter", function(self)
			if not self.itemID then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..self.itemID)
			if self.builtIn then
				GameTooltip:AddLine(L["TyGear cannot score this item, so it stays ignored."], 1, 0.82, 0, true)
			else
				GameTooltip:AddLine(L["Uncheck to remove this item from the ignored list."], 1, 0.82, 0, true)
			end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function()
			if row:IsMouseOver() then return end
			GameTooltip:Hide()
		end)
		tyGearAttachBlockRowHover(row, row.check)
		return row
	end

	local function collectEntries()
		local entries, seen = {}, {}
		--user-added ignore IDs first (newest at the top), then out-of-the-box unmeasurable gear
		for _, itemID in ipairs(TyGearGetIgnoredItemIDOrder()) do
			local icon = GetItemInfoInstant and select(5, GetItemInfoInstant(itemID))
			local name = GetItemInfo and GetItemInfo(itemID)
			seen[itemID] = true
			table.insert(entries, { id = itemID, icon = icon, name = name or ("item "..itemID), builtIn = false })
		end
		local builtin = {}
		if TyGearUnmeasurableGearList then
			for _, entry in ipairs(TyGearUnmeasurableGearList) do
				if not seen[entry.id] then
					seen[entry.id] = true
					table.insert(builtin, { id = entry.id, icon = entry.icon, name = entry.name, builtIn = true })
				end
			end
		end
		if TyGearCharDB and TyGearCharDB.DiscoveredUnmeasurableGear then
			for itemID in pairs(TyGearCharDB.DiscoveredUnmeasurableGear) do
				if not seen[itemID] then
					local icon = GetItemInfoInstant and select(5, GetItemInfoInstant(itemID))
					local name = GetItemInfo and GetItemInfo(itemID)
					table.insert(builtin, { id = itemID, icon = icon, name = name or ("item "..itemID), builtIn = true })
				end
			end
		end
		table.sort(builtin, function(a, b)
			return (a.name or "") < (b.name or "")
		end)
		for _, entry in ipairs(builtin) do
			table.insert(entries, entry)
		end
		return entries
	end

	local layoutIgnoredGearPage
	function TyGearRefreshIgnoredGearList()
		if not listMenu:IsShown() and listContainer.builtOnce then
			listContainer.needsRefresh = true
			return
		end
		listContainer.builtOnce = true
		listContainer.needsRefresh = false
		local entries = collectEntries()
		for index, entry in ipairs(entries) do
			local row = rows[index]
			if not row then
				row = acquireRow()
				rows[index] = row
			end
			row.itemID = entry.id
			row.builtIn = entry.builtIn and true or false
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", listContainer, "TOPLEFT", 0, -((index - 1) * rowHeight))
			row:SetPoint("TOPRIGHT", listContainer, "TOPRIGHT", 0, -((index - 1) * rowHeight))
			row.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			row.name:ClearAllPoints()
			row.name:SetPoint("RIGHT", row, "RIGHT", -4, 0)
			if row.builtIn then
				row.check:Hide()
				row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
			else
				row.check:Show()
				row.check:SetChecked(true)
				row.name:SetPoint("LEFT", row.check, "RIGHT", 2, 0)
			end
			row.name:SetText(entry.name or ("item "..entry.id))
			row:Show()
			local itemID = entry.id
			local item = TyGearCreateFromItemID(itemID)
			if item and item.ContinueOnItemLoad then
				item:ContinueOnItemLoad(function()
					if row.itemID ~= itemID or not row:IsShown() then return end
					local icon = item.GetItemIcon and item:GetItemIcon()
					local name = item.GetItemName and item:GetItemName()
					if icon then row.icon:SetTexture(icon) end
					if name then row.name:SetText(name) end
				end)
			end
		end
		for index = #entries + 1, #rows do
			rows[index]:Hide()
		end
		emptyText:SetShown(#entries == 0)
		local height = #entries == 0 and 20 or (#entries * rowHeight)
		listContainer:SetHeight(height)
		listBuilder.block = ignoredBlock
		listBuilder:SetBlockContentHeight(height)
		layoutIgnoredGearPage()
	end

	layoutIgnoredGearPage = function()
		local top = listMenu:GetTop()
		local bottom = ignoredBlock:GetBottom()
		local height
		if top and bottom and (top > bottom) then
			height = (top - bottom) + 24
		else
			local ignoredCount = #collectEntries()
			local ignoredHeight = (ignoredCount == 0) and 20 or (ignoredCount * 28)
			--title, ignore controls, and ignored list before the frames are sized
			height = 700 + ignoredHeight
		end
		listMenu:SetHeight(height)
		local scrollFrame = listMenu:GetParent()
		if scrollFrame and scrollFrame.UpdateScrollChildRect then
			scrollFrame:UpdateScrollChildRect()
		end
	end
	listMenu.layoutIgnoredGearPage = layoutIgnoredGearPage

	listMenu:HookScript("OnShow", function()
		if listContainer.needsRefresh or not listContainer.builtOnce then
			TyGearRefreshIgnoredGearList()
		else
			layoutIgnoredGearPage()
		end
	end)
	TyGearRefreshIgnoredGearList()
end

--Forever Keep List tab: keep options, add box, then kept items. Items here are not sold; they may still fill empty slots.
local function buildKeepListPage(listMenu)
	local keepHelp = L["Greys and common items listed here are not sold. They can still fill an empty gear slot, but they are not treated as upgrades over gear you already wear. Common selling only covers weapons and armor, so non-gear common items do not need to be listed. Profession weapons that exist on WoW Forever, such as Skinning Knife, Mining Pick, Blacksmith Hammer, and Arclight Spanner, are always kept and do not need to be listed. Every fishing pole is kept even if it is not listed here."]
	local addItemsHelp = L["Item names or IDs separated by commas. Shift-click an item while this box has focus to add it, or assign \"Toggle hovered item on ignore list\" in Key Bindings and press it while hovering an item. That keeps the item from being sold; it can still fill an empty gear slot. New items are added near the top of the list."]

	local titleRow = CreateFrame("Frame", nil, listMenu)
	titleRow:SetPoint("TOPLEFT", 8, -8)
	titleRow:SetPoint("RIGHT", listMenu, "RIGHT", -8, 0)
	titleRow:SetHeight(22)
	local title = titleRow:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("LEFT", 0, 0)
	title:SetText(L["Keep List"])
	local titleInfo = tyGearCreateInfoButton(titleRow, L["Keep List"], keepHelp)
	titleInfo:SetPoint("LEFT", title, "RIGHT", 8, 0)

	local builder = tyGearNewListSectionBuilder(listMenu, titleRow)
	builder:AddSection(L["Selling"])

	local unboundRow = newBlockSettingRow(
		listMenu,
		"KeepUnboundGreyGear",
		L["Keep unbound grey gear"],
		L["Don't sell grey weapons and armor which aren't soulbound, for example to sell them on the auction house instead."],
		function(_, value)
			if not TyGearDB then TyGearDB = {} end
			TyGearDB.KeepUnboundGreyGear = value and true or false
			TyGearPrint("TyGear: "..(TyGearDB.KeepUnboundGreyGear and L["Keeping unbound grey gear is now enabled."] or L["Keeping unbound grey gear is now disabled."]), 0)
			if TyGearQueueVendorJunkRefresh then TyGearQueueVendorJunkRefresh() end
		end
	)
	unboundRow.check:SetChecked(TyGearDB and TyGearDB.KeepUnboundGreyGear)
	builder:Add(unboundRow, unboundRow:GetHeight() or 28, 0)
	listMenu.keepUnboundCheck = unboundRow.check

	builder:AddSection(L["Add items"], addItemsHelp)
	local editRow = CreateFrame("Frame", nil, listMenu)
	editRow:SetHeight(24)
	local editBox = CreateFrame("EditBox", "TyGearVendorKeepListEditBox", editRow, "InputBoxTemplate")
	editBox:SetAutoFocus(false)
	editBox:SetHeight(20)
	editBox:SetPoint("LEFT", 4, 0)
	editBox:SetPoint("RIGHT", editRow, "RIGHT", -4, 0)
	builder:Add(editRow, 24, 0)
	local suppressEditBoxSave = false
	local function showKeepListText()
		suppressEditBoxSave = true
		editBox:SetText((TyGearDB and TyGearDB.VendorKeepList) or "")
		editBox:SetCursorPosition(0)
		suppressEditBoxSave = false
	end
	local function saveKeepListText(text)
		if not TyGearDB then TyGearDB = {} end
		local previous = {}
		for _, itemID in ipairs(TyGearParseItemIDList(TyGearDB.VendorKeepList or "")) do
			previous[itemID] = true
		end
		local parsed = TyGearParseItemIDList(text or "")
		local seen, newOnes, rest = {}, {}, {}
		for _, itemID in ipairs(parsed) do
			--hard-kept profession tools stay out of the editable text box
			if not seen[itemID] and not (TyGearCraftingToolItemIDSet and TyGearCraftingToolItemIDSet[itemID]) then
				seen[itemID] = true
				if previous[itemID] then
					table.insert(rest, itemID)
				else
					table.insert(newOnes, itemID)
				end
			end
		end
		local ordered = {}
		for _, itemID in ipairs(newOnes) do
			table.insert(ordered, itemID)
		end
		for _, itemID in ipairs(rest) do
			table.insert(ordered, itemID)
		end
		TyGearDB.VendorKeepList = table.concat(ordered, ", ")
		showKeepListText()
		if TyGearQueueVendorJunkRefresh then TyGearQueueVendorJunkRefresh() end
		if TyGearUpdateBestItems then TyGearUpdateBestItems() end
		if TyGearRefreshKeepList then TyGearRefreshKeepList() end
	end
	editBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	editBox:SetScript("OnEscapePressed", function(self)
		showKeepListText()
		self:ClearFocus()
	end)
	editBox:SetScript("OnEditFocusLost", function(self)
		if suppressEditBoxSave then return end
		saveKeepListText(self:GetText())
	end)
	editBox:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_NONE")
		GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
		GameTooltip:AddLine(L["Add items"], NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
		GameTooltip:AddLine(addItemsHelp, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
		GameTooltip:Show()
	end)
	editBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local function insertItemLink(text)
		if editBox:HasFocus() and text and string.find(text, "item:%d+") then
			editBox:Insert(" "..text)
		end
	end
	if ChatFrameUtil and ChatFrameUtil.InsertLink then
		hooksecurefunc(ChatFrameUtil, "InsertLink", insertItemLink)
	elseif ChatEdit_InsertLink then
		hooksecurefunc("ChatEdit_InsertLink", insertItemLink)
	end
	showKeepListText()

	local keptBlock = builder:AddSection(L["Kept items"])
	local listContainer = CreateFrame("Frame", "TyGearKeepListContainer", listMenu)
	listContainer:SetHeight(20)
	builder:Add(listContainer, 20, 0)

	local emptyText = listContainer:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	emptyText:SetPoint("TOPLEFT", 0, 0)
	emptyText:SetText(L["No items are on the keep list."])

	local rows = {}
	local rowHeight = 28
	local rowSerial = 0

	local function defaultKeepSet()
		local set = {}
		for _, itemID in ipairs(TyGearCraftingToolItemIDs or {}) do
			set[itemID] = true
		end
		return set
	end

	local function acquireRow()
		rowSerial = rowSerial + 1
		local row = CreateFrame("Frame", nil, listContainer)
		row:SetSize(500, rowHeight)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(24, 24)
		row.icon:SetPoint("LEFT", 0, 0)
		--checkbox only for user-added items; out-of-the-box crafting tools stay listed without a toggle
		row.check = CreateFrame("CheckButton", "TyGearKeepListRow"..rowSerial.."CheckButton", row, "InterfaceOptionsCheckButtonTemplate")
		row.check:SetPoint("LEFT", row.icon, "RIGHT", 2, 0)
		local templateText = _G[row.check:GetName().."Text"]
		if templateText then templateText:SetText("") end
		row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.check:SetScript("OnClick", function(self)
			local parent = self:GetParent()
			if parent.builtIn then
				self:SetChecked(true)
				return
			end
			local itemID = parent.itemID
			local keep = self:GetChecked() and true or false
			TyGearSetVendorKeepListItem(itemID, keep)
			if keep then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			else
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
			end
		end)
		row.check:SetScript("OnEnter", function(self)
			local parent = self:GetParent()
			if not parent.itemID then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..parent.itemID)
			GameTooltip:AddLine(L["Uncheck to remove this item from the keep list."], 1, 0.82, 0, true)
			GameTooltip:Show()
		end)
		row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:EnableMouse(true)
		row:SetScript("OnEnter", function(self)
			if not self.itemID then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..self.itemID)
			if self.builtIn then
				GameTooltip:AddLine(L["Included with TyGear's default keep list."], 1, 0.82, 0, true)
			else
				GameTooltip:AddLine(L["Uncheck to remove this item from the keep list."], 1, 0.82, 0, true)
			end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function()
			if row:IsMouseOver() then return end
			GameTooltip:Hide()
		end)
		tyGearAttachBlockRowHover(row, row.check)
		return row
	end

	local function collectEntries()
		local defaults = defaultKeepSet()
		local user, builtin, seen = {}, {}, {}
		--preserve newest-first order for user-added items; defaults stay below without checkboxes
		for _, itemID in ipairs(TyGearParseItemIDList((TyGearDB and TyGearDB.VendorKeepList) or "")) do
			if not seen[itemID] then
				seen[itemID] = true
				local icon = GetItemInfoInstant and select(5, GetItemInfoInstant(itemID))
				local name = GetItemInfo and GetItemInfo(itemID)
				local entry = { id = itemID, icon = icon, name = name or ("item "..itemID), builtIn = defaults[itemID] and true or false }
				if entry.builtIn then
					table.insert(builtin, entry)
				else
					table.insert(user, entry)
				end
			end
		end
		--always list out-of-the-box profession tools, even when the saved keep list was cleared
		for _, itemID in ipairs(TyGearCraftingToolItemIDs or {}) do
			if not seen[itemID] then
				seen[itemID] = true
				local icon = GetItemInfoInstant and select(5, GetItemInfoInstant(itemID))
				local name = GetItemInfo and GetItemInfo(itemID)
				table.insert(builtin, { id = itemID, icon = icon, name = name or ("item "..itemID), builtIn = true })
			end
		end
		table.sort(builtin, function(a, b)
			return (a.name or "") < (b.name or "")
		end)
		for _, entry in ipairs(builtin) do
			table.insert(user, entry)
		end
		return user
	end

	local function layoutKeepPage()
		local top = listMenu:GetTop()
		local bottom = keptBlock:GetBottom()
		local height
		if top and bottom and top > bottom then
			height = (top - bottom) + 24
		else
			local count = #collectEntries()
			height = 320 + ((count == 0) and 20 or (count * rowHeight))
		end
		listMenu:SetHeight(height)
		local scrollFrame = listMenu:GetParent()
		if scrollFrame and scrollFrame.UpdateScrollChildRect then
			scrollFrame:UpdateScrollChildRect()
		end
	end
	listMenu.layoutKeepPage = layoutKeepPage

	function TyGearRefreshKeepList()
		if not listMenu:IsShown() and listContainer.builtOnce then
			listContainer.needsRefresh = true
			return
		end
		listContainer.builtOnce = true
		listContainer.needsRefresh = false
		if unboundRow and unboundRow.check and unboundRow.check.SetChecked then
			unboundRow.check:SetChecked(TyGearDB and TyGearDB.KeepUnboundGreyGear)
		end
		if not editBox:HasFocus() then
			showKeepListText()
		end
		local entries = collectEntries()
		for index, entry in ipairs(entries) do
			local row = rows[index]
			if not row then
				row = acquireRow()
				rows[index] = row
			end
			row.itemID = entry.id
			row.builtIn = entry.builtIn and true or false
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", listContainer, "TOPLEFT", 0, -((index - 1) * rowHeight))
			row:SetPoint("TOPRIGHT", listContainer, "TOPRIGHT", 0, -((index - 1) * rowHeight))
			row.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			row.name:ClearAllPoints()
			row.name:SetPoint("RIGHT", row, "RIGHT", -4, 0)
			if row.builtIn then
				row.check:Hide()
				row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
			else
				row.check:Show()
				row.check:SetChecked(true)
				row.name:SetPoint("LEFT", row.check, "RIGHT", 2, 0)
			end
			row.name:SetText(entry.name or ("item "..entry.id))
			row:Show()
			local itemID = entry.id
			local item = TyGearCreateFromItemID(itemID)
			if item and item.ContinueOnItemLoad then
				item:ContinueOnItemLoad(function()
					if row.itemID ~= itemID or not row:IsShown() then return end
					local icon = item.GetItemIcon and item:GetItemIcon()
					local name = item.GetItemName and item:GetItemName()
					if icon then row.icon:SetTexture(icon) end
					if name then row.name:SetText(name) end
				end)
			end
		end
		for index = #entries + 1, #rows do
			rows[index]:Hide()
		end
		emptyText:SetShown(#entries == 0)
		local height = #entries == 0 and 20 or (#entries * rowHeight)
		listContainer:SetHeight(height)
		builder.block = keptBlock
		builder:SetBlockContentHeight(height)
		layoutKeepPage()
	end

	listMenu:HookScript("OnShow", function()
		if listContainer.needsRefresh or not listContainer.builtOnce then
			TyGearRefreshKeepList()
		else
			layoutKeepPage()
		end
	end)
	TyGearRefreshKeepList()
end

--Forever Need List tab: add box near the top, then items TyGear should always NEED on
local function buildNeedListPage(listMenu)
	local needHelp = L["Items listed here are always rolled NEED when they appear as group loot, even if they are not gear upgrades. Useful for crafting uncommons you keep needing in a dungeon. Mounts, crafting patterns, trinkets, junk, and ignored items are still skipped."]
	local addItemsHelp = L["Item names or IDs separated by commas. Shift-click an item while this box has focus to add it, or assign \"Toggle hovered item on need list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."]

	local titleRow = CreateFrame("Frame", nil, listMenu)
	titleRow:SetPoint("TOPLEFT", 8, -8)
	titleRow:SetPoint("RIGHT", listMenu, "RIGHT", -8, 0)
	titleRow:SetHeight(22)
	local title = titleRow:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("LEFT", 0, 0)
	title:SetText(L["Need List"])
	local titleInfo = tyGearCreateInfoButton(titleRow, L["Need List"], needHelp)
	titleInfo:SetPoint("LEFT", title, "RIGHT", 8, 0)

	local builder = tyGearNewListSectionBuilder(listMenu, titleRow)
	builder:AddSection(L["Add items"], addItemsHelp)
	local editRow = CreateFrame("Frame", nil, listMenu)
	editRow:SetHeight(24)
	local editBox = CreateFrame("EditBox", "TyGearNeedListEditBox", editRow, "InputBoxTemplate")
	editBox:SetAutoFocus(false)
	editBox:SetHeight(20)
	editBox:SetPoint("LEFT", 4, 0)
	editBox:SetPoint("RIGHT", editRow, "RIGHT", -4, 0)
	builder:Add(editRow, 24, 0)
	local suppressEditBoxSave = false
	local function showNeedListText()
		suppressEditBoxSave = true
		editBox:SetText((TyGearDB and TyGearDB.NeedList) or "")
		editBox:SetCursorPosition(0)
		suppressEditBoxSave = false
	end
	local function saveNeedListText(text)
		if not TyGearDB then TyGearDB = {} end
		local previous = {}
		for _, itemID in ipairs(TyGearParseItemIDList(TyGearDB.NeedList or "")) do
			previous[itemID] = true
		end
		local parsed = TyGearParseItemIDList(text or "")
		local seen, newOnes, rest = {}, {}, {}
		for _, itemID in ipairs(parsed) do
			if not seen[itemID] then
				seen[itemID] = true
				if previous[itemID] then
					table.insert(rest, itemID)
				else
					table.insert(newOnes, itemID)
				end
			end
		end
		local ordered = {}
		for _, itemID in ipairs(newOnes) do
			table.insert(ordered, itemID)
		end
		for _, itemID in ipairs(rest) do
			table.insert(ordered, itemID)
		end
		TyGearDB.NeedList = table.concat(ordered, ", ")
		showNeedListText()
		if TyGearRefreshNeedList then TyGearRefreshNeedList() end
	end
	editBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	editBox:SetScript("OnEscapePressed", function(self)
		showNeedListText()
		self:ClearFocus()
	end)
	editBox:SetScript("OnEditFocusLost", function(self)
		if suppressEditBoxSave then return end
		saveNeedListText(self:GetText())
	end)
	editBox:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_NONE")
		GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
		GameTooltip:AddLine(L["Add items"], NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
		GameTooltip:AddLine(addItemsHelp, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
		GameTooltip:Show()
	end)
	editBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local function insertItemLink(text)
		if editBox:HasFocus() and text and string.find(text, "item:%d+") then
			editBox:Insert(" "..text)
		end
	end
	if ChatFrameUtil and ChatFrameUtil.InsertLink then
		hooksecurefunc(ChatFrameUtil, "InsertLink", insertItemLink)
	elseif ChatEdit_InsertLink then
		hooksecurefunc("ChatEdit_InsertLink", insertItemLink)
	end
	showNeedListText()

	local neededBlock = builder:AddSection(L["Needed items"])
	local listContainer = CreateFrame("Frame", "TyGearNeedListContainer", listMenu)
	listContainer:SetHeight(20)
	builder:Add(listContainer, 20, 0)

	local emptyText = listContainer:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	emptyText:SetPoint("TOPLEFT", 0, 0)
	emptyText:SetText(L["No items are on the need list."])

	local rows = {}
	local rowHeight = 28
	local rowSerial = 0

	local function acquireRow()
		rowSerial = rowSerial + 1
		local row = CreateFrame("Frame", nil, listContainer)
		row:SetSize(500, rowHeight)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(24, 24)
		row.icon:SetPoint("LEFT", 0, 0)
		row.check = CreateFrame("CheckButton", "TyGearNeedListRow"..rowSerial.."CheckButton", row, "InterfaceOptionsCheckButtonTemplate")
		row.check:SetPoint("LEFT", row.icon, "RIGHT", 2, 0)
		local templateText = _G[row.check:GetName().."Text"]
		if templateText then templateText:SetText("") end
		row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		row.name:SetPoint("LEFT", row.check, "RIGHT", 2, 0)
		row.name:SetPoint("RIGHT", row, "RIGHT", -4, 0)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.check:SetScript("OnClick", function(self)
			local itemID = self:GetParent().itemID
			local need = self:GetChecked() and true or false
			TyGearSetNeedListItem(itemID, need)
			if need then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			else
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
			end
		end)
		row.check:SetScript("OnEnter", function(self)
			local parent = self:GetParent()
			if not parent.itemID then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..parent.itemID)
			GameTooltip:AddLine(L["Uncheck to remove this item from the need list."], 1, 0.82, 0, true)
			GameTooltip:Show()
		end)
		row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:EnableMouse(true)
		row:SetScript("OnEnter", function(self)
			if not self.itemID then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..self.itemID)
			GameTooltip:AddLine(L["Uncheck to remove this item from the need list."], 1, 0.82, 0, true)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function()
			if row:IsMouseOver() then return end
			GameTooltip:Hide()
		end)
		tyGearAttachBlockRowHover(row, row.check)
		return row
	end

	local function collectEntries()
		local entries = {}
		--preserve saved order so newly added IDs stay near the top
		for _, itemID in ipairs(TyGearParseItemIDList((TyGearDB and TyGearDB.NeedList) or "")) do
			local icon = GetItemInfoInstant and select(5, GetItemInfoInstant(itemID))
			local name = GetItemInfo and GetItemInfo(itemID)
			table.insert(entries, { id = itemID, icon = icon, name = name or ("item "..itemID) })
		end
		return entries
	end

	local function layoutNeedPage()
		local top = listMenu:GetTop()
		local bottom = neededBlock:GetBottom()
		local height
		if top and bottom and top > bottom then
			height = (top - bottom) + 24
		else
			local count = #collectEntries()
			height = 220 + ((count == 0) and 20 or (count * rowHeight))
		end
		listMenu:SetHeight(height)
		local scrollFrame = listMenu:GetParent()
		if scrollFrame and scrollFrame.UpdateScrollChildRect then
			scrollFrame:UpdateScrollChildRect()
		end
	end

	function TyGearRefreshNeedList()
		if not listMenu:IsShown() and listContainer.builtOnce then
			listContainer.needsRefresh = true
			return
		end
		listContainer.builtOnce = true
		listContainer.needsRefresh = false
		if not editBox:HasFocus() then
			showNeedListText()
		end
		local entries = collectEntries()
		for index, entry in ipairs(entries) do
			local row = rows[index]
			if not row then
				row = acquireRow()
				rows[index] = row
			end
			row.itemID = entry.id
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", listContainer, "TOPLEFT", 0, -((index - 1) * rowHeight))
			row:SetPoint("TOPRIGHT", listContainer, "TOPRIGHT", 0, -((index - 1) * rowHeight))
			row.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			row.name:SetText(entry.name or ("item "..entry.id))
			row.check:SetChecked(true)
			row:Show()
			local itemID = entry.id
			local item = TyGearCreateFromItemID(itemID)
			if item and item.ContinueOnItemLoad then
				item:ContinueOnItemLoad(function()
					if row.itemID ~= itemID or not row:IsShown() then return end
					local icon = item.GetItemIcon and item:GetItemIcon()
					local name = item.GetItemName and item:GetItemName()
					if icon then row.icon:SetTexture(icon) end
					if name then row.name:SetText(name) end
				end)
			end
		end
		for index = #entries + 1, #rows do
			rows[index]:Hide()
		end
		emptyText:SetShown(#entries == 0)
		local height = #entries == 0 and 20 or (#entries * rowHeight)
		listContainer:SetHeight(height)
		builder.block = neededBlock
		builder:SetBlockContentHeight(height)
		layoutNeedPage()
	end

	listMenu:HookScript("OnShow", function()
		if listContainer.needsRefresh or not listContainer.builtOnce then
			TyGearRefreshNeedList()
		else
			layoutNeedPage()
		end
	end)
	TyGearRefreshNeedList()
end

--Forever Greed List tab: add box near the top, then items TyGear should always GREED on
local function buildGreedListPage(listMenu)
	local greedHelp = L["Items listed here are always rolled GREED when they appear as group loot, even if TyGear would otherwise NEED them as upgrades. Useful when you want a drop for the auction house or an alt instead of needing it. Mounts, crafting patterns, trinkets, junk, and ignored items are still skipped. The Need List wins if an item is on both lists."]
	local addItemsHelp = L["Item names or IDs separated by commas. Shift-click an item while this box has focus to add it, or assign \"Toggle hovered item on greed list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."]

	local titleRow = CreateFrame("Frame", nil, listMenu)
	titleRow:SetPoint("TOPLEFT", 8, -8)
	titleRow:SetPoint("RIGHT", listMenu, "RIGHT", -8, 0)
	titleRow:SetHeight(22)
	local title = titleRow:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("LEFT", 0, 0)
	title:SetText(L["Greed List"])
	local titleInfo = tyGearCreateInfoButton(titleRow, L["Greed List"], greedHelp)
	titleInfo:SetPoint("LEFT", title, "RIGHT", 8, 0)

	local builder = tyGearNewListSectionBuilder(listMenu, titleRow)
	builder:AddSection(L["Add items"], addItemsHelp)
	local editRow = CreateFrame("Frame", nil, listMenu)
	editRow:SetHeight(24)
	local editBox = CreateFrame("EditBox", "TyGearGreedListEditBox", editRow, "InputBoxTemplate")
	editBox:SetAutoFocus(false)
	editBox:SetHeight(20)
	editBox:SetPoint("LEFT", 4, 0)
	editBox:SetPoint("RIGHT", editRow, "RIGHT", -4, 0)
	builder:Add(editRow, 24, 0)
	local suppressEditBoxSave = false
	local function showGreedListText()
		suppressEditBoxSave = true
		editBox:SetText((TyGearDB and TyGearDB.GreedList) or "")
		editBox:SetCursorPosition(0)
		suppressEditBoxSave = false
	end
	local function saveGreedListText(text)
		if not TyGearDB then TyGearDB = {} end
		local previous = {}
		for _, itemID in ipairs(TyGearParseItemIDList(TyGearDB.GreedList or "")) do
			previous[itemID] = true
		end
		local parsed = TyGearParseItemIDList(text or "")
		local seen, newOnes, rest = {}, {}, {}
		for _, itemID in ipairs(parsed) do
			if not seen[itemID] then
				seen[itemID] = true
				if previous[itemID] then
					table.insert(rest, itemID)
				else
					table.insert(newOnes, itemID)
				end
			end
		end
		local ordered = {}
		for _, itemID in ipairs(newOnes) do
			table.insert(ordered, itemID)
		end
		for _, itemID in ipairs(rest) do
			table.insert(ordered, itemID)
		end
		TyGearDB.GreedList = table.concat(ordered, ", ")
		showGreedListText()
		if TyGearRefreshGreedList then TyGearRefreshGreedList() end
	end
	editBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	editBox:SetScript("OnEscapePressed", function(self)
		showGreedListText()
		self:ClearFocus()
	end)
	editBox:SetScript("OnEditFocusLost", function(self)
		if suppressEditBoxSave then return end
		saveGreedListText(self:GetText())
	end)
	editBox:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_NONE")
		GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
		GameTooltip:AddLine(L["Add items"], NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
		GameTooltip:AddLine(addItemsHelp, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
		GameTooltip:Show()
	end)
	editBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local function insertItemLink(text)
		if editBox:HasFocus() and text and string.find(text, "item:%d+") then
			editBox:Insert(" "..text)
		end
	end
	if ChatFrameUtil and ChatFrameUtil.InsertLink then
		hooksecurefunc(ChatFrameUtil, "InsertLink", insertItemLink)
	elseif ChatEdit_InsertLink then
		hooksecurefunc("ChatEdit_InsertLink", insertItemLink)
	end
	showGreedListText()

	local greededBlock = builder:AddSection(L["Greeded items"])
	local listContainer = CreateFrame("Frame", "TyGearGreedListContainer", listMenu)
	listContainer:SetHeight(20)
	builder:Add(listContainer, 20, 0)

	local emptyText = listContainer:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	emptyText:SetPoint("TOPLEFT", 0, 0)
	emptyText:SetText(L["No items are on the greed list."])

	local rows = {}
	local rowHeight = 28
	local rowSerial = 0

	local function acquireRow()
		rowSerial = rowSerial + 1
		local row = CreateFrame("Frame", nil, listContainer)
		row:SetSize(500, rowHeight)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(24, 24)
		row.icon:SetPoint("LEFT", 0, 0)
		row.check = CreateFrame("CheckButton", "TyGearGreedListRow"..rowSerial.."CheckButton", row, "InterfaceOptionsCheckButtonTemplate")
		row.check:SetPoint("LEFT", row.icon, "RIGHT", 2, 0)
		local templateText = _G[row.check:GetName().."Text"]
		if templateText then templateText:SetText("") end
		row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		row.name:SetPoint("LEFT", row.check, "RIGHT", 2, 0)
		row.name:SetPoint("RIGHT", row, "RIGHT", -4, 0)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.check:SetScript("OnClick", function(self)
			local itemID = self:GetParent().itemID
			local greed = self:GetChecked() and true or false
			TyGearSetGreedListItem(itemID, greed)
			if greed then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			else
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
			end
		end)
		row.check:SetScript("OnEnter", function(self)
			local parent = self:GetParent()
			if not parent.itemID then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..parent.itemID)
			GameTooltip:AddLine(L["Uncheck to remove this item from the greed list."], 1, 0.82, 0, true)
			GameTooltip:Show()
		end)
		row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:EnableMouse(true)
		row:SetScript("OnEnter", function(self)
			if not self.itemID then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..self.itemID)
			GameTooltip:AddLine(L["Uncheck to remove this item from the greed list."], 1, 0.82, 0, true)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function()
			if row:IsMouseOver() then return end
			GameTooltip:Hide()
		end)
		tyGearAttachBlockRowHover(row, row.check)
		return row
	end

	local function collectEntries()
		local entries = {}
		--preserve saved order so newly added IDs stay near the top
		for _, itemID in ipairs(TyGearParseItemIDList((TyGearDB and TyGearDB.GreedList) or "")) do
			local icon = GetItemInfoInstant and select(5, GetItemInfoInstant(itemID))
			local name = GetItemInfo and GetItemInfo(itemID)
			table.insert(entries, { id = itemID, icon = icon, name = name or ("item "..itemID) })
		end
		return entries
	end

	local function layoutGreedPage()
		local top = listMenu:GetTop()
		local bottom = greededBlock:GetBottom()
		local height
		if top and bottom and top > bottom then
			height = (top - bottom) + 24
		else
			local count = #collectEntries()
			height = 220 + ((count == 0) and 20 or (count * rowHeight))
		end
		listMenu:SetHeight(height)
		local scrollFrame = listMenu:GetParent()
		if scrollFrame and scrollFrame.UpdateScrollChildRect then
			scrollFrame:UpdateScrollChildRect()
		end
	end

	function TyGearRefreshGreedList()
		if not listMenu:IsShown() and listContainer.builtOnce then
			listContainer.needsRefresh = true
			return
		end
		listContainer.builtOnce = true
		listContainer.needsRefresh = false
		if not editBox:HasFocus() then
			showGreedListText()
		end
		local entries = collectEntries()
		for index, entry in ipairs(entries) do
			local row = rows[index]
			if not row then
				row = acquireRow()
				rows[index] = row
			end
			row.itemID = entry.id
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", listContainer, "TOPLEFT", 0, -((index - 1) * rowHeight))
			row:SetPoint("TOPRIGHT", listContainer, "TOPRIGHT", 0, -((index - 1) * rowHeight))
			row.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			row.name:SetText(entry.name or ("item "..entry.id))
			row.check:SetChecked(true)
			row:Show()
			local itemID = entry.id
			local item = TyGearCreateFromItemID(itemID)
			if item and item.ContinueOnItemLoad then
				item:ContinueOnItemLoad(function()
					if row.itemID ~= itemID or not row:IsShown() then return end
					local icon = item.GetItemIcon and item:GetItemIcon()
					local name = item.GetItemName and item:GetItemName()
					if icon then row.icon:SetTexture(icon) end
					if name then row.name:SetText(name) end
				end)
			end
		end
		for index = #entries + 1, #rows do
			rows[index]:Hide()
		end
		emptyText:SetShown(#entries == 0)
		local height = #entries == 0 and 20 or (#entries * rowHeight)
		listContainer:SetHeight(height)
		builder.block = greededBlock
		builder:SetBlockContentHeight(height)
		layoutGreedPage()
	end

	listMenu:HookScript("OnShow", function()
		if listContainer.needsRefresh or not listContainer.builtOnce then
			TyGearRefreshGreedList()
		else
			layoutGreedPage()
		end
	end)
	TyGearRefreshGreedList()
end

-- Roll Sanity Check: sample drops and what TyGear would roll, from current settings.
function TyGearBuildRollSanityCheckPage(listMenu)
	local help = L["Sample drops from dungeon bosses and raid bosses, and what TyGear would roll on each one with your current settings. Outcomes follow the Loot rolling options, Need List, Greed List, Ignored List, and soul-bind rarity gates. Upgrade checks use the gear you are wearing now."]
	local rowHeight = 40
	local sections = {
		{ key = "dungeon", title = L["Dungeon Bosses"], pool = "dungeon" },
		{ key = "raid", title = L["Raid Bosses"], pool = "raid" },
	}

	local titleRow = CreateFrame("Frame", nil, listMenu)
	titleRow:SetPoint("TOPLEFT", 8, -8)
	titleRow:SetPoint("RIGHT", listMenu, "RIGHT", -8, 0)
	titleRow:SetHeight(22)
	local title = titleRow:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("LEFT", 0, 0)
	title:SetText(L["Roll Sanity Check"])
	local titleInfo = tyGearCreateInfoButton(titleRow, L["Roll Sanity Check"], help)
	titleInfo:SetPoint("LEFT", title, "RIGHT", 8, 0)

	local note = listMenu:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	note:SetPoint("TOPLEFT", titleRow, "BOTTOMLEFT", 0, -8)
	note:SetPoint("RIGHT", listMenu, "RIGHT", -8, 0)
	note:SetJustifyH("LEFT")
	if note.SetWordWrap then note:SetWordWrap(true) end
	note:SetText(TyGearColorize(help))
	listMenu.rollSanityNote = note

	local buttonRow = CreateFrame("Frame", nil, listMenu)
	buttonRow:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -10)
	buttonRow:SetPoint("RIGHT", listMenu, "RIGHT", -8, 0)
	buttonRow:SetHeight(30)
	local refreshButton = CreateFrame("Button", "TyGearRollSanityRefreshButton", buttonRow, "UIPanelButtonTemplate")
	refreshButton:SetPoint("RIGHT", 0, 0)
	refreshButton:SetHeight(26)
	refreshButton:SetText(L["Pick New Drops"])
	local refreshText = refreshButton.GetFontString and refreshButton:GetFontString()
	local refreshWidth = refreshText and refreshText:GetStringWidth() or 0
	if not refreshWidth or refreshWidth < 8 then
		refreshWidth = #L["Pick New Drops"] * 7
	end
	refreshButton:SetWidth(math.max(140, refreshWidth + 28))
	refreshButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(L["Pick New Drops"], 1, 0.82, 0)
		GameTooltip:AddLine(L["Draws a fresh set of sample drops for each kind of kill."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	refreshButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

	local builder = tyGearNewListSectionBuilder(listMenu, buttonRow)
	local sectionBlocks = {}
	local drawn = nil

	local function itemIsKnown(itemID)
		if not GetItemInfoInstant then return true end
		return GetItemInfoInstant(itemID) ~= nil
	end

	local function knownPool(pool)
		local out = {}
		for i = 1, #(pool or {}) do
			if itemIsKnown(pool[i]) then
				out[#out + 1] = pool[i]
			end
		end
		return out
	end

	local function drawDrops()
		drawn = {}
		local pools = TyGearRollSanityPools or {}
		for _, section in ipairs(sections) do
			drawn[section.key] = TyGearRollSanityDrawFrom(knownPool(pools[section.pool]))
		end
	end

	local outcomeGap = 8

	-- Reason text stops before the outcome column. Outcomes stay right-aligned
	-- and share the reason's vertical center, inside the row.
	local function fontWidth(fontString)
		local width = fontString.GetStringWidth and fontString:GetStringWidth() or 0
		if width and width > 1 then return width end
		local text = fontString.GetText and fontString:GetText() or ""
		if type(text) ~= "string" then return 0 end
		text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		return #text * 6
	end

	local function layoutRollSanityRow(row)
		if not row or not row.outcome or not row.why or row.layingOut then return end
		row.layingOut = true
		local rowWidth = row.GetWidth and row:GetWidth() or 0
		local outcomeWidth = fontWidth(row.outcome)
		local tagsText = row.tags and row.tags.GetText and row.tags:GetText() or ""
		local tagsWidth = 0
		if type(tagsText) == "string" and tagsText ~= "" then
			tagsWidth = fontWidth(row.tags)
		end

		row.outcome:ClearAllPoints()
		row.outcome:SetJustifyH("RIGHT")
		row.outcome:SetJustifyV("MIDDLE")
		row.outcome:SetWordWrap(false)
		row.outcome:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 4)

		row.why:ClearAllPoints()
		row.why:SetJustifyH("RIGHT")
		row.why:SetJustifyV("MIDDLE")
		row.why:SetWordWrap(false)
		local tagsReserve = (tagsWidth > 0) and (tagsWidth + outcomeGap) or 0
		if rowWidth > 1 then
			local reasonWidth = rowWidth - (32 + outcomeGap) - tagsReserve - outcomeGap - math.max(outcomeWidth, 1)
			if reasonWidth < 1 then reasonWidth = 1 end
			row.why:SetWidth(reasonWidth)
			local nameWidth = rowWidth - 32 - outcomeGap - 4
			if nameWidth < 1 then nameWidth = 1 end
			row.name:SetWidth(nameWidth)
		end
		row.why:SetPoint("RIGHT", row.outcome, "LEFT", -outcomeGap, 0)

		row.tags:ClearAllPoints()
		row.tags:SetJustifyH("LEFT")
		row.tags:SetJustifyV("MIDDLE")
		row.tags:SetWordWrap(false)
		if tagsWidth > 0 then
			row.tags:SetPoint("RIGHT", row.why, "LEFT", -outcomeGap, 0)
		end
		row.layingOut = false
	end

	local function acquireRow(parent, rows, index)
		local row = rows[index]
		if row then return row end
		row = CreateFrame("Frame", nil, parent)
		row:SetHeight(rowHeight)
		row:EnableMouse(true)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(32, 32)
		row.icon:SetPoint("LEFT", 0, 0)
		row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 2)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.outcome = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		row.outcome:SetJustifyH("RIGHT")
		row.outcome:SetJustifyV("MIDDLE")
		row.outcome:SetWordWrap(false)
		row.outcome:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 4)
		row.tags = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
		row.tags:SetJustifyH("LEFT")
		row.tags:SetJustifyV("MIDDLE")
		row.tags:SetWordWrap(false)
		row.why = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
		row.why:SetJustifyH("RIGHT")
		row.why:SetJustifyV("MIDDLE")
		row.why:SetWordWrap(false)
		row.why:SetPoint("RIGHT", row.outcome, "LEFT", -outcomeGap, 0)
		row:SetScript("OnSizeChanged", function(self)
			layoutRollSanityRow(self)
		end)
		row:SetScript("OnEnter", function(self)
			if not self.itemID then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("item:"..self.itemID)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		rows[index] = row
		return row
	end

	local function fillRow(row, itemID)
		row.itemID = itemID
		row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
		row.name:SetText("item "..itemID)
		row.outcome:SetText("")
		row.tags:SetText("")
		row.why:SetText("")
		row:Show()
		local function applyInfo(info, icon, name)
			if row.itemID ~= itemID or not row:IsShown() then return end
			if icon then row.icon:SetTexture(icon) end
			if name then row.name:SetText(name) end
			if info then
				local result = TyGearPreviewRollDecision(info)
				row.outcome:SetText(TyGearRollSanityOutcomeText(result))
				row.tags:SetText(TyGearRollSanityBindLabel(info))
				row.why:SetText(TyGearRollSanityReasonText(result))
			end
			layoutRollSanityRow(row)
		end
		local name, _, _, _, _, _, _, _, _, icon = GetItemInfo and GetItemInfo(itemID)
		local link = name and select(2, GetItemInfo(itemID))
		if type(link) ~= "string" or link == "" then
			link = "item:"..tostring(itemID)
		end
		if name and TyGearReadItemInfo then
			applyInfo(TyGearReadItemInfo(nil, nil, nil, nil, link), icon, name)
		elseif name then
			applyInfo(nil, icon, name)
		end
		local item = TyGearCreateFromItemID(itemID)
		if item and item.ContinueOnItemLoad then
			item:ContinueOnItemLoad(function()
				if row.itemID ~= itemID or not row:IsShown() then return end
				local loadedName = item.GetItemName and item:GetItemName()
				local loadedIcon = item.GetItemIcon and item:GetItemIcon()
				local loadedLink = item.GetItemLink and item:GetItemLink()
				if type(loadedLink) ~= "string" or loadedLink == "" then
					loadedLink = "item:"..tostring(itemID)
				end
				local info = TyGearReadItemInfo and TyGearReadItemInfo(nil, nil, nil, nil, loadedLink)
				applyInfo(info, loadedIcon, loadedName)
			end)
		end
		layoutRollSanityRow(row)
	end

	function TyGearRefreshRollSanityCheck(redraw)
		if not listMenu:IsShown() and listMenu.builtOnce and (not redraw) then
			listMenu.needsRefresh = true
			return
		end
		listMenu.builtOnce = true
		listMenu.needsRefresh = false
		if (not drawn) or redraw then
			drawDrops()
		end
		local lastBottom = buttonRow
		for _, section in ipairs(sections) do
			local block = sectionBlocks[section.key]
			if not block then
				block = {}
				block.frame, block.header = builder:AddSection(section.title)
				block.container = CreateFrame("Frame", nil, block.frame)
				builder:Add(block.container, 20)
				block.rows = {}
				block.empty = block.container:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
				block.empty:SetPoint("TOPLEFT", 0, 0)
				block.empty:SetText(L["No sample drops available."])
				sectionBlocks[section.key] = block
			end
			local picks = drawn[section.key] or {}
			for index, itemID in ipairs(picks) do
				local row = acquireRow(block.container, block.rows, index)
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", block.container, "TOPLEFT", 0, -((index - 1) * rowHeight))
				row:SetPoint("TOPRIGHT", block.container, "TOPRIGHT", 0, -((index - 1) * rowHeight))
				fillRow(row, itemID)
			end
			for index = #picks + 1, #block.rows do
				block.rows[index]:Hide()
			end
			block.empty:SetShown(#picks == 0)
			local height = #picks == 0 and 20 or (#picks * rowHeight)
			block.container:SetHeight(height)
			builder.block = block.frame
			builder:SetBlockContentHeight(height)
			lastBottom = block.frame
		end
		local top = listMenu:GetTop()
		local bottom = lastBottom and lastBottom.GetBottom and lastBottom:GetBottom()
		local height
		if top and bottom and top > bottom then
			height = (top - bottom) + 24
		else
			height = 220 + (#sections * (40 + TyGearRollSanityDrawCount * rowHeight))
		end
		listMenu:SetHeight(height)
		local scrollFrame = listMenu:GetParent()
		if scrollFrame and scrollFrame.UpdateScrollChildRect then
			scrollFrame:UpdateScrollChildRect()
		end
	end

	refreshButton:SetScript("OnClick", function()
		TyGearRefreshRollSanityCheck(true)
	end)
	listMenu:HookScript("OnShow", function()
		if listMenu.needsRefresh or not listMenu.builtOnce then
			TyGearRefreshRollSanityCheck()
		else
			TyGearRefreshRollSanityCheck(false)
		end
	end)
	TyGearRefreshRollSanityCheck()
end

-- tygear-version-label:begin
--Calendar date from a packager timestamp, or from an already-written YYYY-MM-DD.
--formatDate is WoW's date(); it turns a POSIX time into the player's local calendar.
function TyGearUpdatedDate(timestamp, formatDate)
	if type(timestamp) == "string" then
		timestamp = timestamp:match("^%s*(.-)%s*$")
		if timestamp == "" or timestamp == "@project-timestamp@" or timestamp == "@project-date-iso@" then
			return nil
		end
		local year, month, day = timestamp:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
		if year then
			year, month, day = tonumber(year), tonumber(month), tonumber(day)
			if month < 1 or month > 12 or day < 1 or day > 31 then return nil end
			return string.format("%04d-%02d-%02d", year, month, day)
		end
	end
	local seconds = tonumber(timestamp)
	if not seconds or seconds <= 0 then return nil end
	if type(formatDate) ~= "function" then return nil end
	local parts = formatDate("*t", seconds)
	if type(parts) ~= "table" or type(parts.year) ~= "number" or type(parts.month) ~= "number" or type(parts.day) ~= "number" then
		return nil
	end
	if parts.month < 1 or parts.month > 12 or parts.day < 1 or parts.day > 31 then
		return nil
	end
	return string.format("%04d-%02d-%02d", parts.year, parts.month, parts.day)
end

--Month-day-year for the settings header, from a YYYY-MM-DD calendar date.
function TyGearMonthDayYear(iso)
	if type(iso) ~= "string" then return nil end
	local year, month, day = iso:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
	if not year then return nil end
	return month.."-"..day.."-"..year
end

--Settings header, same shape as TooltipReclaimer: "Version <tag>  |  <date>".
--A source checkout has no packager timestamp, so sourceUpdated is that date.
function TyGearVersionHeader(version, timestamp, formatDate, sourceUpdated)
	local label
	if type(version) == "string" then
		version = version:match("^%s*(.-)%s*$")
	end
	if type(version) ~= "string" or version == "" or version == "@project-version@" then
		label = "dev"
	else
		label = version
	end
	if type(timestamp) == "string" then
		timestamp = timestamp:match("^%s*(.-)%s*$")
	end
	local updated = TyGearUpdatedDate(timestamp, formatDate) or TyGearUpdatedDate(sourceUpdated, formatDate)
	local shown = TyGearMonthDayYear(updated)
	if not shown then
		return "Version "..label
	end
	return "Version "..label.."  |  "..shown
end
-- tygear-version-label:end

--TOC Version and X-TyGear-Updated. The packager fills both on a release.
--Source checkouts keep the tokens, so the header uses the stamped commit date.
local function TyGearAddonVersionLabel()
	local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	local version, updated
	if type(getMetadata) == "function" then
		version = getMetadata("TyGear", "Version")
		updated = getMetadata("TyGear", "X-TyGear-Updated")
	end
	return TyGearVersionHeader(version, updated, date, "2026-12-30") -- tygear-source-updated
end

local function optionsSetup(optionsMenu)
	local i = 0
	local frame = {}
	local versionText = optionsMenu:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	versionText:SetPoint("TOPRIGHT", -8, -12)
	versionText:SetJustifyH("RIGHT")
	versionText:SetWordWrap(false)
	versionText:SetTextColor(0.62, 0.62, 0.62)
	versionText:SetText(TyGearAddonVersionLabel())
	frame[i] = optionsMenu:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	frame[i]:SetPoint("TOPLEFT", 8, -8)
	frame[i]:SetPoint("RIGHT", versionText, "LEFT", -12, 0)
	frame[i]:SetJustifyH("LEFT")
	frame[i]:SetWordWrap(false)
	frame[i]:SetText("TyGear")
	i = i + 1
	frame[i] = optionsMenu:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	frame[i]:SetPoint("TOPLEFT", 8, -28)
	frame[i]:SetJustifyH("LEFT")
	frame[i]:SetText(L["Fork of AutoGear by Synthetikaryote and BujuArena."])
	local optionsPage = newOptionsPage(optionsMenu)
	TyGearOptionsPage = optionsPage
	--keep each former tab's options together, in the order those tabs first appear
	local tabOrder, buckets = {}, {}
	for _, option in ipairs(TyGearOptions) do
		local tab = option["tab"] or L["Other"]
		if not buckets[tab] then
			buckets[tab] = {}
			table.insert(tabOrder, tab)
		end
		table.insert(buckets[tab], option)
	end
	local tabRank = {
		[L["Evaluation"]] = 1,
		[L["Loot"]] = 2,
		[L["Tooltips"]] = 3,
		[L["Vendor"]] = 4,
		[L["Chat"]] = 5,
	}
	table.sort(tabOrder, function(a, b)
		local rankA, rankB = tabRank[a] or 50, tabRank[b] or 50
		if rankA ~= rankB then return rankA < rankB end
		return tostring(a) < tostring(b)
	end)
	local orderedOptions = {}
	for _, tab in ipairs(tabOrder) do
		for _, option in ipairs(buckets[tab]) do
			table.insert(orderedOptions, option)
		end
	end
	TyGearOptions = orderedOptions

	--Scan Bags sits above Evaluation so it is not buried under options and does not indent later rows
	optionsPage:AddScanButton()

	local function addOptionsNote(page, text)
		local holder = CreateFrame("Frame", nil, page)
		local font = holder:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
		font:SetPoint("TOPLEFT", 4, -2)
		font:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -4, -2)
		font:SetJustifyH("LEFT")
		if font.SetWordWrap then font:SetWordWrap(true) end
		font:SetText(TyGearColorize(text))
		local height = font:GetStringHeight()
		local estimate = math.ceil(math.max(#text, 1) / 80) * 14
		if not height or height < estimate then height = estimate end
		holder:SetHeight(height + 8)
		optionsPage:AddBlockRow(holder)
		return holder
	end

	local function addItemIDEditBox(page, optionName, label, description, editBoxPostHook)
		local editRow = CreateFrame("Frame", nil, page)
		editRow:SetSize(500, 24)
		local labelText = editRow:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		labelText:SetPoint("LEFT", 4, 0)
		labelText:SetText(TyGearColorize(label))
		local editBox = CreateFrame("EditBox", "TyGear"..optionName.."EditBox", editRow, "InputBoxTemplate")
		editBox:SetAutoFocus(false)
		editBox:SetSize(280, 20)
		editBox:SetPoint("RIGHT", editRow, "RIGHT", -4, 0)
		local function showSavedText()
			editBox:SetText(TyGearSettingsTable(optionName)[optionName] or "")
			editBox:SetCursorPosition(0)
		end
		showSavedText()
		editBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
		editBox:SetScript("OnEscapePressed", function(self)
			showSavedText()
			self:ClearFocus()
		end)
		editBox:SetScript("OnEditFocusLost", function(self)
			TyGearSettingsTable(optionName)[optionName] = table.concat(TyGearParseItemIDList(self:GetText()), ", ")
			showSavedText()
			if editBoxPostHook then editBoxPostHook() end
		end)
		editBox:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_NONE")
			GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
			GameTooltip:AddLine(TyGearColorize(label), NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
			GameTooltip:AddLine(TyGearColorize(description), HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
			local itemIDs = TyGearParseItemIDList(TyGearSettingsTable(optionName)[optionName] or "")
			if #itemIDs > 0 then
				GameTooltip:AddLine(" ")
				for _, itemID in ipairs(itemIDs) do
					--the item's link is nil until the client has cached the item
					GameTooltip:AddDoubleLine((select(2, GetItemInfo(itemID))) or ("item "..itemID), itemID)
				end
			end
			GameTooltip:Show()
		end)
		editBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
		optionsPage:EnableWheel(editBox)
		local function insertItemLink(text)
			if editBox:HasFocus() and text and string.find(text, "item:%d+") then
				editBox:Insert(text)
			end
		end
		if ChatFrameUtil and ChatFrameUtil.InsertLink then
			hooksecurefunc(ChatFrameUtil, "InsertLink", insertItemLink)
		elseif ChatEdit_InsertLink then
			hooksecurefunc("ChatEdit_InsertLink", insertItemLink)
		end
		optionsPage:AddBlockRow(editRow, 4)
		return editBox
	end

	local function addActiveSpecCallout(page)
		local holder = CreateFrame("Frame", nil, page)
		holder:SetSize(500, 24)
		local font = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		font:SetPoint("LEFT", 4, 0)
		font:SetPoint("RIGHT", -4, 0)
		font:SetJustifyH("LEFT")
		font:SetWordWrap(false)
		font:SetText(TyGearActiveSpecializationLine())
		TyGearActiveSpecCallout = font
		holder:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_NONE")
			GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
			GameTooltip:AddLine(L["Active specialization"], NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
			GameTooltip:AddLine(L["The talent tree with the most points. TyGear uses this unless Override specialization is on. With no points spent, this is None, the general profile."], HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
			GameTooltip:Show()
		end)
		holder:SetScript("OnLeave", function() GameTooltip:Hide() end)
		holder:EnableMouse(true)
		optionsPage:EnableWheel(holder)
		optionsPage:AddBlockRow(holder, 2)
	end

	local function beginListedOption(v)
		local page = optionsPage:BeginOption(v["tab"] or L["Other"], v["section"])
		if (v["tab"] or L["Other"]) == L["Evaluation"] and not optionsPage.activeSpecShown then
			optionsPage.activeSpecShown = true
			addActiveSpecCallout(page)
		end
		return page
	end

	--loop through options table to build our options menu programmatically
	for _, v in ipairs(TyGearOptions) do (function()
		if ((not v["option"]) and (not v["bindingGrid"])) or ((v["shouldUse"] ~= nil) and (v["shouldUse"] == false)) then return end
		--manual iterator to be able to start from 0 and add another one outside the loop
		i = i + 1

		--standalone item-ID lists get a labeled section row, not a checkbox with a mystery box beside it
		if v["editBox"] then
			local page = beginListedOption(v)
			if v["description"] then
				addOptionsNote(page, v["description"])
			end
			frame[i] = addItemIDEditBox(page, v["option"], v["label"], v["description"] or "", v["editBoxPostHook"])
			return
		end

		--standalone string dropdown (flat label/value list), e.g. MythicSim vs Pawn
		if v["dropdown"] and v["options"] then
			local page = beginListedOption(v)
			local row = CreateFrame("Frame", nil, page)
			row:SetSize(500, 28)
			local coloredLabel = TyGearColorize(v["label"])
			local coloredDescription = v["description"] and TyGearColorize(v["description"]) or nil
			local labelText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
			labelText:SetPoint("LEFT", 4, 0)
			labelText:SetJustifyH("LEFT")
			labelText:SetWordWrap(false)
			labelText:SetText(coloredLabel)
			local width = v["dropdownWidth"] or 220
			local dropDown
			local function dropdownOptions()
				if type(v["options"]) == "function" then
					return v["options"]()
				end
				return v["options"]
			end
			local function labelForValue(value)
				for _, entry in ipairs(dropdownOptions()) do
					if entry["value"] == value then
						return entry["label"]
					end
				end
				return value
			end
			local function entryIsDisabled(entry)
				return entry and entry["disabled"] and true or false
			end
			if useModernDropdowns then
				dropDown = CreateFrame("DropdownButton", "TyGear"..v["option"].."Dropdown", row, "WowStyle1DropdownTemplate")
				dropDown:SetPoint("RIGHT", row, "RIGHT", -2, 0)
				dropDown:SetWidth(width)
			else
				dropDown = CreateFrame("FRAME", "TyGear"..v["option"].."Dropdown", row, "UIDropDownMenuTemplate")
				dropDown:SetPoint("RIGHT", row, "RIGHT", 16, 0)
				UIDropDownMenu_SetWidth(dropDown, width)
			end
			local info
			if coloredDescription and coloredDescription ~= "" then
				info = tyGearCreateInfoButton(row, coloredLabel, coloredDescription)
				info:SetPoint("RIGHT", dropDown, "LEFT", -6, 0)
				labelText:SetPoint("RIGHT", info, "LEFT", -8, 0)
			else
				labelText:SetPoint("RIGHT", dropDown, "LEFT", -12, 0)
			end
			local function measureDropdownRow()
				local titleH = labelText:GetStringHeight() or 14
				row:SetHeight(math.max(titleH + 10, 28))
			end
			row.tyGearMeasure = measureDropdownRow
			row.title = labelText
			row.infoButton = info
			measureDropdownRow()
			tyGearAttachBlockRowHover(row, dropDown, info)
			local function isLootRollModeOption()
				return v["option"] == "GreenRollMode"
					or v["option"] == "BoEBlueRollMode"
					or v["option"] == "BoEEpicRollMode"
			end
			local function isWhiteGearSellModeOption()
				return v["option"] == "WhiteGearSellMode"
			end
			local function currentDropdownValue()
				local value = TyGearSettingsTable(v["option"])[v["option"]]
				if isLootRollModeOption() then
					return TyGearNormalizeBoERollMode(value)
				end
				if isWhiteGearSellModeOption() then
					return TyGearNormalizeWhiteGearSellMode(value)
				end
				return value
			end
			local function valueIsSelected(value)
				if isLootRollModeOption() then
					return TyGearBoERollModeIsSelected(currentDropdownValue(), value)
				end
				if isWhiteGearSellModeOption() then
					return TyGearWhiteGearSellModeIsSelected(currentDropdownValue(), value)
				end
				return currentDropdownValue() == value
			end
			setDropdownText(dropDown, labelForValue(currentDropdownValue()))
			dropDown.SetValue = function(self, value)
				for _, entry in ipairs(dropdownOptions()) do
					if entry["value"] == value and entryIsDisabled(entry) then
						return
					end
				end
				if isLootRollModeOption() then
					value = TyGearNormalizeBoERollMode(value)
				elseif isWhiteGearSellModeOption() then
					value = TyGearNormalizeWhiteGearSellMode(value)
				end
				TyGearSettingsTable(v["option"])[v["option"]] = value
				setDropdownText(self, labelForValue(value))
				closeDropdownMenu(self)
			end
			if v["dropdownPostHook"] then
				hooksecurefunc(dropDown, "SetValue", v["dropdownPostHook"])
			end
			if useModernDropdowns then
				dropDown:SetupMenu(function(dropdown, rootDescription)
					for _, entry in ipairs(dropdownOptions()) do
						local radio = rootDescription:CreateRadio(TyGearColorize(entry["label"]), function()
							return valueIsSelected(entry["value"])
						end, function()
							if entryIsDisabled(entry) then return end
							dropdown:SetValue(entry["value"])
						end)
						if entryIsDisabled(entry) and radio and radio.SetEnabled then
							radio:SetEnabled(false)
						end
					end
				end)
			else
				UIDropDownMenu_Initialize(dropDown, function(self)
					local info = UIDropDownMenu_CreateInfo()
					info.func = function(_, arg1)
						dropDown:SetValue(arg1)
					end
					for _, entry in ipairs(dropdownOptions()) do
						info.text = TyGearColorize(entry["label"])
						info.arg1 = entry["value"]
						info.checked = valueIsSelected(entry["value"])
						info.disabled = entryIsDisabled(entry)
						UIDropDownMenu_AddButton(info)
					end
				end)
			end
			optionsPage:EnableWheel(dropDown)
			if dropDown.HookScript and not dropDown.tyGearWheelShowHook then
				dropDown.tyGearWheelShowHook = true
				dropDown:HookScript("OnShow", function(self)
					optionsPage:EnableWheel(self)
				end)
			end
			frame[i] = row
			optionsPage:AddBlockRow(frame[i])
			if v["option"] == "GreenRollMode" or v["option"] == "BoEBlueRollMode" or v["option"] == "BoEEpicRollMode" then
				_G["TyGearToggle"..v["option"]] = function(force)
					local lowered = type(force) == "string" and string.lower(force) or nil
					local mode
					if force == false or lowered == "off" or lowered == "noroll" or lowered == "manual" or lowered == "dont" or lowered == "don't" then
						mode = TyGearBoERollModeOff
					elseif force == true or lowered == "need" or lowered == "alwaysneed" or lowered == "always" then
						mode = TyGearBoERollModeNeed
					elseif lowered == "evaluate" or lowered == "upgrade" or lowered == "greed" then
						mode = TyGearBoERollModeEvaluate
					else
						local current = TyGearNormalizeBoERollMode(TyGearSettingsTable(v["option"])[v["option"]])
						local order = { TyGearBoERollModeEvaluate, TyGearBoERollModeNeed, TyGearBoERollModeOff }
						mode = order[1]
						for i, candidate in ipairs(order) do
							if candidate == current then
								mode = order[(i % #order) + 1]
								break
							end
						end
					end
					dropDown:SetValue(mode)
					TyGearPrint("TyGear: "..v["label"].." is now "..TyGearBoERollModeLabel(mode)..".", 0)
				end
				if v["cliCommands"] then
					hooksecurefunc(SlashCmdList, "TyGear", function(msg, ...)
						local command = nil
						local force = nil
						for _, w in ipairs(v["cliCommands"]) do
							if param1 == w then
								command = v["option"]
								shouldPrintHelp = false
								force = param2
								break
							end
						end
						if command then _G["TyGearToggle"..command](force) end
					end)
				end
				return
			end
			if v["option"] == "WhiteGearSellMode" then
				_G["TyGearToggle"..v["option"]] = function(force)
					local lowered = type(force) == "string" and string.lower(force) or nil
					local mode
					if force == false or lowered == "off" or lowered == "none" or lowered == "dont" or lowered == "don't" or lowered == "disable" then
						mode = TyGearWhiteGearSellOff
					elseif force == true or lowered == "all" or lowered == "allwhite" or lowered == "all common gear" then
						mode = TyGearWhiteGearSellAll
					elseif lowered == "unsuitable" or lowered == "unsuitableonly" or lowered == "unsuitable only" then
						mode = TyGearWhiteGearSellUnsuitable
					else
						local current = TyGearNormalizeWhiteGearSellMode(TyGearSettingsTable(v["option"])[v["option"]])
						local order = { TyGearWhiteGearSellOff, TyGearWhiteGearSellUnsuitable, TyGearWhiteGearSellAll }
						mode = order[1]
						for i, candidate in ipairs(order) do
							if candidate == current then
								mode = order[(i % #order) + 1]
								break
							end
						end
					end
					dropDown:SetValue(mode)
					TyGearPrint("TyGear: "..v["label"].." is now "..TyGearWhiteGearSellModeLabel(mode)..".", 0)
				end
				if v["cliCommands"] then
					hooksecurefunc(SlashCmdList, "TyGear", function(msg, ...)
						local command = nil
						local force = nil
						for _, w in ipairs(v["cliCommands"]) do
							if param1 == w then
								command = v["option"]
								shouldPrintHelp = false
								force = param2
								break
							end
						end
						if command then _G["TyGearToggle"..command](force) end
					end)
				end
				return
			end
			--The toggle below speaks StatWeightSystem names. Other dropdowns only use SetValue.
			if v["option"] ~= "StatWeightSystem" then return end
			_G["TyGearToggle"..v["option"]] = function(force)
				local system
				local lowered = type(force) == "string" and string.lower(force) or nil
				if force == true or lowered == "pawn" then
					if not TyGearIsPawnReady() then
						TyGearPrint("TyGear: "..L["Pawn is not installed."], 0)
						return
					end
					system = TyGearStatWeightSystemPawn
				elseif lowered == "foreverlevelingbis" or lowered == "foreverleveling" or lowered == "foreverbis" or lowered == "flb" then
					if not TyGearIsForeverLevelingBISReady() then
						TyGearPrint("TyGear: "..L["Forever Leveling BiS is not installed."], 0)
						return
					end
					system = TyGearStatWeightSystemForeverLevelingBIS
				elseif lowered == "personal" or lowered == "personalstatweights" or lowered == "custom" then
					system = TyGearStatWeightSystemPersonal
				elseif force == false or lowered == "mythicsim" or lowered == "mythic" then
					system = TyGearStatWeightSystemMythicSim
				else
					-- Cycle: MythicSim → Pawn (if ready) → Forever Leveling BiS (if ready) → Personal → MythicSim
					local current = TyGearGetStatWeightSystem()
					local order = { TyGearStatWeightSystemMythicSim }
					if TyGearIsPawnReady() then
						table.insert(order, TyGearStatWeightSystemPawn)
					end
					if TyGearIsForeverLevelingBISReady() then
						table.insert(order, TyGearStatWeightSystemForeverLevelingBIS)
					end
					table.insert(order, TyGearStatWeightSystemPersonal)
					local nextSystem = order[1]
					for i, candidate in ipairs(order) do
						if candidate == current then
							nextSystem = order[(i % #order) + 1]
							break
						end
					end
					system = nextSystem
				end
				if system == TyGearStatWeightSystemPawn and not TyGearIsPawnReady() then
					TyGearPrint("TyGear: "..L["Pawn is not installed."], 0)
					return
				end
				if system == TyGearStatWeightSystemForeverLevelingBIS and not TyGearIsForeverLevelingBISReady() then
					TyGearPrint("TyGear: "..L["Forever Leveling BiS is not installed."], 0)
					return
				end
				if not TyGearSetStatWeightSystem(system) then
					return
				end
				setDropdownText(dropDown, labelForValue(TyGearDB.StatWeightSystem))
				local message
				if system == TyGearStatWeightSystemPawn then
					message = L["Using Pawn for evaluating gear upgrades is now enabled."]
				elseif system == TyGearStatWeightSystemForeverLevelingBIS then
					message = L["Using Forever Leveling BiS for evaluating gear upgrades is now enabled."]
				elseif system == TyGearStatWeightSystemPersonal then
					message = L["Using Personal Stat Weights for evaluating gear upgrades is now enabled."]
				else
					message = L["Using MythicSim for evaluating gear upgrades is now enabled."]
				end
				TyGearPrint("TyGear: "..message, 0)
			end
			-- Keep the old slash name working: "/tg pawn on|off"
			_G["TyGearToggleUsePawn"] = function(force)
				_G["TyGearToggleStatWeightSystem"](force)
			end
			if v["cliCommands"] then
				hooksecurefunc(SlashCmdList, "TyGear", function(msg, ...)
					local command = nil
					local force = nil
					for _, w in ipairs(v["cliCommands"]) do
						if param1 == w then
							command = v["option"]
							shouldPrintHelp = false
							if param2 == "mythicsim" or param2 == "mythic" or param2 == "pawn"
							or param2 == "foreverlevelingbis" or param2 == "foreverleveling" or param2 == "foreverbis" or param2 == "flb"
							or param2 == "personal" or param2 == "personalstatweights" then
								force = param2
								break
							end
							if not v["cliTrue"] then break end
							for _, x in ipairs(v["cliTrue"]) do
								if param2 == x then
									force = true
									break
								end
							end
							if force ~= nil or (not v["cliFalse"]) then break end
							for _, x in ipairs(v["cliFalse"]) do
								if param2 == x then
									force = false
									break
								end
							end
							break
						end
					end
					if command then _G["TyGearToggle"..command](force) end
				end)
			end
			return
		end

		--standalone gear-slot grid: checked slots are locked, with no master toggle
		if v["slotGrid"] then
			local page = beginListedOption(v)
			if v["description"] then
				addOptionsNote(page, v["description"])
			end
			local lockedSlots = TyGearGetLockedGearSlots()
			local slotList = {}
			for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
				if TyGearIsLockableGearSlot(slot) then
					table.insert(slotList, slot)
				end
			end
			frame[i] = createGearSlotCheckboxGrid(
				page,
				"TyGear"..v["option"].."Grid",
				"TyGearLockSlot",
				slotList,
				function(gearSlot)
					return lockedSlots[gearSlot] and lockedSlots[gearSlot].enabled
				end,
				function(gearSlot, tick)
					if not lockedSlots[gearSlot] then
						lockedSlots[gearSlot] = {
							["label"] = TyGearGetLockedGearSlotLabel(gearSlot),
							["enabled"] = false
						}
					end
					lockedSlots[gearSlot].enabled = tick
					if TyGearUpdateBestItems then TyGearUpdateBestItems() end
				end,
				TyGearColorize(v["description"] or ""),
				function(widget) optionsPage:EnableWheel(widget) end
			)
			optionsPage:AddBlockRow(frame[i], 4)
			return
		end

		--rarity × BoP/BoE matrix; each cell gates auto-equip and soul-bind confirm, with its own CLI
		if v["bindingGrid"] then
			local page = beginListedOption(v)
			local function wireBindingToggle(cell)
				local cellOption = cell["option"]
				_G["TyGearSimpleToggle"..cellOption] = function(self, value)
					TyGearSettingsTable(cellOption)[cellOption] = value
					TyGearPrint("TyGear: "..(TyGearSettingsTable(cellOption)[cellOption] and cell["toggleDescriptionTrue"] or cell["toggleDescriptionFalse"]), 3)
					TyGearPrint("TyGear: TyGearDB."..cellOption.." is "..(TyGearSettingsTable(cellOption)[cellOption] and "true" or "false")..".", 3)
				end
				_G["TyGearToggle"..cellOption] = function(force)
					if TyGearSettingsTable(cellOption)[cellOption] == nil then return end
					if force ~= nil then
						TyGearSettingsTable(cellOption)[cellOption] = force
					else
						TyGearSettingsTable(cellOption)[cellOption] = (not TyGearSettingsTable(cellOption)[cellOption])
					end
					TyGearPrint("TyGear: "..(TyGearSettingsTable(cellOption)[cellOption] and cell["toggleDescriptionTrue"] or cell["toggleDescriptionFalse"]), 0)
					local checkButton = _G["TyGear"..cellOption.."CheckButton"]
					if checkButton then
						checkButton:SetChecked(TyGearSettingsTable(cellOption)[cellOption])
					end
				end
				if cell["togglePostHook"] then
					hooksecurefunc("TyGearSimpleToggle"..cellOption, cell["togglePostHook"])
					hooksecurefunc("TyGearToggle"..cellOption, cell["togglePostHook"])
				end
				if cell["cliCommands"] then
					hooksecurefunc(SlashCmdList, "TyGear", function(msg, ...)
						local command = nil
						local force = nil
						for _, w in ipairs(cell["cliCommands"]) do
							if param1 == w then
								command = cellOption
								shouldPrintHelp = false
								if not cell["cliTrue"] then break end
								for _, x in ipairs(cell["cliTrue"]) do
									if param2 == x then
										force = true
										break
									end
								end
								if force or (not cell["cliFalse"]) then break end
								for _, x in ipairs(cell["cliFalse"]) do
									if param2 == x then
										force = false
										break
									end
								end
								break
							end
						end
						if command then _G["TyGearToggle"..command](force) end
					end)
				end
			end
			local gridRows = {}
			for _, row in ipairs(v["rows"] or {}) do
				local cells = {}
				for _, cell in ipairs(row.cells or {}) do
					wireBindingToggle(cell)
					table.insert(cells, {
						option = cell["option"],
						description = cell["description"],
					})
				end
				table.insert(gridRows, {
					label = row["label"],
					cells = cells,
				})
			end
			frame[i] = createSoulBindingCheckboxGrid(
				page,
				gridRows,
				v["columns"] or { L["Bind on Pickup"], L["Bind on Equip"] },
				v["label"],
				v["description"],
				function(widget) optionsPage:EnableWheel(widget) end
			)
			optionsPage:AddBlockRow(frame[i], 4)
			-- `/tg bind` still flips both green columns together, matching the old single greens toggle.
			hooksecurefunc(SlashCmdList, "TyGear", function(msg, ...)
				if param1 ~= "bind" and param1 ~= "bindgreens" and param1 ~= "soulbinding" then return end
				shouldPrintHelp = false
				local force = nil
				if param2 == "enable" or param2 == "on" or param2 == "start" then
					force = true
				elseif param2 == "disable" or param2 == "off" or param2 == "stop" then
					force = false
				end
				if force == nil then
					force = not (
						TyGearDB.AutoConfirmBindingBoPGreens == true
						and TyGearDB.AutoConfirmBindingBoEGreens == true
					)
				end
				TyGearDB.AutoConfirmBindingBoPGreens = force
				TyGearDB.AutoConfirmBindingBoEGreens = force
				local bopCheck = _G["TyGearAutoConfirmBindingBoPGreensCheckButton"]
				local boeCheck = _G["TyGearAutoConfirmBindingBoEGreensCheckButton"]
				if bopCheck then bopCheck:SetChecked(force) end
				if boeCheck then boeCheck:SetChecked(force) end
				if force then
					TyGearPrint("TyGear: "..L["Automatic equipping and soul-binding for uncommons is now enabled."], 0)
				else
					TyGearPrint("TyGear: "..L["Automatic equipping and soul-binding for uncommons is now disabled."], 0)
				end
				if TyGearUpdateBestItems then TyGearUpdateBestItems() end
			end)
			return
		end

		--function to run when toggling this option by clicking the checkbox
		_G["TyGearSimpleToggle"..v["option"]] = function(self, value)
			if v["cvar"] then
				SetCVar(v["cvar"], value and 1 or 0)
			end
			TyGearSettingsTable(v["option"])[v["option"]] = value
			TyGearPrint("TyGear: "..(TyGearSettingsTable(v["option"])[v["option"]] and v["toggleDescriptionTrue"] or v["toggleDescriptionFalse"]), 3)
			TyGearPrint("TyGear: TyGearDB."..v["option"].." is "..(TyGearSettingsTable(v["option"])[v["option"]] and "true" or "false")..".",3)
		end

		--function to run when toggling this option via command-line interface
		_G["TyGearToggle"..v["option"]] = function(force)
			if TyGearSettingsTable(v["option"])[v["option"]] == nil then return end
			if force ~= nil then
				TyGearSettingsTable(v["option"])[v["option"]] = force
			else
				TyGearSettingsTable(v["option"])[v["option"]] = (not TyGearSettingsTable(v["option"])[v["option"]])
			end
			if v["cvar"] then SetCVar(v["cvar"], force or (GetCVarBool(v["cvar"]) and 0 or 1)) end
			TyGearPrint("TyGear: "..(TyGearSettingsTable(v["option"])[v["option"]] and v["toggleDescriptionTrue"] or v["toggleDescriptionFalse"]), 0)
			if _G["TyGear"..v["option"].."CheckButton"] == nil then return end
			_G["TyGear"..v["option"].."CheckButton"]:SetChecked(v["cvar"] and GetCVarBool(v["cvar"]) or TyGearSettingsTable(v["option"])[v["option"]])
		end

		if v["togglePostHook"] then
			hooksecurefunc("TyGearSimpleToggle"..v["option"], v["togglePostHook"])
			hooksecurefunc("TyGearToggle"..v["option"], v["togglePostHook"])
		end

		--set description, and if this option is a cvar shortcut, add explanation of cvars to description
		local description = v["description"]..(v["cvar"] and "\n\n"..L["This is a shortcut for the \"%s\" CVar provided by Blizzard.  Toggling this will toggle that CVar."]:format(v["cvar"]) or "")

		--make a Waypoint-style block row for this option (title/description left, checkbox right)
		local page = beginListedOption(v)
		frame[i] = newBlockSettingRow(page, v["option"], v["label"], description, _G["TyGearSimpleToggle"..v["option"]])
		local check = frame[i].check
		check:SetChecked(TyGearSettingsTable(v["option"])[v["option"]]) --set initial checked state based on db
		optionsPage:AddBlockRow(frame[i])

		if v["playSound"] then
			-- Order: title | MapPing | play | i | checkbox (i stays with the control cluster).
			local playButton = CreateFrame("Button", "TyGear"..v["option"].."PlayButton", frame[i])
			playButton:SetSize(26, 26)
			local info = frame[i].infoButton
			if info then
				playButton:SetPoint("RIGHT", info, "LEFT", -6, 0)
			else
				playButton:SetPoint("RIGHT", check, "LEFT", -6, 0)
			end
			playButton:SetFrameLevel((frame[i]:GetFrameLevel() or 1) + 5)
			playButton:RegisterForClicks("LeftButtonUp")
			playButton:EnableMouse(true)
			--The stopwatch uses this spellbook page arrow as its play button.
			playButton:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
			playButton:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down")
			playButton:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
			local fileName = frame[i]:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
			fileName:SetPoint("RIGHT", playButton, "LEFT", -4, 0)
			fileName:SetText(TyGearGetUpgradeChimeFileName())
			if frame[i].title then
				frame[i].title:ClearAllPoints()
				frame[i].title:SetPoint("LEFT", 4, 0)
				frame[i].title:SetPoint("RIGHT", fileName, "LEFT", -10, 0)
			end
			playButton:SetScript("OnClick", function()
				TyGearPlayUpgradeEquippedChime(true)
			end)
			playButton:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_NONE")
				GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
				GameTooltip:AddLine(TyGearGetUpgradeChimeFileName(), NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
				GameTooltip:AddLine(L["Play this sound. This works even when the option is off."], HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
				GameTooltip:Show()
			end)
			playButton:SetScript("OnLeave", function()
				GameTooltip:Hide()
			end)
			optionsPage:EnableWheel(playButton)
			tyGearHookBlockRowHoverChild(frame[i], playButton)
			if frame[i].tyGearMeasure then frame[i].tyGearMeasure() end
		end

		--if this has a child defined and it should be used, build its child
		if v["child"] and ((v["child"]["shouldUse"] == nil) or (v["child"]["shouldUse"] and (v["child"]["shouldUse"] ~= false))) then

			--if the child is a dropdown, build it that way
			if v["child"]["options"] then

				local width = v["child"]["dropdownWidth"] or 250
				if useModernDropdowns then
					frame[i].dropDown = CreateFrame("DropdownButton", "TyGear"..v["child"]["option"].."Dropdown", frame[i], "WowStyle1DropdownTemplate")
					-- Sit left of the checkbox inside the block row.
					frame[i].dropDown:SetPoint("RIGHT", check, "LEFT", -8, 0)
					frame[i].dropDown:SetWidth(width)
				else
					frame[i].dropDown = CreateFrame("FRAME", "TyGear"..v["child"]["option"].."Dropdown", frame[i], "UIDropDownMenuTemplate")
					frame[i].dropDown:SetPoint("RIGHT", check, "LEFT", 12, 0)
					UIDropDownMenu_SetWidth(frame[i].dropDown, width)
				end
				if frame[i].tyGearSetTextRightEdge then
					frame[i].tyGearSetTextRightEdge(frame[i].dropDown)
				elseif frame[i].title then
					frame[i].title:SetPoint("RIGHT", frame[i].dropDown, "LEFT", -10, 0)
				end
				tyGearHookBlockRowHoverChild(frame[i], frame[i].dropDown)
				if frame[i].tyGearMeasure then frame[i].tyGearMeasure() end
				local rowMouseUp = frame[i]:GetScript("OnMouseUp")
				frame[i]:SetScript("OnMouseUp", function(_, button)
					local dropdown = frame[i].dropDown
					if dropdown and dropdown.IsMouseOver and dropdown:IsMouseOver() then return end
					if rowMouseUp then rowMouseUp(_, button) end
				end)
				local function childDropdownOptions()
					if type(v["child"]["options"]) == "function" then
						return v["child"]["options"]()
					end
					return v["child"]["options"]
				end
				local function childSettingLabel(value)
					if v["child"]["displayLabels"] and type(value) == "string" then
						for _, entry in ipairs(childDropdownOptions() or {}) do
							if entry["value"] == value then
								return entry["label"]
							end
						end
					end
					return value
				end
				--newDropdown(v["child"]["option"], v["child"]["label"], v["child"]["description"], _G["TyGearSelectFrom"..v["child"]["option"].."Dropdown"], v["child"]["options"], optionsMenu)
				--frame[i].dropDown:SetHitRectInsets(0, -280, 0, 0) --change click region to not be super wide
				if type(TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]]) == 'string' then
					setDropdownText(frame[i].dropDown, childSettingLabel(TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]]))
				elseif type(TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]]) == 'table' then
					local label
					for _, l in pairs(v["child"]["options"]) do
						if l["enabled"] then
							if label then
								label = label..", "..l["label"]
							else
								label = l["label"]
							end
						end
					end
					setDropdownText(_G["TyGear"..v["child"]["option"].."Dropdown"], label)
				end

				--function to run when using this dropdown
				_G["TyGear"..v["child"]["option"].."Dropdown"].SetValue = function(self, value)
					local optionName = v["child"]["option"]
					local settings = TyGearSettingsTable(optionName)
					-- Multi-select dropdowns store a table of toggles and do not use SetValue.
					if type(settings[optionName]) == "table" then return end
					-- A menu click context is a table. Ignore it instead of treating the
					-- previous spec as the new choice.
					if type(value) ~= "string" or value == "" then return end
					if optionName == "OverrideSpec" or optionName == "SecondarySpecName" then
						-- Keep the previous choice when the click does not resolve to a real spec.
						value = TyGearEnsurePlayerClassSpecSetting(value, settings[optionName])
					elseif optionName == "BoEBlueRollMode" or optionName == "BoEEpicRollMode" then
						value = TyGearNormalizeBoERollMode(value)
					end
					if type(value) ~= "string" or value == "" then return end
					settings[optionName] = value
					setDropdownText(self, childSettingLabel(value))
					closeDropdownMenu(self)
				end

				if v["child"]["dropdownPostHook"] then
					hooksecurefunc(_G["TyGear"..v["child"]["option"].."Dropdown"], "SetValue", v["child"]["dropdownPostHook"])
				end

				local function childOptionsAreFlat(options)
					return options and options[1] and options[1]["value"] and (not options[1]["subLabels"])
				end
				if useModernDropdowns then
					--same menu as the UIDropDownMenu version below, built with the modern menu system
					frame[i].dropDown:SetupMenu(function(dropdown, rootDescription)
						local options = childDropdownOptions()
						if type(TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]]) ~= "table" then
							if childOptionsAreFlat(options) then
								for _, j in ipairs(options) do
									local value = j["value"]
									if v["child"]["displayLabels"] then
										-- Label/value menus (BoE Need if upgrade / Always Need). Write the
										-- closure value only; the spec helper prefers the radio text and
										-- kept "Need if upgrade" when Always Need was clicked.
										rootDescription:CreateRadio(dropdownEntryText(j), function()
											local current = TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]]
											return TyGearBoERollModeIsSelected(current, value)
										end, function()
											dropdown:SetValue(value)
										end)
									else
										rootDescription:CreateRadio(dropdownEntryText(j), function()
											local current = TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]]
											return TyGearSpecChoiceIsSelected(current, value, j["label"])
										end, function(selected)
											-- selected is the radio's spec string. The next argument is the
											-- menu click table; passing that to SetValue kept the old spec.
											dropdown:SetValue(TyGearMenuSpecSelection(selected, value))
										end, value)
									end
								end
							else
								for _, j in ipairs(options) do
									--the label is selected when the stored value is one of its subLabels; it only opens its submenu, so its responder does nothing
									local labelDescription = rootDescription:CreateRadio(dropdownEntryText(j), function()
										return (TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]] and string.match(TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]], "^"..j["label"]..":")) and true or false
									end, function() end)
									for _, z in ipairs(j["subLabels"] or {}) do
										local value = j["label"]..": "..z
										labelDescription:CreateRadio(dropdownEntryText(j, z), function()
											return (TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]] == value) or (TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]] == z)
										end, function()
											dropdown:SetValue(value)
										end)
									end
								end
							end
						elseif type(TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]]) == 'table' then
							for _, j in pairs(options) do
								--checkboxes keep the menu open, like keepShownOnClick
								rootDescription:CreateCheckbox(TyGearColorize(j["label"]), function()
									return j["enabled"] and true or false
								end, function()
									j["enabled"] = not j["enabled"]
									local label
									for _, l in pairs(options) do
										if l["enabled"] then
											if label then
												label = label..", "..l["label"]
											else
												label = l["label"]
											end
										end
									end
									setDropdownText(dropdown, label)
								end)
							end
						end
					end)
				else
					UIDropDownMenu_Initialize(_G["TyGear"..v["child"]["option"].."Dropdown"], function(self, level, menuList)
						local info = UIDropDownMenu_CreateInfo()
						local options = childDropdownOptions()
						if (level or 1) == 1 then
							--display the labels
							if type(TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]]) ~= "table" then
								if childOptionsAreFlat(options) then
									info.func = self.SetValue
									for _, j in ipairs(options) do
										info.text = dropdownEntryText(j)
										info.arg1 = j["value"]
										local current = TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]]
										if v["child"]["displayLabels"] then
											info.checked = TyGearBoERollModeIsSelected(current, j["value"])
										else
											info.checked = TyGearSpecChoiceIsSelected(current, j["value"], j["label"])
										end
										info.hasArrow = false
										info.menuList = nil
										UIDropDownMenu_AddButton(info)
									end
								else
									for _, j in ipairs(options) do
										info.text = dropdownEntryText(j)
										info.checked = (TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]] and (string.match(TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]], "^"..j["label"]..":") and true or false) or false)
										info.menuList = j
										info.hasArrow = (j["subLabels"] and true or false)
										UIDropDownMenu_AddButton(info)
									end
								end
							elseif type(TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]]) == 'table' then
								for _, j in pairs(options) do
									info.text = TyGearColorize(j["label"])
									info.keepShownOnClick = true
									info.isNotRadio = true
									info.checked = j["enabled"]
									info.func = function(self) j["enabled"] = self.checked
										local label
										for _, l in pairs(options) do
											if l["enabled"] then
												if label then
													label = label..", "..l["label"]
												else
													label = l["label"]
												end
											end
										end
										setDropdownText(_G["TyGear"..v["child"]["option"].."Dropdown"], label)
									end
									info.menuList = j
									info.hasArrow = (j["subLabels"] and true or false)
									UIDropDownMenu_AddButton(info)
								end
							end
						else
							--display the subLabels
							info.func = self.SetValue
							if menuList["subLabels"] then
								for _, z in ipairs(menuList["subLabels"]) do
									info.text = dropdownEntryText(menuList, z)
									info.arg1 = menuList["label"]..": "..z
									info.checked = ((TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]] == info.arg1) or (TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]] == z))
									UIDropDownMenu_AddButton(info, level)
								end
							end
						end
					end)
				end
				--after SetupMenu so the page-scroll handler wins over selection cycling.
				--Re-apply on show: DropdownSelectionTextMixin:OnShow regenerates the menu,
				--and Override Pawn scale (and the other option dropdowns) must keep scrolling
				--the options page instead of rotating the selected radio.
				optionsPage:EnableWheel(frame[i].dropDown)
				if frame[i].dropDown.HookScript and not frame[i].dropDown.tyGearWheelShowHook then
					frame[i].dropDown.tyGearWheelShowHook = true
					frame[i].dropDown:HookScript("OnShow", function(self)
						optionsPage:EnableWheel(self)
					end)
				end
				if v["child"]["description"] and frame[i].dropDown.HookScript then
					frame[i].dropDown:HookScript("OnEnter", function(self)
						GameTooltip:SetOwner(self, "ANCHOR_NONE")
						GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
						GameTooltip:AddLine(TyGearColorize(v["child"]["label"] or v["label"]), NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
						GameTooltip:AddLine(TyGearColorize(v["child"]["description"]), HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
						GameTooltip:Show()
					end)
					frame[i].dropDown:HookScript("OnLeave", function()
						GameTooltip:Hide()
					end)
				end
				if v["child"]["enableWithParent"] then
					local parentOption = v["option"]
					local dropdown = frame[i].dropDown
					local function syncChildDropdownEnabled()
						local settings = TyGearSettingsTable(parentOption)
						setDropdownEnabled(dropdown, settings and settings[parentOption] == true)
					end
					hooksecurefunc("TyGearSimpleToggle"..parentOption, syncChildDropdownEnabled)
					hooksecurefunc("TyGearToggle"..parentOption, syncChildDropdownEnabled)
					syncChildDropdownEnabled()
				end

			--if the child is a text box for a list of item IDs, build it that way
			elseif v["child"]["editBox"] then
				local width = 250
				local editBox = CreateFrame("EditBox", "TyGear"..v["child"]["option"].."EditBox", page, "InputBoxTemplate")
				frame[i].editBox = editBox
				--the checkbox's click region reaches 280 pixels to its right, so start past it
				editBox:SetPoint("LEFT", frame[i], "RIGHT", width + 32, 0)
				editBox:SetSize(width, 20)
				editBox:SetAutoFocus(false)
				optionsPage:EnableWheel(editBox)
				local function showSavedText()
					editBox:SetText(TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]])
					editBox:SetCursorPosition(0)
				end
				showSavedText()
				editBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
				editBox:SetScript("OnEscapePressed", function(self)
					showSavedText()
					self:ClearFocus()
				end)
				editBox:SetScript("OnEditFocusLost", function(self)
					TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]] = table.concat(TyGearParseItemIDList(self:GetText()), ", ")
					showSavedText()
				end)
				editBox:SetScript("OnEnter", function(self)
					GameTooltip:SetOwner(self, "ANCHOR_NONE")
					GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
					GameTooltip:AddLine(TyGearColorize(v["child"]["label"]), NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
					GameTooltip:AddLine(TyGearColorize(v["child"]["description"]), HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
					local itemIDs = TyGearParseItemIDList(TyGearSettingsTable(v["child"]["option"])[v["child"]["option"]])
					if #itemIDs > 0 then
						GameTooltip:AddLine(" ")
						for _, itemID in ipairs(itemIDs) do
							--the item's link is nil until the client has cached the item
							GameTooltip:AddDoubleLine((select(2, GetItemInfo(itemID))) or ("item "..itemID), itemID)
						end
					end
					GameTooltip:Show()
				end)
				editBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
				--shift-clicking an item inserts its link into the chat edit box, so do the same for this box while it has focus
				local function insertItemLink(text)
					if editBox:HasFocus() and text and string.find(text, "item:%d+") then
						editBox:Insert(text)
					end
				end
				if ChatFrameUtil and ChatFrameUtil.InsertLink then
					hooksecurefunc(ChatFrameUtil, "InsertLink", insertItemLink)
				elseif ChatEdit_InsertLink then
					hooksecurefunc("ChatEdit_InsertLink", insertItemLink)
				end
			end
		end

		--if this is a cvar, hook Blizzard's SetCVar function to update our checkbox
		if v["cvar"] then
			hooksecurefunc("SetCVar",function(CVar, ...)
				if ((_G["TyGear"..v["option"].."CheckButton"] ~= nil) and (CVar == v["cvar"])) then
					_G["TyGear"..v["option"].."CheckButton"]:SetChecked(GetCVarBool(v["cvar"]))
				end
			end)
		end

		--if command-line interface commands are defined, add handling of those to the end of our cli command handling function
		if v["cliCommands"] then
			hooksecurefunc(SlashCmdList, "TyGear", function(msg, ...)
				local command = nil
				local force = nil
				for _, w in ipairs(v["cliCommands"]) do
					if param1 == w then
						command = v["option"]
						shouldPrintHelp = false
						if not v["cliTrue"] then break end
						for _, x in ipairs(v["cliTrue"]) do
							if param2 == x then
								force = true
								break
							end
						end
						if force or (not v["cliFalse"]) then break end
						for _, x in ipairs(v["cliFalse"]) do
							if param2 == x then
								force = false
								break
							end
						end
						break
					end
				end
				if command then _G["TyGearToggle"..command](force) end
			end)
		end
	end)() end
	hooksecurefunc(SlashCmdList, "TyGear", function(msg, ...)
		if shouldPrintHelp then
			TyGearPrintHelp()
			shouldPrintHelp = false
		end
	end)
	--Forever hosts Ignore on the Ignored List Settings tab instead of the main page
	if not IS_WOW_FOREVER then
		buildIgnoreSection(optionsPage)
	end
	local function refreshSavedSpecControl(optionName, dropdown)
		local settings = TyGearSettingsTable(optionName)
		if not settings then return end
		local check = _G["TyGear"..optionName.."CheckButton"]
		if check and check.SetChecked then
			check:SetChecked(settings[optionName] and true or false)
		end
		if dropdown and type(settings[optionName]) == "string" then
			setDropdownText(dropdown, settings[optionName])
		end
	end
	function TyGearRefreshSavedSpecControls()
		-- Saved variables can land after the first world enter. Re-apply character
		-- defaults without replacing a spec the player already chose, then paint
		-- the checkbox and dropdown from that table.
		if TyGearInitializeCharacterSettings then TyGearInitializeCharacterSettings() end
		refreshSavedSpecControl("Override", nil)
		refreshSavedSpecControl("SecondarySpec", nil)
		refreshSavedSpecControl("OverrideSpec", _G["TyGearOverrideSpecDropdown"])
		refreshSavedSpecControl("SecondarySpecName", _G["TyGearSecondarySpecNameDropdown"])
	end
	local optionsScroll = optionsMenu:GetParent()
	if optionsScroll and optionsScroll.HookScript then
		optionsScroll:HookScript("OnShow", function()
			if TyGearRefreshActiveSpecCallout then TyGearRefreshActiveSpecCallout() end
			if TyGearRefreshSavedSpecControls then TyGearRefreshSavedSpecControls() end
		end)
	end
	optionsPage:Finish()
end

--Personal Stat Weights tab: one block of stat boxes per spec of the logged-in class, import/export at the bottom
local function buildPersonalStatWeightsPage(listMenu)
	local classToken = UnitClassBase and UnitClassBase("player")
	if classToken then
		TyGearEnsurePersonalClassWeights(classToken)
	end
	local personalHelp = L["Choose the starting weights below. That fills every spec on this tab. Reset does the same again after you edit the numbers. Specs the chosen source does not cover use MythicSim, or TyGear's built-in profile when MythicSim has no row. Change any number to make it yours. 0 means that stat adds nothing to the score. On WoW Forever, Hit and Spell Hit share the higher weight, and Crit and Spell Crit do the same. None is the general profile, used when no talent tree has points and Override specialization is off.\n\nWhen Stat weight system is Personal Stat Weights, item tooltips show TyGear: Personal score:"]
	local resetHelp = L["Replace every spec on this tab with the starting weights selected above. MythicSim is used for a spec that source does not cover, and for Pawn or Forever Leveling BiS when that addon is not loaded."]
	local baselineHelp = L["Choosing a source fills the boxes below. Reset does that again after you change the numbers.\n\nMythicSim: weights from mythicsim.com. Specs it does not publish use TyGear's built-in profile.\n\nPawn: each spec is filled from a Pawn scale named like \"Class: Spec\" (example \"Paladin: Retribution\"). Specs with no matching scale use MythicSim. Weapon type (2H, dual wield, and so on) still comes from MythicSim.\n\nForever Leveling BiS: weights from that addon's GetWeights for each spec. Weapon swing weights are kept for scoring and are not listed in the stat boxes."]

	local titleRow = CreateFrame("Frame", nil, listMenu)
	titleRow:SetPoint("TOPLEFT", 8, -8)
	titleRow:SetPoint("RIGHT", listMenu, "RIGHT", -8, 0)
	titleRow:SetHeight(22)
	local title = titleRow:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("LEFT", 0, 0)
	title:SetText(L["Personal Stat Weights"])
	local titleInfo = tyGearCreateInfoButton(titleRow, L["Personal Stat Weights"], personalHelp)
	titleInfo:SetPoint("LEFT", title, "RIGHT", 8, 0)

	local builder = tyGearNewListSectionBuilder(listMenu, titleRow)
	local statusBlock = builder:AddSection(L["Status"])

	local status = listMenu:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	status:SetJustifyH("LEFT")
	status:SetWordWrap(true)
	local statusHolder = CreateFrame("Frame", nil, listMenu)
	status:SetParent(statusHolder)
	status:SetPoint("TOPLEFT", 0, 0)
	status:SetPoint("TOPRIGHT", statusHolder, "TOPRIGHT", 0, 0)
	statusHolder:SetHeight(32)
	builder:Add(statusHolder, 32, 0)
	listMenu.personalStatus = status

	local resetButton
	local hasResetRow = false
	local hasBaselineRow = false
	if classToken then
		local baselineRow = CreateFrame("Frame", nil, listMenu)
		baselineRow:SetHeight(28)
		local baselineLabel = baselineRow:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		baselineLabel:SetPoint("LEFT", 0, 0)
		baselineLabel:SetJustifyH("LEFT")
		baselineLabel:SetWordWrap(false)
		baselineLabel:SetText(L["Starting weights"])
		local baselineWidth = 220
		local baselineDropdown
		if useModernDropdowns then
			baselineDropdown = CreateFrame("DropdownButton", "TyGearPersonalStatWeightBaselineDropdown", baselineRow, "WowStyle1DropdownTemplate")
			baselineDropdown:SetPoint("RIGHT", baselineRow, "RIGHT", -2, 0)
			baselineDropdown:SetWidth(baselineWidth)
		else
			baselineDropdown = CreateFrame("Frame", "TyGearPersonalStatWeightBaselineDropdown", baselineRow, "UIDropDownMenuTemplate")
			baselineDropdown:SetPoint("RIGHT", baselineRow, "RIGHT", 16, 0)
			UIDropDownMenu_SetWidth(baselineDropdown, baselineWidth)
		end
		local baselineInfo = tyGearCreateInfoButton(baselineRow, L["Starting weights"], baselineHelp)
		baselineInfo:SetPoint("RIGHT", baselineDropdown, "LEFT", -6, 0)
		baselineLabel:SetPoint("RIGHT", baselineInfo, "LEFT", -8, 0)
		local function baselineOptions()
			return TyGearGetPersonalStatWeightBaselineOptions()
		end
		local function labelForBaseline(value)
			for _, entry in ipairs(baselineOptions()) do
				if entry["value"] == value then
					return entry["label"]
				end
			end
			return TyGearPersonalBaselineLabel(value)
		end
		local function entryIsDisabled(entry)
			return entry and entry["disabled"] and true or false
		end
		local function refreshBaselineDropdown()
			setDropdownText(baselineDropdown, labelForBaseline(TyGearGetPersonalStatWeightBaseline()))
		end
		local function clearPersonalWeightFocus()
			local editors = TyGearPersonalWeightEditors
			if not (editors and editors.specs) then return end
			for _, specEditors in pairs(editors.specs) do
				if specEditors.edits then
					for _, edit in pairs(specEditors.edits) do
						edit.tyGearSuppress = true
						if edit.ClearFocus then edit:ClearFocus() end
						edit.tyGearSuppress = nil
					end
				end
			end
		end
		local function fillFromStartingWeights()
			clearPersonalWeightFocus()
			local baseline = TyGearGetPersonalStatWeightBaseline()
			TyGearResetPersonalClassWeights(classToken)
			local message
			if not TyGearPersonalBaselineIsReady(baseline) then
				if baseline == TyGearStatWeightSystemPawn then
					message = L["Pawn is not installed."]
				else
					message = L["Forever Leveling BiS is not installed."]
				end
				message = message.." "..L["Reset personal stat weights to MythicSim."]
			else
				message = string.format(L["Reset personal stat weights to %s."], TyGearPersonalBaselineLabel(baseline))
			end
			TyGearPrint("TyGear: "..message, 0)
		end
		baselineDropdown.SetValue = function(self, value)
			for _, entry in ipairs(baselineOptions()) do
				if entry["value"] == value and entryIsDisabled(entry) then
					return
				end
			end
			local previous = TyGearGetPersonalStatWeightBaseline()
			if not TyGearSetPersonalStatWeightBaseline(value) then
				return
			end
			setDropdownText(self, labelForBaseline(TyGearGetPersonalStatWeightBaseline()))
			closeDropdownMenu(self)
			if TyGearGetPersonalStatWeightBaseline() ~= previous then
				fillFromStartingWeights()
			end
		end
		if useModernDropdowns then
			baselineDropdown:SetupMenu(function(dropdown, rootDescription)
				for _, entry in ipairs(baselineOptions()) do
					local radio = rootDescription:CreateRadio(TyGearColorize(entry["label"]), function()
						return TyGearGetPersonalStatWeightBaseline() == entry["value"]
					end, function()
						if entryIsDisabled(entry) then return end
						dropdown:SetValue(entry["value"])
					end)
					if entryIsDisabled(entry) and radio and radio.SetEnabled then
						radio:SetEnabled(false)
					end
				end
			end)
		else
			UIDropDownMenu_Initialize(baselineDropdown, function(self)
				local info = UIDropDownMenu_CreateInfo()
				info.func = self.SetValue
				for _, entry in ipairs(baselineOptions()) do
					info.text = TyGearColorize(entry["label"])
					info.arg1 = entry["value"]
					info.checked = (TyGearGetPersonalStatWeightBaseline() == entry["value"])
					info.disabled = entryIsDisabled(entry)
					UIDropDownMenu_AddButton(info)
				end
			end)
		end
		refreshBaselineDropdown()
		tyGearAttachBlockRowHover(baselineRow, baselineDropdown, baselineInfo)
		builder:Add(baselineRow, 28, 4)
		hasBaselineRow = true
		listMenu.personalBaselineDropdown = baselineDropdown
		listMenu.refreshPersonalBaseline = refreshBaselineDropdown

		local resetRow = CreateFrame("Frame", nil, listMenu)
		resetRow:SetHeight(28)
		resetButton = CreateFrame("Button", "TyGearPersonalStatWeightsResetButton", resetRow, "UIPanelButtonTemplate")
		resetButton:SetSize(260, 22)
		resetButton:SetPoint("LEFT", 0, 0)
		resetButton:SetText(L["Reset to starting weights"])
		local resetInfo = tyGearCreateInfoButton(resetRow, L["Reset to starting weights"], resetHelp)
		resetInfo:SetPoint("LEFT", resetButton, "RIGHT", 8, 0)
		resetButton:SetScript("OnClick", fillFromStartingWeights)
		tyGearAttachBlockRowHover(resetRow, resetButton, resetInfo)
		builder:Add(resetRow, 28, 4)
		hasResetRow = true
		listMenu.personalResetButton = resetButton
	end
	local statusBottom = builder:Bottom()
	local function reflowStatusBlock()
		local statusHeight = math.max(status:GetStringHeight() or 14, 14) + 4
		statusHolder:SetHeight(statusHeight)
		local content = statusHeight + (hasBaselineRow and (28 + 4) or 0) + (hasResetRow and (28 + 4) or 0)
		builder.block = statusBlock
		builder:SetBlockContentHeight(content)
	end

	local function statusText()
		if not classToken then
			return L["Log in on a character to edit personal stat weights."]
		end
		local localized = (TyGearClassList and TyGearClassList[classToken]) or classToken
		local _, evalClass, evalSpec = TyGearGetClassAndSpec()
		local evalLocalized = (TyGearClassList and TyGearClassList[evalClass]) or evalClass or ""
		local function coloredSpec(class, spec)
			spec = spec or "None"
			if class and TyGearSpecColoredText then
				return TyGearSpecColoredText(class, spec)
			end
			return spec
		end
		if TyGearGetStatWeightSystem() ~= TyGearStatWeightSystemPersonal then
			local current = TyGearGetStatWeightSystem()
			if current == TyGearStatWeightSystemForeverLevelingBIS then
				current = L["Forever Leveling BiS"]
			end
			return string.format(L["These weights are used when Stat weight system is set to Personal Stat Weights. TyGear is currently using %s."], current)
		end
		if evalClass ~= classToken then
			local using = coloredSpec(evalClass, evalSpec)
			if evalLocalized ~= "" then
				using = using.." "..(TyGearClassColoredText(evalClass, evalLocalized) or evalLocalized)
			end
			local mine = TyGearClassColoredText(classToken, localized) or localized
			return string.format(L["Override specialization is using %s. Edit those weights on that class. This tab is your %s."], using, mine)
		end
		return string.format(L["TyGear is scoring %s with these weights. Tooltips show TyGear: Personal score:"], coloredSpec(evalClass or classToken, evalSpec))
	end

	local function specHeaderText(specName)
		local label = TyGearSpecColoredText(classToken, specName)
		local _, evalClass, evalSpec = TyGearGetClassAndSpec()
		if evalClass == classToken and evalSpec == specName then
			label = label.." "..L["(active)"]
		end
		return label
	end

	TyGearPersonalWeightEditors = {
		classToken = classToken,
		status = status,
		statusText = statusText,
		specHeader = specHeaderText,
		reflowStatus = reflowStatusBlock,
		refreshBaseline = listMenu.refreshPersonalBaseline,
		specs = {},
	}

	local function forwardWheel(widget)
		if not widget or not widget.EnableMouseWheel then return end
		widget:EnableMouseWheel(true)
		widget:SetScript("OnMouseWheel", function(_, delta)
			local scroll = listMenu:GetParent()
			if not scroll then return end
			if ScrollFrameTemplate_OnMouseWheel then
				ScrollFrameTemplate_OnMouseWheel(scroll, delta)
				return
			end
			local range = scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange() or 0
			local nextScroll = (scroll:GetVerticalScroll() or 0) - (delta * 40)
			if nextScroll < 0 then nextScroll = 0 end
			if nextScroll > range then nextScroll = range end
			scroll:SetVerticalScroll(nextScroll)
		end)
	end
	if listMenu.personalBaselineDropdown then
		forwardWheel(listMenu.personalBaselineDropdown)
	end

	local anchor = statusBottom
	local fields = TyGearPersonalStatFieldsForUI()
	local columns = 2
	local columnWidth = 236
	local rowHeight = 22
	local fieldRows = math.max(math.ceil(#fields / columns), 1)
	local serial = 0

	if not classToken then
		status:SetText(statusText())
	else
		local localized = (TyGearClassList and TyGearClassList[classToken]) or classToken
		local classLine = listMenu:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
		classLine:SetPoint("TOPLEFT", statusBottom, "BOTTOMLEFT", 0, -14)
		classLine:SetText(TyGearClassColoredText(classToken, localized))
		anchor = classLine
		status:SetText(statusText())

		for _, specName in ipairs(TyGearGetPersonalSpecNames(classToken)) do
			local block = CreateFrame("Frame", nil, listMenu, "BackdropTemplate")
			block:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
			block:SetPoint("RIGHT", listMenu, "RIGHT", -8, 0)
			block:SetHeight(36 + fieldRows * rowHeight)
			tyGearApplySectionBlockBackdrop(block)
			forwardWheel(block)

			local header = block:CreateFontString(nil, "ARTWORK", "GameFontNormal")
			header:SetPoint("TOPLEFT", 10, -8)
			header:SetText(specHeaderText(specName))
			local edits = {}
			local starting = TyGearPeekPersonalSpecWeights(classToken, specName)
			for index, field in ipairs(fields) do
				serial = serial + 1
				local column = (index - 1) % columns
				local rowIndex = math.floor((index - 1) / columns)
				local cell = CreateFrame("Frame", nil, block)
				cell:SetSize(columnWidth - 8, rowHeight)
				cell:SetPoint("TOPLEFT", block, "TOPLEFT", 8 + column * columnWidth, -(28 + rowIndex * rowHeight))
				local label = cell:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
				label:SetPoint("LEFT", 0, 0)
				label:SetWidth(148)
				label:SetJustifyH("LEFT")
				label:SetWordWrap(false)
				label:SetText(TyGearPersonalStatLabel(field))
				local edit = CreateFrame("EditBox", "TyGearPersonalWeight"..serial, cell, "InputBoxTemplate")
				edit:SetSize(72, 20)
				edit:SetPoint("LEFT", label, "RIGHT", 4, 0)
				edit:SetAutoFocus(false)
				edit:SetMaxLetters(16)
				edit:SetTextInsets(5, 4, 0, 0)
				if edit.SetTextColor then
					edit:SetTextColor(1, 1, 1)
				end
				edit:SetFrameLevel((cell:GetFrameLevel() or 1) + 2)
				TyGearSetPersonalWeightEditText(edit, starting and starting[field.key])
				edit:HookScript("OnShow", function(self)
					local row = TyGearPeekPersonalSpecWeights(classToken, specName)
					TyGearSetPersonalWeightEditText(self, row and row[field.key])
				end)
				edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
				edit:SetScript("OnEscapePressed", function(self)
					local row = TyGearPeekPersonalSpecWeights(classToken, specName)
					self.tyGearSuppress = true
					self:SetText(TyGearFormatPersonalStatWeight(row and row[field.key]))
					if self.SetCursorPosition then self:SetCursorPosition(0) end
					self:ClearFocus()
					self.tyGearSuppress = nil
				end)
				edit:SetScript("OnEditFocusLost", function(self)
					if self.tyGearSuppress then return end
					local value = TyGearNormalizePersonalStatWeight(self:GetText())
					if value == nil then
						local row = TyGearPeekPersonalSpecWeights(classToken, specName)
						self:SetText(TyGearFormatPersonalStatWeight(row and row[field.key]))
						if self.SetCursorPosition then self:SetCursorPosition(0) end
						return
					end
					TyGearSetPersonalStatWeight(classToken, specName, field.key, value)
					self:SetText(TyGearFormatPersonalStatWeight(value))
					if self.SetCursorPosition then self:SetCursorPosition(0) end
				end)
				edit:SetScript("OnEnter", function(self)
					GameTooltip:SetOwner(self, "ANCHOR_NONE")
					GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
					GameTooltip:AddLine(TyGearSpecColoredText(classToken, specName).." "..TyGearPersonalStatLabel(field), NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
					GameTooltip:AddLine(string.format(L["Weight per point of %s. 0 means this stat does not add to the score."], TyGearPersonalStatLabel(field)), HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
					GameTooltip:Show()
				end)
				edit:SetScript("OnLeave", function() GameTooltip:Hide() end)
				forwardWheel(edit)
				forwardWheel(cell)
				edits[field.key] = edit
			end
			TyGearPersonalWeightEditors.specs[specName] = { header = header, edits = edits }
			anchor = block
		end
	end

	local importHelp = L["Export fills the box with a short TG2 string of only the weights you changed from MythicSim. An unchanged class exports as TG2:CLASS. Import reads that string, or an older line-by-line export, and replaces this class's weights. The class in the string has to match this character."]
	local importBuilder = tyGearNewListSectionBuilder(listMenu, anchor)
	importBuilder:AddSection(L["Import and export"], importHelp)

	-- Single-line InputBoxTemplate: multi-line height left the cursor under the short border after Enter.
	local importBoxHolder = CreateFrame("Frame", nil, listMenu)
	importBoxHolder:SetHeight(24)
	local importBox = CreateFrame("EditBox", "TyGearPersonalStatWeightsImportEditBox", importBoxHolder, "InputBoxTemplate")
	importBox:SetPoint("LEFT", 4, 0)
	importBox:SetPoint("RIGHT", importBoxHolder, "RIGHT", -4, 0)
	importBox:SetHeight(20)
	importBox:SetAutoFocus(false)
	importBox:SetMultiLine(false)
	importBox:SetMaxLetters(20000)
	importBox:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
	importBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	importBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	importBox:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_NONE")
		GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPLEFT")
		GameTooltip:AddLine(L["Import and export"], NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
		GameTooltip:AddLine(importHelp, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b, true)
		GameTooltip:Show()
	end)
	importBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
	importBuilder:Add(importBoxHolder, 24, 0)
	listMenu.personalImportBox = importBox

	local buttonRow = CreateFrame("Frame", nil, listMenu)
	buttonRow:SetHeight(28)
	local exportButton = CreateFrame("Button", "TyGearPersonalStatWeightsExportButton", buttonRow, "UIPanelButtonTemplate")
	exportButton:SetSize(120, 24)
	exportButton:SetPoint("LEFT", 0, 0)
	exportButton:SetText(L["Export"])
	local exportInfo = tyGearCreateInfoButton(buttonRow, L["Export"], L["Fill the box with a short string of the weights you changed. Copy that string to share or restore them."])
	exportInfo:SetPoint("LEFT", exportButton, "RIGHT", 6, 0)
	exportButton:SetScript("OnClick", function()
		if not classToken then return end
		local text = TyGearExportPersonalStatWeights(classToken)
		importBox:SetText(text or "")
		importBox:SetFocus()
		importBox:HighlightText()
		TyGearPrint("TyGear: "..L["Exported personal stat weights. The box lists only weights that differ from MythicSim."], 0)
		if TyGearRefreshPersonalStatWeightEditors then TyGearRefreshPersonalStatWeightEditors() end
	end)

	local importButton = CreateFrame("Button", "TyGearPersonalStatWeightsImportButton", buttonRow, "UIPanelButtonTemplate")
	importButton:SetSize(120, 24)
	importButton:SetPoint("LEFT", exportInfo, "RIGHT", 12, 0)
	importButton:SetText(L["Import"])
	local importInfo = tyGearCreateInfoButton(buttonRow, L["Import"], L["Read the box and save those weights for this class."])
	importInfo:SetPoint("LEFT", importButton, "RIGHT", 6, 0)
	importButton:SetScript("OnClick", function()
		if not classToken then return end
		local ok, message = TyGearImportPersonalStatWeights(importBox:GetText(), classToken)
		TyGearPrint("TyGear: "..(message or ""), 0)
		if ok and TyGearRefreshPersonalStatWeightEditors then
			TyGearRefreshPersonalStatWeightEditors()
		end
	end)
	tyGearAttachBlockRowHover(buttonRow, exportButton, exportInfo, importButton, importInfo)
	importBuilder:Add(buttonRow, 28, 4)
	listMenu.personalBottom = importBuilder:Bottom()

	local function layoutPersonalPage()
		local top = listMenu:GetTop()
		local bottomFrame = listMenu.personalBottom
		local bottom = bottomFrame and bottomFrame:GetBottom()
		local height
		if top and bottom and top > bottom then
			height = (top - bottom) + 24
		else
			local specCount = classToken and #TyGearGetPersonalSpecNames(classToken) or 0
			height = 420 + specCount * (48 + fieldRows * rowHeight)
		end
		listMenu:SetHeight(height)
		local scroll = listMenu:GetParent()
		if scroll and scroll.UpdateScrollChildRect then
			scroll:UpdateScrollChildRect()
		end
	end
	listMenu.layoutPersonalPage = layoutPersonalPage
	listMenu:HookScript("OnShow", function()
		if TyGearRefreshPersonalStatWeightEditors then TyGearRefreshPersonalStatWeightEditors() end
		layoutPersonalPage()
	end)
	status:SetText(statusText())
	reflowStatusBlock()
	layoutPersonalPage()
end

function TyGearRefreshPersonalStatWeightEditors()
	local editors = TyGearPersonalWeightEditors
	if not editors then return end
	if editors.status and editors.statusText then
		editors.status:SetText(editors.statusText())
		if editors.reflowStatus then editors.reflowStatus() end
	end
	if editors.refreshBaseline then editors.refreshBaseline() end
	local classToken = editors.classToken
	if not classToken or not editors.specs then return end
	for specName, specEditors in pairs(editors.specs) do
		if specEditors.header and editors.specHeader then
			specEditors.header:SetText(editors.specHeader(specName))
		end
		local row = TyGearPeekPersonalSpecWeights(classToken, specName)
		if specEditors.edits and row then
			for statKey, edit in pairs(specEditors.edits) do
				TyGearSetPersonalWeightEditText(edit, row[statKey])
			end
		end
	end
end

-- Settings tab frames. One table so each tab does not burn a main-chunk local.
local optionsTabs = {}
optionsTabs.menu = CreateFrame("Frame", "TyGearOptionsMenu")
optionsTabs.menu:SetWidth(1) -- must be set to at least 1 or the menu is invisible in the scroll frame, but will expand to show everything
optionsTabs.menu:SetHeight(1) -- must be set to at least 1 or the menu is invisible in the scroll frame, but will expand to show everything
optionsTabs.menuParent = CreateFrame("ScrollFrame", "TyGearOptionsMenuScrollFrame", nil, "UIPanelScrollFrameTemplate")
optionsTabs.menuParent.name = "TyGear"
optionsTabs.menuParent:SetScrollChild(optionsTabs.menu)
tyGearAnchorOptionsScrollBar(optionsTabs.menuParent)
--the Settings shim above returns the registered category; native InterfaceOptions_AddCategory returns nothing
optionsTabs.category = InterfaceOptions_AddCategory(optionsTabs.menuParent)

--Settings subtabs used on WoW Forever: Ignored List, Keep List, Need List, Greed List, Roll Sanity Check
if IS_WOW_FOREVER then
	optionsTabs.ignored = CreateFrame("Frame", "TyGearIgnoredGearListMenu")
	optionsTabs.ignored:SetWidth(1)
	optionsTabs.ignored:SetHeight(1)
	optionsTabs.ignoredParent = CreateFrame("ScrollFrame", "TyGearIgnoredGearListMenuScrollFrame", nil, "UIPanelScrollFrameTemplate")
	optionsTabs.ignoredParent.name = L["Ignored List"]
	optionsTabs.ignoredParent:SetScrollChild(optionsTabs.ignored)
	tyGearAnchorOptionsScrollBar(optionsTabs.ignoredParent)
	if optionsTabs.category and Settings and Settings.RegisterCanvasLayoutSubcategory then
		Settings.RegisterCanvasLayoutSubcategory(optionsTabs.category, optionsTabs.ignoredParent, optionsTabs.ignoredParent.name)
	else
		optionsTabs.ignoredParent.parent = optionsTabs.menuParent.name
		InterfaceOptions_AddCategory(optionsTabs.ignoredParent)
	end

	optionsTabs.keep = CreateFrame("Frame", "TyGearKeepListMenu")
	optionsTabs.keep:SetWidth(1)
	optionsTabs.keep:SetHeight(1)
	optionsTabs.keepParent = CreateFrame("ScrollFrame", "TyGearKeepListMenuScrollFrame", nil, "UIPanelScrollFrameTemplate")
	optionsTabs.keepParent.name = L["Keep List"]
	optionsTabs.keepParent:SetScrollChild(optionsTabs.keep)
	tyGearAnchorOptionsScrollBar(optionsTabs.keepParent)
	if optionsTabs.category and Settings and Settings.RegisterCanvasLayoutSubcategory then
		Settings.RegisterCanvasLayoutSubcategory(optionsTabs.category, optionsTabs.keepParent, optionsTabs.keepParent.name)
	else
		optionsTabs.keepParent.parent = optionsTabs.menuParent.name
		InterfaceOptions_AddCategory(optionsTabs.keepParent)
	end

	optionsTabs.need = CreateFrame("Frame", "TyGearNeedListMenu")
	optionsTabs.need:SetWidth(1)
	optionsTabs.need:SetHeight(1)
	optionsTabs.needParent = CreateFrame("ScrollFrame", "TyGearNeedListMenuScrollFrame", nil, "UIPanelScrollFrameTemplate")
	optionsTabs.needParent.name = L["Need List"]
	optionsTabs.needParent:SetScrollChild(optionsTabs.need)
	tyGearAnchorOptionsScrollBar(optionsTabs.needParent)
	if optionsTabs.category and Settings and Settings.RegisterCanvasLayoutSubcategory then
		Settings.RegisterCanvasLayoutSubcategory(optionsTabs.category, optionsTabs.needParent, optionsTabs.needParent.name)
	else
		optionsTabs.needParent.parent = optionsTabs.menuParent.name
		InterfaceOptions_AddCategory(optionsTabs.needParent)
	end

	optionsTabs.greed = CreateFrame("Frame", "TyGearGreedListMenu")
	optionsTabs.greed:SetWidth(1)
	optionsTabs.greed:SetHeight(1)
	optionsTabs.greedParent = CreateFrame("ScrollFrame", "TyGearGreedListMenuScrollFrame", nil, "UIPanelScrollFrameTemplate")
	optionsTabs.greedParent.name = L["Greed List"]
	optionsTabs.greedParent:SetScrollChild(optionsTabs.greed)
	tyGearAnchorOptionsScrollBar(optionsTabs.greedParent)
	if optionsTabs.category and Settings and Settings.RegisterCanvasLayoutSubcategory then
		Settings.RegisterCanvasLayoutSubcategory(optionsTabs.category, optionsTabs.greedParent, optionsTabs.greedParent.name)
	else
		optionsTabs.greedParent.parent = optionsTabs.menuParent.name
		InterfaceOptions_AddCategory(optionsTabs.greedParent)
	end

	TyGearRollSanityCheckMenu = CreateFrame("Frame", "TyGearRollSanityCheckMenu")
	TyGearRollSanityCheckMenu:SetWidth(1)
	TyGearRollSanityCheckMenu:SetHeight(1)
	TyGearRollSanityCheckMenuParent = CreateFrame("ScrollFrame", "TyGearRollSanityCheckMenuScrollFrame", nil, "UIPanelScrollFrameTemplate")
	TyGearRollSanityCheckMenuParent.name = L["Roll Sanity Check"]
	TyGearRollSanityCheckMenuParent:SetScrollChild(TyGearRollSanityCheckMenu)
	tyGearAnchorOptionsScrollBar(TyGearRollSanityCheckMenuParent)
	if optionsTabs.category and Settings and Settings.RegisterCanvasLayoutSubcategory then
		TyGearRollSanityCheckMenuParent.tyGearCategory = Settings.RegisterCanvasLayoutSubcategory(optionsTabs.category, TyGearRollSanityCheckMenuParent, TyGearRollSanityCheckMenuParent.name)
	else
		TyGearRollSanityCheckMenuParent.parent = optionsTabs.menuParent.name
		InterfaceOptions_AddCategory(TyGearRollSanityCheckMenuParent)
	end
end

optionsTabs.personal = CreateFrame("Frame", "TyGearPersonalStatWeightsMenu")
optionsTabs.personal:SetWidth(1)
optionsTabs.personal:SetHeight(1)
optionsTabs.personalParent = CreateFrame("ScrollFrame", "TyGearPersonalStatWeightsMenuScrollFrame", nil, "UIPanelScrollFrameTemplate")
optionsTabs.personalParent.name = L["Personal Stat Weights"]
optionsTabs.personalParent:SetScrollChild(optionsTabs.personal)
tyGearAnchorOptionsScrollBar(optionsTabs.personalParent)
if optionsTabs.category and Settings and Settings.RegisterCanvasLayoutSubcategory then
	Settings.RegisterCanvasLayoutSubcategory(optionsTabs.category, optionsTabs.personalParent, optionsTabs.personalParent.name)
else
	optionsTabs.personalParent.parent = optionsTabs.menuParent.name
	InterfaceOptions_AddCategory(optionsTabs.personalParent)
end

if InterfaceAddOnsList_Update then InterfaceAddOnsList_Update() end

function TyGearOpenRollSanityCheck()
	if InCombatLockdown() then
		TyGearPrint("TyGear: The options menu can't be opened in combat.  Type \"/tg sanity\" again after combat.", 0)
		return
	end
	if not TyGearRollSanityCheckMenuParent then
		TyGearPrint("TyGear: Roll Sanity Check is only available on WoW Forever.", 0)
		return
	end
	if Settings and Settings.OpenToCategory then
		local category = TyGearRollSanityCheckMenuParent.tyGearCategory
		local categoryID = category and category.GetID and category:GetID()
		if not categoryID and SettingsPanel and SettingsPanel.GetAllCategories then
			for _, entry in next, SettingsPanel:GetAllCategories() do
				if entry.name == TyGearRollSanityCheckMenuParent.name then
					categoryID = entry.GetID and entry:GetID()
					break
				end
			end
		end
		if categoryID then
			Settings.OpenToCategory(categoryID)
			return
		end
		Settings.OpenToCategory(TyGearRollSanityCheckMenuParent.name)
		return
	end
	if not InterfaceAddOnsList_Update then
		InterfaceOptionsFrame_OpenToCategory(TyGearRollSanityCheckMenuParent)
	end
	InterfaceOptionsFrame_OpenToCategory(TyGearRollSanityCheckMenuParent)
end

--white profession weapons hard-kept when selling greys and white gear (not stored in the editable keep-list box).
--Skinning Knife, Mining Pick, fishing poles, etc. stay kept even if VendorKeepList is empty.
--Non-gear whites are omitted: white selling only evaluates weapons and armor.
--Fishing poles of any item ID are also kept later by weapon subclass.
--Post-vanilla tools are omitted on WoW Forever, which does not have those professions or items.
local TyGearCraftingToolItemIDsClassic = {
	2901, --Mining Pick
	5956, --Blacksmith Hammer
	6219, --Arclight Spanner
	6256, --Fishing Pole
	6365, --Strong Fishing Pole
	6367, --Big Iron Fishing Pole
	7005, --Skinning Knife
	12225, --Blump Family Fishing Pole
	247789, --Novice's Practice Wand
}
--removed from the default keep list (fishing poles still kept by weapon subclass; non-gear whites are never sold as white gear)
local TyGearRemovedDefaultKeepListItemIDs = {
	[3567] = true, --Dwarven Fishing Pole
	[4471] = true, --Flint and Tinder
	[4598] = true, --Goblin Fishing Pole
	[6218] = true, --Runed Copper Rod
	[6339] = true, --Runed Silver Rod
	[6366] = true, --Darkwood Fishing Pole
	[10498] = true, --Gyromatic Micro-Adjustor
	[11130] = true, --Runed Golden Rod
	[11145] = true, --Runed Truesilver Rod
	[16207] = true, --Runed Arcanite Rod
	[20815] = true, --Jeweler's Kit
	[39505] = true, --Virtuoso Inking Set
	[40772] = true, --Gnomish Army Knife
}
local TyGearCraftingToolItemIDsPostClassic = {
	85663, --Herbalist's Spade (two-hand weapon on MoP-era clients)
}
TyGearCraftingToolItemIDsMissingOnForever = {}
for _, itemID in ipairs(TyGearCraftingToolItemIDsPostClassic) do
	TyGearCraftingToolItemIDsMissingOnForever[itemID] = true
end
TyGearCraftingToolItemIDs = {}
TyGearCraftingToolItemIDSet = {}
for _, itemID in ipairs(TyGearCraftingToolItemIDsClassic) do
	table.insert(TyGearCraftingToolItemIDs, itemID)
	TyGearCraftingToolItemIDSet[itemID] = true
end
if not IS_WOW_FOREVER then
	for _, itemID in ipairs(TyGearCraftingToolItemIDsPostClassic) do
		table.insert(TyGearCraftingToolItemIDs, itemID)
		TyGearCraftingToolItemIDSet[itemID] = true
	end
end

--handle PLAYER_ENTERING_WORLD events for initialization
pcall(optionsTabs.menu.RegisterEvent,optionsTabs.menu,"PLAYER_ENTERING_WORLD")
optionsTabs.menu:SetScript("OnEvent", function (self, event, arg1, arg2, ...)
	if event == "PLAYER_ENTERING_WORLD" then
		-- After this event's settings callback. Setup on the event itself taints chat focus.
		if TyGearScheduleGamepadSetup then TyGearScheduleGamepadSetup() end
		TyGearRefreshReagentBagSlot()

		--default values for variables saved between sessions
		TyGearDBDefaults = {
			GreenRollMode = TyGearBoERollModeEvaluate,
			AutoRollOnBoPBlues = true,
			BoEBlueRollMode = TyGearBoERollModeOff,
			AutoRollOnBoPEpics = false,
			BoEEpicRollMode = TyGearBoERollModeOff,
			RollOnNonGearLoot = not IS_WOW_FOREVER, --off on WoW Forever: leave non-gear loot rolls to the player
			NeverAutoNeed = false,
			AutoConfirmBindingBoPGreens = true,
			AutoConfirmBindingBoEGreens = true,
			AutoConfirmBindingCraftedGreens = false,
			AutoConfirmBindingBoPBlues = false,
			AutoConfirmBindingBoEBlues = false,
			AutoConfirmBindingCraftedBlues = false,
			AutoConfirmBindingBoPEpics = false,
			AutoConfirmBindingBoEEpics = false,
			AutoConfirmBindingCraftedEpics = false,
			PlayUpgradeChime = true,
			ScoreInTooltips = true,
			ReasonsInTooltips = false,
			ShowBindingHintsInTooltips = true,
			AlwaysCompareGear = GetCVarBool("alwaysCompareItems"),
			AlwaysShowScoreComparisons = false,
			AutoSellGreys = false,
			--profession weapon tools are hard-kept; the editable box only holds user-added IDs
			VendorKeepList = "",
			NeedList = "",
			GreedList = "",
			KeepKeeperTahultPetItems = true,
			KeepUnboundGreyGear = false,
			WhiteGearSellMode = TyGearWhiteGearSellOff,
			-- Forever defaults to MythicSim EP weights; Pawn remains the optional fallback / alternate system.
			StatWeightSystem = TyGearStatWeightSystemMythicSim,
			UsePawn = false, -- kept in sync with StatWeightSystem for older saved-variable readers and slash commands
			OverridePawnScale = false,
			PawnScale = "",
			DebugInfoInTooltips = false,
			ScoreBreakdownInTooltips = false,
			AllowedVerbosity = 1,
			LockedGearSlots = TyGearGetDefaultLockedGearSlots()
		}

		TyGearMigrateAutoLootRoll()
		TyGearMigrateBindRollOptions()
		TyGearMigrateVendorAndBindingOptions()
		TyGearInitializeDB(TyGearDBDefaults)
		TyGearMigrateEnabledIntoBindingGrid()
		TyGearMigrateStatWeightSystem()
		TyGearEnsureForeverLevelingBISOnChanged()
		if UnitClassBase then
			TyGearEnsurePersonalClassWeights(UnitClassBase("player"))
		end
		TyGearMigrateVendorKeepList()
		TyGearPruneForeverVendorKeepList()
		TyGearPruneRemovedDefaultKeepListItems()
		TyGearStripDefaultVendorKeepListItems()
		TyGearInitializeCharacterSettings()
		TyGearFixLockedGearSlots()
		TyGearMigrateLockGearSlots()

		--initialize options menu variables
		TyGearOptions = {
			{
				["option"] = "PlayUpgradeChime",
				["tab"] = L["Loot"],
				["cliCommands"] = { "chime", "sound", "upgradechime" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["label"] = L["Play a sound when an upgrade is equipped"],
				["playSound"] = true,
				["description"] = L["Play a short sound when TyGear finishes equipping an upgrade.  The triangle next to this option plays %s so you can hear it."]:format(TyGearGetUpgradeChimeFileName()),
				["toggleDescriptionTrue"] = L["The upgrade equipped sound is now enabled."],
				["toggleDescriptionFalse"] = L["The upgrade equipped sound is now disabled."]
			},
			{
				["option"] = "GreenRollMode",
				["tab"] = L["Loot"],
				["section"] = L["Rolling"],
				["dropdown"] = true,
				["options"] = TyGearBoERollModeChoices,
				["dropdownWidth"] = 180,
				["cliCommands"] = { "greengearroll", "rollgreens", "rollongreens", "lootgreens", "roll", "loot", "rolling" },
				["label"] = L["Uncommon gear roll"],
				["description"] = L["How to handle group loot of uncommon gear.  Need if upgrade rolls NEED when the item is an upgrade, and otherwise rolls GREED.  Always Need rolls NEED even when it is not an upgrade.  Don't roll leaves every uncommon gear roll to you.  Non-gear uncommons follow Roll greed on non-gear loot.  TyGear still evaluates these rolls and prints its evaluation if verbosity is set to 1 (%s) or higher.  The Greed List, Need List, and Never auto-need still win."]:format(TyGearGetAllowedVerbosityName(1))
			},
			{
				["option"] = "AutoRollOnBoPBlues",
				["tab"] = L["Loot"],
				["section"] = L["Rolling"],
				["cliCommands"] = { "rollbopblues", "rollonbopblues", "lootbopblues" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["label"] = L["Automatically roll on BoP rares"],
				["description"] = L["Automatically roll on group loot of rare quality which binds when picked up, depending on internal stat weights.  If this is disabled, TyGear will still evaluate these loot rolls and print its evaluation if verbosity is set to 1 (%s) or higher."]:format(TyGearGetAllowedVerbosityName(1)),
				["toggleDescriptionTrue"] = L["Automatically rolling on group loot of rare quality which binds when picked up is now enabled."],
				["toggleDescriptionFalse"] = L["Automatically rolling on group loot of rare quality which binds when picked up is now disabled.  TyGear will still try to equip gear received through other means, but you will have to roll on this loot manually."]
			},
			{
				["option"] = "BoEBlueRollMode",
				["tab"] = L["Loot"],
				["section"] = L["Rolling"],
				["dropdown"] = true,
				["options"] = TyGearBoERollModeChoices,
				["dropdownWidth"] = 180,
				["cliCommands"] = { "boeblueroll", "rollboeblues", "rollonboeblues", "lootboeblues" },
				["label"] = L["BoE rare roll"],
				["description"] = L["How to handle group loot of rare quality which binds when equipped.  Need if upgrade rolls NEED when the item is an upgrade, and otherwise leaves the roll to you.  Always Need rolls NEED even when it is not an upgrade.  Don't roll leaves every roll to you.  TyGear still evaluates these rolls and prints its evaluation if verbosity is set to 1 (%s) or higher.  The Greed List, Need List, and Never auto-need still win."]:format(TyGearGetAllowedVerbosityName(1))
			},
			{
				["option"] = "AutoRollOnBoPEpics",
				["tab"] = L["Loot"],
				["section"] = L["Rolling"],
				["cliCommands"] = { "rollbopepics", "rollonbopepics", "lootbopepics", "rollepics", "rollonepics", "lootepics" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["label"] = L["Automatically roll on BoP epics"],
				["description"] = L["Automatically roll on group loot of epic quality which binds when picked up, depending on internal stat weights.  If this is disabled, TyGear will still evaluate these loot rolls and print its evaluation if verbosity is set to 1 (%s) or higher."]:format(TyGearGetAllowedVerbosityName(1)),
				["toggleDescriptionTrue"] = L["Automatically rolling on group loot of epic quality which binds when picked up is now enabled."],
				["toggleDescriptionFalse"] = L["Automatically rolling on group loot of epic quality which binds when picked up is now disabled.  TyGear will still try to equip gear received through other means, but you will have to roll on this loot manually."]
			},
			{
				["option"] = "BoEEpicRollMode",
				["tab"] = L["Loot"],
				["section"] = L["Rolling"],
				["dropdown"] = true,
				["options"] = TyGearBoERollModeChoices,
				["dropdownWidth"] = 180,
				["cliCommands"] = { "boeepicroll", "rollboeepics", "rollonboeepics", "lootboeepics" },
				["label"] = L["BoE epic roll"],
				["description"] = L["How to handle group loot of epic quality which binds when equipped.  Need if upgrade rolls NEED when the item is an upgrade, and otherwise leaves the roll to you.  Always Need rolls NEED even when it is not an upgrade.  Don't roll leaves every roll to you.  TyGear still evaluates these rolls and prints its evaluation if verbosity is set to 1 (%s) or higher.  The Greed List, Need List, and Never auto-need still win."]:format(TyGearGetAllowedVerbosityName(1))
			},
			{
				["option"] = "RollOnNonGearLoot",
				["tab"] = L["Loot"],
				["section"] = L["Rolling"],
				["cliCommands"] = { "nongear", "nongearloot", "allloot" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["label"] = L["Roll greed on non-gear loot"],
				["description"] = L["Roll GREED on group loot that is not gear.  Mounts, crafting patterns, trinkets, and junk are never rolled on automatically."],
				["toggleDescriptionTrue"] = L["Rolling greed on non-gear loot is now enabled.  TyGear will roll GREED on non-gear loot.  Mounts, crafting patterns, trinkets, and junk are never rolled on automatically."],
				["toggleDescriptionFalse"] = L["Rolling greed on non-gear loot is now disabled."]
			},
			{
				["option"] = "NeverAutoNeed",
				["tab"] = L["Loot"],
				["section"] = L["Rolling"],
				["cliCommands"] = { "neverautoneed", "neverneed", "noneed", "onlyautogreed", "onlygreed", "greedonly", "justgreed" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["label"] = L["Never auto-need; only greed"],
				["description"] = L["Never automatically roll NEED.  If this is enabled, TyGear will be prevented from automatically rolling NEED when it detects an upgrade, leaving the loot roll interactive to allow manual control of that roll.  It will still be allowed to roll GREED when an upgrade is not detected and automatic rolling is enabled for the detected rarity."],
				["toggleDescriptionTrue"] = L["Rolling only GREED automatically is now enabled.  TyGear will be unable to roll NEED automatically."],
				["toggleDescriptionFalse"] = L["Rolling only GREED automatically is now disabled.  TyGear will be able to roll NEED on detected upgrades automatically."]
			},
			{
				["bindingGrid"] = true,
				["tab"] = L["Loot"],
				["section"] = L["Soul-binding"],
				["label"] = L["Automatically equip and confirm soul-binding"],
				["description"] = L["Automatically equip upgrades and confirm soul-binding for each rarity and bind type.  A checked cell equips that gear and accepts the bind dialog.  An unchecked cell leaves both the equip and the bind confirmation to you.  The Crafted column is bind-on-equip gear with a maker name in the tooltip.  An unchecked crafted cell asks before equipping, and Leave in bags is remembered for that item until you log in again.  Already soulbound gear ignores the Crafted column.  Poor and common gear always auto-equip.  Rare and epic items that are already soulbound and cannot be traded are equipped even when their cell is unchecked."],
				["columns"] = {
					L["Bind on Pickup"],
					L["Bind on Equip"],
					L["Crafted"],
				},
				["rows"] = {
					{
						["label"] = L["Uncommon"],
						["cells"] = {
							{
								["option"] = "AutoConfirmBindingBoPGreens",
								["cliCommands"] = { "bindbopgreens", "autobindbopgreens" },
								["cliTrue"] = { "enable", "on", "start" },
								["cliFalse"] = { "disable", "off", "stop" },
								["description"] = L["Automatically equip uncommon upgrades which bind when picked up, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear."],
								["toggleDescriptionTrue"] = L["Automatic equipping and soul-binding for uncommon items which bind when picked up is now enabled."],
								["toggleDescriptionFalse"] = L["Automatic equipping and soul-binding for uncommon items which bind when picked up is now disabled."],
								["togglePostHook"] = function() TyGearUpdateBestItems() end,
							},
							{
								["option"] = "AutoConfirmBindingBoEGreens",
								["cliCommands"] = { "bindboegreens", "autobindboegreens" },
								["cliTrue"] = { "enable", "on", "start" },
								["cliFalse"] = { "disable", "off", "stop" },
								["description"] = L["Automatically equip uncommon upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear."],
								["toggleDescriptionTrue"] = L["Automatic equipping and soul-binding for uncommon items which bind when equipped is now enabled."],
								["toggleDescriptionFalse"] = L["Automatic equipping and soul-binding for uncommon items which bind when equipped is now disabled."],
								["togglePostHook"] = function() TyGearUpdateBestItems() end,
							},
							{
								["option"] = "AutoConfirmBindingCraftedGreens",
								["cliCommands"] = { "bindcraftedgreens", "craftedgreens", "craftedgreen" },
								["cliTrue"] = { "enable", "on", "start" },
								["cliFalse"] = { "disable", "off", "stop" },
								["description"] = L["Automatically equip uncommon crafted upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear asks before equipping.  Leave in bags is remembered for that item until you log in again.  Already soulbound gear is not affected."],
								["toggleDescriptionTrue"] = L["Automatic equipping and soul-binding for uncommon crafted items is now enabled."],
								["toggleDescriptionFalse"] = L["Automatic equipping and soul-binding for uncommon crafted items is now disabled.  TyGear will ask before equipping them."],
								["togglePostHook"] = function() TyGearUpdateBestItems() end,
							},
						},
					},
					{
						["label"] = L["Rare"],
						["cells"] = {
							{
								["option"] = "AutoConfirmBindingBoPBlues",
								["cliCommands"] = { "bindbopblues", "autobindbopblues", "blue", "blues", "bindblues", "autobindblues" },
								["cliTrue"] = { "enable", "on", "start" },
								["cliFalse"] = { "disable", "off", "stop" },
								["description"] = L["Automatically equip rare upgrades which bind when picked up, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear unless it is already soulbound and cannot be traded."],
								["toggleDescriptionTrue"] = L["Automatic equipping and soul-binding for rare items which bind when picked up is now enabled."],
								["toggleDescriptionFalse"] = L["Automatic equipping and soul-binding for rare items which bind when picked up is now disabled."],
								["togglePostHook"] = function() TyGearUpdateBestItems() end,
							},
							{
								["option"] = "AutoConfirmBindingBoEBlues",
								["cliCommands"] = { "bindboeblues", "autobindboeblues" },
								["cliTrue"] = { "enable", "on", "start" },
								["cliFalse"] = { "disable", "off", "stop" },
								["description"] = L["Automatically equip rare upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear."],
								["toggleDescriptionTrue"] = L["Automatic equipping and soul-binding for rare items which bind when equipped is now enabled."],
								["toggleDescriptionFalse"] = L["Automatic equipping and soul-binding for rare items which bind when equipped is now disabled."],
								["togglePostHook"] = function() TyGearUpdateBestItems() end,
							},
							{
								["option"] = "AutoConfirmBindingCraftedBlues",
								["cliCommands"] = { "bindcraftedblues", "craftedblues", "craftedblue" },
								["cliTrue"] = { "enable", "on", "start" },
								["cliFalse"] = { "disable", "off", "stop" },
								["description"] = L["Automatically equip rare crafted upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear asks before equipping.  Leave in bags is remembered for that item until you log in again.  Already soulbound gear is not affected."],
								["toggleDescriptionTrue"] = L["Automatic equipping and soul-binding for rare crafted items is now enabled."],
								["toggleDescriptionFalse"] = L["Automatic equipping and soul-binding for rare crafted items is now disabled.  TyGear will ask before equipping them."],
								["togglePostHook"] = function() TyGearUpdateBestItems() end,
							},
						},
					},
					{
						["label"] = L["Epic"],
						["cells"] = {
							{
								["option"] = "AutoConfirmBindingBoPEpics",
								["cliCommands"] = { "bindbopepics", "autobindbopepics", "epic", "epics", "bindepics", "autobindepics" },
								["cliTrue"] = { "enable", "on", "start" },
								["cliFalse"] = { "disable", "off", "stop" },
								["description"] = L["Automatically equip epic upgrades which bind when picked up, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear unless it is already soulbound and cannot be traded."],
								["toggleDescriptionTrue"] = L["Automatic equipping and soul-binding for epic items which bind when picked up is now enabled."],
								["toggleDescriptionFalse"] = L["Automatic equipping and soul-binding for epic items which bind when picked up is now disabled."],
								["togglePostHook"] = function() TyGearUpdateBestItems() end,
							},
							{
								["option"] = "AutoConfirmBindingBoEEpics",
								["cliCommands"] = { "bindboeepics", "autobindboeepics" },
								["cliTrue"] = { "enable", "on", "start" },
								["cliFalse"] = { "disable", "off", "stop" },
								["description"] = L["Automatically equip epic upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear will not auto-equip that gear."],
								["toggleDescriptionTrue"] = L["Automatic equipping and soul-binding for epic items which bind when equipped is now enabled."],
								["toggleDescriptionFalse"] = L["Automatic equipping and soul-binding for epic items which bind when equipped is now disabled."],
								["togglePostHook"] = function() TyGearUpdateBestItems() end,
							},
							{
								["option"] = "AutoConfirmBindingCraftedEpics",
								["cliCommands"] = { "bindcraftedepics", "craftedepics", "craftedepic" },
								["cliTrue"] = { "enable", "on", "start" },
								["cliFalse"] = { "disable", "off", "stop" },
								["description"] = L["Automatically equip epic crafted upgrades which bind when equipped, and confirm soul-binding.  If this is disabled, TyGear asks before equipping.  Leave in bags is remembered for that item until you log in again.  Already soulbound gear is not affected."],
								["toggleDescriptionTrue"] = L["Automatic equipping and soul-binding for epic crafted items is now enabled."],
								["toggleDescriptionFalse"] = L["Automatic equipping and soul-binding for epic crafted items is now disabled.  TyGear will ask before equipping them."],
								["togglePostHook"] = function() TyGearUpdateBestItems() end,
							},
						},
					},
				},
			},
			{
				["option"] = "ScoreInTooltips",
				["tab"] = L["Tooltips"],
				["cliCommands"] = { "score", "tooltip", "tooltips" },
				["cliTrue"] = { "show", "enable", "on", "start" },
				["cliFalse"] = { "hide", "disable", "off", "stop" },
				["label"] = L["Show TyGear score"],
				["description"] = L["Show total TyGear item score from internal TyGear stat weights."],
				["toggleDescriptionTrue"] = L["Showing score is now enabled."],
				["toggleDescriptionFalse"] = L["Showing score is now disabled."]
			},
			{
				["option"] = "ReasonsInTooltips",
				["tab"] = L["Tooltips"],
				["cliCommands"] = { "reason", "reasons" },
				["cliTrue"] = { "show", "enable", "on", "start" },
				["cliFalse"] = { "hide", "disable", "off", "stop" },
				["label"] = L["Show won't-equip reasons"],
				["description"] = L["Show reasons TyGear won't automatically equip items, except when the score is lower than the equipped item's score."],
				["toggleDescriptionTrue"] = L["Showing won't-auto-equip reasons is now enabled."],
				["toggleDescriptionFalse"] = L["Showing won't-auto-equip reasons is now disabled."]
			},
			{
				["option"] = "AlwaysCompareGear",
				["tab"] = L["Tooltips"],
				["cliCommands"] = { "compare", "alwayscompare", "alwayscomparegear" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["cvar"] = "alwaysCompareItems",
				["label"] = L["Always show equipped gear comparison"],
				["description"] = L["Always show equipped gear comparison when viewing gear that's not equipped.  If this is disabled, you can still show the comparison while holding the Shift key."],
				["toggleDescriptionTrue"] = L["Always showing equipped gear comparison is now enabled."],
				["toggleDescriptionFalse"] = L["Always showing equipped gear comparison is now disabled.  You can still show the comparison while holding the Shift key."]
			},
			{
				["option"] = "AlwaysShowScoreComparisons",
				["tab"] = L["Tooltips"],
				["cliCommands"] = { "scorecomparisons", "scorecomparisonsalways", "alwaysshowscorecomparisons" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["label"] = L["Always show score comparisons"],
				["description"] = L["Always show score comparisons, even when also showing the comparison tooltip.  If this is enabled, only the score for the current item will be shown."],
				["toggleDescriptionTrue"] = L["Always showing score comparisons is now enabled."],
				["toggleDescriptionFalse"] = L["Always showing score comparisons is now disabled."]
			},
			{
				["option"] = "ShowBindingHintsInTooltips",
				["tab"] = L["Tooltips"],
				["cliCommands"] = { "bindinghints", "hints", "keyhints" },
				["cliTrue"] = { "show", "enable", "on", "start" },
				["cliFalse"] = { "hide", "disable", "off", "stop" },
				["label"] = L["Show key binding hints"],
				["description"] = L["When TyGear key bindings are assigned, show a short hint line for keep/ignore, need list, and greed list. Turn this off to hide those lines; the key bindings still work."],
				["toggleDescriptionTrue"] = L["Showing key binding hints is now enabled."],
				["toggleDescriptionFalse"] = L["Showing key binding hints is now disabled."]
			},
			{
				["option"] = "AutoSellGreys",
				["tab"] = L["Vendor"],
				["section"] = L["Selling"],
				["cliCommands"] = { "sell", "sellgreys", "greys" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["label"] = L["Automatically sell greys"],
				["description"] = L["Automatically sell all grey items when interacting with a vendor.  Hold Shift while opening the vendor to skip selling that time.  On a gamepad, hold the left bumper while opening the vendor to skip selling that time.\n\nTyGear keeps greys it would equip as upgrades, quest items, greys the current vendor accepts as payment, greys vendors refuse to buy, and item IDs on the ignore list or the keep list.  It stops selling when the vendor doesn't buy items or you can't hold more gold.\n\nItems TyGear would sell are marked as junk for bag addons such as Baganator (choose TyGear as the junk source there) and for the default bags."],
				["toggleDescriptionTrue"] = L["Automatic selling of grey items is now enabled."],
				["toggleDescriptionFalse"] = L["Automatic selling of grey items is now disabled."],
				["togglePostHook"] = function() TyGearQueueVendorJunkRefresh() end
			},
			{
				["option"] = "WhiteGearSellMode",
				["tab"] = L["Vendor"],
				["section"] = L["Selling"],
				["dropdown"] = true,
				["options"] = TyGearWhiteGearSellModeChoices,
				["dropdownWidth"] = 180,
				["cliCommands"] = { "whitegearsell", "sellwhitegear", "sellwhites", "sellunsuitable", "unsuitablewhites", "whitegear" },
				["label"] = L["Common gear sell"],
				["description"] = L["Only sells common gear (weapons and armor). Choose Don't sell, Unsuitable only (common weapons and armor your class can't equip), or All common gear (including pieces you can equip).  Other common items such as trade goods and enchanting rods are never sold.  Hold Shift while opening the vendor to skip selling that time.  On a gamepad, hold the left bumper while opening the vendor to skip selling that time.\n\nTyGear keeps quest items, items the current vendor accepts as payment, items it would equip as upgrades, tabards, the ignore list, and the keep list.  Fishing poles and profession equipment are always kept.  A level requirement alone does not count as unsuitable, since you will be able to wear the item later.  It stops selling when the vendor doesn't buy items or you can't hold more gold.\n\nItems TyGear would sell are marked as junk for bag addons such as Baganator (choose TyGear as the junk source there) and for the default bags."],
				["dropdownPostHook"] = function() TyGearQueueVendorJunkRefresh() end
			},
			{
				["option"] = "VendorKeepList",
				["tab"] = L["Vendor"],
				["section"] = L["Keep"],
				["shouldUse"] = false, --Forever: Keep List tab; other clients: ignore section on the main options page
				["editBox"] = true,
				["label"] = L["Keep List"],
				["description"] = L["Item names or IDs separated by commas.  Greys and common items listed here are not sold. They can still fill an empty gear slot, but they are not treated as upgrades over gear you already wear.\n\nCommon selling only covers weapons and armor, so non-gear common items do not need to be listed. Profession weapons such as Skinning Knife, Mining Pick, Blacksmith Hammer, Arclight Spanner, and Herbalist's Spade are always kept and do not need to be listed. Every fishing pole is kept even if it is not listed here.\n\nShift-click an item while this box has focus to add it, or assign \"Toggle hovered item on ignore list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."],
				["editBoxPostHook"] = function() TyGearQueueVendorJunkRefresh() end
			},
			{
				["option"] = "KeepKeeperTahultPetItems",
				["tab"] = L["Vendor"],
				["section"] = L["Keep"],
				["shouldUse"] = false, --retail hosts this on the keep list; Oribos is not in WoW Forever
				["label"] = L["Keep greys needed for Keeper Ta'hult's pets"],
				["description"] = L["Don't sell the grey items that Keeper Ta'hult in Oribos takes as payment for the Baubleworm pets."],
				["toggleDescriptionTrue"] = L["Keeping greys needed for Keeper Ta'hult's pets is now enabled."],
				["toggleDescriptionFalse"] = L["Keeping greys needed for Keeper Ta'hult's pets is now disabled."],
				["togglePostHook"] = function() TyGearQueueVendorJunkRefresh() end
			},
			{
				["option"] = "KeepUnboundGreyGear",
				["tab"] = L["Vendor"],
				["section"] = L["Keep"],
				["shouldUse"] = false, --Forever: Keep List tab; other clients: ignore section on the main options page
				["label"] = L["Keep unbound grey gear"],
				["description"] = L["Don't sell grey weapons and armor which aren't soulbound, for example to sell them on the auction house instead."],
				["toggleDescriptionTrue"] = L["Keeping unbound grey gear is now enabled."],
				["toggleDescriptionFalse"] = L["Keeping unbound grey gear is now disabled."],
				["togglePostHook"] = function() TyGearQueueVendorJunkRefresh() end
			},
			{
				["option"] = "NeedList",
				["tab"] = L["Loot"],
				["section"] = L["Need List"],
				["shouldUse"] = not IS_WOW_FOREVER, --Forever uses the Need List Settings tab instead
				["editBox"] = true,
				["label"] = L["Need List"],
				["description"] = L["Item names or IDs separated by commas. Items listed here are always rolled NEED when they appear as group loot, even if they are not gear upgrades. Useful for crafting uncommons you keep needing in a dungeon.\n\nShift-click an item while this box has focus to add it, or assign \"Toggle hovered item on need list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list."]
			},
			{
				["option"] = "GreedList",
				["tab"] = L["Loot"],
				["section"] = L["Greed List"],
				["shouldUse"] = not IS_WOW_FOREVER, --Forever uses the Greed List Settings tab instead
				["editBox"] = true,
				["label"] = L["Greed List"],
				["description"] = L["Item names or IDs separated by commas. Items listed here are always rolled GREED when they appear as group loot, even if TyGear would otherwise NEED them as upgrades. Useful when you want a drop for the auction house or an alt instead of needing it.\n\nShift-click an item while this box has focus to add it, or assign \"Toggle hovered item on greed list\" in Key Bindings and press it while hovering an item. New items are added near the top of the list. The Need List wins if an item is on both lists."]
			},
			{
				["option"] = "Override",
				["tab"] = L["Evaluation"],
				["cliCommands"] = { "override" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["label"] = L["Override specialization"],
				["description"] = L["Override specialization with the specialization chosen in this dropdown.  If this is enabled, TyGear will evaluate gear by multiplying stats by the stat weights for the chosen specialization instead of the spec detected automatically.  This choice is saved for this character, so alts keep their own spec."],
				["toggleDescriptionTrue"] = L["Specialization overriding is now enabled.  TyGear will use the specialization selected in the dropdown for evaluating gear."],
				["toggleDescriptionFalse"] = L["Specialization overriding is now disabled.  TyGear will use your class and its detected specialization for evaluating gear.  Type \"/tg spec\" to check what specialization TyGear detects for your character."],
				["togglePostHook"] = function() TyGearUpdateBestItems() end,
				["child"] = {
					["option"] = "OverrideSpec",
					["options"] = TyGearGetOverrideSpecs,
					["label"] = "Override specialization",
					["description"] = "Override specialization with the spec chosen in this dropdown.  If this is enabled, TyGear will evaluate gear by multiplying stats by the stat weights for the chosen specialization instead of the specialization detected automatically.  This choice is saved for this character, so alts keep their own spec.",
					["dropdownPostHook"] = function() TyGearSetStatWeights() end
				}
			},
			{
				["option"] = "SecondarySpec",
				["tab"] = L["Evaluation"],
				["cliCommands"] = { "secondary", "offspec", "secondaryspec" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["label"] = L["Secondary specialization (offspec)"],
				["description"] = L["Optional secondary specialization for opportunistic offspec NEED rolls.  Main-spec rolling is unchanged: TyGear still NEEDs main-spec upgrades immediately and GREED otherwise.\n\nWhen this is enabled and a drop is not a main-spec upgrade, TyGear scores it with the secondary spec's stat weights against equipped gear that spec can use and against gear in your bags.  A bag piece counts when it is better than the worn piece.  If the drop is better than that gear for the slot, TyGear waits until the rest of the group greeds (or the roll is almost over), then rolls NEED.  If anyone else NEEDs, TyGear greeds instead.  Pick a different specialization than your main evaluation spec.  Saved per character."],
				["toggleDescriptionTrue"] = L["Secondary specialization offspec rolling is now enabled.  TyGear may NEED offspec upgrades for the selected secondary spec after the rest of the group greeds, compared with worn gear that spec can use and with bags."],
				["toggleDescriptionFalse"] = L["Secondary specialization offspec rolling is now disabled.  TyGear only uses main-spec weights for loot rolls."],
				["child"] = {
					["option"] = "SecondarySpecName",
					["options"] = TyGearGetOverrideSpecs,
					["label"] = "Secondary specialization",
					["description"] = "Secondary specialization used for offspec NEED when the rest of the group greeds and the drop beats worn and bag gear for that slot.",
					["dropdownPostHook"] = function() end
				}
			},
			{
				["option"] = "StatWeightSystem",
				["tab"] = L["Evaluation"],
				["section"] = L["Stat weights"],
				["dropdown"] = true,
				["cliCommands"] = { "weights", "statsystem", "statweights", "pawn", "usepawn", "flb", "foreverbis", "foreverlevelingbis" },
				["cliTrue"] = { "pawn", "enable", "on", "start" },
				["cliFalse"] = { "mythicsim", "mythic", "disable", "off", "stop" },
				["dropdownWidth"] = 250,
				-- Function so optional engines refresh faded/disabled state if the menu is rebuilt.
				["options"] = TyGearGetStatWeightSystemDropdownOptions,
				["label"] = L["Stat weight system"],
				["description"] = L["Choose which stat weight system TyGear uses to score gear.\n\nMythicSim (default): EP weights from mythicsim.com for WoW Forever specs. Healers and specs MythicSim does not publish still use TyGear's built-in profiles, then fall back to Pawn when those are missing and Pawn is installed.\n\nPawn: use a Pawn scale when Pawn is installed. TyGear looks for a scale named \"[class]: [spec]\" (example \"Paladin: Retribution\"); with \"Override specialization\" enabled, that class and spec are used instead. Visible Pawn scales are preferred. When Pawn is not loaded, that choice appears faded and cannot be selected, and Override Pawn scale stays hidden.\n\nForever Leveling BiS: use stat weights from the Forever Leveling BiS addon API (GetWeights only). TyGear still scores and equips with its own logic. When Forever Leveling BiS is not loaded, that choice appears faded and cannot be selected.\n\nPersonal Stat Weights: the numbers you enter on the Personal Stat Weights tab, for each spec of your class. Tooltips call that score \"TyGear: Personal score:\"."],
				["dropdownPostHook"] = function()
					TyGearSetStatWeightSystem(TyGearDB.StatWeightSystem)
				end
			},
			{
				["option"] = "OverridePawnScale",
				["tab"] = L["Evaluation"],
				["section"] = L["Stat weights"],
				-- Built only when Pawn is loaded; shown only while the stat weight system is Pawn.
				["shouldUse"] = TyGearIsPawnReady(),
				["cliCommands"] = { "scale", "overridepawn", "overridepawnscale" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["label"] = L["Override Pawn scale"],
				["description"] = L["Override the Pawn scale that would normally be automatically detected in \"[class]: [spec]\" format with the Pawn scale chosen in this dropdown.\n\nOnly shown when the stat weight system is set to Pawn."],
				["toggleDescriptionTrue"] = L["Overriding Pawn scale with the selected scale is now enabled."],
				["toggleDescriptionFalse"] = L["Overriding Pawn scale with the selected scale is now disabled."],
				["togglePostHook"] = function() TyGearUpdateBestItems() end,
				["child"] = {
					["option"] = "PawnScale",
					["options"] = (function() if PawnIsReady and PawnIsReady() then return TyGearGetPawnScales() end end)(),
					["label"] = "Pawn scale to use",
					["description"] = "Override the Pawn scale that would normally be automatically detected in \"[class]: [spec]\" format with the Pawn scale chosen in this dropdown.",
					["shouldUse"] = (PawnIsReady and PawnIsReady()),
					["dropdownPostHook"] = function(self, value)
						if TyGearDB.PawnScale and string.len(TyGearDB.PawnScale)>0 then
							local numMatches
							TyGearDB.PawnScale, numMatches = string.gsub(TyGearDB.PawnScale, "^Visible: ?", "", 1)
							if numMatches and numMatches == 0 then TyGearDB.PawnScale = string.gsub(TyGearDB.PawnScale, "^Hidden: ?", "", 1) end
							setDropdownText(TyGearPawnScaleDropdown, TyGearDB.PawnScale)
						end
						TyGearSetStatWeights()
					end
				}
			},
			{
				["option"] = "LockedGearSlots",
				["slotGrid"] = true,
				["tab"] = L["Evaluation"],
				["section"] = L["Locked gear slots"],
				["label"] = L["Locked gear slots"],
				["description"] = L["Checked slots are left alone: TyGear will not remove or equip items there. Scores are still evaluated for all slots."]
			},
			{
				["option"] = "ScoreBreakdownInTooltips",
				["tab"] = L["Tooltips"],
				["cliCommands"] = { "breakdown", "scorebreakdown" },
				["cliTrue"] = { "show", "enable", "on", "start" },
				["cliFalse"] = { "hide", "disable", "off", "stop" },
				["label"] = L["Show score breakdown"],
				["description"] = L["Show where an item's score comes from: the active weight source and spec, and each stat's value, weight, and points."],
				["toggleDescriptionTrue"] = L["Score breakdown is now enabled."],
				["toggleDescriptionFalse"] = L["Score breakdown is now disabled."]
			},
			{
				["option"] = "DebugInfoInTooltips",
				["tab"] = L["Tooltips"],
				["cliCommands"] = { "debuginfo", "debuginfointooltips", "test", "testmode", "rolltestmode" },
				["cliTrue"] = { "enable", "on", "start" },
				["cliFalse"] = { "disable", "off", "stop" },
				["label"] = L["Show debug info (%swarning%s: laggy!)"]:format(RED_FONT_COLOR_CODE, FONT_COLOR_CODE_CLOSE),
				["description"] = L["This is a test mode to show debug info, such as the real roll outcome if the item viewed dropped as a loot roll.  This is to help the developers find and fix bugs in TyGear.  You can use it to help too and report issues.\n\n%sWarning%s: laggy!"]:format(RED_FONT_COLOR_CODE, FONT_COLOR_CODE_CLOSE),
				["toggleDescriptionTrue"] = L["Debug info is now enabled. Info such as whether TyGear would \"%sNEED%s\" or \"%sGREED%s\" on an item will be shown.  (%swarning%s: laggy!)"]:format(GREEN_FONT_COLOR_CODE, FONT_COLOR_CODE_CLOSE, RED_FONT_COLOR_CODE, FONT_COLOR_CODE_CLOSE, RED_FONT_COLOR_CODE, FONT_COLOR_CODE_CLOSE),
				["toggleDescriptionFalse"] = L["Debug info is now disabled."]
			},
			{
				["option"] = "AllowedVerbosity",
				["tab"] = L["Chat"],
				["dropdown"] = true,
				["dropdownWidth"] = 160,
				["options"] = TyGearGetAllowedVerbosityOptions,
				["label"] = L["Chat verbosity"],
				["description"] = L["How much TyGear prints in chat.  0 (errors) prints only problems.  1 (info) also prints equip and roll decisions.  2 (details) adds spec changes and extra detail.  3 (debug) prints everything, including a line for every setting change."],
				["dropdownPostHook"] = function()
					TyGearSetAllowedVerbosity(TyGearDB.AllowedVerbosity)
				end
			}
		}

		if (not TyGearDB.LockedGearSlots) or (#TyGearDB.LockedGearSlots == 0) then
			TyGearDB.LockedGearSlots = TyGearGetDefaultLockedGearSlots()
		end
		optionsSetup(optionsTabs.menu)
		TyGearRefreshPawnOptionsVisibility()
		if optionsTabs.ignored and not optionsTabs.ignored.built then
			optionsTabs.ignored.built = true
			buildIgnoredGearListPage(optionsTabs.ignored)
			local function layoutIgnoredGearList()
				local width = math.max((optionsTabs.ignoredParent:GetWidth() or 0) - 30, 1)
				optionsTabs.ignored:SetWidth(width + 8)
				if optionsTabs.ignored.ignoredGearNote then
					optionsTabs.ignored.ignoredGearNote:SetWidth(math.max(width - 8, 100))
				end
				if TyGearRefreshIgnoredGearList then TyGearRefreshIgnoredGearList() end
				if optionsTabs.ignoredParent.UpdateScrollChildRect then
					optionsTabs.ignoredParent:UpdateScrollChildRect()
				end
			end
			optionsTabs.ignoredParent:HookScript("OnSizeChanged", layoutIgnoredGearList)
			layoutIgnoredGearList()
		end
		if optionsTabs.keep and not optionsTabs.keep.built then
			optionsTabs.keep.built = true
			buildKeepListPage(optionsTabs.keep)
			local function layoutKeepList()
				local width = math.max((optionsTabs.keepParent:GetWidth() or 0) - 30, 1)
				optionsTabs.keep:SetWidth(width + 8)
				if TyGearRefreshKeepList then TyGearRefreshKeepList() end
				if optionsTabs.keepParent.UpdateScrollChildRect then
					optionsTabs.keepParent:UpdateScrollChildRect()
				end
			end
			optionsTabs.keepParent:HookScript("OnSizeChanged", layoutKeepList)
			layoutKeepList()
		end
		if optionsTabs.need and not optionsTabs.need.built then
			optionsTabs.need.built = true
			buildNeedListPage(optionsTabs.need)
			local function layoutNeedList()
				local width = math.max((optionsTabs.needParent:GetWidth() or 0) - 30, 1)
				optionsTabs.need:SetWidth(width + 8)
				if optionsTabs.need.needListNote then
					optionsTabs.need.needListNote:SetWidth(math.max(width - 8, 100))
				end
				if optionsTabs.need.needListAddNote then
					optionsTabs.need.needListAddNote:SetWidth(math.max(width - 8, 100))
				end
				if TyGearRefreshNeedList then TyGearRefreshNeedList() end
				if optionsTabs.needParent.UpdateScrollChildRect then
					optionsTabs.needParent:UpdateScrollChildRect()
				end
			end
			optionsTabs.needParent:HookScript("OnSizeChanged", layoutNeedList)
			layoutNeedList()
		end
		if optionsTabs.greed and not optionsTabs.greed.built then
			optionsTabs.greed.built = true
			buildGreedListPage(optionsTabs.greed)
			local function layoutGreedList()
				local width = math.max((optionsTabs.greedParent:GetWidth() or 0) - 30, 1)
				optionsTabs.greed:SetWidth(width + 8)
				if TyGearRefreshGreedList then TyGearRefreshGreedList() end
				if optionsTabs.greedParent.UpdateScrollChildRect then
					optionsTabs.greedParent:UpdateScrollChildRect()
				end
			end
			optionsTabs.greedParent:HookScript("OnSizeChanged", layoutGreedList)
			layoutGreedList()
		end
		if TyGearRollSanityCheckMenu and not TyGearRollSanityCheckMenu.built then
			TyGearRollSanityCheckMenu.built = true
			TyGearBuildRollSanityCheckPage(TyGearRollSanityCheckMenu)
			local function layoutRollSanity()
				local width = math.max((TyGearRollSanityCheckMenuParent:GetWidth() or 0) - 30, 1)
				TyGearRollSanityCheckMenu:SetWidth(width + 8)
				if TyGearRollSanityCheckMenu.rollSanityNote then
					TyGearRollSanityCheckMenu.rollSanityNote:SetWidth(math.max(width - 8, 100))
				end
				if TyGearRefreshRollSanityCheck then TyGearRefreshRollSanityCheck() end
				if TyGearRollSanityCheckMenuParent.UpdateScrollChildRect then
					TyGearRollSanityCheckMenuParent:UpdateScrollChildRect()
				end
			end
			TyGearRollSanityCheckMenuParent:HookScript("OnSizeChanged", layoutRollSanity)
			layoutRollSanity()
		end
		if optionsTabs.personal and not optionsTabs.personal.built then
			optionsTabs.personal.built = true
			buildPersonalStatWeightsPage(optionsTabs.personal)
			local function layoutPersonalWeights()
				local width = math.max((optionsTabs.personalParent:GetWidth() or 0) - 30, 1)
				optionsTabs.personal:SetWidth(width + 8)
				if optionsTabs.personal.personalStatus then
					optionsTabs.personal.personalStatus:SetWidth(math.max(width - 40, 100))
				end
				if TyGearPersonalWeightEditors and TyGearPersonalWeightEditors.reflowStatus then
					TyGearPersonalWeightEditors.reflowStatus()
				end
				if optionsTabs.personal.layoutPersonalPage then
					optionsTabs.personal.layoutPersonalPage()
				end
				if optionsTabs.personalParent.UpdateScrollChildRect then
					optionsTabs.personalParent:UpdateScrollChildRect()
				end
			end
			optionsTabs.personalParent:HookScript("OnSizeChanged", layoutPersonalWeights)
			layoutPersonalWeights()
		end
		if IS_WOW_FOREVER then
			if optionsTabs.ignoredParent and not optionsTabs.ignoredParent.ignoreSectionHooked then
				optionsTabs.ignoredParent.ignoreSectionHooked = true
				optionsTabs.ignoredParent:HookScript("OnShow", function()
					if TyGearRefreshIgnoreSection then TyGearRefreshIgnoreSection() end
				end)
			end
		elseif not optionsTabs.menuParent.ignoreSectionHooked then
			optionsTabs.menuParent.ignoreSectionHooked = true
			optionsTabs.menuParent:HookScript("OnShow", function()
				if TyGearRefreshIgnoreSection then TyGearRefreshIgnoreSection() end
			end)
		end

		hooksecurefunc("GetQuestReward", function() TyGearQueueLocalUpdate() end)

		TyGearQueueLocalUpdate()

		optionsTabs.menu:UnregisterAllEvents()
		optionsTabs.menu:SetScript("OnEvent", nil)

		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"START_LOOT_ROLL")
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"CONFIRM_LOOT_ROLL")
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"CHAT_MSG_LOOT")
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"LOOT_OPENED")                  --record loot slots and start a fresh window before self-loot chat
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"LOOT_CLOSED")                  --CHAT_MSG_LOOT can arrive after close; wait, then scan if the line never comes
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"PLAYER_REGEN_ENABLED")         --flush upgrade scans deferred while in combat
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"EQUIP_BIND_CONFIRM")
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"EQUIP_BIND_TRADEABLE_CONFIRM") --Fires when the player tries to equip a soulbound item that can still be traded to eligible players
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"MERCHANT_SHOW")                  --snapshot bags and watch buys; a visit alone is not a gear upgrade
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"MERCHANT_CLOSED")              --Purchases produce no CHAT_MSG_LOOT; scan only if gear or an unclear item was bought
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"PLAYER_LEVEL_UP")              --Items with a level requirement become usable without any loot event
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"PLAYER_EQUIPMENT_CHANGED")     --Fires when equipment is equipped or unequipped from the player, excluding bags
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"BAG_CONTAINER_UPDATE")         --Fires when bags are equipped or unequipped from the player
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"PLAYER_SPECIALIZATION_CHANGED")
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"CHARACTER_POINTS_CHANGED")
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"PLAYER_TALENT_UPDATE")
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"TRAIT_CONFIG_UPDATED")
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"TRAIT_NODE_CHANGED")
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"TRAIT_TREE_CURRENCY_INFO_UPDATED")
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"CONFIRM_DISENCHANT_ROLL")
		pcall(TyGearFrame.RegisterEvent,TyGearFrame,"ADDON_LOADED")                 --late-loaded Baganator/Bagnon junk and upgrade plugins

		TyGearSetupVendorJunkIntegrations()

		-- OnUpdate is enabled only while the action queue has work (see TyGearEnsureMainLoop)
		TyGearEnsureMainLoop()
	end
end)

_G["SLASH_TyGear1"] = "/TyGear"
_G["SLASH_TyGear2"] = "/tygear"
_G["SLASH_TyGear3"] = "/tg"
SlashCmdList["TyGear"] = function(msg)
	param1, param2, param3, param4, param5 = msg:match("([^%s,]*)[%s,]*([^%s,]*)[%s,]*([^%s,]*)[%s,]*([^%s,]*)[%s,]*([^%s,]*)[%s,]*")
	if (not param1) then param1 = "" end
	if (not param2) then param2 = "" end
	if (not param3) then param3 = "" end
	if (not param4) then param4 = "" end
	if (not param5) then param5 = "" end
	if (param1 == "enable" or param1 == "on" or param1 == "start") then
		TyGearToggleEnabled(true)
	elseif (param1 == "disable" or param1 == "off" or param1 == "stop") then
		TyGearToggleEnabled(false)
	elseif (param1 == "toggle" or param1 == "gear" or param1 == "equip") then
		local force = nil
		if param2 == "enable" or param2 == "on" or param2 == "start" then
			force = true
		elseif param2 == "disable" or param2 == "off" or param2 == "stop" then
			force = false
		end
		TyGearToggleEnabled(force)
	elseif (param1 == "scan") then
		TyGearScan()
	elseif (param1 == "spec") then
		local localizedRealClass, realClass, realSpec, realClassID = TyGearDetectClassAndSpec()
		local localizedOverrideClass, overrideClass, overrideSpec, overrideClassID = TyGearGetClassAndSpec()
		local usingPawn = TyGearUsingPawn()
		local weightSystem = TyGearGetStatWeightSystem()
		local pawnScaleName = ""
		local pawnScaleLocalizedName = ""
		if usingPawn then
			pawnScaleName, pawnScaleLocalizedName = TyGearGetPawnScaleName()
		end
		TyGearPrint("TyGear: Looks like you are a"..(realSpec:find("^[AEIOUaeiou]") and "n " or " ")..RAID_CLASS_COLORS[realClass]:WrapTextInColorCode(realSpec.." "..localizedRealClass).."."..((usingPawn or (TyGearCharDB.Override and ((realClassID ~= overrideClassID) or (realSpec ~= overrideSpec)))) and ("  However, TyGear is using "..(usingPawn and ("Pawn scale \""..PawnGetScaleColor(pawnScaleName)..(pawnScaleLocalizedName or pawnScaleName)..FONT_COLOR_CODE_CLOSE.."\"") or (RAID_CLASS_COLORS[overrideClass]:WrapTextInColorCode(overrideSpec.." "..localizedOverrideClass).." weights")).." for gear evaluation due to the \""..(usingPawn and "Stat weight system: Pawn" or "Override specialization").."\" option.") or "").."  Stat weight system: "..weightSystem..(TyGearCurrentWeightSource and (" ("..TyGearCurrentWeightSource.." weights)") or "")..".  TyGear is using weapons value \""..weapons.."\" from \""..((TyGearCharDB.Override and ((realClassID ~= overrideClassID) or (realSpec ~= overrideSpec))) and (RAID_CLASS_COLORS[overrideClass]:WrapTextInColorCode(overrideSpec.." "..localizedOverrideClass)) or (RAID_CLASS_COLORS[realClass]:WrapTextInColorCode(realSpec.." "..localizedRealClass))).."\" to determine which weapons are valid.  CanDualWield() returns \""..(CanDualWield() and "true" or "false").."\".", 0) 
		if IS_WOW_FOREVER and (not TyGearCharDB.Override) and realSpec == "None" then
			TyGearPrint("TyGear: No talent points spent, so TyGear uses the general class profile.  Spend points in a talent tree, or enable \"Override specialization\", to use a healer, tank, or focused damage profile.", 0)
		end
		if TyGearIsSecondarySpecActive and TyGearIsSecondarySpecActive() then
			local secLocalized, secClass, secSpec = TyGearGetSecondaryClassAndSpec()
			TyGearPrint("TyGear: Secondary specialization (offspec) is "..RAID_CLASS_COLORS[secClass]:WrapTextInColorCode(secSpec.." "..secLocalized)..".  TyGear may NEED offspec upgrades for that spec after the rest of the group greeds, compared with worn gear that spec can use and with bags.", 0)
		elseif TyGearCharDB and TyGearCharDB.SecondarySpec then
			TyGearPrint("TyGear: Secondary specialization is enabled but matches main-spec weights, so offspec rolling is inactive.  Choose a different secondary specialization.", 0)
		end
	elseif (param1 == "verbosity") or (param1 == "allowedverbosity") then
		TyGearSetAllowedVerbosity(param2)
	elseif ((param1 == "setspec") or
	(param1 == "overridespec") or
	(param1 == "overridespecialization") or
	(param1 == "specoverride")) then
		local params = param2..(string.len(param3)>0 and " "..param3 or "")..(string.len(param4)>0 and " "..param4 or "")..(string.len(param5)>0 and " "..param5 or "")
		params = string.gsub(params, "^%s*(.-)%s*$", "%1")
		local playerClass = UnitClassBase("player")
		local playerLocalized = TyGearClassList[playerClass]
		local localizedClassName, spec = string.match(params, "^\"?([^:\"]-): ([^:\"]+)\"?$")
		if not spec then
			spec = string.match(params, "^\"?([^\"]+)\"?$")
			localizedClassName = playerLocalized
		end
		local class = TyGearReverseClassList[localizedClassName]
		local hasWeights = class and spec and (TyGearGetInternalWeighting(class, spec) ~= nil or (TyGearGetWeightSpecNames(class)[spec] ~= nil))
		if hasWeights and class == playerClass then
			local overridespec = playerLocalized..": "..spec
			TyGearCharDB.OverrideSpec = overridespec
			if TyGearOverrideSpecDropdown then
				TyGearOverrideSpecDropdown:SetValue(overridespec)
			end
			TyGearPrint("TyGear: "..(TyGearCharDB.Override and "" or "While \"Override specialization\" is enabled, ").."TyGear will now use "..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec).." weights to evaluate gear.",0)
		else
			TyGearPrint("TyGear: Unrecognized command. Usage: \"/tg overridespec [spec]\" (example: \"/tg overridespec Combat\"). Specs are limited to your class.",0)
		end
	elseif ((param1 == "pawnscale") or
	(param1 == "setpawnscale") or
	(param1 == "setscale") or
	(param1 == "scaleoverride")) then
		-- TyGearItemInfoCache = {}
		if PawnIsReady then
			if PawnIsReady() then
				local userPawnScaleName = param2..(string.len(param3)>0 and " "..param3 or "")..(string.len(param4)>0 and " "..param4 or "")..(string.len(param5)>0 and " "..param5 or "")
				if string.len(userPawnScaleName) == 0 then
					TyGearPrint("TyGear: Usage: \"/tg pawnscale [Pawn scale name]\" (example: \"/tg pawnscale Hunter: Beast Mastery\")",0)
					return
				end
				local truePawnScaleName, pawnScaleLocalizedName = TyGearGetPawnScaleName(userPawnScaleName)
				if PawnDoesScaleExist(truePawnScaleName) then
					TyGearDB.PawnScale = userPawnScaleName
					if TyGearPawnScaleDropdown then
						setDropdownText(TyGearPawnScaleDropdown, TyGearDB.PawnScale)
					end

					TyGearPrint("TyGear: "..((TyGearGetStatWeightSystem() == TyGearStatWeightSystemPawn) and "" or "While the stat weight system is set to Pawn, ").."TyGear will now use the \""..PawnGetScaleColor(truePawnScaleName)..(pawnScaleLocalizedName or truePawnScaleName)..FONT_COLOR_CODE_CLOSE.."\" Pawn scale to evaluate gear.",0)
				else
					TyGearPrint("TyGear: According to Pawn, a Pawn scale named \""..userPawnScaleName.."\" does not exist.",0)
				end
			else
				TyGearPrint("TyGear: Pawn is not ready yet.",0)
			end
		else
			TyGearPrint("TyGear: "..L["Pawn is not installed."],0)
		end
	elseif (param1 == "fakedrop") or (param1 == "fake") or (param1 == "simdrop") or (param1 == "simulatedrop") then
		TyGearHandleFakeDropCommand(param2, param3)
	elseif (param1 == "sanity") or (param1 == "sanitycheck") or (param1 == "rollsanity") then
		TyGearOpenRollSanityCheck()
	elseif (param1 == "") then
		if InCombatLockdown() then
			--opening the settings panel is a restricted action in combat on modern clients
			TyGearPrint("TyGear: The options menu can't be opened in combat.  Type \"/tg\" again after combat.", 0)
		elseif Settings and Settings.OpenToCategory then
			local categoryID = optionsTabs.category and optionsTabs.category.GetID and optionsTabs.category:GetID()
			if not categoryID then
				--category registered natively: find it by the name it was registered with
				for _, category in next, SettingsPanel:GetAllCategories() do
					if category.name == optionsTabs.menuParent.name then
						assert(not categoryID, 'found multiple instances of the same category')
						categoryID = category:GetID()
					end
				end
			end
			Settings.OpenToCategory(categoryID)
		else
			if not InterfaceAddOnsList_Update then
				InterfaceOptionsFrame_OpenToCategory(optionsTabs.menu)
			end
			InterfaceOptionsFrame_OpenToCategory(optionsTabs.menu)
		end
	else
		shouldPrintHelp = true
	end
end

function TyGearPrintHelp()
	TyGearPrint("TyGear: "..((param1 == "help") and "" or "Unrecognized command.  ").."Recognized commands (also /tygear):", 0)
	TyGearPrint("TyGear:    '/tg': options menu, including Ignore for equipment slots and items"..(IS_WOW_FOREVER and (", the Ignored List, Keep List, Need List, Greed List, and Roll Sanity Check tabs") or "")..", and the Personal Stat Weights tab", 0)
	TyGearPrint("TyGear:    '/tg help': command line help", 0)
	TyGearPrint("TyGear:    '/tg scan': scan all bags for gear upgrades", 0)
	TyGearPrint("TyGear:    '/tg spec': get name of current talent specialization", 0)
	TyGearPrint("TyGear:    '/tg fakedrop <itemID>': simulate a group loot roll for testing (also /tg fake); '/tg fakedrop clear' dismisses it", 0)
	if IS_WOW_FOREVER then
		TyGearPrint("TyGear:    '/tg sanity': open Roll Sanity Check (sample drops and what TyGear would roll)", 0)
	end
	TyGearPrint("TyGear:    '/tg [gear/toggle]/[enable/on/start]/[disable/off/stop]': toggle automatic gearing (uncommon soul-binding cells; disable clears all rarity cells)", 0)
	TyGearPrint("TyGear:    '/tg chime [enable/on/start]/[disable/off/stop]': toggle the sound played when an upgrade is equipped", 0)
	TyGearPrint("TyGear:    '/tg roll [upgrade/need/off]: set or cycle uncommon gear roll (Need if upgrade / Always Need / Don't roll)", 0)
	TyGearPrint("TyGear:    '/tg bind [enable/on/start]/[disable/off/stop]': toggle automatic equipping and soul-binding for both uncommon bind types", 0)
	TyGearPrint("TyGear:    '/tg [bindcraftedgreens/bindcraftedblues/bindcraftedepics] [enable/on/start]/[disable/off/stop]': toggle automatic equipping of crafted bind-on-equip gear", 0)
	TyGearPrint("TyGear:    '/tg neverneed [enable/on/start]/[disable/off/stop]': toggle preventing automatically rolling NEED", 0)
	TyGearPrint("TyGear:    '/tg tooltip [toggle/show/hide]': toggle showing score", 0)
	TyGearPrint("TyGear:    '/tg reasons [toggle/show/hide]': toggle showing won't-auto-equip reasons", 0)
	TyGearPrint("TyGear:    '/tg bindinghints [toggle/show/hide]': toggle key binding hints", 0)
	TyGearPrint("TyGear:    '/tg compare [enable/on/start]/[disable/off/stop]': toggle always comparing gear", 0)
	TyGearPrint("TyGear:    '/tg override [enable/on/start]/[disable/off/stop]': toggle specialization override", 0)
	TyGearPrint("TyGear:    '/tg overridespec [spec]': set override spec for your class (example: \"/tg overridespec Combat\")",0)
	TyGearPrint("TyGear:    '/tg weights [mythicsim/pawn/personal]': choose MythicSim (default), Pawn, or Personal Stat Weights", 0)
	TyGearPrint("TyGear:    '/tg pawn [enable/on/start]/[disable/off/stop]': same as weights; on selects Pawn, off selects MythicSim", 0)
	TyGearPrint("TyGear:    '/tg pawnscale [Pawn scale name]': set Pawn scale override to the specifed Pawn scale", 0)
	TyGearPrint("TyGear:    '/tg sell [enable/on/start]/[disable/off/stop]': toggle automatic selling of grey items", 0)
	TyGearPrint("TyGear:    '/tg whitegearsell [off/unsuitable/all]: set or cycle common gear selling (Don't sell / Unsuitable only / All common gear)", 0)
	TyGearPrint("TyGear:    '/tg verbosity [0/1/2/3]': set allowed verbosity level; valid levels are: 0 ("..TyGearGetAllowedVerbosityName(0).."), 1 ("..TyGearGetAllowedVerbosityName(1).."), 2 ("..TyGearGetAllowedVerbosityName(2).."), 3 ("..TyGearGetAllowedVerbosityName(3)..")", 0)
	TyGearPrint("TyGear:    Key Bindings → TyGear: the ignore list key keeps the hovered item and skips evaluation; the need list key forces NEED; the greed list key forces GREED", 0)
	TyGearPrint("TyGear: Fork of AutoGear by Synthetikaryote and BujuArena. Original: https://github.com/BujuArena/AutoGear (CC BY-NC-SA 4.0).", 0)
end

function TyGearSetAllowedVerbosity(allowedverbosity)
	allowedverbosity = tonumber(allowedverbosity)
	if type(allowedverbosity) ~= "number" then
		TyGearPrint("TyGear: The current allowed verbosity level is "..tostring(TyGearDB.AllowedVerbosity).." ("..TyGearGetAllowedVerbosityName(TyGearDB.AllowedVerbosity).."). Valid levels are: 0 ("..TyGearGetAllowedVerbosityName(0).."), 1 ("..TyGearGetAllowedVerbosityName(1).."), 2 ("..TyGearGetAllowedVerbosityName(2).."), 3 ("..TyGearGetAllowedVerbosityName(3)..").", 0)
		return
	end

	if allowedverbosity < 0 or allowedverbosity > 3 then
		TyGearPrint("TyGear: That is an invalid allowed verbosity level. Valid levels are: 0 ("..TyGearGetAllowedVerbosityName(0).."), 1 ("..TyGearGetAllowedVerbosityName(1).."), 2 ("..TyGearGetAllowedVerbosityName(2).."), 3 ("..TyGearGetAllowedVerbosityName(3)..").", 0)
		return
	else
		TyGearDB.AllowedVerbosity = allowedverbosity
		local dropdown = _G["TyGearAllowedVerbosityDropdown"]
		if dropdown then
			setDropdownText(dropdown, TyGearGetAllowedVerbosityLabel(allowedverbosity))
		end
		TyGearPrint("TyGear: Allowed verbosity level is now: "..tostring(TyGearDB.AllowedVerbosity).." ("..TyGearGetAllowedVerbosityName(TyGearDB.AllowedVerbosity)..").", 0)
	end
end

function TyGearGetContainerItemInfo(bagIndex, bagSlot)
	--Forever/Mainline: GetContainerItemInfo returns a ContainerItemInfo table (same as C_Container).
	--Classic Era multi-return is texture, count, locked, quality, readable, lootable, link.
	--Returns count, locked, link, quality, itemID. Quality/itemID help junk marks when GetItemInfo is still empty.
	local info
	if C_Container and C_Container.GetContainerItemInfo then
		info = C_Container.GetContainerItemInfo(bagIndex, bagSlot)
	elseif GetContainerItemInfo then
		local a, b, c, d, e, f, g = GetContainerItemInfo(bagIndex, bagSlot)
		if type(a) == "table" then
			info = a
		elseif g then
			return b, c, g, d, nil
		end
	end
	if info then
		return info.stackCount, info.isLocked, info.hyperlink, info.quality, info.itemID
	end
end

function TyGearOnDetectedSpecChanged()
	local hadSpec = TyGearCachedSpec ~= nil
	local previousSpec = TyGearCachedSpec
	TyGearInvalidatePerformanceCaches()
	if TyGearSetStatWeights then TyGearSetStatWeights() end
	if TyGearRefreshActiveSpecCallout then TyGearRefreshActiveSpecCallout() end
	local localizedClass, class, spec = TyGearGetClassAndSpec()
	if hadSpec and spec ~= previousSpec and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] then
		TyGearPrint("TyGear: Talent specialization changed.  Considering all items for gear that's better suited for "..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass)..".", 2)
		if TyGearConsiderAllItems then TyGearConsiderAllItems() end
	end
end

TyGearFrame:SetScript("OnEvent", function (this, event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, ...)

	if (event == "PLAYER_SPECIALIZATION_CHANGED" and arg1 == "player")
	or event == "CHARACTER_POINTS_CHANGED"
	or event == "PLAYER_TALENT_UPDATE"
	or event == "TRAIT_CONFIG_UPDATED"
	or event == "TRAIT_NODE_CHANGED"
	or event == "TRAIT_TREE_CURRENCY_INFO_UPDATED" then
		TyGearOnDetectedSpecChanged()
	elseif event == "PLAYER_EQUIPMENT_CHANGED" then
		-- Only refresh the changed equipped slot; avoid a full bag tooltip rescan per equip event
		TyGearMarkBestItemsDirty()
		TyGearEquippedParsedBySlot[arg1] = nil
		TyGearHandleEquipmentChanged(arg1)
		--re-evaluate junk/upgrade marks: worn upgrades can free bag whites that were treated as upgrades
		TyGearQueueVendorJunkRefresh()
		TyGearQueueUpgradeRefresh()
		if TyGearRefreshIgnoreSection then
			local ignoreShown = (TyGearOptionsMenuScrollFrame and TyGearOptionsMenuScrollFrame:IsShown())
				or (TyGearIgnoredGearListMenuScrollFrame and TyGearIgnoredGearListMenuScrollFrame:IsShown())
			if ignoreShown then
				TyGearRefreshIgnoreSection()
			end
		end
	elseif event == "BAG_CONTAINER_UPDATE" then
		TyGearMarkBestItemsDirty()
		TyGearQueueLocalUpdate()
		if TyGearRefreshIgnoreSection then
			local ignoreShown = (TyGearOptionsMenuScrollFrame and TyGearOptionsMenuScrollFrame:IsShown())
				or (TyGearIgnoredGearListMenuScrollFrame and TyGearIgnoredGearListMenuScrollFrame:IsShown())
			if ignoreShown then
				TyGearRefreshIgnoreSection()
			end
		end
	elseif event == "BAG_UPDATE" then
		--registered while auto-sell or Baganator upgrade marks are active; not a full gear scan
		TyGearMarkBestItemsDirty()
		TyGearQueueVendorJunkRefresh()
		TyGearQueueUpgradeRefresh()
	elseif event == "LOOT_OPENED" then
		-- Read loot slots while they are still in the window. Chat can arrive after close.
		if TyGearBeginLootWindow then
			TyGearBeginLootWindow()
		elseif TyGearResetLootWindowScanState then
			TyGearResetLootWindowScanState()
		end
	elseif event == "LOOT_CLOSED" then
		-- Backup for loot that never yields a usable CHAT_MSG_LOOT (secret/tainted classify failures,
		-- Forever loot UI quirks). Coalesces with any scan already requested from CHAT_MSG_LOOT.
		-- A window whose self-loot lines were all known non-gear does not need that full scan.
		-- LOOT_CLOSED can fire before that chat line, so an empty record waits instead of scanning.
		local closeResult = "scan"
		if TyGearHandleLootClosed then
			closeResult = TyGearHandleLootClosed()
		else
			TyGearRequestUpgradeScan()
		end
		if closeResult == "wait" then
			local function finishMissingLootLine()
				if TyGearLootCloseChatTimedOut then TyGearLootCloseChatTimedOut() end
			end
			if C_Timer and C_Timer.After then
				C_Timer.After(1, finishMissingLootLine)
			else
				finishMissingLootLine()
			end
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		TyGearFlushPendingUpgradeScan()
	elseif event == "MERCHANT_CLOSED" then
		TyGearStopSellingGreys()
		TyGearMarkBestItemsDirty()
		TyGearQueueVendorJunkRefresh()
		TyGearQueueUpgradeRefresh()
		-- Purchases do not print CHAT_MSG_LOOT. Wait a moment so bag contents settle, then
		-- scan only if gear was bought or the purchase could not be classified.
		local closeResult = "scan"
		if TyGearHandleMerchantClosed then
			closeResult = TyGearHandleMerchantClosed()
		else
			TyGearRequestUpgradeScan()
		end
		if closeResult == "wait" then
			local function finishMerchantClose()
				if TyGearFinishMerchantClose then TyGearFinishMerchantClose() end
			end
			if C_Timer and type(C_Timer.After) == "function" then
				C_Timer.After(0.3, finishMerchantClose)
			else
				finishMerchantClose()
			end
		end
	elseif event == "PLAYER_LEVEL_UP" then
		-- Level gates in cached parses (Within5levels / requires level) go stale.
		TyGearWipeTable(TyGearItemInfoByLink)
		TyGearWipeTable(TyGearEquippedParsedBySlot)
		TyGearMarkBestItemsDirty()
		-- Items with a level requirement become usable without any loot or buy event.
		TyGearRequestUpgradeScan()
	elseif event == "UI_ERROR_MESSAGE" then
		--in client versions before the original 7.0.3, the message is the only arg; in later mainline clients, and in classic clients since 1.13.2, a message type is the first arg
		TyGearHandleSellingError((type(arg1) == "string") and arg1 or arg2)
	elseif event == "START_LOOT_ROLL" then
		local link = GetLootRollItemLink(arg1)
		TyGearHandleLootRoll(link, arg1)
	elseif event == "CONFIRM_LOOT_ROLL" or event == "CONFIRM_DISENCHANT_ROLL" then
		ConfirmLootRoll(arg1, arg2)
	elseif event == "CHAT_MSG_LOOT" then --when receiving a new item
		local message = arg1
		-- Track greed/need/pass from others while waiting on an offspec NEED opportunity.
		if TyGearHandleLootRollDecisionMessage then
			pcall(TyGearHandleLootRollDecisionMessage, message)
		end
		if TyGearHandleLootChat then
			TyGearHandleLootChat(message)
		else
			if TyGearRecordLootWindowChat then TyGearRecordLootWindowChat(message) end
			if TyGearLootChatShouldRequestUpgradeScan(message) then
				TyGearRequestUpgradeScan()
			else
				TyGearQueueVendorJunkRefresh()
				TyGearQueueUpgradeRefresh()
			end
		end
	elseif (event == "EQUIP_BIND_CONFIRM") or
	(event == "EQUIP_BIND_REFUNDABLE_CONFIRM") or
	(event == "EQUIP_BIND_TRADEABLE_CONFIRM") then
		local cursorLocation = C_Cursor and C_Cursor.GetCursorItem and C_Cursor.GetCursorItem()
		local cursorItem = TyGearCreateFromItemLocation(cursorLocation)
		local rarity = cursorItem and cursorItem.GetItemQuality and cursorItem:GetItemQuality()
		if rarity == nil then return end
		local link = cursorItem.GetItemLink and cursorItem:GetItemLink()
		local boe, bop = TyGearBindFlagsFromLink(link)
		local cursorItemID = (type(link) == "string") and tonumber(string.match(link, "item:(%d+)")) or nil
		-- Crafted BoE must not fall through to the BoE cell. Maker line (or this-login
		-- crafted session state) selects the Crafted column; prompt Equip still allows.
		local madeBy = TyGearMadeByFromItemLocation and TyGearMadeByFromItemLocation(cursorLocation)
		local isCrafted = TyGearIsUnboundCraftedBindCandidate(rarity, boe, madeBy)
			or TyGearItemIDKnownAsCraftedSession(cursorItemID)
		if TyGearShouldAutoConfirmEquipBind(rarity, boe, bop, isCrafted, cursorItemID) then
			EquipPendingItem(arg1)
		else
			-- Soul-binding cell is off for this bind type. Drop matching TyGear equips so
			-- the rest of an equipbatch can finish. Only hide the Blizzard dialog when
			-- TyGear itself owns the pending equip — player clicks / drag-equip keep the
			-- confirmation so they can Accept and soulbind manually.
			if TyGearHandleRefusedEquipBind then
				TyGearHandleRefusedEquipBind(cursorItemID, link, rarity, boe, bop, event)
			end
		end
	elseif event == "MERCHANT_SHOW" then
		if TyGearBeginMerchantSession then TyGearBeginMerchantSession() end
		TyGearQueueVendorJunkRefresh()
		TyGearQueueUpgradeRefresh()
		if (TyGearDB.AutoSellGreys == true)
		or TyGearWhiteGearSellModeSells(TyGearDB.WhiteGearSellMode) then
			TyGearStartSellingGreys()
		end
	elseif event == "ADDON_LOADED" then
		if ((arg1 == "Baganator") or (arg1 == "Bagnon")) and TyGearDB then
			TyGearSetupVendorJunkIntegrations()
		end
	else
		if TyGearDB.AllowedVerbosity and TyGearDB.AllowedVerbosity >= 3 then
			TyGearPrint("TyGear: event fired: "..event, 3)
		end
	end
end)

-- Pending offspec NEED rolls: wait until the rest of the group greeds (or the timer is almost up).
TyGearPendingOffspecRolls = TyGearPendingOffspecRolls or {}

function TyGearIsSecondarySpecEnabled()
	return TyGearCharDB and TyGearCharDB.SecondarySpec and TyGearCharDB.SecondarySpecName and TyGearCharDB.SecondarySpecName ~= ""
end

function TyGearGetSecondaryClassAndSpec()
	if not TyGearIsSecondarySpecEnabled() then return end
	return TyGearParseClassSpecString(TyGearCharDB.SecondarySpecName)
end

-- Active when secondary is enabled and resolves to a different class/spec than main evaluation.
function TyGearIsSecondarySpecActive()
	local localizedClass, class, spec, classID = TyGearGetSecondaryClassAndSpec()
	if not class then return end
	local _, mainClass, mainSpec = TyGearGetClassAndSpec()
	if class == mainClass and spec == mainSpec then return end
	return localizedClass, class, spec, classID
end

function TyGearEmptyGearSlotInfo()
	return { empty = 1, name = "nothing" }
end

-- Offspec compares against worn gear the secondary spec can use, then bags.
-- Re-read equipped items so scores use the secondary weights already applied.
-- Worn gear the secondary spec cannot use does not block a usable drop.
function TyGearSeedOffspecBestItemsFromEquipped()
	if TyGearUpdateEquippedItems then
		TyGearUpdateEquippedItems()
	end
	TyGearResetBestItemsFromEquipped()
	for invSlot, data in pairs(TyGearBestItems) do
		local info = data and data.info
		if info and (not info.empty) and info.unusable then
			TyGearBestItems[invSlot] = {
				info = TyGearEmptyGearSlotInfo(),
				score = 0,
			}
		end
	end
end

function TyGearWouldNeedFromBestItems()
	if not TyGearBestItems then return end
	for invSlot = INVSLOT_FIRST_EQUIPPED, TyGearLastManagedGearSlot do
		if TyGearIsManagedGearSlot(invSlot) and TyGearBestItems[invSlot] then
			if (TyGearBestItems[invSlot].rollOn and
			((invSlot ~= INVSLOT_MAINHAND and invSlot ~= INVSLOT_OFFHAND) or TyGearIs1hWorthwhile(invSlot)) and
			(invSlot ~= INVSLOT_TABARD or TyGearIsBest2hBetterThanBestMainAndOff())) then
				return 1
			end
		end
	end
end

-- Score the roll item with secondary weights against usable equipped gear and bags.
-- Restores main weights afterward.
function TyGearIsSecondaryBagUpgrade(rollItemInfo)
	local localizedClass, class, spec, classID = TyGearIsSecondarySpecActive()
	if not (class and rollItemInfo and rollItemInfo.isGear) then return end

	local savedWeighting = TyGearCurrentWeighting
	local savedWeightSource = TyGearCurrentWeightSource
	local savedWeightingKey = TyGearWeightingCacheKey
	local savedWeapons = weapons
	local savedBestItems = TyGearBestItems
	local savedBestAlready = TyGearBestItemsAlreadyAdded
	local savedTemp = TyGearTemporarySpecOverride
	local savedClassKey = TyGearClassSpecCacheKey
	local savedCachedLocalized = TyGearCachedClassLocalized
	local savedCachedClass = TyGearCachedClass
	local savedCachedSpec = TyGearCachedSpec
	local savedCachedClassID = TyGearCachedClassID

	local ok, isUpgrade = pcall(function()
		TyGearTemporarySpecOverride = {
			localizedClass = localizedClass,
			class = class,
			spec = spec,
			classID = classID,
		}
		TyGearWeightingCacheKey = nil
		TyGearSetStatWeights()
		if not TyGearCurrentWeighting then return end
		TyGearWipeTable(TyGearScoreCache)
		TyGearSeedOffspecBestItemsFromEquipped()
		TyGearScanBagsForBestItems()
		TyGearConsiderItem(rollItemInfo, nil, nil, 1)
		return TyGearWouldNeedFromBestItems()
	end)

	TyGearTemporarySpecOverride = savedTemp
	TyGearCurrentWeighting = savedWeighting
	TyGearCurrentWeightSource = savedWeightSource
	TyGearWeightingCacheKey = savedWeightingKey
	weapons = savedWeapons
	TyGearBestItems = savedBestItems
	TyGearBestItemsAlreadyAdded = savedBestAlready
	TyGearClassSpecCacheKey = savedClassKey
	TyGearCachedClassLocalized = savedCachedLocalized
	TyGearCachedClass = savedCachedClass
	TyGearCachedSpec = savedCachedSpec
	TyGearCachedClassID = savedCachedClassID
	TyGearWipeTable(TyGearScoreCache)
	-- Secondary scan may have cached parses under the offspec; drop them for main-spec use.
	TyGearWipeTable(TyGearItemInfoByLink)
	TyGearWipeTable(TyGearEquippedParsedBySlot)
	TyGearApplyWeaponsPreference()

	if not ok then
		TyGearPrint("TyGear: Secondary spec bag check failed: "..tostring(isUpgrade), 0)
		return
	end
	return isUpgrade and true or nil
end

function TyGearGetLootRollDecisionPatterns()
	if TyGearLootRollDecisionPatterns then return TyGearLootRollDecisionPatterns end
	-- Parentheses discard gsub's replacement count; as the last arg to table.insert that
	-- count would become a position and error with "number expected, got string".
	local function escapePattern(text)
		return (text:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
	end
	local function toPattern(global)
		if type(global) ~= "string" then return end
		-- Forever LOOT_ROLL_* strings look like:
		--   "|HlootHistory:%d|h[Loot]|h: %s has selected Need for: %s"
		-- Convert printf %s → capture and %d → digits so player/item stay the first two captures.
		local parts = {}
		local pos = 1
		while true do
			local sS, eS = string.find(global, "%%s", pos, true)
			local sD, eD = string.find(global, "%%d", pos, true)
			local s, e, kind
			if sS and ((not sD) or sS <= sD) then
				s, e, kind = sS, eS, "s"
			elseif sD then
				s, e, kind = sD, eD, "d"
			end
			if not s then
				parts[#parts + 1] = escapePattern(string.sub(global, pos))
				break
			end
			parts[#parts + 1] = escapePattern(string.sub(global, pos, s - 1))
			if kind == "s" then
				parts[#parts + 1] = "(.+)"
			else
				parts[#parts + 1] = "%d+"
			end
			pos = e + 1
		end
		return "^"..table.concat(parts)
	end
	TyGearLootRollDecisionPatterns = {
		need = toPattern(_G.LOOT_ROLL_NEED),
		greed = toPattern(_G.LOOT_ROLL_GREED),
		pass = toPattern(_G.LOOT_ROLL_PASSED),
		disenchant = toPattern(_G.LOOT_ROLL_DISENCHANT),
	}
	return TyGearLootRollDecisionPatterns
end

function TyGearExpectedOtherLootRollers()
	local members = (GetNumGroupMembers and GetNumGroupMembers()) or (GetNumPartyMembers and (GetNumPartyMembers() + 1)) or 1
	if members < 1 then members = 1 end
	return math.max(members - 1, 0)
end

function TyGearPlayerNameMatches(name)
	if type(name) ~= "string" or name == "" then return end
	local playerName = UnitName("player")
	if not playerName then return end
	if Ambiguate then
		name = Ambiguate(name, "none")
		playerName = Ambiguate(playerName, "none")
	else
		name = string.match(name, "^([^-]+)") or name
	end
	return string.lower(name) == string.lower(playerName)
end

function TyGearFindPendingOffspecRollByLink(itemText)
	if not itemText then return end
	for rollID, pending in pairs(TyGearPendingOffspecRolls) do
		local link = pending.link or (pending.info and pending.info.link)
		if link and (itemText == link or string.find(itemText, link, 1, true) or string.find(link, itemText, 1, true)) then
			return rollID, pending
		end
		local name = pending.info and pending.info.name
		if name and string.find(itemText, name, 1, true) then
			return rollID, pending
		end
	end
end

function TyGearHandleLootRollDecisionMessage(message)
	if type(message) ~= "string" or message == "" then return end
	if issecretvalue and issecretvalue(message) then return end
	local patterns = TyGearGetLootRollDecisionPatterns()
	local decision, playerName, itemText
	for key, pattern in pairs(patterns) do
		if pattern then
			playerName, itemText = string.match(message, pattern)
			if playerName and itemText then
				decision = key
				break
			end
		end
	end
	if not decision then return end
	if TyGearPlayerNameMatches(playerName) then return end
	local rollID, pending = TyGearFindPendingOffspecRollByLink(itemText)
	if not pending then return end
	if pending.rolledNames[string.lower(playerName)] then return end
	pending.rolledNames[string.lower(playerName)] = true
	pending.othersRolled = (pending.othersRolled or 0) + 1
	if decision == "need" then
		pending.othersNeeded = true
	end
	if pending.othersNeeded or pending.othersRolled >= (pending.expectOthers or 0) then
		pending.ready = true
	end
end

function TyGearAutoRollEnabledForItem(rollItemInfo, db)
	db = db or TyGearDB
	if not rollItemInfo or type(db) ~= "table" then return false end
	-- Mounts, recipes, trinkets, and junk stay a manual roll even when rarity rolling is on.
	if rollItemInfo.isMount or rollItemInfo.isPattern or rollItemInfo.isTrinket or rollItemInfo.isJunk then
		return false
	end
	local rarity = rollItemInfo.rarity
	if rarity == nil then return false end
	if rarity == 2 then
		if rollItemInfo.isGear then
			return TyGearBoERollModeAutoRolls(db.GreenRollMode)
		end
		-- Non-gear uncommons only auto-roll when "Roll greed on non-gear loot" is on.
		return db.RollOnNonGearLoot == true
	elseif rarity == 3 then
		if rollItemInfo.boe then
			return TyGearBoERollModeAutoRolls(db.BoEBlueRollMode)
		end
		return db.AutoRollOnBoPBlues == true
	elseif rarity == 4 then
		if rollItemInfo.boe then
			return TyGearBoERollModeAutoRolls(db.BoEEpicRollMode)
		end
		return db.AutoRollOnBoPEpics == true
	end
	return false
end

function TyGearWouldAutoRollNeedForItem(rollItemInfo, db)
	db = db or TyGearDB
	if not rollItemInfo or not db or db.NeverAutoNeed == true then return end
	if TyGearAutoRollEnabledForItem(rollItemInfo, db) then
		return true
	end
end

function TyGearQueueOffspecRollWait(link, lootRollID, rollItemInfo)
	TyGearPendingOffspecRolls[lootRollID] = {
		link = link,
		info = rollItemInfo,
		othersNeeded = false,
		othersRolled = 0,
		rolledNames = {},
		expectOthers = TyGearExpectedOtherLootRollers(),
		ready = TyGearExpectedOtherLootRollers() <= 0,
	}
	local localizedClass, class, spec = TyGearGetSecondaryClassAndSpec()
	local specLabel = (class and RAID_CLASS_COLORS[class] and RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass)) or (spec or "offspec")
	if TyGearPendingOffspecRolls[lootRollID].ready then
		TyGearPrint("TyGear: "..(rollItemInfo.link or link).." is a "..specLabel.." offspec upgrade and nobody else is rolling, so rolling "..GREEN_FONT_COLOR_CODE.."NEED"..FONT_COLOR_CODE_CLOSE.." for offspec.", 1)
	else
		TyGearPrint("TyGear: "..(rollItemInfo.link or link).." is a "..specLabel.." offspec upgrade. Waiting to see if the rest of the group greeds before rolling "..GREEN_FONT_COLOR_CODE.."NEED"..FONT_COLOR_CODE_CLOSE.." for offspec.", 1)
	end
	TyGearQueueAction({
		action = "offspecroll",
		t = GetTime(),
		rollID = lootRollID,
		info = rollItemInfo,
		link = link,
	})
end

function TyGearResolveOffspecRoll(curAction)
	local rollID = curAction.rollID
	local pending = TyGearPendingOffspecRolls[rollID]
	if not pending then
		curAction.t = nil
		return
	end
	-- GetLootRollItemInfo returns texture as first value when the roll still exists.
	local stillOpen = select(1, TyGearGetLootRollItemInfoSafe and TyGearGetLootRollItemInfoSafe(rollID) or GetLootRollItemInfo(rollID))
	if not stillOpen then
		TyGearPendingOffspecRolls[rollID] = nil
		curAction.t = nil
		return
	end

	local timeLeft = TyGearGetLootRollTimeLeftSafe and TyGearGetLootRollTimeLeftSafe(rollID)
		or (GetLootRollTimeLeft and GetLootRollTimeLeft(rollID))
	if type(timeLeft) == "number" and timeLeft > 0 then
		-- Classic/Forever may report milliseconds; treat large values as ms.
		local secondsLeft = (timeLeft > 1000) and (timeLeft / 1000) or timeLeft
		if secondsLeft <= 2 then
			pending.ready = true
		end
	end

	if not pending.ready then
		curAction.t = GetTime() + 0.25
		return
	end

	local rollType = pending.othersNeeded and 2 or 1
	if pending.othersNeeded then
		TyGearPrint("TyGear: Someone rolled NEED on "..(pending.info and pending.info.link or curAction.link or "loot")..", so rolling "..RED_FONT_COLOR_CODE.."GREED"..FONT_COLOR_CODE_CLOSE.." instead of offspec NEED.", 1)
	end
	TyGearPendingOffspecRolls[rollID] = nil
	curAction.t = nil
	TyGearQueueAction({
		action = "roll",
		t = GetTime(),
		rollID = rollID,
		rollType = rollType,
		info = pending.info or curAction.info,
		offspec = (rollType == 1) and true or nil,
		fake = curAction.fake or (TyGearIsFakeLootRollID and TyGearIsFakeLootRollID(rollID)) or nil,
	})
end

-- tygear-roll-sanity:begin
-- Shared loot-roll decision for the live roll path and the Roll Sanity Check page.
TyGearRollTypeNeed = 1
TyGearRollTypeGreed = 2
TyGearRollSanityDrawCount = 10

-- Vanilla/Forever items only, grouped by boss kill type. Not GogoLoot's lists.
TyGearRollSanityPools = {
	dungeon = {
		2169, --Buzzer Blade
		1937, --Buzz Saw
		5191, --Cruel Barb
		5200, --Impaling Harpoon
		7230, --Smite's Mighty Hammer
		7717, --Ravager
		7718, --Herod's Shoulder
		7719, --Herod's Helm
		7757, --Windweaver Staff
		9413, --The Rockpounder
		9465, --Digmaster 5000
		9473, --Jinxed Hoodoo Skin
		10761, --Coldrage Dagger
		11623, --Spritecaster Cape
		11631, --Stoneshell Guard
		11726, --Savage Gladiator Chain
		12952, --Gyth's Skull
		13314, --Alanna's Embrace
		14552, --Stockade Pauldrons
	},
	raid = {
		17063, --Band of Accuria
		17076, --Bonereaver's Edge
		18814, --Choker of the Fire Lord
		18816, --Perdition's Blade
		18817, --Crown of Destruction
		18842, --Staff of Dominance
		19137, --Onslaught Girdle
		19356, --Staff of the Shadow Flame
		19364, --Ashkandi, Greatsword of the Brotherhood
		19375, --Mish'undare, Circlet of the Mind Flayer
		21126, --Death's Sting
		21600, --Boots of Epiphany
		22798, --Might of Menethil
		13335, --Deathcharger's Reins
		19872, --Swift Razzashi Raptor
		19902, --Swift Zulian Tiger
		19852, --Ancient Hakkari Manslayer
		23054, --Gressil, Dawn of Ruin
	},
}

function TyGearRollSanityMaxCopies(info)
	if not info then return 1 end
	if info.unique then return 1 end
	if info.numEquippable then return info.numEquippable end
	if info.validGearSlots then return #info.validGearSlots end
	return 1
end

-- Same gates the action queue uses before RollOnLoot.
function TyGearRollSanityWillAutoRoll(rollType, facts)
	if not rollType then return false end
	facts = facts or {}
	local forceNeed = (rollType == TyGearRollTypeNeed) and facts.onNeedList
	local forceGreed = (rollType == TyGearRollTypeGreed) and facts.onGreedList and (not facts.onNeedList)
	local mayAutoNeed = (not facts.neverAutoNeed) or forceNeed
	if (mayAutoNeed or (rollType ~= TyGearRollTypeNeed)) and (facts.autoRollEnabled or forceNeed or forceGreed) then
		return true
	end
	return false
end

function TyGearRollSanityResult(rollType, reason, facts, waitForOffspec)
	local result = {
		rollType = rollType,
		reason = reason,
		decisionReason = reason,
		waitForOffspec = waitForOffspec and true or nil,
	}
	if waitForOffspec then
		result.willRoll = false
		return result
	end
	result.willRoll = TyGearRollSanityWillAutoRoll(rollType, facts)
	if result.willRoll or not rollType then
		return result
	end
	-- The roll path still queues this Need/Greed, but the action queue would not send it.
	if rollType == TyGearRollTypeNeed and facts.neverAutoNeed and (not facts.onNeedList) then
		result.reason = "never_auto_need"
	elseif not facts.autoRollEnabled and not ((rollType == TyGearRollTypeNeed) and facts.onNeedList) and not ((rollType == TyGearRollTypeGreed) and facts.onGreedList) then
		result.reason = "auto_roll_off"
	end
	return result
end

function TyGearExplainRollDecision(facts)
	facts = facts or {}
	local info = facts.info
	if not info then
		return TyGearRollSanityResult(nil, "no_info", facts)
	end
	if facts.noWeights then
		return TyGearRollSanityResult(nil, "no_weights", facts)
	end
	if facts.ignored then
		return TyGearRollSanityResult(nil, "ignored", facts)
	end
	if info.isMount then
		return TyGearRollSanityResult(nil, "mount", facts)
	end
	if info.isPattern then
		return TyGearRollSanityResult(nil, "pattern", facts)
	end
	if info.isTrinket then
		return TyGearRollSanityResult(nil, "trinket", facts)
	end
	if info.isJunk then
		return TyGearRollSanityResult(nil, "junk", facts)
	end
	if info.classCannotUseWeapon and info.unusable and (not facts.onNeedList) then
		local boeBlueOrEpic = info.boe and (info.rarity == 3 or info.rarity == 4)
		if boeBlueOrEpic then
			return TyGearRollSanityResult(nil, "class_cannot_use", facts)
		end
		return TyGearRollSanityResult(TyGearRollTypeGreed, "class_cannot_use", facts)
	end
	if info.professionSkillBonus and (not facts.onNeedList) and (not facts.onGreedList) then
		return TyGearRollSanityResult(nil, "profession", facts)
	end
	if facts.slotsProtected and (not facts.onNeedList) and (not facts.onGreedList) then
		return TyGearRollSanityResult(nil, "protected_slots", facts)
	end
	if (facts.rollOnNonGearLoot == false) and (not info.isGear) and (not facts.onNeedList) and (not facts.onGreedList) then
		return TyGearRollSanityResult(nil, "non_gear", facts)
	end
	if facts.onGreedList then
		return TyGearRollSanityResult(TyGearRollTypeGreed, "greed_list", facts)
	end
	local canNeed = facts.canNeed ~= false
	local wouldNeed = facts.wouldNeed and true or false
	local alwaysNeedByMode = facts.alwaysNeedByMode and true or false
	if (wouldNeed or alwaysNeedByMode) and canNeed then
		if facts.onNeedList then
			return TyGearRollSanityResult(TyGearRollTypeNeed, "need_list", facts)
		end
		if alwaysNeedByMode and (not wouldNeed) then
			return TyGearRollSanityResult(TyGearRollTypeNeed, "always_need", facts)
		end
		if info.Within5levels or info.rollDespiteMissingWeaponSkill or info.rollDespiteLevelRequirement or (not info.unusable) then
			local maxCopies = TyGearRollSanityMaxCopies(info)
			local owned = tonumber(facts.copiesOwned) or 0
			if owned >= maxCopies then
				return TyGearRollSanityResult(TyGearRollTypeGreed, "already_own", facts)
			end
			return TyGearRollSanityResult(TyGearRollTypeNeed, "upgrade", facts)
		end
		return TyGearRollSanityResult(TyGearRollTypeNeed, "upgrade", facts)
	end
	if (not wouldNeed) and canNeed and info.isGear
	and facts.autoRollEnabled and (not facts.neverAutoNeed)
	and facts.secondarySpecActive and facts.offspecBagUpgrade then
		return TyGearRollSanityResult(nil, "offspec", facts, true)
	end
	if (not wouldNeed) and (not alwaysNeedByMode) and facts.leaveNonUpgrade then
		return TyGearRollSanityResult(nil, "leave_non_upgrade", facts)
	end
	if (wouldNeed or alwaysNeedByMode) and (not canNeed) then
		return TyGearRollSanityResult(TyGearRollTypeGreed, "cannot_need", facts)
	end
	return TyGearRollSanityResult(TyGearRollTypeGreed, "not_upgrade", facts)
end

function TyGearRollSanityOutcomeText(result)
	if not result then return "" end
	if result.waitForOffspec then
		return L["Offspec NEED after others greed"]
	end
	if result.willRoll and result.rollType == TyGearRollTypeNeed then
		return (GREEN_FONT_COLOR_CODE or "")..L["Automatic NEED"]..(FONT_COLOR_CODE_CLOSE or "")
	end
	if result.willRoll and result.rollType == TyGearRollTypeGreed then
		return (RED_FONT_COLOR_CODE or "")..L["Automatic GREED"]..(FONT_COLOR_CODE_CLOSE or "")
	end
	return L["Manual Roll"]
end

function TyGearRollSanityReasonText(result)
	if not result or not result.reason then return "" end
	local reasons = {
		no_info = L["Could not read this item."],
		no_weights = L["No stat weights"],
		ignored = L["Ignored List"],
		mount = L["Mounts are never rolled on automatically."],
		pattern = L["Crafting patterns are never rolled on automatically."],
		trinket = L["Trinkets are never rolled on automatically."],
		junk = L["Junk is never rolled on automatically."],
		class_cannot_use = L["This class cannot use this weapon."],
		profession = L["Profession skill bonus"],
		protected_slots = L["Only fits ignored slots"],
		non_gear = L["Roll greed on non-gear loot is off."],
		greed_list = L["Greed List"],
		need_list = L["Need List"],
		always_need = L["Always Need"],
		already_own = L["Already have enough copies"],
		upgrade = L["Main-spec upgrade"],
		offspec = L["Secondary specialization"],
		leave_non_upgrade = L["Need if upgrade leaves non-upgrades to you."],
		cannot_need = L["NEED is not an option"],
		not_upgrade = L["Not a main-spec upgrade"],
		never_auto_need = L["Never auto-need; only greed"],
		auto_roll_off = L["Automatic rolling is off for this rarity and bind type."],
	}
	return reasons[result.reason] or result.reason
end

function TyGearRollSanityBindLabel(info)
	if not info then return "" end
	if info.bop then return L["Bind on Pickup"] end
	if info.boe then return L["Bind on Equip"] end
	return ""
end

function TyGearRollSanityDrawFrom(pool, count, randomFn)
	count = tonumber(count) or TyGearRollSanityDrawCount or 10
	randomFn = randomFn or math.random
	local copy = {}
	for i = 1, #(pool or {}) do
		copy[i] = pool[i]
	end
	for i = #copy, 2, -1 do
		local other = randomFn(i)
		copy[i], copy[other] = copy[other], copy[i]
	end
	local picks = {}
	for i = 1, #copy do
		if #picks >= count then break end
		picks[#picks + 1] = copy[i]
	end
	return picks
end
-- tygear-roll-sanity:end

function TyGearPreviewRollDecision(info, extras)
	extras = extras or {}
	if not info then
		return TyGearExplainRollDecision({ info = nil })
	end
	local db = extras.db or TyGearDB
	local itemID = info.id
	local onNeedList = extras.onNeedList
	if onNeedList == nil then
		onNeedList = TyGearIsOnNeedList(itemID)
	end
	local onGreedList = extras.onGreedList
	if onGreedList == nil then
		onGreedList = (not onNeedList) and TyGearIsOnGreedList(itemID)
	end
	local wouldNeed = extras.wouldNeed
	-- Resolve ignored before skipUpgrade so TyGearIsItemIgnored loot never
	-- runs TyGearConsiderAllItems (which resets BestItems / score cache).
	local ignored = extras.ignored
	if ignored == nil then
		ignored = TyGearIsItemIgnored(info) and true or false
	end
	local skipUpgrade = ignored or info.isMount or info.isPattern or info.isTrinket or info.isJunk
		or (info.classCannotUseWeapon and info.unusable and (not onNeedList))
		or (info.professionSkillBonus and (not onNeedList) and (not onGreedList))
	if wouldNeed == nil and (not skipUpgrade) and TyGearConsiderAllItems then
		wouldNeed = onNeedList or ((not onGreedList) and TyGearConsiderAllItems(itemID, info, true))
	end
	local copiesOwned = extras.copiesOwned
	if copiesOwned == nil and GetItemCount and itemID then
		copiesOwned = GetItemCount(itemID, true) or 0
	end
	local slotsProtected = extras.slotsProtected
	if slotsProtected == nil then
		slotsProtected = TyGearAllValidGearSlotsProtected(info)
	end
	local secondarySpecActive = extras.secondarySpecActive
	if secondarySpecActive == nil and TyGearIsSecondarySpecActive then
		secondarySpecActive = TyGearIsSecondarySpecActive() and true or false
	end
	local autoRollEnabled = extras.autoRollEnabled
	if autoRollEnabled == nil then
		autoRollEnabled = TyGearAutoRollEnabledForItem(info, db)
	end
	local neverAutoNeed = extras.neverAutoNeed
	if neverAutoNeed == nil then
		neverAutoNeed = db and db.NeverAutoNeed == true
	end
	local alwaysNeedByMode = extras.alwaysNeedByMode
	if alwaysNeedByMode == nil then
		alwaysNeedByMode = (not onNeedList) and (not onGreedList) and TyGearShouldAlwaysNeedByRollMode(info, db)
	end
	local leaveNonUpgrade = extras.leaveNonUpgrade
	if leaveNonUpgrade == nil then
		leaveNonUpgrade = TyGearShouldLeaveNonUpgradeByRollMode(info, db)
	end
	local rollOnNonGearLoot = extras.rollOnNonGearLoot
	if rollOnNonGearLoot == nil then
		rollOnNonGearLoot = not (db and db.RollOnNonGearLoot == false)
	end
	local noWeights = extras.noWeights
	if noWeights == nil then
		noWeights = not TyGearCurrentWeighting
	end
	local canNeed = extras.canNeed
	if canNeed == nil then
		canNeed = true
	end
	-- TyGearIsSecondaryBagUpgrade scans bags and wipes TyGearItemInfoByLink.
	-- Only pay that cost when Explain could still choose waitForOffspec.
	local offspecBagUpgrade = extras.offspecBagUpgrade
	if offspecBagUpgrade == nil then
		offspecBagUpgrade = false
		if (not wouldNeed) and canNeed and info.isGear
		and autoRollEnabled and (not neverAutoNeed)
		and secondarySpecActive and (not alwaysNeedByMode)
		and (not onGreedList) and (not ignored) and (not noWeights)
		and (not skipUpgrade)
		and TyGearIsSecondaryBagUpgrade then
			offspecBagUpgrade = TyGearIsSecondaryBagUpgrade(info) and true or false
		end
	end
	return TyGearExplainRollDecision({
		info = info,
		canNeed = canNeed,
		wouldNeed = wouldNeed,
		onNeedList = onNeedList,
		onGreedList = onGreedList,
		copiesOwned = copiesOwned or 0,
		slotsProtected = slotsProtected,
		offspecBagUpgrade = offspecBagUpgrade,
		secondarySpecActive = secondarySpecActive,
		autoRollEnabled = autoRollEnabled,
		neverAutoNeed = neverAutoNeed,
		alwaysNeedByMode = alwaysNeedByMode,
		leaveNonUpgrade = leaveNonUpgrade,
		rollOnNonGearLoot = rollOnNonGearLoot,
		ignored = ignored,
		noWeights = noWeights,
	})
end

function TyGearPrintRollSanityDecision(link, result, info)
	if not result then return end
	local display = (info and info.link) or link
	local reason = (info and info.reason) or "(no reason set)"
	local code = result.decisionReason or result.reason
	if code == "ignored" then
		TyGearPrint("TyGear: "..display.." is ignored, so not rolling.", 1)
	elseif code == "mount" then
		TyGearPrint("TyGear: "..display.." is a mount, so not rolling.", 1)
	elseif code == "pattern" then
		TyGearPrint("TyGear: "..display.." is a crafting pattern, so not rolling.", 1)
	elseif code == "trinket" then
		TyGearPrint("TyGear: "..display.." is a trinket, so not rolling.", 1)
	elseif code == "junk" then
		TyGearPrint("TyGear: "..display.." is junk, so not rolling.", 1)
	elseif code == "class_cannot_use" then
		if result.rollType == TyGearRollTypeGreed then
			TyGearPrint("TyGear: "..display.." "..(reason or "can't be used by this class")..", so rolling "..RED_FONT_COLOR_CODE.."GREED"..FONT_COLOR_CODE_CLOSE..".", 1)
		else
			TyGearPrint("TyGear: "..display.." "..(reason or "can't be used by this class")..", so leaving the roll for you.", 1)
		end
	elseif code == "profession" then
		TyGearPrint("TyGear: "..display.." increases a profession skill, so not rolling.", 1)
	elseif code == "protected_slots" then
		TyGearPrint("TyGear: "..display.." only fits ignored slots, so not rolling.", 1)
	elseif code == "non_gear" then
		TyGearPrint("TyGear: "..display.." is not gear and \"Roll greed on non-gear loot\" is disabled, so not rolling.", 3)
	elseif code == "always_need" then
		TyGearPrint("TyGear: "..display.." is not an upgrade. Rolling is set to Always Need, so the roll is "..GREEN_FONT_COLOR_CODE.."NEED"..FONT_COLOR_CODE_CLOSE..".", 1)
	elseif code == "already_own" then
		local owned = GetItemCount and info and info.id and GetItemCount(info.id, true) or 0
		TyGearPrint("TyGear: "..display.." is an upgrade usable within 5 levels, but you already have "..tostring(owned).." cop"..(owned == 1 and "y" or "ies")..", so rolling "..RED_FONT_COLOR_CODE.."GREED"..FONT_COLOR_CODE_CLOSE..".", 3)
	elseif code == "leave_non_upgrade" then
		TyGearPrint("TyGear: "..display.." is not an upgrade. Rolling is set to Need if upgrade, so leaving the roll for you.", 1)
	elseif code == "cannot_need" then
		TyGearPrint("TyGear: Would roll NEED, but NEED is not an option for "..display..".", 1)
	end
end

function TyGearDecideRoll(link, lootRollID)
	if not TyGearCurrentWeighting then TyGearSetStatWeights() end
	if not TyGearCurrentWeighting then
		local localizedClass, class, spec = TyGearGetClassAndSpec()
		TyGearPrint("TyGear: No weighting set for "..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass)..".", 0)
		return
	end
	local canNeed = 1
	if lootRollID then
		canNeed = select(6, TyGearGetLootRollItemInfoSafe and TyGearGetLootRollItemInfoSafe(lootRollID) or GetLootRollItemInfo(lootRollID)) or 1
	end
	local rollItemInfo = TyGearReadItemInfo(nil, nil, nil, nil, link)
	local reason = rollItemInfo.reason or "(no reason set)"
	local result = TyGearPreviewRollDecision(rollItemInfo, {
		canNeed = canNeed and true or false,
	})
	TyGearPrintRollSanityDecision(link, result, rollItemInfo)
	return result.rollType, rollItemInfo, reason, result.waitForOffspec
end

-- Chat only. The tooltip already draws the whole reason in red, and a |r in that
-- line would reset the rest of it to the default tooltip color.
function TyGearColorFoundRedTextReason(reason)
	if type(reason) ~= "string" then return reason end
	local quoted = reason:match('^%(found red text: "(.*)"%)$')
	if not quoted then return reason end
	return "(found "..RED_FONT_COLOR_CODE.."red"..FONT_COLOR_CODE_CLOSE.." text: \""..RED_FONT_COLOR_CODE..quoted..FONT_COLOR_CODE_CLOSE.."\")"
end

-- tygear-fakedrop:begin
-- Debug group-loot simulation. Negative roll IDs never collide with real loot rolls.
TyGearFakeLootRolls = TyGearFakeLootRolls or {}
TyGearNextFakeLootRollID = TyGearNextFakeLootRollID or -1
TyGearFakeLootRollDuration = TyGearFakeLootRollDuration or 60

function TyGearIsFakeLootRollID(rollID)
	rollID = tonumber(rollID)
	return rollID ~= nil and rollID < 0
end

-- Accepts "19019", "item:19019", or a full item link. Returns a positive item id or nil.
function TyGearParseFakeDropItemArg(arg)
	if type(arg) == "number" then
		arg = tostring(arg)
	end
	if type(arg) ~= "string" then return nil end
	arg = string.gsub(arg, "^%s*(.-)%s*$", "%1")
	if arg == "" then return nil end
	local fromLink = tonumber(string.match(arg, "item:(%d+)"))
	if fromLink and fromLink > 0 then return fromLink end
	local plain = tonumber(arg)
	if plain and plain > 0 then return plain end
	return nil
end

function TyGearAllocateFakeLootRollID()
	local id = tonumber(TyGearNextFakeLootRollID) or -1
	if id >= 0 then id = -1 end
	TyGearNextFakeLootRollID = id - 1
	return id
end

function TyGearGetFakeLootRoll(rollID)
	rollID = tonumber(rollID)
	if not rollID then return nil end
	local fake = TyGearFakeLootRolls and TyGearFakeLootRolls[rollID]
	if type(fake) ~= "table" then return nil end
	return fake
end

function TyGearRegisterFakeLootRoll(rollID, data)
	rollID = tonumber(rollID)
	if not rollID or type(data) ~= "table" then return nil end
	TyGearFakeLootRolls = TyGearFakeLootRolls or {}
	TyGearFakeLootRolls[rollID] = data
	return data
end

function TyGearUnregisterFakeLootRoll(rollID)
	rollID = tonumber(rollID)
	if not rollID or not TyGearFakeLootRolls then return end
	TyGearFakeLootRolls[rollID] = nil
end

function TyGearClearAllFakeLootRolls()
	if not TyGearFakeLootRolls then return end
	for rollID in pairs(TyGearFakeLootRolls) do
		TyGearFakeLootRolls[rollID] = nil
	end
end

function TyGearGetLootRollItemLinkSafe(rollID)
	local fake = TyGearGetFakeLootRoll(rollID)
	if fake then return fake.link end
	if GetLootRollItemLink then
		local ok, link = pcall(GetLootRollItemLink, rollID)
		if ok then return link end
	end
end

function TyGearGetLootRollItemInfoSafe(rollID)
	local fake = TyGearGetFakeLootRoll(rollID)
	if fake then
		return fake.texture or "Interface\\Icons\\INV_Misc_QuestionMark",
			fake.name or ("item "..tostring(fake.itemID or rollID)),
			fake.count or 1,
			fake.quality or 2,
			fake.bindOnPickUp and true or false,
			1, -- canNeed
			1, -- canGreed
			nil, -- canDisenchant
			0, 0, 0, nil, nil
	end
	if GetLootRollItemInfo then
		return GetLootRollItemInfo(rollID)
	end
end

function TyGearGetLootRollTimeLeftSafe(rollID)
	local fake = TyGearGetFakeLootRoll(rollID)
	if fake then
		local endsAt = fake.endsAt
		if type(endsAt) ~= "number" then return 0 end
		local now = (GetTime and GetTime()) or endsAt
		local left = endsAt - now
		if left < 0 then left = 0 end
		-- ResolveOffspecRoll treats large values as milliseconds.
		return left * 1000
	end
	if GetLootRollTimeLeft then
		return GetLootRollTimeLeft(rollID)
	end
end

-- Blizzard group-loot code can still call frame:Hide() (RemoveFrame always
-- hides its argument). Only TyGearCloseFakeLootRoll may dismiss this toast.
function TyGearGuardFakeLootFrameHide(frame)
	if type(frame) ~= "table" or frame.tyGearHideGuarded or type(frame.Hide) ~= "function" then
		return frame
	end
	frame.tyGearHideGuarded = true
	frame.tyGearAllowHide = false
	local rawHide = frame.Hide
	frame.tyGearRawHide = rawHide
	frame.Hide = function(self, ...)
		if self.tyGearAllowHide then
			return rawHide(self, ...)
		end
	end
	return frame
end
-- tygear-fakedrop:end

function TyGearHandleLootRoll(link, lootRollID)
	local item = TyGearCreateFromItemLink(link)
	if item and item.ContinueOnItemLoad then
		item:ContinueOnItemLoad(function()
			TyGearHandleLootRollCallback(link, lootRollID)
		end)
		return
	end
	TyGearHandleLootRollCallback(link, lootRollID)
end

function TyGearHandleLootRollCallback(link, lootRollID)
		local rollDecision, rollItemInfo, reason, waitForOffspec = TyGearDecideRoll(link, lootRollID)
		local isFake = TyGearIsFakeLootRollID and TyGearIsFakeLootRollID(lootRollID)
		if not rollItemInfo then
			TyGearPrint("TyGear: Error: Could not read item info for "..(link and link or "the rollable loot")..".", 0)
		elseif rollItemInfo.classCannotUseWeapon then
			-- DecideRoll already reported GREED (or NEED from the Need List).
		elseif rollItemInfo.rollDespiteLevelRequirement and rollDecision then
			TyGearPrint("TyGear: "..link.." requires a higher level, so rolling but not equipping yet.", 1)
		elseif rollItemInfo.rollDespiteMissingWeaponSkill and rollDecision then
			TyGearPrint("TyGear: "..link.." needs a weapon skill this class can still learn, so rolling but not equipping yet.", 1)
		elseif rollItemInfo.unusable then
			TyGearPrint("TyGear: "..link.." will not be equipped.  "..TyGearColorFoundRedTextReason(reason), 1)
		end
		if waitForOffspec then
			TyGearQueueOffspecRollWait(link, lootRollID, rollItemInfo)
			if isFake and TyGearPendingOffspecRolls and TyGearPendingOffspecRolls[lootRollID] then
				-- Mark the waiting action so a later NEED/GREED still skips RollOnLoot.
				for _, action in ipairs(TyGearActionQueue or {}) do
					if action.action == "offspecroll" and action.rollID == lootRollID then
						action.fake = true
					end
				end
			end
		elseif rollDecision then
			local newAction = {}
			newAction.action = "roll"
			newAction.t = GetTime() --roll right away
			newAction.rollID = lootRollID
			newAction.rollType = rollDecision
			newAction.info = rollItemInfo
			newAction.fake = isFake or nil
			TyGearQueueAction(newAction)
		end
end

-- Fake loot toast: hand-built copy of Forever's MKBGroupLootFrameTemplate art.
-- Do not CreateFrame from Blizzard group-loot templates. Their OnShow calls
-- GetLootRollItemInfo(fakeID), fails, and GroupLootContainer_RemoveFrame:Hide()s
-- the frame even when our OnShow script was replaced. Do not show
-- GamepadGroupLootRollFrame from a slash command either (FrameControlsManager taint).
function TyGearFakeLootRollButtonClicked(rollType)
	local frame = TyGearFakeLootFrame
	local rollID = frame and frame.rollID
	local fake = rollID and TyGearGetFakeLootRoll(rollID)
	local display = (fake and (fake.link or fake.name)) or "item"
	if rollType == 1 then
		TyGearPrint("TyGear: Fake drop — you clicked "..GREEN_FONT_COLOR_CODE.."NEED"..FONT_COLOR_CODE_CLOSE.." on "..display..".", 1)
	elseif rollType == 2 then
		TyGearPrint("TyGear: Fake drop — you clicked "..RED_FONT_COLOR_CODE.."GREED"..FONT_COLOR_CODE_CLOSE.." on "..display..".", 1)
	elseif rollType == 0 then
		TyGearPrint("TyGear: Fake drop — you clicked PASS on "..display..".", 1)
	else
		TyGearPrint("TyGear: Fake drop — roll type "..tostring(rollType).." on "..display..".", 1)
	end
	TyGearCloseFakeLootRoll(rollID, "manual roll")
end

function TyGearBindFakeLootRollButton(button, rollType, tooltipText)
	if type(button) ~= "table" or not button.SetScript then return end
	if tooltipText then
		button.tooltipText = tooltipText
	end
	button:SetScript("OnClick", function()
		TyGearFakeLootRollButtonClicked(rollType)
	end)
	button:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.tooltipText or "")
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function()
		if GameTooltip then GameTooltip:Hide() end
	end)
end

function TyGearFakeLootRollFindButton(frame, key)
	if type(frame) ~= "table" then return end
	if type(frame[key]) == "table" then return frame[key] end
	local container = frame.LootButtonContainer
	if type(container) == "table" and type(container[key]) == "table" then
		return container[key]
	end
end

function TyGearSetFakeLootRollButtonAtlas(button, atlasBase)
	if type(button) ~= "table" or not atlasBase or not button.SetNormalTexture then return end
	local function atlasTexture(layer)
		local texture = button:CreateTexture(nil, layer or "ARTWORK")
		texture:SetAllPoints()
		return texture
	end
	local normal = atlasTexture("ARTWORK")
	normal:SetAtlas(atlasBase.."-up")
	button:SetNormalTexture(normal)
	local pushed = atlasTexture("ARTWORK")
	pushed:SetAtlas(atlasBase.."-down")
	button:SetPushedTexture(pushed)
	local highlight = atlasTexture("HIGHLIGHT")
	highlight:SetAtlas(atlasBase.."-highlight")
	highlight:SetBlendMode("ADD")
	button:SetHighlightTexture(highlight)
end

function TyGearCreateFakeLootRollButton(parent, key, rollType, atlasBase, tooltipText)
	local button
	if CreateFrame then
		local ok, created = pcall(CreateFrame, "Button", nil, parent, "LootRollButtonTemplate")
		if ok then button = created end
	end
	if not button then
		button = CreateFrame("Button", nil, parent)
		button:SetSize(32, 32)
	end
	if button.SetID then button:SetID(rollType) end
	button.tooltipText = tooltipText
	TyGearSetFakeLootRollButtonAtlas(button, atlasBase)
	parent[key] = button
	TyGearBindFakeLootRollButton(button, rollType, tooltipText)
	return button
end

function TyGearApplyFakeLootRollQuality(frame, quality)
	quality = quality or 2
	local color
	if ColorManager and ColorManager.GetColorDataForItemQuality then
		color = ColorManager.GetColorDataForItemQuality(quality)
	end
	if not color and ITEM_QUALITY_COLORS then
		color = ITEM_QUALITY_COLORS[quality]
	end
	if color then
		if frame.Name and frame.Name.SetVertexColor then
			frame.Name:SetVertexColor(color.r, color.g, color.b)
		elseif frame.Name and frame.Name.SetTextColor then
			frame.Name:SetTextColor(color.r, color.g, color.b)
		end
		if frame.Border and frame.Border.SetVertexColor then
			frame.Border:SetVertexColor(color.r, color.g, color.b)
		end
	end
	local iconBorder = frame.IconFrame and frame.IconFrame.Border
	if iconBorder and iconBorder.SetAtlas and ColorManager and ColorManager.GetAtlasDataForLootBorderItemQuality then
		local uncommon = (Enum and Enum.ItemQuality and Enum.ItemQuality.Uncommon) or 2
		local atlas = ColorManager.GetAtlasDataForLootBorderItemQuality(quality)
			or ColorManager.GetAtlasDataForLootBorderItemQuality(uncommon)
		if atlas then
			iconBorder:SetAtlas(atlas)
		end
	end
end

-- Matches Forever's MKBGroupLootFrameTemplate when that template is unavailable.
function TyGearBuildFakeLootRollFrame()
	local frame = CreateFrame("Frame", "TyGearFakeLootFrame", UIParent)
	frame:SetSize(277, 67)
	local background = frame:CreateTexture(nil, "BACKGROUND")
	background:SetAllPoints()
	background:SetTexture("Interface\\LootFrame\\LootToast")
	background:SetTexCoord(0.28222656, 0.55273438, 0.30859375, 0.57031250)
	frame.Background = background
	local border = frame:CreateTexture(nil, "BORDER")
	border:SetSize(286, 76)
	border:SetPoint("CENTER")
	border:SetTexture("Interface\\LootFrame\\LootToast")
	border:SetTexCoord(0.00097656, 0.28027344, 0.43750000, 0.73437500)
	frame.Border = border
	local name = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	name:SetSize(125, 30)
	name:SetPoint("TOPLEFT", background, "TOPLEFT", 60, -15)
	name:SetJustifyH("LEFT")
	name:SetJustifyV("MIDDLE")
	name:SetText("Item Name")
	frame.Name = name
	local iconButton = CreateFrame("Button", nil, frame)
	iconButton:SetSize(34, 34)
	iconButton:SetPoint("TOPLEFT", background, "TOPLEFT", 10, -11)
	local icon = iconButton:CreateTexture(nil, "ARTWORK")
	icon:SetSize(34, 34)
	icon:SetPoint("TOPLEFT")
	iconButton.Icon = icon
	local count = iconButton:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	count:SetPoint("BOTTOMRIGHT", -5, 0)
	count:SetJustifyH("RIGHT")
	count:Hide()
	iconButton.Count = count
	local iconBorder = iconButton:CreateTexture(nil, "OVERLAY")
	iconBorder:SetSize(42, 42)
	iconBorder:SetPoint("CENTER", 0, -2)
	if iconBorder.SetAtlas then
		iconBorder:SetAtlas("loottoast-itemborder-green")
	end
	iconButton.Border = iconBorder
	frame.IconFrame = iconButton
	local timer = CreateFrame("StatusBar", nil, frame)
	timer:SetSize(190, 8)
	timer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 3, 2)
	timer:SetStatusBarTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
	timer:SetStatusBarColor(1, 1, 0)
	timer:SetMinMaxValues(0, 60000)
	local timerBG = timer:CreateTexture(nil, "BACKGROUND")
	timerBG:SetAllPoints()
	if timerBG.SetColorTexture then
		timerBG:SetColorTexture(0, 0, 0, 1)
	else
		timerBG:SetTexture(0, 0, 0, 1)
	end
	frame.Timer = timer
	TyGearAttachMKBLootButtons(frame)
	return frame
end

function TyGearFakeLootRollHasBlizzardButtons(frame)
	return TyGearFakeLootRollFindButton(frame, "NeedButton")
		and TyGearFakeLootRollFindButton(frame, "GreedButton")
		and TyGearFakeLootRollFindButton(frame, "PassButton")
end

-- Forever MKBGroupLootFrameTemplate button row (exact anchors + atlases).
function TyGearAttachMKBLootButtons(frame)
	if type(frame) ~= "table" or not frame.Name or not frame.Background then return end
	if TyGearFakeLootRollHasBlizzardButtons(frame) then return end
	local container = CreateFrame("Frame", nil, frame)
	container:SetPoint("LEFT", frame.Name, "RIGHT", 3, 0)
	container:SetPoint("TOP", frame, "TOP")
	container:SetPoint("BOTTOMRIGHT", frame.Background, "BOTTOMRIGHT")
	frame.LootButtonContainer = container
	local need = TyGearCreateFakeLootRollButton(container, "NeedButton", 1, "lootroll-toast-icon-need", NEED or "Need")
	need:ClearAllPoints()
	need:SetPoint("TOPLEFT", container, "TOPLEFT", 14, -7)
	local pass = TyGearCreateFakeLootRollButton(container, "PassButton", 0, "lootroll-toast-icon-pass", PASS or "Pass")
	pass:ClearAllPoints()
	pass:SetPoint("LEFT", need, "RIGHT", 6, 2)
	local greed = TyGearCreateFakeLootRollButton(container, "GreedButton", 2, "lootroll-toast-icon-greed", GREED or "Greed")
	greed:ClearAllPoints()
	greed:SetPoint("TOP", need, "BOTTOM", 0, 5)
	local transmog = TyGearCreateFakeLootRollButton(container, "TransmogButton", 4, "lootroll-toast-icon-transmog", TRANSMOGRIFICATION or "Transmog")
	transmog:ClearAllPoints()
	transmog:SetPoint("CENTER", greed, "CENTER")
	transmog:Hide()
end

function TyGearPrepareFakeLootRollFrame(frame)
	if frame.UnregisterAllEvents then
		frame:UnregisterAllEvents()
	end
	frame.OnShow = nil
	frame.OnHide = nil
	frame.OnEvent = nil
	frame:SetScript("OnShow", nil)
	frame:SetScript("OnHide", nil)
	frame:SetScript("OnEvent", nil)
	frame:SetScript("OnUpdate", function(self, elapsed)
		TyGearFakeLootRollOnUpdateAccum = TyGearFakeLootRollOnUpdateAccum + (elapsed or 0)
		if TyGearFakeLootRollOnUpdateAccum < 0.05 then
			return
		end
		TyGearFakeLootRollOnUpdateAccum = 0
		local rollID = self.rollID
		local fake = rollID and TyGearGetFakeLootRoll(rollID)
		if not fake then
			return
		end
		local left = TyGearGetLootRollTimeLeftSafe(rollID) or 0
		if self.Timer and self.Timer.SetValue then
			local maxValue = fake.duration and (fake.duration * 1000) or ((TyGearFakeLootRollDuration or 60) * 1000)
			if TyGearFakeLootRollTimerMax ~= maxValue then
				TyGearFakeLootRollTimerMax = maxValue
				self.Timer:SetMinMaxValues(0, maxValue)
			end
			self.Timer:SetValue(left)
		end
	end)
	frame.skipGamepadAutoFocus = true
	TyGearGuardFakeLootFrameHide(frame)
	if frame.SetMovable then frame:SetMovable(true) end
	if frame.SetClampedToScreen then frame:SetClampedToScreen(true) end
	if frame.EnableMouse then frame:EnableMouse(true) end
	if frame.RegisterForDrag then frame:RegisterForDrag("LeftButton") end
	frame:SetScript("OnDragStart", function(self)
		if self.StartMoving then
			self:StartMoving()
			self.tyGearDragging = true
		end
	end)
	frame:SetScript("OnDragStop", function(self)
		if self.StopMovingOrSizing then
			self:StopMovingOrSizing()
		end
		self.tyGearDragging = nil
		self.tyGearUserMoved = true
	end)
	local icon = frame.IconFrame
	if icon and icon.SetScript then
		icon.hasItem = 1
		-- Tooltip is filled on enter / link change; avoid SetHyperlink every frame.
		icon:SetScript("OnUpdate", function(self)
			if CursorOnUpdate then CursorOnUpdate(self) end
		end)
		icon:SetScript("OnEnter", function(self)
			if not frame.tyGearLink or not GameTooltip then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink(frame.tyGearLink)
			GameTooltip:Show()
		end)
		icon:SetScript("OnLeave", function()
			if GameTooltip then GameTooltip:Hide() end
			if ResetCursor then ResetCursor() end
		end)
		icon:SetScript("OnClick", function()
			if frame.tyGearLink and HandleModifiedItemClick then
				HandleModifiedItemClick(frame.tyGearLink)
			end
		end)
	end
	if not TyGearFakeLootRollHasBlizzardButtons(frame) then
		TyGearAttachMKBLootButtons(frame)
	end
	TyGearBindFakeLootRollButton(TyGearFakeLootRollFindButton(frame, "NeedButton"), 1, NEED or "Need")
	TyGearBindFakeLootRollButton(TyGearFakeLootRollFindButton(frame, "GreedButton"), 2, GREED or "Greed")
	TyGearBindFakeLootRollButton(TyGearFakeLootRollFindButton(frame, "PassButton"), 0, PASS or "Pass")
	local transmog = TyGearFakeLootRollFindButton(frame, "TransmogButton")
	if transmog and transmog.Hide then transmog:Hide() end
	local greed = TyGearFakeLootRollFindButton(frame, "GreedButton")
	if greed and greed.Show then greed:Show() end
	frame:SetFrameStrata("DIALOG")
	if frame.SetToplevel then frame:SetToplevel(true) end
	frame.tyGearAllowHide = true
	frame:Hide()
	frame.tyGearAllowHide = false
	return frame
end

function TyGearEnsureFakeLootRollFrame()
	if TyGearFakeLootFrame then return TyGearFakeLootFrame end
	-- Always hand-build. Blizzard templates re-enter GroupLootFrame_OnShow /
	-- RemoveFrame:Hide for fake roll IDs no matter how we rewrite scripts.
	local frame = TyGearPrepareFakeLootRollFrame(TyGearBuildFakeLootRollFrame())
	TyGearFakeLootFrame = frame
	return frame
end

function TyGearPlaceFakeLootRollFrame(frame)
	if not frame then return end
	-- Keep a user-dragged position for the session; only reset when unset.
	if not frame.tyGearUserMoved then
		frame:ClearAllPoints()
		frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220)
	end
	if frame.SetFrameStrata then frame:SetFrameStrata("DIALOG") end
	if frame.SetFrameLevel then frame:SetFrameLevel(200) end
	if frame.SetToplevel then frame:SetToplevel(true) end
	if frame.SetAlpha then frame:SetAlpha(1) end
	if frame.EnableMouse then frame:EnableMouse(true) end
	if frame.SetMovable then frame:SetMovable(true) end
	if frame.SetClampedToScreen then frame:SetClampedToScreen(true) end
end

function TyGearUnplaceFakeLootRollFrame(frame)
	if not frame then return end
	frame.tyGearAllowHide = true
	frame:Hide()
	frame.tyGearAllowHide = false
end

function TyGearCloseFakeLootRoll(rollID, reason)
	local closing = {}
	if rollID then
		rollID = tonumber(rollID)
		if rollID then closing[rollID] = true end
	else
		for id in pairs(TyGearFakeLootRolls or {}) do
			closing[id] = true
		end
	end

	for id in pairs(closing) do
		if TyGearPendingOffspecRolls then
			TyGearPendingOffspecRolls[id] = nil
		end
		TyGearUnregisterFakeLootRoll(id)
	end
	local frame = TyGearFakeLootFrame
	if frame then
		local shownID = frame.rollID
		if (not rollID) or shownID == rollID or (shownID and not TyGearGetFakeLootRoll(shownID)) then
			frame.rollID = nil
			frame.tyGearLink = nil
			frame.tyGearItemID = nil
			frame.tyGearItemName = nil
			TyGearUnplaceFakeLootRollFrame(frame)
		end
	end

	if TyGearActionQueue then
		for _, action in ipairs(TyGearActionQueue) do
			if action.t and (action.action == "roll" or action.action == "offspecroll")
			and (action.fake or TyGearIsFakeLootRollID(action.rollID))
			and ((not rollID) or action.rollID == rollID) then
				action.t = nil
			end
		end
	end

	if reason then
		TyGearPrint("TyGear: Fake drop closed ("..reason..").", 1)
	end
end

function TyGearShowFakeLootRoll(rollID, fake)
	local frame = TyGearEnsureFakeLootRollFrame()
	local duration = fake.duration or TyGearFakeLootRollDuration or 60
	frame.rollID = rollID
	frame.rollTime = duration * 1000
	frame.tyGearLink = fake.link
	frame.tyGearItemID = fake.itemID
	frame.tyGearItemName = fake.name
	if frame.IconFrame and frame.IconFrame.Icon then
		frame.IconFrame.Icon:SetTexture(fake.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
	end
	local countText = frame.IconFrame and frame.IconFrame.Count
	if countText then
		if (fake.count or 1) > 1 then
			countText:SetText(fake.count)
			countText:Show()
		else
			countText:Hide()
		end
	end
	if frame.Name then
		frame.Name:SetText(fake.name or ("item "..tostring(fake.itemID)))
	end
	TyGearApplyFakeLootRollQuality(frame, fake.quality)
	if frame.Timer then
		frame.Timer:SetFrameLevel(math.max(1, (frame:GetFrameLevel() or 1) - 1))
		frame.Timer:SetMinMaxValues(0, duration * 1000)
		frame.Timer:SetValue(duration * 1000)
	end
	frame.canNeed = true
	frame.canGreed = true
	frame.canTransmog = nil
	local transmog = TyGearFakeLootRollFindButton(frame, "TransmogButton")
	if transmog and transmog.Hide then transmog:Hide() end
	local greed = TyGearFakeLootRollFindButton(frame, "GreedButton")
	if greed and greed.Show then greed:Show() end
	TyGearPlaceFakeLootRollFrame(frame)
	frame.tyGearAllowHide = false
	frame:Show()
end

function TyGearStartFakeDrop(itemID)
	itemID = tonumber(itemID)
	if not itemID or itemID <= 0 then
		TyGearPrint("TyGear: Usage: /tg fakedrop <itemID> (example: /tg fakedrop 19019). Use /tg fakedrop clear to dismiss.", 0)
		return
	end

	local function beginWithInfo(name, link, quality, texture, bindOnPickUp)
		-- Replace any open fake drops so only one simulated roll is on screen.
		if TyGearFakeLootRolls then
			local open = {}
			for id in pairs(TyGearFakeLootRolls) do
				open[#open + 1] = id
			end
			for _, id in ipairs(open) do
				TyGearCloseFakeLootRoll(id, "replaced")
			end
		end
		link = link or ("item:"..tostring(itemID))
		name = name or ("item "..tostring(itemID))
		local duration = TyGearFakeLootRollDuration or 60
		local rollID = TyGearAllocateFakeLootRollID()
		local fake = TyGearRegisterFakeLootRoll(rollID, {
			itemID = itemID,
			link = link,
			name = name,
			texture = texture or "Interface\\Icons\\INV_Misc_QuestionMark",
			quality = quality or 2,
			count = 1,
			bindOnPickUp = bindOnPickUp and true or false,
			duration = duration,
			endsAt = GetTime() + duration,
		})
		TyGearShowFakeLootRoll(rollID, fake)
		TyGearPrint("TyGear: Simulating group drop of "..(link or name).." (fake roll "..tostring(rollID).."). Toast stays open until you Need/Greed/Pass or /tg fakedrop clear.", 1)
		TyGearHandleLootRoll(link, rollID)
	end

	local name, link, quality, _, _, _, _, _, _, texture = GetItemInfo(itemID)
	if name and link then
		-- Bind-on-pickup is unknown without a tooltip; DecideRoll still reads bind from the item link.
		beginWithInfo(name, link, quality, texture, true)
		return
	end

	local item = TyGearCreateFromItemID(itemID)
	if item and item.ContinueOnItemLoad then
		item:ContinueOnItemLoad(function()
			local loadedName = item.GetItemName and item:GetItemName()
			local loadedLink = item.GetItemLink and item:GetItemLink()
			local loadedQuality = item.GetItemQuality and item:GetItemQuality()
			local loadedTexture = item.GetItemIcon and item:GetItemIcon()
			beginWithInfo(loadedName, loadedLink, loadedQuality, loadedTexture, true)
		end)
		TyGearPrint("TyGear: Loading item "..tostring(itemID).." for fake drop…", 2)
		return
	end

	beginWithInfo(nil, "item:"..tostring(itemID), nil, nil, true)
end

function TyGearHandleFakeDropCommand(param2, param3)
	local arg = param2 or ""
	if param3 and param3 ~= "" then
		arg = arg.." "..param3
	end
	arg = string.gsub(arg, "^%s*(.-)%s*$", "%1")
	local lower = string.lower(arg)
	if lower == "" or lower == "help" then
		TyGearPrint("TyGear: Usage: /tg fakedrop <itemID> — simulate a group loot roll (stays open to inspect). /tg fakedrop clear — dismiss it.", 0)
		return
	end
	if lower == "clear" or lower == "close" or lower == "cancel" or lower == "stop" then
		TyGearCloseFakeLootRoll(nil, "cleared")
		TyGearPrint("TyGear: Fake drop cleared.", 0)
		return
	end
	local itemID = TyGearParseFakeDropItemArg(arg)
	if not itemID then
		TyGearPrint("TyGear: Could not parse item id from \""..arg.."\". Example: /tg fakedrop 19019", 0)
		return
	end
	TyGearStartFakeDrop(itemID)
end

-- from Attrition addon
function TyGearCashToString(cash)
	if not cash then return "" end

	local gold   = floor(cash / (100 * 100))
	local silver = math.fmod(floor(cash / 100), 100)
	local copper = math.fmod(floor(cash), 100)
	gold         = gold   > 0 and "|cffeeeeee"..gold  .."|r|cffffd700g|r" or ""
	silver       = silver > 0 and "|cffeeeeee"..silver.."|r|cffc7c7cfs|r" or ""
	copper       = copper > 0 and "|cffeeeeee"..copper.."|r|cffeda55fc|r" or ""
	copper       = (silver ~= "" and copper ~= "") and " "..copper or copper
	silver       = (gold   ~= "" and silver ~= "") and " "..silver or silver

	return gold..silver..copper
end

--resolve an item name to an item ID using the client cache, bags, equipped gear, and known lists
function TyGearFindItemIDByName(name)
	if not name or name == "" then return end
	name = string.gsub(name, "^%s*(.-)%s*$", "%1")
	if name == "" or tonumber(name) then return end
	local lower = string.lower(name)

	if GetItemInfoInstant then
		local itemID = GetItemInfoInstant(name)
		itemID = tonumber(itemID)
		if itemID and itemID > 0 then return itemID end
	end
	if GetItemInfo then
		local _, itemLink = GetItemInfo(name)
		if itemLink then
			local itemID = tonumber(string.match(itemLink, "item:(%d+)"))
			if itemID and itemID > 0 then return itemID end
		end
	end

	local function nameMatches(itemID)
		if not itemID or not GetItemInfo then return false end
		local itemName = GetItemInfo(itemID)
		return itemName and string.lower(itemName) == lower
	end

	for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
		local itemID = GetInventoryItemID("player", slot)
		if nameMatches(itemID) then return itemID end
	end

	local lastBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
	for bag = 0, lastBag do
		for slot = 1, GetContainerNumSlots(bag) or 0 do
			local itemID = GetContainerItemID(bag, slot)
			if nameMatches(itemID) then return itemID end
		end
	end

	if TyGearUnmeasurableGearList then
		for _, entry in ipairs(TyGearUnmeasurableGearList) do
			if entry.name and string.lower(entry.name) == lower then
				return entry.id
			end
		end
	end

	if TyGearCraftingToolItemIDs then
		for _, itemID in ipairs(TyGearCraftingToolItemIDs) do
			if nameMatches(itemID) then return itemID end
		end
	end
end

--reads item IDs from text containing item IDs, item names, and item links, in order and without duplicates
function TyGearParseItemIDList(text)
	--item links hold other numbers too (enchants, bonus IDs, digits in item names), so reduce each link to its item ID first
	text = string.gsub(text or "", "|c[^|]*|Hitem:(%d+)[^|]*|h.-|h|r", " %1 ")
	text = string.gsub(text, "|Hitem:(%d+)[^|]*|h.-|h", " %1 ")
	local itemIDs, isListed = {}, {}
	local function addID(itemID)
		itemID = tonumber(itemID)
		if itemID and itemID > 0 and not isListed[itemID] then
			isListed[itemID] = true
			table.insert(itemIDs, itemID)
		end
	end
	for segment in string.gmatch(text..",", "([^,]*),") do
		segment = string.gsub(segment, "^%s*(.-)%s*$", "%1")
		if segment ~= "" then
			local asNumber = tonumber(segment)
			if asNumber then
				addID(asNumber)
			else
				local byName = TyGearFindItemIDByName(segment)
				if byName then
					addID(byName)
				else
					--bare numeric lists without commas still work
					for itemIDText in string.gmatch(segment, "%d+") do
						addID(itemIDText)
					end
				end
			end
		end
	end
	return itemIDs
end

--fold the old greys exclusion list and whites ignore list into one keep list of grey and common item IDs
function TyGearMigrateVendorKeepList()
	if (TyGearDB.SellGreysExclusions == nil) and (TyGearDB.SellWhitesIgnoreList == nil) then
		return
	end
	local seen, ordered = {}, {}
	local function addList(text)
		for _, itemID in ipairs(TyGearParseItemIDList(text or "")) do
			if not seen[itemID] then
				seen[itemID] = true
				table.insert(ordered, itemID)
			end
		end
	end
	--preserve a customized whites ignore list; profession tools are hard-kept and need not be seeded
	if TyGearDB.SellWhitesIgnoreList ~= nil then
		addList(TyGearDB.SellWhitesIgnoreList)
	end
	addList(TyGearDB.SellGreysExclusions)
	TyGearDB.VendorKeepList = table.concat(ordered, ", ")
	TyGearDB.SellGreysExclusions = nil
	TyGearDB.SellWhitesIgnoreList = nil
end

--drop post-vanilla crafting tools that are not in WoW Forever from a saved keep list
function TyGearPruneForeverVendorKeepList()
	if not IS_WOW_FOREVER or not TyGearDB or TyGearDB.VendorKeepList == nil then
		return
	end
	if not TyGearCraftingToolItemIDsMissingOnForever then return end
	local ordered = {}
	local removed = false
	for _, itemID in ipairs(TyGearParseItemIDList(TyGearDB.VendorKeepList or "")) do
		if TyGearCraftingToolItemIDsMissingOnForever[itemID] then
			removed = true
		else
			table.insert(ordered, itemID)
		end
	end
	if removed then
		TyGearDB.VendorKeepList = table.concat(ordered, ", ")
	end
end

--drop items that were removed from the default keep list (fishing poles kept by subclass; non-gear whites never sold as white gear)
function TyGearPruneRemovedDefaultKeepListItems()
	if not TyGearDB or TyGearDB.VendorKeepList == nil then
		return
	end
	if not TyGearRemovedDefaultKeepListItemIDs then return end
	local ordered = {}
	local removed = false
	for _, itemID in ipairs(TyGearParseItemIDList(TyGearDB.VendorKeepList or "")) do
		if TyGearRemovedDefaultKeepListItemIDs[itemID] then
			removed = true
		else
			table.insert(ordered, itemID)
		end
	end
	if removed then
		TyGearDB.VendorKeepList = table.concat(ordered, ", ")
	end
end

--drop hard-kept profession tools from the editable keep-list text; they stay protected by ID set / subclass
function TyGearStripDefaultVendorKeepListItems()
	if not TyGearDB or TyGearDB.VendorKeepList == nil then
		return
	end
	if not TyGearCraftingToolItemIDSet then return end
	local ordered = {}
	local removed = false
	for _, itemID in ipairs(TyGearParseItemIDList(TyGearDB.VendorKeepList or "")) do
		if TyGearCraftingToolItemIDSet[itemID] then
			removed = true
		else
			table.insert(ordered, itemID)
		end
	end
	if removed then
		TyGearDB.VendorKeepList = table.concat(ordered, ", ")
	end
end

--greys which have a sell price but which vendors refuse to buy
TyGearUnsellableGreyItemIDs = {
	[200590] = true, --Carefully Rolled Message
	[200592] = true, --Dirty Old Satchel
	[200593] = true, --Sealed Expedition Note
	[200594] = true, --Thaelin's Second Favorite Comb
	[200595] = true, --Odorous Parchment
	[200596] = true, --Letter from Thaelin Darkanvil
	[200606] = true, --Previously Owned Map
	[228431] = true, --Rock Buddy
}

--greys which Keeper Ta'hult in Oribos takes as payment for the Baubleworm pets
TyGearKeeperTahultPetGreyItemIDs = {
	[3300] = true, --Rabbit's Foot
	[3670] = true, --Large Slimy Bone
	[6150] = true, --A Frayed Knot
	[11406] = true, --Rotting Bear Carcass
	[11944] = true, --Dark Iron Baby Booties
	[25402] = true, --The Stoppable Force
	[36812] = true, --Ground Gear
	[62072] = true, --Robble's Wobbly Staff
	[67410] = true, --Very Unlucky Rock
}

--state of selling greys and white gear at the open vendor; nil while not selling
local greySelling

--true when this class can equip the item. Nil when the client can't answer.
--A level requirement does not make this false; IsEquippableItem checks class and item type.
function TyGearPlayerCanEquipItem(itemID, link)
	local canEquip
	if IsEquippableItem then
		canEquip = IsEquippableItem(link or itemID)
	elseif C_Item and C_Item.IsEquippableItem then
		local ok
		ok, canEquip = pcall(C_Item.IsEquippableItem, itemID)
		if not ok then return nil end
	else
		return nil
	end
	if issecretvalue and issecretvalue(canEquip) then return nil end
	return canEquip and true or false
end

--weapons and armor a vendor pass may sell. Tabards and shirts stay (cosmetic; not evaluated).
function TyGearIsVendorWhiteGear(classID, equipLoc)
	if (classID ~= Enum.ItemClass.Weapon) and (classID ~= Enum.ItemClass.Armor) then
		return false
	end
	if (not equipLoc) or (equipLoc == "") or (equipLoc == "INVTYPE_NON_EQUIP")
	or (equipLoc == "INVTYPE_TABARD") or (equipLoc == "INVTYPE_BODY") or (equipLoc == "INVTYPE_BAG")
	or (equipLoc == "INVTYPE_QUIVER") or (equipLoc == "INVTYPE_AMMO")
	or (equipLoc == "INVTYPE_PROFESSION_TOOL") or (equipLoc == "INVTYPE_PROFESSION_GEAR") then
		return false
	end
	return true
end

function TyGearVendorSellOptionsEnabled()
	return TyGearDB
		and ((TyGearDB.AutoSellGreys == true)
			or TyGearWhiteGearSellModeSells(TyGearDB.WhiteGearSellMode))
end

--keptItemIDs, merchantCostItemIDs, upgradeBagSlots, questItemCache; includeMerchantCosts reads the open vendor
function TyGearBuildVendorSellContext(includeMerchantCosts, refreshUpgrades)
	local context = {
		keptItemIDs = {},
		merchantCostItemIDs = {},
		upgradeBagSlots = {},
		questItemCache = {},
		ignoreLocked = true,
	}
	if TyGearDB then
		local keepText = TyGearDB.VendorKeepList or ""
		if TyGearVendorKeepListCacheText ~= keepText then
			TyGearVendorKeepListCacheText = keepText
			TyGearWipeTable(TyGearVendorKeepListCacheIDs)
			for _, itemID in ipairs(TyGearParseItemIDList(keepText)) do
				TyGearVendorKeepListCacheIDs[itemID] = true
			end
		end
		for itemID in pairs(TyGearVendorKeepListCacheIDs) do
			context.keptItemIDs[itemID] = true
		end
	end
	--profession weapon tools stay unsold even when VendorKeepList was cleared
	for _, itemID in ipairs(TyGearCraftingToolItemIDs or {}) do
		context.keptItemIDs[itemID] = true
	end
	if includeMerchantCosts and GetMerchantNumItems and GetMerchantItemCostInfo and GetMerchantItemCostItem then
		for merchantIndex = 1, GetMerchantNumItems() do
			for costIndex = 1, (GetMerchantItemCostInfo(merchantIndex) or 0) do
				local _, _, costLink = GetMerchantItemCostItem(merchantIndex, costIndex)
				local costItemID = costLink and tonumber(string.match(costLink, "item:(%d+)"))
				if costItemID then
					context.merchantCostItemIDs[costItemID] = true
				end
			end
		end
	end
	-- Skip BestItems rebuild when an upgrade action will do the shared bag walk, or when already fresh.
	local upgradeQueued
	if refreshUpgrades and TyGearBestItemsDirty then
		for _, curAction in ipairs(TyGearActionQueue) do
			if curAction.t and curAction.action == "upgrade" then
				upgradeQueued = true
				break
			end
		end
	end
	if refreshUpgrades and TyGearBestItemsDirty and (not upgradeQueued) and TyGearUpdateBestItems then
		TyGearUpdateBestItems(false, true)
	elseif (not TyGearEquippedItems) or (not next(TyGearEquippedItems)) then
		if TyGearUpdateEquippedItems then TyGearUpdateEquippedItems() end
	end
	if TyGearBestItems then
		for invSlot, bestItem in pairs(TyGearBestItems) do
			--only protect bag gear that is still better than what is worn
			if bestItem.bag and bestItem.slot and (not bestItem.equipped) then
				local equipped = TyGearEquippedItems and TyGearEquippedItems[invSlot]
				if (not equipped) or (not equipped.info) or equipped.info.empty
				or ((bestItem.score or 0) > (equipped.score or 0)) then
					context.upgradeBagSlots[bestItem.bag..":"..bestItem.slot] = true
				end
			end
		end
	end
	return context
end

--crafting tools, the keep list, fishing poles, and profession equipment stay when selling whites
function TyGearIsKeptVendorItem(itemID, classID, subclassID, context)
	context = context or greySelling
	if context and context.keptItemIDs[itemID] then return true end
	--Skinning Knife, Mining Pick, Blacksmith Hammer, Arclight Spanner, fishing poles on the default list, …
	if itemID and TyGearCraftingToolItemIDSet and TyGearCraftingToolItemIDSet[itemID] then
		return true
	end
	local fishingPoleSubclass = Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole
	if fishingPoleSubclass and (classID == Enum.ItemClass.Weapon) and (subclassID == fishingPoleSubclass) then
		return true
	end
	--Dragonflight and later profession tools and accessories are not weapons or armor
	local professionClass = Enum.ItemClass and Enum.ItemClass.Profession
	if professionClass and (classID == professionClass) then
		return true
	end
	return false
end

--whether a white item should be sold by the white-gear sell mode
function TyGearShouldSellWhiteGear(itemID, link, classID, subclassID, equipLoc, context)
	context = context or greySelling
	if not TyGearWhiteGearSellModeSells(TyGearDB.WhiteGearSellMode) then
		return false
	end
	if TyGearIsKeptVendorItem(itemID, classID, subclassID, context) then return false end
	if context and context.merchantCostItemIDs[itemID] then return false end
	if not TyGearIsVendorWhiteGear(classID, equipLoc) then return false end
	if TyGearWhiteGearSellModeSellsAll(TyGearDB.WhiteGearSellMode) then return true end
	local canEquip = TyGearPlayerCanEquipItem(itemID, link)
	return canEquip == false
end

--read quality/class/equip/sell price for a bag slot; prefer live container data when GetItemInfo is empty or secret
local function TyGearGetBagItemVendorInfo(bag, slot, link, containerQuality, containerItemID)
	local itemID = containerItemID or (link and tonumber(string.match(link, "item:(%d+)")))
	local _, _, quality, _, _, _, _, _, equipLoc, _, sellPrice, classID, subclassID = GetItemInfo(link or itemID)

	local function isUsable(value)
		return value ~= nil and not (issecretvalue and issecretvalue(value))
	end

	if not isUsable(quality) then
		quality = containerQuality
	end
	if not isUsable(quality) then
		local item = TyGearCreateFromBagAndSlot(bag, slot)
		if item and item.IsItemEmpty and (not item:IsItemEmpty()) and item.GetItemQuality then
			local itemQuality = item:GetItemQuality()
			if isUsable(itemQuality) then
				quality = itemQuality
			end
		end
	end

	if (not isUsable(classID)) or (not isUsable(subclassID)) or (not isUsable(equipLoc)) or equipLoc == "" then
		local _, _, _, instantEquipLoc, _, instantClassID, instantSubclassID = GetItemInfoInstant(itemID or link)
		if not isUsable(classID) then classID = instantClassID end
		if not isUsable(subclassID) then subclassID = instantSubclassID end
		if (not isUsable(equipLoc)) or equipLoc == "" then equipLoc = instantEquipLoc end
	end

	if (not isUsable(sellPrice)) or sellPrice <= 0 then
		local _, _, _, _, _, _, _, _, _, _, idSellPrice = GetItemInfo(itemID)
		if isUsable(idSellPrice) and idSellPrice > 0 then
			sellPrice = idSellPrice
		end
	end

	return itemID, quality, sellPrice, classID, subclassID, equipLoc
end

--true when the item link carries a permanent enchant (item:itemID:enchantID:...)
--Random suffixes live in later link fields (bonus IDs on Forever), and temporary weapon
--buffs such as poisons, oils, and sharpening stones are not stored in this field.
function TyGearHasPermanentEnchant(link)
	if (type(link) ~= "string") or (issecretvalue and issecretvalue(link)) then return false end
	local enchantID = tonumber(string.match(link, "item:%d+:?(%d*)"))
	return (enchantID ~= nil) and (enchantID > 0)
end

--returns the sale value, link, and quality of the item in a bag slot if it should be sold to a vendor, or nil to keep it
--context defaults to the active greySelling session; junk marking passes its own context
--covers greys and, when those options are on, white weapons/armor TyGear would sell
function TyGearGetItemSaleValue(bag, slot, context)
	context = context or greySelling
	if not context then return end
	local count, locked, link, containerQuality, containerItemID = TyGearGetContainerItemInfo(bag, slot)
	if not link then return end
	count = count or 1
	if locked and (not context.ignoreLocked) then return end
	local itemID, quality, sellPrice, classID, subclassID, equipLoc = TyGearGetBagItemVendorInfo(bag, slot, link, containerQuality, containerItemID)
	--battle pets have battlepet: links and can't be sold
	if not itemID then return end
	--ignore list items, including the keep list, are not sold
	if TyGearIsLeftOut(itemID) then return end
	if (not quality) or (issecretvalue and issecretvalue(quality)) then return end
	if (not sellPrice) or (issecretvalue and issecretvalue(sellPrice)) or sellPrice <= 0 then return end

	local poorQuality = (Enum.ItemQuality and Enum.ItemQuality.Poor) or 0
	local commonQuality = (Enum.ItemQuality and Enum.ItemQuality.Common) or 1

	--keep list is all-inclusive for greys and common (white) item IDs
	if context.keptItemIDs[itemID] then return end

	if quality == poorQuality then
		--a white-gear pass must not sell greys unless that option is on
		if TyGearDB.AutoSellGreys ~= true then return end
		if TyGearUnsellableGreyItemIDs[itemID]
		or (TyGearDB.KeepKeeperTahultPetItems and TyGearKeeperTahultPetGreyItemIDs[itemID])
		or context.merchantCostItemIDs[itemID] then
			return
		end
		if TyGearDB.KeepUnboundGreyGear and ((classID == Enum.ItemClass.Weapon) or (classID == Enum.ItemClass.Armor)) then
			local isBound
			local itemLocation = TyGearItemLocationFromBagAndSlot(bag, slot)
			if C_Item and C_Item.IsBound and itemLocation then
				isBound = C_Item.IsBound(itemLocation)
			else
				isBound = TyGearItemContainsText(bag, slot, ITEM_SOULBOUND)
			end
			if not isBound then return end
		end
	elseif quality == commonQuality then
		--WhiteGearSellMode: same rules for vendor selling and junk marks
		if not TyGearShouldSellWhiteGear(itemID, link, classID, subclassID, equipLoc, context) then
			return
		end
	else
		return
	end

	--enchanted gear is never auto-sold or marked as junk
	if TyGearHasPermanentEnchant(link) then return end

	local bagSlotKey = bag..":"..slot
	if context.upgradeBagSlots[bagSlotKey] then return end
	--an item whose tooltip can't be read can't be ruled out as a quest item
	local cachedQuest = context.questItemCache[bagSlotKey]
	local isQuestItem, isTooltipUnreadable
	if cachedQuest ~= nil then
		isQuestItem, isTooltipUnreadable = cachedQuest[1], cachedQuest[2]
	else
		isQuestItem, isTooltipUnreadable = TyGearIsQuestItem(bag, slot)
		context.questItemCache[bagSlotKey] = { isQuestItem, isTooltipUnreadable }
	end
	if isQuestItem or isTooltipUnreadable then return end

	return sellPrice * count, link, quality
end

--counts sales which went through, judging by the item having left its bag slot; returns whether any sale is still pending
function TyGearSettleGreySales()
	local isAnySalePending = false
	for _, sale in pairs(greySelling.sales) do
		if not sale.isSold then
			local _, locked, link = TyGearGetContainerItemInfo(sale.bag, sale.slot)
			if link ~= sale.link then
				sale.isSold = true
				greySelling.soldValue = greySelling.soldValue + sale.value
				greySelling.soldCount = greySelling.soldCount + 1
				if sale.quality == 1 then
					greySelling.soldWhiteCount = greySelling.soldWhiteCount + 1
				else
					greySelling.soldGreyCount = greySelling.soldGreyCount + 1
				end
				if sale.link then
					table.insert(greySelling.soldItems, { link = sale.link, value = sale.value })
				end
			elseif locked then
				isAnySalePending = true
			end
		end
	end
	return isAnySalePending
end

--sells everything that should be sold and returns whether selling needs another pass
function TyGearSellGreysPass()
	local needsAnotherPass = TyGearSettleGreySales()
	for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS) do
		for slot = 1, GetContainerNumSlots(bag) do
			local value, link, quality = TyGearGetItemSaleValue(bag, slot)
			if value then
				local saleKey = bag..":"..slot..":"..link
				local sale = greySelling.sales[saleKey]
				if not sale then
					sale = { bag = bag, slot = slot, link = link, value = value, quality = quality, attempts = 0 }
					greySelling.sales[saleKey] = sale
				end
				if sale.attempts < 10 then
					sale.attempts = sale.attempts + 1
					UseContainerItem(bag, slot)
					needsAnotherPass = true
				end
			end
		end
	end
	return needsAnotherPass
end

function TyGearVendorShiftSkipMessage(modifier)
	local because = "because Shift was held while opening the vendor."
	if modifier == "bumper" then
		because = "because the left bumper was held while opening the vendor."
	end
	local sellWhites = TyGearWhiteGearSellModeSells(TyGearDB.WhiteGearSellMode)
	local sellGreys = (TyGearDB.AutoSellGreys == true)
	if sellWhites and sellGreys then
		return "TyGear: Not selling greys or common gear this time "..because
	elseif sellWhites then
		return "TyGear: Not selling common gear this time "..because
	end
	return "TyGear: Not selling greys this time "..because
end

-- tygear-vendor-sale-summary:begin
--one complete chat line per sold item, e.g. TyGear: Sold [Well-stitched Robe] for 55c.
function TyGearFormatVendorSaleSummary(soldItems)
	if (not soldItems) or (#soldItems == 0) then return end
	local lines = {}
	for _, item in ipairs(soldItems) do
		lines[#lines + 1] = "TyGear: Sold "..item.link.." for "..TyGearCashToString(item.value).."."
	end
	return table.concat(lines, "\n")
end

--last chat line after a vendor pass: how many things sold and what they paid
function TyGearFormatVendorSaleTotal(soldCount, soldValue)
	soldCount = tonumber(soldCount) or 0
	if soldCount <= 0 then return end
	local cash = TyGearCashToString(soldValue)
	if not cash or cash == "" then
		cash = "|cffeeeeee0|r|cffeda55fc|r"
	end
	local noun = (soldCount == 1) and "item" or "items"
	return "TyGear: Total sold: "..soldCount.." "..noun.." for "..cash.."."
end
-- tygear-vendor-sale-summary:end

function TyGearStartSellingGreys()
	if greySelling then TyGearStopSellingGreys() end
	local skipKind = TyGearVendorSkipKind(
		IsShiftKeyDown and IsShiftKeyDown() or false,
		TyGearLeftBumperHeld and TyGearLeftBumperHeld() or false,
		TyGearGamepadUIEnabled and TyGearGamepadUIEnabled() or false
	)
	if skipKind then
		TyGearPrint(TyGearVendorShiftSkipMessage(skipKind), 2)
		return
	end

	--refresh upgrades and include this vendor's payment items
	greySelling = TyGearBuildVendorSellContext(true, true)
	greySelling.sales = {}
	greySelling.soldValue = 0
	greySelling.soldCount = 0
	greySelling.soldGreyCount = 0
	greySelling.soldWhiteCount = 0
	greySelling.soldItems = {}
	greySelling.sellsGreys = (TyGearDB.AutoSellGreys == true)
	greySelling.sellsWhites = TyGearWhiteGearSellModeSells(TyGearDB.WhiteGearSellMode)
	greySelling.ignoreLocked = nil

	TyGearFrame:RegisterEvent("UI_ERROR_MESSAGE")
	TyGearQueueAction({ action = "sellgreys", t = GetTime() + 0.2 })
end

function TyGearStopSellingGreys(reason)
	if not greySelling then return end
	TyGearSettleGreySales()
	TyGearFrame:UnregisterEvent("UI_ERROR_MESSAGE")
	if greySelling.soldCount > 0 then
		local summary = TyGearFormatVendorSaleSummary(greySelling.soldItems)
		if summary then
			TyGearPrint(summary, 1)
		end
	end
	if reason then
		local what = "greys"
		if greySelling.sellsWhites and greySelling.sellsGreys then
			what = "items"
		elseif greySelling.sellsWhites then
			what = "common gear"
		end
		TyGearPrint("TyGear: Stopped selling "..what.." because "..reason..".", 1)
	end
	--total is its own message so it stays last, including when selling stops early
	if greySelling.soldCount > 0 then
		local total = TyGearFormatVendorSaleTotal(greySelling.soldCount, greySelling.soldValue)
		if total then
			TyGearPrint(total, 1)
		end
	end
	greySelling = nil
end

function TyGearSellGreysTick()
	--using a bag item with no vendor open would use or equip it instead of selling it
	if not (MerchantFrame and MerchantFrame:IsShown()) then
		TyGearStopSellingGreys()
		return
	end
	if not TyGearSellGreysPass() then
		TyGearStopSellingGreys()
	else
		TyGearQueueAction({ action = "sellgreys", t = GetTime() + 0.2 })
	end
end

function TyGearHandleSellingError(message)
	if (not greySelling) or (not message) or (issecretvalue and issecretvalue(message)) then return end
	if message == ERR_VENDOR_DOESNT_BUY then
		TyGearStopSellingGreys("this vendor doesn't buy items")
	elseif message == ERR_TOO_MUCH_GOLD then
		TyGearStopSellingGreys("you have max gold on this character")
	end
end

-- Vendor junk / bag-addon upgrade marks. One table so these do not each burn a main-chunk local.
-- bag slots TyGear would sell at a vendor; bag addons such as Baganator read this as junk
local vendorMarks = {
	slots = {},
	listeners = {},
	bagEventRegistered = nil,
	integrationsReady = nil,
	-- Baganator upgrade plugin: item links better than equipped gear
	upgradeLinks = {},
	upgradeListeners = {},
	upgradeBagEventWanted = nil,
	baganatorUpgradeRegistered = nil,
	context = nil,
	baganatorJunkRegistered = nil,
	bagnonJunkRegistered = nil,
	blizzardJunkRegistered = nil,
}

function TyGearIsVendorJunk(bag, slot)
	return vendorMarks.slots[bag..":"..slot] == true
end

function TyGearAddVendorJunkListener(callback)
	if type(callback) == "function" then
		table.insert(vendorMarks.listeners, callback)
	end
end

local function TyGearNotifyVendorJunkListeners()
	for _, callback in ipairs(vendorMarks.listeners) do
		pcall(callback)
	end
end

function TyGearSyncVendorJunkBagEvent()
	if not TyGearFrame then return end
	--upgrades also need BAG_UPDATE; keep it while either junk selling or upgrade marks are active
	local wantEvent = (TyGearVendorSellOptionsEnabled() or vendorMarks.upgradeBagEventWanted) and true or false
	if wantEvent and not vendorMarks.bagEventRegistered then
		pcall(TyGearFrame.RegisterEvent, TyGearFrame, "BAG_UPDATE")
		vendorMarks.bagEventRegistered = true
	elseif (not wantEvent) and vendorMarks.bagEventRegistered then
		pcall(TyGearFrame.UnregisterEvent, TyGearFrame, "BAG_UPDATE")
		vendorMarks.bagEventRegistered = nil
	end
end


function TyGearRefreshVendorJunkMarks()
	wipe(vendorMarks.slots)
	vendorMarks.context = nil
	if not TyGearVendorSellOptionsEnabled() then
		TyGearSyncVendorJunkBagEvent()
		TyGearNotifyVendorJunkListeners()
		return
	end
	local merchantOpen = MerchantFrame and MerchantFrame:IsShown()
	--refresh BestItems so bag whites beaten by worn gear are not kept as upgrades
	vendorMarks.context = TyGearBuildVendorSellContext(merchantOpen, true)
	for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS) do
		for slot = 1, GetContainerNumSlots(bag) do
			if TyGearGetItemSaleValue(bag, slot, vendorMarks.context) then
				vendorMarks.slots[bag..":"..slot] = true
			end
		end
	end
	TyGearSyncVendorJunkBagEvent()
	TyGearNotifyVendorJunkListeners()
end

function TyGearQueueVendorJunkRefresh()
	if not TyGearDB then return end
	local debounceUntil = GetTime() + 0.35
	for _, curAction in ipairs(TyGearActionQueue) do
		if curAction.t and (curAction.action == "vendorjunk") then
			if curAction.t < debounceUntil then
				curAction.t = debounceUntil
			end
			return
		end
	end
	TyGearQueueAction({ action = "vendorjunk", t = debounceUntil })
end


local function TyGearRegisterBaganatorJunkPlugin()
	if vendorMarks.baganatorJunkRegistered then return end
	if not (Baganator and Baganator.API and Baganator.API.RegisterJunkPlugin) then return end
	Baganator.API.RegisterJunkPlugin("TyGear", "tygear", function(bagID, slotID)
		if not TyGearVendorSellOptionsEnabled() then return false end
		local key = bagID..":"..slotID
		if vendorMarks.slots[key] then return true end
		--Baganator may query before the debounced cache rebuild finishes
		if not vendorMarks.context then
			vendorMarks.context = TyGearBuildVendorSellContext(false, true)
		end
		local isJunk = TyGearGetItemSaleValue(bagID, slotID, vendorMarks.context) and true or false
		if isJunk then
			vendorMarks.slots[key] = true
		end
		return isJunk
	end)
	TyGearAddVendorJunkListener(function()
		if Baganator.API.RequestItemButtonsRefresh then
			Baganator.API.RequestItemButtonsRefresh()
		end
	end)
	vendorMarks.baganatorJunkRegistered = true
end

local function TyGearRegisterBagnonJunkMarks()
	if vendorMarks.bagnonJunkRegistered then return end
	if not (Bagnon and Bagnon.Item and Bagnon.Item.UpdateBorder) then return end
	local UpdateBorder = Bagnon.Item.UpdateBorder
	local r, g, b = 0.62, 0.62, 0.62
	if GetItemQualityColor then
		r, g, b = GetItemQualityColor(0)
	end
	function Bagnon.Item:UpdateBorder(...)
		UpdateBorder(self, ...)
		--only override Bagnon's junk icon while TyGear is marking vendor-sell items
		if not TyGearVendorSellOptionsEnabled() then return end
		local bag, slot = self.GetBag and self:GetBag(), self.GetID and self:GetID()
		if (type(bag) ~= "number") or (not slot) then return end
		local junk = TyGearIsVendorJunk(bag, slot) and true or false
		if self.tyGearJunkShown ~= junk then
			self.tyGearJunkShown = junk
			if self.JunkIcon then
				self.JunkIcon:SetShown(junk)
			end
			if self.IconGlow then
				if junk then
					self.IconGlow:SetVertexColor(r, g, b, 0.5)
					self.IconGlow:Show()
				else
					-- leave glow to Bagnon unless we had shown junk
				end
			end
		elseif junk and self.JunkIcon and not self.JunkIcon:IsShown() then
			-- Bagnon may have hidden the icon after our last mark
			self.JunkIcon:Show()
		end
	end
	TyGearAddVendorJunkListener(function()
		if Bagnon.Frames and Bagnon.Frames.Update then
			Bagnon.Frames:Update()
		end
	end)
	vendorMarks.bagnonJunkRegistered = true
end

local function TyGearRegisterBlizzardBagJunkMarks()
	if vendorMarks.blizzardJunkRegistered then return end
	--own coin texture: default bags hide JunkIcon on every refresh, and white sell gear needs a mark
	local coins = setmetatable({}, { __mode = "k" })
	local function mark(button, bag, slot)
		if (not button) or (type(bag) ~= "number") or (not slot) then return end
		local junk = TyGearIsVendorJunk(bag, slot) and true or false
		if button.tyGearJunkShown == junk then return end
		button.tyGearJunkShown = junk
		local coin = coins[button]
		if not coin then
			if not junk then return end
			coin = button:CreateTexture(nil, "OVERLAY", nil, 6)
			local usedAtlas = coin.SetAtlas and pcall(coin.SetAtlas, coin, "bags-junkcoin", true)
			if not usedAtlas then
				coin:SetTexture("Interface\\Buttons\\UI-GroupLoot-Coin-Up")
				coin:SetSize(16, 16)
			end
			coin:SetPoint("TOPLEFT", 1, 0)
			coins[button] = coin
		end
		coin:SetShown(junk)
	end

	local refresh
	if _G.ContainerFrameContainer then
		local frames = { _G.ContainerFrameCombinedBags }
		for _, frame in ipairs(ContainerFrameContainer.ContainerFrames) do
			table.insert(frames, frame)
		end
		local function refreshFrame(frame)
			if not (frame and frame.EnumerateValidItems) then return end
			for _, button in frame:EnumerateValidItems() do
				if button and button.GetBagID then
					mark(button, button:GetBagID(), button:GetID())
				end
			end
		end
		for _, frame in ipairs(frames) do
			if frame and frame.UpdateItems then
				hooksecurefunc(frame, "UpdateItems", refreshFrame)
			end
		end
		refresh = function()
			for _, frame in ipairs(frames) do
				refreshFrame(frame)
			end
		end
	elseif _G.ContainerFrame_Update then
		local function refreshFrame(frame)
			if not frame then return end
			local name = frame:GetName()
			for i = 1, frame.size or 0 do
				local button = _G[name.."Item"..i]
				if button then
					mark(button, frame:GetID(), button:GetID())
				end
			end
		end
		hooksecurefunc("ContainerFrame_Update", refreshFrame)
		refresh = function()
			for i = 1, (NUM_CONTAINER_FRAMES or 0) do
				refreshFrame(_G["ContainerFrame"..i])
			end
		end
	end
	if refresh then
		TyGearAddVendorJunkListener(refresh)
		vendorMarks.blizzardJunkRegistered = true
	end
end

function TyGearSetupVendorJunkIntegrations()
	if vendorMarks.integrationsReady then
		--bag addons may load later; retry those registrations
		pcall(TyGearRegisterBaganatorJunkPlugin)
		pcall(TyGearRegisterBagnonJunkMarks)
		pcall(TyGearRegisterBaganatorUpgradePlugin)
		TyGearQueueVendorJunkRefresh()
		TyGearQueueUpgradeRefresh()
		return
	end
	vendorMarks.integrationsReady = true
	local isAddOnLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
	if isAddOnLoaded("Baganator") then
		pcall(TyGearRegisterBaganatorJunkPlugin)
		pcall(TyGearRegisterBaganatorUpgradePlugin)
	end
	if isAddOnLoaded("Bagnon") then
		pcall(TyGearRegisterBagnonJunkMarks)
	end
	pcall(TyGearRegisterBlizzardBagJunkMarks)
	TyGearQueueVendorJunkRefresh()
	TyGearQueueUpgradeRefresh()
end

--whether info would score better than the weakest valid equipped slot TyGear manages
-- Keep-list items only count as upgrades when they fill an empty slot (something > nothing).
function TyGearWouldUpgradeEquipped(info)
	if (not info) or info.empty or (not info.isGear) or TyGearIsItemIgnored(info) then
		return false
	end
	if info.classCannotUseWeapon then return false end
	if not (info.usable or info.Within5levels) then return false end
	if TyGearIsReagentBag(info) then
		TyGearAssignReagentBagSlots(info)
	end
	if (not info.validGearSlots) or TyGearAllValidGearSlotsProtected(info) then
		return false
	end
	if (not TyGearEquippedItems) or (not next(TyGearEquippedItems)) then
		if TyGearUpdateEquippedItems then TyGearUpdateEquippedItems() end
	end
	if not TyGearEquippedItems then return false end

	local keepOnly = TyGearIsVendorKeepOnly(info)
	local targetSlot, score, currentScore, equippedInfo = TyGearPickBestTargetGearSlot(info, TyGearEquippedItems, true)
	if not targetSlot then return false end

	if TyGearIsReagentBag(info) then
		local currentDedicated = TyGearIsReagentBag(equippedInfo)
		local currentProfession = TyGearUsesReagentBagSlot(equippedInfo)
		if currentProfession and (not currentDedicated) then
			return true
		end
	elseif TyGearUsesReagentBagSlot(info) and (not TyGearIsReagentBag(info)) then
		if TyGearIsReagentBag(equippedInfo) then
			return false
		end
	end

	if (not equippedInfo) or equippedInfo.empty then
		return true
	end
	-- Keep-list items stay unsold and do not replace worn gear; empty slots only.
	if keepOnly then
		return false
	end
	if info.isAmmoBag then
		local ranged = TyGearEquippedItems[INVSLOT_RANGED]
		local rangedInfo = ranged and ranged.info
		if rangedInfo and rangedInfo.isRangedWeapon
		and (not TyGearIsAmmoBagValidForRangedWeapon(info, rangedInfo)) then
			return false
		end
		local equippedValid = rangedInfo and TyGearIsAmmoBagValidForRangedWeapon(equippedInfo, rangedInfo)
		local candidateValid = (not rangedInfo) or (not rangedInfo.isRangedWeapon)
			or TyGearIsAmmoBagValidForRangedWeapon(info, rangedInfo)
		return candidateValid and ((score > currentScore) or (not equippedValid))
	end
	return score > currentScore
end

function TyGearIsItemLinkUpgrade(itemLink)
	if not itemLink then return false end
	local cached = vendorMarks.upgradeLinks[itemLink]
	if cached ~= nil then return cached end
	local info = TyGearReadItemInfo(nil, nil, nil, nil, itemLink)
	local isUpgrade = TyGearWouldUpgradeEquipped(info) and true or false
	vendorMarks.upgradeLinks[itemLink] = isUpgrade
	return isUpgrade
end

function TyGearAddUpgradeListener(callback)
	if type(callback) == "function" then
		table.insert(vendorMarks.upgradeListeners, callback)
	end
end

local function TyGearNotifyUpgradeListeners()
	for _, callback in ipairs(vendorMarks.upgradeListeners) do
		pcall(callback)
	end
end

function TyGearRefreshUpgradeMarks()
	if not TyGearDB then
		wipe(vendorMarks.upgradeLinks)
		TyGearSyncVendorJunkBagEvent()
		TyGearNotifyUpgradeListeners()
		return
	end
	-- When BestItems is dirty, rebuild BestItems and upgrade marks in one bag walk.
	if TyGearBestItemsDirty then
		TyGearUpdateBestItems(false, true)
	else
		wipe(vendorMarks.upgradeLinks)
		if (not TyGearEquippedItems) or (not next(TyGearEquippedItems)) then
			if TyGearUpdateEquippedItems then TyGearUpdateEquippedItems() end
		end
		TyGearWalkBagGear(function(info)
			if info and info.link then
				vendorMarks.upgradeLinks[info.link] = TyGearWouldUpgradeEquipped(info) and true or false
			end
		end)
	end
	TyGearSyncVendorJunkBagEvent()
	TyGearNotifyUpgradeListeners()
end

function TyGearQueueUpgradeRefresh()
	if not TyGearDB then return end
	local debounceUntil = GetTime() + 0.35
	for _, curAction in ipairs(TyGearActionQueue) do
		if curAction.t and (curAction.action == "upgrade") then
			if curAction.t < debounceUntil then
				curAction.t = debounceUntil
			end
			return
		end
	end
	TyGearQueueAction({ action = "upgrade", t = debounceUntil })
end

function TyGearRegisterBaganatorUpgradePlugin()
	if vendorMarks.baganatorUpgradeRegistered then return end
	if not (Baganator and Baganator.API and Baganator.API.RegisterUpgradePlugin) then return end
	Baganator.API.RegisterUpgradePlugin("TyGear", "tygear", function(itemLink)
		return TyGearIsItemLinkUpgrade(itemLink)
	end)
	TyGearAddUpgradeListener(function()
		if Baganator.API.RequestItemButtonsRefresh then
			if (not TyGearBaganatorUpgradeRefreshReason)
			and Baganator.Constants and Baganator.Constants.RefreshReason then
				TyGearBaganatorUpgradeRefreshReason = {
					Baganator.Constants.RefreshReason.ItemWidgets,
					Baganator.Constants.RefreshReason.Searches,
				}
			end
			Baganator.API.RequestItemButtonsRefresh(TyGearBaganatorUpgradeRefreshReason)
		end
	end)
	vendorMarks.baganatorUpgradeRegistered = true
	vendorMarks.upgradeBagEventWanted = true
	TyGearSyncVendorJunkBagEvent()
end

function TyGearIsQuestItem(container, slot)
	return TyGearItemContainsText(container, slot, ITEM_BIND_QUEST or "Quest Item")
end

--returns whether a left-side line of the bag item's tooltip is exactly the search text; the second return value is true when the tooltip couldn't be read
function TyGearItemContainsText(container, slot, search)
	TyGearTooltip:SetOwner(UIParent, "ANCHOR_NONE")
	TyGearTooltip:ClearLines()
	TyGearTooltip:SetBagItem(container, slot)
	local sawReadable, sawSecret
	for i=1, TyGearTooltip:NumLines() do
		local mytext = _G["TyGearTooltipTextLeft" .. i]
		if (mytext) then
			local text = mytext:GetText()
			--tooltip text can be a secret value under the Midnight addon restrictions; skip those lines
			if issecretvalue and issecretvalue(text) then
				sawSecret = true
			elseif text then
				sawReadable = true
				if (text == search) then
					return 1
				end
			end
		end
	end
	--only treat as unreadable when nothing could be compared
	if sawSecret and (not sawReadable) then
		return nil, true
	end
	return nil
end

function TyGearUpdateEquippedItem(invSlot)
	local link = GetInventoryItemLink and GetInventoryItemLink("player", invSlot) or nil
	if issecretvalue and link and issecretvalue(link) then
		link = nil
	end
	local cached = TyGearEquippedParsedBySlot[invSlot]
	-- Only reuse when the same non-nil link is still equipped. Empty slots re-read
	-- (cheap early return in ReadItemInfo) so a nil link during item-data load cannot
	-- stick an empty parse on a filled slot.
	if link and cached and cached.link == link and cached.info
	and not cached.info.empty and not TyGearItemInfoIsIncomplete(cached.info) then
		local slotInfo = TyGearEquippedItems[invSlot]
		if not slotInfo then
			slotInfo = {}
			TyGearEquippedItems[invSlot] = slotInfo
		end
		local info = slotInfo.info
		-- Cache stores the live slot info by reference. In-place copy into that same
		-- table wipes it (leaving only equipped=true after the flag write below), so
		-- equipped neck/etc. compare as "nothing (0)". SyncTwoHandTabardSlot can also
		-- point MH at EMPTY_SLOT_INFO; never mutate that shared sentinel.
		if info == cached.info then
			-- already the cached parse; refresh flags/score below
		elseif type(info) == "table" and info ~= EMPTY_SLOT_INFO then
			TyGearCopyItemInfoInto(info, cached.info)
		else
			info = TyGearCloneItemInfo(cached.info)
		end
		info.equipped = true
		TyGearApplyIgnoreAndProtectedFlags(info)
		slotInfo.info = info
		slotInfo.score = TyGearDetermineItemScore(info, invSlot)
		slotInfo.equipped = 1
		slotInfo.bag = nil
		slotInfo.slot = nil
		return
	end
	local info = TyGearReadItemInfo(invSlot, nil, nil, nil, nil, nil, false)
	-- Durable equipped parse: clone off scratch if a future caller passes reuseScratch.
	if info == TyGearScratchItemInfo then
		info = TyGearCloneItemInfo(info)
		info.item = TyGearScratchItemInfo.item
		info.itemLocation = TyGearScratchItemInfo.itemLocation
	end
	TyGearEquippedParsedBySlot[invSlot] = {
		link = (info and not info.empty and (info.link or link)) or nil,
		info = info,
	}
	local score = TyGearDetermineItemScore(info, invSlot)
	local slotInfo = TyGearEquippedItems[invSlot]
	if not slotInfo then
		slotInfo = {}
		TyGearEquippedItems[invSlot] = slotInfo
	end
	slotInfo.info = info
	slotInfo.score = score
	slotInfo.equipped = 1
	slotInfo.bag = nil
	slotInfo.slot = nil
end

function TyGearSyncTwoHandTabardSlot()	--pretend the tabard slot is a separate slot for 2-handers
	if (TyGearEquippedItems[INVSLOT_MAINHAND] and
	TyGearEquippedItems[INVSLOT_MAINHAND].info and
	TyGearEquippedItems[INVSLOT_MAINHAND].info.is2hWeapon and
	(not ((weapons == "2hDW") and CanDualWield() and IsPlayerSpell(46917)))) then
		local mh = TyGearEquippedItems[INVSLOT_MAINHAND]
		TyGearEquippedItems[INVSLOT_TABARD] = {
			info = mh.info,
			score = mh.score,
			equipped = mh.equipped,
		}
		mh.info = EMPTY_SLOT_INFO
		mh.score = 0
		mh.equipped = nil
	else
		local tabard = TyGearEquippedItems[INVSLOT_TABARD]
		if not tabard then
			tabard = {}
			TyGearEquippedItems[INVSLOT_TABARD] = tabard
		end
		tabard.info = EMPTY_SLOT_INFO
		tabard.score = 0
		tabard.equipped = nil
	end
end

function TyGearSyncBestItemWithEquipped(invSlot)
	if (not TyGearBestItems) or (not TyGearEquippedItems) or (not invSlot) then return end
	local equipped = TyGearEquippedItems[invSlot]
	local best = TyGearBestItems[invSlot]
	if not equipped then return end
	if not best then
		TyGearBestItems[invSlot] = {
			info = equipped.info,
			score = equipped.score,
			equipped = equipped.equipped,
		}
		return
	end
	if equipped.info and (not equipped.info.empty) and best.info and (
		(equipped.info.guid and best.info.guid and equipped.info.guid == best.info.guid) or
		(equipped.info.link and best.info.link and equipped.info.link == best.info.link) or
		(equipped.info.id and best.info.id and equipped.info.id == best.info.id and best.equipped)
	) then
		best.info = equipped.info
		best.score = equipped.score
		best.equipped = 1
		best.bag = nil
		best.slot = nil
	elseif best.equipped then
		best.info = equipped.info
		best.score = equipped.score
		best.equipped = equipped.equipped
		best.bag = nil
		best.slot = nil
	elseif best.bag and equipped.info and (not equipped.info.empty)
	and ((best.score or 0) <= (equipped.score or 0)) then
		--manual equip of better gear: bag candidate is no longer an upgrade
		best.info = equipped.info
		best.score = equipped.score
		best.equipped = equipped.equipped
		best.bag = nil
		best.slot = nil
	end
end

function TyGearHandleEquipmentChanged(invSlot)
	if (not TyGearEquippedItems) or (not next(TyGearEquippedItems)) then
		TyGearQueueLocalUpdate()
		return
	end
	if not TyGearCurrentWeighting then
		TyGearSetStatWeights()
	end
	if not invSlot then
		TyGearQueueLocalUpdate()
		return
	end
	local weaponChange = (invSlot == INVSLOT_MAINHAND) or (invSlot == INVSLOT_OFFHAND) or (invSlot == INVSLOT_TABARD)
	local function fishingHeld()
		if TyGearSlotHeldForFishing(invSlot) then return true end
		if weaponChange and (
			TyGearSlotHeldForFishing(INVSLOT_MAINHAND)
			or TyGearSlotHeldForFishing(INVSLOT_OFFHAND)
			or TyGearSlotHeldForFishing(INVSLOT_TABARD)
		) then
			return true
		end
	end
	local wasFishing = fishingHeld()
	TyGearUpdateEquippedItem(invSlot)
	if invSlot == INVSLOT_MAINHAND or invSlot == INVSLOT_OFFHAND then
		-- MH/OH changes can move the pretended 2H tabard slot
		if invSlot == INVSLOT_OFFHAND then
			TyGearUpdateEquippedItem(INVSLOT_MAINHAND)
		end
		TyGearSyncTwoHandTabardSlot()
		TyGearSyncBestItemWithEquipped(INVSLOT_MAINHAND)
		TyGearSyncBestItemWithEquipped(INVSLOT_OFFHAND)
		TyGearSyncBestItemWithEquipped(INVSLOT_TABARD)
	else
		TyGearSyncBestItemWithEquipped(invSlot)
	end
	local nowFishing = fishingHeld()
	-- a pole or fishing hat just went on: drop weapon/slot swaps that were already queued
	if nowFishing then
		TyGearDropQueuedEquipsHeldForFishing()
	end
	-- fishing gear came off: pick up the upgrades that were left in the bags
	if wasFishing and not nowFishing then
		TyGearMarkBestItemsDirty()
		TyGearQueueScan()
	end
end

function TyGearUpdateEquippedItems()
	TyGearRefreshReagentBagSlot()
	TyGearSetStatWeights()
	if not TyGearEquippedItems then
		TyGearEquippedItems = {}
	end
	-- Update in place so unchanged slots can reuse TyGearEquippedParsedBySlot.
	-- SyncTwoHandTabardSlot still reshuffles MH into the virtual tabard slot afterward.
	for invSlot = INVSLOT_FIRST_EQUIPPED, TyGearLastManagedGearSlot do
		if TyGearIsManagedGearSlot(invSlot) and invSlot ~= INVSLOT_TABARD then
			TyGearUpdateEquippedItem(invSlot)
		end
	end
	TyGearSyncTwoHandTabardSlot()
end

function TyGearResetBestItemsFromEquipped()
	if (not TyGearEquippedItems) or (not next(TyGearEquippedItems)) then
		TyGearUpdateEquippedItems()
	end
	if not TyGearBestItems then
		TyGearBestItems = {}
	else
		TyGearWipeTable(TyGearBestItems)
	end
	for invSlot, data in pairs(TyGearEquippedItems) do
		TyGearBestItems[invSlot] = {
			info = data.info,
			score = data.score,
			equipped = data.equipped,
		}
	end
	if not TyGearBestItemsAlreadyAdded then
		TyGearBestItemsAlreadyAdded = {}
	else
		TyGearWipeTable(TyGearBestItemsAlreadyAdded)
	end
end

-- GetItemInfoInstant's first return is the item id, not the name.
-- Returns name, itemSubType, classID, subclassID, equipLoc.
function TyGearItemIdentity(itemID, skipName)
	if not itemID or not GetItemInfoInstant then return end
	local ok, _, _, itemSubType, equipLoc, _, classID, subclassID = pcall(GetItemInfoInstant, itemID)
	if not ok then return end
	if issecretvalue then
		if issecretvalue(itemSubType) then itemSubType = nil end
		if issecretvalue(equipLoc) then equipLoc = nil end
		if issecretvalue(classID) then classID = nil end
		if issecretvalue(subclassID) then subclassID = nil end
	end
	local name
	if not skipName and C_Item and C_Item.GetItemNameByID then
		local nameOk, itemName = pcall(C_Item.GetItemNameByID, itemID)
		if nameOk and type(itemName) == "string" and itemName ~= "" and not (issecretvalue and issecretvalue(itemName)) then
			name = itemName
		end
	end
	return name, itemSubType, classID, subclassID, equipLoc
end

-- Single bag walk for BestItems and/or upgrade marks (P0-4). Uses scratch ReadItemInfo.
function TyGearWalkBagGear(visitor)
	if type(visitor) ~= "function" then return end
	for bag = 0, TyGearGetLastBagToScan() do
		local slotMax = GetContainerNumSlots(bag) or 0
		for slot = 1, slotMax do
			local itemID = GetContainerItemID and GetContainerItemID(bag, slot)
			if itemID then
				local isGear = (C_Item.GetItemInventoryTypeByID(itemID) or 0) > 0
				if not isGear then
					-- Special bags can lack an inventory type. Only their class data matters here.
					local _, _, classID, subclassID, equipLoc = TyGearItemIdentity(itemID, true)
					isGear = TyGearIsDedicatedReagentBag(classID, subclassID, equipLoc)
						or TyGearIsProfessionOrSoulBag(classID, subclassID)
				end
				if isGear then
					local info = TyGearReadItemInfo(nil, nil, bag, slot, nil, nil, true, itemID)
					visitor(info, bag, slot)
				end
			end
		end
	end
end

function TyGearScanBagsForBestItems(fillUpgradeMarks)
	if fillUpgradeMarks then
		wipe(vendorMarks.upgradeLinks)
	end
	TyGearWalkBagGear(function(info, bag, slot)
		TyGearConsiderItem(info, bag, slot, nil)
		if fillUpgradeMarks and info and info.link then
			vendorMarks.upgradeLinks[info.link] = TyGearWouldUpgradeEquipped(info) and true or false
		end
	end)
end

function TyGearUpdateBestItems(skipBagScan, fillUpgradeMarks)
	TyGearUpdateEquippedItems()
	TyGearResetBestItemsFromEquipped()
	if not skipBagScan then
		TyGearScanBagsForBestItems(fillUpgradeMarks)
	end
	-- Bag scan never re-homes worn weapons; fix MH/OH when the better MH is in OH.
	TyGearOptimizeWeaponHandAssignments()
	-- Keep dirty when item data was still loading so the next junk/upgrade refresh rescans.
	if not TyGearSomeItemDataIsMissing then
		TyGearBestItemsDirty = false
	end
	if (not fillUpgradeMarks) and TyGearQueueUpgradeRefresh then TyGearQueueUpgradeRefresh() end
end

-- Forever's gamepad popup handler only drives StaticPopups. A plain frame never
-- receives A / B. OnAccept and OnCancel are omitted on purpose: they run inside
-- the face-button click, and the close that follows calls
-- SetPreferredGamepadInteractTarget, which addons are not allowed to taint.
TyGearCraftedPopup = "TYGEAR_CRAFTED_GEAR"

-- tygear-crafted-prompt:begin
function TyGearCraftedGearPromptDialogInfo(equipText, leaveText)
	return {
		text = "%s",
		button1 = equipText,
		button2 = leaveText,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
end

function TyGearKeepPercentForPopup(value)
	return string.gsub(tostring(value), "%%", "%%%%")
end

function TyGearEnsureCraftedGearPromptDialog()
	if TyGearCraftedGearPromptDialogRegistered or not StaticPopupDialogs then
		return
	end
	StaticPopupDialogs[TyGearCraftedPopup] = TyGearCraftedGearPromptDialogInfo(L["Equip"], L["Leave in bags"])
	TyGearCraftedGearPromptDialogRegistered = true
end

function TyGearCraftedGearPromptChoiceFromButton(buttonIndex)
	if buttonIndex == 1 then return "equip" end
	if buttonIndex == 2 then return "leave" end
end
-- tygear-crafted-prompt:end

function TyGearClearConfirmedCraftedEquip(batch)
	if type(batch) ~= "table" then return end
	local function clear(piece)
		if type(piece) ~= "table" then return end
		if piece.info then TyGearClearCraftedGearEquipAllow(piece.info) end
		if piece.pairOffHand then clear(piece.pairOffHand) end
	end
	if batch.pieces then
		for _, piece in ipairs(batch.pieces) do
			clear(piece)
		end
	end
	clear(batch.weapon)
end

-- Skip a repeat of the upgrade line after the player has already been asked,
-- or after they chose Leave in bags for this item id.
function TyGearUpgradeAnnouncementIsQuiet(info, other)
	local function one(item)
		if not item or item.empty then return true end
		if not TyGearItemIsUnboundCraftedGear(item) then return false end
		if TyGearShouldAutoConfirmCrafted(item.rarity) or TyGearCraftedGearEquipIsAllowed(item) then
			return false
		end
		if TyGearCraftedGearWasLeftInBags(item) then return true end
		local itemID = TyGearCraftedGearItemID(item)
		if itemID and TyGearCraftedGearAnnounced[itemID] then return true end
		return false
	end
	if other then
		return one(info) and one(other)
	end
	return one(info)
end

-- Bind-cell upgrade suggestions, locked-slot warnings, Equipping reminders, and
-- the fishing-hold line reprint on every bag or loot scan. Remember each unique
-- line and print it at most once per 15 minutes. A different unique line still
-- prints immediately.
-- Locked-slot keys follow the printed line (item id/name + decision). GUID, bind
-- flags, and the announce slot can change between a loot scan and a bag scan while
-- the chat line stays identical. After combat, item ids can also appear only on the
-- later loot scan; remember both the id key and the name key so that reprint stays quiet.
-- The fishing-hold line is one sentence for every held slot. Remember that print
-- on its own timestamp, not in the bind/locked-slot table, so a later warning
-- cannot clear it. A later gear scan while fishing gear is worn can still announce
-- the hold. GUID, item id, or name settling must not reprint the same fishing warning.
-- tygear-bind-upgrade-throttle:begin
TyGearBindUpgradeSuggestionInterval = 15 * 60
TyGearBindUpgradeSuggestionPrintedAt = TyGearBindUpgradeSuggestionPrintedAt or {}
TyGearBindCellBlockedEquipMessage = "Would equip if automatic equipping for this rarity and bind type was enabled."
TyGearLockedSlotWarningPrefix = "Would equip, but slot "
TyGearLockedSlotWarningSuffix = " is locked."

function TyGearUpgradeSuggestionItemToken(info)
	if not info or info.empty then return "empty" end
	if info.guid and info.guid ~= "" then return "g:"..tostring(info.guid) end
	if info.link and info.link ~= "" then return "l:"..tostring(info.link) end
	if info.id then return "i:"..tostring(info.id) end
	if info.name and info.name ~= "" then return "n:"..tostring(info.name) end
	return "?"
end

function TyGearUpgradeSuggestionBindGateToken(info)
	if not info or info.empty then return "empty" end
	local bind = "u"
	if info.soulbound then
		bind = "s"
	elseif info.bop then
		bind = "p"
	elseif info.boe then
		bind = "e"
	end
	if info.tradeable then
		bind = bind.."t"
	elseif info.tradeableUnknown then
		bind = bind.."?"
	end
	local crafted = "0"
	if TyGearItemIsUnboundCraftedGear and TyGearItemIsUnboundCraftedGear(info) then
		crafted = "1"
	end
	return tostring(info.rarity or "")..":"..bind..":"..crafted
end

function TyGearBindUpgradeSuggestionKey(candidate, equipped, otherCandidate, otherEquipped, slot, decision)
	local key = tostring(slot or "")
		.."|"..TyGearUpgradeSuggestionItemToken(candidate)
		..">"..TyGearUpgradeSuggestionItemToken(equipped)
		.."|"..TyGearUpgradeSuggestionBindGateToken(candidate)
	if otherCandidate or otherEquipped then
		key = key
			.."+"..TyGearUpgradeSuggestionItemToken(otherCandidate)
			..">"..TyGearUpgradeSuggestionItemToken(otherEquipped)
			.."|"..TyGearUpgradeSuggestionBindGateToken(otherCandidate)
	end
	return key.."|"..tostring(decision or "")
end

function TyGearShouldPrintBindUpgradeSuggestion(key, now)
	if type(TyGearBindUpgradeSuggestionPrintedAt) ~= "table" then
		TyGearBindUpgradeSuggestionPrintedAt = {}
	end
	if type(key) ~= "string" or key == "" then return true end
	if now == nil then
		now = (GetTime and GetTime()) or 0
	end
	local interval = TyGearBindUpgradeSuggestionInterval or (15 * 60)
	local last = TyGearBindUpgradeSuggestionPrintedAt[key]
	if type(last) == "number" and (now - last) < interval then
		return false
	end
	for printedKey, printedAt in pairs(TyGearBindUpgradeSuggestionPrintedAt) do
		if type(printedAt) ~= "number" or (now - printedAt) >= interval then
			TyGearBindUpgradeSuggestionPrintedAt[printedKey] = nil
		end
	end
	TyGearBindUpgradeSuggestionPrintedAt[key] = now
	return true
end

function TyGearDecisionIsLockedSlotWarning(decision)
	if type(decision) ~= "string" then return false end
	local prefix = TyGearLockedSlotWarningPrefix
	local suffix = TyGearLockedSlotWarningSuffix
	if #decision <= (#prefix + #suffix) then return false end
	return decision:sub(1, #prefix) == prefix and decision:sub(-#suffix) == suffix
end

-- Printed upgrade lines identify gear by link/name. GUID and bind flags can settle
-- after the first scan, and 2H vs 1H+empty-OH paths use different announce slots,
-- while chat still shows the same locked-slot sentence. Item ids can also be missing
-- on the first post-combat scan and present on the next loot scan.
function TyGearLockedSlotWarningReadable(value)
	if value == nil then return nil end
	if issecretvalue then
		local ok, secret = pcall(issecretvalue, value)
		if (not ok) or secret then return nil end
	end
	return value
end

function TyGearLockedSlotWarningPlainName(name)
	name = TyGearLockedSlotWarningReadable(name)
	if type(name) ~= "string" or name == "" then return nil end
	if string.find(name, "|", 1, true) then
		name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	end
	if name == "" then return nil end
	return name
end

function TyGearLockedSlotWarningItemParts(info)
	if not info or info.empty then return nil, nil, true end
	local link = TyGearLockedSlotWarningReadable(info.link)
	local id = TyGearLockedSlotWarningReadable(info.id)
	local name = TyGearLockedSlotWarningPlainName(info.name)
	if type(link) == "string" and link ~= "" then
		if not id then id = tonumber(link:match("item:(%d+)")) end
		if not name then name = TyGearLockedSlotWarningPlainName(link:match("%[(.-)%]")) end
	end
	if type(id) == "string" then id = tonumber(id) end
	if type(id) ~= "number" then id = nil end
	return id, name, false
end

function TyGearLockedSlotWarningItemToken(info, useName)
	local id, name, empty = TyGearLockedSlotWarningItemParts(info)
	if empty then return "empty" end
	if useName then
		if name then return "n:"..name end
		if id then return "i:"..tostring(id) end
	else
		if id then return "i:"..tostring(id) end
		if name then return "n:"..name end
	end
	local guid = TyGearLockedSlotWarningReadable(info.guid)
	if type(guid) == "string" and guid ~= "" then return "g:"..guid end
	return "?"
end

function TyGearLockedSlotWarningKey(candidate, equipped, otherCandidate, otherEquipped, decision, useName)
	local otherCand = otherCandidate
	if otherCand and otherCand.empty then otherCand = nil end
	local otherEq = otherEquipped
	if otherEq and otherEq.empty then otherEq = nil end
	local key = TyGearLockedSlotWarningItemToken(candidate, useName)
		..">"..TyGearLockedSlotWarningItemToken(equipped, useName)
	if otherCand or otherEq then
		key = key
			.."+"..TyGearLockedSlotWarningItemToken(otherCand, useName)
			..">"..TyGearLockedSlotWarningItemToken(otherEq, useName)
	end
	return key.."|"..tostring(decision or "")
end

function TyGearShouldPrintLockedSlotWarning(candidate, equipped, otherCandidate, otherEquipped, decision, now)
	if type(TyGearBindUpgradeSuggestionPrintedAt) ~= "table" then
		TyGearBindUpgradeSuggestionPrintedAt = {}
	end
	if now == nil then
		now = (GetTime and GetTime()) or 0
	end
	local interval = TyGearBindUpgradeSuggestionInterval or (15 * 60)
	local idKey = TyGearLockedSlotWarningKey(candidate, equipped, otherCandidate, otherEquipped, decision, false)
	local nameKey = TyGearLockedSlotWarningKey(candidate, equipped, otherCandidate, otherEquipped, decision, true)
	local lastId = TyGearBindUpgradeSuggestionPrintedAt[idKey]
	local lastName = TyGearBindUpgradeSuggestionPrintedAt[nameKey]
	local seenAt
	if type(lastId) == "number" and (now - lastId) < interval then
		seenAt = lastId
	elseif type(lastName) == "number" and (now - lastName) < interval then
		seenAt = lastName
	end
	if seenAt then
		TyGearBindUpgradeSuggestionPrintedAt[idKey] = seenAt
		TyGearBindUpgradeSuggestionPrintedAt[nameKey] = seenAt
		return false
	end
	for printedKey, printedAt in pairs(TyGearBindUpgradeSuggestionPrintedAt) do
		if type(printedAt) ~= "number" or (now - printedAt) >= interval then
			TyGearBindUpgradeSuggestionPrintedAt[printedKey] = nil
		end
	end
	TyGearBindUpgradeSuggestionPrintedAt[idKey] = now
	TyGearBindUpgradeSuggestionPrintedAt[nameKey] = now
	return true
end

-- Chat prints one fishing-hold sentence no matter which slot or bag item caused it.
-- Keep a dedicated timestamp so wiping the bind/locked-slot table cannot reprint it.
TyGearFishingHoldWarningMessage = "Fishing equipment is equipped, so better gear for that slot stays in your bags."
TyGearFishingHoldWarningPrintedAt = TyGearFishingHoldWarningPrintedAt or nil
TyGearFishingHoldWarningPrintedSession = TyGearFishingHoldWarningPrintedSession or nil

function TyGearFishingHoldWarningKey()
	return "fishing-hold|"..tostring(TyGearFishingHoldWarningMessage or "")
end

-- Use GetTime only. time() is unix seconds, and mixing it with uptime makes
-- now - last jump past 15 minutes and reprint the fishing line on the next loot.
function TyGearWarningThrottleNow()
	if not GetTime then return nil end
	local ok, stamp = pcall(GetTime)
	if not ok then return nil end
	if TyGearIsSecret and TyGearIsSecret(stamp) then return nil end
	if type(stamp) ~= "number" then return nil end
	return stamp
end

function TyGearShouldPrintFishingHoldWarning(now)
	local interval = TyGearBindUpgradeSuggestionInterval or (15 * 60)
	if now == nil then
		now = TyGearWarningThrottleNow and TyGearWarningThrottleNow() or nil
	end
	if TyGearIsSecret and TyGearIsSecret(now) then now = nil end
	if type(now) ~= "number" then now = nil end
	local last = TyGearFishingHoldWarningPrintedAt
	if type(last) ~= "number" then last = nil end
	if TyGearFishingHoldWarningPrintedSession then
		if now and last then
			-- A backward clock is not a new window. Stay quiet until this clock
			-- catches up to the stored reading plus 15 minutes.
			if (now - last) < interval then
				return false
			end
		else
			-- Already printed, and this reading cannot be compared with the stored one.
			-- Start the window once a clock is readable, and do not reprint.
			if now and not last then
				TyGearFishingHoldWarningPrintedAt = now
			end
			return false
		end
	end
	if now then
		TyGearFishingHoldWarningPrintedAt = now
	end
	TyGearFishingHoldWarningPrintedSession = true
	return true
end

-- Same bag upgrade can be announced again on every fish-loot scan while the item
-- is still waiting in the bags. Key the Equipping reminder like a locked-slot line
-- so GUID, bind flags, and name-only versus id scans do not reprint it.
function TyGearEquipSuggestionKey(candidate, equipped, otherCandidate, otherEquipped, decision, useName)
	return "equip|"..TyGearLockedSlotWarningKey(candidate, equipped, otherCandidate, otherEquipped, decision, useName)
end

TyGearEquipSuggestionPrintedAt = TyGearEquipSuggestionPrintedAt or {}

function TyGearShouldPrintEquipSuggestion(candidate, equipped, otherCandidate, otherEquipped, decision, now)
	if type(TyGearEquipSuggestionPrintedAt) ~= "table" then
		TyGearEquipSuggestionPrintedAt = {}
	end
	if now == nil then
		now = TyGearWarningThrottleNow and TyGearWarningThrottleNow() or nil
	end
	if TyGearIsSecret and TyGearIsSecret(now) then now = nil end
	if type(now) ~= "number" then now = nil end
	local interval = TyGearBindUpgradeSuggestionInterval or (15 * 60)
	local idKey = TyGearEquipSuggestionKey(candidate, equipped, otherCandidate, otherEquipped, decision, false)
	local nameKey = TyGearEquipSuggestionKey(candidate, equipped, otherCandidate, otherEquipped, decision, true)
	local lastId = TyGearEquipSuggestionPrintedAt[idKey]
	local lastName = TyGearEquipSuggestionPrintedAt[nameKey]
	local last = lastId
	if type(last) ~= "number" then last = lastName end
	if type(last) == "number" then
		if not now then
			return false
		end
		-- A stamp of 0 means the first print had no readable clock. Start the
		-- window on this reading and do not reprint. A backward clock stays quiet.
		if last == 0 or (now - last) < interval then
			local stamp = last
			if last == 0 then stamp = now end
			TyGearEquipSuggestionPrintedAt[idKey] = stamp
			TyGearEquipSuggestionPrintedAt[nameKey] = stamp
			return false
		end
	end
	local stamp = now or 0
	if now then
		for printedKey, printedAt in pairs(TyGearEquipSuggestionPrintedAt) do
			if type(printedAt) ~= "number" or (printedAt ~= 0 and (now - printedAt) >= interval) then
				TyGearEquipSuggestionPrintedAt[printedKey] = nil
			end
		end
	end
	TyGearEquipSuggestionPrintedAt[idKey] = stamp
	TyGearEquipSuggestionPrintedAt[nameKey] = stamp
	return true
end

function TyGearShouldAnnounceUpgradeSuggestion(candidate, equipped, otherCandidate, otherEquipped, slot, decision)
	if TyGearUpgradeAnnouncementIsQuiet(candidate, otherCandidate) then
		return false
	end
	if TyGearDecisionIsLockedSlotWarning(decision) then
		return TyGearShouldPrintLockedSlotWarning(candidate, equipped, otherCandidate, otherEquipped, decision)
	end
	if decision == TyGearBindCellBlockedEquipMessage then
		return TyGearShouldPrintBindUpgradeSuggestion(
			TyGearBindUpgradeSuggestionKey(candidate, equipped, otherCandidate, otherEquipped, slot, decision)
		)
	end
	if decision == "Equipping." then
		return TyGearShouldPrintEquipSuggestion(candidate, equipped, otherCandidate, otherEquipped, decision)
	end
	return true
end

function TyGearAnnounceFishingHoldWarning()
	-- TyGearPrint owns the 15-minute gate for this sentence.
	TyGearPrint("TyGear: "..TyGearFishingHoldWarningMessage, 1)
end
-- tygear-bind-upgrade-throttle:end

function TyGearAcceptCraftedGearPrompt()
	local pending = TyGearCraftedGearPromptPiece
	TyGearCraftedGearPromptPiece = nil
	TyGearCraftedGearPromptItemID = nil
	if not pending or not pending.info then return end
	local pendingID = TyGearCraftedGearItemID(pending.info)
	if pendingID then TyGearCraftedGearAnnounced[pendingID] = nil end
	TyGearAllowCraftedGearEquip(pending.info)
	if TyGearQueueScan then TyGearQueueScan() end
end

function TyGearCancelCraftedGearPrompt()
	local pending = TyGearCraftedGearPromptPiece
	if not pending or not pending.info then return end
	TyGearCraftedGearPromptPiece = nil
	TyGearCraftedGearPromptItemID = nil
	TyGearRememberCraftedGearLeftInBags(pending.info)
	local pendingLink = pending.info.link or pending.info.name or "That item"
	local safeLink = string.gsub(pendingLink, "%%", "%%%%")
	TyGearPrint("TyGear: "..L["%s will stay in your bags until you log in again."]:format(safeLink), 1)
end

function TyGearCraftedGearPromptIsShown()
	return StaticPopup_Visible and StaticPopup_Visible(TyGearCraftedPopup) and true or false
end

-- tygear-crafted-prompt-bind:begin
function TyGearFinishCraftedGearPrompt(choice)
	if choice == "equip" then
		TyGearAcceptCraftedGearPrompt()
	else
		TyGearCancelCraftedGearPrompt()
	end
end

function TyGearCraftedGearPromptButton(dialog, index)
	if type(dialog) ~= "table" then return end
	local getterName = "GetButton"..tostring(index)
	local getter = dialog[getterName]
	if type(getter) == "function" then
		local button = getter(dialog)
		if button then return button end
	end
	local button = dialog["button"..tostring(index)]
	if button then return button end
	if dialog.GetName then
		local name = dialog:GetName()
		if name and _G then return _G[name.."Button"..tostring(index)] end
	end
end

-- The button hook runs after StaticPopup_OnHide. That hide already called
-- SetPreferredGamepadInteractTarget, so the choice is applied here.
-- Escape never clicks a button; OnHide applies leave on the next frame.
function TyGearBindCraftedGearPromptButtons(dialog)
	if type(dialog) ~= "table" or not dialog.HookScript then return end
	dialog.tyGearCraftedChoice = nil
	if dialog.tyGearCraftedButtonsBound then return end
	dialog.tyGearCraftedButtonsBound = true
	local function hookButton(button, choice)
		if type(button) ~= "table" or not button.HookScript then return end
		button:HookScript("OnClick", function()
			if dialog.which ~= TyGearCraftedPopup then return end
			-- OnHide already ran, so the gamepad close finished while this
			-- click was still secure. Apply the choice now, and bump the
			-- generation so OnHide's next-frame fallback does not run it again.
			dialog.tyGearCraftedChoice = choice
			TyGearFinishCraftedGearPrompt(choice)
			dialog.tyGearCraftedChoice = nil
			TyGearCraftedGearPromptGeneration = (TyGearCraftedGearPromptGeneration or 0) + 1
		end)
	end
	hookButton(TyGearCraftedGearPromptButton(dialog, 1), "equip")
	hookButton(TyGearCraftedGearPromptButton(dialog, 2), "leave")
	dialog:HookScript("OnHide", function(self)
		if self.which ~= TyGearCraftedPopup then return end
		local generation = TyGearCraftedGearPromptGeneration
		local function apply()
			if TyGearCraftedGearPromptGeneration ~= generation then return end
			local choice = self.tyGearCraftedChoice
			self.tyGearCraftedChoice = nil
			TyGearFinishCraftedGearPrompt(choice)
		end
		-- Next frame, after the button post-hook has recorded A or B.
		-- Applying inside this hook would run before that post-hook and
		-- treat every face-button press as escape.
		if C_Timer and C_Timer.After then
			C_Timer.After(0, apply)
		end
	end)
end
-- tygear-crafted-prompt-bind:end

function TyGearPromptForCraftedGear(piece)
	if not piece or not piece.info then return end
	if not TyGearShouldPromptForCraftedGear(piece.info) then return end
	local info = piece.info
	local itemID = TyGearCraftedGearItemID(info)
	if not itemID then return end
	if TyGearCraftedGearPromptIsShown() then return end
	if not StaticPopupDialogs or not StaticPopup_Show then return end
	TyGearCraftedGearAnnounced[itemID] = true
	TyGearCraftedGearPromptItemID = itemID
	TyGearCraftedGearPromptPiece = piece
	local link = info.link or info.name or "item"
	local maker = info.madeBy or ""
	local text = L["%s was made by %s and binds when equipped. Equip it?"]:format(
		TyGearKeepPercentForPopup(link), TyGearKeepPercentForPopup(maker)
	)
	TyGearEnsureCraftedGearPromptDialog()
	TyGearCraftedGearPromptGeneration = (TyGearCraftedGearPromptGeneration or 0) + 1
	local dialog = StaticPopup_Show(TyGearCraftedPopup, text)
	if not dialog then
		TyGearCraftedGearPromptPiece = nil
		TyGearCraftedGearPromptItemID = nil
		TyGearCraftedGearAnnounced[itemID] = nil
		return
	end
	TyGearBindCraftedGearPromptButtons(dialog)
end

function TyGearConsiderAllItems(lootRollItemID, arbitraryItemInfo, noActions)
	local anythingBetter = nil

	-- Loot-roll decisions only need equipped gear vs the roll item; skip bag tooltip scans.
	-- Always re-read equipped scores (and drop the score cache) so a prior partial/secret
	-- tooltip pass cannot leave a slot at ~0 and cause NEED on a clear downgrade
	-- (e.g. legs 2.6 vs equipped legs 22).
	if lootRollItemID and arbitraryItemInfo and noActions then
		TyGearWipeTable(TyGearScoreCache)
		TyGearUpdateEquippedItems()
		TyGearResetBestItemsFromEquipped()
		TyGearOptimizeWeaponHandAssignments()
	else
		TyGearUpdateBestItems()
	end

	--consider item being rolled on (if any)
	if lootRollItemID and arbitraryItemInfo then
		TyGearConsiderItem(arbitraryItemInfo, nil, nil, 1)
	end

	--create all future equip actions required (only if not rolling currently)
	if (not lootRollItemID and not noActions) then
		local notedFishingHold
		-- Worn fishing poles and +fishing pieces stay on. Other slots can still upgrade.
		local function holdForFishing(slot)
			if not TyGearSlotHeldForFishing(slot) then return false end
			if not notedFishingHold then
				notedFishingHold = true
				TyGearAnnounceFishingHoldWarning()
			end
			return true
		end
		TyGearRedirectReagentBagsToReagentSlot()
		-- One scan should unequip the less preferred equal bag (non-soulbound before soulbound).
		TyGearRetargetBagUpgradesAwayFromPreferredBags()
		-- Gather every slot swap into one equipbatch so they apply in a single call
		-- instead of cascading through the character pane one piece at a time.
		local batch = { action = "equipbatch", t = GetTime(), pieces = {} }
		local function queueBatchIfNeeded()
			if (#batch.pieces > 0) or batch.weapon then
				TyGearQueueAction(batch)
			end
		end
		for invSlot = INVSLOT_FIRST_EQUIPPED, TyGearLastManagedGearSlot do
			if TyGearIsManagedGearSlot(invSlot) then
				if invSlot == INVSLOT_MAINHAND or invSlot == INVSLOT_OFFHAND or invSlot == INVSLOT_TABARD then
					--skip weapons for now
				else
					local equippedSlot = TyGearEquippedItems[invSlot]
					local bestSlot = TyGearBestItems[invSlot]
					if equippedSlot and bestSlot
					and (not TyGearIsGearSlotProtected(invSlot)) and (not bestSlot.equipped) then
					if holdForFishing(invSlot) then
						anythingBetter = 1
					else
					local isSlotLocked = TyGearIsGearSlotLocked(invSlot)
					local equippedInfo = equippedSlot.info
					local equippedScore = equippedSlot.score
						anythingBetter = 1
						local decision = TyGearDescribeAutoEquipDecision(TyGearBestItems[invSlot].info, isSlotLocked, invSlot)
						if TyGearShouldAnnounceUpgradeSuggestion(TyGearBestItems[invSlot].info, equippedInfo, nil, nil, invSlot, decision) then
							TyGearPrint("TyGear: "..TyGearFormatItemWithScore(TyGearBestItems[invSlot].info, TyGearBestItems[invSlot].score).." was determined to be better than "..TyGearFormatItemWithScore(equippedInfo, equippedScore)..".  "..decision, 1)
							TyGearPrintItem(TyGearBestItems[invSlot].info)
							TyGearPrintItem(equippedInfo)
						end
						if (not isSlotLocked) and TyGearMayAutoEquipWithoutBlockedBind(TyGearBestItems[invSlot].info) then
							batch.pieces[#batch.pieces + 1] = {
								container = TyGearBestItems[invSlot].bag,
								slot = TyGearBestItems[invSlot].slot,
								replaceSlot = invSlot,
								reagentEquip = (invSlot == TyGearReagentBagSlot) and TyGearBestItems[invSlot].info and (TyGearIsReagentBag(TyGearBestItems[invSlot].info) or TyGearUsesReagentBagSlot(TyGearBestItems[invSlot].info)) and true or nil,
								fromEquippedSlot = TyGearBestItems[invSlot].fromEquippedSlot,
								info = TyGearBestItems[invSlot].info,
								score = TyGearBestItems[invSlot].score,
							}
						elseif (not isSlotLocked) and TyGearShouldPromptForCraftedGear(TyGearBestItems[invSlot].info) then
							TyGearPromptForCraftedGear({
								container = TyGearBestItems[invSlot].bag,
								slot = TyGearBestItems[invSlot].slot,
								replaceSlot = invSlot,
								reagentEquip = (invSlot == TyGearReagentBagSlot) and TyGearBestItems[invSlot].info and (TyGearIsReagentBag(TyGearBestItems[invSlot].info) or TyGearUsesReagentBagSlot(TyGearBestItems[invSlot].info)) and true or nil,
								fromEquippedSlot = TyGearBestItems[invSlot].fromEquippedSlot,
								info = TyGearBestItems[invSlot].info,
								score = TyGearBestItems[invSlot].score,
							})
						end
					end
					end
				end
			end
		end
		--handle weapons
		local isMainHandSlotLocked = TyGearIsGearSlotLocked(INVSLOT_MAINHAND)
		local isOffHandSlotLocked = TyGearIsGearSlotLocked(INVSLOT_OFFHAND)
		if (TyGearBestItems[INVSLOT_MAINHAND].score + TyGearBestItems[INVSLOT_OFFHAND].score > TyGearBestItems[INVSLOT_TABARD].score)
		or (TyGearEquippedItems[INVSLOT_TABARD].info.unusable)
		or (((not TyGearBestItems[INVSLOT_MAINHAND].info.empty)
		or (not TyGearBestItems[INVSLOT_OFFHAND].info.empty))
		and TyGearBestItems[INVSLOT_TABARD].info.empty) then
			local mainSwap, offSwap
			local mainBest = TyGearBestItems[INVSLOT_MAINHAND]
			local offBest = TyGearBestItems[INVSLOT_OFFHAND]
			local mainNeeds = (not mainBest.equipped) and (not mainBest.info.empty) and (not TyGearIsGearSlotProtected(INVSLOT_MAINHAND))
			local offNeeds = (not offBest.equipped) and (not offBest.info.empty) and (not TyGearIsGearSlotProtected(INVSLOT_OFFHAND))
			local function weaponEquipAction(best, replaceSlot)
				return {
					container = best.bag,
					slot = best.slot,
					replaceSlot = replaceSlot,
					fromEquippedSlot = best.fromEquippedSlot,
					info = best.info,
					score = best.score,
				}
			end
			if mainNeeds and holdForFishing(INVSLOT_MAINHAND) then
				anythingBetter = 1
				mainNeeds = false
			end
			if offNeeds and holdForFishing(INVSLOT_OFFHAND) then
				anythingBetter = 1
				offNeeds = false
			end
			-- Both hands can be set in one cursor sequence; do not stagger MH then OH.
			-- Bind-blocked pieces (for example a BoP blue with its cell off) stay out so the
			-- other hand can still equip in this same batch.
			local mainAutoEquip = TyGearMayAutoEquipWithoutBlockedBind(mainBest.info)
			local offAutoEquip = TyGearMayAutoEquipWithoutBlockedBind(offBest.info)
			if mainNeeds and offNeeds and (not isMainHandSlotLocked) and (not isOffHandSlotLocked)
			and mainAutoEquip and offAutoEquip then
				mainSwap, offSwap = 1, 1
				local weapon = weaponEquipAction(mainBest, INVSLOT_MAINHAND)
				weapon.pairOffHand = weaponEquipAction(offBest, INVSLOT_OFFHAND)
				batch.weapon = weapon
			else
				if mainNeeds then
					mainSwap = 1
					if (not isMainHandSlotLocked) and mainAutoEquip then
						batch.weapon = weaponEquipAction(mainBest, INVSLOT_MAINHAND)
					elseif (not isMainHandSlotLocked) and TyGearShouldPromptForCraftedGear(mainBest.info) then
						local piece = weaponEquipAction(mainBest, INVSLOT_MAINHAND)
						piece.isWeapon = true
						TyGearPromptForCraftedGear(piece)
					end
				end
				if offNeeds then
					offSwap = 1
					if (not isOffHandSlotLocked) and offAutoEquip then
						if batch.weapon then
							batch.weapon.pairOffHand = weaponEquipAction(offBest, INVSLOT_OFFHAND)
						else
							batch.weapon = weaponEquipAction(offBest, INVSLOT_OFFHAND)
						end
					elseif (not isOffHandSlotLocked) and TyGearShouldPromptForCraftedGear(offBest.info) then
						local piece = weaponEquipAction(offBest, INVSLOT_OFFHAND)
						piece.isWeapon = true
						TyGearPromptForCraftedGear(piece)
					end
				end
			end
			if (mainSwap or offSwap) then
				anythingBetter = 1
				if (mainSwap and offSwap) then
					if (TyGearIsTwoHandEquipped()) then
						local equippedMain = TyGearEquippedItems[INVSLOT_TABARD].info
						local mainScore = TyGearEquippedItems[INVSLOT_TABARD].score
						local decision = TyGearDescribePairAutoEquipDecision(TyGearBestItems[INVSLOT_MAINHAND].info, TyGearBestItems[INVSLOT_OFFHAND].info, isMainHandSlotLocked or isOffHandSlotLocked, (isMainHandSlotLocked and INVSLOT_MAINHAND or INVSLOT_OFFHAND))
						if TyGearShouldAnnounceUpgradeSuggestion(TyGearBestItems[INVSLOT_MAINHAND].info, equippedMain, TyGearBestItems[INVSLOT_OFFHAND].info, nil, INVSLOT_TABARD, decision) then
							TyGearPrint("TyGear: "..TyGearFormatItemWithScore(TyGearBestItems[INVSLOT_MAINHAND].info, TyGearBestItems[INVSLOT_MAINHAND].score).." combined with "..TyGearFormatItemWithScore(TyGearBestItems[INVSLOT_OFFHAND].info, TyGearBestItems[INVSLOT_OFFHAND].score).." was determined to be better than "..TyGearFormatItemWithScore(equippedMain, mainScore)..".  "..decision, 1)
							TyGearPrintItem(TyGearBestItems[INVSLOT_MAINHAND].info)
							TyGearPrintItem(TyGearBestItems[INVSLOT_OFFHAND].info)
							TyGearPrintItem(equippedMain)
						end
					else
						local equippedMain = TyGearEquippedItems[INVSLOT_MAINHAND].info
						local mainScore = TyGearEquippedItems[INVSLOT_MAINHAND].score
						local equippedOff = TyGearEquippedItems[INVSLOT_OFFHAND].info
						local offScore = TyGearEquippedItems[INVSLOT_OFFHAND].score
						local decision = TyGearDescribePairAutoEquipDecision(TyGearBestItems[INVSLOT_MAINHAND].info, TyGearBestItems[INVSLOT_OFFHAND].info, isMainHandSlotLocked or isOffHandSlotLocked, (isMainHandSlotLocked and INVSLOT_MAINHAND or INVSLOT_OFFHAND))
						if TyGearShouldAnnounceUpgradeSuggestion(TyGearBestItems[INVSLOT_MAINHAND].info, equippedMain, TyGearBestItems[INVSLOT_OFFHAND].info, equippedOff, INVSLOT_MAINHAND, decision) then
							TyGearPrint("TyGear: "..TyGearFormatPairingWithScores(TyGearBestItems[INVSLOT_MAINHAND].info, TyGearBestItems[INVSLOT_MAINHAND].score, TyGearBestItems[INVSLOT_OFFHAND].info, TyGearBestItems[INVSLOT_OFFHAND].score).." was determined to be better than "..TyGearFormatPairingWithScores(equippedMain, mainScore, equippedOff, offScore)..".  "..decision, 1)
							TyGearPrintItem(TyGearBestItems[INVSLOT_MAINHAND].info)
							TyGearPrintItem(TyGearBestItems[INVSLOT_OFFHAND].info)
							TyGearPrintItem(equippedMain)
							TyGearPrintItem(equippedOff)
						end
					end
				else
					local invSlot = INVSLOT_MAINHAND
					if (offSwap) then invSlot = INVSLOT_OFFHAND end
					-- A worn 2H is parked in the virtual tabard slot with MH/OH cleared to
					-- empty, so a lone 1H swap must compare against that 2H (not "nothing").
					local equippedInfo, equippedScore
					if TyGearIsTwoHandEquipped()
					and TyGearEquippedItems[INVSLOT_TABARD]
					and TyGearEquippedItems[INVSLOT_TABARD].info
					and (not TyGearEquippedItems[INVSLOT_TABARD].info.empty) then
						equippedInfo = TyGearEquippedItems[INVSLOT_TABARD].info
						equippedScore = TyGearEquippedItems[INVSLOT_TABARD].score
					else
						equippedInfo = TyGearEquippedItems[invSlot].info
						equippedScore = TyGearEquippedItems[invSlot].score
					end
					local decision = TyGearDescribeAutoEquipDecision(TyGearBestItems[invSlot].info, ((invSlot == INVSLOT_MAINHAND and isMainHandSlotLocked) or (invSlot == INVSLOT_OFFHAND and isOffHandSlotLocked)), (isMainHandSlotLocked and INVSLOT_MAINHAND or INVSLOT_OFFHAND))
					if TyGearShouldAnnounceUpgradeSuggestion(TyGearBestItems[invSlot].info, equippedInfo, nil, nil, invSlot, decision) then
						TyGearPrint("TyGear: "..TyGearFormatItemWithScore(TyGearBestItems[invSlot].info, TyGearBestItems[invSlot].score).." was determined to be better than "..TyGearFormatItemWithScore(equippedInfo, equippedScore)..".  "..decision, 1)
						TyGearPrintItem(TyGearBestItems[invSlot].info)
						TyGearPrintItem(equippedInfo)
					end
				end
			end
		elseif (TyGearBestItems[INVSLOT_TABARD].score > (TyGearBestItems[INVSLOT_MAINHAND].score + TyGearBestItems[INVSLOT_OFFHAND].score))
		or ((not TyGearBestItems[INVSLOT_TABARD].info.empty)
		and ((TyGearBestItems[INVSLOT_MAINHAND].info.empty)
		and (TyGearBestItems[INVSLOT_OFFHAND].info.empty))) then
			if (not TyGearBestItems[INVSLOT_TABARD].equipped) and (not TyGearBestItems[INVSLOT_TABARD].info.empty) and (not TyGearIsGearSlotProtected(INVSLOT_TABARD)) then
				if holdForFishing(INVSLOT_TABARD) then
					anythingBetter = 1
				else
				anythingBetter = 1
				local showBothSlots = TyGearIsTwoHandEquipped()
				local mainSlot = showBothSlots and INVSLOT_TABARD or INVSLOT_MAINHAND
				local equippedMain = TyGearEquippedItems[mainSlot].info
				local mainScore = TyGearEquippedItems[mainSlot].score
				local equippedOff = TyGearEquippedItems[INVSLOT_OFFHAND].info
				local offScore = TyGearEquippedItems[INVSLOT_OFFHAND].score
				local decision = TyGearDescribeAutoEquipDecision(TyGearBestItems[INVSLOT_TABARD].info, isMainHandSlotLocked or isOffHandSlotLocked, (isMainHandSlotLocked and INVSLOT_MAINHAND or INVSLOT_OFFHAND))
				if TyGearShouldAnnounceUpgradeSuggestion(TyGearBestItems[INVSLOT_TABARD].info, equippedMain, nil, showBothSlots and equippedOff or nil, INVSLOT_TABARD, decision) then
					TyGearPrint("TyGear: "..TyGearFormatItemWithScore(TyGearBestItems[INVSLOT_TABARD].info, TyGearBestItems[INVSLOT_TABARD].score).." was determined to be better than "..(showBothSlots and TyGearFormatPairingWithScores(equippedMain, mainScore, equippedOff, offScore) or TyGearFormatItemWithScore(equippedMain, mainScore))..".  "..decision, 1)
					TyGearPrintItem(TyGearBestItems[INVSLOT_TABARD].info)
					TyGearPrintItem(equippedMain)
					if showBothSlots then TyGearPrintItem(equippedOff) end
				end
				if (not isMainHandSlotLocked) and (not isOffHandSlotLocked)
				and TyGearMayAutoEquipWithoutBlockedBind(TyGearBestItems[INVSLOT_TABARD].info) then
					batch.weapon = {
						container = TyGearBestItems[INVSLOT_TABARD].bag,
						slot = TyGearBestItems[INVSLOT_TABARD].slot,
						replaceSlot = INVSLOT_MAINHAND,
						info = TyGearBestItems[INVSLOT_TABARD].info,
						score = TyGearBestItems[INVSLOT_TABARD].score,
						isWeapon = true,
					}
				elseif (not isMainHandSlotLocked) and (not isOffHandSlotLocked)
				and TyGearShouldPromptForCraftedGear(TyGearBestItems[INVSLOT_TABARD].info) then
					TyGearPromptForCraftedGear({
						container = TyGearBestItems[INVSLOT_TABARD].bag,
						slot = TyGearBestItems[INVSLOT_TABARD].slot,
						replaceSlot = INVSLOT_MAINHAND,
						info = TyGearBestItems[INVSLOT_TABARD].info,
						score = TyGearBestItems[INVSLOT_TABARD].score,
						isWeapon = true,
					})
				end
				end
			end
		end
		queueBatchIfNeeded()
	elseif (lootRollItemID) then
		--decide whether to roll on the item or not
		for invSlot = INVSLOT_FIRST_EQUIPPED, TyGearLastManagedGearSlot do
			if TyGearIsManagedGearSlot(invSlot) then
				-- Must use `and` for the MH/OH exclusion: `or` is always true because a
				-- slot cannot be both MAINHAND and OFFHAND, which skipped TyGearIs1hWorthwhile
				-- and let near-worthless 1H pieces NEED over an empty MH/OH left by a parked 2H.
				if (TyGearBestItems[invSlot].rollOn and
				((invSlot ~= INVSLOT_MAINHAND and invSlot ~= INVSLOT_OFFHAND) or TyGearIs1hWorthwhile(invSlot)) and
				(invSlot ~= INVSLOT_TABARD or TyGearIsBest2hBetterThanBestMainAndOff())) then
					return 1
				end
			end
		end
		return nil
	end
	return anythingBetter
end

function TyGearIsBest2hBetterThanBestMainAndOff()
	return TyGearBestItems[INVSLOT_TABARD].score > TyGearBestItems[INVSLOT_MAINHAND].score + TyGearBestItems[INVSLOT_OFFHAND].score
end

function TyGearIs1hWorthwhile(i)
	-- 3x the highest weight among the 5 main stats
	local minScore = 3 * math.max(
		TyGearCurrentWeighting.Strength or 0,
		TyGearCurrentWeighting.Agility or 0,
		TyGearCurrentWeighting.Stamina or 0,
		TyGearCurrentWeighting.Intellect or 0,
		TyGearCurrentWeighting.Spirit or 0)
	return TyGearBestItems[i].score > minScore and TyGearBestItems[i].score > TyGearBestItems[INVSLOT_TABARD].score * (i == INVSLOT_MAINHAND and 0.15 or 0.05)
end

-- Print bag slot counts as "6 slots" / "4 slots" instead of 6.00 / 4.00; keep decimals for gear scores.
function TyGearFormatScore(score, info)
	score = tonumber(score) or 0
	-- Empty gear slots are not bags; only real containers print as "N slots".
	if info and (not info.empty) and (info.classID == Enum.ItemClass.Container or info.isReagentBag or TyGearIsReagentBag(info) or TyGearUsesReagentBagSlot(info)) then
		local slots = math.floor(score + 0.5)
		return tostring(slots).." slot"..(slots == 1 and "" or "s")
	end
	-- Only print whole numbers for meaningful magnitudes. Tiny positive scores (jewelry
	-- with floor-weighted Spirit/Stamina) must not round to "0".
	local nearest = math.floor(score + 0.5)
	if nearest ~= 0 and math.abs(score - nearest) < 0.0005 then
		return tostring(nearest)
	end
	if math.abs(score) < 0.0005 then
		return "0"
	end
	return string.format("%.2f", score)
end

-- "Item (score)" for equip messages; empty slots are just "nothing" with no parenthetical.
function TyGearFormatItemWithScore(info, score)
	if (not info) or info.empty then
		return "nothing"
	end
	return (info.link or info.name or "nothing").." ("..TyGearFormatScore(score, info)..")"
end

-- MH+OH comparison text. Both empty → "nothing"; one empty → the other item alone.
function TyGearFormatPairingWithScores(infoA, scoreA, infoB, scoreB)
	local aEmpty = (not infoA) or infoA.empty
	local bEmpty = (not infoB) or infoB.empty
	if aEmpty and bEmpty then
		return "nothing"
	end
	if aEmpty then
		return TyGearFormatItemWithScore(infoB, scoreB)
	end
	if bEmpty then
		return TyGearFormatItemWithScore(infoA, scoreA)
	end
	return TyGearFormatItemWithScore(infoA, scoreA).." combined with "..TyGearFormatItemWithScore(infoB, scoreB)
end

--when two bags have the same score (same slot count), prefer dedicated reagent bags, then Forever Warlock soul bags, then soulbound
function TyGearBagShouldReplaceEqualScore(candidate, current)
	if not candidate or candidate.classID ~= Enum.ItemClass.Container then return false end
	if not current or current.empty then return true end
	local candidateDedicated = TyGearIsReagentBag(candidate)
	local currentDedicated = TyGearIsReagentBag(current)
	if candidateDedicated and not currentDedicated then return true end
	if currentDedicated and not candidateDedicated then return false end
	if IS_WOW_FOREVER and UnitClassBase("player") == "WARLOCK" then
		local candidateSoul = TyGearIsSoulBag(candidate)
		local currentSoul = TyGearIsSoulBag(current)
		if candidateSoul and not currentSoul then return true end
		if currentSoul and not candidateSoul then return false end
	end
	if candidate.bop and not current.bop then return true end
	return false
end

-- True when bagInfo should be the one unequipped if it ties keptInfo on slot count.
-- keptInfo is the bag we would rather leave equipped (soulbound, soul bag, dedicated reagent).
function TyGearPreferToDisplaceBag(bagInfo, keptInfo)
	if not bagInfo or not keptInfo or bagInfo.empty or keptInfo.empty then return false end
	if bagInfo.classID ~= Enum.ItemClass.Container or keptInfo.classID ~= Enum.ItemClass.Container then
		return false
	end
	return TyGearBagShouldReplaceEqualScore(keptInfo, bagInfo)
end

local function TyGearInfoFitsGearSlot(info, gearSlot)
	if not info or not gearSlot or not info.validGearSlots then return false end
	for _, slot in pairs(info.validGearSlots) do
		if slot == gearSlot then return true end
	end
end

-- Best items seed from the worn MH/OH pair, and bag scan only considers bag items.
-- A bag OH upgrade can displace a worn weapon from best items entirely, so that
-- weapon never contends for MH until a later scan. Build the MH/OH pair from the
-- pool of current best slots plus currently worn hand weapons, then assign the
-- highest-scoring valid arrangement in one pass.
function TyGearOptimizeWeaponHandAssignments()
	if not TyGearBestItems then return end
	if TyGearIsGearSlotProtected(INVSLOT_MAINHAND) or TyGearIsGearSlotProtected(INVSLOT_OFFHAND) then
		return
	end
	local mh = TyGearBestItems[INVSLOT_MAINHAND]
	local oh = TyGearBestItems[INVSLOT_OFFHAND]
	if not mh or not oh then return end

	local function infoKey(info)
		if not info or info.empty then return end
		return info.guid or info.link or (info.id and ("id:"..tostring(info.id)))
	end

	local candidates = {}
	local seen = {}
	local function addCandidate(info, meta)
		if not info or info.empty then return end
		local fitsMh = TyGearInfoFitsGearSlot(info, INVSLOT_MAINHAND)
		local fitsOh = TyGearInfoFitsGearSlot(info, INVSLOT_OFFHAND)
		if not fitsMh and not fitsOh then return end
		local key = infoKey(info)
		if not key then return end
		local existing = seen[key]
		if existing then
			-- Prefer a known bag/equipped location over a location-less row.
			if (not existing.bag) and meta.bag then
				existing.bag = meta.bag
				existing.slot = meta.slot
			end
			if (not existing.equippedIn) and meta.equippedIn then
				existing.equippedIn = meta.equippedIn
			end
			if meta.rollOn then existing.rollOn = meta.rollOn end
			return
		end
		local cand = {
			info = info,
			bag = meta.bag,
			slot = meta.slot,
			rollOn = meta.rollOn,
			equippedIn = meta.equippedIn,
			fitsMh = fitsMh,
			fitsOh = fitsOh,
		}
		seen[key] = cand
		table.insert(candidates, cand)
	end

	local function addBest(best, assumedEquippedSlot)
		if not best or not best.info or best.info.empty then return end
		addCandidate(best.info, {
			bag = best.bag,
			slot = best.slot,
			rollOn = best.rollOn,
			equippedIn = best.equipped and assumedEquippedSlot or best.fromEquippedSlot,
		})
	end

	local function addEquipped(invSlot)
		local eq = TyGearEquippedItems and TyGearEquippedItems[invSlot]
		if not eq or not eq.info or eq.info.empty then return end
		addCandidate(eq.info, { equippedIn = invSlot })
	end

	addBest(mh, INVSLOT_MAINHAND)
	addBest(oh, INVSLOT_OFFHAND)
	addEquipped(INVSLOT_MAINHAND)
	addEquipped(INVSLOT_OFFHAND)

	local function sameCand(a, b)
		if not a or not b then return false end
		if a == b then return true end
		local ka, kb = infoKey(a.info), infoKey(b.info)
		return ka and kb and ka == kb
	end

	local function assign(targetSlot, cand, score)
		if not cand then
			TyGearBestItems[targetSlot] = {
				info = EMPTY_SLOT_INFO,
				score = 0,
				equipped = 1,
			}
			return
		end
		local row = {
			info = cand.info,
			score = score,
			bag = cand.bag,
			slot = cand.slot,
			rollOn = cand.rollOn,
		}
		if cand.equippedIn == targetSlot then
			row.equipped = 1
		elseif cand.equippedIn then
			row.fromEquippedSlot = cand.equippedIn
		end
		TyGearBestItems[targetSlot] = row
	end

	local bestMh, bestOh, bestMhScore, bestOhScore, bestTotal
	local function considerPair(mhCand, ohCand)
		if mhCand and ohCand and sameCand(mhCand, ohCand)
		and not TyGearIsGearPairEquippableTogether(mhCand.info, ohCand.info) then
			return
		end
		if mhCand and ohCand and not TyGearIsGearPairEquippableTogether(mhCand.info, ohCand.info) then
			return
		end
		local mhScore = mhCand and TyGearDetermineItemScore(mhCand.info, INVSLOT_MAINHAND) or 0
		local ohScore = ohCand and TyGearDetermineItemScore(ohCand.info, INVSLOT_OFFHAND) or 0
		local total = mhScore + ohScore
		if (not bestTotal) or total > bestTotal then
			bestTotal = total
			bestMh, bestOh = mhCand, ohCand
			bestMhScore, bestOhScore = mhScore, ohScore
		end
	end

	considerPair(nil, nil)
	for _, cand in ipairs(candidates) do
		if cand.fitsMh then considerPair(cand, nil) end
		if cand.fitsOh then considerPair(nil, cand) end
	end
	for i, mhCand in ipairs(candidates) do
		if mhCand.fitsMh then
			for j, ohCand in ipairs(candidates) do
				if i ~= j and ohCand.fitsOh then
					considerPair(mhCand, ohCand)
				elseif i == j and ohCand.fitsOh then
					-- Two copies of the same 1H (or unique-allowed) can fill both hands.
					considerPair(mhCand, ohCand)
				end
			end
		end
	end

	if not bestTotal then return end
	local currentTotal = (mh.score or 0) + (oh.score or 0)
	local function needsMove(bestRow, cand, targetSlot)
		if not cand then
			return bestRow.info and not bestRow.info.empty
		end
		if not bestRow.info or bestRow.info.empty or infoKey(bestRow.info) ~= infoKey(cand.info) then
			return true
		end
		if cand.equippedIn == targetSlot then
			return not bestRow.equipped
		end
		if cand.bag then
			return bestRow.equipped
				or bestRow.bag ~= cand.bag
				or bestRow.slot ~= cand.slot
				or bestRow.fromEquippedSlot ~= nil
		end
		if cand.equippedIn then
			return bestRow.equipped or bestRow.fromEquippedSlot ~= cand.equippedIn
		end
		return not bestRow.equipped
	end
	if bestTotal < currentTotal then return end
	if bestTotal == currentTotal
	and not needsMove(mh, bestMh, INVSLOT_MAINHAND)
	and not needsMove(oh, bestOh, INVSLOT_OFFHAND) then
		return
	end

	local currentMhKey = mh.info and not mh.info.empty and infoKey(mh.info)
	local currentOhKey = oh.info and not oh.info.empty and infoKey(oh.info)
	local newMhKey = bestMh and infoKey(bestMh.info)
	local newOhKey = bestOh and infoKey(bestOh.info)

	-- Pure inventory swap: one EquipCursorItem moves both hands.
	if bestMh and bestOh
	and bestMh.equippedIn == INVSLOT_OFFHAND and bestOh.equippedIn == INVSLOT_MAINHAND
	and (not bestMh.bag) and (not bestOh.bag)
	and currentMhKey == newOhKey and currentOhKey == newMhKey then
		TyGearBestItems[INVSLOT_MAINHAND] = {
			info = bestMh.info,
			score = bestMhScore,
			fromEquippedSlot = INVSLOT_OFFHAND,
		}
		TyGearBestItems[INVSLOT_OFFHAND] = {
			info = bestOh.info,
			score = bestOhScore,
			equipped = 1,
		}
		return
	end

	assign(INVSLOT_MAINHAND, bestMh, bestMhScore or 0)
	assign(INVSLOT_OFFHAND, bestOh, bestOhScore or 0)
end

-- A larger bag aimed at a soulbound bag leaves that soulbound in inventory, and the
-- matching non-soulbound bag stays equipped until the next scan. Point the upgrade
-- at the bag we would rather unequip before any equip action is queued.
function TyGearRetargetBagUpgradesAwayFromPreferredBags()
	if not TyGearBestItems or not TyGearEquippedItems or not TyGearEquippableBagSlots then return end
	local slots = {}
	local seen = {}
	local function addSlot(slot)
		if slot and not seen[slot] then
			seen[slot] = true
			table.insert(slots, slot)
		end
	end
	for _, slot in ipairs(TyGearEquippableBagSlots) do
		addSlot(slot)
	end
	addSlot(TyGearReagentBagSlot)
	for _, slotA in ipairs(slots) do
		local bestA = TyGearBestItems[slotA]
		local equippedA = TyGearEquippedItems[slotA]
		local equippedInfoA = equippedA and equippedA.info
		if bestA and (not bestA.equipped) and equippedInfoA and (not equippedInfoA.empty)
		and (not TyGearIsGearSlotProtected(slotA)) then
			for _, slotB in ipairs(slots) do
				if slotA ~= slotB and (not TyGearIsGearSlotProtected(slotB)) and (not TyGearIsGearSlotLocked(slotB)) then
					local bestB = TyGearBestItems[slotB]
					local equippedB = TyGearEquippedItems[slotB]
					local equippedInfoB = equippedB and equippedB.info
					if bestB and bestB.equipped and equippedInfoB and (not equippedInfoB.empty)
					and (equippedA.score or 0) == (equippedB.score or 0)
					and TyGearInfoFitsGearSlot(bestA.info, slotB)
					and TyGearPreferToDisplaceBag(equippedInfoB, equippedInfoA) then
						local upgradeScore = bestA.score or 0
						local destScore = equippedB.score or 0
						local upgradeWins = (upgradeScore > destScore)
							or ((upgradeScore == destScore) and TyGearBagShouldReplaceEqualScore(bestA.info, equippedInfoB))
						if upgradeWins then
							TyGearBestItems[slotB] = {
								info = bestA.info,
								score = bestA.score,
								equipped = nil,
								bag = bestA.bag,
								slot = bestA.slot,
								fromEquippedSlot = bestA.fromEquippedSlot,
								rollOn = bestA.rollOn,
							}
							TyGearBestItems[slotA] = {
								info = equippedInfoA,
								score = equippedA.score,
								equipped = 1,
							}
							break
						end
					end
				end
			end
		end
	end
end

-- Dedicated reagent bags belong in the reagent slot. Profession/soul bags may fill it when empty.
-- Move a candidate there when it was considered for a normal bag slot (or is already worn in one).
function TyGearRedirectReagentBagsToReagentSlot()
	if not TyGearReagentBagSlot or not TyGearBestItems then return end
	if not TyGearBestItems[TyGearReagentBagSlot] then
		local equipped = TyGearEquippedItems and TyGearEquippedItems[TyGearReagentBagSlot]
		TyGearBestItems[TyGearReagentBagSlot] = {
			info = (equipped and equipped.info) or EMPTY_SLOT_INFO,
			score = (equipped and equipped.score) or 0,
			equipped = 1,
		}
	end
	if TyGearIsGearSlotProtected(TyGearReagentBagSlot) then return end
	local function reagentEmpty(current)
		return not current or not current.info or current.info.empty or current.info.unusable
	end
	local function beats(candidate, current)
		if not candidate or not candidate.info or candidate.info.empty or candidate.info.unusable then
			return false
		end
		if TyGearIsItemIgnored(candidate.info) then return false end
		local isDedicated = TyGearIsReagentBag(candidate.info)
		local isProfession = TyGearUsesReagentBagSlot(candidate.info)
		if not isDedicated and not isProfession then return false end
		-- Profession/soul bags only fill an empty reagent slot; dedicated bags can replace a weaker one.
		if isProfession and not isDedicated and not reagentEmpty(current) then
			return false
		end
		if reagentEmpty(current) then return true end
		-- Keep-list bags fill an empty reagent slot only; they do not replace worn bags.
		if TyGearIsVendorKeepOnly(candidate.info) then return false end
		if not isDedicated then return false end
		local candidateScore = candidate.score or 0
		local currentScore = current.score or 0
		if candidateScore > currentScore then return true end
		if candidateScore < currentScore then return false end
		return TyGearBagShouldReplaceEqualScore(candidate.info, current.info)
	end
	local function restoreEquipped(bagSlot)
		local equipped = TyGearEquippedItems and TyGearEquippedItems[bagSlot]
		TyGearBestItems[bagSlot] = {
			info = (equipped and equipped.info) or EMPTY_SLOT_INFO,
			score = (equipped and equipped.score) or 0,
			equipped = 1,
		}
	end
	local function copyBest(best)
		return {
			info = best.info,
			score = best.score,
			equipped = nil,
			bag = best.bag,
			slot = best.slot,
			fromEquippedSlot = best.fromEquippedSlot,
			rollOn = best.rollOn,
		}
	end
	for _, bagSlot in ipairs(TyGearEquippableBagSlots) do
		local best = TyGearBestItems[bagSlot]
		local reagentBest = TyGearBestItems[TyGearReagentBagSlot]
		-- A reagent-compatible bag chosen for a normal slot: move it to the reagent slot when it belongs there.
		-- INVTYPE_REAGENTBAG cannot stay in a normal bag slot, so restore whatever was equipped there.
		if best and not best.equipped and beats(best, reagentBest) then
			TyGearBestItems[TyGearReagentBagSlot] = copyBest(best)
			restoreEquipped(bagSlot)
		end
		reagentBest = TyGearBestItems[TyGearReagentBagSlot]
		local equipped = TyGearEquippedItems and TyGearEquippedItems[bagSlot]
		-- Already worn in a normal slot: pick it up into the reagent slot when it belongs there.
		if equipped and beats(equipped, reagentBest) then
			TyGearBestItems[TyGearReagentBagSlot] = {
				info = equipped.info,
				score = equipped.score,
				equipped = nil,
				bag = nil,
				slot = nil,
				fromEquippedSlot = bagSlot,
			}
			restoreEquipped(bagSlot)
		end
	end
end

--companion function to TyGearConsiderAllItems
-- Keep-list items are skipped for replacing worn gear, but still fill empty slots.
-- Choose the valid gear slot where `info` improves the current set the most.
-- MH and OH use different DPS weights (mh_dps vs oh_dps), so picking the lowest absolute
-- score always targets off-hand and can leave a stronger main-hand upgrade unevaluated
-- (e.g. Solid Shortblade never challenges Weighted Sap for MH while Blackwater sits in OH).
-- Returns gearSlot, candidateScore, currentScore, currentInfo (or nils when no open slot).
function TyGearPickBestTargetGearSlot(info, slotTable, checkPairing)
	if (not info) or (not info.validGearSlots) or (not slotTable) then return end
	local bestSlot
	local bestCandidateScore
	local bestCurrentScore
	local bestCurrentInfo
	local bestDelta
	local bestIsEmpty
	for _, gearSlot in ipairs(info.validGearSlots) do
		if not TyGearIsGearSlotProtected(gearSlot) then
			if not slotTable[gearSlot] then
				slotTable[gearSlot] = { info = EMPTY_SLOT_INFO, score = 0, equipped = 1 }
			end
			local skipThisSlot = false
			if checkPairing then
				for _, otherGearSlot in pairs(info.validGearSlots) do
					if gearSlot ~= otherGearSlot then
						if not slotTable[otherGearSlot] then
							slotTable[otherGearSlot] = { info = EMPTY_SLOT_INFO, score = 0, equipped = 1 }
						end
						if not TyGearIsGearPairEquippableTogether(info, slotTable[otherGearSlot].info) then
							skipThisSlot = true
							break
						end
					end
				end
			end
			if not skipThisSlot then
				local slotBest = slotTable[gearSlot]
				local currentInfo = slotBest and slotBest.info
				local empty = (not currentInfo) or currentInfo.empty
				local currentScore = empty and 0 or (slotBest.score or 0)
				-- Score for this slot so OH candidates use oh_dps swing EP.
				local candidateScore = TyGearDetermineItemScore(info, gearSlot)
				local delta = candidateScore - currentScore
				local preferBagDisplace = false
				if (not empty) and bestSlot and info.classID == Enum.ItemClass.Container
				and delta == bestDelta and currentScore == bestCurrentScore
				and bestCurrentInfo and (not bestIsEmpty) then
					preferBagDisplace = TyGearPreferToDisplaceBag(currentInfo, bestCurrentInfo)
				end
				local takeSlot = false
				if not bestSlot then
					takeSlot = true
				elseif delta > bestDelta then
					takeSlot = true
				elseif delta == bestDelta then
					if preferBagDisplace then
						takeSlot = true
					elseif currentScore < bestCurrentScore then
						-- Same improvement: displace the weaker of the two current items.
						takeSlot = true
					end
				end
				if takeSlot then
					bestSlot = gearSlot
					bestCandidateScore = candidateScore
					bestCurrentScore = currentScore
					bestCurrentInfo = currentInfo or EMPTY_SLOT_INFO
					bestDelta = delta
					bestIsEmpty = empty
				end
			end
		end
	end
	return bestSlot, bestCandidateScore, bestCurrentScore, bestCurrentInfo
end

function TyGearConsiderItem(info, bag, slot, rollOn)
	if info.empty
	or TyGearIsItemIgnored(info)
	or (info.guid and TyGearBestItemsAlreadyAdded[info.guid])
	or (info.isAmmoBag
	and	TyGearBestItems[INVSLOT_RANGED].info.isRangedWeapon)
	and (not TyGearIsAmmoBagValidForRangedWeapon(info, TyGearBestItems[INVSLOT_RANGED].info)) then
		return
	end
	local keepOnly = TyGearIsVendorKeepOnly(info)
	-- Dedicated reagent bags only use the reagent slot.
	if TyGearIsReagentBag(info) then
		TyGearAssignReagentBagSlots(info)
		if not info.validGearSlots then
			return
		end
	end
	-- Missing a learnable weapon skill, or below the item's required level, still counts
	-- while deciding a loot roll. Bag scans pass rollOn nil, so those stay in bags until
	-- the skill is trained or the player reaches the required level.
	if (info.usable or (rollOn and (info.Within5levels or info.rollDespiteMissingWeaponSkill or info.rollDespiteLevelRequirement))) then
		if info.isGear and info.validGearSlots then
			local targetSlot, score, currentScore, currentBestInfo = TyGearPickBestTargetGearSlot(info, TyGearBestItems, true)
			-- every slot this item can use is ignored / incompatible with the rest of the set
			if not targetSlot then return end

			-- Dedicated reagent bags always beat profession/soul bags for the reagent slot.
			local candidateDedicated = TyGearIsReagentBag(info)
			local currentDedicated = TyGearIsReagentBag(currentBestInfo)
			local candidateProfession = TyGearUsesReagentBagSlot(info)
			local currentProfession = TyGearUsesReagentBagSlot(currentBestInfo)
			local professionCannotReplaceDedicated = candidateProfession and not candidateDedicated and currentDedicated
			local dedicatedBeatsProfession = candidateDedicated and currentProfession and not currentDedicated
			-- Do not treat currentBestInfo.unusable as an automatic win. Equipped gear can be
			-- flagged unusable from a restricted/partial tooltip while still holding a real
			-- score; allowing any usable candidate to replace it caused NEED on downgrades
			-- (trash legs at 2.6 over worn legs at 22). Empty slots still accept any candidate,
			-- including keep-list items (something equipped > nothing).
			if not professionCannotReplaceDedicated and (
				currentBestInfo.empty
				or ((not keepOnly) and (
					dedicatedBeatsProfession
					or ((score > currentScore) and (not info.isAmmoBag))
					or ((score == currentScore)
						and (not info.isAmmoBag)
						and TyGearBagShouldReplaceEqualScore(info, currentBestInfo))
					or (info.isAmmoBag
						and TyGearIsAmmoBagValidForBestKnownRangedWeapon(info)
						and ((score > currentScore)
						or (not TyGearIsAmmoBagValidForBestKnownRangedWeapon(currentBestInfo)))
					)
				))
			) then
				-- TyGearPrint(info.link.." bag and slot: "..tostring(bag or "nil").." "..tostring(slot or "nil"),0)
				if info.guid then TyGearBestItemsAlreadyAdded[info.guid] = 1 end
				-- Clone when the caller reused scratch/cache so later bag reads cannot overwrite BestItems.
				local owned = info
				if info == TyGearScratchItemInfo or info._tyGearSharedCache then
					owned = TyGearCloneItemInfo(info)
					owned.item = info.item
					owned.itemLocation = info.itemLocation
				end
				TyGearBestItems[targetSlot].info = owned
				TyGearBestItems[targetSlot].score = score
				TyGearBestItems[targetSlot].equipped = nil
				TyGearBestItems[targetSlot].bag = bag
				TyGearBestItems[targetSlot].slot = slot
				TyGearBestItems[targetSlot].rollOn = rollOn
				return true
			end
		end
	end
end

function TyGearIsAmmoBagValidForBestKnownRangedWeapon(info)
	return TyGearIsAmmoBagValidForRangedWeapon (
		info,
		(TyGearBestItems and TyGearBestItems[INVSLOT_RANGED])
		and TyGearBestItems[INVSLOT_RANGED].info
		or TyGearReadItemInfo(INVSLOT_RANGED)
	)
end

-- Caster frills (orbs/tomes): Held In Off-hand. Some clients report these as
-- IndexWeaponoffhandType; equipLoc INVTYPE_HOLDABLE is authoritative.
-- Armor in an off-hand slot that is not a shield is a frill (orb/tome), not a DW weapon.
function TyGearIsHoldableOffHand(info)
	if not info then return false end
	if info.equipLoc == "INVTYPE_HOLDABLE" then return true end
	local inv = Enum and Enum.InventoryType
	if inv and info.invType == inv.IndexHoldableType then return true end
	if info.classID ~= Enum.ItemClass.Armor then return false end
	local shield = Enum.ItemArmorSubclass and Enum.ItemArmorSubclass.Shield
	if shield and info.subclassID == shield then return false end
	return (inv and info.invType == inv.IndexWeaponoffhandType)
		or info.equipLoc == "INVTYPE_WEAPONOFFHAND"
		or false
end

-- Orbs and tomes can sit in the off-hand whenever that slot is for a weapon.
-- A rogue usually keeps a weapon there; the score decides. They can still hold a frill.
-- Shield and ranged prefs keep the off-hand for a shield or a ranged weapon.
function TyGearWeaponsAllowHoldableOffHand()
	return weapons == "any" or weapons == "2h"
		or weapons == "dual wield" or weapons == "dagger" or weapons == "dagger and any"
end

-- True when this weapons pref will not auto-equip a Held In Off-hand frill.
function TyGearHoldableOffHandBlockedByWeapons()
	if weapons == "weapon and shield" then return true end
	if (TOC_VERSION_CURRENT >= TOC_VERSION_MOP) and weapons == "ranged" then return true end
	return false
end

function TyGearGetValidGearSlots(info)
	local dualWield = CanDualWield() and 1 or 0
	local titanGrip = IsPlayerSpell(46917) and 1 or 0
	local holdable = TyGearIsHoldableOffHand(info) and 1 or 0
	local cacheKey = (weapons or "any").."|"..dualWield.."|"..titanGrip.."|"..tostring(info.invType).."|"..tostring(info.subclassID or 0).."|"..holdable.."|"..(TyGearIsReagentBag(info) and "R" or "0").."|"..(TyGearUsesReagentBagSlot(info) and "1" or "0").."|"..tostring(TyGearReagentBagSlot or 0)
	local cached = TyGearValidGearSlotsCache[cacheKey]
	if cached ~= nil then
		return cached ~= false and cached or nil
	end
	local gearSlotTable = {
		[Enum.InventoryType.IndexNonEquipType]       = nil,
		[Enum.InventoryType.IndexAmmoType]           = nil, -- ignore ammo because it's hard to match with weapon type
		[Enum.InventoryType.IndexHeadType]           = SLOT_HEAD,
		[Enum.InventoryType.IndexNeckType]           = SLOT_NECK,
		[Enum.InventoryType.IndexShoulderType]       = SLOT_SHOULDER,
		[Enum.InventoryType.IndexBodyType]           = nil, -- shirts are cosmetic; do not evaluate or equip
		[Enum.InventoryType.IndexChestType]          = SLOT_CHEST,
		[Enum.InventoryType.IndexRobeType]           = SLOT_CHEST,
		[Enum.InventoryType.IndexWaistType]          = SLOT_WAIST,
		[Enum.InventoryType.IndexLegsType]           = SLOT_LEGS,
		[Enum.InventoryType.IndexFeetType]           = SLOT_FEET,
		[Enum.InventoryType.IndexWristType]          = SLOT_WRIST,
		[Enum.InventoryType.IndexHandType]           = SLOT_HAND,
		[Enum.InventoryType.IndexFingerType]         = SLOT_FINGER,
		[Enum.InventoryType.IndexTrinketType]        = SLOT_TRINKET,
		[Enum.InventoryType.IndexCloakType]          = SLOT_BACK,
		-- 2h specs still accept 1H into MH so a better axe can replace a junk 2H staff.
		[Enum.InventoryType.IndexWeaponType]         = ((weapons == "any")
		                                               or (weapons == "dagger and any")
		                                               or (weapons == "dagger")
		                                               or ((weapons == "dual wield") and (not IsPlayerSpell(46917)))
		                                               or ((TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and (weapons == "ranged")))
		                                               and (CanDualWield()
		                                               and WEAPON_HAND_SLOTS
		                                               or SLOT_MAINHAND)
		                                               or (((weapons == "weapon and shield")
		                                               or (weapons == "2h"))
		                                               and SLOT_MAINHAND
		                                               or nil),
		-- 2h specs may fill an empty OH with a shield when using a 1H (something > nothing).
		[Enum.InventoryType.IndexShieldType]         = ((weapons == "any")
		                                               or (weapons == "weapon and shield")
		                                               or (weapons == "2h"))
		                                               and SLOT_OFFHAND
		                                               or nil,
		[Enum.InventoryType.Index2HweaponType]       = ((weapons == "2hDW")
		                                               and CanDualWield() and IsPlayerSpell(46917)
		                                               and (info.subclassID ~= Enum.ItemWeaponSubclass.Staff)
		                                               and ((TOC_VERSION_CURRENT >= TOC_VERSION_MOP)
		                                               or (info.subclassID ~= Enum.ItemWeaponSubclass.Polearm)))
		                                               and WEAPON_HAND_SLOTS
		                                               or (((weapons == "any")
		                                               or (weapons == "2h")
		                                               or ((weapons == "dual wield") and (not CanDualWield())))
		                                               and SLOT_TABARD
		                                               or nil),
		[Enum.InventoryType.IndexWeaponmainhandType] = ((weapons == "any")
		                                               or (weapons == "weapon and shield")
		                                               or (weapons == "2h")
		                                               or (weapons == "dagger and any")
		                                               or (weapons == "dagger")
		                                               or ((weapons == "dual wield") and (not IsPlayerSpell(46917)))
		                                               or ((TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and (weapons == "ranged")))
		                                               and SLOT_MAINHAND
		                                               or nil,
		-- True weapon off-hands need Dual Wield; Armor/Miscellaneous frills (orbs) do not.
		[Enum.InventoryType.IndexWeaponoffhandType]  = (TyGearIsHoldableOffHand(info) and TyGearWeaponsAllowHoldableOffHand()
		                                               and SLOT_OFFHAND)
		                                               or ((CanDualWield()
		                                               and ((weapons == "any")
		                                               or (weapons == "dagger and any")
		                                               or (weapons == "dagger")
		                                               or ((weapons == "dual wield") and (not IsPlayerSpell(46917)))
		                                               or ((TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and (weapons == "ranged"))))
		                                               and SLOT_OFFHAND
		                                               or nil),
		-- Dual wield, dagger, and 2h prefs may fill OH with a frill (something > nothing).
		[Enum.InventoryType.IndexHoldableType]       = TyGearWeaponsAllowHoldableOffHand()
		                                               and SLOT_OFFHAND
		                                               or nil,
		[Enum.InventoryType.IndexRangedType]         = (TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and SLOT_RANGED
		                                               or ((weapons == "ranged")
		                                               and SLOT_MAINHAND
		                                               or nil),
		[Enum.InventoryType.IndexThrownType]         = (TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and SLOT_RANGED
		                                               or ((weapons == "ranged")
		                                               and SLOT_MAINHAND
		                                               or nil),
		[Enum.InventoryType.IndexRangedrightType]    = (TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and SLOT_RANGED
		                                               or (((weapons == "ranged")
													   or (info.subclassID == Enum.ItemWeaponSubclass.Wand))
		                                               and SLOT_MAINHAND
		                                               or nil),
		[Enum.InventoryType.IndexRelicType]          = (TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and SLOT_RANGED
		                                               or nil,
		[Enum.InventoryType.IndexTabardType]         = nil, -- INVSLOT_TABARD is used for evaluating 2h weapons
		[Enum.InventoryType.IndexBagType]            = TyGearBagSlotsForItem(info),
		[Enum.InventoryType.IndexQuiverType]         = (weapons == "ranged")
		                                               and TyGearEquippableBagSlots
                                                       or nil
	}

	local result = gearSlotTable[info.invType]
	-- equipLoc INVTYPE_HOLDABLE wins when invType was missing or mismatched on the client.
	if (not result) and TyGearIsHoldableOffHand(info) and TyGearWeaponsAllowHoldableOffHand() then
		result = SLOT_OFFHAND
	end
	TyGearValidGearSlotsCache[cacheKey] = result or false
	return result
end

-- indicates slots that go together as a set
-- for example, the set of slots for a shield is { main-hand and off-hand } even though the shield can only be equipped in the off-hand
-- this is useful to find which slots to use to add scores together from all items in those slots
function TyGearGetSetSlots(info)
	local dualWield = CanDualWield() and 1 or 0
	local titanGrip = IsPlayerSpell(46917) and 1 or 0
	local holdable = TyGearIsHoldableOffHand(info) and 1 or 0
	local cacheKey = (weapons or "any").."|"..dualWield.."|"..titanGrip.."|"..tostring(info.invType).."|"..tostring(info.subclassID or 0).."|"..holdable.."|"..(TyGearIsReagentBag(info) and "R" or "0").."|"..(TyGearUsesReagentBagSlot(info) and "1" or "0").."|"..tostring(TyGearReagentBagSlot or 0)
	local cached = TyGearSetSlotsCache[cacheKey]
	if cached ~= nil then
		return cached ~= false and cached or nil
	end
	local setSlotTable = {
		[Enum.InventoryType.IndexNonEquipType]       = nil,
		[Enum.InventoryType.IndexAmmoType]           = nil, -- ignore ammo because it's hard to match with weapon type
		[Enum.InventoryType.IndexHeadType]           = SLOT_HEAD,
		[Enum.InventoryType.IndexNeckType]           = SLOT_NECK,
		[Enum.InventoryType.IndexShoulderType]       = SLOT_SHOULDER,
		[Enum.InventoryType.IndexBodyType]           = nil, -- shirts are cosmetic; do not evaluate or equip
		[Enum.InventoryType.IndexChestType]          = SLOT_CHEST,
		[Enum.InventoryType.IndexRobeType]           = SLOT_CHEST,
		[Enum.InventoryType.IndexWaistType]          = SLOT_WAIST,
		[Enum.InventoryType.IndexLegsType]           = SLOT_LEGS,
		[Enum.InventoryType.IndexFeetType]           = SLOT_FEET,
		[Enum.InventoryType.IndexWristType]          = SLOT_WRIST,
		[Enum.InventoryType.IndexHandType]           = SLOT_HAND,
		[Enum.InventoryType.IndexFingerType]         = SLOT_FINGER,
		[Enum.InventoryType.IndexTrinketType]        = SLOT_TRINKET,
		[Enum.InventoryType.IndexCloakType]          = SLOT_BACK,
		[Enum.InventoryType.IndexWeaponType]         = ((weapons == "any")
		                                               or (weapons == "dagger and any")
		                                               or (weapons == "dagger")
		                                               or ((weapons == "dual wield") and (not IsPlayerSpell(46917)))
		                                               or ((TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and (weapons == "ranged")))
		                                               and (CanDualWield()
		                                               and WEAPON_HAND_SLOTS
		                                               or SLOT_MAINHAND)
		                                               or (((weapons == "weapon and shield")
		                                               or (weapons == "2h"))
		                                               and WEAPON_HAND_SLOTS
		                                               or nil),
		[Enum.InventoryType.IndexShieldType]         = ((weapons == "any")
		                                               or (weapons == "weapon and shield")
		                                               or (weapons == "2h"))
		                                               and WEAPON_HAND_SLOTS
		                                               or nil,
		[Enum.InventoryType.Index2HweaponType]       = ((weapons == "2hDW")
		                                               and CanDualWield() and IsPlayerSpell(46917)
		                                               and (info.subclassID ~= Enum.ItemWeaponSubclass.Staff)
		                                               and ((TOC_VERSION_CURRENT >= TOC_VERSION_MOP)
		                                               or (info.subclassID ~= Enum.ItemWeaponSubclass.Polearm)))
		                                               and WEAPON_HAND_SLOTS
		                                               or (((weapons == "any")
		                                               or (weapons == "2h")
		                                               or ((weapons == "dual wield") and (not CanDualWield())))
		                                               and SLOT_TABARD
		                                               or nil),
		[Enum.InventoryType.IndexWeaponmainhandType] = ((weapons == "any")
		                                               or (weapons == "weapon and shield")
		                                               or (weapons == "2h")
		                                               or (weapons == "dagger and any")
		                                               or (weapons == "dagger")
		                                               or ((weapons == "dual wield") and (not IsPlayerSpell(46917)))
		                                               or ((TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and (weapons == "ranged")))
		                                               and WEAPON_HAND_SLOTS
		                                               or nil,
		[Enum.InventoryType.IndexWeaponoffhandType]  = (TyGearIsHoldableOffHand(info) and TyGearWeaponsAllowHoldableOffHand()
		                                               and WEAPON_HAND_SLOTS)
		                                               or ((CanDualWield()
		                                               and ((weapons == "any")
		                                               or (weapons == "dagger and any")
		                                               or (weapons == "dagger")
		                                               or ((weapons == "dual wield") and (not IsPlayerSpell(46917)))
		                                               or ((TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and (weapons == "ranged"))))
		                                               and WEAPON_HAND_SLOTS
		                                               or nil),
		[Enum.InventoryType.IndexHoldableType]       = TyGearWeaponsAllowHoldableOffHand()
		                                               and WEAPON_HAND_SLOTS
		                                               or nil,
		[Enum.InventoryType.IndexRangedType]         = (TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and SLOT_RANGED
		                                               or ((weapons == "ranged")
													   and SLOT_MAINHAND
													   or nil),
		[Enum.InventoryType.IndexThrownType]         = (TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and SLOT_RANGED
		                                               or ((weapons == "ranged")
													   and SLOT_MAINHAND
													   or nil),
		[Enum.InventoryType.IndexRangedrightType]    = (TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and SLOT_RANGED
		                                               or ((weapons == "ranged")
		                                               and SLOT_MAINHAND
		                                               or (((info.subclassID == Enum.ItemWeaponSubclass.Wand)
		                                               and WEAPON_HAND_SLOTS)
		                                               or nil)),
		[Enum.InventoryType.IndexRelicType]          = (TOC_VERSION_CURRENT < TOC_VERSION_MOP)
		                                               and SLOT_RANGED
		                                               or nil,
		[Enum.InventoryType.IndexTabardType]         = nil, -- INVSLOT_TABARD is used for evaluating 2h weapons
		[Enum.InventoryType.IndexBagType]            = TyGearBagSlotsForItem(info),
		[Enum.InventoryType.IndexQuiverType]         = (weapons == "ranged")
		                                               and TyGearEquippableBagSlots
                                                       or nil
	}

	local result = setSlotTable[info.invType]
	if (not result) and TyGearIsHoldableOffHand(info) and TyGearWeaponsAllowHoldableOffHand() then
		result = WEAPON_HAND_SLOTS
	end
	TyGearSetSlotsCache[cacheKey] = result or false
	return result
end

function TyGearIsInvTypeWeapon(invType)
	if not invType then return nil end
	return TyGearIsInvTypeTwoHanded(invType) or
	TyGearIsInvTypeOneHanded(invType) or
	TyGearIsInvTypeRangedOrRelic(invType)
end

function TyGearIsInvTypeOneHanded(invType)
	if not invType then return nil end
	return (invType == Enum.InventoryType.IndexWeaponType) or
	(invType == Enum.InventoryType.IndexWeaponmainhandType) or
	(invType == Enum.InventoryType.IndexWeaponoffhandType) or
	(invType == Enum.InventoryType.IndexShieldType) or
	(invType == Enum.InventoryType.IndexHoldableType) or
	((TOC_VERSION_CURRENT >= TOC_VERSION_MOP) and (invType == Enum.InventoryType.IndexRangedrightType))
end

function TyGearIsInvTypeTwoHanded(invType)
	if not invType then return nil end
	return (invType == Enum.InventoryType.Index2HweaponType) or
	((TOC_VERSION_CURRENT >= TOC_VERSION_MOP) and (invType == Enum.InventoryType.IndexRangedType))
end

function TyGearIsInvTypeRangedOrRelic(invType)
	if not invType then return nil end
	return (TOC_VERSION_CURRENT < TOC_VERSION_MOP) and (
		TyGearIsInvTypeRanged(invType) or
		TyGearIsInvTypeRelic(invType)
	)
end

function TyGearIsInvTypeRanged(invType)
	if not invType then return nil end
	return (TOC_VERSION_CURRENT < TOC_VERSION_MOP) and (
		(invType == Enum.InventoryType.IndexRangedType) or
		(invType == Enum.InventoryType.IndexRangedrightType) or
		(invType == Enum.InventoryType.IndexThrownType)
	)
end

function TyGearIsInvTypeRelic(invType)
	if not invType then return nil end
	return (TOC_VERSION_CURRENT < TOC_VERSION_MOP) and (
		invType == Enum.InventoryType.IndexRelicType
	)
end

function TyGearIsAmmoBagAQuiverForArrows(info)
	if (not info.classID) or (not info.subclassID) then return nil end
	return (info.isAmmoBag) and (info.subclassID == 2)
end

function TyGearIsAmmoBagABulletPouch(info)
	if (not info.classID) or (not info.subclassID) then return nil end
	return (info.isAmmoBag) and (info.subclassID == 3)
end

function TyGearIsAmmoBagValidForRangedWeapon(ammoBag, rangedWeapon)
	if (not ammoBag.isAmmoBag)
	or (not rangedWeapon.isRangedWeapon)
	or (not rangedWeapon.classID)
	or (not rangedWeapon.subclassID) then
		return nil
	end
	return (TyGearIsAmmoBagAQuiverForArrows(ammoBag) and
	(TyGearIsRangedWeaponABowOrCrossbow(rangedWeapon))) or
	(TyGearIsAmmoBagABulletPouch(ammoBag) and
	TyGearIsRangedWeaponAGun(rangedWeapon))
end

function TyGearIsRangedWeaponABowOrCrossbow(info)
	if (not info.classID) or (not info.subclassID) then return nil end
	return (info.classID == Enum.ItemClass.Weapon) and
	((info.subclassID == Enum.ItemWeaponSubclass.Bows) or
	(info.subclassID == Enum.ItemWeaponSubclass.Crossbow))
end

function TyGearIsRangedWeaponAGun(info)
	if (not info.classID) or (not info.subclassID) then return nil end
	return ((info.classID == Enum.ItemClass.Weapon) and
	(info.subclassID == Enum.ItemWeaponSubclass.Guns))
end

function TyGearIsItemTwoHanded(itemID)
	if not itemID then return nil end
	return TyGearIsInvTypeTwoHanded(C_Item.GetItemInventoryTypeByID(itemID))
end

function TyGearIsTwoHandEquipped()
	return TyGearIsItemTwoHanded(GetInventoryItemID("player", INVSLOT_MAINHAND))
end

function TyGearIsFishingPole(classID, subclassID)
	local fishing = Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole
	local weapon = Enum and Enum.ItemClass and Enum.ItemClass.Weapon
	if not fishing or not weapon or not classID or not subclassID then return false end
	return (classID == weapon) and (subclassID == fishing)
end

-- Localized fishing skill name (spell 7620). Nil until the client can answer, so a
-- later tooltip read can try again instead of caching an English guess.
function TyGearFishingSkillName()
	if TyGearCachedFishingSkillName then return TyGearCachedFishingSkillName end
	local name
	if C_Spell and C_Spell.GetSpellInfo then
		local info = C_Spell.GetSpellInfo(7620)
		if type(info) == "table" then
			name = info.name
		elseif type(info) == "string" then
			name = info
		end
	end
	if (type(name) ~= "string" or name == "") and GetSpellInfo then
		local spellName = GetSpellInfo(7620)
		if type(spellName) == "string" then name = spellName end
	end
	if type(name) ~= "string" or name == "" or (issecretvalue and issecretvalue(name)) then
		return nil
	end
	TyGearCachedFishingSkillName = name:lower()
	return TyGearCachedFishingSkillName
end

-- Tooltip lines are already lowercased. A number keeps item names such as
-- "Lucky Fishing Hat" from counting; "Increases Fishing skill by 5" does.
function TyGearLineGrantsFishing(lowerText)
	if type(lowerText) ~= "string" or lowerText == "" then return false end
	if not string.find(lowerText, "%d") then return false end
	local skill = TyGearFishingSkillName()
	if skill and string.find(lowerText, skill, 1, true) then return true end
	if (not skill) and string.find(lowerText, "fishing", 1, true) then return true end
	return false
end

function TyGearItemStatsGrantFishing(info)
	if not info or not info.id or not TyGearGetItemStatsTable then return false end
	local stats = TyGearGetItemStatsTable(info.link, info.id)
	if type(stats) ~= "table" then return false end
	for key, value in pairs(stats) do
		if type(key) == "string" and string.find(key, "FISHING", 1, true) then
			local number = tonumber(value)
			if number and number > 0 then return true end
		end
	end
	return false
end

-- English fallbacks. Client spell names, profession info, and ITEM_MOD_*_SKILL_SHORT
-- add the localized name (Kürschnerei, and so on) when the client can answer.
local TyGearProfessionSkill = {
	EnglishNames = {
		"skinning",
		"mining",
		"herbalism",
		"alchemy",
		"blacksmithing",
		"enchanting",
		"engineering",
		"jewelcrafting",
		"leatherworking",
		"tailoring",
		"inscription",
		"cooking",
		"fishing",
		"first aid",
		"archaeology",
	},
	-- Apprentice profession abilities. GetSpellInfo returns the localized profession name
	-- even when the character has not learned it. 2366 is "Herb Gathering", not "Herbalism".
	SpellIDs = {
		8613, --Skinning
		2575, --Mining
		2366, --Herb Gathering
		2259, --Alchemy
		2018, --Blacksmithing
		7411, --Enchanting
		4036, --Engineering
		25229, --Jewelcrafting
		2108, --Leatherworking
		3908, --Tailoring
		45357, --Inscription
		2550, --Cooking
		7620, --Fishing
		3273, --First Aid
		78670, --Archaeology
	},
	StatParts = {
		"SKINNING",
		"MINING",
		"HERBALISM",
		"ALCHEMY",
		"BLACKSMITHING",
		"ENCHANTING",
		"ENGINEERING",
		"JEWELCRAFTING",
		"LEATHERWORKING",
		"TAILORING",
		"INSCRIPTION",
		"COOKING",
		"FISHING",
		"ARCHAEOLOGY",
		"FIRST_AID",
		"FIRSTAID",
	},
	ShortGlobals = {
		"ITEM_MOD_SKINNING_SKILL_SHORT",
		"ITEM_MOD_MINING_SKILL_SHORT",
		"ITEM_MOD_HERBALISM_SKILL_SHORT",
		"ITEM_MOD_ALCHEMY_SKILL_SHORT",
		"ITEM_MOD_BLACKSMITHING_SKILL_SHORT",
		"ITEM_MOD_ENCHANTING_SKILL_SHORT",
		"ITEM_MOD_ENGINEERING_SKILL_SHORT",
		"ITEM_MOD_JEWELCRAFTING_SKILL_SHORT",
		"ITEM_MOD_LEATHERWORKING_SKILL_SHORT",
		"ITEM_MOD_TAILORING_SKILL_SHORT",
		"ITEM_MOD_INSCRIPTION_SKILL_SHORT",
		"ITEM_MOD_COOKING_SKILL_SHORT",
		"ITEM_MOD_FISHING_SKILL_SHORT",
		"ITEM_MOD_ARCHAEOLOGY_SKILL_SHORT",
		"ITEM_MOD_FIRST_AID_SKILL_SHORT",
	},
}

local function tyGearIsWordByte(ch)
	if ch == nil or ch == "" then return false end
	local byte = string.byte(ch)
	if not byte then return false end
	-- Non-ASCII bytes keep localized names (Kürschnerei) from matching inside a neighbor word.
	if byte > 127 then return true end
	return (byte >= 65 and byte <= 90) or (byte >= 97 and byte <= 122)
end

-- Plain substring with edges that are not letters, so "mining" does not match "determining".
function TyGearTextHasTerm(text, term)
	if type(text) ~= "string" or type(term) ~= "string" or term == "" then return false end
	local startAt = 1
	while true do
		local first, last = string.find(text, term, startAt, true)
		if not first then return false end
		local before = (first > 1) and text:sub(first - 1, first - 1) or ""
		local after = text:sub(last + 1, last + 1)
		if (not tyGearIsWordByte(before)) and (not tyGearIsWordByte(after)) then
			return true
		end
		startAt = first + 1
	end
end

function TyGearProfessionSkillNames()
	if TyGearCachedProfessionSkillNames then return TyGearCachedProfessionSkillNames end
	local seen, names = {}, {}
	local function add(name)
		if type(name) ~= "string" or name == "" then return end
		if issecretvalue and issecretvalue(name) then return end
		name = string.lower(name)
		name = string.gsub(name, "^%s+", "")
		name = string.gsub(name, "%s+$", "")
		if name == "" or seen[name] or string.len(name) < 4 then return end
		if string.find(name, "%%", 1, true) then return end
		seen[name] = true
		names[#names + 1] = name
	end
	for _, name in ipairs(TyGearProfessionSkill.EnglishNames) do
		add(name)
	end
	for _, spellID in ipairs(TyGearProfessionSkill.SpellIDs) do
		local name
		if C_Spell and C_Spell.GetSpellName then
			local spellName = C_Spell.GetSpellName(spellID)
			if type(spellName) == "string" then name = spellName end
		end
		if (type(name) ~= "string" or name == "") and C_Spell and C_Spell.GetSpellInfo then
			local info = C_Spell.GetSpellInfo(spellID)
			if type(info) == "table" then
				name = info.name
			elseif type(info) == "string" then
				name = info
			end
		end
		if (type(name) ~= "string" or name == "") and GetSpellInfo then
			local spellName = GetSpellInfo(spellID)
			if type(spellName) == "string" then name = spellName end
		end
		add(name)
	end
	if Enum and Enum.Profession and C_TradeSkillUI
	and C_TradeSkillUI.GetProfessionSkillLineID
	and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
		for _, professionID in pairs(Enum.Profession) do
			if type(professionID) == "number" then
				local okLine, skillLineID = pcall(C_TradeSkillUI.GetProfessionSkillLineID, professionID)
				if okLine and skillLineID then
					local okInfo, info = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, skillLineID)
					if okInfo and type(info) == "table" then
						add(info.professionName)
						add(info.parentProfessionName)
					end
				end
			end
		end
	end
	for _, globalName in ipairs(TyGearProfessionSkill.ShortGlobals) do
		local value = _G[globalName]
		if type(value) == "string" then add(value) end
	end
	TyGearCachedProfessionSkillNames = names
	return names
end

function TyGearSkillRequirementPrefixes()
	if TyGearCachedSkillRequirementPrefixes then return TyGearCachedSkillRequirementPrefixes end
	local seen, prefixes = {}, {}
	local function add(prefix)
		if type(prefix) ~= "string" then return end
		prefix = string.lower(prefix)
		prefix = string.gsub(prefix, "%s+$", "")
		if prefix == "" or seen[prefix] then return end
		seen[prefix] = true
		prefixes[#prefixes + 1] = prefix
	end
	local function fromFormat(fmt)
		if type(fmt) ~= "string" then return end
		-- "Requires %s (%d)" and "Erfordert %s (%d)" share their verb with skill requirements.
		local prefix = string.match(fmt, "^(.-)%%")
		if prefix then add(prefix) end
	end
	fromFormat(ITEM_MIN_SKILL)
	fromFormat(ITEM_REQ_SKILL)
	fromFormat(ITEM_MIN_LEVEL)
	add("requires")
	TyGearCachedSkillRequirementPrefixes = prefixes
	return prefixes
end

-- "Requires Skinning (75)" is a requirement, not a skill bonus.
function TyGearLineIsSkillRequirement(lowerText)
	if type(lowerText) ~= "string" or lowerText == "" then return false end
	for _, prefix in ipairs(TyGearSkillRequirementPrefixes()) do
		if string.find(lowerText, prefix, 1, true) then return true end
	end
	return false
end

-- Tooltip lines are already lowercased. A number keeps names such as "Skinning Knife"
-- from counting. "Equip: Increased Skinning +4." and "Increases your Skinning skill by 5." do.
function TyGearLineGrantsProfessionSkill(lowerText)
	if type(lowerText) ~= "string" or lowerText == "" then return false end
	if not string.find(lowerText, "%d") then return false end
	if TyGearLineIsSkillRequirement(lowerText) then return false end
	local names = TyGearProfessionSkillNames()
	for i = 1, #names do
		if TyGearTextHasTerm(lowerText, names[i]) then return true end
	end
	return false
end

function TyGearItemStatsGrantProfessionSkill(info)
	if not info or not info.id or not TyGearGetItemStatsTable then return false end
	local stats = TyGearGetItemStatsTable(info.link, info.id)
	if type(stats) ~= "table" then return false end
	for key, value in pairs(stats) do
		if type(key) == "string" and string.find(key, "SKILL", 1, true) then
			local upper = string.upper(key)
			for _, part in ipairs(TyGearProfessionSkill.StatParts) do
				if string.find(upper, part, 1, true) then
					local number = tonumber(value)
					if number and number > 0 then return true end
				end
			end
		end
	end
	return false
end

function TyGearEquippedSlotInfo(invSlot)
	local equipped = TyGearEquippedItems and invSlot and TyGearEquippedItems[invSlot]
	if equipped and equipped.info and not equipped.info.empty then
		return equipped.info
	end
end

-- True when this slot is wearing fishing gear. A fishing pole is a two-hander parked
-- in the virtual tabard slot, and it holds both hands so a better weapon is not equipped over it.
function TyGearSlotHeldForFishing(invSlot)
	if not invSlot then return false end
	local info = TyGearEquippedSlotInfo(invSlot)
	if info and info.isFishingEquipment then return true end
	if (invSlot == INVSLOT_MAINHAND) or (invSlot == INVSLOT_OFFHAND) or (invSlot == INVSLOT_TABARD) then
		local parked = TyGearEquippedSlotInfo(INVSLOT_TABARD)
		if parked and parked.isFishingEquipment then return true end
		local main = TyGearEquippedSlotInfo(INVSLOT_MAINHAND)
		if main and main.isFishingEquipment then return true end
		local off = TyGearEquippedSlotInfo(INVSLOT_OFFHAND)
		if off and off.isFishingEquipment then return true end
	end
	return false
end

function TyGearActionIsEquip(action)
	return action and (action.action == "equip" or action.action == "equipbatch")
end

function TyGearDropQueuedEquipsHeldForFishing()
	if not TyGearActionQueue then return end
	local dropped
	local writeIndex = 1
	for readIndex = 1, #TyGearActionQueue do
		local action = TyGearActionQueue[readIndex]
		local started = action and (action.messageAlready or action.ensuringEquipped or action.waitingOnEmptyMainHand)
		local drop
		if action and action.action == "equipbatch" and (not started) and action.pieces then
			local kept = {}
			for _, piece in ipairs(action.pieces) do
				if piece.replaceSlot and TyGearSlotHeldForFishing(piece.replaceSlot) then
					dropped = true
				else
					kept[#kept + 1] = piece
				end
			end
			action.pieces = kept
			if action.weapon and action.weapon.replaceSlot and TyGearSlotHeldForFishing(action.weapon.replaceSlot) then
				dropped = true
				action.weapon = nil
			elseif action.weapon and action.weapon.pairOffHand and action.weapon.pairOffHand.replaceSlot
			and TyGearSlotHeldForFishing(action.weapon.pairOffHand.replaceSlot) then
				dropped = true
				action.weapon.pairOffHand = nil
			end
			drop = (#kept == 0) and (not action.weapon)
		else
			drop = action and (action.action == "equip") and (not started)
				and action.replaceSlot and TyGearSlotHeldForFishing(action.replaceSlot)
		end
		if drop then
			dropped = true
		else
			TyGearActionQueue[writeIndex] = action
			writeIndex = writeIndex + 1
		end
	end
	for index = writeIndex, #TyGearActionQueue do
		TyGearActionQueue[index] = nil
	end
	if dropped then
		TyGearAnnounceFishingHoldWarning()
	end
end

function TyGearPrintItem(info)
	-- Sparse equipped tables (e.g. { equipped = true }) have neither link nor name;
	-- never concatenate nil (Lua 5.1 hard error). Match FormatItemWithScore's fallback.
	if (not info) or info.empty then
		TyGearPrint("TyGear:     nothing:", 2)
		return
	end
	local label = info.link or info.name
	if not label then
		TyGearPrint("TyGear:     (incomplete item info):", 2)
		return
	end
	TyGearPrint("TyGear:     "..label..":", 2)
	if TyGearUsingPawn() then
		local score = TyGearDetermineItemScore(info)
		-- 3 decimal places max
		score = math.floor(score * 1000) / 1000
		TyGearPrint("TyGear:         "..TyGearGetWeightSourceLabel().." score: "..(score or "nil"),2)
	elseif TyGearCurrentWeighting and TyGearCurrentWeighting.flb then
		local flb = TyGearCurrentWeighting.flb
		for k, v in pairs(TyGearFLBItemStats(info)) do
			local weight = flb.stats[k] or 0
			TyGearPrint("TyGear:         "..k..": "..string.format("%.2f", v).." * "..weight.." = "..string.format("%.2f", v * weight), 2)
		end
		local weaponScore = TyGearFLBWeaponScore(flb, info, nil)
		if weaponScore ~= 0 then
			TyGearPrint("TyGear:         weapon: "..string.format("%.2f", weaponScore), 2)
		end
	elseif TyGearCurrentWeighting then
		for k,v in pairs(info) do
			if (k ~= "Name" and TyGearCurrentWeighting[k]) then
				TyGearPrint("TyGear:         "..k..": "..string.format("%.2f", v).." * "..TyGearCurrentWeighting[k].." = "..string.format("%.2f", v * TyGearCurrentWeighting[k]), 2)
			end
		end
	else
		TyGearPrint("TyGear:         (error: Stats aren't ready to be printed.)", 2)
	end
end

--matches the item set header line in item tooltips, like "Midnight Herald's Regalia (2/5)"; ITEM_SET_NAME is "%s (%d/%d)" in English and is localized, so magic characters are escaped before turning its format specifiers into pattern items
local ITEM_SET_NAME_PATTERN = "^"..(ITEM_SET_NAME:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("%%s", ".+"):gsub("%%d", "%%d+")).."$"

-- Forever/modern tooltips often put armor and block on a rightText column ("Armor" / "189")
-- or omit readable tooltip numbers under secret-value rules. C_Item.GetItemStats still returns
-- RESISTANCE0_NAME (armor) and ITEM_MOD_BLOCK_VALUE (shield block), which shields need to score.
-- Include both SHORT and non-SHORT keys; clients vary on which GetItemStats emits.
local TyGearItemStatsAPIFieldMap = {
	ITEM_MOD_STRENGTH = "Strength",
	ITEM_MOD_STRENGTH_SHORT = "Strength",
	ITEM_MOD_AGILITY = "Agility",
	ITEM_MOD_AGILITY_SHORT = "Agility",
	ITEM_MOD_STAMINA = "Stamina",
	ITEM_MOD_STAMINA_SHORT = "Stamina",
	ITEM_MOD_INTELLECT = "Intellect",
	ITEM_MOD_INTELLECT_SHORT = "Intellect",
	ITEM_MOD_SPIRIT = "Spirit",
	ITEM_MOD_SPIRIT_SHORT = "Spirit",
	RESISTANCE0_NAME = "Armor",
	ITEM_MOD_DEFENSE_SKILL_RATING = "Defense",
	ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "Defense",
	ITEM_MOD_DODGE_RATING = "Dodge",
	ITEM_MOD_DODGE_RATING_SHORT = "Dodge",
	ITEM_MOD_PARRY_RATING = "Parry",
	ITEM_MOD_PARRY_RATING_SHORT = "Parry",
	ITEM_MOD_ATTACK_POWER = "AttackPower",
	ITEM_MOD_ATTACK_POWER_SHORT = "AttackPower",
	ITEM_MOD_RANGED_ATTACK_POWER = "RangedAttackPower",
	ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "RangedAttackPower",
	ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "DPS",
	ITEM_MOD_SPELL_POWER = "SpellPower",
	ITEM_MOD_SPELL_POWER_SHORT = "SpellPower",
	ITEM_MOD_SPELL_DAMAGE_DONE = "SpellPower",
	ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "SpellPower",
	ITEM_MOD_SPELL_HEALING_DONE = "SpellPower",
	ITEM_MOD_ARCANE_DAMAGE_DONE = "ArcaneDamage",
	ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = "ArcaneDamage",
	ITEM_MOD_FIRE_DAMAGE_DONE = "FireDamage",
	ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = "FireDamage",
	ITEM_MOD_FROST_DAMAGE_DONE = "FrostDamage",
	ITEM_MOD_FROST_DAMAGE_DONE_SHORT = "FrostDamage",
	ITEM_MOD_HOLY_DAMAGE_DONE = "HolyDamage",
	ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = "HolyDamage",
	ITEM_MOD_NATURE_DAMAGE_DONE = "NatureDamage",
	ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = "NatureDamage",
	ITEM_MOD_SHADOW_DAMAGE_DONE = "ShadowDamage",
	ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = "ShadowDamage",
	ITEM_MOD_MANA_REGENERATION = "Mp5",
	ITEM_MOD_MANA_REGENERATION_SHORT = "Mp5",
	ITEM_MOD_POWER_REGEN0_SHORT = "Mp5",
	ITEM_MOD_HIT_RATING = "Hit",
	ITEM_MOD_HIT_RATING_SHORT = "Hit",
	ITEM_MOD_HIT_MELEE_RATING = "Hit",
	ITEM_MOD_CRIT_RATING = "Crit",
	ITEM_MOD_CRIT_RATING_SHORT = "Crit",
	ITEM_MOD_CRIT_MELEE_RATING = "Crit",
	ITEM_MOD_CRIT_SPELL_RATING = "SpellCrit",
	ITEM_MOD_CRIT_SPELL_RATING_SHORT = "SpellCrit",
	ITEM_MOD_HIT_SPELL_RATING = "SpellHit",
	ITEM_MOD_HIT_SPELL_RATING_SHORT = "SpellHit",
	ITEM_MOD_HASTE_RATING = "Haste",
	ITEM_MOD_HASTE_RATING_SHORT = "Haste",
	ITEM_MOD_EXPERTISE_RATING = "Expertise",
	ITEM_MOD_EXPERTISE_RATING_SHORT = "Expertise",
	ITEM_MOD_ARMOR_PENETRATION_RATING = "ArmorPenetration",
	ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = "ArmorPenetration",
	ITEM_MOD_SPELL_PENETRATION = "SpellPenetration",
	ITEM_MOD_SPELL_PENETRATION_SHORT = "SpellPenetration",
	ITEM_MOD_MASTERY_RATING = "Mastery",
	ITEM_MOD_MASTERY_RATING_SHORT = "Mastery",
	ITEM_MOD_VERSATILITY = "Versatility",
}

-- Strip color/texture markup so "|cnIQ3:+5|r Strength" still yields value 5, not 3 from IQ3.
function TyGearStripTooltipMarkup(text)
	if type(text) ~= "string" or text == "" then return text end
	-- Fast path: most tooltip lines have no UI escape codes.
	if not string.find(text, "|", 1, true) then return text end
	local gsub = string.gsub
	text = gsub(text, "|c%x%x%x%x%x%x%x%x", "")
	text = gsub(text, "|cn[^:]*:", "")
	text = gsub(text, "|r", "")
	text = gsub(text, "|A[^|]*|a", "")
	text = gsub(text, "|T[^|]*|t", "")
	text = gsub(text, "|H.-|h", "")
	text = gsub(text, "|h", "")
	return text
end

function TyGearReadableStatNumber(value)
	if type(value) ~= "number" then return nil end
	if issecretvalue and issecretvalue(value) then return nil end
	if value > 0 then return value end
end

function TyGearGetItemStatsTable(itemLink, itemID)
	local function tryStats(link)
		if type(link) ~= "string" or link == "" then return end
		if issecretvalue and issecretvalue(link) then return end
		if C_Item and C_Item.GetItemStats then
			local ok, result = pcall(C_Item.GetItemStats, link)
			if ok and type(result) == "table" then
				return result
			end
		end
		if GetItemStats then
			local ok, result = pcall(GetItemStats, link)
			if ok and type(result) == "table" then
				return result
			end
		end
	end
	local stats = tryStats(itemLink)
	-- Full hyperlinks can be secret or fail on Forever; plain item:id still returns green stats.
	if not stats and itemID then
		stats = tryStats("item:"..tostring(itemID))
	end
	return stats
end

-- School spell-damage lines. "30 - 57 Shadow Damage" is weapon damage and has no "spell".
-- The fold check uses the same class/spec gate the Spell Power parser already uses.
TyGearSchoolDamageLines = {
	{ field = "ArcaneDamage", spells = "damage done by arcane spells and effects", short = "arcane spell damage" },
	{ field = "FireDamage", spells = "damage done by fire spells and effects", short = "fire spell damage" },
	{ field = "FrostDamage", spells = "damage done by frost spells and effects", short = "frost spell damage" },
	{ field = "HolyDamage", spells = "damage done by holy spells and effects", short = "holy spell damage" },
	{ field = "NatureDamage", spells = "damage done by nature spells and effects", short = "nature spell damage" },
	{ field = "ShadowDamage", spells = "damage done by shadow spells and effects", short = "shadow spell damage" },
}

function TyGearSchoolDamageFoldsIntoSpellPower(text, field, class, spec)
	local strfind = string.find
	if strfind(text, "spell power", 1, true) or strfind(text, "spell damage", 1, true)
	or strfind(text, "damage and healing", 1, true) then
		return true
	end
	if field == "FrostDamage" then
		return spec == "Frost" or class == "MAGE" and spec == "None"
	elseif field == "FireDamage" then
		return spec == "Fire" or class == "MAGE" and spec == "None"
	elseif field == "ArcaneDamage" then
		return spec == "Arcane" or class == "MAGE" and spec == "None"
	elseif field == "ShadowDamage" then
		return class == "WARLOCK"
	elseif field == "NatureDamage" then
		return spec == "Balance" or class == "DRUID" and spec == "None"
	end
	return false
end

function TyGearReadSchoolDamageLine(info, text, value, class, spec)
	if not info or type(text) ~= "string" or not value or value == 0 then return end
	if not string.find(text, "spell", 1, true) then return end
	local strfind = string.find
	local schools = TyGearSchoolDamageLines
	for i = 1, #schools do
		local school = schools[i]
		if strfind(text, school.spells, 1, true) or strfind(text, school.short, 1, true) then
			info[school.field] = (info[school.field] or 0) + value
			if TyGearSchoolDamageFoldsIntoSpellPower(text, school.field, class, spec) then
				info.SchoolSpellPower = (info.SchoolSpellPower or 0) + value
			end
			return
		end
	end
end

-- Fill gaps left by tooltip parsing. Uses max() so tooltip enchants/procs are not wiped,
-- while shields still pick up base armor and block value when the tooltip omitted them.
function TyGearApplyItemStatsFromAPI(info)
	if not info or info.empty then return end
	local stats = TyGearGetItemStatsTable(info.link, info.id)
	if info.flbRead then info.flbRaw = stats end
	if not stats then return end
	for apiKey, field in pairs(TyGearItemStatsAPIFieldMap) do
		local apiValue = TyGearReadableStatNumber(stats[apiKey])
		if apiValue then
			info[field] = math.max(info[field] or 0, apiValue)
		end
	end
	-- Block value and block rating are separate API keys; both feed info.Block like tooltip "block" matches.
	local apiBlock = (TyGearReadableStatNumber(stats.ITEM_MOD_BLOCK_VALUE) or 0)
		+ (TyGearReadableStatNumber(stats.ITEM_MOD_BLOCK_VALUE_SHORT) or 0)
		+ (TyGearReadableStatNumber(stats.ITEM_MOD_BLOCK_RATING) or 0)
		+ (TyGearReadableStatNumber(stats.ITEM_MOD_BLOCK_RATING_SHORT) or 0)
	if apiBlock > 0 then
		info.Block = math.max(info.Block or 0, apiBlock)
	end
end

-- reuseScratch: fill TyGearScratchItemInfo instead of allocating. Callers that keep the
-- result (BestItems, equipped cache, actions) must clone before the next scratch read.
-- tygear-manual-roll-item:begin
-- Mounts, crafting recipes, equipment trinkets, and junk stay a manual loot roll.
-- Class ids fall back to Forever's Enum.ItemClass / Enum.ItemMiscellaneousSubclass values.
function TyGearFillItemLink(info)
	if not info or info.link then return end
	local item = info.item
	if not item or type(item.GetItemLink) ~= "function" then return end
	local ok, link = pcall(item.GetItemLink, item)
	if ok and type(link) == "string" and link ~= "" then
		info.link = link
	end
end

function TyGearItemTeachesMount(itemID)
	itemID = tonumber(itemID)
	if not itemID or not C_MountJournal or type(C_MountJournal.GetMountFromItem) ~= "function" then
		return false
	end
	local ok, mountID = pcall(C_MountJournal.GetMountFromItem, itemID)
	if not ok then return false end
	return mountID ~= nil and mountID ~= false and mountID ~= 0
end

function TyGearApplyManualRollFlags(info)
	if not info or info.empty then return false end
	local classID, subclassID = info.classID, info.subclassID
	local recipeClass = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
	if classID == recipeClass then
		info.isPattern = 1
		info.isMount = nil
		info.isTrinket = nil
		info.isJunk = nil
		info.isGear = nil
		return true
	end
	local miscClass = (Enum and Enum.ItemClass and Enum.ItemClass.Miscellaneous) or 15
	local mountSubclass = (Enum and Enum.ItemMiscellaneousSubclass and Enum.ItemMiscellaneousSubclass.Mount) or 5
	local junkSubclass = (Enum and Enum.ItemMiscellaneousSubclass and Enum.ItemMiscellaneousSubclass.Junk) or 0
	local isMount = (classID == miscClass and subclassID == mountSubclass)
	-- Some Forever mounts are classed as Junk. Ask the mount journal only for miscellaneous items.
	if (not isMount) and (classID == miscClass or classID == nil) then
		isMount = TyGearItemTeachesMount(info.id)
	end
	if isMount then
		info.isMount = 1
		info.isPattern = nil
		info.isTrinket = nil
		info.isJunk = nil
		info.isGear = nil
		return true
	end
	local trinketType = (Enum and Enum.InventoryType and Enum.InventoryType.IndexTrinketType) or 12
	if info.invType == trinketType or info.equipLoc == "INVTYPE_TRINKET" then
		info.isTrinket = 1
		info.isJunk = nil
		-- Trinkets stay gear for scoring and tooltips. Only the loot roll stays manual.
		return false
	end
	if classID == miscClass and subclassID == junkSubclass and not info.isGear then
		info.isJunk = 1
		return true
	end
	return false
end
-- tygear-manual-roll-item:end

function TyGearReadItemInfo(inventoryID, lootRollID, container, slot, link, tooltipData, reuseScratch, bagItemID)
	local strfind = string.find
	local strlower = string.lower
	local gsub = string.gsub
	local info
	if reuseScratch then
		info = TyGearWipeTable(TyGearScratchItemInfo)
	else
		info = {}
	end
	info.link = link
	local needsTooltip = not tooltipData

	-- Resolve id/link before creating an Item mixin when possible (bag/equip hot paths).
	if container and slot then
		if not info.link and GetContainerItemLink then
			info.link = GetContainerItemLink(container, slot)
		end
		info.id = bagItemID or (GetContainerItemID and GetContainerItemID(container, slot))
		if not info.id then
			info.empty = 1
			info.name = "nothing"
			return info
		end
		info.item = TyGearCreateFromBagAndSlot(container, slot)
		if (not info.item) or (info.item.IsItemEmpty and info.item:IsItemEmpty()) then
			info.empty = 1
			info.name = "nothing"
			return info
		end
		if not info.link then
			info.link = info.item:GetItemLink()
		end
		info.id = info.id or info.item:GetItemID()
	elseif inventoryID then
		if not info.link and GetInventoryItemLink then
			info.link = GetInventoryItemLink("player", inventoryID)
		end
		if not info.id and GetInventoryItemID then
			info.id = GetInventoryItemID("player", inventoryID)
		end
		if not info.id then
			info.empty = 1
			info.name = "nothing"
			return info
		end
		info.item = TyGearCreateFromEquipmentSlot(inventoryID)
		if (not info.item) or (info.item.IsItemEmpty and info.item:IsItemEmpty()) then
			info.empty = 1
			info.name = "nothing"
			return info
		end
		if not info.link then
			info.link = info.item:GetItemLink()
		end
		info.id = info.id or info.item:GetItemID()
	elseif lootRollID then
		if not info.link then
			info.link = TyGearGetLootRollItemLinkSafe and TyGearGetLootRollItemLinkSafe(lootRollID) or GetLootRollItemLink(lootRollID)
		end
		info.item = TyGearCreateFromItemLink(info.link)
		info.id = info.item and info.item.GetItemID and info.item:GetItemID() or nil
	elseif link then
		info.link = link
		info.item = TyGearCreateFromItemLink(info.link)
		info.id = info.item and info.item.GetItemID and info.item:GetItemID() or nil
	else
		TyGearPrint(
			"inventoryID: "..tostring(inventoryID or "nil")..
			"; lootRollID: "..tostring(lootRollID or "nil")..
			"; container: "..tostring(container or "nil")..
			"; slot: "..tostring(slot or "nil")..
			"; link: "..tostring(link or "nil"),
			3
		)
	end

	if not info.id and info.item then
		info.id = info.item:GetItemID()
	end
	info.itemLocation = info.item and info.item.HasItemLocation and info.item:HasItemLocation() and info.item:GetItemLocation()
	if not (info.itemLocation and info.itemLocation.IsValid and info.itemLocation:IsValid() and info.itemLocation:HasAnyLocation()) then
		info.itemLocation = nil
	end
	if not info.id then
		TyGearPrint("Error: "..tostring(info.name or "nil").." doesn't have an item ID",3)
		TyGearPrint(
			"inventoryID: "..tostring(inventoryID or "nil")..
			"; lootRollID: "..tostring(lootRollID or "nil")..
			"; container: "..tostring(container or "nil")..
			"; slot: "..tostring(slot or "nil")..
			"; link: "..tostring(info.link or "nil"),
			3
		)
		return info
	end

	-- A complete link parse already has the static metadata. Keep this copy's live
	-- item and location across the cache copy, then refresh location-dependent flags.
	if info.link then
		local liveItem, liveLoc, liveId = info.item, info.itemLocation, info.id
		if TyGearCacheGetItemInfo(info.link, info) then
			info.item, info.itemLocation, info.id = liveItem, liveLoc, liveId
			info.equipped = not not inventoryID
			if liveItem and liveItem.GetItemGUID then
				local ok, guid = pcall(liveItem.GetItemGUID, liveItem)
				if ok then info.guid = guid end
			end
			if liveLoc then TyGearRefreshOwnedBindFromLocation(info) end
			TyGearAssignReagentBagSlots(info)
			if TyGearApplyManualRollFlags(info) then
				TyGearFillItemLink(info)
				return info
			end
			return TyGearApplyIgnoreAndProtectedFlags(info)
		end
	end

	local itemName, itemSubType, classID, subclassID, equipLoc = TyGearItemIdentity(info.id)
	info.classID, info.subclassID = classID, subclassID
	if TyGearIsFishingPole(info.classID, info.subclassID) then
		info.isFishingEquipment = 1
	end
	info.subclassName = itemSubType
	info.equipLoc = equipLoc
	if type(itemName) ~= "string" and type(info.link) == "string" then
		itemName = string.match(info.link, "%[(.-)%]")
	end
	if type(itemName) == "string" and itemName ~= "" and not (issecretvalue and issecretvalue(itemName)) then
		info.name = itemName
	elseif info.item and info.item.GetItemName then
		local fromItem = info.item:GetItemName()
		if type(fromItem) == "string" and fromItem ~= "" and not (issecretvalue and issecretvalue(fromItem)) then
			info.name = fromItem
		end
	end
	if info.item and info.item.GetItemQuality then
		local qualityOk, quality = pcall(info.item.GetItemQuality, info.item)
		if qualityOk then info.rarity = quality end
	end
	if info.item and info.item.GetItemQualityColor then
		local colorOk, color = pcall(info.item.GetItemQualityColor, info.item)
		if colorOk then info.rarityColor = color end
	end
	if C_Item and C_Item.GetItemInventoryTypeByID then
		local invOk, invType = pcall(C_Item.GetItemInventoryTypeByID, info.id)
		if invOk and type(invType) == "number" then
			info.invType = invType
		else
			info.invType = 0
		end
	else
		info.invType = 0
	end
	-- Held In Off-hand frills (orbs/tomes): prefer IndexHoldableType when the client
	-- reports a weapon-offhand inventory type for Armor/Miscellaneous items.
	if TyGearIsHoldableOffHand(info)
	and Enum and Enum.InventoryType and Enum.InventoryType.IndexHoldableType then
		info.invType = Enum.InventoryType.IndexHoldableType
	end
	info.isGear = info.invType > 0
	-- Ammo, shirts, and tabards have an inventory type but are not scored or equipped as gear.
	-- (Ammo especially: matching it to weapon type is unreliable, and tooltips would crash comparing to a nil equipped score.)
	if info.isGear and Enum and Enum.InventoryType then
		local inv = Enum.InventoryType
		if info.invType == inv.IndexAmmoType
		or info.invType == inv.IndexBodyType
		or info.invType == inv.IndexTabardType then
			info.isGear = nil
		end
	elseif info.isGear and (info.equipLoc == "INVTYPE_AMMO"
		or info.equipLoc == "INVTYPE_BODY"
		or info.equipLoc == "INVTYPE_TABARD") then
		info.isGear = nil
	end
	-- Projectile ammo is class 6 even when inventory enums are incomplete.
	if info.isGear and Enum and Enum.ItemClass and Enum.ItemClass.Projectile
	and info.classID == Enum.ItemClass.Projectile then
		info.isGear = nil
	end

	-- Detect reagent and profession bags from classID / subclassID / equipLoc (not names or item ids).
	-- Dedicated reagent bags and Forever profession/soul bags belong in the reagent bag slot;
	-- keep them even if inventory type is missing.
	if TyGearIsReagentBag(info) then
		info.isReagentBag = 1
		info.isGear = 1
		if info.invType == 0 and Enum and Enum.InventoryType then
			info.invType = Enum.InventoryType.IndexBagType
		end
	elseif TyGearUsesReagentBagSlot(info) then
		if TyGearIsSoulBag(info) then
			info.isSoulBag = 1
		end
		info.isGear = 1
		if info.invType == 0 and Enum and Enum.InventoryType then
			info.invType = Enum.InventoryType.IndexBagType
		end
	end

	if TyGearApplyManualRollFlags(info) then
		TyGearFillItemLink(info)
		return info -- mounts, recipes, and junk stay a manual roll
	end
	if not info.isGear then
		-- Skip tooltip work for non-gear; bag scans hit this path often
		TyGearFillItemLink(info)
		return info
	end

	-- Forever: weapons this class can never learn are not scored, but loot rolls GREED them.
	-- Weapons the class can learn but has not trained still go through scoring. A later pass
	-- lets loot rolls consider them while auto-equip waits for the skill.
	if IS_WOW_FOREVER and info.classID == Enum.ItemClass.Weapon
	and TyGearForeverClassCanUseWeapon(info.subclassID) == false then
		if not info.link then
			info.link = info.item:GetItemLink()
		end
		info.unusable = 1
		info.classCannotUseWeapon = 1
		local realLocalizedClass, realClass = TyGearDetectClassAndSpec()
		local coloredClass = (RAID_CLASS_COLORS[realClass] and RAID_CLASS_COLORS[realClass]:WrapTextInColorCode(realLocalizedClass)) or realLocalizedClass
		info.reason = "("..coloredClass.." can't use this weapon)"
		return info
	end

	-- Deferred tooltip fill: only gear reaches here
	if needsTooltip then
		TyGearTooltip:SetOwner(UIParent, "ANCHOR_NONE")
		TyGearTooltip:ClearLines()
		if container and slot then
			tooltipData = C_TooltipInfo and C_TooltipInfo.GetBagItem(container, slot)
			if not tooltipData then TyGearTooltip:SetBagItem(container, slot) end
		elseif inventoryID then
			if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
				tooltipData = C_TooltipInfo.GetInventoryItem("player", inventoryID)
			else
				TyGearTooltip:SetInventoryItem("player", inventoryID)
			end
		elseif lootRollID then
			if C_TooltipInfo and C_TooltipInfo.GetLootRollItem then
				tooltipData = C_TooltipInfo.GetLootRollItem(lootRollID)
			else
				TyGearTooltip:SetLootRollItem(lootRollID)
			end
		elseif info.link then
			if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
				tooltipData = C_TooltipInfo.GetHyperlink(info.link)
			else
				TyGearTooltip:SetHyperlink(info.link)
			end
		end
	end

	info.guid = tooltipData and tooltipData.guid or info.item:GetItemGUID()
	if info.link == nil then
		TyGearPrint("Error: "..tostring(info.name or "nil").." doesn't have a link",3)
		TyGearPrint(
			"inventoryID: "..tostring(inventoryID or "nil")..
			"; lootRollID: "..tostring(lootRollID or "nil")..
			"; container: "..tostring(container or "nil")..
			"; slot: "..tostring(slot or "nil")..
			"; link: "..tostring(info.link or "nil"),
			3
		)
		return info
	end

	info.RedSockets = 0
	info.YellowSockets = 0
	info.BlueSockets = 0
	info.MetaSockets = 0
	if info.isGear and TyGearDB and TyGearDB.StatWeightSystem == TyGearStatWeightSystemForeverLevelingBIS then
		info.flbRead = 1
	end
	local localizedClass, class, spec = TyGearGetClassAndSpec()

	if info.isGear then
		if TyGearIsInvTypeWeapon(info.invType) then
			info.isWeaponOrOffHand = 1
		end
		if TyGearIsInvTypeTwoHanded(info.invType) then
			info.is2hWeapon = 1
		elseif TyGearIsInvTypeOneHanded(info.invType) then
			info.is1hWeaponOrOffHand = 1
		elseif TyGearIsInvTypeRanged(info.invType) then
			info.isRangedWeapon = 1
		elseif TyGearIsInvTypeRelic(info.invType) then
			info.isRelic = 1
		end
		if info.classID == Enum.ItemClass.Quiver then
			info.isAmmoBag = 1
		end
		info.validGearSlots = TyGearGetValidGearSlots(info)
		info.numValidGearSlots = 0
		if not info.validGearSlots then
			info.unusable = 1
			info.reason = "(invalid item for "..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass)..")"
		else
			info.numValidGearSlots = #info.validGearSlots
		end
	end

	local numLines = tooltipData and #tooltipData.lines or TyGearTooltip:NumLines()
	local textLeft, textRight
	--disabled set bonuses used to be grey but turned red in Midnight, leading to needing this detection to prevent falsely detecting items with disabled set bonuses as unusable
	--the item set section starts at its header line and comes after the item's own requirements; red text there (like an inactive set bonus's "Requires level 80 or below") is about the set, not about using the item
	local isInItemSetSection = false
	local sawSecretTooltipLine = false

	for i = 1, numLines do
		local textLeftText
		if tooltipData and tooltipData.lines then
			textLeft = tooltipData.lines[i].leftText
			textLeftText = textLeft
		else
			textLeft = _G["TyGearTooltipTextLeft"..i]
		end
		if textLeft then
			local r, g, b
			if textLeft.GetTextColor then
				r, g, b = textLeft:GetTextColor()
			else
				r, g, b = tooltipData.lines[i].leftColor:GetRGB()
			end
			if not textLeftText then
				textLeftText = textLeft:GetText() or ""
			end
			-- Secret lines can't be parsed, but later lines (or GetItemStats) still may be.
			-- Aborting here made rings/necks score as 0 when only some lines were restricted.
			if issecretvalue and issecretvalue(textLeftText) then
				sawSecretTooltipLine = true
				TyGearNoteOwnedBindLine(info, nil, true)
				if TyGearIsReagentBag(info) then
					TyGearAssignReagentBagSlots(info)
					return info
				end
				if TyGearUsesReagentBagSlot(info) then
					info.validGearSlots = TyGearBagSlotsForItem(info)
					info.numValidGearSlots = 0
					if info.validGearSlots then
						for _ in pairs(info.validGearSlots) do
							info.numValidGearSlots = info.numValidGearSlots + 1
						end
					end
					if info.numValidGearSlots > 0 and not info.ignored and not TyGearIsItemIgnored(info) then
						info.unusable = nil
						info.usable = 1
						info.reason = nil
					end
					return info
				end
				TyGearApplyItemStatsFromAPI(info)
				TyGearNormalizeWeaponDamageStats(info)
			else
			textLeftText = TyGearStripTooltipMarkup(textLeftText)
			TyGearNoteOwnedBindLine(info, textLeftText, false)
			TyGearNoteMadeByLine(info, textLeftText)
			-- Read rightText early so split stat lines ("Armor" | "189") still score.
			local textRight, textRightText
			if tooltipData and tooltipData.lines then
				textRight = tooltipData.lines[i].rightText or tooltipData.lines[i].textRight
				textRightText = textRight
			else
				textRight = _G["TyGearTooltipTextRight"..i]
			end
			if textRight and not textRightText then
				textRightText = textRight.GetText and textRight:GetText() or textRight
			end
			if textRightText and issecretvalue and issecretvalue(textRightText) then
				textRightText = nil
			elseif type(textRightText) == "string" then
				textRightText = TyGearStripTooltipMarkup(textRightText)
			end
			local text = select(1,gsub(strlower(textLeftText),",",""))
			if type(textRightText) == "string" and textRightText ~= "" then
				text = text.." "..select(1, gsub(strlower(textRightText), ",", ""))
			end
			if TyGearLineIsItemEffect(text) then
				info.sawEquipEffect = 1
			end
			if info.flbRead and i > 1 and not isInItemSetSection then
				TyGearFLBReadTooltipLine(info, text, textRightText, tooltipData and tooltipData.lines and tooltipData.lines[i].type)
			end
			if (not info.isFishingEquipment) and TyGearLineGrantsFishing(text) then
				info.isFishingEquipment = 1
			end
			if (not info.professionSkillBonus) and TyGearLineGrantsProfessionSkill(text) then
				info.professionSkillBonus = 1
			end
			if (i > 1) and string.match(textLeftText, ITEM_SET_NAME_PATTERN) then
				isInItemSetSection = true
			end
			if i==1 then
				info.name = textLeftText
				if info.name == "Retrieving item information" or not info.item:IsItemDataCached() then
					if not TyGearSomeItemDataIsMissing then
						TyGearSomeItemDataIsMissing = 1
						TyGearPrint("TyGear: An item was not yet ready on the client side when updating TyGear's local item info, so updating TyGear's table of equipped items again.",3)
						TyGearQueueLocalUpdate()
					end
					info.unusable = 1
					info.reason = "(this item's tooltip is not yet available)"
				end
			end
			if (i==2 or i==3) then
				-- local currentItem = GameTooltip:GetItem()
				-- if currentItem and info.id == Item:CreateFromItemLink(currentItem):GetItemID() then TyGearPrint(text,3) end
				if (ITEM_BIND_ON_EQUIP and strfind(textLeftText, ITEM_BIND_ON_EQUIP, 1, true)) or
				(ITEM_BIND_ON_USE and strfind(textLeftText, ITEM_BIND_ON_USE, 1, true)) then
					info.boe = 1
				end
				if (ITEM_SOULBOUND and strfind(textLeftText, ITEM_SOULBOUND, 1, true)) or
				(ITEM_BIND_ON_PICKUP and strfind(textLeftText, ITEM_BIND_ON_PICKUP, 1, true)) or
				(ITEM_BIND_TO_ACCOUNT and strfind(textLeftText, ITEM_BIND_TO_ACCOUNT, 1, true)) or
				(ITEM_BIND_TO_BNETACCOUNT and strfind(textLeftText, ITEM_BIND_TO_BNETACCOUNT, 1, true)) or
				(ITEM_BIND_QUEST and strfind(textLeftText, ITEM_BIND_QUEST, 1, true)) then
					info.bop = 1
				end
			end
			if (i==numLines) and
			(not info.bop) and
			(not info.soulbound) then
				info.boe = 1
			end
			if textLeftText == ITEM_UNIQUE or textLeftText == ITEM_UNIQUE_EQUIPPABLE then
				info.unique = 1
			elseif strfind(textLeftText, ITEM_UNIQUE_EQUIPPABLE_SANITIZED_PATTERN) then
				local uniqueType, numEquippable = string.match(textLeftText, ITEM_UNIQUE_EQUIPPABLE_SANITIZED_PATTERN.."[：:]+ ?(%C-) ?[%(（]-(%d+)[%)）]-$")
				if uniqueType and numEquippable then
					info.uniqueType = uniqueType
					info.numEquippable = tonumber(numEquippable)
				end
				TyGearPrint("TyGear: uniqueType, numEquippable in \""..textLeftText.."\": \""..tostring(uniqueType).."\", "..tostring(numEquippable), 3)
			end
			local multiplier = 1.0
			if strfind(text, "chance to", 1, true) and not strfind(text, "improves", 1, true) then multiplier = multiplier/3.0 end
			if strfind(text, "use:", 1, true) then multiplier = multiplier/6.0 end
			-- don't count greyed out set bonus lines
			if r < 0.8 and g < 0.8 and b < 0.8 and strfind(text, "set:", 1, true) then multiplier = 0 end
			-- note: these proc checks may not be correct for all cases
			if strfind(text, "chance", 1, true) or strfind(text, "use:", 1, true) then
				if strfind(text, "deal damage", 1, true) then multiplier = multiplier * (TyGearCurrentWeighting.DamageProc or 0) end
				if strfind(text, "damage and healing", 1, true) then multiplier = multiplier * math.max((TyGearCurrentWeighting.HealingProc or 0), (TyGearCurrentWeighting.DamageProc or 0))
				elseif strfind(text, "healing spells", 1, true) then multiplier = multiplier * (TyGearCurrentWeighting.HealingProc or 0)
				elseif strfind(text, "damage spells", 1, true) then multiplier = multiplier * (TyGearCurrentWeighting.DamageSpellProc or 0)
				end
				if strfind(text, "melee and ranged", 1, true) then multiplier = multiplier * math.max((TyGearCurrentWeighting.MeleeProc or 0), (TyGearCurrentWeighting.RangedProc or 0))
				elseif strfind(text, "melee attacks", 1, true) then multiplier = multiplier * (TyGearCurrentWeighting.MeleeProc or 0)
				elseif strfind(text, "ranged attacks", 1, true) then multiplier = multiplier * (TyGearCurrentWeighting.RangedProc or 0)
				end
			end
			local value = tonumber(string.match(text, "-?[0-9]+%.?[0-9]*")) or 0
			if value then
				value = value * multiplier
			else
				value = 0
			end
			if value > 0
			and (
				strfind(text, " bag", 1, true) or
				strfind(text, " pouch", 1, true) or
				strfind(text, " pack", 1, true) or
				strfind(text, " sack", 1, true) or
				strfind(text, " satchel", 1, true) or
				strfind(text, " quiver", 1, true) or
				strfind(text, " ammo pouch", 1, true) or
				strfind(text, " tackle box", 1, true)
			) then
				info.numBagSlots = (info.numBagSlots or 0) + value
			end
			if value > 0
			and info.isAmmoBag
			and strfind(text, "ranged attack speed", 1, true) then
				info.ammoBagRangedAttackSpeed = (info.ammoBagRangedAttackSpeed or 0) + value
			end
			if strfind(text, "already known", 1, true) then
				info.alreadyKnown = 1
				info.unusable = 1
				info.reason = "(this item has been learned already)"
			end
			local isHealer = spec=="Holy" or spec=="Restoration" or spec=="Mistweaver" or spec=="Discipline"
			if L["strength"] and strfind(text, L["strength"], 1, true) then info.Strength = (info.Strength or 0) + value end
			if L["agility"] and strfind(text, L["agility"], 1, true) then info.Agility = (info.Agility or 0) + value end
			if L["intellect"] and strfind(text, L["intellect"], 1, true) then info.Intellect = (info.Intellect or 0) + value end
			if L["stamina"] and strfind(text, L["stamina"], 1, true) then info.Stamina = (info.Stamina or 0) + value end
			if L["spirit"] and strfind(text, L["spirit"], 1, true) then info.Spirit = (info.Spirit or 0) + value end
			if L["armor"] and strfind(text, L["armor"], 1, true) and not strfind(text, "lowers their armor", 1, true) and not strfind(text, "armor penetration", 1, true) then info.Armor = (info.Armor or 0) + value end
			TyGearReadAttackPowerLine(info, text, value, class)
			TyGearReadSchoolDamageLine(info, text, value, class, spec)
			if ((strfind(text, "spell power", 1, true) or strfind(text, "spell damage", 1, true)) or
				strfind(text, "damage and healing", 1, true) or
				(strfind(text, "frost spell damage", 1, true) or strfind(text, "damage done by frost spells and effects", 1, true)) and (spec=="Frost" or class=="MAGE" and spec=="None") or
				(strfind(text, "fire spell damage", 1, true) or strfind(text, "damage done by fire spells and effects", 1, true)) and (spec=="Fire" or class=="MAGE" and spec=="None") or
				(strfind(text, "arcane spell damage", 1, true) or strfind(text, "damage done by arcane spells and effects", 1, true)) and (spec=="Arcane" or class=="MAGE" and spec=="None") or
				(strfind(text, "shadow spell damage", 1, true) or strfind(text, "damage done by shadow spells and effects", 1, true)) and (class=="WARLOCK") or
				(strfind(text, "nature spell damage", 1, true) or strfind(text, "damage done by nature spells and effects", 1, true)) and (spec=="Balance" or class=="DRUID" and spec=="None") or
				(strfind(text, "healing", 1, true) and isHealer) or
				(strfind(text, "increases healing done", 1, true) and isHealer)) then info.SpellPower = (info.SpellPower or 0) + value
			elseif IS_WOW_FOREVER and strfind(text, "healing", 1, true) then
				-- on WoW Forever, bonus healing also grants spell damage at one third of its value
				info.SpellPower = (info.SpellPower or 0) + (value / 3)
			end
			if IS_WOW_FOREVER then
				-- WoW Forever combines melee, ranged and spell critical strike on gear
				if strfind(text, "critical strike", 1, true) then info.Crit = (info.Crit or 0) + value end
			elseif TOC_VERSION_CURRENT < TOC_VERSION_WOTLK then
				if strfind(text, "critical strike with spells by", 1, true) or strfind(text, "spell critical strike", 1, true) or strfind(text, "spell critical rating", 1, true) then info.SpellCrit = (info.SpellCrit or 0) + value end
				if strfind(text, "critical strike by", 1, true) then info.Crit = (info.Crit or 0) + value end
				if strfind(text, "hit with spells by", 1, true) or strfind(text, "spell hit rating by", 1, true) then info.SpellHit = (info.SpellHit or 0) + value end
				if strfind(text, "critical strike by", 1, true) then info.Crit = (info.Crit or 0) + value end
			else
				if strfind(text, "critical strike", 1, true) then info.Crit = (info.Crit or 0) + value end
			end
			if TOC_VERSION_CURRENT < TOC_VERSION_WOD then
				if strfind(text, "hit by", 1, true) or strfind(text, "improves hit rating by", 1, true) or strfind(text, "your hit rating by", 1, true)
				or (IS_WOW_FOREVER and strfind(text, "hit rating", 1, true)) then
					info.Hit = (info.Hit or 0) + value
				end
			end
			if IS_WOW_FOREVER then
				if strfind(text, "expertise", 1, true) then info.Expertise = (info.Expertise or 0) + value end
				if strfind(text, "armor penetration", 1, true) then info.ArmorPenetration = (info.ArmorPenetration or 0) + value end
				if strfind(text, "spell penetration", 1, true) then info.SpellPenetration = (info.SpellPenetration or 0) + value end
			end
			if strfind(text, "haste", 1, true) then info.Haste = (info.Haste or 0) + value end
			if strfind(text, "mana per 5", 1, true) or strfind(text, "mana every 5", 1, true) then info.Mp5 = (info.Mp5 or 0) + value end
			if strfind(text, "meta socket", 1, true) then info.MetaSockets = info.MetaSockets + 1 end
			if strfind(text, "red socket", 1, true) then info.RedSockets = info.RedSockets + 1 end
			if strfind(text, "yellow socket", 1, true) then info.YellowSockets = info.YellowSockets + 1 end
			if strfind(text, "blue socket", 1, true) then info.BlueSockets = info.BlueSockets + 1 end
			if strfind(text, "dodge", 1, true) then info.Dodge = (info.Dodge or 0) + value end
			if strfind(text, "parry", 1, true) then info.Parry = (info.Parry or 0) + value end
			if L["block"] and strfind(text, L["block"], 1, true) then info.Block = (info.Block or 0) + value end
			if strfind(text, "defense", 1, true) then info.Defense = (info.Defense or 0) + value end
			if strfind(text, "mastery", 1, true) then info.Mastery = (info.Mastery or 0) + value end
			if strfind(text, "multistrike", 1, true) then info.Multistrike = (info.Multistrike or 0) + value end
			if strfind(text, "versatility", 1, true) then info.Versatility = (info.Versatility or 0) + value end
			if strfind(text, "experience gained", 1, true) then info.ExperienceGained = (info.ExperienceGained or 0) + value end
			-- Base weapon damage/speed are not in GetItemStats; parse from tooltip lines.
			TyGearParseWeaponTooltipLine(info, text)
			--check for being a pattern or the like
			if strfind(text, "pattern:", 1, true) then info.unusable = 1 end
			if strfind(text, "plans:", 1, true) then info.unusable = 1 end

			--check for red text on the left
			if (not isInItemSetSection) and ((g==0 or r/g>3) and (b==0 or r/b>3) and math.abs(b-g)<0.1 and r>0.5 and textLeftText) then --this is red text
				local leftLower = strlower(textLeftText)
				-- An untrained weapon skill the class can still learn is not a hard reject.
				-- Level-requirement red text is not generic found-red-text; equip is gated later
				-- via item min level / requiredLevel vs UnitLevel. Other red text still blocks.
				if TyGearLineIsLearnableWeaponSkillRequirement(info, leftLower) then
					info.missingWeaponSkill = 1
				elseif TyGearLineIsLevelRequirement(leftLower) then
					local req = tonumber(value) or TyGearLevelRequirementFromLine(leftLower)
					if req and req > 0 then
						info.requiredLevel = req
						-- Near-level gear still flags Within5levels for roll/upgrade helpers.
						if (not info.unusable) and req - UnitLevel("player") <= 5 then
							info.Within5levels = 1
						end
					end
				else
					--if Within5levels was already set but we found another red text, clear it, because we really can't use this
					if info.Within5levels then info.Within5levels = nil end
					info.reason = "(found red text: \""..((textLeftText:len() > 25) and ((textLeftText):sub(1,20).."[...]") or textLeftText).."\")"
					info.unusable = 1
				end
			end

			--check for red text on the right side (textRight/textRightText already resolved above)
			if textRight then
				local rr, rg, rb
				if textRight.GetTextColor then
					rr, rg, rb = textRight:GetTextColor()
				elseif tooltipData and tooltipData.lines and tooltipData.lines[i].rightColor then
					rr, rg, rb = tooltipData.lines[i].rightColor:GetRGB()
				end
				if rr and rg and rb
				and (not isInItemSetSection)
				and ((rg==0 or rr/rg>3) and (rb==0 or rr/rb>3) and math.abs(rb-rg)<0.1 and rr>0.5 and textRightText) then --this is red text
					local rightLower = strlower(textRightText)
					if TyGearLineIsLearnableWeaponSkillRequirement(info, rightLower) then
						info.missingWeaponSkill = 1
					elseif TyGearLineIsLevelRequirement(rightLower) then
						local req = TyGearLevelRequirementFromLine(rightLower)
						if req and req > 0 then
							info.requiredLevel = req
						end
					else
						info.reason = "(found red text: \""..textRightText.."\")"
						info.unusable = 1
					end
				end
			end
			end -- non-secret tooltip line
		end
	end

	TyGearFinishOwnedBindFlags(info)

	-- Base armor / shield block / primary stats from the item API when tooltip lines omitted them.
	-- Weapon DPS may appear here; min/max damage and swing speed still require the tooltip.
	TyGearApplyItemStatsFromAPI(info)
	TyGearPreferRangedAttackPowerOverDuplicate(info)
	TyGearNormalizeWeaponDamageStats(info)
	if info.flbRead then
		local raw = info.flbRaw
		info.flbRaw = nil
		TyGearFLBBuildItemStats(info, raw)
	end
	if (not info.isFishingEquipment) and TyGearItemStatsGrantFishing(info) then
		info.isFishingEquipment = 1
	end
	if (not info.professionSkillBonus) and TyGearItemStatsGrantProfessionSkill(info) then
		info.professionSkillBonus = 1
	end
	-- Tooltip may be empty while GetItemStats already has armor/block (common for shields on Forever).
	if info.unusable and (
		info.reason == "(this item's tooltip is not yet available)"
		or info.reason == "(item data is restricted right now)"
	) and TyGearItemHasMeasurableStats(info) then
		info.unusable = nil
		info.reason = nil
	end
	-- Only mark restricted when every useful line was secret and GetItemStats found nothing.
	if sawSecretTooltipLine and (not TyGearItemHasMeasurableStats(info)) and (not info.unusable) then
		info.unusable = 1
		info.reason = "(item data is restricted right now)"
		if TyGearIsItemIgnored(info) then
			info.ignored = 1
			info.usable = nil
			info.reason = "("..L["ignored"]..")"
		end
	end

	if info.RedSockets == 0 then info.RedSockets = nil end
	if info.YellowSockets == 0 then info.YellowSockets = nil end
	if info.BlueSockets == 0 then info.BlueSockets = nil end
	if info.MetaSockets == 0 then info.MetaSockets = nil end

	if info.isWeaponOrOffHand then
		if info.invType == Enum.InventoryType.IndexWeaponmainhandType then
			if ((weapons == "dagger")
			or (weapons == "dagger and any"))
			and info.subclassID ~= Enum.ItemWeaponSubclass.Dagger then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." needs a dagger main hand)"
			-- 2h specs may still equip a better 1H (MH score vs virtual 2H tabard slot).
			elseif (weapons == "2hDW" and CanDualWield() and IsPlayerSpell(46917)) or
			((TOC_VERSION_CURRENT >= TOC_VERSION_MOP)
			and weapons == "ranged") then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." needs a two-handed weapon)"
			end
		elseif info.invType == Enum.InventoryType.IndexShieldType then
			-- 2h specs may still put a shield in an empty OH when using a 1H.
			if (weapons ~= "weapon and shield") and (weapons ~= "any") and (weapons ~= "2h") then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." should not use a shield)"
			end
		elseif info.invType == Enum.InventoryType.Index2HweaponType then
			if weapons == "weapon and shield" then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." needs a weapon and shield)"
			elseif weapons == "dual wield" and CanDualWield() and (not IsPlayerSpell(46917)) then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." should dual wield one-handers)"
			elseif weapons == "2hDW" and CanDualWield() and IsPlayerSpell(46917) then
				if info.subclassID == Enum.ItemWeaponSubclass.Staff then
					info.unusable = 1
					info.reason = "(Titan's Grip doesn't work with a staff)"
				elseif info.subclassID == Enum.ItemWeaponSubclass.Polearm and TOC_VERSION_CURRENT < TOC_VERSION_MOP then
					info.unusable = 1
					info.reason = "(Titan's Grip doesn't work with a polearm)"
				end
			elseif ((TOC_VERSION_CURRENT >= TOC_VERSION_MOP)
			and weapons == "ranged") then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." should use a ranged weapon)"
			end
		elseif info.invType == Enum.InventoryType.IndexHoldableType
		or TyGearIsHoldableOffHand(info) then
			-- Dual wield and dagger specs can hold an orb. A weapon still wins on score.
			-- Shield and ranged prefs keep that slot.
			if TyGearHoldableOffHandBlockedByWeapons() then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." needs the off-hand for a weapon or shield)"
			end
		elseif info.invType == Enum.InventoryType.IndexWeaponoffhandType then
			if weapons == "2h"
			or ((TOC_VERSION_CURRENT >= TOC_VERSION_MOP)
			and weapons == "ranged") then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." needs a two-handed weapon)"
			elseif weapons == "dagger"
			and info.subclassID ~= Enum.ItemWeaponSubclass.Dagger then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." needs a dagger in the off-hand)"
			elseif weapons == "weapon and shield"
			and ((info.classID ~= Enum.ItemClass.Armor)
			or (info.subclassID ~= Enum.ItemArmorSubclass.Shield)) then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." needs a shield in the off-hand)"
			elseif weapons == "dual wield"
			and CanDualWield()
			and (not IsPlayerSpell(46917))
			and (info.classID == Enum.ItemClass.Armor)
			and (info.subclassID == Enum.ItemArmorSubclass.Shield) then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." should dual wield and not use a shield)"
			end
		elseif info.invType == Enum.InventoryType.IndexWeaponType then
			-- 2h specs may still equip a better 1H into MH; score vs tabard decides.
			if ((TOC_VERSION_CURRENT >= TOC_VERSION_MOP)
			and (weapons == "ranged")) then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." should use a two-handed weapon)"
			elseif (weapons == "2hDW" and CanDualWield() and IsPlayerSpell(46917)) then
				info.unusable = 1
				info.reason =  "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." should dual wield two-handers)"
			elseif (weapons == "dagger"
			and info.subclassID ~= Enum.ItemWeaponSubclass.Dagger) then
				info.unusable = 1
				info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." needs a dagger in each hand)"
			end
		elseif (TOC_VERSION_CURRENT >= TOC_VERSION_MOP)
		and (info.invType == Enum.InventoryType.IndexRangedType)
		and	(weapons ~= "ranged"
		and info.subclassID ~= Enum.ItemWeaponSubclass.Wand) then
			info.unusable = 1
			info.reason = "("..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass).." should not use a ranged 2h weapon)"
		end
	end

	-- Missing a weapon skill the class can still learn: keep the score, allow the loot roll,
	-- and leave the item unusable so a bag scan does not try to equip it. Another red
	-- requirement or a spec weapon mismatch already set unusable and blocks the roll.
	if info.missingWeaponSkill and not info.unusable then
		info.rollDespiteMissingWeaponSkill = 1
		info.unusable = 1
		info.reason = "(weapon skill not learned yet)"
	end

	-- Below required level: same pattern — roll/score OK, auto-equip waits for UnitLevel.
	TyGearApplyBelowRequiredLevelEquipGate(info)

	info.equipped = not not inventoryID

	-- Class-incompatible Forever weapons return earlier without a score. Learnable weapons that
	-- currently can't be equipped (untrained skill, level, and so on) still show a score here.
	if info.isGear and not info.classCannotUseWeapon then
		info.shouldShowScoreInTooltip = 1
	end
	if (not info.unusable) and info.isGear then
		info.usable = 1
	elseif not info.isGear then
		info.unusable = 1
		info.reason = "(item can't be equipped. info.invType = '".. tostring(info.invType) .."')"
	end

	--A reagent bag's only valid slot is the reagent bag slot, even if an earlier pass treated it as a normal bag.
	TyGearAssignReagentBagSlots(info)

	--WoW Forever gear whose tooltip has an effect and no scored stat is ignored.
	--Gear that also has a stat TyGear can score is kept and evaluated on that stat.
	local tooltipWasUnreadable = info.reason == "(this item's tooltip is not yet available)" or info.reason == "(item data is restricted right now)"
	if IS_WOW_FOREVER and info.isGear and info.classID ~= Enum.ItemClass.Container and info.sawEquipEffect
	and not TyGearItemHasMeasurableStats(info) and not tooltipWasUnreadable then
		info.unmeasurableOnly = 1
		TyGearRememberUnmeasurableGear(info)
	end

	-- Cache complete parses before ignore/locked-slot flags (those are re-applied per read).
	TyGearCacheStoreItemInfo(info)
	-- True ignore-list / unmeasurable items stay fully out of evaluation.
	-- Keep-list items remain usable so they can fill empty slots (something > nothing).
	TyGearApplyIgnoreAndProtectedFlags(info)

	return info
end

function TyGearGetPawnScales()
	TyGearPawnScales = {
		{
			["label"] = "Visible",
			["subLabels"] = {}
		},
		{
			["label"] = "Hidden",
			["subLabels"] = {}
		}
	}
	TyGearPawnScalesFromPawn = PawnGetAllScalesEx()
	for _, v in ipairs(TyGearPawnScalesFromPawn) do
		if v["IsVisible"] then
			table.insert(TyGearPawnScales[1]["subLabels"], v["LocalizedName"] or v["Name"])
		else
			table.insert(TyGearPawnScales[2]["subLabels"], v["LocalizedName"] or v["Name"])
		end
	end
	return TyGearPawnScales
end

function TyGearGetPawnScaleName(scaleNameToFind)
	local cacheKey = tostring(scaleNameToFind or "").."|"..tostring(TyGearDB.OverridePawnScale and TyGearDB.PawnScale or "").."|"..tostring(TyGearCharDB.Override and TyGearCharDB.OverrideSpec or "")
	if (not scaleNameToFind) and TyGearPawnScaleCacheKey == cacheKey and TyGearCachedPawnScaleName then
		return TyGearCachedPawnScaleName, TyGearCachedPawnScaleLocalizedName
	end
	local realLocalizedClass, realClass, realSpec, realClassID = TyGearDetectClassAndSpec()
	local overrideLocalizedClass, overrideClass, overrideSpec, overrideClassID = TyGearGetClassAndSpec()
	local function cacheAndReturn(name, localized)
		if not scaleNameToFind then
			TyGearPawnScaleCacheKey = cacheKey
			TyGearCachedPawnScaleName = name
			TyGearCachedPawnScaleLocalizedName = localized
		end
		return name, localized
	end

	-- Try to find the selected Pawn scale
	if TyGearDB.OverridePawnScale and TyGearDB.PawnScale then
		if not TyGearPawnScales then TyGearGetPawnScales() end
		scaleNameToFind = scaleNameToFind or TyGearDB.PawnScale
		for trueScaleName, scale in pairs(PawnCommon.Scales) do
			if ((scaleNameToFind == trueScaleName)
			or (scale.LocalizedName
			and (scaleNameToFind == scale.LocalizedName)))
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(trueScaleName, scale.LocalizedName)
			end
		end
	end

	if TyGearCharDB.Override then

		-- Try to find a visible scale with name matching the full TyGearCharDB.OverrideSpec string (example: "Paladin: Protection")
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if PawnIsScaleVisible(scaleName)
			and TyGearCharDB.OverrideSpec
			and TyGearCharDB.OverrideSpec == scaleName
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

		-- Try to find a visible scale with localized name matching the full TyGearCharDB.OverrideSpec string (example: "Paladin: Protection")
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if PawnIsScaleVisible(scaleName)
			and TyGearCharDB.OverrideSpec
			and TyGearCharDB.OverrideSpec == scale.LocalizedName
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

		-- Try to find a visible scale with class ID matching the override class ID and override spec name found in the localized scale name (example: "Protection")
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if PawnIsScaleVisible(scaleName)
			and TyGearCharDB.OverrideSpec
			and overrideClassID == scale.ClassID
			and scale.LocalizedName
			and string.find(scale.LocalizedName, overrideSpec)
			and scale.Values and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

		-- Try to find a visible scale matching just the override spec name (example: "Protection")
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if PawnIsScaleVisible(scaleName)
			and overrideSpec == scaleName
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

		-- Try to find a visible scale with name matching just the override localized class name (example: "Paladin")
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if PawnIsScaleVisible(scaleName)
			and overrideLocalizedClass == scaleName
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

		-- Try to find any scale matching the full TyGearCharDB.OverrideSpec string (example: "Paladin: Protection")
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if TyGearCharDB.OverrideSpec
			and TyGearCharDB.OverrideSpec == scaleName
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

		-- Try to find any scale with localized name matching the full TyGearCharDB.OverrideSpec string (example: "Paladin: Protection")
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if TyGearCharDB.OverrideSpec
			and TyGearCharDB.OverrideSpec == scale.LocalizedName
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

		-- Try to find any scale with class ID matching the override class ID and name containing the override spec name (example: "Protection")
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if scale.ClassID == overrideClassID
			and string.find(scaleName, overrideSpec)
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

		-- Try to find any scale with name containing just the override spec name (example: "Protection")
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if string.find(scaleName, overrideSpec)
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

		-- Try to find any scale with class ID matching override class ID
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if overrideClassID == scale.ClassID
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

		-- Try to find any scale with name containing just the override localized class name (example: "Paladin")
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if string.find(scaleName, overrideLocalizedClass)
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

		-- Try to find any scale with name containing just the override class name (example: "PALADIN")
		for scaleName, scale in pairs(PawnCommon.Scales) do
			if string.find(scaleName, overrideClass)
			and scale.Values
			and next(scale.Values) then
				return cacheAndReturn(scaleName, scale.LocalizedName)
			end
		end

	end

	local realClassAndSpec = realLocalizedClass..": "..realSpec

	-- Try to find a visible scale matching the real class and spec string (example: "Warrior: Arms")
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if PawnIsScaleVisible(scaleName)
		and realClassAndSpec == scaleName
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Try to find a visible scale matching the real localized class and spec string (example: "Warrior: Arms")
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if PawnIsScaleVisible(scaleName)
		and realClassAndSpec == scale.LocalizedName
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Try to find a visible scale with matching real class ID and with localized name containing the real spec name (example: "Arms")
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if PawnIsScaleVisible(scaleName)
		and scale.ClassID == realClassID
		and scale.LocalizedName
		and string.find(scale.LocalizedName, realSpec)
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Try to find a visible scale matching just the real spec name (example: "Arms")
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if PawnIsScaleVisible(scaleName)
		and realSpec == scaleName
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Try to find a visible scale matching just the real class name (example: "Warrior")
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if PawnIsScaleVisible(scaleName)
		and realLocalizedClass == scaleName
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Try to find any scale matching the real class and spec string (example: "Warrior: Arms")
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if realClassAndSpec == scaleName
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Try to find any scale matching the real localized class and spec string (example: "Warrior: Arms")
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if realClassAndSpec == scale.LocalizedName
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Try to find any scale matching just the real spec name (example: "Arms")
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if realSpec == scaleName
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Try to find any scale matching just the real localized class name (example: "Warrior")
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if realLocalizedClass == scaleName
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Try to find the matching class with the matching real spec in the localized scale name
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if scale.ClassID == realClassID
		and scale.LocalizedName
		and string.find(scale.LocalizedName, realSpec)
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Try to find the matching class with the matching real spec in the scale name
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if scale.ClassID == realClassID
		and string.find(scaleName, realSpec)
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Try to find the matching real class
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if scale.ClassID == realClassID
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Use the first visible
	for scaleName, scale in pairs(PawnCommon.Scales) do
		if PawnIsScaleVisible(scaleName)
		and scale.Values
		and next(scale.Values) then
			return cacheAndReturn(scaleName, scale.LocalizedName)
		end
	end

	-- Just use the first one that has values
	for ScaleName, Scale in pairs(PawnCommon.Scales) do
		if Scale.Values and next(Scale.Values) then
			return cacheAndReturn(ScaleName, Scale.LocalizedName)
		end
	end
end

function TyGearGetWeaponType(itemClassID, itemSubClassID)
	--ask WoW what type of weapon it is
	if (itemClassID == Enum.ItemClass.Weapon) or ((itemClassID == Enum.ItemClass.Armor) and (itemSubClassID == Enum.ItemArmorSubclass.Shield)) then
		return itemSubClassID
	end
end

-- Stats TyGear's own scorer sums as weight * item value.
TyGearScoredStats = {
	"Strength",
	"Agility",
	"Stamina",
	"Intellect",
	"Spirit",
	"Armor",
	"Dodge",
	"Parry",
	"Block",
	"Defense",
	"SpellPower",
	"ArcaneDamage",
	"FireDamage",
	"FrostDamage",
	"HolyDamage",
	"NatureDamage",
	"ShadowDamage",
	"SpellPenetration",
	"Haste",
	"Mp5",
	"AttackPower",
	"ArmorPenetration",
	"Crit",
	"SpellCrit",
	"Hit",
	"SpellHit",
	"Expertise",
	"RedSockets",
	"YellowSockets",
	"BlueSockets",
	"MetaSockets",
	"Mastery",
	"Multistrike",
	"Versatility",
}

-- breakdown: optional list that receives each contribution. It skips the score cache.
function TyGearDetermineItemScore(info, gearSlot, breakdown)
	if info.empty then return 0 end
	local UnitLevel = UnitLevel
	local UnitClassBase = UnitClassBase
	-- Slot matters for dual-wield OH swing EP; TABARD (virtual 2H) uses MH weights.
	local scoreSlot = gearSlot
	if scoreSlot == INVSLOT_TABARD then
		scoreSlot = INVSLOT_MAINHAND
	end
	local cacheKey = info.link or info.guid or info.id
	if cacheKey and scoreSlot and info.classID == Enum.ItemClass.Weapon then
		cacheKey = string.format("%s:%s", tostring(cacheKey), tostring(scoreSlot))
	end
	if breakdown then
		cacheKey = nil
	elseif cacheKey and TyGearScoreCache[cacheKey] ~= nil then
		return TyGearScoreCache[cacheKey]
	end
	local score
	if info.classID == Enum.ItemClass.Container then
		-- Bags are scored by how many slots they add. Dedicated reagent bags and Forever
		-- profession/soul bags (reagent-slot fillers) use the real slot count so a Mining Pack
		-- shows as 4, not 0.00. Other specialized bags only beat an empty normal bag slot.
		if info.subclassID == 0
		or info.isReagentBag
		or TyGearIsReagentBag(info)
		or TyGearUsesReagentBagSlot(info) then
			score = info.numBagSlots or 0
		else
			score = (info.numBagSlots or 0) * E -- specialized bags suck, so consider them only better than nothing
		end
		if breakdown then
			local slots = info.numBagSlots or 0
			TyGearAddScorePart(breakdown, "BagSlots", slots, slots > 0 and score / slots or 0, score)
		end
	elseif info.isAmmoBag and info.numBagSlots and (UnitClassBase("player") == "HUNTER") then
		score = info.numBagSlots + (info.ammoBagRangedAttackSpeed and info.ammoBagRangedAttackSpeed or 0)
		if breakdown then
			TyGearAddScorePart(breakdown, "BagSlots", info.numBagSlots, 1)
			TyGearAddScorePart(breakdown, "AmmoBagSpeed", info.ammoBagRangedAttackSpeed or 0, 1)
		end
	elseif TyGearUsingPawn() then
		local pawnItemData = PawnGetItemData(info.link)
		if pawnItemData then
			score = PawnGetSingleValueFromItem(pawnItemData, TyGearGetPawnScaleName()) or 0
			if breakdown then TyGearAddPawnScoreParts(breakdown, pawnItemData, score) end
			if score < 0 then
				if breakdown then TyGearAddScorePart(breakdown, "scoreFloor", nil, nil, -score) end
				score = 0
			end
			if score == 0 then score = E end
		end
	end

	if score == nil then
		-- This error trap sucks, but execution can reach here with no TyGearCurrentWeighting and I don't know how
		if (not TyGearCurrentWeighting) then
			TyGearSetStatWeights()
			if (not TyGearCurrentWeighting) then
				if cacheKey then TyGearScoreCache[cacheKey] = 0 end
				return 0
			end
		end

		-- Green/white stats from GetItemStats + tooltip. Weapon swing EP is separate (base damage/speed).
		local w = TyGearCurrentWeighting
		if w.flb then
			score = TyGearFLBScoreItem(w.flb, info, scoreSlot, breakdown)
		else
		score = 0
		local stats = TyGearScoredStats
		for i = 1, #stats do
			local key = stats[i]
			local value = info[key]
			-- Personal mode stores school damage on its own fields. Spell Power must not
			-- also include the school amount the legacy parser folded in for this spec.
			if key == "SpellPower" and value and info.SchoolSpellPower
			and (TyGearCurrentWeightSource == TyGearStatWeightSystemPersonal
				or (TyGearGetStatWeightSystem and TyGearGetStatWeightSystem() == TyGearStatWeightSystemPersonal)) then
				value = value - info.SchoolSpellPower
				if value < 0 then value = 0 end
			end
			if value then
				local weight = w[key] or 0
				score = score + weight * value
				if breakdown then TyGearAddScorePart(breakdown, key, value, weight) end
			end
		end
		local rangedWeight = TyGearRangedAttackPowerWeight()
		score = score + rangedWeight * (info.RangedAttackPower or 0)
		if breakdown and info.RangedAttackPower then
			TyGearAddScorePart(breakdown, "RangedAttackPower", info.RangedAttackPower, rangedWeight)
		end
		if UnitLevel("player") < maxPlayerLevel and not (IsXPUserDisabled and IsXPUserDisabled()) then
			score = score + (w.ExperienceGained or 0) * (info.ExperienceGained or 0)
			if breakdown and info.ExperienceGained then
				TyGearAddScorePart(breakdown, "ExperienceGained", info.ExperienceGained, w.ExperienceGained or 0)
			end
		end

		if w.weapon then
			score = score + TyGearGetWeaponSwingEP(info, scoreSlot, breakdown)
		else
			score = score
				+ (w.DPS or 0) * (info.DPS or 0)
				+ (w.Damage or 0) * (info.Damage or 0)
			if breakdown then
				if info.DPS then TyGearAddScorePart(breakdown, "DPS", info.DPS, w.DPS or 0) end
				if info.Damage then TyGearAddScorePart(breakdown, "Damage", info.Damage, w.Damage or 0) end
			end
		end
		end

		-- Gear is never worth a negative score (speed penalties and negative weights included).
		if score < 0 then
			if breakdown then TyGearAddScorePart(breakdown, "scoreFloor", nil, nil, -score) end
			score = 0
		end
		if score == 0 then
			score = E
		end
	end

	if cacheKey then
		TyGearScoreCache[cacheKey] = score or 0
	end
	return score or 0
end

-- Score breakdown for the optional tooltip debug lines. Only built when that option is on.
TyGearScorePartLabels = {
	str = "Strength", agi = "Agility", sta = "Stamina", int = "Intellect", spi = "Spirit",
	atkpwr = "Attack Power", rgdatkpwr = "Ranged Attack Power", feratkpwr = "Feral Attack Power",
	splpwr = "Spell Power", spldmg = "Spell Damage", splheal = "Healing",
	arcsplpwr = "Arcane Damage", firsplpwr = "Fire Damage", frosplpwr = "Frost Damage",
	holsplpwr = "Holy Damage", natsplpwr = "Nature Damage", shasplpwr = "Shadow Damage",
	splpen = "Spell Penetration", defrtng = "Defense", block = "Block Value",
	armor = "Armor", armorbonus = "Bonus Armor", manargn = "Mana per 5", healthrgn = "Health per 5",
	critPct = "Crit %", physCritPct = "Weapon Crit %", spellCritPct = "Spell Crit %", rangedCritPct = "Ranged Crit %",
	hitPct = "Hit %", rhitPct = "Ranged Hit %", expPct = "Expertise %", hastePct = "Haste %",
	meleeSpeedPct = "Attack Speed %", dodgePct = "Dodge %", parryPct = "Parry %", blockPct = "Block %",
	wpndmg = "Flat Weapon Damage", dps = "Weapon DPS", ohDps = "Off-hand DPS", rangedDps = "Ranged DPS",
	speed = "Speed (0.1s vs ref)", ohSpeed = "Off-hand Speed (0.1s vs ref)", rangedSpeed = "Ranged Speed (0.1s vs ref)",
	speedCurve = "Speed curve (s vs ref)", ohSpeedCurve = "Off-hand Speed curve (s vs ref)",
	rangedSpeedCurve = "Ranged Speed curve (s vs ref)",
	weaponType = "Weapon type", weaponFloor = "Weapon floor", scoreFloor = "Score floor",
	WeaponDPS = "Weapon DPS", OffHandDPS = "Off-hand DPS", RangedDPS = "Ranged DPS", WandDPS = "Wand DPS",
	WeaponSpeed = "Weapon Speed (s vs ref)", WeaponDamageBonus = "Weapon Damage Bonus",
	WeaponDamageBonusOffHand = "Weapon Damage Bonus (off-hand)", RangedAttackPower = "Ranged Attack Power",
	BagSlots = "Bag Slots", AmmoBagSpeed = "Ammo Bag Speed", PawnOther = "Other Pawn adjustments",
}

function TyGearAddScorePart(breakdown, key, value, weight, points)
	if points == nil then points = (value or 0) * (weight or 0) end
	if points == 0 and (value or 0) == 0 then return end
	breakdown[#breakdown + 1] = { key = key, value = value, weight = weight, points = points }
end

function TyGearAddPawnScoreParts(breakdown, item, total)
	local scaleName = TyGearGetPawnScaleName()
	local scale = PawnCommon and PawnCommon.Scales and PawnCommon.Scales[scaleName]
	local values = scale and scale.Values
	local sum = 0
	if type(values) == "table" and type(item.Stats) == "table" then
		for stat, quantity in pairs(item.Stats) do
			local weight = values[stat]
			if type(quantity) == "number" and type(weight) == "number" and weight > (PawnIgnoreStatValue or -1000000)
			and not string.find(stat, "Socket", 1, true) then
				if values.SpeedBaseline and string.find(stat, "Speed$") then
					quantity = quantity - values.SpeedBaseline
				end
				TyGearAddScorePart(breakdown, stat, quantity, weight)
				sum = sum + quantity * weight
			end
		end
	end
	if math.abs(total - sum) > 0.0001 then
		TyGearAddScorePart(breakdown, "PawnOther", nil, nil, total - sum)
	end
end

function TyGearScorePartLabel(key)
	local label = TyGearScorePartLabels[key]
	if label then return label end
	for _, field in ipairs(TyGearPersonalStatFields) do
		if field.key == key then return TyGearPersonalStatLabel(field) end
	end
	return key
end

function TyGearFormatScorePartNumber(value)
	local text = string.format("%.3f", value)
	text = string.gsub(string.gsub(text, "0+$", ""), "%.$", "")
	if text == "-0" then return "0" end
	return text
end

function TyGearGetScoreBreakdown(info, gearSlot)
	local parts = {}
	local total = TyGearDetermineItemScore(info, gearSlot, parts)
	table.sort(parts, function(a, b)
		if a.points ~= b.points then return a.points > b.points end
		return a.key < b.key
	end)
	local _, class, spec = TyGearGetClassAndSpec()
	local source = TyGearGetWeightSourceLabel()
	local w = TyGearCurrentWeighting
	if w and w.flb and w.flb.spec then
		spec = tostring(spec).." ("..w.flb.spec..")"
	end
	return { source = source, spec = spec or "None", class = class, total = total, parts = parts }
end

function TyGearAddScoreBreakdownTooltip(tooltip, info, gearSlot)
	local breakdown = TyGearGetScoreBreakdown(info, gearSlot)
	local fmt = TyGearFormatScorePartNumber
	tooltip:AddDoubleLine("TyGear breakdown:", breakdown.source.." / "..breakdown.spec, 1, 0.82, 0, 1, 1, 1)
	for i = 1, #breakdown.parts do
		local part = breakdown.parts[i]
		local text
		if part.value ~= nil and part.weight ~= nil then
			text = fmt(part.value).." x "..fmt(part.weight).." = "..fmt(part.points)
		elseif part.value ~= nil then
			text = fmt(part.value).." = "..fmt(part.points)
		else
			text = fmt(part.points)
		end
		local shade = part.points == 0 and 0.5 or 0.85
		tooltip:AddDoubleLine("  "..TyGearScorePartLabel(part.key), text, shade, shade, shade, shade, shade, shade)
	end
	tooltip:AddDoubleLine("  Total", fmt(breakdown.total), 1, 0.82, 0, 1, 1, 1)
end

function TyGearInventoryItemIs(itemID, slot)
	if not itemID or not slot or not GetInventoryItemID then return false end
	local id = GetInventoryItemID("player", slot)
	if not id or (issecretvalue and issecretvalue(id)) then return false end
	return id == itemID
end

-- Item ids in the bag slots before an equip attempt. false means the slot was read and empty.
-- A second copy of the same bag already worn in a normal slot must not look like the one we just moved.
function TyGearSnapshotEquippedBags()
	local snap = {}
	local function take(slot)
		if not slot or snap[slot] ~= nil or not GetInventoryItemID then return end
		local id = GetInventoryItemID("player", slot)
		if issecretvalue and issecretvalue(id) then return end
		snap[slot] = id or false
	end
	local first = TyGearFirstEquippableBagSlot
	if type(first) == "number" then
		for id = first, first + 3 do
			take(id)
		end
	end
	-- Classic bag ids are 20-23. Current clients use 31-34. Record both so a bag that lands in the other range is visible.
	for id = 20, 23 do
		take(id)
	end
	for id = 31, 34 do
		take(id)
	end
	for _, id in ipairs(TyGearEquippableBagSlots) do
		take(id)
	end
	for _, id in ipairs(TyGearReagentBagSlotCandidates()) do
		take(id)
	end
	take(TyGearReagentBagSlot)
	return snap
end

function TyGearBagSlotNewlyHolds(itemID, slot, before)
	if not TyGearInventoryItemIs(itemID, slot) then return false end
	if not before then return true end
	return before[slot] ~= itemID
end

-- Where a reagent bag just landed when PutItemInBag was given the wrong id.
function TyGearFindRegularBagSlotHolding(itemID, before)
	if not itemID then return nil end
	local first = TyGearFirstEquippableBagSlot
	if type(first) == "number" then
		for id = first, first + 3 do
			if id ~= TyGearReagentBagSlot and TyGearBagSlotNewlyHolds(itemID, id, before) then
				return id
			end
		end
	end
	for _, id in ipairs(TyGearEquippableBagSlots) do
		if id ~= TyGearReagentBagSlot and TyGearBagSlotNewlyHolds(itemID, id, before) then
			return id
		end
	end
	for id = 20, 23 do
		if id ~= TyGearReagentBagSlot and TyGearBagSlotNewlyHolds(itemID, id, before) then
			return id
		end
	end
	for id = 31, 34 do
		if id ~= TyGearReagentBagSlot and TyGearBagSlotNewlyHolds(itemID, id, before) then
			return id
		end
	end
end

function TyGearReagentTriedSuffix(tried)
	if type(tried) ~= "table" then return "" end
	local ids = {}
	for id in pairs(tried) do
		if type(id) == "number" then
			table.insert(ids, id)
		end
	end
	if not ids[1] then return "" end
	table.sort(ids)
	local parts = {}
	for i, id in ipairs(ids) do
		parts[i] = tostring(id)
	end
	return " Tried inventory slot "..table.concat(parts, ", ").."."
end

-- Put the cursor item into the reagent bag slot. A wrong id equips it in a normal bag; pick that back up and try the next id.
-- Returns true (landed), "pending" (cursor empty, slot not updated yet), or false (still on the cursor, or back on the cursor).
function TyGearTryPutReagentBag(info, tried, before)
	if not info or not PutItemInBag then return false end
	tried = tried or {}
	local function cursorHasItem()
		return CursorHasItem and CursorHasItem()
	end
	local function cursorStillHoldsBag()
		if not cursorHasItem() then return false end
		if not GetCursorInfo then return true end
		local cursorType, cursorID = GetCursorInfo()
		if issecretvalue and (issecretvalue(cursorType) or issecretvalue(cursorID)) then
			return true
		end
		if cursorType == "item" then
			return cursorID == info.id
		end
		return true
	end
	-- PutItemInBag(35) is the reagent bag slot on WoW Forever. Try it before any other id,
	-- and do not pick the bag back up when the cursor no longer holds it.
	local provenID = 35
	if not tried[provenID] and cursorHasItem() then
		tried[provenID] = true
		PutItemInBag(provenID)
		if TyGearInventoryItemIs(info.id, provenID) or not cursorStillHoldsBag() then
			TyGearAdoptReagentBagSlot(provenID)
			return true
		end
	end
	if IS_WOW_FOREVER then
		return false
	end
	local function reagentSlotHolding()
		for _, id in ipairs(TyGearReagentBagSlotCandidates()) do
			-- A normal bag slot is not a successful reagent equip, even if a bad id just put the bag there.
			if not TyGearSlotIsKnownNormalBag(id) and TyGearBagSlotNewlyHolds(info.id, id, before) then
				return id
			end
		end
	end
	local function accept(id)
		TyGearAdoptReagentBagSlot(id)
		return true
	end
	local function pullOutOfRegularSlot()
		local wrong = TyGearFindRegularBagSlotHolding(info.id, before)
		if wrong and PickupInventoryItem then
			PickupInventoryItem(wrong)
			return true
		end
		return false
	end
	-- nil means keep trying. true means the bag is in a reagent-slot id. "pending" means the cursor is empty and the slot has not updated yet.
	local function afterPut(id)
		local holding = reagentSlotHolding()
		if holding then
			return accept(holding)
		end
		if pullOutOfRegularSlot() then
			return nil
		end
		if not cursorHasItem() then
			return "pending", id
		end
	end

	local button = TyGearReagentBagButton
	if button and button.PutItemInBag then
		local id = TyGearButtonPutID(button)
		if id and not tried[id] and cursorHasItem() then
			tried[id] = true
			pcall(button.PutItemInBag, button)
			local result, pendingID = afterPut(id)
			if result ~= nil then
				return result, pendingID
			end
		end
	end

	local pendingID
	for _, id in ipairs(TyGearReagentBagSlotCandidates()) do
		if not tried[id] then
			if not cursorHasItem() then
				local holding = reagentSlotHolding()
				if holding then return accept(holding) end
				return false
			end
			tried[id] = true
			PutItemInBag(id)
			local result, pending = afterPut(id)
			if result == true then return true end
			if result == "pending" then
				pendingID = pending
				break
			end
		end
	end
	local holding = reagentSlotHolding()
	if holding then return accept(holding) end
	if pendingID then
		return "pending", pendingID
	end
	return false
end

-- Equipping one bag shifts bag contents; re-find the item by id before the next pickup.
function TyGearFindBagItemLocation(itemID, preferredBag, preferredSlot)
	itemID = tonumber(itemID)
	if not itemID or not GetContainerItemID then return end
	if preferredBag and preferredSlot and GetContainerItemID(preferredBag, preferredSlot) == itemID then
		return preferredBag, preferredSlot
	end
	for bag = 0, TyGearGetLastBagToScan() do
		for slot = 1, (GetContainerNumSlots(bag) or 0) do
			if GetContainerItemID(bag, slot) == itemID then
				return bag, slot
			end
		end
	end
end

function TyGearRefreshActionBagLocation(curAction)
	if not curAction or not curAction.info or not curAction.info.id then return end
	local bag, slot = TyGearFindBagItemLocation(curAction.info.id, curAction.container, curAction.slot)
	if bag and slot then
		curAction.container = bag
		curAction.slot = slot
		return true
	end
end

function TyGearReturnCursorItem(curAction)
	if not (CursorHasItem and CursorHasItem()) and curAction and curAction.info then
		local wrong = TyGearFindRegularBagSlotHolding(curAction.info.id, curAction.bagSnapshot)
		if wrong then
			PickupInventoryItem(wrong)
		end
	end
	if not (CursorHasItem and CursorHasItem()) then return end
	if curAction and curAction.container and curAction.slot and not TyGearGetContainerItemInfo(curAction.container, curAction.slot) then
		PickupContainerItem(curAction.container, curAction.slot)
		if not (CursorHasItem and CursorHasItem()) then return end
	end
	if curAction and curAction.reagentSourceSlot and PutItemInBag and not (curAction.info and TyGearIsReagentBag(curAction.info)) then
		PutItemInBag(curAction.reagentSourceSlot)
		if not (CursorHasItem and CursorHasItem()) then return end
	end
	TyGearStashCursorItem()
end

-- EquipCursorItem leaves the displaced item on the cursor. Clear it before the next pickup
-- so a multi-slot upgrade can run in one frame instead of cascading across ticks.
function TyGearClearCursorBeforeEquip()
	if CursorHasItem and CursorHasItem() then
		TyGearStashCursorItem()
	end
end

-- One bag/inventory → slot swap for batch equips. Returns true when the place call landed.
function TyGearStartEquipPiece(spec)
	if not spec or not spec.info or not spec.replaceSlot then return false end
	if spec.skipped then return false end
	if TyGearSlotHeldForFishing(spec.replaceSlot) then return false end
	if not TyGearMayAutoEquipWithoutBlockedBind(spec.info) then
		spec.skipped = 1
		spec.skipReason = "binding"
		return false
	end
	TyGearClearCursorBeforeEquip()
	if spec.fromEquippedSlot then
		local sourceSlot = spec.fromEquippedSlot
		local wantedID = spec.info.id
		if wantedID and GetInventoryItemID and GetInventoryItemID("player", sourceSlot) ~= wantedID then
			local foundSlot
			local isWeaponHandMove = (sourceSlot == INVSLOT_MAINHAND or sourceSlot == INVSLOT_OFFHAND
				or spec.replaceSlot == INVSLOT_MAINHAND or spec.replaceSlot == INVSLOT_OFFHAND)
			if isWeaponHandMove then
				local opposite = TyGearGetOppositeHandSlot(sourceSlot) or TyGearGetOppositeHandSlot(spec.replaceSlot)
				if opposite and GetInventoryItemID("player", opposite) == wantedID then
					foundSlot = opposite
				else
					for _, slot in ipairs(WEAPON_HAND_SLOTS) do
						if GetInventoryItemID("player", slot) == wantedID then
							foundSlot = slot
							break
						end
					end
				end
			end
			if foundSlot then sourceSlot = foundSlot end
		end
		spec.reagentSourceSlot = sourceSlot
		PickupInventoryItem(sourceSlot)
		local landed = TyGearEquipActionBag(spec, TyGearEnsureEquipPutBackSource(spec))
		TyGearClearCursorBeforeEquip()
		if landed then
			spec.fromEquippedSlot = nil
			return true
		end
		return false
	end
	if ((not spec.container) or (not spec.slot))
	and spec.info and (spec.info.itemLocation or (spec.info.item and spec.info.item.GetItemLocation and spec.info.item:HasItemLocation())) then
		local itemLocation = spec.info.itemLocation or spec.info.item:GetItemLocation()
		spec.container, spec.slot = itemLocation:GetBagAndSlot()
	end
	TyGearRefreshActionBagLocation(spec)
	if (not spec.container) or (not spec.slot) then return false end
	-- Bag replacing the bag it sits in: move it to another bag first (same-frame).
	if TyGearGetContainerForEquippedBagSlot(spec.replaceSlot)
	and spec.container == TyGearGetContainerForEquippedBagSlot(spec.replaceSlot) then
		local destBag, destSlot
		for b = 0, NUM_BAG_SLOTS do
			if b ~= spec.container then
				local freeSlots, bagType = GetContainerNumFreeSlots(b)
				if bagType == 0 and freeSlots > 0 then
					for s = 1, (GetContainerNumSlots(b) or 0) do
						if not TyGearGetContainerItemInfo(b, s) then
							destBag, destSlot = b, s
							break
						end
					end
					if destBag then break end
				end
			end
		end
		if not destBag then return false end
		PickupContainerItem(spec.container, spec.slot)
		PickupContainerItem(destBag, destSlot)
		spec.container, spec.slot = destBag, destSlot
	end
	PickupContainerItem(spec.container, spec.slot)
	local landed = TyGearEquipActionBag(spec, TyGearEnsureEquipPutBackBag(spec))
	TyGearClearCursorBeforeEquip()
	return landed and true or false
end

function TyGearEquipPieceIsWorn(spec)
	if not spec or not spec.info or not spec.replaceSlot then return false end
	if not GetInventoryItemID then return false end
	if GetInventoryItemID("player", spec.replaceSlot) ~= spec.info.id then return false end
	if spec.reagentEquip and TyGearSlotIsKnownNormalBag(spec.replaceSlot) then return false end
	return true
end

-- Apply every non-weapon piece in one call so the character pane does not cascade slot-by-slot.
function TyGearStartEquipBatchPieces(batch)
	if not batch or not batch.pieces then return end
	-- Re-filter in case a soulbind cell flipped off, or a piece was marked bind-blocked
	-- after EQUIP_BIND_* refused confirmation.
	local kept = TyGearSelectAutoEquipBatchPieces(batch.pieces)
	batch.pieces = kept
	local started = 0
	for _, spec in ipairs(batch.pieces) do
		if spec.skipped then
			-- left out on purpose
		elseif (not spec.started) and (not TyGearEquipPieceIsWorn(spec)) then
			if TyGearStartEquipPiece(spec) then
				spec.started = 1
				started = started + 1
			else
				spec.attempts = (spec.attempts or 0) + 1
			end
		elseif TyGearEquipPieceIsWorn(spec) then
			spec.started = 1
		end
	end
	TyGearClearCursorBeforeEquip()
	return started
end

function TyGearEquipBatchPieceIsSettled(spec)
	if not spec then return true end
	if spec.skipped then return true end
	if TyGearEquipPieceIsWorn(spec) then return true end
	-- Give up on pieces that failed repeatedly so the rest can finish.
	return (spec.attempts or 0) >= 3
end

function TyGearEquipBatchAllWorn(batch)
	if not batch then return false end
	if batch.pieces then
		for _, spec in ipairs(batch.pieces) do
			if not TyGearEquipBatchPieceIsSettled(spec) then
				return false
			end
		end
	end
	if batch.weapon then
		local weapon = batch.weapon
		if not TyGearEquipBatchPieceIsSettled(weapon) then return false end
		if weapon.pairOffHand and not TyGearEquipBatchPieceIsSettled(weapon.pairOffHand) then return false end
	end
	return true
end

-- Start MH/OH (or a single hand / 2H) as part of an equipbatch. Same cursor rules as a solo equip.
function TyGearStartBatchWeapon(weapon)
	if not weapon or not weapon.info or not weapon.replaceSlot then return false end
	if weapon.skipped then return false end
	if not TyGearMayAutoEquipWithoutBlockedBind(weapon.info) then
		weapon.skipped = 1
		weapon.skipReason = "binding"
		return false
	end
	if TyGearSlotHeldForFishing(weapon.replaceSlot) then return false end
	if weapon.pairOffHand then
		if weapon.pairOffHand.skipped
		or (weapon.pairOffHand.info and not TyGearMayAutoEquipWithoutBlockedBind(weapon.pairOffHand.info)) then
			weapon.pairOffHand.skipped = 1
			weapon.pairOffHand.skipReason = "binding"
			weapon.pairOffHand = nil
		elseif TyGearSlotHeldForFishing(weapon.pairOffHand.replaceSlot) then
			return false
		end
	end
	TyGearClearCursorBeforeEquip()
	if weapon.pairOffHand then
		local mhSpec, ohSpec = weapon, weapon.pairOffHand
		local mhFromOh = mhSpec.fromEquippedSlot == INVSLOT_OFFHAND
		local ohFromMh = ohSpec.fromEquippedSlot == INVSLOT_MAINHAND
		local landed
		if mhFromOh and not ohFromMh then
			landed = TyGearEquipWeaponHandSpec(mhSpec)
			if landed then landed = TyGearEquipWeaponHandSpec(ohSpec) end
		elseif ohFromMh and not mhFromOh then
			landed = TyGearEquipWeaponHandSpec(ohSpec)
			if landed then landed = TyGearEquipWeaponHandSpec(mhSpec) end
		else
			landed = TyGearEquipWeaponHandSpec(mhSpec)
			if landed then
				if ohFromMh and CursorHasItem and CursorHasItem() then
					TyGearPlaceCursorItem(INVSLOT_OFFHAND, ohSpec.info)
				else
					landed = TyGearEquipWeaponHandSpec(ohSpec)
				end
			end
		end
		TyGearClearCursorBeforeEquip()
		if landed then
			mhSpec.fromEquippedSlot = nil
			ohSpec.fromEquippedSlot = nil
			weapon.started = 1
			return true
		end
		weapon.attempts = (weapon.attempts or 0) + 1
		return false
	end
	if TyGearStartEquipPiece(weapon) then
		weapon.started = 1
		return true
	end
	weapon.attempts = (weapon.attempts or 0) + 1
	return false
end

function TyGearFormatEquipBatchMessage(batch)
	local names = {}
	if batch.pieces then
		for _, spec in ipairs(batch.pieces) do
			if spec.info and not spec.skipped then
				names[#names + 1] = spec.info.link or spec.info.name
			end
		end
	end
	if batch.weapon and batch.weapon.info and not batch.weapon.skipped then
		names[#names + 1] = batch.weapon.info.link or batch.weapon.info.name
		if batch.weapon.pairOffHand and batch.weapon.pairOffHand.info and not batch.weapon.pairOffHand.skipped then
			names[#names + 1] = batch.weapon.pairOffHand.info.link or batch.weapon.pairOffHand.info.name
		end
	end
	if #names == 0 then return end
	return "TyGear: Equipping "..table.concat(names, ", ").."."
end

function TyGearSpecMatchesBindItem(spec, itemID, link)
	if not spec or not spec.info then return false end
	if itemID and spec.info.id == itemID then return true end
	if link and spec.info.link == link then return true end
	return false
end

function TyGearMarkSpecBindSkipped(spec, rarity, boe, bop)
	if not spec then return end
	spec.skipped = 1
	spec.skipReason = "binding"
	spec.started = nil
	-- Remember the live bind flags from the confirm dialog so a later re-filter
	-- still treats this piece as blocked even if the bag parse missed tradeable/BoP.
	if spec.info then
		if rarity ~= nil then spec.info.rarity = rarity end
		if boe then spec.info.boe = 1 end
		if bop then
			spec.info.bop = 1
			-- A bind-on-equip confirm for a BoP cell means this is not safe to treat as
			-- already-soulbound untradeable; mark tradeable so the exception does not
			-- pull it back into the batch.
			if not spec.info.soulbound then
				spec.info.tradeable = 1
			elseif not boe then
				spec.info.tradeable = 1
			end
		end
	end
end

-- When EQUIP_BIND_* is refused, drop matching pieces from the active equipbatch so the
-- rest of the batch (greens, other allowed upgrades) can still finish.
-- Returns true when at least one TyGear equip matched (addon owns this pending bind).
function TyGearSkipEquipBatchPiecesNeedingBind(itemID, link, rarity, boe, bop)
	if not TyGearActionQueue then return false end
	local matched = false
	for _, action in ipairs(TyGearActionQueue) do
		if action and action.t and action.action == "equipbatch" then
			if action.pieces then
				local kept = {}
				for _, spec in ipairs(action.pieces) do
					if TyGearSpecMatchesBindItem(spec, itemID, link) then
						matched = true
						TyGearMarkSpecBindSkipped(spec, rarity, boe, bop)
					else
						kept[#kept + 1] = spec
					end
				end
				action.pieces = kept
			end
			if action.weapon and TyGearSpecMatchesBindItem(action.weapon, itemID, link) then
				matched = true
				TyGearMarkSpecBindSkipped(action.weapon, rarity, boe, bop)
				action.weapon = nil
			elseif action.weapon and action.weapon.pairOffHand
			and TyGearSpecMatchesBindItem(action.weapon.pairOffHand, itemID, link) then
				matched = true
				TyGearMarkSpecBindSkipped(action.weapon.pairOffHand, rarity, boe, bop)
				action.weapon.pairOffHand = nil
			end
		elseif action and action.t and action.action == "equip" then
			if TyGearSpecMatchesBindItem(action, itemID, link) then
				matched = true
				TyGearMarkSpecBindSkipped(action, rarity, boe, bop)
				action.t = nil
			elseif action.pairOffHand and TyGearSpecMatchesBindItem(action.pairOffHand, itemID, link) then
				matched = true
				TyGearMarkSpecBindSkipped(action.pairOffHand, rarity, boe, bop)
				action.pairOffHand = nil
			end
		end
	end
	return matched
end

-- tygear-equip-bind-refuse:begin
-- Soulbind cell off: skip matching TyGear equips, but only cancel Blizzard's dialog when
-- TyGear owns the pending equip. Player-initiated binds keep the StaticPopup.
function TyGearHandleRefusedEquipBind(itemID, link, rarity, boe, bop, event)
	local matched = false
	if TyGearSkipEquipBatchPiecesNeedingBind then
		matched = TyGearSkipEquipBatchPiecesNeedingBind(itemID, link, rarity, boe, bop) and true or false
	end
	if matched and TyGearCancelPendingEquipBind then
		TyGearCancelPendingEquipBind(event)
	end
	return matched
end
-- tygear-equip-bind-refuse:end

-- Hide the equip-bind popup and clear a stuck cursor so later batch pieces can place.
function TyGearCancelPendingEquipBind(event)
	local which
	if event == "EQUIP_BIND_TRADEABLE_CONFIRM" then
		which = "EQUIP_BIND_TRADEABLE"
	elseif event == "EQUIP_BIND_REFUNDABLE_CONFIRM" then
		which = "EQUIP_BIND_REFUNDABLE"
	else
		which = "EQUIP_BIND"
	end
	if StaticPopup_Hide then
		pcall(StaticPopup_Hide, which)
		-- Some clients use the event name as the popup key.
		if event then pcall(StaticPopup_Hide, event) end
	end
	if TyGearClearCursorBeforeEquip then
		TyGearClearCursorBeforeEquip()
	elseif ClearCursor then
		pcall(ClearCursor)
	end
end

-- EquipCursorItem on a bag uses the first open regular bag slot.
-- PutItemInBag targets the bag slot itself. Reagent bags never use EquipCursorItem.
function TyGearPlaceCursorItem(slot, info)
	if slot and TyGearGetContainerForEquippedBagSlot(slot) and PutItemInBag then
		PutItemInBag(slot)
	elseif info and TyGearIsReagentBag(info) then
		return
	else
		EquipCursorItem(slot)
	end
end

-- Resolve where a weapon hand piece currently is (worn hand or bag).
function TyGearResolveWeaponEquipSource(spec)
	if not spec or not spec.info then return end
	local wantedID = spec.info.id
	if spec.fromEquippedSlot then
		local sourceSlot = spec.fromEquippedSlot
		if wantedID and GetInventoryItemID and GetInventoryItemID("player", sourceSlot) ~= wantedID then
			local opposite = TyGearGetOppositeHandSlot(sourceSlot)
				or TyGearGetOppositeHandSlot(spec.replaceSlot)
			if opposite and GetInventoryItemID("player", opposite) == wantedID then
				sourceSlot = opposite
			else
				for _, slot in ipairs(WEAPON_HAND_SLOTS) do
					if GetInventoryItemID("player", slot) == wantedID then
						sourceSlot = slot
						break
					end
				end
			end
		end
		return "inventory", sourceSlot
	end
	if ((not spec.container) or (not spec.slot))
	and spec.info
	and (spec.info.itemLocation or (spec.info.item and spec.info.item.GetItemLocation and spec.info.item:HasItemLocation())) then
		local itemLocation = spec.info.itemLocation or spec.info.item:GetItemLocation()
		spec.container, spec.slot = itemLocation:GetBagAndSlot()
	end
	TyGearRefreshActionBagLocation(spec)
	if spec.container and spec.slot then
		return "bag", spec.container, spec.slot
	end
end

-- Pick up one MH/OH piece and place it on replaceSlot. Used for single-hand and paired equips.
function TyGearEquipWeaponHandSpec(spec)
	if not spec or not spec.info or not spec.replaceSlot then return false end
	local kind, a, b = TyGearResolveWeaponEquipSource(spec)
	if kind == "inventory" then
		PickupInventoryItem(a)
		TyGearPlaceCursorItem(spec.replaceSlot, spec.info)
		return true
	elseif kind == "bag" then
		PickupContainerItem(a, b)
		TyGearPlaceCursorItem(spec.replaceSlot, spec.info)
		return true
	end
	return false
end

-- Stable put-back callbacks stored on the action (allocated once per equip, not per OnUpdate tick).
-- Globals (not locals) so earlier equip helpers in this file can call them.
function TyGearEnsureEquipPutBackReturn(curAction)
	if not curAction.putBackReturn then
		curAction.putBackReturn = function()
			TyGearReturnCursorItem(curAction)
		end
	end
	return curAction.putBackReturn
end

function TyGearEnsureEquipPutBackSource(curAction)
	if not curAction.putBackSource then
		curAction.putBackSource = function()
			local sourceSlot = curAction.reagentSourceSlot or curAction.fromEquippedSlot
			if sourceSlot == INVSLOT_MAINHAND or sourceSlot == INVSLOT_OFFHAND then
				EquipCursorItem(sourceSlot)
			else
				PutItemInBag(sourceSlot)
			end
		end
	end
	return curAction.putBackSource
end

function TyGearEnsureEquipPutBackBag(curAction)
	if not curAction.putBackBag then
		curAction.putBackBag = function()
			if curAction.container and curAction.slot then
				PickupContainerItem(curAction.container, curAction.slot)
			end
		end
	end
	return curAction.putBackBag
end

function TyGearEquipHandMatches(spec)
	return spec and spec.info and GetInventoryItemID("player", spec.replaceSlot) == spec.info.id
end

function TyGearFinishEquipAction(curAction, actionIndex)
	curAction.ensuringEquipped = nil
	local moreEquipsPending
	for j = 1, #TyGearActionQueue do
		if j ~= actionIndex then
			local other = TyGearActionQueue[j]
			if other.t and TyGearActionIsEquip(other) then
				moreEquipsPending = 1
				break
			end
		end
	end
	if not moreEquipsPending then
		TyGearUpdateEquippedItems()
		TyGearPlayUpgradeEquippedChime()
	end
	curAction.t = nil
	queueQueueRebuild = 1
end

function TyGearEquipActionBag(curAction, putBack)
	local info = curAction and curAction.info
	--Only the reagent slot uses the reagent button id. A reagent bag aimed at a normal slot uses that slot.
	if (curAction.reagentEquip or curAction.replaceSlot == TyGearReagentBagSlot) and info and (TyGearIsReagentBag(info) or TyGearUsesReagentBagSlot(info)) then
		curAction.reagentEquip = true
		TyGearRefreshReagentBagSlot()
		if not TyGearReagentBagSlot then
			if CursorHasItem and CursorHasItem() and putBack then
				putBack()
			end
			return false
		end
		curAction.reagentTried = curAction.reagentTried or {}
		curAction.bagSnapshot = curAction.bagSnapshot or TyGearSnapshotEquippedBags()
		local result, pendingID = TyGearTryPutReagentBag(info, curAction.reagentTried, curAction.bagSnapshot)
		if result == true then
			curAction.replaceSlot = TyGearReagentBagSlot
			return true
		end
		if result == "pending" then
			curAction.replaceSlot = pendingID or TyGearReagentBagSlot
			return true
		end
		if CursorHasItem and CursorHasItem() then
			if putBack then
				putBack()
			end
			if CursorHasItem and CursorHasItem() then
				TyGearReturnCursorItem(curAction)
			end
		end
		return false
	end
	TyGearPlaceCursorItem(curAction.replaceSlot, info)
	if not TyGearGetContainerForEquippedBagSlot(curAction.replaceSlot) then
		return true
	end
	return TyGearResolveBagCursor(info, putBack)
end

-- Put a displaced item into a bag. PutItemInBag would equip a bag, so this only fills empty slots.
function TyGearStashCursorItem()
	if not (CursorHasItem and CursorHasItem()) then return end
	if GetContainerNumFreeSlots(BACKPACK_CONTAINER) > 0 and PutItemInBackpack then
		PutItemInBackpack()
		if not (CursorHasItem and CursorHasItem()) then return end
	end
	for bag = 1, (NUM_BAG_SLOTS or 0) do
		if CursorHasItem and not CursorHasItem() then return end
		local freeSlots, bagType = GetContainerNumFreeSlots(bag)
		if bagType == 0 and freeSlots > 0 then
			for slot = 1, (GetContainerNumSlots(bag) or 0) do
				if not TyGearGetContainerItemInfo(bag, slot) then
					PickupContainerItem(bag, slot)
					return
				end
			end
		end
	end
end

-- true when the bag landed in replaceSlot. A cursor still holding that same item is put back by putBack.
function TyGearResolveBagCursor(info, putBack)
	if not (CursorHasItem and CursorHasItem()) then return true end
	local cursorType, cursorID = nil, nil
	if GetCursorInfo then
		cursorType, cursorID = GetCursorInfo()
	end
	if issecretvalue and (issecretvalue(cursorType) or issecretvalue(cursorID)) then
		TyGearStashCursorItem()
		return true
	end
	if cursorType == "item" and info and cursorID == info.id then
		if putBack then putBack() end
		return false
	end
	TyGearStashCursorItem()
	return true
end

function TyGearBagEquipSlotName(slot)
	if TyGearReagentBagSlot and slot == TyGearReagentBagSlot then
		return "reagent bag slot"
	end
	return "bag slot"
end

function TyGearGetAllBagsNumFreeSlots()
	local slotCount = 0
	for i = 0, NUM_BAG_SLOTS do
		local freeSlots, bagType = GetContainerNumFreeSlots(i)
		if (bagType == 0) then
			slotCount = slotCount + freeSlots
		end
	end
	return slotCount
end

function TyGearPutItemInEmptyBagSlot()
	if GetContainerNumFreeSlots(BACKPACK_CONTAINER) > 0 then PutItemInBackpack() end
	for i = 1, NUM_BAG_SLOTS do
		local freeSlots, bagType = GetContainerNumFreeSlots(i)
		if (bagType == 0 and freeSlots > 0) then
			PutItemInBag(CONTAINER_BAG_OFFSET+i)
		end
	end
end

function TyGearScan()
	TyGearSetStatWeights()
	if (not TyGearCurrentWeighting) then
		local localizedClass, class, spec = TyGearGetClassAndSpec()
		TyGearPrint("TyGear: No weighting set for "..RAID_CLASS_COLORS[class]:WrapTextInColorCode(spec.." "..localizedClass)..".", 0)
		return
	end
	TyGearPrint("TyGear: Scanning bags for upgrades.", 2)
	if (not TyGearConsiderAllItems()) then
		TyGearPrint("TyGear: Nothing better was found", 1)
	end
end

--[[ TyGearRecursivePrint(struct, [limit], [indent])   Recursively print arbitrary data.
	Set limit (default 100) to stanch infinite loops.
	Indents tables as [KEY] VALUE, nested tables as [KEY] [KEY]...[KEY] VALUE
	Set indent ("") to prefix each line:    Mytable [KEY] [KEY]...[KEY] VALUE
--]]
function TyGearRecursivePrint(s, l, i) -- recursive Print (structure, limit, indent)
	l = (l) or 100; i = i or ""	-- default item limit, indent string
	if (l<1) then print "ERROR: Item limit reached."; return l-1 end;
	local ts = type(s);
	if (ts ~= "table") then print (i,ts,s); return l-1 end
	print (i,ts);           -- print "table"
	for k,v in pairs(s) do  -- print "[KEY] VALUE"
		l = TyGearRecursivePrint(v, l, i.."["..tostring(k).."]");
		if (l < 0) then break end
	end
	return l
end

local function localDump(o)
	if type(o) == 'table' then
		local s = '{' .. string.char(10)
		for k,v in pairs(o) do
			if type(k) == 'string' then k = '"'..k..'"' end
			s = '  ' .. s .. '['..tostring(k)..'] = ' .. localDump(v) .. ',' .. string.char(10)
		end
		return s .. '}' .. string.char(10)
	else
		return tostring(o)
	end
end

function TyGearDump(o)
	TyGearPrint(localDump(o))
end

function TyGearGetTooltipScoreComparisonInfo(info, equipped)
	local lowestScoringValidGearSlot
	local lowestScoringValidGearInfo = info
	local equippedSetScore = 0
	for i=1,(info.numValidGearSlots or 0) do
		equippedSetScore = equippedSetScore + (TyGearEquippedItems[info.validGearSlots[i]].score or 0)
	end
	-- Candidate score is filled after the target slot is known (OH uses oh_dps).
	local lowestScoringValidGearSlotScore
	if info.is2hWeapon and (not (CanDualWield() and IsPlayerSpell(46917))) then
		local mainHandInfo, mainHandScore, offHandScore
		if TyGearEquippedItems and TyGearEquippedItems[INVSLOT_MAINHAND] and TyGearEquippedItems[INVSLOT_OFFHAND] then
			-- Prefer pretended 2H tabard slot when present
			if TyGearEquippedItems[INVSLOT_TABARD] and TyGearEquippedItems[INVSLOT_TABARD].info and not TyGearEquippedItems[INVSLOT_TABARD].info.empty then
				mainHandInfo = TyGearEquippedItems[INVSLOT_TABARD].info
				mainHandScore = TyGearEquippedItems[INVSLOT_TABARD].score or 0
				offHandScore = 0
			else
				mainHandInfo = TyGearEquippedItems[INVSLOT_MAINHAND].info
				mainHandScore = TyGearEquippedItems[INVSLOT_MAINHAND].score or 0
				offHandScore = TyGearEquippedItems[INVSLOT_OFFHAND].score or 0
			end
		else
			mainHandInfo = TyGearReadItemInfo(INVSLOT_MAINHAND)
			mainHandScore = TyGearDetermineItemScore(mainHandInfo, INVSLOT_MAINHAND)
			offHandScore = TyGearDetermineItemScore(TyGearReadItemInfo(INVSLOT_OFFHAND), INVSLOT_OFFHAND)
		end
		local oneHandedWeaponsScore = mainHandScore + offHandScore
		lowestScoringValidGearInfo = mainHandInfo
		lowestScoringValidGearSlot = INVSLOT_MAINHAND
		lowestScoringValidGearSlotScore = oneHandedWeaponsScore
		equippedSetScore = oneHandedWeaponsScore
	elseif info.is1hWeaponOrOffHand
	and TyGearIsTwoHandEquipped() then
		if TyGearEquippedItems and TyGearEquippedItems[INVSLOT_TABARD] and TyGearEquippedItems[INVSLOT_TABARD].info and not TyGearEquippedItems[INVSLOT_TABARD].info.empty then
			lowestScoringValidGearInfo = TyGearEquippedItems[INVSLOT_TABARD].info
			lowestScoringValidGearSlotScore = TyGearEquippedItems[INVSLOT_TABARD].score or 0
		elseif TyGearEquippedItems and TyGearEquippedItems[INVSLOT_MAINHAND] then
			lowestScoringValidGearInfo = TyGearEquippedItems[INVSLOT_MAINHAND].info
			lowestScoringValidGearSlotScore = TyGearEquippedItems[INVSLOT_MAINHAND].score or 0
		else
			lowestScoringValidGearInfo = TyGearReadItemInfo(INVSLOT_MAINHAND)
			lowestScoringValidGearSlotScore = TyGearDetermineItemScore(lowestScoringValidGearInfo, INVSLOT_MAINHAND)
		end
		lowestScoringValidGearSlot = INVSLOT_MAINHAND
		equippedSetScore = lowestScoringValidGearSlotScore
	else
		if info.validGearSlots then
			-- Same delta-based target as equipping: do not assume the lowest absolute
			-- equipped score is the right hand when MH/OH use different DPS weights.
			local targetSlot, _, currentScore, currentInfo = TyGearPickBestTargetGearSlot(info, TyGearEquippedItems, true)
			if targetSlot then
				lowestScoringValidGearSlot = targetSlot
				lowestScoringValidGearSlotScore = currentScore
				lowestScoringValidGearInfo = currentInfo
			else
				local firstOpenSlot
				for _, gearSlot in ipairs(info.validGearSlots) do
					if not TyGearIsGearSlotProtected(gearSlot) then
						firstOpenSlot = gearSlot
						break
					end
				end
				local firstValidGearSlot = firstOpenSlot or info.validGearSlots[1]
				lowestScoringValidGearSlot = firstValidGearSlot
				local equippedHere = TyGearEquippedItems[firstValidGearSlot]
				lowestScoringValidGearSlotScore = equippedHere and equippedHere.score
				lowestScoringValidGearInfo = equippedHere and equippedHere.info
			end
		end
		-- A Held In Off-hand with no preferred slot (shield or ranged) still compares
		-- against the item actually in the off-hand, not against an empty 0.
		if (not lowestScoringValidGearSlot) and TyGearIsHoldableOffHand(info) then
			local equippedHere = TyGearEquippedItems and TyGearEquippedItems[INVSLOT_OFFHAND]
			lowestScoringValidGearSlot = INVSLOT_OFFHAND
			if equippedHere and equippedHere.info and not equippedHere.info.empty then
				lowestScoringValidGearSlotScore = equippedHere.score or 0
				lowestScoringValidGearInfo = equippedHere.info
			else
				lowestScoringValidGearSlotScore = 0
				lowestScoringValidGearInfo = equippedHere and equippedHere.info
			end
		end
	end
	return lowestScoringValidGearInfo, lowestScoringValidGearSlotScore, lowestScoringValidGearSlot, equippedSetScore
end

function TyGearGetOppositeHandSlot(invSlot)
	if (invSlot ~= INVSLOT_MAINHAND) and (invSlot ~= INVSLOT_OFFHAND) then return end
	return (invSlot == INVSLOT_MAINHAND and INVSLOT_OFFHAND or INVSLOT_MAINHAND)
end

function TyGearIsGearPairEquippableTogether(a, b)
	if (not a) or (not b) or a.empty or b.empty then return 1 end
	if (not a.validGearSlots)
	or (not b.validGearSlots)
	or (a.guid == b.guid)
	or ((a.id == b.id)
	and ((GetItemCount(a.id, true) < 2)
	or (a.unique)))
	or (a.uniqueType and (a.uniqueType == b.uniqueType) and (a.numEquippable < 2) and (b.numEquippable < 2))
	or (a.ammoBagRangedAttackSpeed and b.ammoBagRangedAttackSpeed)
	or ((a.is1hWeaponOrOffHand and b.is1hWeaponOrOffHand)
	and (
		((weapons == "dagger and any")
		and (a.subclassID ~= Enum.ItemWeaponSubclass.Dagger)
		and (b.subclassID ~= Enum.ItemWeaponSubclass.Dagger))
		or ((weapons == "weapon and shield")
		and (a.subclassID ~= Enum.ItemArmorSubclass.Shield)
		and (b.subclassID ~= Enum.ItemArmorSubclass.Shield))
	)) then
		-- TyGearPrint("AG: "..a.link.." ("..(a.guid or "missing guid")..") and "..b.link.." ("..(b.guid or "missing guid")..") are not equippable together", 3)
		return
	end
	for _, firstSlot in pairs(a.validGearSlots) do
		for _, secondSlot in pairs(b.validGearSlots) do
			if (firstSlot ~= secondSlot)
			and (not (((firstSlot == INVSLOT_MAINHAND)
			or (firstSlot == INVSLOT_OFFHAND))
			and (secondSlot == INVSLOT_TABARD)))
			and (not ((firstSlot == INVSLOT_TABARD)
			and ((secondSlot == INVSLOT_MAINHAND)
			or (secondSlot == INVSLOT_OFFHAND))))
			then
				-- TyGearPrint("AG: "..a.link.." ("..(a.guid or "missing guid")..") and "..b.link.." ("..(b.guid or "missing guid")..") are equippable together", 3)
				return 1
			end
		end
	end
end

function TyGearGetBestSetItems(info)
	-- Never trigger a full bag scan from tooltip hover; fall back to equipped scores
	local bestSource = TyGearBestItems or TyGearEquippedItems
	if not bestSource then
		return {}, 0, nil, 0
	end
	local setSlots = TyGearGetSetSlots(info)
	if not setSlots then
		return {}, 0, nil, 0
	end
	-- Choose the slot this item would take by max score improvement (same as equipping).
	-- Pairing is everything else in the set.
	local replaceSlot, _, replaceScore
	local thisIsABestItem
	if info.validGearSlots then
		replaceSlot, _, replaceScore = TyGearPickBestTargetGearSlot(info, bestSource, true)
	end
	if not replaceSlot then
		-- Fall back for items without validGearSlots or when every slot is protected.
		replaceScore = 0
		for _, slot in ipairs(info.validGearSlots or setSlots) do
			local slotBest = bestSource[slot]
			local empty = (not slotBest) or (not slotBest.info) or slotBest.info.empty
			local score = empty and 0 or (slotBest.score or 0)
			if empty then
				replaceSlot = slot
				replaceScore = 0
				break
			elseif (not replaceSlot) or score < replaceScore then
				replaceSlot = slot
				replaceScore = score
			end
		end
	end
	for _, slot in ipairs(setSlots) do
		local slotBest = bestSource[slot]
		local bestInfo = slotBest and slotBest.info
		if bestInfo and (
			(bestInfo.link and info.link and bestInfo.link == info.link)
			or (info.guid and bestInfo.guid and bestInfo.guid == info.guid)
		) then
			thisIsABestItem = 1
			break
		end
	end
	local bestSet = {}
	local bestSetScore = 0
	for _, slot in ipairs(setSlots) do
		if slot ~= replaceSlot then
			local slotBest = bestSource[slot]
			if slotBest and slotBest.info and (not slotBest.info.empty)
			and TyGearIsGearPairEquippableTogether(info, slotBest.info) then
				table.insert(bestSet, slotBest)
				bestSetScore = bestSetScore + (slotBest.score or 0)
			end
		end
	end
	return bestSet, bestSetScore, thisIsABestItem, replaceScore or 0
end

function TyGearGUIDFromItemButton(focus)
	if type(focus) ~= "table" or not focus.GetObjectType then return end
	local typeOk, objectType = pcall(focus.GetObjectType, focus)
	if (not typeOk) or objectType ~= "Button" or not Item then return end

	if focus.GetBagID and focus.GetID then
		local bagOk, bag = pcall(focus.GetBagID, focus)
		local slotOk, slot = pcall(focus.GetID, focus)
		if bagOk and slotOk then
			local item = TyGearCreateFromBagAndSlot(bag, slot)
			if item and item.IsItemEmpty and not item:IsItemEmpty() and item.GetItemGUID then
				return item:GetItemGUID()
			end
		end
	end

	local focusParent = focus.GetParent and focus:GetParent()
	if not focusParent then return end
	local focusParentName = focusParent.GetName and focusParent:GetName()
	if not focusParentName then return end
	local buttonName = focus.GetName and focus:GetName()
	local paperDoll = focusParentName:match("PaperDoll")
		or (type(buttonName) == "string" and buttonName:match("Slot") and (buttonName:match("PaperDoll") or buttonName:match("Character")))
	if paperDoll then
		local slotOk, slot = pcall(focus.GetID, focus)
		if not slotOk then return end
		local item = TyGearCreateFromEquipmentSlot(slot)
		if (not item) or (not item.IsItemEmpty) or item:IsItemEmpty() then return end
		return item:GetItemGUID()
	elseif (
		focusParentName:match("Inv") or
		focusParentName:match("Bag") or
		focusParentName:match("Container")
	) then
		local parentOk, parentID = pcall(focusParent.GetID, focusParent)
		local slotOk, slot = pcall(focus.GetID, focus)
		if not parentOk or not slotOk then return end
		local item = TyGearCreateFromBagAndSlot(parentID, slot)
		if (not item) or (not item.IsItemEmpty) or item:IsItemEmpty() then return end
		return item:GetItemGUID()
	end
end

function TyGearDetectHoveredItemGUID()
	local guid = TyGearGUIDFromItemButton(GetMouseFocus())
	if guid then return guid end
	return TyGearGUIDFromItemButton(TyGearGamepadFocusedButton and TyGearGamepadFocusedButton())
end

function TyGearGetEquippedSlotFromItemGUID(guid)
	-- Quest-log item tooltips run before the first gear scan, when this table is still nil.
	if (not guid) or (not TyGearEquippedItems) then return end
	for slot,item in pairs(TyGearEquippedItems) do
		-- 2H weapons live on the virtual tabard slot after SyncTwoHandTabardSlot; MH.equipped
		-- is cleared. Match GUID on any non-empty worn parse, including that tabard copy.
		if item.info and (not item.info.empty) and item.info.guid == guid then
			if item.equipped or slot == INVSLOT_TABARD then
				return slot
			end
		end
	end
end

-- ShoppingTooltip / hyperlink parses often have no GUID. Match worn gear by link,
-- including the virtual 2H tabard slot. Do not match bare item id (bag duplicates).
function TyGearGetEquippedSlotFromItemIdentity(guid, link)
	if guid then
		local slot = TyGearGetEquippedSlotFromItemGUID(guid)
		if slot then return slot end
	end
	if (not TyGearEquippedItems) or (not link) then return end
	for slot, item in pairs(TyGearEquippedItems) do
		local worn = item and item.info
		if worn and (not worn.empty) and worn.link == link and (item.equipped or slot == INVSLOT_TABARD) then
			return slot
		end
	end
end

-- Tooltip is for the item already worn in that slot (character panel, or equivalent).
-- Prefer an equipped-slot result; fall back to GameTooltip:IsEquippedItem and GUID/link match.
function TyGearIsTooltipViewingEquippedItem(equippedSlot, guid, info, tooltip)
	if equippedSlot then
		return equippedSlot
	end
	if tooltip and tooltip.IsEquippedItem and tooltip:IsEquippedItem(tooltip) then
		return true
	end
	return TyGearGetEquippedSlotFromItemIdentity(
		guid or (info and info.guid),
		info and info.link
	)
end

-- Do not print the (equipped) comparison line when the tooltip target is that same item.
function TyGearShouldShowEquippedTooltipScoreLine(viewingEquippedItem, shouldShowComparisonLine, shouldShowBestSet)
	if viewingEquippedItem then
		return false
	end
	return shouldShowComparisonLine or shouldShowBestSet
end

-- Self-equipped tooltips always use "(this)"; bag/loot comparisons keep today's labels.
function TyGearGetTooltipScoreThisLabel(viewingEquippedItem, shouldShowComparisonLine, shouldShowBestSet, numValidGearSlots)
	if viewingEquippedItem then
		return " (this)"
	end
	if not shouldShowComparisonLine and not shouldShowBestSet then
		return ""
	end
	if shouldShowBestSet then
		return " (this and best "..((numValidGearSlots or 0) > 2 and "set" or "pairing")..")"
	end
	return " (this)"
end

-- One "Spec: value +x%" line instead of equipped/this pairs.
-- Same tooltip view for every WeightMode / ScoreMode (MythicSim, Pawn, FLB, Personal).
function TyGearUsesSpecPercentTooltipFormat()
	return true
end

-- Rings and trinkets (two equal non-weapon slots). Not 1H dual-wield.
function TyGearIsRingOrTrinketTooltipItem(info)
	if not info or info.is1hWeaponOrOffHand or info.is2hWeapon then
		return false
	end
	local n = info.numValidGearSlots or 0
	if n < 2 or not info.validGearSlots then
		return false
	end
	local slot = info.validGearSlots[1]
	return slot == INVSLOT_FINGER1 or slot == INVSLOT_FINGER2
		or slot == INVSLOT_TRINKET1 or slot == INVSLOT_TRINKET2
end

-- Worse (lower score) of the two equipped ring/trinket pieces; empty counts as 0.
function TyGearGetWorseEquippedDualSlotScore(info)
	local worst
	for i = 1, (info and info.numValidGearSlots) or 0 do
		local slot = info.validGearSlots[i]
		local equippedHere = TyGearEquippedItems and TyGearEquippedItems[slot]
		local score = 0
		if equippedHere and equippedHere.info and not equippedHere.info.empty then
			score = equippedHere.score or 0
		end
		if worst == nil or score < worst then
			worst = score
		end
	end
	return worst or 0
end

-- Comparison baseline for Spec: value +x% lines.
-- Rings/trinkets: worse equipped piece. 1H and other slots: replacement target score
-- (1H vs worn 2H uses that 2H score from TyGearGetTooltipScoreComparisonInfo).
function TyGearGetSpecPercentTooltipCompareAgainst(info, lowestScoringEquippedItemScore)
	if TyGearIsRingOrTrinketTooltipItem(info) then
		return TyGearGetWorseEquippedDualSlotScore(info)
	end
	return lowestScoringEquippedItemScore or 0
end

-- Round percent like Forever Leveling BiS (nearest int; half away via ceil/floor).
function TyGearRoundTooltipPercent(pct)
	if pct < 0 then
		return math.ceil(pct - 0.5)
	end
	return math.floor(pct + 0.5)
end

-- Right-hand text for Spec: value +x%. Delta uses green/red color codes when showDelta.
-- Empty baseline (0) with a positive score omits the percent (fills an empty slot).
function TyGearFormatSpecPercentTooltipValue(thisScore, compareAgainst, showDelta)
	local valueText = tostring(thisScore or 0)
	if not showDelta then
		return valueText, nil
	end
	local this = thisScore or 0
	local base = compareAgainst or 0
	local delta = this - base
	local green = GREEN_FONT_COLOR_CODE or "|cff00ff00"
	local red = RED_FONT_COLOR_CODE or "|cffff0000"
	local close = FONT_COLOR_CODE_CLOSE or "|r"
	if base <= 0 then
		if delta > 0 then
			return valueText, green
		elseif delta < 0 then
			return valueText, red
		end
		return valueText, nil
	end
	local pct = TyGearRoundTooltipPercent(delta / base * 100)
	local sign = (pct >= 0) and "+" or ""
	local deltaText = sign..tostring(pct).."%"
	if pct > 0 then
		return valueText.." "..green..deltaText..close, green
	elseif pct < 0 then
		return valueText.." "..red..deltaText..close, red
	end
	return valueText.." "..deltaText, nil
end

-- Left label: colored evaluation spec name (TyGearSpecColors / class color).
function TyGearGetSpecPercentTooltipSpecLabel()
	local _, class, spec = TyGearGetClassAndSpec()
	if not spec or spec == "" then
		spec = "None"
	end
	if class and TyGearSpecColoredText then
		return TyGearSpecColoredText(class, spec)
	end
	return spec
end

-- "(won't equip)" belongs on the item TyGear will not put on — never on gear already
-- worn (ShoppingTooltip / paperdoll). Same rules for armor and weapons (including 2H):
-- never on the better/equipped side; only on a worse non-upgrade or an unusable candidate.
-- Unusable + score >= equipped baseline only labels when this is a candidate comparison
-- (showComparisonOutcome): covers unusable upgrades without re-labeling the worn winner
-- when 2H equipped detection or ShoppingTooltip naming misses.
function TyGearShouldShowWontEquipTooltipLabel(info, viewingEquipped, isShoppingTooltip, thisScore, compareAgainst, showComparisonOutcome)
	if viewingEquipped or isShoppingTooltip then
		return false
	end
	local beatsOrTies = thisScore ~= nil and compareAgainst ~= nil and thisScore >= compareAgainst
	if info and info.unusable == 1 then
		if beatsOrTies then
			-- Unusable upgrade candidate only (bag/loot compare), not the worn winner.
			return showComparisonOutcome == true
		end
		return true
	end
	if showComparisonOutcome and thisScore ~= nil and compareAgainst ~= nil then
		return thisScore < compareAgainst
	end
	return false
end

-- Bags replace bags. Hovering a bag should not add an equipped-gear comparison.
function TyGearIsBagTooltipItem(info)
	if not info then
		return false
	end
	local itemClass = Enum and Enum.ItemClass
	if itemClass and itemClass.Container and info.classID == itemClass.Container then
		return true
	end
	if info.isReagentBag or info.isSoulBag then
		return true
	end
	local equipLoc = info.equipLoc
	if equipLoc == "INVTYPE_BAG" or equipLoc == "INVTYPE_REAGENTBAG" then
		return true
	end
	local inv = Enum and Enum.InventoryType
	if inv and inv.IndexBagType and info.invType == inv.IndexBagType then
		return true
	end
	return false
end

function TyGearShouldAddTooltipEquippedComparison(info)
	return not TyGearIsBagTooltipItem(info)
end

function TyGearTooltipHook(tooltip, tooltipData)
	if (not TyGearDB.ScoreInTooltips) then return end
	local tooltipName = tooltip:GetName()
	local isShoppingTooltip = tooltipName == "ShoppingTooltip1" or tooltipName == "ShoppingTooltip2"
		or (type(tooltipName) == "string" and string.find(tooltipName, "ShoppingTooltip", 1, true) ~= nil)
	if (not (
		tooltipName=="GameTooltip"
		or isShoppingTooltip
		or tooltipName=="ItemRefTooltip"
		or tooltipName=="AtlasLootTooltip"
	)) then
		return
	end
	if (not TyGearCurrentWeighting) then TyGearSetStatWeights() end
	local isAComparisonTooltip = (tooltipName ~= "GameTooltip") and (tooltipName ~= "AtlasLootTooltip")
	local name, link, equipped, guid
	if tooltip.GetPrimaryTooltipData or tooltip.GetTooltipData then
		if not tooltipData then
			tooltipData = tooltip.GetPrimaryTooltipData and tooltip:GetPrimaryTooltipData() or (tooltip.GetTooltipData and tooltip:GetTooltipData())
		end
		if not tooltipData then tooltip:AddDoubleLine("TyGear error:", "no tooltip data") return end
		guid = tooltipData.guid or ((not isAComparisonTooltip) and TyGearDetectHoveredItemGUID())
		name = tooltipData.lines[1].leftText
		link = tooltipData.hyperlink or (guid and C_Item.GetItemLinkByGUID(guid))
		-- Same equipped detection as the legacy GetItem path (GUID alone often misses paperdoll / 2H tabard).
		equipped = (tooltip.IsEquippedItem and tooltip:IsEquippedItem(tooltip))
			or TyGearGetEquippedSlotFromItemIdentity(guid, link)
	elseif tooltip.GetItem then
		name, link = tooltip:GetItem()
		guid = (not isAComparisonTooltip) and TyGearDetectHoveredItemGUID()
		equipped = (tooltip.IsEquippedItem and tooltip:IsEquippedItem(tooltip))
			or TyGearGetEquippedSlotFromItemIdentity(guid, link)
	end
	if not link then
		if not guid then
			tooltip:AddDoubleLine("TyGear tooltip error:", "no item link or GUID")
		end
		TyGearPrint("TyGear: No item link for "..(name or "(no name)").." on "..tooltipName,3)
		return
	end
	-- Link cache inside ReadItemInfo avoids re-parsing; remember last link for diagnostics.
	TyGearLastTooltipScoreLink = link
	-- Parse from a clean hyperlink tooltip, not the live Game/ShoppingTooltip data.
	-- Comparison coloring paints worse stats red; feeding that into ReadItemInfo falsely
	-- marks items unusable and can put "(won't equip)" on the equipped ShoppingTooltip side.
	local info = TyGearReadItemInfo(nil,nil,nil,nil,link,nil)

	if (not isAComparisonTooltip) and (not info.guid) then
		info.guid = guid
	end
	-- Re-check after ReadItemInfo may have filled info.guid / id from the item object.
	-- 2H compares especially need link/id match: ShoppingTooltip often has no GUID, and the
	-- worn parse lives on INVSLOT_TABARD after SyncTwoHandTabardSlot.
	equipped = TyGearIsTooltipViewingEquippedItem(equipped, guid, info, tooltip)
	local pawnScaleName
	local pawnScaleLocalizedName
	local pawnScaleColor
	if TyGearUsingPawn() then
		pawnScaleName, pawnScaleLocalizedName = TyGearGetPawnScaleName()
		pawnScaleColor = PawnGetScaleColor(pawnScaleName)
	end
	local lowestScoringEquippedItemInfo
	local lowestScoringEquippedItemScore
	local lowestScoringEquippedItemSlot
	local equippedSetScore
	local score
	local bestSetScore
	local scoreWithBestSet
	local bestSet
	local scoreColor = HIGHLIGHT_FONT_COLOR
	if info.shouldShowScoreInTooltip then
		-- Bags replace bags: keep the bag score, skip equipped-gear comparison on bag hovers.
		local compareToEquipped = TyGearShouldAddTooltipEquippedComparison(info)
		-- Weapon/off-hand "this and best pairing" is only meaningful against a two-hander.
		-- Shields into an empty off-hand compare as a single slot, not against the main-hand.
		local pairedAgainstTwoHand = compareToEquipped and info.is1hWeaponOrOffHand and TyGearIsTwoHandEquipped()
		local multiSlotNonWeapon = compareToEquipped and (not info.is1hWeaponOrOffHand) and info.numValidGearSlots and info.numValidGearSlots > 1
		local shouldShowBestSet = compareToEquipped and (not isAComparisonTooltip) and (pairedAgainstTwoHand or multiSlotNonWeapon) and not equipped
		lowestScoringEquippedItemInfo, lowestScoringEquippedItemScore, lowestScoringEquippedItemSlot, equippedSetScore = TyGearGetTooltipScoreComparisonInfo(info, equipped)
		local scoreGearSlot = lowestScoringEquippedItemSlot
			or (info.is2hWeapon and INVSLOT_MAINHAND)
			or (info.validGearSlots and info.validGearSlots[1])
		score = TyGearDetermineItemScore(info, scoreGearSlot)
		bestSet, bestSetScore = TyGearGetBestSetItems(info)
		scoreWithBestSet = score + (bestSetScore or 0)
		local isAnyComparisonTooltipVisible = ItemRefTooltip:IsVisible() or ShoppingTooltip1:IsVisible() or ShoppingTooltip2:IsVisible()
		local shouldShowComparisonLine = compareToEquipped and (not isAComparisonTooltip and (not isAnyComparisonTooltipVisible or TyGearDB.AlwaysShowScoreComparisons)) and not equipped
		local usePairScore = shouldShowBestSet
		local compareScore = usePairScore and scoreWithBestSet or score
		-- Empty/invalid slots leave the equipped score nil; treat as 0 so color compare never crashes.
		local compareAgainst = (usePairScore and equippedSetScore or lowestScoringEquippedItemScore) or 0
		if compareToEquipped and (compareScore > compareAgainst) and not info.ignored and not TyGearAllValidGearSlotsProtected(info) then
			scoreColor = GREEN_FONT_COLOR
		elseif compareToEquipped and (compareScore < compareAgainst) and not info.ignored then
			scoreColor = RED_FONT_COLOR
		end
		-- 3 decimal places max
		score = math.floor(score * 1000) / 1000
		bestSetScore = math.floor((bestSetScore or 0) * 1000) / 1000
		scoreWithBestSet = math.floor(scoreWithBestSet * 1000) / 1000
		equippedSetScore = math.floor((equippedSetScore or 0) * 1000) / 1000
		lowestScoringEquippedItemScore = math.floor((lowestScoringEquippedItemScore or 0) * 1000) / 1000
		local displayScore = usePairScore and scoreWithBestSet or score
		local displayEquipped = usePairScore and equippedSetScore or lowestScoringEquippedItemScore
		local scoreLinePrefix = TyGearGetTooltipScorePrefix()
		if TyGearUsesSpecPercentTooltipFormat() then
			-- One Spec: value +x% line. Rings/trinkets vs worse equipped; no equipped/this pairs.
			-- Self-equipped: score only. Bag/loot gear: delta when a comparison line would have shown.
			-- Hovered bags skip the delta; bags replace bags and are not compared to equipped gear.
			local showDelta = compareToEquipped and (not equipped) and (not isAComparisonTooltip)
				and (shouldShowComparisonLine or multiSlotNonWeapon or pairedAgainstTwoHand)
			local compareAgainst = TyGearGetSpecPercentTooltipCompareAgainst(info, lowestScoringEquippedItemScore)
			compareAgainst = math.floor((compareAgainst or 0) * 1000) / 1000
			local valueText = TyGearFormatSpecPercentTooltipValue(score, compareAgainst, showDelta)
			local showWontEquip = TyGearShouldShowWontEquipTooltipLabel(
				info, equipped, isShoppingTooltip, score, compareAgainst, showDelta
			)
			if showWontEquip then
				valueText = (RED_FONT_COLOR_CODE or "").."(won't equip) "..(FONT_COLOR_CODE_CLOSE or "")..valueText
			end
			tooltip:AddDoubleLine(
				TyGearGetSpecPercentTooltipSpecLabel()..":",
				valueText,
				HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
				HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
			)
			if (TyGearDB.ReasonsInTooltips == true) and showWontEquip and info.unusable then
				tooltip:AddDoubleLine("TyGear: won't auto-equip",
				info.reason,
				RED_FONT_COLOR.r,RED_FONT_COLOR.g,RED_FONT_COLOR.b,
				RED_FONT_COLOR.r,RED_FONT_COLOR.g,RED_FONT_COLOR.b)
			end
		else
			if TyGearShouldShowEquippedTooltipScoreLine(equipped, shouldShowComparisonLine, shouldShowBestSet) then
				local equippedLabel = "equipped"
				if pairedAgainstTwoHand then
					equippedLabel = "equipped (2h)"
				elseif multiSlotNonWeapon then
					equippedLabel = "equipped set"
				end
				tooltip:AddDoubleLine(scoreLinePrefix.." score ("..equippedLabel.."):",
				displayEquipped,
				HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
				HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b)
			end
			local thisLabel = TyGearGetTooltipScoreThisLabel(equipped, shouldShowComparisonLine, shouldShowBestSet, info.numValidGearSlots)
			local showWontEquip = TyGearShouldShowWontEquipTooltipLabel(
				info, equipped, isShoppingTooltip, displayScore, displayEquipped,
				shouldShowComparisonLine or shouldShowBestSet
			)
			tooltip:AddDoubleLine(scoreLinePrefix.." score"..thisLabel..":",
			((showWontEquip and (RED_FONT_COLOR_CODE.."(won't equip) "..FONT_COLOR_CODE_CLOSE) or "")..displayScore) or "nil",
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			scoreColor.r, scoreColor.g, scoreColor.b)
			if (TyGearDB.ReasonsInTooltips == true) and showWontEquip and info.unusable then
				tooltip:AddDoubleLine("TyGear: won't auto-equip",
				info.reason,
				RED_FONT_COLOR.r,RED_FONT_COLOR.g,RED_FONT_COLOR.b,
				RED_FONT_COLOR.r,RED_FONT_COLOR.g,RED_FONT_COLOR.b)
			end
			if shouldShowBestSet then
				local thisScore = math.floor(TyGearDetermineItemScore(info, scoreGearSlot) * 1000) / 1000
				tooltip:AddDoubleLine(scoreLinePrefix.." score (this; "..info.link.."):",
				tostring(thisScore or 0),
				HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
				scoreColor.r, scoreColor.g, scoreColor.b)
				for i=1,(#bestSet or 0) do
					if bestSet[i] and bestSet[i].info then
						tooltip:AddDoubleLine(scoreLinePrefix.." score (best "..((info.numValidGearSlots or 0) > 2 and "set item "..tostring(i) or "pairing").."; "..(bestSet[i].info.link or bestSet[i].info.name).."):",
						tostring(math.floor((bestSet[i].score or 0) * 1000) / 1000),
						HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
						HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b)
					end
				end
			end
		end
		if TyGearDB.ScoreBreakdownInTooltips then
			TyGearAddScoreBreakdownTooltip(tooltip, info, scoreGearSlot)
		end
	end
	if (TyGearDB.DebugInfoInTooltips == true) then
		tooltip:AddDoubleLine(
			"TyGear: item GUID:",
			tostring(info.guid or (info.item and info.item:GetItemGUID()) or "nil"),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		tooltip:AddDoubleLine(
			"TyGear: item ID:",
			tostring(info.id or "nil"),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		tooltip:AddDoubleLine(
			"TyGear: item level:",
			tostring(GetDetailedItemLevelInfo(info.link) or "nil"),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		tooltip:AddDoubleLine(
			"TyGear: InventoryType:",
			tostring(info.invType or "nil"),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		if PawnIsReady and PawnIsReady() then
			local pawnScaleName, pawnScaleLocalizedName = TyGearGetPawnScaleName()
			tooltip:AddDoubleLine(
				"TyGear: Pawn scale name:",
				(pawnScaleName or "nil"),
				HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
				HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
			)
			tooltip:AddDoubleLine(
				"TyGear: Pawn scale localized name:",
				(pawnScaleLocalizedName or "nil"),
				HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
				HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
			)
			local pawnItemData = PawnGetItemData(info.link)
			tooltip:AddDoubleLine(
				"TyGear: Pawn value:",
				tostring(
					info and (
						info.link and (
							PawnCanItemHaveStats(info.link) and (
								pawnItemData and (
									PawnGetSingleValueFromItem(
										pawnItemData,TyGearGetPawnScaleName()
									) or "nil Pawn value"
								) or "nil Pawn item data"
							) or "Pawn says item can't have stats"
						) or "nil AG item link"
					) or "nil AG item info"
				),
				HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
				HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
			)
		end
		tooltip:AddDoubleLine(
			"TyGear: info.is1hWeaponOrOffHand:",
			tostring(info.is1hWeaponOrOffHand or "nil"),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		tooltip:AddDoubleLine(
			"TyGear: info.is2hWeapon:",
			tostring(info.is2hWeapon or "nil"),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		tooltip:AddDoubleLine(
			"TyGear: item class ID:",
			tostring(info.classID or "nil"),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		tooltip:AddDoubleLine(
			"TyGear: item subclass ID:",
			tostring(info.subclassID or "nil"),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		tooltip:AddDoubleLine(
			"TyGear: valid gear slots:",
			table.concat(info.validGearSlots or {}, ", "),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		tooltip:AddDoubleLine(
			"TyGear: rarity:",
			tostring(info.rarity or "nil"),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			info.rarityColor and info.rarityColor.r or HIGHLIGHT_FONT_COLOR.r,
			info.rarityColor and info.rarityColor.g or HIGHLIGHT_FONT_COLOR.g,
			info.rarityColor and info.rarityColor.b or HIGHLIGHT_FONT_COLOR.b
		)
		local soulbindingTable = {}
		soulbindingTable[1] = info.boe and "BoE" or info.bop and "BoP" or "none"
		if info.boe and info.bop then
			soulbindingTable[2] = "BoP"
		end
		tooltip:AddDoubleLine(
			"TyGear: soulbinding:",
			table.concat(soulbindingTable,", "),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		local ownedBind = info.soulbound and "soulbound" or "not soulbound"
		if info.tradeable then
			ownedBind = ownedBind..", tradeable"
		elseif info.tradeableUnknown then
			ownedBind = ownedBind..", trade unread"
		end
		tooltip:AddDoubleLine(
			"TyGear: owned bind:",
			ownedBind,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		tooltip:AddDoubleLine(
			"TyGear: lowest-scoring equipped item slot:",
			tostring(lowestScoringEquippedItemSlot or "nil"),
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		tooltip:AddDoubleLine(
			"TyGear: lowest-scoring equipped item:",
			lowestScoringEquippedItemInfo and ((lowestScoringEquippedItemInfo.empty and "nothing") or (lowestScoringEquippedItemInfo.link or lowestScoringEquippedItemInfo.name or "nil")) or "nil",
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		tooltip:AddDoubleLine(
			"TyGear: lowest-scoring equipped item score:",
			lowestScoringEquippedItemScore or "nil",
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		)
		-- local rollDecision = TyGearDecideRoll(info.link)
		-- tooltip:AddDoubleLine(
		-- 	"TyGear: would roll:",
		-- 	(rollDecision == 1 and GREEN_FONT_COLOR_CODE.."NEED" or (rollDecision == 2 and RED_FONT_COLOR_CODE.."GREED" or HIGHLIGHT_FONT_COLOR_CODE.."no roll"))..FONT_COLOR_CODE_CLOSE,
		-- 	HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
		-- 	HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b
		-- )
	end
	-- TyGearPrint("tooltip type:"..tostring(tooltipData))
	-- TyGearPrint("name: "..tostring(name).."; link: "..tostring(link).."; guid: "..tostring(guid).."; equipped: "..tostring(TyGearSlotNames and TyGearSlotNames[equipped] or equipped))
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and C_TooltipInfo then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, TyGearTooltipHook)
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, TyGearAddListBindingHintsToTooltip)
else
	GameTooltip:HookScript("OnTooltipSetItem", TyGearTooltipHook)
	GameTooltip:HookScript("OnTooltipSetItem", TyGearAddListBindingHintsToTooltip)
	ShoppingTooltip1:HookScript("OnTooltipSetItem", TyGearTooltipHook)
	ShoppingTooltip2:HookScript("OnTooltipSetItem", TyGearTooltipHook)
	ItemRefTooltip:HookScript("OnTooltipSetItem", TyGearTooltipHook)
	ItemRefTooltip:HookScript("OnTooltipSetItem", TyGearAddListBindingHintsToTooltip)
	if AtlasLootTooltip then
		AtlasLootTooltip:HookScript("OnTooltipSetItem", TyGearTooltipHook)
	end
end

function TyGearQueueLocalUpdate()
	--check if there's already a local update action in queue
	local localUpdateFound = nil
	local debounceUntil = GetTime() + 0.25
	for i, curAction in ipairs(TyGearActionQueue) do
		if curAction.t and (curAction.action == "localupdate") then
			-- Coalesce bursts (multi-slot equip) into one delayed rescan
			if curAction.t < debounceUntil then
				curAction.t = debounceUntil
			end
			localUpdateFound = 1
		end
	end
	if (not localUpdateFound) then
		TyGearQueueAction({ action = "localupdate", t = debounceUntil })
	end
end

function TyGearQueueScan()
	--check if there's already a scan action in queue
	local scanFound = nil
	for i, curAction in ipairs(TyGearActionQueue) do
		if curAction.t and (curAction.action == "scan") then
			--push the time ahead until all the items have arrived
			curAction.t = GetTime() + 1.0
			scanFound = 1
		end
	end
	if (not scanFound) then
		--no scan found, so create a new one
		TyGearQueueAction({ action = "scan", t = GetTime() + 0.5 })
	end
end

-- tygear-loot-upgrade-scan:begin
TyGearPendingUpgradeScan = nil

function TyGearShouldDeferUpgradeScan()
	if UnitAffectingCombat and UnitAffectingCombat("player") then
		return true
	end
	if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then
		return true
	end
	return false
end

-- Queue a bag upgrade scan now, or remember one until combat/death ends.
function TyGearRequestUpgradeScan()
	TyGearMarkBestItemsDirty()
	if TyGearShouldDeferUpgradeScan() then
		TyGearPendingUpgradeScan = true
		return "deferred"
	end
	TyGearPendingUpgradeScan = nil
	if TyGearQueueScan then TyGearQueueScan() end
	return "queued"
end

function TyGearFlushPendingUpgradeScan()
	if not TyGearPendingUpgradeScan then return end
	if TyGearShouldDeferUpgradeScan() then return end
	TyGearPendingUpgradeScan = nil
	TyGearMarkBestItemsDirty()
	if TyGearQueueScan then TyGearQueueScan() end
	return true
end

-- Keep the captured loot link as the classifier input. The screenshot line has
-- no trailing period: "You receive loot: [Raw Rockscale Cod]".
local function TyGearCleanLootLink(link)
	if type(link) ~= "string" or link == "" then return end
	if TyGearIsSecret and TyGearIsSecret(link) then return end
	link = string.gsub(link, "%.$", "")
	if link == "" then return end
	return link
end

local function TyGearMatchSelfLootLink(message)
	if type(message) ~= "string" or message == "" then return end
	if TyGearIsSecret and TyGearIsSecret(message) then return end
	local patterns = TyGearGetLootPatterns and TyGearGetLootPatterns()
	if type(patterns) ~= "table" then return end
	local trimmed = string.gsub(message, "%.$", "")
	for i = 1, #patterns do
		local pattern = patterns[i]
		if type(pattern) == "string" then
			local ok, link = pcall(string.match, message, pattern)
			if (not ok or not link) and trimmed ~= message then
				ok, link = pcall(string.match, trimmed, pattern)
			end
			if ok and link then
				return TyGearCleanLootLink(link)
			end
		end
	end
end

local function TyGearLootLinkInventoryType(link)
	if not link or (TyGearIsSecret and TyGearIsSecret(link)) then return end
	if type(link) ~= "string" and type(link) ~= "number" then return end
	if TyGearCallItemAPI and C_Item and C_Item.GetItemInventoryTypeByID then
		return TyGearCallItemAPI(C_Item.GetItemInventoryTypeByID, link)
	end
	if C_Item and C_Item.GetItemInventoryTypeByID then
		local ok, invType = pcall(C_Item.GetItemInventoryTypeByID, link)
		if ok and not (TyGearIsSecret and TyGearIsSecret(invType)) then return invType end
	end
end

-- Instant item data does not need the item cache. Use it only when inventory type is missing.
local function TyGearLootLinkEquipLoc(link)
	if not link or (TyGearIsSecret and TyGearIsSecret(link)) then return end
	if type(link) ~= "string" and type(link) ~= "number" then return end
	local instant = GetItemInfoInstant
	if type(instant) ~= "function" and C_Item then instant = C_Item.GetItemInfoInstant end
	if type(instant) ~= "function" then return end
	local ok, _, _, _, equipLoc = pcall(instant, link)
	if not ok or (TyGearIsSecret and TyGearIsSecret(equipLoc)) then return end
	if type(equipLoc) ~= "string" then return end
	return equipLoc
end

-- false → known non-gear; true → gear or still unclear.
local function TyGearLootLinkShouldRequestUpgradeScan(link)
	if type(link) == "number" then
		if TyGearIsSecret and TyGearIsSecret(link) then return true end
	else
		link = TyGearCleanLootLink(link)
		if not link then return true end
	end
	local linkInvType = TyGearLootLinkInventoryType(link)
	local nonEquip = Enum and Enum.InventoryType and Enum.InventoryType.IndexNonEquipType
	if linkInvType ~= nil then
		if nonEquip ~= nil and linkInvType == nonEquip then
			return false
		end
		return true
	end
	local equipLoc = TyGearLootLinkEquipLoc(link)
	if equipLoc == "" or equipLoc == "INVTYPE_NON_EQUIP" then
		return false
	end
	-- Missing inventory type and no clear equip location: scan in case it was gear.
	return true
end

-- true → request an upgrade scan; false → known non-gear loot (junk/consumable refresh only).
function TyGearLootChatShouldRequestUpgradeScan(message)
	-- Secret loot chat cannot be classified; scan bags for whatever arrived.
	if TyGearIsSecret and TyGearIsSecret(message) then
		return true
	end
	if type(message) ~= "string" or message == "" then
		-- Unknown payload (including non-string secret proxies without issecretvalue): scan to be safe.
		return true
	end
	local link = TyGearMatchSelfLootLink(message)
	if not link then
		-- Another player's loot is not this player's loot or buy.
		if TyGearLootChatIsOtherPlayerLoot and TyGearLootChatIsOtherPlayerLoot(message) then
			return false
		end
		-- Unmatched self-loot / win / other loot chat: scan rather than miss an upgrade.
		return true
	end
	return TyGearLootLinkShouldRequestUpgradeScan(link)
end

function TyGearLootPatternFromFormat(fmt)
	if type(fmt) ~= "string" or fmt == "" then return end
	if TyGearIsSecret and TyGearIsSecret(fmt) then return end
	fmt = string.gsub(fmt, "%.$", "")
	if fmt == "" then return end
	return "^"..fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
end

function TyGearGetOtherLootPatterns()
	if TyGearOtherLootPatterns then return TyGearOtherLootPatterns end
	local patterns = {}
	local function add(fmt)
		local pattern = TyGearLootPatternFromFormat(fmt)
		if pattern then patterns[#patterns + 1] = pattern end
	end
	add(LOOT_ITEM_MULTIPLE)
	add(LOOT_ITEM)
	add(LOOT_ITEM_PUSHED_MULTIPLE)
	add(LOOT_ITEM_PUSHED)
	if #patterns == 0 then
		-- Forever self-loot is "You receive loot: %s". Other players use the same stem.
		add("%s receives loot: %sx%d")
		add("%s receives loot: %s")
		add("%s receives item: %sx%d")
		add("%s receives item: %s")
	end
	TyGearOtherLootPatterns = patterns
	return TyGearOtherLootPatterns
end

-- true when the line is known to be someone else's loot, not the player's.
function TyGearLootChatIsOtherPlayerLoot(message)
	if TyGearIsSecret and TyGearIsSecret(message) then return false end
	if type(message) ~= "string" or message == "" then return false end
	if TyGearMatchSelfLootLink(message) then return false end
	local patterns = TyGearGetOtherLootPatterns and TyGearGetOtherLootPatterns()
	if type(patterns) ~= "table" then return false end
	for i = 1, #patterns do
		local pattern = patterns[i]
		if type(pattern) == "string" then
			local ok, who = pcall(string.match, message, pattern)
			if ok and type(who) == "string" and who ~= "" and not (TyGearIsSecret and TyGearIsSecret(who)) then
				if who ~= "You" and who ~= "YOU" then
					return true
				end
			end
		end
	end
	return false
end

-- Remember what this loot window actually gave the player. LOOT_CLOSED has no item
-- list, and it can fire before the self-loot chat line arrives.
TyGearLootWindowSelfLootSeen = nil
TyGearLootWindowNeedsUpgradeScan = nil
TyGearLootCloseWaitingForChat = nil

function TyGearResetLootWindowScanState()
	TyGearLootWindowSelfLootSeen = nil
	TyGearLootWindowNeedsUpgradeScan = nil
	TyGearLootCloseWaitingForChat = nil
end

local function TyGearRecordLootWindowLink(link)
	if type(link) ~= "string" or link == "" or (TyGearIsSecret and TyGearIsSecret(link)) then
		TyGearLootWindowSelfLootSeen = true
		TyGearLootWindowNeedsUpgradeScan = true
		return
	end
	TyGearLootWindowSelfLootSeen = true
	if TyGearLootLinkShouldRequestUpgradeScan(link) then
		TyGearLootWindowNeedsUpgradeScan = true
	end
end

-- Loot slots are still readable when the window opens, before close and before chat.
function TyGearRecordLootWindowSlots()
	if type(GetNumLootItems) ~= "function" or type(GetLootSlotLink) ~= "function" then return end
	local ok, count = pcall(GetNumLootItems)
	if not ok or (TyGearIsSecret and TyGearIsSecret(count)) or type(count) ~= "number" or count < 1 then return end
	for slot = 1, count do
		local linkOk, link = pcall(GetLootSlotLink, slot)
		if not linkOk then
			TyGearLootWindowNeedsUpgradeScan = true
		elseif link ~= nil and link ~= "" then
			TyGearRecordLootWindowLink(link)
		end
	end
end

function TyGearRecordLootWindowChat(message)
	if TyGearLootChatIsOtherPlayerLoot and TyGearLootChatIsOtherPlayerLoot(message) then
		return
	end
	local needsScan = TyGearLootChatShouldRequestUpgradeScan(message)
	local selfLoot = false
	if type(message) == "string" and message ~= "" and not (TyGearIsSecret and TyGearIsSecret(message)) then
		selfLoot = TyGearMatchSelfLootLink(message) ~= nil
	end
	if selfLoot then
		TyGearLootWindowSelfLootSeen = true
	end
	-- Gear, secret, unmatched, and missing inventory type all keep the backup scan.
	if needsScan then
		TyGearLootWindowNeedsUpgradeScan = true
	end
end

-- Skip the close scan only when at least one self-loot item was seen and every
-- recorded item was known non-gear. A missing line keeps the backup scan.
function TyGearLootClosedShouldRequestUpgradeScan()
	if TyGearLootWindowSelfLootSeen and not TyGearLootWindowNeedsUpgradeScan then
		return false
	end
	return true
end

local function TyGearRefreshNonGearLootMarks()
	if TyGearQueueVendorJunkRefresh then TyGearQueueVendorJunkRefresh() end
	if TyGearQueueUpgradeRefresh then TyGearQueueUpgradeRefresh() end
end

-- "skip", "scan", or "wait". Wait means close arrived before any self-loot line.
function TyGearLootClosedScanDecision()
	if TyGearLootWindowSelfLootSeen and not TyGearLootWindowNeedsUpgradeScan then
		return "skip"
	end
	if TyGearLootWindowSelfLootSeen or TyGearLootWindowNeedsUpgradeScan then
		return "scan"
	end
	return "wait"
end

function TyGearBeginLootWindow()
	-- A new window means the previous close never received its loot line.
	if TyGearLootCloseWaitingForChat then
		TyGearLootCloseChatTimedOut()
	end
	TyGearResetLootWindowScanState()
	TyGearRecordLootWindowSlots()
end

function TyGearHandleLootClosed()
	local decision = TyGearLootClosedScanDecision()
	if decision == "skip" then
		TyGearRefreshNonGearLootMarks()
		TyGearResetLootWindowScanState()
		return "skip"
	end
	if decision == "scan" then
		if TyGearRequestUpgradeScan then TyGearRequestUpgradeScan() end
		TyGearResetLootWindowScanState()
		return "scan"
	end
	-- Do not scan yet. The last CHAT_MSG_LOOT can arrive after LOOT_CLOSED.
	TyGearLootCloseWaitingForChat = true
	return "wait"
end

function TyGearHandleLootChat(message)
	if TyGearLootChatIsOtherPlayerLoot and TyGearLootChatIsOtherPlayerLoot(message) then
		-- Do not treat another player's line as the missing self-loot chat.
		if TyGearLootCloseWaitingForChat then return "wait" end
		return "skip"
	end
	if TyGearRecordLootWindowChat then TyGearRecordLootWindowChat(message) end
	if TyGearLootCloseWaitingForChat then
		-- Close already happened. Decide from the line that just arrived.
		if TyGearLootWindowSelfLootSeen and not TyGearLootWindowNeedsUpgradeScan then
			TyGearRefreshNonGearLootMarks()
			TyGearResetLootWindowScanState()
			return "skip"
		end
		if TyGearRequestUpgradeScan then TyGearRequestUpgradeScan() end
		TyGearResetLootWindowScanState()
		return "scan"
	end
	if TyGearLootChatShouldRequestUpgradeScan(message) then
		if TyGearRequestUpgradeScan then TyGearRequestUpgradeScan() end
		return "scan"
	end
	TyGearRefreshNonGearLootMarks()
	return "skip"
end

-- Missing loot line after close: keep the backup scan.
function TyGearLootCloseChatTimedOut()
	if not TyGearLootCloseWaitingForChat then return end
	if TyGearRequestUpgradeScan then TyGearRequestUpgradeScan() end
	TyGearResetLootWindowScanState()
	return "scan"
end

-- Merchant buys do not print CHAT_MSG_LOOT. Snapshot bags on show, watch buy calls,
-- and scan on close only when gear arrived or the purchase stayed unclear.
TyGearMerchantSessionOpen = nil
TyGearMerchantBagSnapshot = nil
TyGearMerchantBagSnapshotUnclear = nil
TyGearMerchantPurchaseSeen = nil
TyGearMerchantPurchaseNeedsScan = nil
TyGearMerchantCloseWaiting = nil
TyGearMerchantBuyHooksInstalled = nil

function TyGearMerchantBagFn(globalFn, containerName)
	if type(globalFn) == "function" then return globalFn end
	if C_Container and type(C_Container[containerName]) == "function" then
		return C_Container[containerName]
	end
end

function TyGearMerchantLastBag()
	if type(TyGearGetLastBagToScan) == "function" then
		local ok, lastBag = pcall(TyGearGetLastBagToScan)
		if ok and type(lastBag) == "number" then return lastBag end
	end
	local lastBag = NUM_BAG_SLOTS
	if type(lastBag) ~= "number" then lastBag = 4 end
	return lastBag
end

-- counts, unclear. Missing bag APIs are unclear so close keeps the scan.
function TyGearSnapshotMerchantBags()
	local getNumSlots = TyGearMerchantBagFn(GetContainerNumSlots, "GetContainerNumSlots")
	local getLink = TyGearMerchantBagFn(GetContainerItemLink, "GetContainerItemLink")
	local getID = TyGearMerchantBagFn(GetContainerItemID, "GetContainerItemID")
	if type(getNumSlots) ~= "function" or (type(getLink) ~= "function" and type(getID) ~= "function") then
		return nil, true
	end
	local counts = {}
	local unclear = nil
	for bag = 0, TyGearMerchantLastBag() do
		local okSlots, slotMax = pcall(getNumSlots, bag)
		if not okSlots or (TyGearIsSecret and TyGearIsSecret(slotMax)) or type(slotMax) ~= "number" then
			unclear = true
		else
			for slot = 1, slotMax do
				local link, itemID, count
				if type(getLink) == "function" then
					local okLink, value = pcall(getLink, bag, slot)
					if not okLink or (TyGearIsSecret and TyGearIsSecret(value)) then
						unclear = true
					elseif type(value) == "string" and value ~= "" then
						link = value
					end
				end
				if type(getID) == "function" then
					local okID, value = pcall(getID, bag, slot)
					if not okID or (TyGearIsSecret and TyGearIsSecret(value)) then
						unclear = true
					elseif type(value) == "number" then
						itemID = value
					end
				end
				if type(TyGearGetContainerItemInfo) == "function" then
					local okInfo, stackCount = pcall(TyGearGetContainerItemInfo, bag, slot)
					if okInfo and type(stackCount) == "number" and not (TyGearIsSecret and TyGearIsSecret(stackCount)) then
						count = stackCount
					end
				end
				if link or itemID then
					if type(count) ~= "number" or count < 1 then count = 1 end
					local key = link or ("id:"..tostring(itemID))
					counts[key] = (counts[key] or 0) + count
				end
			end
		end
	end
	return counts, unclear
end

function TyGearRecordMerchantPurchase(link)
	TyGearMerchantPurchaseSeen = true
	if TyGearLootLinkShouldRequestUpgradeScan(link) then
		TyGearMerchantPurchaseNeedsScan = true
	end
end

function TyGearReadMerchantLink(getter, index)
	if type(getter) ~= "function" then return end
	local ok, link = pcall(getter, index)
	if not ok or (TyGearIsSecret and TyGearIsSecret(link)) then return end
	if type(link) ~= "string" or link == "" then return end
	return link
end

function TyGearInstallMerchantBuyHooks()
	if TyGearMerchantBuyHooksInstalled then return TyGearMerchantBuyHooksInstalled end
	if type(hooksecurefunc) ~= "function" then return end
	local hooked = nil
	if type(BuyMerchantItem) == "function" then
		local ok = pcall(hooksecurefunc, "BuyMerchantItem", function(index)
			if not TyGearMerchantSessionOpen and not TyGearMerchantCloseWaiting then return end
			TyGearRecordMerchantPurchase(TyGearReadMerchantLink(GetMerchantItemLink, index))
		end)
		if ok then hooked = true end
	end
	if type(BuybackItem) == "function" then
		local ok = pcall(hooksecurefunc, "BuybackItem", function(index)
			if not TyGearMerchantSessionOpen and not TyGearMerchantCloseWaiting then return end
			TyGearRecordMerchantPurchase(TyGearReadMerchantLink(GetBuybackItemLink, index))
		end)
		if ok then hooked = true end
	end
	TyGearMerchantBuyHooksInstalled = hooked
	return hooked
end

function TyGearResetMerchantSession()
	TyGearMerchantSessionOpen = nil
	TyGearMerchantBagSnapshot = nil
	TyGearMerchantBagSnapshotUnclear = nil
	TyGearMerchantPurchaseSeen = nil
	TyGearMerchantPurchaseNeedsScan = nil
	TyGearMerchantCloseWaiting = nil
end

function TyGearBeginMerchantSession()
	if TyGearMerchantCloseWaiting and TyGearFinishMerchantClose then
		TyGearFinishMerchantClose()
	end
	TyGearResetMerchantSession()
	TyGearInstallMerchantBuyHooks()
	local counts, unclear = TyGearSnapshotMerchantBags()
	TyGearMerchantBagSnapshot = counts
	TyGearMerchantBagSnapshotUnclear = unclear
	TyGearMerchantSessionOpen = true
end

function TyGearMerchantAddedItemsNeedScan()
	if TyGearMerchantBagSnapshotUnclear then return true end
	if type(TyGearMerchantBagSnapshot) ~= "table" then return true end
	local counts, unclear = TyGearSnapshotMerchantBags()
	if unclear or type(counts) ~= "table" then return true end
	for key, count in pairs(counts) do
		local before = TyGearMerchantBagSnapshot[key] or 0
		if type(count) == "number" and count > before then
			local classify = key
			if type(key) == "string" and string.sub(key, 1, 3) == "id:" then
				classify = tonumber(string.sub(key, 4)) or key
			end
			if TyGearLootLinkShouldRequestUpgradeScan(classify) then
				return true
			end
		end
	end
	return false
end

-- "skip", "scan", or "wait". Wait lets bag contents settle after the merchant closes.
function TyGearHandleMerchantClosed()
	TyGearMerchantSessionOpen = nil
	TyGearMerchantCloseWaiting = true
	return "wait"
end

function TyGearFinishMerchantClose()
	if not TyGearMerchantCloseWaiting then return end
	local needsScan = false
	if TyGearMerchantPurchaseNeedsScan then
		needsScan = true
	elseif TyGearMerchantAddedItemsNeedScan() then
		needsScan = true
	elseif TyGearMerchantPurchaseSeen then
		needsScan = false
	elseif TyGearMerchantBagSnapshotUnclear or type(TyGearMerchantBagSnapshot) ~= "table" then
		-- Could not read the opening bags, and no classified purchase was recorded.
		needsScan = true
	elseif not TyGearMerchantBuyHooksInstalled then
		-- Bags were readable. No new item means nothing was bought.
		needsScan = false
	end
	TyGearResetMerchantSession()
	if needsScan then
		if TyGearRequestUpgradeScan then TyGearRequestUpgradeScan() end
		return "scan"
	end
	TyGearRefreshNonGearLootMarks()
	return "skip"
end
-- tygear-loot-upgrade-scan:end

function TyGearMain()
	if (#TyGearActionQueue == 0) then
		TyGearStopMainLoopIfIdle()
		return
	end
	local GetTime = GetTime
	local now = GetTime()
	if (now - tUpdate > 0.05) then
		tUpdate = now
		--future actions
		local queuedActionCount = #TyGearActionQueue
		for i = 1, queuedActionCount do
			local curAction = TyGearActionQueue[i]

			-- if there's any item data missing, don't do anything that matters and instead try updating again
			if curAction.t and curAction.action == "localupdate" then
				if now > curAction.t then
					TyGearSomeItemDataIsMissing = nil
					curAction.t = nil
					queueQueueRebuild = 1
					TyGearUpdateBestItems() -- this will set TyGearSomeItemDataIsMissing again if necessary
					TyGearQueueVendorJunkRefresh()
					TyGearQueueUpgradeRefresh()
				end
			end
			if (not TyGearSomeItemDataIsMissing) then
				if curAction.t and curAction.action == "offspecroll" then
					if GetTime() > curAction.t then
						TyGearResolveOffspecRoll(curAction)
						if not curAction.t then
							queueQueueRebuild = 1
						end
					end
				elseif curAction.t and curAction.action == "roll" then
					if GetTime() > curAction.t then
						local forceNeedFromList = (curAction.rollType == 1) and curAction.info and TyGearIsOnNeedList(curAction.info.id)
						local forceGreedFromList = (curAction.rollType == 2) and curAction.info and TyGearIsOnGreedList(curAction.info.id) and (not TyGearIsOnNeedList(curAction.info.id))
						local mayAutoNeed = (TyGearDB.NeverAutoNeed ~= true) or forceNeedFromList
						local autoRollEnabled = TyGearAutoRollEnabledForItem(curAction.info)
						local willRoll = TyGearRollSanityWillAutoRoll(curAction.rollType, {
							onNeedList = forceNeedFromList,
							onGreedList = forceGreedFromList,
							neverAutoNeed = TyGearDB.NeverAutoNeed == true,
							autoRollEnabled = autoRollEnabled,
						})
						local verbosity = TyGearDB and TyGearDB.AllowedVerbosity or 0
						if verbosity >= 1 then
							local offspecNote = curAction.offspec and (" ("..L["offspec"]..")") or ""
							local rolling = (autoRollEnabled == true) and ((curAction.rollType ~= 1) or mayAutoNeed)
							if curAction.rollType == 1 then
								local prefix = rolling and "Rolling " or string.format(
									"If automatically rolling %son loot was enabled, would roll ",
									mayAutoNeed and "" or (GREEN_FONT_COLOR_CODE.."NEED"..FONT_COLOR_CODE_CLOSE.." ")
								)
								TyGearPrint(string.format(
									"TyGear: %s%sNEED%s%s on %s.",
									prefix, GREEN_FONT_COLOR_CODE, FONT_COLOR_CODE_CLOSE, offspecNote, curAction.info.link
								), 1)
							elseif curAction.rollType == 2 then
								local prefix = rolling and "Rolling " or "If automatically rolling on loot was enabled, would roll "
								TyGearPrint(string.format(
									"TyGear: %s%sGREED%s on %s.",
									prefix, RED_FONT_COLOR_CODE, FONT_COLOR_CODE_CLOSE, curAction.info.link
								), 1)
							end
						end
						if willRoll then
							local isFake = curAction.fake or (TyGearIsFakeLootRollID and TyGearIsFakeLootRollID(curAction.rollID))
							if isFake then
								TyGearPrint("TyGear: Fake drop — skipped RollOnLoot so you can keep testing the roll UI.", 2)
							else
								RollOnLoot(curAction.rollID, curAction.rollType)
							end
						end
						curAction.t = nil
						queueQueueRebuild = 1
					end
				elseif curAction.t and (curAction.action == "equipbatch" and not UnitAffectingCombat("player") and not UnitIsDeadOrGhost("player")) then
					if (GetTime() > curAction.t) then
						-- Drop bind-blocked pieces before announcing or starting, so a BoP blue
						-- with its soulbind cell off does not appear in "Equipping ..." or stall
						-- the greens that are allowed.
						if curAction.pieces then
							curAction.pieces = select(1, TyGearSelectAutoEquipBatchPieces(curAction.pieces))
						end
						if curAction.weapon then
							if curAction.weapon.skipped or (curAction.weapon.info and not TyGearMayAutoEquipWithoutBlockedBind(curAction.weapon.info)) then
								curAction.weapon.skipped = 1
								curAction.weapon = nil
							elseif curAction.weapon.pairOffHand
							and (curAction.weapon.pairOffHand.skipped
								or (curAction.weapon.pairOffHand.info and not TyGearMayAutoEquipWithoutBlockedBind(curAction.weapon.pairOffHand.info))) then
								curAction.weapon.pairOffHand.skipped = 1
								curAction.weapon.pairOffHand = nil
							end
						end
						if ((not curAction.pieces) or (#curAction.pieces == 0)) and (not curAction.weapon) then
							-- Every piece was bind-blocked; nothing left to equip in this pass.
							curAction.t = nil
							queueQueueRebuild = 1
						else
						if (not curAction.messageAlready) then
							local message = TyGearFormatEquipBatchMessage(curAction)
							if message then TyGearPrint(message, 2) end
							curAction.messageAlready = 1
						end
						if not curAction.ensuringEquipped then
							TyGearStartEquipBatchPieces(curAction)
							if curAction.weapon and (not curAction.weapon.started) and (not curAction.weapon.skipped) then
								TyGearStartBatchWeapon(curAction.weapon)
							end
							curAction.ensuringEquipped = 1
							curAction.ensureTicks = 0
						else
							-- Retry anything that has not landed yet; all swaps were kicked off together.
							TyGearStartEquipBatchPieces(curAction)
							if curAction.weapon and (not curAction.weapon.skipped)
							and (not TyGearEquipBatchPieceIsSettled(curAction.weapon)
								or (curAction.weapon.pairOffHand and not TyGearEquipBatchPieceIsSettled(curAction.weapon.pairOffHand)))
							and (curAction.weapon.attempts or 0) < 3 then
								TyGearStartBatchWeapon(curAction.weapon)
							end
							if TyGearEquipBatchAllWorn(curAction) then
								TyGearUpdateEquippedItems()
								TyGearPlayUpgradeEquippedChime()
								TyGearClearConfirmedCraftedEquip(curAction)
								curAction.t = nil
								queueQueueRebuild = 1
							else
								curAction.ensureTicks = (curAction.ensureTicks or 0) + 1
								if curAction.ensureTicks >= 40 then
									TyGearPrint("TyGear: Could not finish equipping every upgrade in one pass.", 0)
									TyGearUpdateEquippedItems()
									TyGearClearConfirmedCraftedEquip(curAction)
									curAction.t = nil
									queueQueueRebuild = 1
								end
							end
						end
						end
					end
				elseif curAction.t and (curAction.action == "equip" and not UnitAffectingCombat("player") and not UnitIsDeadOrGhost("player")) then
					if (GetTime() > curAction.t) then
						-- Do not start a swap onto a slot that is wearing fishing gear.
						-- An equip already in progress is left alone so the cursor is not abandoned.
						if (not curAction.messageAlready) and (not curAction.ensuringEquipped) and (not curAction.waitingOnEmptyMainHand)
						and TyGearSlotHeldForFishing(curAction.replaceSlot) then
							TyGearAnnounceFishingHoldWarning()
							curAction.t = nil
							queueQueueRebuild = 1
						end
						if curAction.t and curAction.info and (not TyGearMayAutoEquipWithoutBlockedBind(curAction.info)) then
							curAction.t = nil
							queueQueueRebuild = 1
						elseif curAction.t and curAction.pairOffHand and curAction.pairOffHand.info
						and (not TyGearMayAutoEquipWithoutBlockedBind(curAction.pairOffHand.info)) then
							curAction.t = nil
							queueQueueRebuild = 1
						elseif curAction.t and TyGearMayAutoEquipWithoutBlockedBind(curAction.info) then
							if (not curAction.messageAlready) then
								if curAction.pairOffHand and curAction.pairOffHand.info then
									TyGearPrint("TyGear: Equipping "..(curAction.info.link or curAction.info.name).." and "..(curAction.pairOffHand.info.link or curAction.pairOffHand.info.name)..".", 2)
								else
									TyGearPrint("TyGear: Equipping "..(curAction.info.link or curAction.info.name)..".", 2)
								end
								curAction.messageAlready = 1
							end
							TyGearClearCursorBeforeEquip()
							if (curAction.removeMainHandFirst) then
								if (TyGearGetAllBagsNumFreeSlots() > 0) then
									TyGearPrint("TyGear: Removing the two-hander to equip the off-hand", 1)
									PickupInventoryItem(INVSLOT_MAINHAND)
									TyGearPutItemInEmptyBagSlot()
									curAction.removeMainHandFirst = nil
									curAction.waitingOnEmptyMainHand = 1
								else
									TyGearPrint("TyGear: Cannot equip the off-hand because bags are too full to remove the two-hander", 0)
									curAction.t = nil
									queueQueueRebuild = 1
								end
							elseif (curAction.waitingOnEmptyMainHand and not TyGearEquippedItems[INVSLOT_MAINHAND].info.empty) then
								TyGearUpdateEquippedItem(INVSLOT_MAINHAND)
							elseif (curAction.waitingOnEmptyMainHand and TyGearEquippedItems[INVSLOT_MAINHAND].info.empty) then
								TyGearPrint("TyGear: Main hand detected to be clear.  Equipping now.", 1)
								curAction.waitingOnEmptyMainHand = nil
							elseif (curAction.ensuringEquipped) then
								-- TyGearPrint("checking whether equipped: "..curAction.info.link,3)
								local mainReady = (GetInventoryItemID("player", curAction.replaceSlot) == curAction.info.id)
									and not (curAction.reagentEquip and TyGearSlotIsKnownNormalBag(curAction.replaceSlot))
								local pairReady = (not curAction.pairOffHand) or TyGearEquipHandMatches(curAction.pairOffHand)
								if mainReady and pairReady then
									TyGearFinishEquipAction(curAction, i)
								elseif mainReady and curAction.pairOffHand and not pairReady then
									-- MH landed; retry OH in the same action without a delayed second scan.
									curAction.ensureTicks = (curAction.ensureTicks or 0) + 1
									if (curAction.ensureTicks % 2) == 1 then
										TyGearEquipWeaponHandSpec(curAction.pairOffHand)
									end
									if curAction.ensureTicks >= 40 then
										TyGearPrint("TyGear: Could not equip "..(curAction.pairOffHand.info.link or curAction.pairOffHand.info.name or "that weapon").." into the off-hand.", 0)
										curAction.t = nil
										queueQueueRebuild = 1
									end
								elseif curAction.pairOffHand then
									curAction.ensureTicks = (curAction.ensureTicks or 0) + 1
									if curAction.ensureTicks >= 40 then
										TyGearPrint("TyGear: Could not equip the main-hand/off-hand weapon pair.", 0)
										curAction.t = nil
										queueQueueRebuild = 1
									end
								elseif curAction.reagentEquip or (curAction.replaceSlot == TyGearReagentBagSlot and curAction.info and (TyGearIsReagentBag(curAction.info) or TyGearUsesReagentBagSlot(curAction.info))) then
									curAction.reagentEquip = true
									local foundSlot
									for _, candidate in ipairs(TyGearReagentBagSlotCandidates()) do
										if not TyGearSlotIsKnownNormalBag(candidate) and TyGearBagSlotNewlyHolds(curAction.info.id, candidate, curAction.bagSnapshot) then
											foundSlot = candidate
											break
										end
									end
									if foundSlot then
										curAction.replaceSlot = foundSlot
										TyGearAdoptReagentBagSlot(foundSlot)
										TyGearFinishEquipAction(curAction, i)
									elseif curAction.reagentGaveUp then
										curAction.ensureTicks = (curAction.ensureTicks or 0) + 1
										if curAction.ensureTicks >= 40 then
											TyGearPrint("TyGear: Could not equip "..(curAction.info.link or curAction.info.name or "that bag").." into the reagent bag slot."..TyGearReagentTriedSuffix(curAction.reagentTried), 0)
											curAction.t = nil
											queueQueueRebuild = 1
										end
									else
									local wrong = TyGearFindRegularBagSlotHolding(curAction.info.id, curAction.bagSnapshot)
									if wrong then
										PickupInventoryItem(wrong)
										local landed = TyGearEquipActionBag(curAction, TyGearEnsureEquipPutBackReturn(curAction))
										if landed and not TyGearSlotIsKnownNormalBag(curAction.replaceSlot) and GetInventoryItemID("player", curAction.replaceSlot) == curAction.info.id then
											TyGearFinishEquipAction(curAction, i)
										elseif not landed then
											curAction.reagentGaveUp = 1
											TyGearReturnCursorItem(curAction)
											TyGearPrint("TyGear: Could not equip "..(curAction.info.link or curAction.info.name or "that bag").." into the reagent bag slot."..TyGearReagentTriedSuffix(curAction.reagentTried), 0)
											curAction.t = nil
											queueQueueRebuild = 1
										else
											curAction.ensureTicks = (curAction.ensureTicks or 0) + 1
											if curAction.ensureTicks >= 40 then
												TyGearPrint("TyGear: Could not equip "..(curAction.info.link or curAction.info.name or "that bag").." into the reagent bag slot."..TyGearReagentTriedSuffix(curAction.reagentTried), 0)
												curAction.t = nil
												queueQueueRebuild = 1
											end
										end
									else
										curAction.ensureTicks = (curAction.ensureTicks or 0) + 1
										if curAction.ensureTicks >= 40 then
											TyGearPrint("TyGear: Could not equip "..(curAction.info.link or curAction.info.name or "that bag").." into the reagent bag slot."..TyGearReagentTriedSuffix(curAction.reagentTried), 0)
											curAction.t = nil
											queueQueueRebuild = 1
										end
									end
									end
								elseif TyGearGetContainerForEquippedBagSlot(curAction.replaceSlot) then
									curAction.ensureTicks = (curAction.ensureTicks or 0) + 1
									if curAction.ensureTicks >= 40 then
										TyGearPrint("TyGear: Could not equip "..(curAction.info.link or curAction.info.name or "that bag").." into the "..TyGearBagEquipSlotName(curAction.replaceSlot).."."..TyGearReagentTriedSuffix(curAction.reagentTried), 0)
										curAction.t = nil
										queueQueueRebuild = 1
									end
								end
							elseif curAction.pairOffHand then
								-- Equip MH and OH back-to-back in one action (no staggered refresh).
								local mhSpec = curAction
								local ohSpec = curAction.pairOffHand
								local mhFromOh = mhSpec.fromEquippedSlot == INVSLOT_OFFHAND
								local ohFromMh = ohSpec.fromEquippedSlot == INVSLOT_MAINHAND
								local landed
								if mhFromOh and not ohFromMh then
									landed = TyGearEquipWeaponHandSpec(mhSpec)
									if landed then landed = TyGearEquipWeaponHandSpec(ohSpec) end
								elseif ohFromMh and not mhFromOh then
									landed = TyGearEquipWeaponHandSpec(ohSpec)
									if landed then landed = TyGearEquipWeaponHandSpec(mhSpec) end
								else
									landed = TyGearEquipWeaponHandSpec(mhSpec)
									if landed then
										if ohFromMh and CursorHasItem and CursorHasItem() then
											TyGearPlaceCursorItem(INVSLOT_OFFHAND, ohSpec.info)
										else
											landed = TyGearEquipWeaponHandSpec(ohSpec)
										end
									end
								end
								if landed then
									curAction.ensuringEquipped = 1
									curAction.fromEquippedSlot = nil
									ohSpec.fromEquippedSlot = nil
								else
									curAction.attempts = (curAction.attempts or 0) + 1
									if curAction.attempts >= 3 then
										TyGearPrint("TyGear: Could not equip the main-hand/off-hand weapon pair.", 0)
										curAction.t = nil
										queueQueueRebuild = 1
									else
										curAction.t = GetTime() + 0.05
									end
								end
							elseif curAction.fromEquippedSlot then
								-- Already worn (bag slot or the other weapon hand); move it to the slot it belongs in.
								local sourceSlot = curAction.fromEquippedSlot
								local wantedID = curAction.info and curAction.info.id
								local isWeaponHandMove = (sourceSlot == INVSLOT_MAINHAND or sourceSlot == INVSLOT_OFFHAND
									or curAction.replaceSlot == INVSLOT_MAINHAND or curAction.replaceSlot == INVSLOT_OFFHAND)
								if wantedID and GetInventoryItemID and GetInventoryItemID("player", sourceSlot) ~= wantedID then
									local foundSlot
									if isWeaponHandMove then
										local opposite = TyGearGetOppositeHandSlot(sourceSlot)
											or TyGearGetOppositeHandSlot(curAction.replaceSlot)
										if opposite and GetInventoryItemID("player", opposite) == wantedID then
											foundSlot = opposite
										else
											for _, slot in ipairs(WEAPON_HAND_SLOTS) do
												if GetInventoryItemID("player", slot) == wantedID then
													foundSlot = slot
													break
												end
											end
										end
									else
										for slot = 31, 34 do
											if GetInventoryItemID("player", slot) == wantedID then
												foundSlot = slot
												break
											end
										end
										if not foundSlot then
											for slot = 20, 23 do
												if GetInventoryItemID("player", slot) == wantedID then
													foundSlot = slot
													break
												end
											end
										end
									end
									if foundSlot then
										sourceSlot = foundSlot
									end
								end
								curAction.reagentSourceSlot = sourceSlot
								PickupInventoryItem(sourceSlot)
								local landed = TyGearEquipActionBag(curAction, TyGearEnsureEquipPutBackSource(curAction))
								if landed then
									curAction.ensuringEquipped = 1
									curAction.fromEquippedSlot = nil
								else
									local triedSuffix = TyGearReagentTriedSuffix(curAction.reagentTried)
									curAction.reagentTried = nil
									curAction.attempts = (curAction.attempts or 0) + 1
									if curAction.attempts >= 3 then
										local slotName = isWeaponHandMove and (curAction.replaceSlot == INVSLOT_OFFHAND and "off-hand" or "main hand")
											or TyGearBagEquipSlotName(curAction.replaceSlot)
										TyGearPrint("TyGear: Could not move "..(curAction.info.link or curAction.info.name or "that item").." into the "..slotName.."."..triedSuffix, 0)
										curAction.t = nil
										queueQueueRebuild = 1
									else
										curAction.t = GetTime() + 0.05
									end
								end
							else
								if ((not curAction.container) or (not curAction.slot))
								and curAction.info and curAction.info.itemLocation or (curAction.info.item and curAction.info.item.GetItemLocation and curAction.info.item:HasItemLocation()) then
									local itemLocation = curAction.info.itemLocation or curAction.info.item:GetItemLocation()
									curAction.container, curAction.slot = itemLocation:GetBagAndSlot()
								end
								-- Equipping an earlier bag shifts later bag/slot indexes; re-find by item id.
								TyGearRefreshActionBagLocation(curAction)
								if (not curAction.container) or (not curAction.slot) then
									TyGearBrokenAction = curAction
									TyGearPrint("Error: The current equip action has either no container or no slot! This should never happen, so it must be a bug. It's now been saved to global variable TyGearBrokenAction, so try \"/dump TyGearBrokenAction\" and send the output to the TyGear author.",0)
									curAction.t = nil
									queueQueueRebuild = 1
								--everything below needs the container and slot, so it only runs when both are known
								-- prevent equip error when bag is replacing the bag it's inside
								elseif TyGearGetContainerForEquippedBagSlot(curAction.replaceSlot)
								and curAction.container == TyGearGetContainerForEquippedBagSlot(curAction.replaceSlot) then
									if not curAction.movedOutOfBag then
										local destBag, destSlot
										for b = 0, NUM_BAG_SLOTS do
											if b ~= curAction.container then
												local freeSlots, bagType = GetContainerNumFreeSlots(b)
												if bagType == 0 and freeSlots > 0 then
													local slotMax = GetContainerNumSlots(b)
													for s = 1, slotMax do
														if not TyGearGetContainerItemInfo(b, s) then
															destBag = b
															destSlot = s
															break
														end
													end
													if destBag then break end
												end
											end
										end
										if destBag then
											PickupContainerItem(curAction.container, curAction.slot)
											PickupContainerItem(destBag, destSlot)
											curAction.container = destBag
											curAction.slot = destSlot
											curAction.movedOutOfBag = true
										else
											TyGearPrint("TyGear: Cannot equip bag because there is no empty slot in another bag to move it to.", 0)
											curAction.t = nil
											queueQueueRebuild = 1
										end
									else
										TyGearRefreshActionBagLocation(curAction)
										PickupContainerItem(curAction.container, curAction.slot)
										local landed = TyGearEquipActionBag(curAction, TyGearEnsureEquipPutBackBag(curAction))
										if landed then
											curAction.ensuringEquipped = 1
											curAction.movedOutOfBag = nil
										else
											curAction.ensuringEquipped = nil
											curAction.movedOutOfBag = nil
											local triedSuffix = TyGearReagentTriedSuffix(curAction.reagentTried)
											curAction.reagentTried = nil
											curAction.attempts = (curAction.attempts or 0) + 1
											if curAction.attempts >= 3 then
												TyGearPrint("TyGear: Could not equip "..(curAction.info.link or curAction.info.name or "that bag").." into the "..TyGearBagEquipSlotName(curAction.replaceSlot).."."..triedSuffix, 0)
												curAction.t = nil
												queueQueueRebuild = 1
											else
												curAction.t = GetTime() + 0.5
											end
										end
									end
								else
									TyGearRefreshActionBagLocation(curAction)
									PickupContainerItem(curAction.container, curAction.slot)
									local landed = TyGearEquipActionBag(curAction, TyGearEnsureEquipPutBackBag(curAction))
									if landed then
										curAction.ensuringEquipped = 1
									else
										local triedSuffix = TyGearReagentTriedSuffix(curAction.reagentTried)
										curAction.reagentTried = nil
										curAction.attempts = (curAction.attempts or 0) + 1
										if curAction.attempts >= 3 then
											TyGearPrint("TyGear: Could not equip "..(curAction.info.link or curAction.info.name or "that bag").." into the "..TyGearBagEquipSlotName(curAction.replaceSlot).."."..triedSuffix, 0)
											curAction.t = nil
											queueQueueRebuild = 1
										else
											curAction.t = GetTime() + 0.5
										end
									end
								end
							end
						else
							curAction.t = nil
							queueQueueRebuild = 1
						end
					end
				elseif curAction.t and (curAction.action == "scan") then
					if (GetTime() > curAction.t) then
						TyGearConsiderAllItems()
						if not TyGearSomeItemDataIsMissing then
							curAction.t = nil
							queueQueueRebuild = 1
							TyGearQueueVendorJunkRefresh()
							TyGearQueueUpgradeRefresh()
						end
					end
				elseif curAction.t and (curAction.action == "sellgreys") then
					if (GetTime() > curAction.t) then
						curAction.t = nil
						queueQueueRebuild = 1
						if greySelling then TyGearSellGreysTick() end
					end
				elseif curAction.t and (curAction.action == "vendorjunk" or curAction.action == "upgrade") then
					if (GetTime() > curAction.t) then
						-- Coalesce vendorjunk + upgrade into one shared BestItems/upgrade bag walk.
						local doJunk, doUpgrade
						local now = GetTime()
						for j = 1, queuedActionCount do
							local other = TyGearActionQueue[j]
							if other.t and other.t <= now then
								if other.action == "vendorjunk" then doJunk = true end
								if other.action == "upgrade" then doUpgrade = true end
							end
						end
						if doUpgrade then
							TyGearRefreshUpgradeMarks()
						end
						if doJunk then
							-- BestItems already refreshed by upgrade when dirty; avoid a second rebuild.
							TyGearRefreshVendorJunkMarks()
						elseif not doUpgrade then
							-- Should not happen; defensive.
							if curAction.action == "vendorjunk" then
								TyGearRefreshVendorJunkMarks()
							else
								TyGearRefreshUpgradeMarks()
							end
						end
						for j = 1, queuedActionCount do
							local other = TyGearActionQueue[j]
							if other.t and other.t <= now
							and (other.action == "vendorjunk" or other.action == "upgrade") then
								other.t = nil
							end
						end
						queueQueueRebuild = 1
					end
				end
			end
		end
		if queueQueueRebuild then
			local writeIndex = 1
			for readIndex = 1, #TyGearActionQueue do
				local curAction = TyGearActionQueue[readIndex]
				if curAction.t then
					TyGearActionQueue[writeIndex] = curAction
					writeIndex = writeIndex + 1
				end
			end
			for i = writeIndex, #TyGearActionQueue do
				TyGearActionQueue[i] = nil
			end
			queueQueueRebuild = nil
			TyGearStopMainLoopIfIdle()
		end
	end
end


-- tygear-gamepad-options:begin
function TyGearMarkOptionsGamepadFocus(frame, depth, seen)
	if type(frame) ~= "table" or (depth or 0) > 8 then return end
	seen = seen or {}
	if seen[frame] then return end
	seen[frame] = true
	if frame.GetObjectType and SmartNavigation_MarkFrameFocusable then
		local ok, kind = pcall(frame.GetObjectType, frame)
		if ok and TyGearOptionsGamepadFocusableKind(kind) then
			pcall(SmartNavigation_MarkFrameFocusable, frame)
		end
	end
	if frame.GetChildren then
		-- Reuse a scratch array instead of allocating { frame:GetChildren() } per node.
		local scratch = seen._tyGearChildScratch
		if not scratch then
			scratch = {}
			seen._tyGearChildScratch = scratch
		end
		local function capture(...)
			local n = select("#", ...)
			for i = 1, n do
				scratch[i] = select(i, ...)
			end
			for i = n + 1, #scratch do
				scratch[i] = nil
			end
			return n
		end
		local childrenOk, childCount = pcall(function()
			return capture(frame:GetChildren())
		end)
		if childrenOk and type(childCount) == "number" then
			for i = 1, childCount do
				local child = scratch[i]
				if child then
					TyGearMarkOptionsGamepadFocus(child, (depth or 0) + 1, seen)
				end
			end
		end
	end
end

-- Right-stick scroll for Settings canvas pages. Do not point Forever's smart-nav
-- scroll target at an addon ScrollFrame: that stores a tainted frame on the panel
-- info and bag close then hits SetPreferredGamepadInteractTarget.
function TyGearBindOptionsScrollToGamepad(scrollFrame)
	if type(scrollFrame) ~= "table" or not scrollFrame.HookScript then return end
	if scrollFrame.tyGearGamepadScroll then return end
	scrollFrame.tyGearGamepadScroll = true
	scrollFrame.tyGearStickScrollSpeed = 0

	local function markFocus()
		if not TyGearGamepadUIEnabled() then return end
		local child = scrollFrame.GetScrollChild and scrollFrame:GetScrollChild()
		TyGearMarkOptionsGamepadFocus(child or scrollFrame, 0)
	end

	local function maxStickSpeed()
		if GetCVarNumberOrDefault then
			local ok, value = pcall(GetCVarNumberOrDefault, "SmartNavigationScrollSpeed")
			if ok and type(value) == "number" and value > 0 then return value end
		end
		return 600
	end

	local function onStick(self, stick, x, y)
		if not TyGearGamepadUIEnabled() then
			self.tyGearStickScrollSpeed = 0
			return true
		end
		if not TyGearOptionsGamepadIsRightStick(stick) then
			return true
		end
		self.tyGearStickScrollSpeed = TyGearOptionsGamepadStickScrollSpeed(y, maxStickSpeed())
		-- false = handled, so Forever's camera zoom does not also eat the stick while settings are open.
		return false
	end

	local function onUpdate(self, elapsed)
		local speed = self.tyGearStickScrollSpeed
		if not speed or speed == 0 then return end
		if not (self.GetVerticalScroll and self.SetVerticalScroll and self.GetVerticalScrollRange) then
			return
		end
		local current = self:GetVerticalScroll() or 0
		local maxOffset = self:GetVerticalScrollRange() or 0
		local nextOffset = TyGearOptionsGamepadScrollOffset(current, speed, elapsed, maxOffset)
		if nextOffset ~= current then
			self:SetVerticalScroll(nextOffset)
		end
	end

	if scrollFrame.EnableGamePadStick then
		pcall(scrollFrame.EnableGamePadStick, scrollFrame, true)
	end
	if scrollFrame.SetScript then
		scrollFrame:SetScript("OnGamepadStick", onStick)
	end
	scrollFrame:HookScript("OnUpdate", onUpdate)
	scrollFrame:HookScript("OnShow", markFocus)
	scrollFrame:HookScript("OnHide", function(self)
		self.tyGearStickScrollSpeed = 0
	end)
	if scrollFrame.IsShown and scrollFrame:IsShown() then
		markFocus()
	end
end
-- tygear-gamepad-options:end

function TyGearSetupGamepad()
	if not IS_WOW_FOREVER then return end
	for _, name in ipairs({
		"TyGearOptionsMenuScrollFrame",
		"TyGearIgnoredGearListMenuScrollFrame",
		"TyGearKeepListMenuScrollFrame",
		"TyGearNeedListMenuScrollFrame",
		"TyGearGreedListMenuScrollFrame",
		"TyGearPersonalStatWeightsMenuScrollFrame",
	}) do
		TyGearBindOptionsScrollToGamepad(_G[name])
	end
end

-- Retries cover footers created when the UI panel addon finishes loading.
-- The calls stay off PLAYER_ENTERING_WORLD so they are not inside settings load.
function TyGearScheduleGamepadSetup()
	if not IS_WOW_FOREVER or TyGearGamepadSetupScheduled then return end
	TyGearGamepadSetupScheduled = true
	if not (C_Timer and C_Timer.After) then return end
	C_Timer.After(0, TyGearSetupGamepad)
	C_Timer.After(1, TyGearSetupGamepad)
	C_Timer.After(5, TyGearSetupGamepad)
end
