-- Forever Complete Builder Export
-- Type /fcb (out of combat). A window opens with your character as text.
-- Press Ctrl+C, then on the website choose "Import from game" and paste.
-- Nothing is sent anywhere: WoW addons can't reach the internet.

local SLOTS = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19 }

local function try(fn, ...)
  if type(fn) ~= "function" then return end
  local r = { pcall(fn, ...) }
  if r[1] then return select(2, unpack(r)) end
end

local GetStats = (C_Item and C_Item.GetItemStats) or GetItemStats

local function statText(link)
  local t = try(GetStats, link)
  if type(t) ~= "table" then return "" end
  local out = {}
  for k, v in pairs(t) do
    if type(k) == "string" and type(v) == "number" then out[#out + 1] = k .. "=" .. v end
  end
  table.sort(out)
  return table.concat(out, ",")
end

local function enchantText(slot)
  if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return "" end
  local data = try(C_TooltipInfo.GetInventoryItem, "player", slot)
  if type(data) ~= "table" or type(data.lines) ~= "table" then return "" end
  for _, line in ipairs(data.lines) do
    local s = line.leftText
    if type(s) == "string" then
      local e = s:match("^Enchanted: (.+)")
      if e then return (e:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    end
  end
  return ""
end

local function addTalents(out)
  local tabs = try(GetNumTalentTabs) or 0
  for t = 1, tabs do
    local a, b, c, d, e = try(GetTalentTabInfo, t)
    local name, pts
    if type(a) == "string" then name, pts = a, c else name, pts = b, e end
    out[#out + 1] = ("tree\t%d\t%s\t%s"):format(t, tostring(name or ""), tostring(pts or 0))
    local n = try(GetNumTalents, t) or 0
    for i = 1, n do
      local tname, _, tier, col, rank = try(GetTalentInfo, t, i)
      if type(tname) == "string" and type(rank) == "number" and rank > 0 then
        out[#out + 1] = ("talent\t%d\t%s\t%d\t%s\t%s"):format(t, tname, rank, tostring(tier or ""), tostring(col or ""))
      end
    end
  end
end

local function build()
  local out = { "FCB1" }
  local _, classFile = UnitClass("player")
  local _, raceFile = UnitRace("player")
  out[#out + 1] = "class\t" .. tostring(classFile or "")
  out[#out + 1] = "race\t" .. tostring(raceFile or "")
  out[#out + 1] = "level\t" .. tostring(UnitLevel("player") or 0)
  out[#out + 1] = "name\t" .. tostring(UnitName("player") or "")
  addTalents(out)
  for _, s in ipairs(SLOTS) do
    local link = GetInventoryItemLink("player", s)
    if link then
      local id, ench = link:match("item:(%d+):?(%d*)")
      local name = link:match("%[(.-)%]") or ""
      out[#out + 1] = ("item\t%d\t%s\t%s\t%s\t%s\t%s"):format(s, id or "", ench or "", name, enchantText(s), statText(link))
    end
  end
  return table.concat(out, "\n")
end

local frame
local function show()
  if InCombatLockdown() then
    print("|cffffd100Forever Complete Builder:|r leave combat first, then type /fcb again.")
    return
  end
  if not frame then
    frame = CreateFrame("Frame", "FCBExportFrame", UIParent, "BackdropTemplate")
    frame:SetSize(540, 380)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetBackdrop({
      bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
      tile = true, tileSize = 32, edgeSize = 32,
      insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)
    title:SetText("Forever Complete Builder")
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOP", title, "BOTTOM", 0, -6)
    hint:SetText("Press Ctrl+C to copy. On the website, click Import from game and paste.")
    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 22, -58)
    scroll:SetPoint("BOTTOMRIGHT", -40, 52)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetFontObject(ChatFontNormal)
    box:SetWidth(460)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function() frame:Hide() end)
    box:SetScript("OnTextChanged", function(self, userInput)
      if userInput then self:SetText(frame.text or ""); self:HighlightText() end
    end)
    scroll:SetScrollChild(box)
    frame.box = box
    local close = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    close:SetSize(110, 24)
    close:SetPoint("BOTTOM", 0, 18)
    close:SetText(CLOSE or "Close")
    close:SetScript("OnClick", function() frame:Hide() end)
    tinsert(UISpecialFrames, "FCBExportFrame")
  end
  frame.text = build()
  frame.box:SetText(frame.text)
  frame:Show()
  frame.box:SetFocus()
  frame.box:HighlightText()
end

SLASH_FCBEXPORT1 = "/fcb"
SLASH_FCBEXPORT2 = "/foreverbuilder"
SlashCmdList.FCBEXPORT = show
