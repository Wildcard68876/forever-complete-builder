-- Auto Loot Roller (Forever Complete Builder)
-- /alr opens the options. /alr weights Str=1,Agi=0.5 sets your own stat weights.
--  * Need on gear that is an upgrade for your talent build
--  * Greed on anything you can't equip
--  * When your bags are almost full, junk grey items so the corpse empties and you can skin it

local ADDON = ...
local ALR = {}
_G.AutoLootRoller = ALR

local DEFAULTS = {
  enabled = true,
  needUpgrades = true,      -- Need on upgrades for your build
  greedUnusable = true,     -- Greed on anything you can't equip
  greedNonUpgrades = false, -- Greed on usable gear that isn't an upgrade
  maxQuality = 3,           -- auto-roll up to Rare (3). Epic (4) stays manual unless raised.
  confirmBoP = true,        -- auto-confirm the Bind on Pickup popup for rolls we made
  junkForSkin = true,       -- when bags are nearly full, junk greys so the corpse empties
  junkSlots = 1,            -- "nearly full" = this many free slots or fewer
  deleteLootedJunk = true,  -- also junk the grey item taken from the corpse
  upgradeMargin = 0,        -- percent better than equipped before it counts as an upgrade
  allowHigherLevel = false, -- count items you can't wear yet (level) as upgrades
  customWeights = nil,      -- table of stat weights that overrides the talent presets
  quiet = false,
}

local function db() return AutoLootRollerDB end
local function say(msg)
  if not db().quiet then print("|cff33ccffAuto Loot Roller:|r " .. msg) end
end

---------------------------------------------------------------------------
-- Stat weights by class and talent tree (tree with the most points)
---------------------------------------------------------------------------
local STATKEY = {
  Str = "ITEM_MOD_STRENGTH_SHORT", Agi = "ITEM_MOD_AGILITY_SHORT", Sta = "ITEM_MOD_STAMINA_SHORT",
  Int = "ITEM_MOD_INTELLECT_SHORT", Spi = "ITEM_MOD_SPIRIT_SHORT", Armor = "RESISTANCE0_NAME",
  AP = "ITEM_MOD_ATTACK_POWER_SHORT", RAP = "ITEM_MOD_RANGED_ATTACK_POWER_SHORT",
  SP = "ITEM_MOD_SPELL_POWER_SHORT", Heal = "ITEM_MOD_SPELL_HEALING_DONE_SHORT",
  Crit = "ITEM_MOD_CRIT_RATING_SHORT", Hit = "ITEM_MOD_HIT_RATING_SHORT",
  Def = "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", Block = "ITEM_MOD_BLOCK_VALUE_SHORT",
  MP5 = "ITEM_MOD_MANA_REGENERATION_SHORT",
}
ALR.STATKEY = STATKEY

local MELEE = { Str = 1, Agi = .6, Sta = .4, AP = .5, Crit = 10, Hit = 10, DPS = 4, Armor = .01 }
local CASTER = { SP = 1, Int = .8, Sta = .4, Spi = .3, Crit = 8, Hit = 10, MP5 = 1 }
local HEALER = { Int = 1, Spi = .5, Sta = .4, Heal = .9, SP = .5, MP5 = 2 }

local PRESETS = {
  WARRIOR = { MELEE, MELEE, { Sta = 1.2, Str = .6, Agi = .6, Armor = .08, Def = 1.5, Block = .4, DPS = 1 } },
  PALADIN = { HEALER,
              { Sta = 1.2, Str = .6, Int = .4, Armor = .06, Def = 1.5, Block = .4, SP = .7, DPS = 1 },
              { Str = 1, Agi = .5, Sta = .4, Int = .3, AP = .5, Crit = 10, Hit = 10, DPS = 4 } },
  HUNTER  = { "all", { Agi = 1, Sta = .4, Int = .3, RAP = .5, AP = .2, Str = .1, Crit = 10, Hit = 10, RDPS = 5, DPS = .5 } },
  ROGUE   = { "all", { Agi = 1, Str = .6, Sta = .4, AP = .5, Crit = 10, Hit = 10, DPS = 4 } },
  PRIEST  = { HEALER, HEALER, { SP = 1, Int = .7, Sta = .5, Spi = .5, Hit = 10, Crit = 6 } },
  SHAMAN  = { CASTER, { Str = 1, Agi = .6, Sta = .4, Int = .3, AP = .5, Crit = 10, Hit = 10, DPS = 4 }, HEALER },
  MAGE    = { "all", CASTER },
  WARLOCK = { "all", { SP = 1, Sta = .7, Int = .6, Spi = .3, Crit = 6, Hit = 10 } },
  DRUID   = { CASTER, { Agi = 1, Str = .8, Sta = .8, Armor = .05, AP = .5, Crit = 10, Hit = 10 }, HEALER },
}

