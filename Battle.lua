-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Battle helper: enemy team with counters, quality and capture hints.
local ADDON, ns = ...
local L = ns.L
local C = ns.Collection
local S = ns.Style

local frame, rows

local function createFrame()
  frame = S.Frame(UIParent, S.BG, S.BORDER, "PetCompassBattleFrame")
  frame:SetSize(310, 20)
  frame:SetFrameStrata("MEDIUM")
  ns.MakeMovable(frame, ns.db.battle, true)
  ns.RestorePos(frame, ns.db.battle, "TOP", "TOP", 260, -140)

  frame.swap = S.Text(frame, 11)
  frame.swap:SetPoint("BOTTOMLEFT", 10, 8)
  frame.swap:SetPoint("RIGHT", -10, 0)

  rows = {}
  for i = 1, 3 do
    local r = CreateFrame("Frame", nil, frame)
    r:SetSize(298, 40)
    r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 42)

    r.hl = r:CreateTexture(nil, "BACKGROUND")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(S.ACCENT[1], S.ACCENT[2], S.ACCENT[3], 0.12)
    r.hlBar = r:CreateTexture(nil, "ARTWORK")
    r.hlBar:SetTexture(S.WHITE)
    r.hlBar:SetVertexColor(unpack(S.ACCENT))
    r.hlBar:SetWidth(2)
    r.hlBar:SetPoint("TOPLEFT")
    r.hlBar:SetPoint("BOTTOMLEFT")

    r.pet = S.PetIcon(r, 36)
    r.pet:SetPoint("LEFT", 4, 0)
    r.icon = r.pet.icon

    r.name = S.Text(r, 13)
    r.name:SetPoint("TOPLEFT", r.pet, "TOPRIGHT", 8, -2)
    r.name:SetPoint("RIGHT", -64, 0)

    r.info = S.Text(r, 11, S.DIM)
    r.info:SetPoint("BOTTOMLEFT", r.pet, "BOTTOMRIGHT", 8, 2)

    r.tag = S.Text(r, 10, nil, "OUTLINE")
    r.tag:SetPoint("TOPRIGHT", -6, -4)
    r.owned = S.Text(r, 10, S.DIM)
    r.owned:SetPoint("BOTTOMRIGHT", -6, 4)
    rows[i] = r
  end
end

local function update()
  if not ns.db then return end
  if not frame then createFrame() end
  if not ns.db.battle.shown or not C_PetBattles.IsInBattle() then
    frame:Hide()
    return
  end

  local owner = ns.ENEMY
  local num = C_PetBattles.GetNumPets(owner) or 0
  local active = C_PetBattles.GetActivePet(owner)
  local wild = C_PetBattles.IsWildBattle()

  for i = 1, 3 do
    local r = rows[i]
    if i <= num then
      local name = C_PetBattles.GetName(owner, i)
      local petType = C_PetBattles.GetPetType(owner, i)
      local quality = C_PetBattles.GetBreedQuality(owner, i) or 1
      local speciesID = C_PetBattles.GetPetSpeciesID(owner, i)
      local hp = C_PetBattles.GetHealth(owner, i) or 0

      r.pet:SetPet(C_PetBattles.GetIcon(owner, i), quality, C_PetBattles.GetLevel(owner, i))
      r.icon:SetDesaturated(hp <= 0)
      r.name:SetText(name or "?")
      r.name:SetTextColor(S.QualityColor(quality))

      local best, worst = ns.BestAttackVs(petType), ns.WorstAttackVs(petType)
      r.info:SetText(("%s %s   |cff40ff40%s|r %s   |cffff6060%s|r %s"):format(
        ns.FamilyIconString(petType), ns.FamilyName(petType),
        L.USE, ns.FamilyIconString(best), L.AVOID, ns.FamilyIconString(worst)))

      r.tag:SetText("")
      r.owned:SetText("")
      if speciesID then
        local numCollected, limit = C_PetJournal.GetNumCollectedInfo(speciesID)
        local o = C:GetOwned(speciesID)
        if numCollected and limit then
          r.owned:SetText(("|cffaaaaaa%d/%d|r"):format(numCollected, limit))
        end
        if wild and numCollected and limit and numCollected < limit then
          if numCollected == 0 then
            r.tag:SetText("|cff40ff40" .. L.NEW .. "|r")
          elseif o and quality > o.best then
            r.tag:SetText("|cff4fc3f7" .. L.UPGRADE .. "|r")
          end
        end
      end

      r.hl:SetShown(i == active)
      r.hlBar:SetShown(i == active)
      r:Show()
    else
      r:Hide()
    end
  end

  -- which of your pets is best against the enemy's active pet
  local swapText = ""
  local best, current = ns.Advisor:BestSwap()
  if best then
    local icon = "|T" .. (C_PetBattles.GetIcon(ns.ALLY, best.index) or "") .. ":16|t "
    local name = C_PetBattles.GetName(ns.ALLY, best.index) or "?"
    local verdict = best.off > 1 and "|cff40ff40" or (best.off < 1 and "|cffff6060" or "|cffffffff")
    if current and best.index ~= current.index and best.score > current.score * 1.15 then
      swapText = L.SWAP_TO:format(icon .. verdict .. name .. "|r")
    else
      swapText = L.ACTIVE_BEST:format(icon .. verdict .. name .. "|r")
    end
  end
  frame.swap:SetText(swapText)
  frame:SetHeight(10 + math.max(num, 1) * 42 + (swapText ~= "" and 24 or 0))
  frame:SetShown(num > 0)
end
ns.UpdateBattle = update

ns:Listen("SETTINGS_CHANGED", update)
ns:On("PET_BATTLE_OPENING_START", function() C:Need(); update() end)
ns:On("PET_BATTLE_PET_CHANGED", update)
ns:On("PET_BATTLE_HEALTH_CHANGED", update)
ns:On("PET_BATTLE_PET_ROUND_RESULTS", update)
ns:On("PET_BATTLE_CLOSE", function() if frame then frame:Hide() end end)
