-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Collection data: all species (scanned once per session) and owned pets.
local ADDON, ns = ...

local C = {
  species = {},     -- speciesID -> { name, icon, petType, source, wild }
  totalSpecies = 0, -- obtainable species
  owned = {},       -- speciesID -> { count, best }
  ownedPets = {},   -- petID -> { speciesID, name, level, quality, icon, petType, canBattle }
  stats = { species = 0, pets = 0, max = 0, rare = 0 },
  speciesReady = false,
  ownedReady = false,
  scanning = false,
  ignoreUntil = 0,
  zoneCache = {},
}
ns.Collection = C

local MAX_SPECIES_ID = 6000
local BATCH = 300

-- species IDs shipped in Data/Species.lua; falls back to probing all IDs
local function speciesIDs()
  local list = {}
  local src = ns.Data and ns.Data.species or ""
  for id in src:gmatch("%d+") do list[#list + 1] = tonumber(id) end
  if #list == 0 then
    for id = 1, MAX_SPECIES_ID do list[id] = id end
  end
  return list
end

function C:ScanSpecies()
  if self.speciesStarted then return end
  self.speciesStarted = true
  local ids, pos, total = speciesIDs(), 1, 0
  local function step()
    local last = math.min(pos + BATCH - 1, #ids)
    for i = pos, last do
      local s = ids[i]
      local name, icon, petType, _, source, _, isWild, canBattle, _, _, obtainable = C_PetJournal.GetPetInfoBySpeciesID(s)
      if name and name ~= "" and obtainable then
        total = total + 1
        local text = ns.StripText(source)
        self.species[s] = {
          name = name, icon = icon, petType = petType, source = text,
          wild = (isWild and canBattle) and true or false,
          vendors = ns.Vendors.ParseSource(text),
        }
      end
    end
    pos = last + 1
    if pos <= #ids then
      C_Timer.After(0, step)
    else
      self.totalSpecies = total
      self.speciesReady = true
      wipe(self.zoneCache)
      ns:Fire("COLLECTION_UPDATED")
    end
  end
  step()
end

---------------------------------------------------------------------------
-- Owned pets
---------------------------------------------------------------------------
local function addPet(self, petID, speciesID, customName, level, speciesName, icon, petType, canBattle)
  local quality = 1
  if canBattle then
    local _, _, _, _, rarity = C_PetJournal.GetPetStats(petID)
    quality = rarity or 1
  end
  level = level or 1
  self.ownedPets[petID] = {
    speciesID = speciesID, name = customName or speciesName, level = level,
    quality = quality, icon = icon, petType = petType, canBattle = canBattle,
  }
  local st = self.stats
  local o = self.owned[speciesID]
  if not o then
    o = { count = 0, best = 0 }
    self.owned[speciesID] = o
    st.species = st.species + 1
  end
  o.count = o.count + 1
  if quality > o.best then o.best = quality end
  st.pets = st.pets + 1
  if level >= ns.MAX_LEVEL then st.max = st.max + 1 end
  if quality >= 4 then st.rare = st.rare + 1 end
end

local function reset(self)
  wipe(self.owned)
  wipe(self.ownedPets)
  local st = self.stats
  st.species, st.pets, st.max, st.rare = 0, 0, 0, 0
end

-- Preferred path: direct list of owned pet IDs (no filter juggling)
local function readByIDs(self)
  reset(self)
  for _, petID in ipairs(C_PetJournal.GetOwnedPetIDs()) do
    local speciesID, customName, level, _, _, _, _, name, icon, petType, _, _, _, _, canBattle = C_PetJournal.GetPetInfoByPetID(petID)
    if speciesID then addPet(self, petID, speciesID, customName, level, name, icon, petType, canBattle) end
  end
end

-- Fallback: open the journal filters, read the list, restore them
local function saveFilters()
  local f = {
    collected = C_PetJournal.IsFilterChecked(LE_PET_JOURNAL_FILTER_COLLECTED),
    notCollected = C_PetJournal.IsFilterChecked(LE_PET_JOURNAL_FILTER_NOT_COLLECTED),
    types = {}, sources = {},
  }
  for i = 1, C_PetJournal.GetNumPetTypes() do f.types[i] = C_PetJournal.IsPetTypeChecked(i) end
  for i = 1, C_PetJournal.GetNumPetSources() do f.sources[i] = C_PetJournal.IsPetSourceChecked(i) end
  local box = PetJournal and PetJournal.searchBox
  f.search = box and box:GetText() or ""
  return f
end

local function restoreFilters(f)
  C_PetJournal.SetFilterChecked(LE_PET_JOURNAL_FILTER_COLLECTED, f.collected)
  C_PetJournal.SetFilterChecked(LE_PET_JOURNAL_FILTER_NOT_COLLECTED, f.notCollected)
  for i, v in ipairs(f.types) do C_PetJournal.SetPetTypeFilter(i, v) end
  for i, v in ipairs(f.sources) do C_PetJournal.SetPetSourceChecked(i, v) end
  if f.search ~= "" then C_PetJournal.SetSearchFilter(f.search) end
end

local function readByIndex(self)
  reset(self)
  for i = 1, C_PetJournal.GetNumPets() do
    local petID, speciesID, owned, customName, level, _, _, speciesName, icon, petType, _, _, _, _, canBattle = C_PetJournal.GetPetInfoByIndex(i)
    if petID and owned then addPet(self, petID, speciesID, customName, level, speciesName, icon, petType, canBattle) end
  end
end

function C:ScanOwned()
  if self.scanning then return end
  self.scanning = true
  local ok, err
  if C_PetJournal.GetOwnedPetIDs then
    ok, err = pcall(readByIDs, self)
  else
    local saved = saveFilters()
    C_PetJournal.SetFilterChecked(LE_PET_JOURNAL_FILTER_COLLECTED, true)
    C_PetJournal.SetFilterChecked(LE_PET_JOURNAL_FILTER_NOT_COLLECTED, false)
    C_PetJournal.SetAllPetTypesChecked(true)
    C_PetJournal.SetAllPetSourcesChecked(true)
    C_PetJournal.ClearSearchFilter()
    ok, err = pcall(readByIndex, self)
    restoreFilters(saved)
    self.ignoreUntil = GetTime() + 1.5
  end
  self.scanning = false
  if not ok then geterrorhandler()(err) return end
  self.ownedReady = true
  ns:Fire("COLLECTION_UPDATED")
end

---------------------------------------------------------------------------
-- On demand: nothing is scanned until a feature actually needs the data.
-- Journal changes only mark the data dirty; a rescan happens at most once
-- every few seconds and never during a pet battle.
---------------------------------------------------------------------------
C.dirty = true

function C:Need()
  self:ScanSpecies()
  if self.dirty and not self.scanning then
    self.dirty = false
    self:ScanOwned()
  end
end

local pending = false
local function scheduleRescan()
  if pending or not C.ownedReady then return end
  pending = true
  C_Timer.After(3, function()
    pending = false
    if C_PetBattles.IsInBattle() then return end
    if C.dirty then C:Need() end
  end)
end

ns:On("PET_JOURNAL_LIST_UPDATE", function()
  if C.scanning or GetTime() < C.ignoreUntil then return end
  C.dirty = true
  if not C_PetBattles.IsInBattle() then scheduleRescan() end
end)
ns:On("PET_BATTLE_CLOSE", scheduleRescan)

ns:Listen("LOGIN", function()
  -- only warm up if a visible feature needs collection data right away
  local db = ns.db
  if db.zone.shown or db.map.minimap then
    C_Timer.After(3, function() C:Need() end)
  end
end)

---------------------------------------------------------------------------
-- Queries
---------------------------------------------------------------------------
function C:GetOwned(speciesID)
  return self.owned[speciesID]
end

-- true if the species should get a map pin with the "only missing" filter on
function C:IsMissing(speciesID)
  return self.owned[speciesID] == nil
end

function C:CurrentZoneNames()
  local names, seen = {}, {}
  local function add(n)
    if n and n ~= "" and not seen[n] then seen[n] = true; table.insert(names, n) end
  end
  add(GetZoneText())
  local mapID = C_Map.GetBestMapForUnit("player")
  local info = mapID and C_Map.GetMapInfo(mapID)
  add(info and info.name)
  return names
end

-- Wild species whose journal source mentions one of the given zone names,
-- plus species PetCompass has learned on the current map.
function C:GetZoneSpecies(zoneNames, mapID)
  local key = table.concat(zoneNames, "|") .. "#" .. tostring(mapID)
  if self.zoneCache[key] then return self.zoneCache[key] end
  local set, list = {}, {}
  for id, s in pairs(self.species) do
    if s.wild then
      for _, z in ipairs(zoneNames) do
        if s.source:find(z, 1, true) then set[id] = true break end
      end
    end
  end
  local learned = mapID and ns.Spawns:Get(mapID)
  if learned then
    for id in pairs(learned) do if self.species[id] then set[id] = true end end
  end
  for id in pairs(set) do table.insert(list, id) end
  table.sort(list, function(a, b)
    local oa, ob = self.owned[a] and 1 or 0, self.owned[b] and 1 or 0
    if oa ~= ob then return oa < ob end
    return self.species[a].name < self.species[b].name
  end)
  if self.speciesReady then self.zoneCache[key] = list end
  return list
end

ns:Listen("COLLECTION_UPDATED", function() wipe(C.zoneCache) end)
ns:Listen("SPAWNS_CHANGED", function() wipe(C.zoneCache) end)
