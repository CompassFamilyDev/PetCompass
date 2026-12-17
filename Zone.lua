-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Zone tracker: wild pets of the current zone and your collection state.
local ADDON, ns = ...
local L = ns.L
local C = ns.Collection
local S = ns.Style

local MAX_ROWS = 16
local ROW_H = 16
local frame, rows

local function openInJournal(speciesID)
  if not C_AddOns.IsAddOnLoaded("Blizzard_Collections") then C_AddOns.LoadAddOn("Blizzard_Collections") end
  if not (CollectionsJournal and CollectionsJournal:IsShown()) then
    ToggleCollectionsJournal(COLLECTIONS_JOURNAL_TAB_INDEX_PETS or 2)
  end
  if PetJournal_SelectSpecies then pcall(PetJournal_SelectSpecies, PetJournal, speciesID) end
end

local function createFrame()
  frame = S.Frame(UIParent, S.BG, S.BORDER, "PetCompassZoneFrame")
  frame:SetSize(236, 40)
  frame:SetFrameStrata("LOW")
  ns.MakeMovable(frame, ns.db.zone, true)
  ns.RestorePos(frame, ns.db.zone, "RIGHT", "RIGHT", -60, 120)

  frame.accent = frame:CreateTexture(nil, "ARTWORK")
  frame.accent:SetTexture(S.WHITE)
  frame.accent:SetVertexColor(unpack(S.ACCENT))
  frame.accent:SetHeight(2)
  frame.accent:SetPoint("TOPLEFT", 1, -1)
  frame.accent:SetPoint("TOPRIGHT", -1, -1)

  frame.header = S.Text(frame, 12)
  frame.header:SetPoint("TOPLEFT", 10, -9)
  frame.header:SetPoint("RIGHT", -50, 0)
  frame.count = S.Text(frame, 11, S.ACCENT)
  frame.count:SetPoint("TOPRIGHT", -10, -10)
  frame.count:SetJustifyH("RIGHT")
  frame.bar = S.Bar(frame, 3)
  frame.bar:SetPoint("TOPLEFT", 10, -27)
  frame.bar:SetPoint("TOPRIGHT", -10, -27)

  rows = {}
  for i = 1, MAX_ROWS do
    local r = CreateFrame("Button", nil, frame)
    r:SetSize(216, ROW_H)
    r:SetPoint("TOPLEFT", 10, -36 - (i - 1) * ROW_H)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(14, 14)
    r.icon:SetPoint("LEFT")
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.text = S.Text(r, 11)
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.text:SetPoint("RIGHT", -44, 0)
    r.state = S.Text(r, 10, S.DIM)
    r.state:SetPoint("RIGHT")
    r.state:SetJustifyH("RIGHT")
    r:RegisterForClicks("LeftButtonUp")
    r:SetScript("OnClick", function(self)
      if not self.speciesID or ns.LinkClick(self.speciesID) then return end
      openInJournal(self.speciesID)
    end)
    r:SetScript("OnEnter", function(self)
      local s = self.speciesID and C.species[self.speciesID]
      if not s then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine(s.name, 1, 1, 1)
      GameTooltip:AddLine(ns.FamilyIconString(s.petType) .. " " .. ns.FamilyName(s.petType))
      GameTooltip:AddLine(s.source, 0.8, 0.8, 0.8, true)
      GameTooltip:AddLine(L.WOWHEAD_TIP, 0.5, 0.5, 0.5)
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    rows[i] = r
  end
end

local function update()
  if not ns.db then return end
  if not frame then createFrame() end
  if ns.db.zone.shown then C:Need() end

  if not ns.db.zone.shown or not C.speciesReady or C_PetBattles.IsInBattle() then
    frame:Hide()
    return
  end

  local names = C:CurrentZoneNames()
  local list = C:GetZoneSpecies(names, C_Map.GetBestMapForUnit("player"))
  if #list == 0 then frame:Hide() return end

  local have, shown = 0, 0
  for _, id in ipairs(list) do
    local o = C:GetOwned(id)
    if o then have = have + 1 end
    if not (ns.db.zone.onlyMissing and o) and shown < MAX_ROWS then
      shown = shown + 1
      local r = rows[shown]
      local s = C.species[id]
      r.speciesID = id
      r.icon:SetTexture(s.icon)
      r.icon:SetDesaturated(not o)
      if o then
        r.text:SetText(s.name)
        r.text:SetTextColor(S.QualityColor(o.best))
        r.state:SetText(("%d/3"):format(o.count))
        r.state:SetTextColor(unpack(S.DIM))
      else
        r.text:SetText(s.name)
        r.text:SetTextColor(0.55, 0.57, 0.62)
        r.state:SetText(L.MISSING)
        r.state:SetTextColor(unpack(S.RED))
      end
      r:Show()
    end
  end
  for i = shown + 1, MAX_ROWS do rows[i]:Hide() end

  frame.header:SetText(names[1] or "?")
  frame.count:SetText(("%d/%d"):format(have, #list))
  frame.bar:SetValue(have / #list)
  frame:SetHeight(44 + shown * ROW_H)
  frame:Show()
end
ns.UpdateZone = update

ns:Listen("COLLECTION_UPDATED", update)
ns:Listen("SETTINGS_CHANGED", update)
ns:Listen("SPAWNS_CHANGED", update)
ns:On("ZONE_CHANGED_NEW_AREA", update)
ns:On("ZONE_CHANGED", update)
ns:On("PET_BATTLE_OPENING_START", update)
ns:On("PET_BATTLE_CLOSE", function() C_Timer.After(0.5, update) end)
