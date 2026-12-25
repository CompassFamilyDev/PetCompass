-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Learned spawn points of wild pets. Stored per mapID and species as packed
-- coordinates: floor(x*1000)*10000 + floor(y*1000).
local ADDON, ns = ...
local L = ns.L

local Sp = {}
ns.Spawns = Sp

local MAX_POINTS = 40
local MIN_DIST2 = 0.012 ^ 2

local function pack(x, y)
  return math.floor(x * 1000 + 0.5) * 10000 + math.floor(y * 1000 + 0.5)
end
local function unpackP(p)
  return math.floor(p / 10000) / 1000, (p % 10000) / 1000
end
Sp.Unpack = unpackP

local function secret(v)
  return issecretvalue and issecretvalue(v)
end

-- shipped data (Data/Spawns.lua) is decoded per map the first time that map
-- is needed, merged with what this account learned, and cached.
local merged = {}

function Sp:Get(mapID)
  if not ns.db or not mapID then return nil end
  local m = merged[mapID]
  if m ~= nil then return m or nil end
  local out
  local shipped = ns.Data and ns.Data.spawns and ns.Data.spawns[mapID]
  if shipped then
    out = {}
    for sid, pts in shipped:gmatch("(%d+):([%d,]+)") do
      local l = {}
      for p in pts:gmatch("%d+") do l[#l + 1] = tonumber(p) end
      out[tonumber(sid)] = l
    end
  end
  local learned = ns.db.spawns[mapID]
  if learned then
    out = out or {}
    for sid, l in pairs(learned) do
      local t = out[sid] or {}
      out[sid] = t
      for _, p in ipairs(l) do t[#t + 1] = p end
    end
  end
  merged[mapID] = out or false
  return out
end

function Sp:Add(mapID, speciesID, x, y, keepOld)
  if not (mapID and speciesID and x and y) or x <= 0 or y <= 0 or x >= 1 or y >= 1 then return false end
  local known = self:Get(mapID)
  for _, p in ipairs(known and known[speciesID] or {}) do
    local px, py = unpackP(p)
    if (px - x) ^ 2 + (py - y) ^ 2 < MIN_DIST2 then return false end
  end
  local m = ns.db.spawns[mapID]
  if not m then m = {}; ns.db.spawns[mapID] = m end
  local list = m[speciesID]
  if not list then list = {}; m[speciesID] = list end
  merged[mapID] = nil
  if #list >= MAX_POINTS then
    if keepOld then return false end
    table.remove(list, 1)
  end
  table.insert(list, pack(x, y))
  return true
end

local function recordHere(speciesID)
  if not ns.db or not speciesID or secret(speciesID) then return end
  local mapID = C_Map.GetBestMapForUnit("player")
  if not mapID then return end
  local pos = C_Map.GetPlayerMapPosition(mapID, "player")
  if not pos then return end
  local x, y = pos:GetXY()
  if not x or secret(x) then return end
  if Sp:Add(mapID, speciesID, x, y) then
    if ns.Share then ns.Share:Count(1) end
    ns:Fire("SPAWNS_CHANGED", mapID)
  end
end

local function fromUnit(unit)
  if C_PetBattles.IsInBattle() then return end
  local ok, wild = pcall(UnitIsWildBattlePet, unit)
  if not ok or secret(wild) or not wild then return end
  local ok2, speciesID = pcall(UnitBattlePetSpeciesID, unit)
  if ok2 then recordHere(speciesID) end
end

ns:On("UPDATE_MOUSEOVER_UNIT", function() fromUnit("mouseover") end)
ns:On("PLAYER_TARGET_CHANGED", function() fromUnit("target") end)
ns:On("NAME_PLATE_UNIT_ADDED", function(_, unit) fromUnit(unit) end)
ns:On("PET_BATTLE_OPENING_START", function()
  if C_PetBattles.IsWildBattle() then
    recordHere(C_PetBattles.GetPetSpeciesID(ns.ENEMY, 1))
  end
end)

-- totals over shipped + learned data (only called when the map page opens)
function Sp:Stats()
  local points, species = 0, {}
  for mapID in pairs(ns.Data.spawns or {}) do
    for sid, pts in ns.Data.spawns[mapID]:gmatch("(%d+):([%d,]+)") do
      species[tonumber(sid)] = true
      local _, n = pts:gsub("%d+", "")
      points = points + n
    end
  end
  for _, m in pairs(ns.db.spawns) do
    for id, list in pairs(m) do
      species[id] = true
      points = points + #list
    end
  end
  local n, v = 0, 0
  for _ in pairs(species) do n = n + 1 end
  for _ in ns.Vendors:All() do v = v + 1 end
  return points, n, v
end

---------------------------------------------------------------------------
-- Export / import:  PC2|mapID:speciesID:p,p,p;...|V|npcID:mapID:x:y:name:sp,sp;...
---------------------------------------------------------------------------
-- checksum shared with tools/accept_submission.py (keep both identical)
local function checksum(s)
  local h = 7
  for i = 1, #s do h = (h * 31 + s:byte(i)) % 1000000007 end
  return h
end
Sp.Checksum = checksum

-- is this point already part of the addon's own data?
local function isShipped(mapID, id, p)
  local shipped = ns.Data and ns.Data.spawns and ns.Data.spawns[mapID]
  local pts = shipped and (";" .. shipped):match(";" .. id .. ":([%d,]+)")
  if not pts then return false end
  local x, y = unpackP(p)
  for q in pts:gmatch("%d+") do
    local qx, qy = unpackP(tonumber(q))
    if (qx - x) ^ 2 + (qy - y) ^ 2 < MIN_DIST2 then return true end
  end
  return false
end

local function sortedPoints(newOnly)
  local parts = {}
  for mapID, m in pairs(ns.db.spawns) do
    for id, list in pairs(m) do
      if newOnly then
        local new = {}
        for _, p in ipairs(list) do
          if not isShipped(mapID, id, p) then new[#new + 1] = p end
        end
        list = new
      end
      if #list > 0 then
        table.insert(parts, mapID .. ":" .. id .. ":" .. table.concat(list, ","))
      end
    end
  end
  table.sort(parts)
  return parts
end

local function installID()
  local sh = ns.db.share
  if not sh.installID or sh.installID == 0 then
    sh.installID = math.random(100000000, 999999999)
  end
  return sh.installID
end

local function sign(payload)
  -- PC3|installID:exportNo:checksum|payload - lets the submission bot tell a
  -- genuine, unmodified export from a typo, a truncated paste or a duplicate
  local sh = ns.db.share
  sh.seq = (sh.seq or 0) + 1
  return ("PC3|%d:%d:%d|%s"):format(installID(), sh.seq, checksum(payload), payload)
end

function Sp:Export()
  return sign(table.concat(sortedPoints(), ";") .. "|V|" .. ns.Vendors:Export())
end

local function newVendors()
  local out = {}
  local shipped = ns.Data and ns.Data.vendors or {}
  for entry in ns.Vendors:Export():gmatch("[^;]+") do
    local npc, species = entry:match("^(%d+):.*:([%d,]*)$")
    local known = shipped[tonumber(npc)]
    local new = not known
    if known then
      local have = "," .. (known:match("([%d,]*)$")) .. ","
      for id in species:gmatch("%d+") do
        if not have:find("," .. id .. ",", 1, true) then new = true end
      end
    end
    if new then out[#out + 1] = entry end
  end
  return out
end

-- point and vendor entries the addon does not ship yet
function Sp:NewEntries()
  return sortedPoints(true), newVendors()
end

-- One report that fits into one GitHub link:
--   PC4|installID:exportNo:checksum|base64url(deflate(payload))
-- fits(str) says whether the string is short enough. If not everything fits,
-- entries that were never reported go first and the rest follows next time.
-- Data the addon already ships is left out. Returns nil if there is nothing new,
-- otherwise the string, whether new entries have to wait, and a function to
-- call once the player has copied it.
function Sp:ExportReport(fits)
  local sh = ns.db.share
  local sent = sh.sent or {}
  local fresh, old = {}, {}
  local function add(entry, isVendor)
    local list = sent[entry] and old or fresh
    list[#list + 1] = { entry, isVendor }
  end
  for _, entry in ipairs(sortedPoints(true)) do add(entry) end
  for _, entry in ipairs(newVendors()) do add(entry, true) end
  local nFresh = #fresh
  for _, e in ipairs(old) do fresh[#fresh + 1] = e end
  if #fresh == 0 then return nil end

  local seq = (sh.seq or 0) + 1
  local function build(n)
    local points, vendors = {}, {}
    for i = 1, n do
      local list = fresh[i][2] and vendors or points
      list[#list + 1] = fresh[i][1]
    end
    table.sort(points)
    table.sort(vendors)
    local payload = table.concat(points, ";") .. "|V|" .. table.concat(vendors, ";")
    local packed = C_EncodingUtil.EncodeBase64(C_EncodingUtil.CompressString(payload, Enum.CompressionMethod.Deflate))
    packed = packed:gsub("%+", "-"):gsub("/", "_"):gsub("=", "")
    return ("PC4|%d:%d:%d|%s"):format(installID(), seq, checksum(payload), packed)
  end

  local n, str = #fresh, build(#fresh)
  if not fits(str) then
    local lo, hi = 1, #fresh - 1   -- largest number of entries that still fits
    while lo < hi do
      local mid = math.ceil((lo + hi) / 2)
      if fits(build(mid)) then lo = mid else hi = mid - 1 end
    end
    n, str = lo, build(lo)
  end
  local total = #fresh
  local function commit()
    sh.seq = seq
    if n < total then
      if nFresh == 0 then sent = {} end   -- everything was reported once: start over
      for i = 1, n do sent[fresh[i][1]] = true end
      sh.sent = sent
    else
      sh.sent = nil
    end
  end
  return str, n < nFresh, commit
end

function Sp:Import(str)
  str = str and strtrim(str) or ""
  local body, vendors = str:match("^PC3|%d+:%d+:%d+|(.-)|V|(.*)$")
  if not body then body, vendors = str:match("^PC2|(.-)|V|(.*)$") end
  if not body then body = str:match("^PC1|(.*)$") end
  if not body then ns.Print(L.IMPORT_BAD) return end
  local added = vendors and ns.Vendors:Import(vendors) or 0
  for mapID, id, pts in body:gmatch("(%d+):(%d+):([%d,]+)") do
    mapID, id = tonumber(mapID), tonumber(id)
    for p in pts:gmatch("%d+") do
      local x, y = unpackP(tonumber(p))
      if Sp:Add(mapID, id, x, y) then added = added + 1 end
    end
  end
  ns.Print(L.IMPORT_DONE:format(added))
  ns:Fire("SPAWNS_CHANGED")
end
