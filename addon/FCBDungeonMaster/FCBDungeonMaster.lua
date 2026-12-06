-- FCB Dungeon Master (Forever Complete Builder)
-- Opens by itself when you enter a dungeon. /dm to show or hide.
--  * Run timer, kills, boss kills, deaths, and a history of your last runs
--  * Loot log that marks drops that are upgrades for YOUR talent build
--  * Loot options (uses Auto Loot Roller): Need on upgrades, Greed on anything
--    you can't equip, junk greys so you can skin

local ADDON = ...
local DM = {}
_G.FCBDungeonMaster = DM

local DEFAULTS = { autoOpen = true, point = nil, history = {} }
local run -- current run

local function db() return FCBDungeonMasterDB end
local function ALR() return _G.AutoLootRoller end
local function say(m) print("|cffff8000Dungeon Master:|r " .. m) end

local function fmtTime(s)
  s = math.floor(s or 0)
  return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------
local frame, lines, logLines, checks = nil, {}, {}, {}

local function newLine(parent, y, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  fs:SetPoint("TOPLEFT", 16, y); fs:SetWidth(268); fs:SetJustifyH("LEFT")
  return fs
end

local function refresh()
  if not frame or not frame:IsShown() then return end
  if run then
    lines.title:SetText(run.zone)
    lines.timer:SetText("Time: " .. fmtTime(GetTime() - run.start) ..
      "    Kills: " .. run.kills .. "    Bosses: " .. run.bosses .. "    Deaths: " .. run.deaths)
  else
    lines.title:SetText("Not in a dungeon")
    local last = db().history[1]
    lines.timer:SetText(last and ("Last run: " .. last.zone .. " " .. fmtTime(last.time) .. ", " .. last.bosses .. " bosses") or "")
  end
  local alr = ALR()
  lines.spec:SetText(alr and ("Upgrades judged for: " .. select(2, alr.GetWeights())) or "|cffff5555Install Auto Loot Roller for the loot options.|r")
  local log = run and run.loot or {}
  for i = 1, #logLines do
    local e = log[#log - i + 1]
    logLines[i]:SetText(e and ((e.up and "|cff00ff00UPGRADE|r " or "") .. e.link .. (e.who and (" |cff999999" .. e.who .. "|r") or "")) or "")
  end
end

local function build()
  frame = CreateFrame("Frame", "FCBDungeonMasterFrame", UIParent, "BackdropTemplate")
  frame:SetSize(300, 380)
  frame:SetPoint("RIGHT", -60, 60)
  frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
  frame:SetClampedToScreen(true)
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    db().point = { p, rp, x, y }
  end)
  frame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 } })
  frame:SetBackdropColor(0.05, 0.05, 0.1, 0.9)

  local x = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  x:SetPoint("TOPRIGHT", 2, 2)

  lines.title = newLine(frame, -12, "GameFontNormal")
  lines.timer = newLine(frame, -32)

  local h = newLine(frame, -54, "GameFontNormalSmall"); h:SetText("Loot options")
  local alrDB = function() return AutoLootRollerDB end
  local opts = {
    { "Need on upgrades for my build", "needUpgrades" },
    { "Greed on anything I can't equip", "greedUnusable" },
    { "Junk greys so I can skin (bags nearly full)", "junkForSkin" },
  }
  local y = -68
  for _, o in ipairs(opts) do
    local cb = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", 10, y); cb:SetSize(24, 24)
    local fs = cb.Text or cb.text or cb:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject("GameFontHighlightSmall"); fs:ClearAllPoints(); fs:SetPoint("LEFT", cb, "RIGHT", 2, 0); fs:SetText(o[1])
    cb:SetScript("OnShow", function(self)
      local d = alrDB(); self:SetEnabled(d ~= nil); self:SetChecked(d and d[o[2]] and true or false)
    end)
    cb:SetScript("OnClick", function(self) local d = alrDB(); if d then d[o[2]] = self:GetChecked() and true or false end end)
    checks[#checks + 1] = cb
    y = y - 22
  end
  lines.spec = newLine(frame, y - 2)
  y = y - 20

  local more = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  more:SetSize(84, 20); more:SetPoint("TOPLEFT", 14, y); more:SetText("More…")
  more:SetScript("OnClick", function() if ALR() then ALR().Toggle() end end)
  local ready = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  ready:SetSize(90, 20); ready:SetPoint("LEFT", more, "RIGHT", 4, 0); ready:SetText("Ready check")
  ready:SetScript("OnClick", function() DoReadyCheck() end)
  local reset = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  reset:SetSize(84, 20); reset:SetPoint("LEFT", ready, "RIGHT", 4, 0); reset:SetText("Reset inst.")
  reset:SetScript("OnClick", function() ResetInstances() end)
  y = y - 30

  local lh = newLine(frame, y, "GameFontNormalSmall"); lh:SetText("Loot this run (newest first)")
  y = y - 16
  for i = 1, 10 do logLines[i] = newLine(frame, y); y = y - 15 end

  frame:SetScript("OnUpdate", function(self, el)
    self.t = (self.t or 0) + el
    if self.t > 1 then self.t = 0; refresh() end
  end)
  frame:SetScript("OnShow", refresh)
  if db().point then
    local p = db().point
    frame:ClearAllPoints(); frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  end
  frame:Hide()
end

function DM.Toggle(show)
  if not frame then build() end
  if show == nil then show = not frame:IsShown() end
  frame:SetShown(show)
end

---------------------------------------------------------------------------
-- Run tracking
---------------------------------------------------------------------------
local function endRun()
  if not run then return end
  local h = db().history
  table.insert(h, 1, { zone = run.zone, time = GetTime() - run.start, kills = run.kills,
    bosses = run.bosses, deaths = run.deaths, date = date("%Y-%m-%d %H:%M") })
  while #h > 20 do table.remove(h) end
  if run.bosses > 0 or run.kills > 0 then
    say(("%s done in %s — %d kills, %d bosses, %d deaths."):format(run.zone, fmtTime(GetTime() - run.start), run.kills, run.bosses, run.deaths))
  end
  run = nil
end

local function checkZone()
  local inInstance, kind = IsInInstance()
  if inInstance and kind == "party" then
    local zone = GetInstanceInfo() or GetRealZoneText()
    if not run or run.zone ~= zone then
      endRun()
      run = { zone = zone, start = GetTime(), kills = 0, bosses = 0, deaths = 0, loot = {} }
      if db().autoOpen then DM.Toggle(true) end
    end
  elseif run then
    endRun()
    refresh()
  end
end

local function logLoot(link, who)
  if not run or not link then return end
  local _, _, q = GetItemInfo(link)
  if q and q < 2 then return end -- skip grey/white
  local alr = ALR()
  local up = alr and alr.IsUpgrade(link) or false
  run.loot[#run.loot + 1] = { link = link, who = who, up = up }
  if #run.loot > 40 then table.remove(run.loot, 1) end
  if up and not who then
    say("|cff00ff00upgrade for your build dropped:|r " .. link)
  end
  refresh()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
  "COMBAT_LOG_EVENT_UNFILTERED", "ENCOUNTER_END", "BOSS_KILL", "START_LOOT_ROLL", "CHAT_MSG_LOOT" }) do
  pcall(f.RegisterEvent, f, e)
