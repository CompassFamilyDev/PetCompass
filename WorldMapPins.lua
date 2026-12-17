-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- World map: pet spawn pins, vendor pins and a PetCompass info panel.
local ADDON, ns = ...
local L = ns.L
local C = ns.Collection
local S = ns.Style

local TEMPLATE = "PetCompassWorldMapPinTemplate"

PetCompassWorldMapPinMixin = CreateFromMixins(MapCanvasPinMixin)

-- SetPassThroughButtons is protected: calling it from addon pins in combat gets blocked
function PetCompassWorldMapPinMixin:SetPassThroughButtons() end

local function circle(tex, owner, inset)
  local mask = owner:CreateMaskTexture()
  mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetPoint("TOPLEFT", inset, -inset)
  mask:SetPoint("BOTTOMRIGHT", -inset, inset)
  tex:SetPoint("TOPLEFT", inset, -inset)
  tex:SetPoint("BOTTOMRIGHT", -inset, inset)
  tex:AddMaskTexture(mask)
end

function PetCompassWorldMapPinMixin:OnLoad()
  self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
  self:SetScalingLimits(1, 1.0, 1.3)
  self.Ring:SetTexture(S.WHITE)
  circle(self.Ring, self, 0)
  circle(self.Icon, self, 2)
end

function PetCompassWorldMapPinMixin:OnAcquired(kind, data, x, y)
  self.kind, self.data, self.x, self.y = kind, data, x, y
  self:SetPosition(x, y)
  if kind == "vendor" then
    self:SetSize(22, 22)
    self.Icon:SetTexture(ns.VENDOR_ICON)
    self.Ring:SetVertexColor(1, 0.82, 0.2)
  else
    self:SetSize(18, 18)
    local s = C.species[data]
    self.Icon:SetTexture(s and s.icon)
    local o = C:GetOwned(data)
    if o then self.Ring:SetVertexColor(S.QualityColor(o.best)) else self.Ring:SetVertexColor(S.RED[1], S.RED[2], S.RED[3]) end
  end
end

function PetCompassWorldMapPinMixin:OnMouseEnter()
  if self.kind == "vendor" then ns.VendorTooltip(self, self.data) return end
  local s = C.species[self.data]
  if not s then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(s.name, 1, 1, 1)
  GameTooltip:AddLine(ns.FamilyIconString(s.petType) .. " " .. ns.FamilyName(s.petType), 0.8, 0.8, 0.8)
  local o = C:GetOwned(self.data)
  if o then
    local r, g, b = S.QualityColor(o.best)
    GameTooltip:AddLine(("%d/3"):format(o.count), r, g, b)
  else
    GameTooltip:AddLine(L.MISSING, S.RED[1], S.RED[2], S.RED[3])
  end
  if s.source and s.source ~= "" then
    GameTooltip:AddLine(s.source, 0.7, 0.7, 0.55, true)
  end
  GameTooltip:AddLine(L.WAYPOINT_TIP, 0.5, 0.5, 0.5)
  GameTooltip:AddLine(L.WOWHEAD_TIP, 0.5, 0.5, 0.5)
  GameTooltip:Show()
end

function PetCompassWorldMapPinMixin:OnMouseLeave()
  GameTooltip:Hide()
end

function PetCompassWorldMapPinMixin:OnMouseUp(button)
  if button ~= "LeftButton" then return end
  if IsShiftKeyDown() then
    if self.kind == "vendor" then
      local npcID
      for id, v in ns.Vendors:All() do if v == self.data then npcID = id break end end
      if npcID then ns.ShowLink("npc", npcID, ns.Vendors:Name(self.data)) end
    else
      ns.LinkClick(self.data)
    end
    return
  end
  local mapID = self:GetMap():GetMapID()
  ns.Vendors:SetWaypoint({ mapID = mapID, x = self.x, y = self.y })
end

---------------------------------------------------------------------------
-- Data provider
---------------------------------------------------------------------------
local provider = CreateFromMixins(MapCanvasDataProviderMixin)

function provider:RemoveAllData()
  self:GetMap():RemoveAllPinsByTemplate(TEMPLATE)
end

function provider:RefreshAllData()
  self:RemoveAllData()
  if not ns.db then return end
  local map = self:GetMap()
  local mapID = map:GetMapID()
  if not mapID then return end
  local onlyMissing = ns.db.map.onlyMissing

  if ns.db.map.world then
    local data = ns.Spawns:Get(mapID)
    for speciesID, list in pairs(data or {}) do
      if C.species[speciesID] and (not onlyMissing or C:IsMissing(speciesID)) then
        local placed = {}
        for _, packed in ipairs(list) do
          local x, y = ns.Spawns.Unpack(packed)
          local near = false
          for _, q in ipairs(placed) do
            if (q[1] - x) ^ 2 + (q[2] - y) ^ 2 < 0.025 ^ 2 then near = true break end
          end
          if not near then
            table.insert(placed, { x, y })
            map:AcquirePin(TEMPLATE, "pet", speciesID, x, y)
          end
        end
      end
    end
  end

  if ns.db.map.vendors then
    for _, v in ns.Vendors:All() do
      if v.mapID == mapID and (not onlyMissing or ns.Vendors:HasMissing(v)) then
        map:AcquirePin(TEMPLATE, "vendor", v, v.x, v.y)
      end
    end
  end
