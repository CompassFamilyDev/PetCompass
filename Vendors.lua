-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Pet vendors: parses vendor info from journal source texts, learns vendor
-- positions when you open a merchant, and marks pets in the merchant window.
local ADDON, ns = ...
local L = ns.L
local S = ns.Style

local V = {}
ns.Vendors = V

---------------------------------------------------------------------------
-- Source text parsing ("Vendor: X / Zone: Y / Cost: Z")
---------------------------------------------------------------------------
local VENDOR_LABELS = {
  ["vendor"] = true, ["händler"] = true, ["händlerin"] = true, ["verkäufer"] = true, ["verkäuferin"] = true,
  ["vendeur"] = true, ["vendeuse"] = true, ["vendedor"] = true, ["vendedora"] = true, ["venditore"] = true,
  ["mercante"] = true, ["торговец"] = true, ["продавец"] = true, ["상인"] = true, ["商人"] = true,
}
local ZONE_LABELS   = { ["zone"] = true, ["zona"] = true, ["зона"] = true, ["지역"] = true, ["区域"] = true, ["地區"] = true }
local COST_LABELS   = {
  ["cost"] = true, ["kosten"] = true, ["preis"] = true, ["coût"] = true, ["coste"] = true, ["costo"] = true,
  ["custo"] = true, ["цена"] = true, ["стоимость"] = true, ["가격"] = true, ["价格"] = true, ["價格"] = true,
}

local function addLabel(set, s) if type(s) == "string" and s ~= "" then set[s:lower()] = true end end
addLabel(VENDOR_LABELS, BATTLE_PET_SOURCE_3)
addLabel(ZONE_LABELS, ZONE)

-- returns { { vendor = name, zone = zone, cost = text }, ... } or nil
function V.ParseSource(text)
  if not text or text == "" then return nil end
  local list, cur
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local label, value = line:match("^%s*([^:：]+)[:：]%s*(.-)%s*$")
    if label then
      label = label:lower()
      if VENDOR_LABELS[label] then
        cur = { vendor = value }
        list = list or {}
        table.insert(list, cur)
      elseif cur and ZONE_LABELS[label] then
        if cur.zone then cur = { vendor = cur.vendor }; table.insert(list, cur) end
        cur.zone = value
      elseif cur and COST_LABELS[label] then
        cur.cost = value
      end
    end
  end
  return list
end

-- missing vendor pets whose vendor zone matches one of the names
function V:MissingInZone(zoneNames)
  local out = {}
  for id, s in pairs(ns.Collection.species) do
    if s.vendors and ns.Collection:IsMissing(id) then
      for _, v in ipairs(s.vendors) do
        local hit = false
        if v.zone then
          for _, z in ipairs(zoneNames) do
            if v.zone:find(z, 1, true) or z:find(v.zone, 1, true) then hit = true break end
          end
        end
        if hit then
          table.insert(out, { speciesID = id, vendor = v.vendor, cost = v.cost, zone = v.zone })
          break
        end
      end
    end
  end
  table.sort(out, function(a, b) return ns.Collection.species[a.speciesID].name < ns.Collection.species[b.speciesID].name end)
  return out
end