local function mainTree()
  local best, bestPts = 1, -1
  for t = 1, (GetNumTalentTabs and GetNumTalentTabs() or 0) do
    local a, b, c, d, e = GetTalentTabInfo(t)
    local pts = (type(a) == "string") and c or e
    if type(pts) == "number" and pts > bestPts then best, bestPts = t, pts end
  end
  return best, bestPts
end

function ALR.GetWeights()
  if type(db().customWeights) == "table" and next(db().customWeights) then
    return db().customWeights, "custom"
  end
  local _, class = UnitClass("player")
  local p = PRESETS[class] or { "all", MELEE }
  if p[1] == "all" then return p[2], "all trees" end
  local tree, pts = mainTree()
  if pts <= 0 then tree = 1 end
  local name = select(1, GetTalentTabInfo(tree))
  if type(name) ~= "string" then name = select(2, GetTalentTabInfo(tree)) end
  return p[tree] or p[1], tostring(name or ("tree " .. tree))
end

function ALR.ParseWeights(text)
  local w = {}
  for k, v in tostring(text or ""):gmatch("(%a+)%s*=%s*([%d%.]+)") do
    if STATKEY[k] or k == "DPS" or k == "RDPS" then w[k] = tonumber(v) end
  end
  return next(w) and w or nil
end

---------------------------------------------------------------------------
-- What can this class wear / wield (classID 4 armor, 2 weapon)
---------------------------------------------------------------------------
local ARMOR_MAX = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, PRIEST = 1, MAGE = 1, WARLOCK = 1 }
local ARMOR_EXTRA = { WARRIOR = { [6] = true }, PALADIN = { [6] = true, [7] = true }, SHAMAN = { [6] = true, [9] = true }, DRUID = { [8] = true } }
local function set(...) local t = {} for _, v in ipairs({ ... }) do t[v] = true end return t end
local WEAPONS = {
  WARRIOR = set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18),
  PALADIN = set(0, 1, 4, 5, 6, 7, 8),
  HUNTER  = set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18),
  ROGUE   = set(2, 3, 4, 7, 13, 15, 16, 18),
  PRIEST  = set(4, 10, 15, 19),
  SHAMAN  = set(0, 1, 4, 5, 10, 13, 15),
  MAGE    = set(7, 10, 15, 19),
  WARLOCK = set(7, 10, 15, 19),
  DRUID   = set(4, 5, 10, 13, 15),
}

function ALR.CanWear(link)
  if not IsEquippableItem(link) then return false end
  local _, _, _, _, minLevel, _, _, _, equipLoc, _, _, classID, subID = GetItemInfo(link)
  if not classID then return nil end -- not cached yet
  local _, class = UnitClass("player")
  if not db().allowHigherLevel and (minLevel or 0) > UnitLevel("player") then return false end
  if classID == 4 then
    if subID == 0 then return true end
    if subID >= 1 and subID <= 4 then
      local max = ARMOR_MAX[class] or 1
      if (class == "WARRIOR" or class == "PALADIN") and UnitLevel("player") < 40 then max = 3 end
      if (class == "HUNTER" or class == "SHAMAN") and UnitLevel("player") < 40 then max = 2 end
      return subID <= max or equipLoc == "INVTYPE_CLOAK"
    end
    return (ARMOR_EXTRA[class] or {})[subID] or false
  elseif classID == 2 then
    return (WEAPONS[class] or {})[subID] or false
  end
  return true