end

---------------------------------------------------------------------------
-- Info panel on the world map
---------------------------------------------------------------------------
local panel
local MAX_LINES = 6
local ROW = 24

local function chip(parent, label, get, set)
  local b = S.Button(parent, label, 62, 18)
  b:SetScript("OnClick", function(self)
    set(not get())
    self:SetSelected(get())
    ns:Fire("SETTINGS_CHANGED")
  end)
  b:SetScript("OnShow", function(self) self:SetSelected(get()) end)
  b:SetSelected(get())
  return b
end

local function buildPanel()
  -- toggle button in the empty strip right of the map's zone dropdowns
  local btn = S.Button(WorldMapFrame, "", 64, 20)
  local anchor = WorldMapFrame.ScrollContainer or WorldMapFrame
  btn:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", -6, 5)
  btn:SetFrameStrata("HIGH")
  btn:SetFrameLevel(WorldMapFrame:GetFrameLevel() + 50)
  btn.icon = btn:CreateTexture(nil, "ARTWORK")
  btn.icon:SetSize(14, 14)
  btn.icon:SetPoint("LEFT", 3, 0)
  btn.icon:SetTexture("Interface\\Icons\\INV_Pet_BattlePetTraining")
  btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  btn:GetFontString():ClearAllPoints()
  btn:GetFontString():SetPoint("LEFT", btn.icon, "RIGHT", 6, 0)
  S.Tooltip(btn, "PetCompass")

  panel = S.Frame(WorldMapFrame, { 0.055, 0.063, 0.082, 0.96 }, S.ACCENT)
  panel:SetWidth(212)
  panel:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 0, -4)
  panel:SetFrameStrata("DIALOG")
  panel:EnableMouse(true)
  panel:SetShown(ns.db.map.panel)
  panel.btn = btn
  btn:SetSelected(ns.db.map.panel)
  btn:SetScript("OnClick", function()
    ns.db.map.panel = not ns.db.map.panel
    panel:SetShown(ns.db.map.panel)
    btn:SetSelected(ns.db.map.panel)
    panel:Update()
  end)

  panel.title = S.Text(panel, 11)
  panel.title:SetPoint("TOPLEFT", 8, -8)
  panel.title:SetPoint("RIGHT", -50, 0)
  panel.count = S.Text(panel, 10, S.ACCENT)
  panel.count:SetPoint("TOPRIGHT", -8, -9)
  panel.count:SetJustifyH("RIGHT")

  panel.bar = S.Bar(panel, 3)
  panel.bar:SetPoint("TOPLEFT", 8, -24)
  panel.bar:SetPoint("TOPRIGHT", -8, -24)

  panel.chips = {
    chip(panel, L.CHIP_WILD,    function() return ns.db.map.world end,       function(v) ns.db.map.world = v end),
    chip(panel, L.CHIP_VENDORS, function() return ns.db.map.vendors end,     function(v) ns.db.map.vendors = v end),
    chip(panel, L.CHIP_MISSING, function() return ns.db.map.onlyMissing end, function(v) ns.db.map.onlyMissing = v end),
  }
  for i, c in ipairs(panel.chips) do
    c:SetWidth(62)
    c:SetPoint("TOPLEFT", 8 + (i - 1) * 66, -33)
  end

  panel.vHeader = S.Text(panel, 9, S.DIM)
  panel.vHeader:SetPoint("TOPLEFT", 8, -60)
  panel.vHeader:SetText(L.VENDOR_HEADER:upper())

  panel.empty = S.Text(panel, 10, S.DIM)
  panel.empty:SetPoint("TOPLEFT", 8, -74)
  panel.empty:SetPoint("RIGHT", -8, 0)
  panel.empty:SetWordWrap(true)
  panel.empty:SetText(L.VENDOR_NONE)

  panel.lines = {}
  for i = 1, MAX_LINES do
    local r = CreateFrame("Button", nil, panel)
    r:SetHeight(ROW - 2)
    r:SetPoint("TOPLEFT", 6, -72 - (i - 1) * ROW)
    r:SetPoint("RIGHT", -6, 0)
    r.hl = r:CreateTexture(nil, "BACKGROUND")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(1, 1, 1, 0.06)
    r.hl:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 2, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = S.Text(r, 10)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 5, 0)
    r.name:SetPoint("RIGHT", -4, 0)
    r.sub = S.Text(r, 9, S.DIM)
    r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 5, 0)
    r.sub:SetPoint("RIGHT", -4, 0)
    r:SetScript("OnEnter", function(self)
      self.hl:Show()
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(C.species[self.entry.speciesID].name, 1, 1, 1)
      GameTooltip:AddLine(self.entry.vendor or "?", 1, 0.82, 0.2)
      if self.entry.zone then GameTooltip:AddLine(self.entry.zone, 0.8, 0.8, 0.8) end
      if self.entry.cost then GameTooltip:AddLine(self.entry.cost, 1, 1, 1) end
      GameTooltip:AddLine(self.known and L.WAYPOINT_TIP or L.VENDOR_UNKNOWN, 0.5, 0.5, 0.5, true)
      GameTooltip:AddLine(L.WOWHEAD_TIP, 0.5, 0.5, 0.5)
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip_Hide() end)
    r:SetScript("OnClick", function(self)
      if ns.LinkClick(self.entry.speciesID) then return end
      local _, v = ns.Vendors:FindBySpecies(self.entry.speciesID, WorldMapFrame:GetMapID())
      if v then ns.Vendors:SetWaypoint(v) end
    end)
    panel.lines[i] = r
  end
  panel.more = S.Text(panel, 9, S.DIM)

  -- wild pets the journal lists for this zone but without a known map point
  local unloc = CreateFrame("Button", nil, panel)
  unloc:SetHeight(14)
  unloc:SetPoint("BOTTOMLEFT", 8, 6)
  unloc:SetPoint("BOTTOMRIGHT", -8, 6)
  unloc.text = S.Text(unloc, 9, S.DIM)
  unloc.text:SetAllPoints()
  unloc.text:SetJustifyH("LEFT")
  unloc:SetScript("OnEnter", function(self)
    if not self.names or #self.names == 0 then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(L.UNLOCATED_TIP, 1, 1, 1, true)
    for i = 1, math.min(#self.names, 12) do GameTooltip:AddLine(self.names[i], 0.8, 0.8, 0.8) end
    if #self.names > 12 then GameTooltip:AddLine(L.MORE:format(#self.names - 12), 0.5, 0.5, 0.5) end
    GameTooltip:Show()
  end)
  unloc:SetScript("OnLeave", GameTooltip_Hide)
  panel.unloc = unloc

  function panel:Update()
    if not ns.db then return end
    local mapID = WorldMapFrame:GetMapID()
    local info = mapID and C_Map.GetMapInfo(mapID)
    local name = info and info.name or "?"

    local list = C:GetZoneSpecies({ name }, mapID)
    local have = 0
    for _, id in ipairs(list) do if C:GetOwned(id) then have = have + 1 end end
    local countText = #list > 0 and ("%d/%d"):format(have, #list) or ""
    self.btn:SetText(countText ~= "" and countText or "Pets")
    if not self:IsShown() then return end

    self.title:SetText(name)
    self.count:SetText(countText)
    self.bar:SetValue(#list > 0 and have / #list or 0)
    for _, c in ipairs(self.chips) do c:GetScript("OnShow")(c) end

    local vendors = ns.Vendors:MissingInZone({ name })
    local shown = math.min(#vendors, MAX_LINES)
    for i, r in ipairs(self.lines) do
      local e = vendors[i]
      if e then
        local s = C.species[e.speciesID]
        r.entry = e
        r.known = ns.Vendors:FindBySpecies(e.speciesID, mapID) ~= nil
        r.icon:SetTexture(s.icon)
        r.name:SetText(s.name)
        r.sub:SetText((r.known and "|cffffd133>|r " or "") .. (e.vendor or "?") .. (e.cost and ("  " .. e.cost) or ""))
        r:Show()
      else
        r:Hide()
      end
    end
    self.empty:SetShown(#vendors == 0)
    self.more:ClearAllPoints()
    self.more:SetPoint("TOPLEFT", 8, -74 - shown * ROW)
    self.more:SetText(#vendors > MAX_LINES and L.MORE:format(#vendors - MAX_LINES) or "")
    local h = 72 + (#vendors > 0 and (shown * ROW + (#vendors > MAX_LINES and 14 or 4)) or 34)

    local located = ns.Spawns:Get(mapID) or {}
    local names = {}
    for _, id in ipairs(list) do
      local s = C.species[id]
      if s and s.wild and not located[id] and (not ns.db.map.onlyMissing or C:IsMissing(id)) then
        names[#names + 1] = s.name
      end
    end
    self.unloc.names = names
    self.unloc:SetShown(#names > 0)
    if #names > 0 then
      self.unloc.text:SetText(L.UNLOCATED:format(#names))
      h = h + 20
    end
    self:SetHeight(h)
  end
end

local function refresh()
  if provider:GetMap() then provider:RefreshAllData() end
  if panel and WorldMapFrame:IsShown() then panel:Update() end
end

ns:Listen("LOGIN", function()
  if not (WorldMapFrame and WorldMapFrame.AddDataProvider) then return end
  WorldMapFrame:AddDataProvider(provider)
  buildPanel()
  hooksecurefunc(WorldMapFrame, "OnMapChanged", function() panel:Update() end)
  WorldMapFrame:HookScript("OnShow", function()
    C:Need()
    panel:Update()
  end)
end)
ns:Listen("SETTINGS_CHANGED", refresh)
ns:Listen("COLLECTION_UPDATED", refresh)
ns:Listen("SPAWNS_CHANGED", function()
  if WorldMapFrame and WorldMapFrame:IsShown() then refresh() end
end)