-- shipped vendors (Data/Vendors.lua), decoded once on first use
local shipped
local function decodeShipped()
  if shipped then return shipped end
  shipped = {}
  for npcID, str in pairs(ns.Data and ns.Data.vendors or {}) do
    local mapID, x, y, sp = str:match("^(%d+):(%d+):(%d+):([%d,]*)$")
    if mapID then
      local species = {}
      for id in sp:gmatch("%d+") do species[#species + 1] = tonumber(id) end
      shipped[npcID] = { mapID = tonumber(mapID), x = tonumber(x) / 1000, y = tonumber(y) / 1000, species = species }
    end
  end
  return shipped
end

-- iterates all known vendors; learned ones win over shipped ones
function V:All()
  local s, l = decodeShipped(), ns.db.vendors
  local k, phase = nil, 1
  return function()
    while true do
      local v
      if phase == 1 then
        k, v = next(l, k)
        if k == nil then phase = 2 else return k, v end
      else
        k, v = next(s, k)
        if k == nil then return nil end
        if not l[k] then return k, v end
      end
    end
  end
end

-- a known vendor that sells this species (prefers the given map)
function V:FindBySpecies(speciesID, mapID)
  local best, bestID
  for npcID, v in self:All() do
    for _, id in ipairs(v.species or {}) do
      if id == speciesID then
        if not best or (mapID and v.mapID == mapID) then best, bestID = v, npcID end
        break
      end
    end
  end
  return bestID, best
end

-- vendor name in the client language (from the journal source text)
function V:Name(v)
  for _, id in ipairs(v.species or {}) do
    local s = ns.Collection.species[id]
    if s and s.vendors and s.vendors[1] and s.vendors[1].vendor then return s.vendors[1].vendor end
  end
  return v.name or "?"
end

function V:HasMissing(v)
  for _, id in ipairs(v.species or {}) do
    if ns.Collection:IsMissing(id) then return true end
  end
  return false
end

function V:SetWaypoint(v)
  if not (v and v.mapID and C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(v.mapID)) then return end
  C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(v.mapID, v.x, v.y))
  if C_SuperTrack then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
end

---------------------------------------------------------------------------
-- Merchant window: learn vendor + NEW / x/3 badges on pet items
---------------------------------------------------------------------------
local function petSpeciesFromItem(itemID)
  if not itemID then return end
  local r = { C_PetJournal.GetPetInfoByItemID(itemID) }
  return r[13]
end

local function npcFromUnit(unit)
  local guid = UnitGUID(unit)
  if not guid or (issecretvalue and issecretvalue(guid)) then return end
  local unitType, _, _, _, _, npcID = strsplit("-", guid)
  if unitType ~= "Creature" then return end
  return tonumber(npcID)
end

local function learnVendor()
  local npcID = npcFromUnit("npc")
  if not npcID then return end
  local species = {}
  for i = 1, GetMerchantNumItems() do
    local id = petSpeciesFromItem(GetMerchantItemID(i))
    if id then table.insert(species, id) end
  end
  if #species == 0 then return end
  local mapID = C_Map.GetBestMapForUnit("player")
  local pos = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
  if not pos then return end
  local x, y = pos:GetXY()
  if not x or (issecretvalue and issecretvalue(x)) then return end
  local isNew = ns.db.vendors[npcID] == nil
  ns.db.vendors[npcID] = { name = UnitName("npc"), mapID = mapID, x = x, y = y, species = species }
  if isNew and ns.Share then ns.Share:Count(1) end
  ns:Fire("SPAWNS_CHANGED", mapID)
end

local function badge(button)
  if button.pcTag then return button.pcTag end
  local t = S.Frame(button, { 0, 0, 0, 0.8 }, S.ACCENT)
  t:SetSize(30, 14)
  t:SetPoint("TOPLEFT", -2, 2)
  t:SetFrameLevel(button:GetFrameLevel() + 5)
  t.text = S.Text(t, 9, nil, "OUTLINE")
  t.text:SetPoint("CENTER")
  button.pcTag = t
  return t
end

local function markMerchant()
  if not MerchantFrame or not MerchantFrame:IsShown() then return end
  local perPage = MERCHANT_ITEMS_PER_PAGE or 10
  for i = 1, perPage do
    local button = _G["MerchantItem" .. i .. "ItemButton"]
    if button then
      local tag = button.pcTag
      local index = ((MerchantFrame.page or 1) - 1) * perPage + i
      local speciesID = MerchantFrame.selectedTab == 1 and petSpeciesFromItem(GetMerchantItemID(index))
      if speciesID then
        tag = badge(button)
        local n, limit = C_PetJournal.GetNumCollectedInfo(speciesID)
        if (n or 0) == 0 then
          tag.text:SetText(L.NEW)
          tag.text:SetTextColor(unpack(S.GREEN))
          tag:SetBackdropBorderColor(unpack(S.GREEN))
        else
          tag.text:SetText(("%d/%d"):format(n, limit or 3))
          tag.text:SetTextColor(unpack(S.DIM))
          tag:SetBackdropBorderColor(unpack(S.BORDER))
        end
        tag:Show()
      elseif tag then
        tag:Hide()
      end
    end
  end