end
local seenRoll = {}
f:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... == ADDON then
      FCBDungeonMasterDB = FCBDungeonMasterDB or {}
      for k, v in pairs(DEFAULTS) do if FCBDungeonMasterDB[k] == nil then FCBDungeonMasterDB[k] = v end end
    end
  elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    checkZone()
  elseif not run then
    return
  elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
    local _, sub, _, _, _, srcFlags, _, destGUID, _, destFlags = CombatLogGetCurrentEventInfo()
    if sub == "PARTY_KILL" then
      run.kills = run.kills + 1
    elseif sub == "UNIT_DIED" and destFlags and bit.band(destFlags, COMBATLOG_OBJECT_TYPE_PLAYER or 0x400) > 0
      and bit.band(destFlags, (COMBATLOG_OBJECT_AFFILIATION_MINE or 1) + (COMBATLOG_OBJECT_AFFILIATION_PARTY or 2)) > 0 then
      run.deaths = run.deaths + 1
    end
  elseif event == "ENCOUNTER_END" then
    local _, _, _, _, success = ...
    if success == 1 then run.bosses = run.bosses + 1 end
  elseif event == "BOSS_KILL" then
    -- some clients only fire BOSS_KILL; avoid double counting within a few seconds
    if not run.lastBoss or GetTime() - run.lastBoss > 5 then run.bosses = run.bosses + 1 end
    run.lastBoss = GetTime()
  elseif event == "START_LOOT_ROLL" then
    -- a roll started: tell the player right away if it's an upgrade for someone in their build
    local id = ...
    local link = GetLootRollItemLink(id)
    if link and not seenRoll[id] and ALR() and ALR().IsUpgrade(link) then
      seenRoll[id] = true
      say("|cff00ff00up for roll — upgrade for your build:|r " .. link)
    end
  elseif event == "CHAT_MSG_LOOT" then
    local msg, _, _, _, who = ...
    if not msg or not msg:find("receive") then return end -- skip "selected Need/Greed" lines
    local link = msg:match("|c%x+|Hitem:.-|h.-|h|r")
    local mine = msg:find("^You receive") ~= nil
    if link then logLoot(link, mine and nil or (who and who ~= "" and who or "party")) end
  end
end)

SLASH_FCBDUNGEONMASTER1 = "/dm"
SLASH_FCBDUNGEONMASTER2 = "/dungeonmaster"
SLASH_FCBDUNGEONMASTER3 = "/fcbdm"
SlashCmdList.FCBDUNGEONMASTER = function(msg)
  msg = (msg or ""):lower()
  if msg == "auto" then
    db().autoOpen = not db().autoOpen
    say("auto-open in dungeons is now " .. (db().autoOpen and "on" or "off") .. ".")
  elseif msg == "history" then
    for i, h in ipairs(db().history) do
      if i > 10 then break end
      say(("%s  %s  %s, %d kills, %d bosses, %d deaths"):format(h.date or "", h.zone, fmtTime(h.time), h.kills, h.bosses, h.deaths))
    end
  else
    DM.Toggle()
  end
end
