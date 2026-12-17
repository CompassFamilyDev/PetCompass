-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Team advisor: rates your pets against an enemy team (attack type vs.
-- family, incoming damage, level, quality, health), picks abilities and
-- suggests the best team. Only runs when asked (targeting / button / battle).
local ADDON, ns = ...
local L = ns.L
local C = ns.Collection
local S = ns.Style

local A = {}
ns.Advisor = A

local function mult(atkType, defFamily)
  if ns.STRONG[atkType] == defFamily then return 1.5 end
  if ns.WEAK[atkType] == defFamily then return 2 / 3 end
  return 1
end
A.Mult = mult

-- ability id -> petType, isDamage (cached)
local abilityCache = {}
local function ability(id)
  local c = abilityCache[id]
  if c then return c[1], c[2] end
  local _, _, _, _, _, _, petType, noHints = C_PetBattles.GetAbilityInfoByID(id)
  abilityCache[id] = { petType, not noHints }
  return petType, not noHints
end

-- speciesID -> { {id, level}, ... } in journal order (slot i = entry i or i+3)
local listCache = {}
local function abilityList(speciesID)
  local l = listCache[speciesID]
  if l then return l end
  local ids, levels = C_PetJournal.GetPetAbilityList(speciesID)
  l = {}
  for i = 1, 6 do
    if ids and ids[i] then l[i] = { id = ids[i], level = levels and levels[i] or 1 } end
  end
  listCache[speciesID] = l
  return l
end