end

ns:On("MERCHANT_SHOW", function()
  learnVendor()
  C_Timer.After(0, markMerchant)
end)
ns:On("MERCHANT_UPDATE", markMerchant)
ns:Listen("LOGIN", function()
  if MerchantFrame_Update then hooksecurefunc("MerchantFrame_Update", markMerchant) end
end)

---------------------------------------------------------------------------
-- Export / import helpers (used by ns.Spawns)
---------------------------------------------------------------------------
function V:Export()
  local parts = {}
  for npcID, v in pairs(ns.db.vendors) do
    -- names are left out: the addon shows vendor names in the client language
    table.insert(parts, ("%d:%d:%d:%d::%s"):format(npcID, v.mapID, math.floor(v.x * 1000 + 0.5),
      math.floor(v.y * 1000 + 0.5), table.concat(v.species or {}, ",")))
  end
  table.sort(parts)   -- same data = same checksum, so the bot spots duplicates
  return table.concat(parts, ";")
end

-- a vendor / species heard from a guild member; returns 1 if it was new
function V:Learn(npcID, mapID, x, y, speciesID)
  local v = ns.db.vendors[npcID]
  if not v then
    ns.db.vendors[npcID] = { mapID = mapID, x = x, y = y, species = { speciesID } }
    return 1
  end
  v.species = v.species or {}
  for _, id in ipairs(v.species) do
    if id == speciesID then return 0 end
  end
  if #v.species >= 40 then return 0 end
  table.insert(v.species, speciesID)
  return 1
end

function V:Import(str)
  local added = 0
  for npcID, mapID, x, y, name, sp in (str or ""):gmatch("(%d+):(%d+):(%d+):(%d+):([^:;]*):([%d,]*)") do
    npcID = tonumber(npcID)
    if not ns.db.vendors[npcID] then
      local species = {}
      for id in sp:gmatch("%d+") do table.insert(species, tonumber(id)) end
      ns.db.vendors[npcID] = { name = name, mapID = tonumber(mapID), x = tonumber(x) / 1000, y = tonumber(y) / 1000, species = species }
      added = added + 1
    end
  end
  return added
end

---------------------------------------------------------------------------
-- Shared tooltip for vendor pins
---------------------------------------------------------------------------
ns.VENDOR_ICON = "Interface\\Icons\\INV_Misc_Bag_10"

function ns.VendorTooltip(owner, v)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine(V:Name(v), 1, 0.82, 0.2)
  for _, id in ipairs(v.species or {}) do
    local s = ns.Collection.species[id]
    if s then
      local o = ns.Collection:GetOwned(id)
      if o then
        local r, g, b = S.QualityColor(o.best)
        GameTooltip:AddDoubleLine("|T" .. s.icon .. ":14|t " .. s.name, ("%d/3"):format(o.count), r, g, b, 0.6, 0.6, 0.6)
      else
        GameTooltip:AddDoubleLine("|T" .. s.icon .. ":14|t " .. s.name, L.MISSING, 1, 1, 1, S.RED[1], S.RED[2], S.RED[3])
      end
    end
  end
  GameTooltip:AddLine(L.WOWHEAD_TIP, 0.5, 0.5, 0.5)
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- /petc debug
---------------------------------------------------------------------------
function V:Debug()
  local withVendor, sample = 0, nil
  for id, s in pairs(ns.Collection.species) do
    if s.vendors then
      withVendor = withVendor + 1
    elseif not sample and s.source:find("\n") then
      sample = s.source
    end
  end
  local names = ns.Collection:CurrentZoneNames()
  local zoneHits = #self:MissingInZone(names)
  local known = 0
  for _ in self:All() do known = known + 1 end
  ns.Print(("species %d, with vendor info %d, missing vendor pets here (%s) %d, learned vendors %d"):format(
    ns.Collection.totalSpecies, withVendor, table.concat(names, "/"), zoneHits, known))
  if withVendor == 0 and sample then ns.Print("sample source: " .. sample:gsub("\n", " || ")) end
end
