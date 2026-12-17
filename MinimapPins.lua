-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Minimap pins for learned pet spawn points + Blizzard "Track Pets".
local ADDON, ns = ...
local C = ns.Collection
local S = ns.Style

local TRACK_PETS_SPELL = 122026

-- minimap diameter in yards per zoom level
local DIAMETER = {
  indoor  = { [0] = 300, 240, 180, 120, 80, 50 },
  outdoor = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 },
}

local mapSizes = {}
local function mapSize(mapID)
  local v = mapSizes[mapID]
  if v ~= nil then return v end
  local _, a = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(0, 0))
  local _, b = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(1, 1))
  if a and b then
    v = { math.abs(a.y - b.y), math.abs(a.x - b.x) }  -- width (west-east), height (north-south)
  else
    v = false
  end
  mapSizes[mapID] = v
  return v
end

local pool, used = {}, 0

local function getPin()
  used = used + 1
  local p = pool[used]
  if not p then
    p = CreateFrame("Frame", nil, Minimap)
    p:SetSize(14, 14)
    p:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    local mask = p:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints()
    p.ring = p:CreateTexture(nil, "BACKGROUND")
    p.ring:SetTexture(S.WHITE)
    p.ring:SetAllPoints()
    p.ring:AddMaskTexture(mask)
    local imask = p:CreateMaskTexture()
    imask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    imask:SetPoint("TOPLEFT", 2, -2)
    imask:SetPoint("BOTTOMRIGHT", -2, 2)
    p.icon = p:CreateTexture(nil, "ARTWORK")
    p.icon:SetPoint("TOPLEFT", 2, -2)
    p.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    p.icon:AddMaskTexture(imask)
    p:SetScript("OnEnter", function(self)
      if self.vendor then ns.VendorTooltip(self, self.vendor) return end
      local s = C.species[self.speciesID]
      if not s then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(s.name, 1, 1, 1)
      GameTooltip:AddLine(ns.FamilyIconString(s.petType) .. " " .. ns.FamilyName(s.petType), 0.8, 0.8, 0.8)
      local o = C:GetOwned(self.speciesID)
      if o then
        local r, g, b = S.QualityColor(o.best)
        GameTooltip:AddLine(("%d/3"):format(o.count), r, g, b)
      else
        GameTooltip:AddLine(ns.L.MISSING, S.RED[1], S.RED[2], S.RED[3])
      end
      GameTooltip:Show()
    end)
    p:SetScript("OnLeave", GameTooltip_Hide)
    pool[used] = p
  end
  return p
end

local function place()
  if not ns.db or not ns.db.map.minimap or C_PetBattles.IsInBattle() then return end
  local mapID = C_Map.GetBestMapForUnit("player")
  if not mapID then return end
  local data = ns.Spawns:Get(mapID)
  local size = mapSize(mapID)
  if not size then return end
  local pos = C_Map.GetPlayerMapPosition(mapID, "player")
  if not pos then return end
  local px, py = pos:GetXY()
  if not px or (issecretvalue and issecretvalue(px)) then return end

  local zoom = Minimap:GetZoom()
  local outdoor = tonumber(GetCVar("minimapZoom")) == zoom
  local diameter = (outdoor and DIAMETER.outdoor or DIAMETER.indoor)[zoom] or 300
  local radius = diameter / 2
  local scale = (Minimap:GetWidth() / 2) / radius

  local rotate = GetCVar("rotateMinimap") == "1"
  local facing = rotate and GetPlayerFacing() or nil
  local cosF, sinF = 1, 0
  if facing and not (issecretvalue and issecretvalue(facing)) then
    cosF, sinF = math.cos(facing), math.sin(facing)
  end

  local onlyMissing = ns.db.map.onlyMissing
  local function project(x, y)
    local dx = (x - px) * size[1]
    local dy = (py - y) * size[2]
    if dx * dx + dy * dy >= (radius - 4) ^ 2 then return end
    return (dx * cosF + dy * sinF) * scale, (-dx * sinF + dy * cosF) * scale
  end

  if ns.db.map.vendors then
    for _, v in ns.Vendors:All() do
      if v.mapID == mapID and (not onlyMissing or ns.Vendors:HasMissing(v)) then
        local ox, oy = project(v.x, v.y)
        if ox then
          local pin = getPin()
          pin.vendor, pin.speciesID = v, nil
          pin.icon:SetTexture(ns.VENDOR_ICON)
          pin.ring:SetVertexColor(1, 0.82, 0.2)
          pin:ClearAllPoints()
          pin:SetPoint("CENTER", Minimap, "CENTER", ox, oy)
          pin:Show()
        end
      end
    end
  end

  for speciesID, list in pairs(data or {}) do
    local s = C.species[speciesID]
    if s and (not onlyMissing or C:IsMissing(speciesID)) then
      local placed = {}
      for _, packed in ipairs(list) do
        local x, y = ns.Spawns.Unpack(packed)
        local dx = (x - px) * size[1]      -- yards east
        local dy = (py - y) * size[2]      -- yards north
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist < radius - 4 then
          local near = false
          for _, q in ipairs(placed) do
            if (q[1] - dx) ^ 2 + (q[2] - dy) ^ 2 < 15 * 15 then near = true break end
          end
          if not near then
            table.insert(placed, { dx, dy })
            local rx, ry = dx * cosF + dy * sinF, -dx * sinF + dy * cosF
            local pin = getPin()
            pin.speciesID, pin.vendor = speciesID, nil
            pin.icon:SetTexture(s.icon)
            local o = C:GetOwned(speciesID)
            if o then pin.ring:SetVertexColor(S.QualityColor(o.best)) else pin.ring:SetVertexColor(S.RED[1], S.RED[2], S.RED[3]) end
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", Minimap, "CENTER", rx * scale, ry * scale)
            pin:Show()
          end
        end
      end
    end
  end