end

---------------------------------------------------------------------------
-- Scoring and upgrade check
---------------------------------------------------------------------------
local SLOTMAP = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 },
  INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
  INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
  INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16 },
  INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
  INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
  INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
local RANGED = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
local GetStats = (C_Item and C_Item.GetItemStats) or GetItemStats

function ALR.Score(link, weights)
  if not link then return 0 end
  weights = weights or ALR.GetWeights()
  local stats = GetStats(link)
  if type(stats) ~= "table" then return 0 end
  local equipLoc = select(9, GetItemInfo(link))
  local score = 0
  for short, key in pairs(STATKEY) do
    if stats[key] and weights[short] then score = score + stats[key] * weights[short] end
  end
  local dps = stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT
  if dps then
    local w = RANGED[equipLoc] and (weights.RDPS or weights.DPS) or weights.DPS
    score = score + dps * (w or 0)
  end
  return score
end

-- Returns isUpgrade, newScore, equippedScore (nil if item info isn't cached yet)
function ALR.IsUpgrade(link)
  local equipLoc = select(9, GetItemInfo(link))
  if not equipLoc then return nil end
  local slots = SLOTMAP[equipLoc]
  if not slots then return false, 0, 0 end
  local wear = ALR.CanWear(link)
  if wear == nil then return nil end
  if not wear then return false, 0, 0 end
  local w = ALR.GetWeights()
  local new = ALR.Score(link, w)
  local current
  if equipLoc == "INVTYPE_2HWEAPON" then
    current = ALR.Score(GetInventoryItemLink("player", 16), w) + ALR.Score(GetInventoryItemLink("player", 17), w)
  else
    for _, s in ipairs(slots) do
      local sc = ALR.Score(GetInventoryItemLink("player", s), w)
      if not current or sc < current then current = sc end
    end
  end
  current = current or 0
  local margin = 1 + (db().upgradeMargin or 0) / 100
  return new > 0 and new > current * margin, new, current
end

---------------------------------------------------------------------------
-- Rolling
---------------------------------------------------------------------------
local ourRolls = {}
local ROLLNAME = { [1] = "|cff00ff00Need|r", [2] = "|cffffd100Greed|r" }

local function decide(rollID, tries)
  local _, _, _, quality, _, canNeed, canGreed = GetLootRollItemInfo(rollID)
  local link = GetLootRollItemLink(rollID)
  if not link or quality == nil then return end
  if quality > (db().maxQuality or 3) then return end
  local equippable = IsEquippableItem(link)
  local upgrade = false
  if equippable and canNeed then
    upgrade = ALR.IsUpgrade(link)
    if upgrade == nil then
      if (tries or 0) < 10 then C_Timer.After(0.3, function() decide(rollID, (tries or 0) + 1) end) end
      return
    end
  end
  local wearable = equippable and canNeed and ALR.CanWear(link)
  local roll
  if upgrade and db().needUpgrades then
    roll = 1
  elseif (not wearable) and db().greedUnusable and canGreed then
    roll = 2
  elseif wearable and db().greedNonUpgrades and canGreed then
    roll = 2
  end
  if roll then
    ourRolls[rollID] = roll
    RollOnLoot(rollID, roll)
    say(ROLLNAME[roll] .. " on " .. link .. (roll == 1 and " (upgrade for your build)" or ""))
  end
end

---------------------------------------------------------------------------
-- Junk for skinning
---------------------------------------------------------------------------
local CI = C_Container or {}
local GetFree = CI.GetContainerNumFreeSlots or GetContainerNumFreeSlots
local GetSlots = CI.GetContainerNumSlots or GetContainerNumSlots
local GetLink = CI.GetContainerItemLink or GetContainerItemLink
local Pickup = CI.PickupContainerItem or PickupContainerItem
local function GetCount(bag, slot)
  if CI.GetContainerItemInfo then
    local i = CI.GetContainerItemInfo(bag, slot)
    return i and i.stackCount or 1
  end
  return select(2, GetContainerItemInfo(bag, slot)) or 1
end

function ALR.FreeSlots()
  local free = 0
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    local n, family = GetFree(bag)
    if (family or 0) == 0 then free = free + (n or 0) end
  end
  return free
end

local function cheapestJunk(skipID)
  local best, bb, bs
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, (GetSlots(bag) or 0) do
      local link = GetLink(bag, slot)
      if link then
        local _, _, q, _, _, _, _, _, _, _, price = GetItemInfo(link)
        local id = tonumber(link:match("item:(%d+)"))
        if q == 0 and id ~= skipID then
          local v = (price or 0) * GetCount(bag, slot)
          if not best or v < best then best, bb, bs = v, bag, slot end
        end
      end
    end
  end
  return bb, bs
end

local function deleteAt(bag, slot)
  if CursorHasItem() or InCombatLockdown() then return false end
  local link = GetLink(bag, slot)
  Pickup(bag, slot)
  local ok = pcall(DeleteCursorItem)
  if not ok or CursorHasItem() then ClearCursor(); return false end
  say("junked " .. (link or "grey item") .. " to make room")
  return true
end

local pendingJunk = {}

local function onLootOpened()
  local o = db()
  if not o.enabled or not o.junkForSkin then return end
  local items, greysOnCorpse = 0, {}
  for i = 1, GetNumLootItems() do
    if GetLootSlotType(i) == (LOOT_SLOT_ITEM or 1) then
      items = items + 1
      local link = GetLootSlotLink(i)
      local q = link and select(3, GetItemInfo(link))
      if q == 0 then greysOnCorpse[#greysOnCorpse + 1] = i end
    end
  end
  local free = ALR.FreeSlots()
  if items == 0 or free > o.junkSlots then return end
  -- 1) make room by junking the cheapest greys already in the bags
  local need = items - free
  while need > 0 do
    local b, s = cheapestJunk()
    if not b or not deleteAt(b, s) then break end
    need = need - 1
  end
  -- 2) take everything (non-grey first), so the corpse is empty and can be skinned
  local order = {}
  for i = 1, GetNumLootItems() do
    local link = GetLootSlotLink(i)
    local q = link and select(3, GetItemInfo(link))
    if q ~= 0 then table.insert(order, 1, i) else order[#order + 1] = i end
  end
  for _, i in ipairs(order) do
    local link = GetLootSlotLink(i)
    local q = link and select(3, GetItemInfo(link))
    if q == 0 and o.deleteLootedJunk then
      pendingJunk[#pendingJunk + 1] = tonumber(link:match("item:(%d+)"))
    end
    LootSlot(i)
  end
end

local function flushPendingJunk()
  if #pendingJunk == 0 then return end
  if ALR.FreeSlots() > db().junkSlots then wipe(pendingJunk); return end
  local id = table.remove(pendingJunk, 1)
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, (GetSlots(bag) or 0) do
      local link = GetLink(bag, slot)
      if link and tonumber(link:match("item:(%d+)")) == id then deleteAt(bag, slot); return end
    end
  end
end

---------------------------------------------------------------------------
-- Options window
---------------------------------------------------------------------------
function ALR.MakeCheck(parent, label, key, y, tbl)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", 18, y)
  local fs = cb.Text or cb.text or cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:ClearAllPoints(); fs:SetPoint("LEFT", cb, "RIGHT", 2, 0); fs:SetText(label)
  cb:SetScript("OnShow", function(self) self:SetChecked((tbl or db())[key] and true or false) end)
  cb:SetScript("OnClick", function(self) (tbl or db())[key] = self:GetChecked() and true or false end)
  return cb
end

local QUALNAME = { [2] = "Uncommon (green)", [3] = "Rare (blue)", [4] = "Epic (purple)" }
local panel
function ALR.Toggle()
  if not panel then
    panel = CreateFrame("Frame", "AutoLootRollerFrame", UIParent, "BackdropTemplate")
    panel:SetSize(360, 360); panel:SetPoint("CENTER"); panel:SetFrameStrata("DIALOG")
    panel:SetMovable(true); panel:EnableMouse(true); panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving); panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32,
      insets = { left = 11, right = 12, top = 12, bottom = 11 } })
    local t = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); t:SetPoint("TOP", 0, -16); t:SetText("Auto Loot Roller")
    local y = -40
    for _, row in ipairs({
      { "Enabled", "enabled" },
      { "Need on upgrades for my talent build", "needUpgrades" },
      { "Greed on anything I can't equip", "greedUnusable" },
      { "Greed on usable gear that isn't an upgrade", "greedNonUpgrades" },
      { "Auto-confirm Bind on Pickup for my rolls", "confirmBoP" },
      { "Bags nearly full: junk greys so I can skin", "junkForSkin" },
      { "Also junk the grey I just looted", "deleteLootedJunk" },
      { "Count gear I'm not high enough level for", "allowHigherLevel" },
      { "Quiet (no chat messages)", "quiet" },
    }) do ALR.MakeCheck(panel, row[1], row[2], y); y = y - 26 end
    local q = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    q:SetSize(220, 22); q:SetPoint("TOPLEFT", 22, y - 4)
    local function qtext() q:SetText("Auto-roll up to: " .. QUALNAME[db().maxQuality or 3]) end
    q:SetScript("OnShow", qtext)
    q:SetScript("OnClick", function() db().maxQuality = (db().maxQuality or 3) % 4 + 1; if db().maxQuality < 2 then db().maxQuality = 2 end; qtext() end)
    panel.spec = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.spec:SetPoint("TOPLEFT", 22, y - 34); panel.spec:SetWidth(320); panel.spec:SetJustifyH("LEFT")
    local close = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    close:SetSize(100, 22); close:SetPoint("BOTTOM", 0, 16); close:SetText(CLOSE or "Close")
    close:SetScript("OnClick", function() panel:Hide() end)
    tinsert(UISpecialFrames, "AutoLootRollerFrame")
    panel:Hide()
  end
  if panel:IsShown() then panel:Hide() return end
  local _, src = ALR.GetWeights()
  panel.spec:SetText("Upgrades judged for: " .. src .. ". Set your own with /alr weights Str=1,Agi=0.5")
  panel:Show()
