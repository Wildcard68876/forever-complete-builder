-- FCB Layout (Forever Complete Builder)
-- /fcbui opens a box. Paste the layout the website's UI agent gave you, press Apply,
-- then press Reload when asked. /fcbui reset puts Blizzard's frames back.
--
-- Layout text (one setting per line, tab separated), first line FCBUI1:
--   frame  <FrameName>  <point>  <relativePoint>  <x>  <y>  [scale]
--   hide   <FrameName>
--   cvar   <name>  <value>
--   alr    <setting>  <value>      (Auto Loot Roller)
--   dm     <setting>  <value>      (FCB Dungeon Master)
--   weights  Str=1,Agi=0.5,...      (Auto Loot Roller stat weights)
-- Only the frames and settings listed below can be changed.

local ADDON = ...

local FRAMES = {
  PlayerFrame = true, TargetFrame = true, PartyMemberFrame1 = true, MinimapCluster = true,
  ChatFrame1 = true, MainMenuBar = true, MultiBarBottomLeft = true, MultiBarBottomRight = true,
  MultiBarRight = true, MultiBarLeft = true, BuffFrame = true, CastingBarFrame = true,
  QuestWatchFrame = true, DurabilityFrame = true, FCBDungeonMasterFrame = true,
}
local CVARS = {
  uiScale = true, useUiScale = true, showTargetOfTarget = true, lockActionBars = true,
  alwaysShowActionBars = true, autoLootDefault = true, nameplateShowEnemies = true,
  nameplateShowFriends = true, chatBubbles = true, chatBubblesParty = true,
  enableFloatingCombatText = true, statusText = true, statusTextDisplay = true,
  showPartyBackground = true, hidePartyInRaid = true, cameraDistanceMaxZoomFactor = true,
  ShowClassColorInNameplate = true, rotateMinimap = true, autoQuestWatch = true,
}
local ALR_KEYS = {
  enabled = "bool", needUpgrades = "bool", greedUnusable = "bool", greedNonUpgrades = "bool",
  confirmBoP = "bool", junkForSkin = "bool", deleteLootedJunk = "bool", allowHigherLevel = "bool",
  quiet = "bool", maxQuality = "num", junkSlots = "num", upgradeMargin = "num",
}
local DM_KEYS = { autoOpen = "bool" }
local POINTS = { TOPLEFT = 1, TOP = 1, TOPRIGHT = 1, LEFT = 1, CENTER = 1, RIGHT = 1, BOTTOMLEFT = 1, BOTTOM = 1, BOTTOMRIGHT = 1 }

local function say(m) print("|cff66ccffFCB Layout:|r " .. m) end
local function val(kind, v)
  if kind == "bool" then return v == "1" or v == "true" or v == "on" end
  return tonumber(v)
end