end

local function update()
  used = 0
  place()
  for i = used + 1, #pool do pool[i]:Hide() end
end

-- The ticker only runs while the current map actually has pins, and only
-- redraws when position, facing or zoom changed.
local ticker = CreateFrame("Frame")
ticker:Hide()
local elapsed, last = 0, ""
ticker:SetScript("OnUpdate", function(_, e)
  elapsed = elapsed + e
  if elapsed < 0.1 then return end
  elapsed = 0
  local mapID = C_Map.GetBestMapForUnit("player")
  local pos = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
  if not pos then return end
  local x, y = pos:GetXY()
  if not x or (issecretvalue and issecretvalue(x)) then return end
  local f = GetCVar("rotateMinimap") == "1" and GetPlayerFacing() or 0
  if issecretvalue and issecretvalue(f) then f = 0 end
  local sig = ("%d:%.4f:%.4f:%.2f:%d"):format(mapID, x, y, f or 0, Minimap:GetZoom())
  if sig ~= last then
    last = sig
    update()
  end
end)

local function hasPins(mapID)
  if ns.Spawns:Get(mapID) then return true end
  if ns.db.map.vendors then
    for _, v in ns.Vendors:All() do if v.mapID == mapID then return true end end
  end
  return false
end

local function refreshActive()
  if not ns.db then return end
  local mapID = C_Map.GetBestMapForUnit("player")
  local active = ns.db.map.minimap and mapID and hasPins(mapID)
  if active then
    ns.Collection:Need()
    last = ""
    ticker:Show()
  else
    ticker:Hide()
    used = 0
    for i = 1, #pool do pool[i]:Hide() end
  end
end

for _, ev in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_ENTERING_WORLD" }) do
  ns:On(ev, refreshActive)
end
ns:On("PET_BATTLE_OPENING_START", function() ticker:Hide(); for i = 1, #pool do pool[i]:Hide() end end)
ns:On("PET_BATTLE_CLOSE", function() C_Timer.After(0.5, refreshActive) end)
ns:Listen("SPAWNS_CHANGED", refreshActive)
ns:Listen("COLLECTION_UPDATED", function() last = "" end)

---------------------------------------------------------------------------
-- Blizzard "Track Pets"
---------------------------------------------------------------------------
local function applyTracking()
  if not ns.db or not ns.db.map.blizzTracking then return end
  if not (C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.SetTracking) then return end
  for i = 1, C_Minimap.GetNumTrackingTypes() do
    local a, _, c, _, _, f = C_Minimap.GetTrackingInfo(i)
    local active, spellID
    if type(a) == "table" then active, spellID = a.active, a.spellID else active, spellID = c, f end
    if spellID == TRACK_PETS_SPELL and not active then
      C_Minimap.SetTracking(i, true)
      return
    end
  end
end

ns:Listen("LOGIN", function() C_Timer.After(3, applyTracking) end)
ns:Listen("SETTINGS_CHANGED", function() applyTracking(); refreshActive() end)
