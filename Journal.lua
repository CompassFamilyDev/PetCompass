-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Pet journal: groups duplicate pets of a species into one expandable entry
-- and adds a PetCompass button.
local ADDON, ns = ...
local L = ns.L
local S = ns.Style

local J = {}
ns.Journal = J

local expanded = {}   -- speciesID -> true
local hooked = false

local function score(petID, level)
  local _, _, _, _, rarity = C_PetJournal.GetPetStats(petID)
  return (level or 0) * 10 + (rarity or 0)
end

-- Rebuilds the journal list with grouped entries. Blizzard's buttons only
-- read elementData.index, the extra fields are ours.
function J:Rebuild()
  if not (ns.db and ns.db.journalGroup) or ns.Collection.scanning then return end
  local sb = PetJournal and PetJournal.ScrollBox
  if not sb or not sb.SetDataProvider then return end

  local groups, order = {}, {}
  for i = 1, C_PetJournal.GetNumPets() do
    local petID, speciesID, owned, _, level = C_PetJournal.GetPetInfoByIndex(i)
    if owned and petID and speciesID then
      local g = groups[speciesID]
      if not g then
        g = {}
        groups[speciesID] = g
        table.insert(order, { species = speciesID })
      end
      table.insert(g, { index = i, score = score(petID, level) })
    else
      table.insert(order, { index = i })
    end
  end

  local list = {}
  for _, e in ipairs(order) do
    if e.index then
      table.insert(list, { index = e.index })
    else
      local g = groups[e.species]
      if #g == 1 then
        table.insert(list, { index = g[1].index })
      else
        table.sort(g, function(a, b) return a.score > b.score end)
        table.insert(list, { index = g[1].index, pcGroup = e.species, pcCount = #g })
        if expanded[e.species] then
          for k = 2, #g do table.insert(list, { index = g[k].index, pcChild = true }) end
        end
      end
    end
  end

  if ns.db.journalGroupsFirst then
    local grouped, rest, inGroup = {}, {}, false
    for _, e in ipairs(list) do
      if e.pcGroup then inGroup = true; table.insert(grouped, e)
      elseif e.pcChild and inGroup then table.insert(grouped, e)
      else inGroup = false; table.insert(rest, e) end
    end
    for _, e in ipairs(rest) do table.insert(grouped, e) end
    list = grouped
  end

  local retain = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition
  sb:SetDataProvider(CreateDataProvider(list), retain)
end

local function decorate(button, elementData)
  if not button.pcBadge then
    local b = CreateFrame("Button", nil, button, "BackdropTemplate")
    b:SetSize(38, 18)
    b:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -40, 4)
    b:SetFrameLevel(button:GetFrameLevel() + 5)
    S.Panel(b, { 0, 0, 0, 0.75 }, S.ACCENT)
    b.text = S.Text(b, 10, S.ACCENT, "OUTLINE")
    b.text:SetPoint("LEFT", 4, 0)
    b.sign = b:CreateTexture(nil, "OVERLAY")
    b.sign:SetSize(12, 12)
    b.sign:SetPoint("RIGHT", -3, 0)
    b:SetScript("OnClick", function(self)
      if not self.speciesID then return end
      expanded[self.speciesID] = not expanded[self.speciesID] or nil
      J:Rebuild()
    end)
    S.Tooltip(b, function(self) return L.GROUP_TIP:format(self.count or 0) end)
    button.pcBadge = b

    local bar = button:CreateTexture(nil, "OVERLAY")
    bar:SetTexture(S.WHITE)
    bar:SetVertexColor(S.ACCENT[1], S.ACCENT[2], S.ACCENT[3], 0.8)
    bar:SetWidth(3)
    bar:SetPoint("TOPLEFT", 0, -2)
    bar:SetPoint("BOTTOMLEFT", 0, 2)
    button.pcChildBar = bar
  end

  local badge = button.pcBadge
  if elementData and elementData.pcGroup and ns.db.journalGroup then
    badge.speciesID = elementData.pcGroup
    badge.count = elementData.pcCount
    badge.text:SetText(elementData.pcCount .. "x")
    badge.sign:SetTexture(expanded[elementData.pcGroup]
      and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
    badge:Show()
  else
    badge:Hide()
  end
  button.pcChildBar:SetShown(elementData and elementData.pcChild and ns.db.journalGroup or false)
end

local function addOpenButton()
  if PetJournal.pcButton then return end
  local b = S.Button(PetJournal, L.JOURNAL_BUTTON, 96, 22, "accent")
  local find = PetJournalFindBattle or (PetJournal and PetJournal.FindBattleButton)
  if find then
    b:SetPoint("RIGHT", find, "LEFT", -6, 0)
  else
    b:SetPoint("BOTTOMRIGHT", PetJournal, "BOTTOMRIGHT", -150, 6)
  end
  b:SetFrameLevel(PetJournal:GetFrameLevel() + 20)
  b:SetScript("OnClick", function() ns.UI:Toggle() end)
  PetJournal.pcButton = b

  local w = S.Button(PetJournal, "Wowhead", 80, 22)
  w:SetPoint("RIGHT", b, "LEFT", -4, 0)
  w:SetFrameLevel(PetJournal:GetFrameLevel() + 20)
  w:SetScript("OnClick", function()
    local card = PetJournalPetCard
    local speciesID = card and card.speciesID
    if not speciesID and PetJournal.pcPetID then
      speciesID = C_PetJournal.GetPetInfoByPetID(PetJournal.pcPetID)
    end
    if speciesID then ns.ShowLink("pet", speciesID, (C_PetJournal.GetPetInfoBySpeciesID(speciesID))) end
  end)
  PetJournal.pcWowhead = w
end

local function hook()
  if hooked or not PetJournal then return end
  hooked = true
  if PetJournal_UpdatePetList then
    hooksecurefunc("PetJournal_UpdatePetList", function() J:Rebuild() end)
  end
  if ScrollUtil and ScrollUtil.AddInitializedFrameCallback and PetJournal.ScrollBox then
    ScrollUtil.AddInitializedFrameCallback(PetJournal.ScrollBox, function(_, frame, elementData)
      decorate(frame, elementData)
    end, J)
  elseif PetJournal_InitPetButton then
    hooksecurefunc("PetJournal_InitPetButton", decorate)
  end
  addOpenButton()
  if PetJournal:IsShown() then J:Rebuild() end
end

ns:On("ADDON_LOADED", function(_, name)
  if name == "Blizzard_Collections" then hook() end
end)
ns:Listen("LOGIN", function()
  if C_AddOns.IsAddOnLoaded("Blizzard_Collections") then hook() end
end)

ns:Listen("SETTINGS_CHANGED", function()
  if not hooked then return end
  if ns.db.journalGroup then
    J:Rebuild()
  elseif PetJournal_UpdatePetList then
    PetJournal_UpdatePetList()
  end
end)