end

SLASH_AUTOLOOTROLLER1 = "/alr"
SLASH_AUTOLOOTROLLER2 = "/autolootroller"
SlashCmdList.AUTOLOOTROLLER = function(msg)
  local cmd, rest = (msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "weights" then
    if rest == "" or rest:lower() == "reset" then
      db().customWeights = nil; say("using your talent build's stat weights again.")
    else
      local w = ALR.ParseWeights(rest)
      if w then db().customWeights = w; say("custom stat weights saved.") else say("couldn't read that. Example: /alr weights Str=1,Agi=0.5,Sta=0.4") end
    end
  elseif cmd == "test" then
    local link = rest:match("|H.-|h")
    if link then
      local up, new, cur = ALR.IsUpgrade(rest)
      say(rest .. ": score " .. string.format("%.1f", new or 0) .. " vs equipped " .. string.format("%.1f", cur or 0) .. (up and " — upgrade" or " — not an upgrade"))
    else say("shift-click an item after /alr test") end
  else
    ALR.Toggle()
  end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("START_LOOT_ROLL")
f:RegisterEvent("CONFIRM_LOOT_ROLL")
f:RegisterEvent("LOOT_OPENED")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:SetScript("OnEvent", function(_, event, a1, a2)
  if event == "ADDON_LOADED" and a1 == ADDON then
    AutoLootRollerDB = AutoLootRollerDB or {}
    for k, v in pairs(DEFAULTS) do if AutoLootRollerDB[k] == nil then AutoLootRollerDB[k] = v end end
  elseif not AutoLootRollerDB or not db().enabled then
    return
  elseif event == "START_LOOT_ROLL" then
    decide(a1)
  elseif event == "CONFIRM_LOOT_ROLL" then
    if db().confirmBoP and ourRolls[a1] then
      ConfirmLootRoll(a1, a2)
      StaticPopup_Hide("CONFIRM_LOOT_ROLL")
    end
  elseif event == "LOOT_OPENED" then
    onLootOpened()
  elseif event == "BAG_UPDATE_DELAYED" then
    flushPendingJunk()
  end
end)