---------------------------------------------------------------------------
-- Enemy descriptions: { speciesID, family, level, types = { attack types } }
---------------------------------------------------------------------------
local function typesFromIDs(ids, fallback)
  local t = {}
  for _, id in ipairs(ids) do
    local pt, dmg = ability(id)
    if pt and dmg then t[#t + 1] = pt end
  end
  if #t == 0 then t[1] = fallback end
  return t
end

function A.EnemyFromSpecies(speciesID, level)
  local _, _, family = C_PetJournal.GetPetInfoBySpeciesID(speciesID)
  if not family then return nil end
  level = level or 25
  local ids = {}
  for _, a in pairs(abilityList(speciesID)) do
    if a.level <= level then ids[#ids + 1] = a.id end
  end
  return { speciesID = speciesID, family = family, level = level, types = typesFromIDs(ids, family) }
end

function A.EnemyFromBattle(i)
  local owner = ns.ENEMY
  local family = C_PetBattles.GetPetType(owner, i)
  local ids = {}
  for slot = 1, 3 do
    local id = C_PetBattles.GetAbilityInfo(owner, i, slot)
    if id then ids[#ids + 1] = id end
  end
  return {
    speciesID = C_PetBattles.GetPetSpeciesID(owner, i), family = family,
    level = C_PetBattles.GetLevel(owner, i) or 25, types = typesFromIDs(ids, family),
  }
end

---------------------------------------------------------------------------
-- Scoring
---------------------------------------------------------------------------
-- my = { family, level, quality, hpFrac, attackTypes = {...} }
function A.Score(my, enemy)
  local offense = 0
  for _, t in ipairs(my.attackTypes) do offense = math.max(offense, mult(t, enemy.family)) end
  if offense == 0 then offense = 1 end
  local defense = 0
  for _, t in ipairs(enemy.types) do defense = math.max(defense, mult(t, my.family)) end
  if defense == 0 then defense = 1 end
  local lvl = math.max(0.4, math.min(1.15, my.level / math.max(1, enemy.level)))
  local q = 0.85 + 0.05 * (my.quality or 1)
  return offense / defense * lvl * q * (my.hpFrac or 1), offense, defense
end

-- best ability per slot for a pet against the given enemies (respecting unlock levels)
local function pickAbilities(speciesID, level, enemies)
  local list = abilityList(speciesID)
  local chosen, types = {}, {}
  for slot = 1, 3 do
    local best, bestVal
    for _, idx in ipairs({ slot, slot + 3 }) do
      local a = list[idx]
      if a and a.level <= level then
        local pt, dmg = ability(a.id)
        local val = dmg and 0 or -1
        if dmg then for _, e in ipairs(enemies) do val = val + mult(pt, e.family) end end
        if not bestVal or val > bestVal then best, bestVal = a.id, val end
      end
    end
    chosen[slot] = best
    if best then
      local pt, dmg = ability(best)
      if dmg then types[#types + 1] = pt end
    end
  end
  return chosen, types
end

---------------------------------------------------------------------------
-- Team suggestion from the whole collection
---------------------------------------------------------------------------
function A:Suggest(enemies)
  if not enemies or #enemies == 0 then return nil end
  C:Need()
  local maxLevel = 1
  for _, e in ipairs(enemies) do maxLevel = math.max(maxLevel, e.level) end
  local minLevel = math.min(25, maxLevel)

  -- leveling: when the queue is active, its next pet takes the queue slot
  -- and the other two slots are picked to carry the fight alone
  local levelPet = ns.db.queueEnabled and ns.Queue:Top() or nil
  local levelInfo = levelPet and C.ownedPets[levelPet]
  if levelInfo and not levelInfo.canBattle then levelPet, levelInfo = nil, nil end

  local cands = {}
  for petID, p in pairs(C.ownedPets) do
    if p.canBattle and p.level >= minLevel and petID ~= levelPet then
      local health, maxHealth = C_PetJournal.GetPetStats(petID)
      if health and health > 0 then
        local abilities, types = pickAbilities(p.speciesID, p.level, enemies)
        local me = { family = p.petType, level = p.level, quality = p.quality,
                     hpFrac = health / math.max(1, maxHealth), attackTypes = types }
        local scores, sum = {}, 0
        for i, e in ipairs(enemies) do
          scores[i] = A.Score(me, e)
          sum = sum + scores[i]
        end
        cands[#cands + 1] = { petID = petID, abilities = abilities, scores = scores,
                              avg = sum / #enemies, speciesID = p.speciesID }
      end
    end
  end
  if #cands == 0 then return nil end

  -- one specialist per enemy (in fight order), then fill with all-rounders
  local team, used = {}, {}
  local carriers = levelPet and 2 or 3
  local function take(key)
    local best
    for _, c in ipairs(cands) do
      if not used[c.petID] then
        local v = key and c.scores[key] or c.avg
        if not best or v > best.v then best = { c = c, v = v } end
      end
    end
    if best then used[best.c.petID] = true; team[#team + 1] = best.c end
  end
  for i = 1, math.min(carriers, #enemies) do take(i) end
  while #team < carriers and #team < #cands do take(nil) end

  if levelPet then
    local abilities = pickAbilities(levelInfo.speciesID, levelInfo.level, enemies)
    local slot = math.min(ns.db.queueSlot or 1, #team + 1)
    table.insert(team, slot, { petID = levelPet, abilities = abilities, leveling = true })
  end
  return team
end

function A:Load(team)
  if not ns.CanChangeLoadout() then ns.Print(L.CANT_NOW) return end
  for slot, c in ipairs(team) do C_PetJournal.SetPetLoadOutInfo(slot, c.petID) end
  for slot, c in ipairs(team) do
    for a = 1, 3 do
      if c.abilities[a] then C_PetJournal.SetAbility(slot, a, c.abilities[a]) end
    end
  end
  if PetJournal_UpdatePetLoadOut then pcall(PetJournal_UpdatePetLoadOut) end
end

---------------------------------------------------------------------------
-- In battle: best of your three pets against the enemy's active pet
---------------------------------------------------------------------------
function A:BestSwap()
  local enemyActive = C_PetBattles.GetActivePet(ns.ENEMY)
  if not enemyActive then return end
  local enemy = A.EnemyFromBattle(enemyActive)
  local active = C_PetBattles.GetActivePet(ns.ALLY)
  local best, current
  for i = 1, C_PetBattles.GetNumPets(ns.ALLY) do
    local hp, maxHp = C_PetBattles.GetHealth(ns.ALLY, i), C_PetBattles.GetMaxHealth(ns.ALLY, i)
    if hp and hp > 0 then
      local ids = {}
      for slot = 1, 3 do
        local id = C_PetBattles.GetAbilityInfo(ns.ALLY, i, slot)
        if id then ids[#ids + 1] = id end
      end
      local family = C_PetBattles.GetPetType(ns.ALLY, i)
      local me = { family = family, level = C_PetBattles.GetLevel(ns.ALLY, i) or 25,
                   quality = C_PetBattles.GetBreedQuality(ns.ALLY, i), hpFrac = hp / math.max(1, maxHp),
                   attackTypes = typesFromIDs(ids, family) }
      local score, off, def = A.Score(me, enemy)
      local entry = { index = i, score = score, off = off, def = def }
      if i == active then current = entry end
      if not best or score > best.score then best = entry end
    end
  end
  return best, current, enemy
end

---------------------------------------------------------------------------
-- Known enemy teams of tamers (recorded the first time you fight them)
---------------------------------------------------------------------------
local function npcID(unit)
  local guid = UnitGUID(unit)
  if not guid or (issecretvalue and issecretvalue(guid)) then return end
  local kind, _, _, _, _, id = strsplit("-", guid)
  if kind ~= "Creature" then return end
  return tonumber(id)
end

ns:On("PET_BATTLE_OPENING_START", function()
  if C_PetBattles.IsWildBattle() then return end
  local id = npcID("target")
  if not id or UnitIsPlayer("target") then return end
  local pets = {}
  for i = 1, C_PetBattles.GetNumPets(ns.ENEMY) do
    pets[i] = { species = C_PetBattles.GetPetSpeciesID(ns.ENEMY, i), level = C_PetBattles.GetLevel(ns.ENEMY, i) }
  end
  if #pets > 0 then ns.db.enemyTeams[id] = { name = UnitName("target"), pets = pets } end
end)

-- enemies for the current target: wild pet or a tamer you fought before
function A:TargetEnemies()
  if not UnitExists("target") then return end
  local ok, wild = pcall(UnitIsWildBattlePet, "target")
  if ok and wild and not (issecretvalue and issecretvalue(wild)) then
    local species = UnitBattlePetSpeciesID("target")
    local e = species and A.EnemyFromSpecies(species, UnitBattlePetLevel("target"))
    return e and { e }, UnitName("target")
  end
  local id = npcID("target")
  local known = id and ns.db.enemyTeams[id]
  if known then
    local list = {}
    for _, p in ipairs(known.pets) do
      local e = p.species and A.EnemyFromSpecies(p.species, p.level)
      if e then list[#list + 1] = e end
    end
    if #list > 0 then return list, known.name end
  end
end

---------------------------------------------------------------------------
-- Suggestion card
---------------------------------------------------------------------------
local card
local function buildCard()
  card = S.Frame(UIParent, S.BG, S.ACCENT, "PetCompassSuggest")
  card:SetSize(330, 160)
  card:SetPoint("TOP", 0, -170)
  card:SetFrameStrata("DIALOG")
  card:EnableMouse(true)
  ns.MakeMovable(card, ns.db.suggest, false)
  ns.RestorePos(card, ns.db.suggest, "TOP", "TOP", 0, -170)
  card.title = S.Text(card, 13)
  card.title:SetPoint("TOPLEFT", 12, -10)
  card.title:SetPoint("RIGHT", -36, 0)
  card.close = S.Button(card, "X", 22, 22)
  card.close:SetPoint("TOPRIGHT", -8, -6)
  card.close:SetScript("OnClick", function() card:Hide() end)
  card.slots = {}
  for i = 1, 3 do
    local f = CreateFrame("Frame", nil, card)
    f:SetSize(96, 80)
    f:SetPoint("TOPLEFT", 12 + (i - 1) * 104, -44)
    f.pet = S.PetIcon(f, 40)
    f.pet:SetPoint("TOP")
    f.pet:SetScript("OnEnter", function(self)
      if not self.petID then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      local p = C.ownedPets[self.petID]
      if p then GameTooltip:AddLine(p.name, S.QualityColor(p.quality)) end
      GameTooltip:Show()
    end)
    f.pet:SetScript("OnLeave", GameTooltip_Hide)
    f.tag = S.Text(f, 9, S.ACCENT, "OUTLINE")
    f.tag:SetPoint("TOP", f.pet, "TOP", 0, 10)
    f.tag:SetText(L.LEVELING_TAG)
    f.name = S.Text(f, 10)
    f.name:SetPoint("TOP", f.pet, "BOTTOM", 0, -3)
    f.name:SetWidth(96)
    f.name:SetJustifyH("CENTER")
    f.abil = {}
    for a = 1, 3 do
      local t = f:CreateTexture(nil, "ARTWORK")
      t:SetSize(16, 16)
      t:SetPoint("TOP", f.name, "BOTTOM", (a - 2) * 18, -3)
      t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      f.abil[a] = t
    end
    card.slots[i] = f
  end
  card.load = S.Button(card, L.LOAD, 110, 24, "accent")
  card.load:SetPoint("BOTTOMRIGHT", -10, 8)
  card.load:SetScript("OnClick", function() A:Load(card.team); card:Hide() end)
  card.none = S.Text(card, 11, S.DIM)
  card.none:SetPoint("TOPLEFT", 12, -40)
  card.none:SetText(L.SUGGEST_NONE)
  card.hint = S.Text(card, 10, S.DIM)
  card.hint:SetPoint("BOTTOMLEFT", 12, 14)
  card.hint:SetPoint("RIGHT", card.load, "LEFT", -8, 0)
  card.hint:SetWordWrap(true)
end

function A:ShowFor(enemies, name)
  if not card then buildCard() end
  local team = self:Suggest(enemies)
  card.team = team
  card.title:SetText(L.SUGGEST_TITLE:format(name or "?"))
  card.none:SetShown(not team)
  card.load:SetShown(team ~= nil)
  local leveling = false
  for _, c in ipairs(team or {}) do if c.leveling then leveling = true end end
  card.hint:SetText(leveling and L.LEVELING_HINT or "")
  for i, f in ipairs(card.slots) do
    local c = team and team[i]
    if c then
      local p = C.ownedPets[c.petID]
      f.pet.petID = c.petID
      f.pet:SetPet(p.icon, p.quality, p.level)
      f.name:SetText(p.name)
      f.tag:SetShown(c.leveling == true)
      for a = 1, 3 do
        local id = c.abilities[a]
        local _, _, icon = id and C_PetBattles.GetAbilityInfoByID(id)
        f.abil[a]:SetTexture(icon)
        f.abil[a]:SetShown(icon ~= nil)
      end
      f:Show()
    else
      f:Hide()
    end
  end
  card:Show()
end

function A:ShowForTarget()
  local enemies, name = self:TargetEnemies()
  if enemies then self:ShowFor(enemies, name) else ns.Print(L.NO_TARGET) end
end

-- automatic offer when targeting (only if there is no linked team for it)
local pending
ns:On("PLAYER_TARGET_CHANGED", function()
  if not ns.db or not ns.db.suggest.auto or not ns.CanChangeLoadout() then
    if card then card:Hide() end
    return
  end
  if pending then pending:Cancel() end
  pending = C_Timer.NewTimer(0.3, function()
    pending = nil
    local id = npcID("target")
    if id and ns.Teams:FindByNpc(id) then return end
    local enemies, name = A:TargetEnemies()
    if enemies then A:ShowFor(enemies, name) elseif card then card:Hide() end
  end)
end)
ns:On("PET_BATTLE_OPENING_START", function() if card then card:Hide() end end)