-- Parse and check a layout; returns a clean table or nil, error
local function parse(text)
  text = tostring(text or ""):gsub("\r", "")
  local lines = {}
  for l in text:gmatch("[^\n]+") do lines[#lines + 1] = l end
  local first = 1
  while lines[first] and not lines[first]:find("FCBUI1") do first = first + 1 end
  if not lines[first] then return nil, "that doesn't look like an FCB layout (it must start with FCBUI1)." end
  local L = { frames = {}, hide = {}, cvars = {}, alr = {}, dm = {}, skipped = 0 }
  for i = first + 1, #lines do
    local p = {}
    for part in (lines[i] .. "\t"):gmatch("([^\t]*)\t") do p[#p + 1] = part:match("^%s*(.-)%s*$") end
    -- also accept lines separated by several spaces
    if #p < 2 then p = {}; for part in lines[i]:gmatch("%S+") do p[#p + 1] = part end end
    local k = (p[1] or ""):lower()
    if k == "frame" and FRAMES[p[2]] and POINTS[p[3]] and POINTS[p[4]] and tonumber(p[5]) and tonumber(p[6]) then
      local sc = tonumber(p[7])
      if sc then sc = math.max(0.5, math.min(2, sc)) end
      L.frames[p[2]] = { p[3], p[4], tonumber(p[5]), tonumber(p[6]), sc }
    elseif k == "hide" and FRAMES[p[2]] then
      L.hide[p[2]] = true
    elseif k == "cvar" and CVARS[p[2]] and p[3] then
      L.cvars[p[2]] = p[3]
    elseif k == "alr" and ALR_KEYS[p[2]] and p[3] then
      L.alr[p[2]] = val(ALR_KEYS[p[2]], p[3])
    elseif k == "dm" and DM_KEYS[p[2]] and p[3] then
      L.dm[p[2]] = val(DM_KEYS[p[2]], p[3])
    elseif k == "weights" and p[2] then
      L.weights = table.concat(p, ",", 2)
    elseif k ~= "" and not k:find("^#") then
      L.skipped = L.skipped + 1
    end
  end
  return L
end

local function placeFrames(L)
  if InCombatLockdown() then return end
  for name, pos in pairs(L.frames or {}) do
    local f = _G[name]
    if f and f.SetPoint then
      f:ClearAllPoints()
      f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
      if pos[5] and f.SetScale then f:SetScale(pos[5]) end
      if f.SetUserPlaced and f:IsMovable() then pcall(f.SetUserPlaced, f, true) end
    end
  end
  for name in pairs(L.hide or {}) do
    local f = _G[name]
    if f and f.Hide then f:Hide(); if f.SetAlpha then f:SetAlpha(0) end end
  end
end

-- Settings that only need to be written once
local function applySettings(L)
  for k, v in pairs(L.cvars) do pcall(SetCVar, k, v) end
  if next(L.alr) or L.weights then
    if AutoLootRollerDB then
      for k, v in pairs(L.alr) do AutoLootRollerDB[k] = v end
      if L.weights and AutoLootRoller then AutoLootRollerDB.customWeights = AutoLootRoller.ParseWeights(L.weights) end
    else
      say("Auto Loot Roller isn't installed, so its settings were skipped.")
    end
  end
  if next(L.dm) then
    if FCBDungeonMasterDB then
      for k, v in pairs(L.dm) do FCBDungeonMasterDB[k] = v end
      if L.frames.FCBDungeonMasterFrame then
        local p = L.frames.FCBDungeonMasterFrame
        FCBDungeonMasterDB.point = { p[1], p[2], p[3], p[4] }
      end
    else
      say("FCB Dungeon Master isn't installed, so its settings were skipped.")
    end
  end
end

StaticPopupDialogs.FCBLAYOUT_RELOAD = {
  text = "Forever Complete Builder layout applied.\nReload your UI now so every add-on picks it up?",
  button1 = "Reload now", button2 = "Later",
  OnAccept = function() ReloadUI() end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function apply(text)
  if InCombatLockdown() then say("leave combat first.") return end
  local L, err = parse(text)
  if not L then say(err) return end
  FCBLayoutDB.layout = { frames = L.frames, hide = L.hide }
  applySettings(L)
  placeFrames(L)
  local n = 0 for _ in pairs(L.frames) do n = n + 1 end
  local c = 0 for _ in pairs(L.cvars) do c = c + 1 end
  say(("applied: %d frames moved, %d game settings%s."):format(n, c,
    L.skipped > 0 and (", " .. L.skipped .. " lines skipped (not allowed or not understood)") or ""))
  StaticPopup_Show("FCBLAYOUT_RELOAD")
end

---------------------------------------------------------------------------
-- Paste window
---------------------------------------------------------------------------
local win
local function show()
  if not win then
    win = CreateFrame("Frame", "FCBLayoutFrame", UIParent, "BackdropTemplate")
    win:SetSize(540, 380); win:SetPoint("CENTER"); win:SetFrameStrata("DIALOG")
    win:SetMovable(true); win:EnableMouse(true); win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving); win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32,
      insets = { left = 11, right = 12, top = 12, bottom = 11 } })
    local t = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); t:SetPoint("TOP", 0, -18); t:SetText("FCB Layout")
    local h = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); h:SetPoint("TOP", t, "BOTTOM", 0, -6)
    h:SetText("Paste the layout from the website (Ctrl+V), then press Apply.")
    local scroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 22, -58); scroll:SetPoint("BOTTOMRIGHT", -40, 52)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true); box:SetFontObject(ChatFontNormal); box:SetWidth(460); box:SetAutoFocus(true)
    box:SetMaxLetters(20000)
    box:SetScript("OnEscapePressed", function() win:Hide() end)
    scroll:SetScrollChild(box)
    win.box = box
    local ok = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    ok:SetSize(110, 24); ok:SetPoint("BOTTOMRIGHT", win, "BOTTOM", -6, 18); ok:SetText("Apply")
    ok:SetScript("OnClick", function() apply(box:GetText()); win:Hide() end)
    local cancel = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    cancel:SetSize(110, 24); cancel:SetPoint("BOTTOMLEFT", win, "BOTTOM", 6, 18); cancel:SetText(CANCEL or "Cancel")
    cancel:SetScript("OnClick", function() win:Hide() end)
    tinsert(UISpecialFrames, "FCBLayoutFrame")
  end
  win.box:SetText("")
  win:Show()
  win.box:SetFocus()
end

SLASH_FCBLAYOUT1 = "/fcbui"
SLASH_FCBLAYOUT2 = "/fcblayout"
SlashCmdList.FCBLAYOUT = function(msg)
  if (msg or ""):lower() == "reset" then
    FCBLayoutDB.layout = nil
    say("layout cleared.")
    StaticPopup_Show("FCBLAYOUT_RELOAD")
  else
    show()
  end
end

---------------------------------------------------------------------------
-- Re-apply saved frame positions every login (Blizzard resets some frames)
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
local pending = false
ev:SetScript("OnEvent", function(_, event, a1)
  if event == "ADDON_LOADED" and a1 == ADDON then
    FCBLayoutDB = FCBLayoutDB or {}
  elseif event == "PLAYER_ENTERING_WORLD" or (event == "PLAYER_REGEN_ENABLED" and pending) then
    local L = FCBLayoutDB and FCBLayoutDB.layout
    if not L then return end
    if InCombatLockdown() then pending = true return end
    pending = false
    C_Timer.After(1, function() placeFrames(L) end)
  end
end)
