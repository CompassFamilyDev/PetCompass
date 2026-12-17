-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Main window: sidebar navigation with Overview, Teams, Leveling, Map, Options.
local ADDON, ns = ...
local L = ns.L
local C = ns.Collection
local S = ns.Style

local UI = {}
ns.UI = UI

local W, H = 780, 520
local SIDEBAR = 180
local CW = W - SIDEBAR - 32           -- content width
local main, pages, navButtons = nil, {}, {}

local function petInfo(petID)
  local speciesID, customName, level, xp, maxXp, _, _, name, icon, petType = C_PetJournal.GetPetInfoByPetID(petID)
  if not speciesID then return nil end
  local health, maxHealth, _, _, rarity = C_PetJournal.GetPetStats(petID)
  return {
    speciesID = speciesID, name = customName or name or "?", level = level or 1,
    xp = xp or 0, maxXp = maxXp or 1, icon = icon, petType = petType,
    health = health or 0, maxHealth = maxHealth or 1, quality = rarity or 1,
  }
end

local function openInJournal(speciesID)
  if not C_AddOns.IsAddOnLoaded("Blizzard_Collections") then C_AddOns.LoadAddOn("Blizzard_Collections") end
  if not (CollectionsJournal and CollectionsJournal:IsShown()) then
    ToggleCollectionsJournal(COLLECTIONS_JOURNAL_TAB_INDEX_PETS or 2)
  end
  if PetJournal_SelectSpecies then pcall(PetJournal_SelectSpecies, PetJournal, speciesID) end
end

local function speciesTooltip(owner, speciesID)
  local s = C.species[speciesID]
  if not s then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine(s.name, 1, 1, 1)
  GameTooltip:AddLine(ns.FamilyIconString(s.petType) .. " " .. ns.FamilyName(s.petType), 0.8, 0.8, 0.8)
  local o = C:GetOwned(speciesID)
  if o then
    local r, g, b = S.QualityColor(o.best)
    GameTooltip:AddLine(("%d/3"):format(o.count), r, g, b)
  else
    GameTooltip:AddLine(L.MISSING, S.RED[1], S.RED[2], S.RED[3])
  end
  if s.source ~= "" then GameTooltip:AddLine(s.source, 0.7, 0.7, 0.7, true) end
  GameTooltip:AddLine(L.WOWHEAD_TIP, 0.5, 0.5, 0.5)
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Overview
---------------------------------------------------------------------------
local function BuildOverview(page)
  -- stat tiles
  local tiles = {}
  local tileW = (CW - 30) / 4
  local tileDefs = { L.TILE_SPECIES, L.TILE_PETS, L.TILE_MAX, L.TILE_RARE }
  for i, label in ipairs(tileDefs) do
    local t = S.Frame(page, S.BG2, S.BORDER)
    t:SetSize(tileW, 74)
    t:SetPoint("TOPLEFT", (i - 1) * (tileW + 10), 0)
    t.value = S.Text(t, 22)
    t.value:SetPoint("TOPLEFT", 12, -12)
    t.extra = S.Text(t, 12, S.DIM)
    t.extra:SetPoint("BOTTOMLEFT", t.value, "BOTTOMRIGHT", 4, 2)
    t.label = S.Text(t, 10, S.DIM)
    t.label:SetPoint("TOPLEFT", t.value, "BOTTOMLEFT", 0, -4)
    t.label:SetText(label:upper())
    t.bar = S.Bar(t, 3)
    t.bar:SetPoint("BOTTOMLEFT", 12, 10)
    t.bar:SetPoint("BOTTOMRIGHT", -12, 10)
    tiles[i] = t
  end

  local cardW = (CW - 10) / 2

  -- active team
  local team = S.Card(page, L.CARD_TEAM)
  team:SetSize(cardW, 196)
  team:SetPoint("TOPLEFT", 0, -86)
  team.suggest = S.Button(team, L.SUGGEST_BUTTON, 120, 20, "accent")
  team.suggest:SetPoint("TOPRIGHT", -8, -6)
  team.suggest:SetScript("OnClick", function() ns.Advisor:ShowForTarget() end)
  team.slots = {}
  for slot = 1, 3 do
    local r = CreateFrame("Frame", nil, team)
    r:SetSize(cardW - 24, 48)
    r:SetPoint("TOPLEFT", 12, -30 - (slot - 1) * 54)
    r.pet = S.PetIcon(r, 42)
    r.pet:SetPoint("LEFT")
    r.name = S.Text(r, 13)
    r.name:SetPoint("TOPLEFT", r.pet, "TOPRIGHT", 10, -3)
    r.name:SetPoint("RIGHT")
    r.sub = S.Text(r, 10, S.DIM)
    r.sub:SetPoint("LEFT", r.pet, "RIGHT", 10, -1)
    r.hp = S.Bar(r, 4, S.GREEN)
    r.hp:SetPoint("BOTTOMLEFT", r.pet, "BOTTOMRIGHT", 10, 3)
    r.hp:SetPoint("RIGHT")
    team.slots[slot] = r
  end

  -- zone
  local zone = S.Card(page, L.CARD_ZONE)
  zone:SetSize(cardW, 196)
  zone:SetPoint("TOPRIGHT", 0, -86)
  zone.count = S.Text(zone, 11, S.ACCENT)
  zone.count:SetPoint("TOPRIGHT", -12, -10)
  zone.count:SetJustifyH("RIGHT")
  zone.name = S.Text(zone, 14)
  zone.name:SetPoint("TOPLEFT", 12, -28)
  zone.name:SetPoint("RIGHT", -12, 0)
  zone.bar = S.Bar(zone, 3)
  zone.bar:SetPoint("TOPLEFT", 12, -50)
  zone.bar:SetPoint("TOPRIGHT", -12, -50)
  zone.empty = S.Text(zone, 11, S.DIM)
  zone.empty:SetPoint("TOPLEFT", 12, -64)
  zone.empty:SetPoint("RIGHT", -12, 0)
  zone.empty:SetWordWrap(true)
  zone.empty:SetText(L.NO_ZONE_PETS)
  zone.icons = {}
  local PER_ROW, ICON = 8, 32
  local gap = ((cardW - 24) - PER_ROW * ICON) / (PER_ROW - 1)
  for i = 1, PER_ROW * 3 do
    local ic = S.PetIcon(zone, ICON)
    local row, col = math.floor((i - 1) / PER_ROW), (i - 1) % PER_ROW
    ic:SetPoint("TOPLEFT", 12 + col * (ICON + gap), -62 - row * (ICON + 8))
    ic:SetScript("OnEnter", function(self) speciesTooltip(self, self.speciesID) end)
    ic:SetScript("OnLeave", GameTooltip_Hide)
    ic:SetScript("OnClick", function(self)
      if ns.LinkClick(self.speciesID) then return end
      openInJournal(self.speciesID)
    end)
    zone.icons[i] = ic
  end
  zone.more = S.Text(zone, 11, S.DIM)
  zone.more:SetPoint("BOTTOMRIGHT", -12, 10)
  zone.more:SetJustifyH("RIGHT")

  -- queue
  local queue = S.Card(page, L.CARD_QUEUE)
  queue:SetSize(CW, 92)
  queue:SetPoint("TOPLEFT", 0, -292)
  queue.next = S.Button(queue, L.QUEUE_NEXT, 110, 24, "accent")
  queue.next:SetPoint("TOPRIGHT", -12, -8)
  queue.next:SetScript("OnClick", function() ns.Queue:LoadNext() end)
  queue.empty = S.Text(queue, 11, S.DIM)
  queue.empty:SetPoint("TOPLEFT", 12, -42)
  queue.empty:SetText(L.QUEUE_EMPTY)
  queue.items = {}
  local qW = (CW - 24 - 40) / 5
  for i = 1, 5 do
    local it = CreateFrame("Frame", nil, queue)
    it:SetSize(qW, 40)
    it:SetPoint("TOPLEFT", 12 + (i - 1) * (qW + 10), -38)
    it.pet = S.PetIcon(it, 36)
    it.pet:SetPoint("LEFT")
    it.name = S.Text(it, 11)
    it.name:SetPoint("TOPLEFT", it.pet, "TOPRIGHT", 6, -4)
    it.name:SetPoint("RIGHT")
    it.bar = S.Bar(it, 3)
    it.bar:SetPoint("BOTTOMLEFT", it.pet, "BOTTOMRIGHT", 6, 6)
    it.bar:SetPoint("RIGHT")
    queue.items[i] = it
  end

  function page:Refresh()
    local st = C.stats
    tiles[1].value:SetText(st.species)
    tiles[1].extra:SetText(C.speciesReady and ("/ %d"):format(C.totalSpecies) or "")
    tiles[1].bar:SetValue(C.totalSpecies > 0 and st.species / C.totalSpecies or 0)
    tiles[2].value:SetText(st.pets)
    tiles[2].bar:SetValue(math.min(1, st.pets / 1000))
    tiles[3].value:SetText(st.max)
    tiles[3].bar:SetValue(st.pets > 0 and st.max / st.pets or 0)
    tiles[4].value:SetText(st.rare)
    tiles[4].bar:SetValue(st.pets > 0 and st.rare / st.pets or 0)

    for slot = 1, 3 do
      local r = team.slots[slot]
      local petID = C_PetJournal.GetPetLoadOutInfo(slot)
      local p = petID and petInfo(petID)
      if p then
        r.pet:SetPet(p.icon, p.quality, p.level)
        r.name:SetText(p.name)
        r.name:SetTextColor(S.QualityColor(p.quality))
        r.sub:SetText(("%s %s"):format(ns.FamilyIconString(p.petType, 12), ns.FamilyName(p.petType)))
        r.hp:SetValue(p.health / math.max(1, p.maxHealth))
        r.hp:SetStatusBarColor(unpack(p.health <= 0 and S.RED or S.GREEN))
        r:Show()
      else
        r:Hide()
      end
    end

    local names = C:CurrentZoneNames()
    local list = C:GetZoneSpecies(names, C_Map.GetBestMapForUnit("player"))
    local have = 0
    for _, id in ipairs(list) do if C:GetOwned(id) then have = have + 1 end end
    zone.name:SetText(names[1] or "?")
    zone.count:SetText(#list > 0 and ("%d/%d"):format(have, #list) or "")
    zone.bar:SetValue(#list > 0 and have / #list or 0)
    zone.empty:SetShown(#list == 0)
    for i, ic in ipairs(zone.icons) do
      local id = list[i]
      if id then
        local o = C:GetOwned(id)
        ic.speciesID = id
        ic:SetPet(C.species[id].icon, o and o.best, o and (o.count .. "/3") or nil, not o)
        ic:Show()
      else
        ic:Hide()
      end
    end
    zone.more:SetText(#list > #zone.icons and L.MORE:format(#list - #zone.icons) or "")

    local q = {}
    for _, petID in ipairs(ns.db.queue) do
      local p = petInfo(petID)
      if p and p.level < ns.MAX_LEVEL then table.insert(q, p) end
    end
    queue.empty:SetShown(#q == 0)
    for i, it in ipairs(queue.items) do
      local p = q[i]
      if p then
        it.pet:SetPet(p.icon, p.quality, p.level)
        it.name:SetText(p.name)
        it.bar:SetValue(p.xp / math.max(1, p.maxXp))
        it:Show()
      else
        it:Hide()
      end
    end
  end

  local function live() if page:IsVisible() then page:Refresh() end end
  ns:Listen("COLLECTION_UPDATED", live)
  ns:Listen("QUEUE_CHANGED", live)
  ns:Listen("SPAWNS_CHANGED", live)
  ns:On("PET_JOURNAL_LIST_UPDATE", live)
  ns:On("ZONE_CHANGED_NEW_AREA", live)
end

---------------------------------------------------------------------------
-- Teams
---------------------------------------------------------------------------
local function BuildTeams(page)
  local name = S.EditBox(page, 220, 28, L.TEAM_NAME)
  name:SetPoint("TOPLEFT")
  local save = S.Button(page, L.SAVE_TEAM, 170, 28, "accent")
  save:SetPoint("LEFT", name, "RIGHT", 8, 0)
  local function doSave()
    ns.Teams:SaveCurrent(name:GetText())
    name:SetText("")
    name:ClearFocus()
  end
  save:SetScript("OnClick", doSave)
  name:SetScript("OnEnterPressed", doSave)

  local search = S.EditBox(page, CW - 406, 28, L.SEARCH)
  search:SetPoint("TOPRIGHT")

  local list = S.List(page, 54, 7, function(l)
    local r = S.Frame(l, S.BG2, S.BORDER)
    r.pets = {}
    for p = 1, 3 do
      local ic = S.PetIcon(r, 38)
      ic:SetPoint("LEFT", 8 + (p - 1) * 42, 0)
      ic:EnableMouse(false)
      r.pets[p] = ic
    end
    r.name = S.Text(r, 14)
    r.name:SetPoint("TOPLEFT", 142, -10)
    r.name:SetPoint("RIGHT", -190, 0)
    r.npc = S.Text(r, 11, S.DIM)
    r.npc:SetPoint("BOTTOMLEFT", 142, 10)
    r.npc:SetPoint("RIGHT", -190, 0)
    r.del = S.Button(r, "X", 28, 28, "danger")
    r.del:SetPoint("RIGHT", -10, 0)
    S.Tooltip(r.del, L.DELETE_TIP)
    r.del:SetScript("OnClick", function() if IsShiftKeyDown() then ns.Teams:Delete(r.teamID) end end)
    r.link = S.Button(r, L.LINK, 50, 28)
    r.link:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
    S.Tooltip(r.link, L.LINK_TIP)
    r.link:SetScript("OnClick", function() ns.Teams:LinkTarget(r.teamID) end)
    r.load = S.Button(r, L.LOAD, 80, 28, "accent")
    r.load:SetPoint("RIGHT", r.link, "LEFT", -6, 0)
    r.load:SetScript("OnClick", function() ns.Teams:Load(r.teamID) end)
    return r
  end, function(r, id)
    local team = ns.db.teams[id]
    r.teamID = id
    r.name:SetText(team.name)
    r.npc:SetText(team.npcName and L.LINKED_TO:format(team.npcName) or L.NOT_LINKED)
    local loaded = ns.Teams:IsLoaded(id)
    r:SetBackdropBorderColor(unpack(loaded and S.ACCENT or S.BORDER))
    for p = 1, 3 do
      local pet = team.pets[p]
      local ic = r.pets[p]
      if pet and pet.leveling then
        ic:SetPet("Interface\\Icons\\INV_Pet_BattlePetTraining", 1, "Q")
      elseif pet and pet.petID then
        local info = petInfo(pet.petID)
        if info then ic:SetPet(info.icon, info.quality, info.level) else ic:SetPet(nil, 1, nil, true) end
      else
        ic:SetPet(nil, 1, nil, true)
      end
    end
  end, 6)
  list:SetPoint("TOPLEFT", 0, -40)
  list:SetPoint("RIGHT")
  list.empty:SetText(L.NO_TEAMS)

  function page:Refresh()
    list:SetData(ns.Teams:Sorted(search:GetText()))
  end
  search:HookScript("OnTextChanged", function() page:Refresh() end)
  local function live() if page:IsVisible() then page:Refresh() end end
  ns:Listen("TEAMS_CHANGED", live)
  ns:On("PET_JOURNAL_LIST_UPDATE", live)
end

---------------------------------------------------------------------------
-- Leveling
---------------------------------------------------------------------------
local function BuildQueue(page)
  local colW = (CW - 16) / 2

  local enabled = S.Toggle(page, L.QUEUE_ENABLED,
    function() return ns.db.queueEnabled end,
    function(v) ns.db.queueEnabled = v end, 220)
  enabled:SetPoint("TOPLEFT", 0, -2)

  local slotLabel = S.Text(page, 11, S.DIM)
  slotLabel:SetText(L.QUEUE_SLOT:upper())
  local slotBtns = {}
  local function paintSlots() for i, b in ipairs(slotBtns) do b:SetSelected(ns.db.queueSlot == i) end end
  for i = 1, 3 do
    local b = S.Button(page, tostring(i), 28, 26)
    b:SetScript("OnClick", function() ns.db.queueSlot = i; paintSlots() end)
    S.Tooltip(b, L.QUEUE_SLOT_TIP)
    slotBtns[i] = b
  end
  local nextBtn = S.Button(page, L.QUEUE_NEXT, 120, 26, "accent")
  nextBtn:SetPoint("TOPRIGHT", 0, 0)
  nextBtn:SetScript("OnClick", function() ns.Queue:LoadNext() end)
  slotBtns[3]:SetPoint("RIGHT", nextBtn, "LEFT", -16, 0)
  slotBtns[2]:SetPoint("RIGHT", slotBtns[3], "LEFT", -2, 0)
  slotBtns[1]:SetPoint("RIGHT", slotBtns[2], "LEFT", -2, 0)
  slotLabel:SetPoint("RIGHT", slotBtns[1], "LEFT", -8, 0)

  -- left: queue
  local qCard = S.Card(page, "")
  qCard:SetSize(colW, 380)
  qCard:SetPoint("TOPLEFT", 0, -40)
  local qList = S.List(qCard, 44, 7, function(l)
    local r = S.Frame(l, S.BG3, S.BORDER)
    r.pet = S.PetIcon(r, 36)
    r.pet:SetPoint("LEFT", 4, 0)
    r.pet:EnableMouse(false)
    r.name = S.Text(r, 12)
    r.name:SetPoint("TOPLEFT", r.pet, "TOPRIGHT", 8, -3)
    r.name:SetPoint("RIGHT", -76, 0)
    r.bar = S.Bar(r, 3)
    r.bar:SetPoint("BOTTOMLEFT", r.pet, "BOTTOMRIGHT", 8, 4)
    r.bar:SetPoint("RIGHT", -76, 0)
    r.del = S.Button(r, "X", 24, 24, "danger")
    r.del:SetPoint("RIGHT", -6, 0)
    r.del:SetScript("OnClick", function() ns.Queue:Remove(r.index) end)
    r.top = S.Button(r, L.QUEUE_TOP, 38, 24)
    r.top:SetPoint("RIGHT", r.del, "LEFT", -4, 0)
    r.top:SetScript("OnClick", function() ns.Queue:MoveToTop(r.index) end)
    return r
  end, function(r, petID, index)
    local p = petInfo(petID)
    r.index = index
    if not p then r:Hide() return end
    r.pet:SetPet(p.icon, p.quality, p.level)
    r.name:SetText(("%d. %s"):format(index, p.name))
    r.name:SetTextColor(S.QualityColor(p.quality))
    r.bar:SetValue(p.xp / math.max(1, p.maxXp))
    r.top:SetEnabled(index > 1)
  end, 4)
  qList:SetPoint("TOPLEFT", 10, -30)
  qList:SetPoint("RIGHT", -6, 0)
  qList.empty:SetText(L.QUEUE_EMPTY)

  -- right: add
  local aCard = S.Card(page, L.SEARCH_HEADER)
  aCard:SetSize(colW, 380)
  aCard:SetPoint("TOPRIGHT", 0, -40)
  local search = S.EditBox(aCard, colW - 24, 26, L.SEARCH)
  search:SetPoint("TOPLEFT", 12, -28)
  local results = {}
  local aList = S.List(aCard, 40, 7, function(l)
    local r = S.Frame(l, S.BG3, S.BORDER)
    r.pet = S.PetIcon(r, 32)
    r.pet:SetPoint("LEFT", 4, 0)
    r.pet:EnableMouse(false)
    r.name = S.Text(r, 12)
    r.name:SetPoint("LEFT", r.pet, "RIGHT", 8, 0)
    r.name:SetPoint("RIGHT", -40, 0)
    r.add = S.Button(r, "+", 26, 26, "accent")
    r.add:SetPoint("RIGHT", -6, 0)
    r.add:SetScript("OnClick", function() ns.Queue:Add(r.petID) end)
    return r
  end, function(r, petID)
    local p = C.ownedPets[petID]
    r.petID = petID
    r.pet:SetPet(p.icon, p.quality, p.level)
    r.name:SetText(p.name .. "  " .. ns.FamilyIconString(p.petType, 12))
    r.name:SetTextColor(S.QualityColor(p.quality))
  end, 4)
  aList:SetPoint("TOPLEFT", 10, -62)
  aList:SetPoint("RIGHT", -6, 0)

  function page:Refresh()
    paintSlots()
    qCard.title:SetText(L.QUEUE_HEADER:format(#ns.db.queue):upper())
    qList:SetData(ns.db.queue)

    wipe(results)
    local term = (search:GetText() or ""):lower()
    for petID, p in pairs(C.ownedPets) do
      if p.canBattle and p.level < ns.MAX_LEVEL and not ns.Queue:Contains(petID)
        and (term == "" or (p.name or ""):lower():find(term, 1, true)) then
        table.insert(results, petID)
      end
    end
    table.sort(results, function(a, b)
      local pa, pb = C.ownedPets[a], C.ownedPets[b]
      if pa.level ~= pb.level then return pa.level > pb.level end
      return (pa.name or "") < (pb.name or "")
    end)
    aList:SetData(results)
  end

  search:HookScript("OnTextChanged", function() aList.offset = 0; page:Refresh() end)
  local function live() if page:IsVisible() then page:Refresh() end end
  ns:Listen("QUEUE_CHANGED", live)
  ns:Listen("COLLECTION_UPDATED", live)
end

---------------------------------------------------------------------------
-- Map
---------------------------------------------------------------------------
local dialog
local function ShowDialog(mode)
  if not dialog then
    dialog = S.Frame(UIParent, S.BG, S.ACCENT, "PetCompassDataDialog")
    dialog:SetSize(460, 260)
    dialog:SetPoint("CENTER")
    dialog:SetFrameStrata("FULLSCREEN_DIALOG")
    dialog:EnableMouse(true)
    dialog.hint = S.Text(dialog, 11, S.DIM)
    dialog.hint:SetPoint("TOPLEFT", 14, -12)
    local box = S.Frame(dialog, S.BG2, S.BORDER)
    box:SetPoint("TOPLEFT", 12, -32)
    box:SetPoint("BOTTOMRIGHT", -12, 48)
    local edit = CreateFrame("EditBox", nil, box)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(true)
    edit:SetFontObject(ChatFontSmall)
    edit:SetPoint("TOPLEFT", 8, -8)
    edit:SetPoint("BOTTOMRIGHT", -8, 8)
    edit:SetScript("OnEscapePressed", function() dialog:Hide() end)
    dialog.edit = edit
    dialog.ok = S.Button(dialog, L.IMPORT, 120, 26, "accent")
    dialog.ok:SetPoint("BOTTOMRIGHT", dialog, "BOTTOM", -4, 12)
    dialog.ok:SetScript("OnClick", function()
      ns.Spawns:Import(edit:GetText())
      dialog:Hide()
    end)
    dialog.close = S.Button(dialog, L.CLOSE, 120, 26)
    dialog.close:SetPoint("BOTTOMLEFT", dialog, "BOTTOM", 4, 12)
    dialog.close:SetScript("OnClick", function() dialog:Hide() end)
    tinsert(UISpecialFrames, "PetCompassDataDialog")
  end
  if mode == "export" then
    dialog.hint:SetText(L.EXPORT_HINT)
    ns.Share:Reset()
    dialog.edit:SetText(ns.Spawns:Export())
    dialog.edit:HighlightText()
    dialog.ok:Hide()
  else
    dialog.hint:SetText(L.IMPORT_HINT)
    dialog.edit:SetText("")
    dialog.ok:Show()
  end
  dialog:Show()
  dialog.edit:SetFocus()
end

ns.ShowDataDialog = ShowDialog

local function BuildMap(page)
  local card = S.Card(page, L.NAV_MAP)
  card:SetSize(CW, 202)
  card:SetPoint("TOPLEFT")
  local toggles = {
    { L.MAP_MINIMAP,      function() return ns.db.map.minimap end,       function(v) ns.db.map.minimap = v end },
    { L.MAP_WORLD,        function() return ns.db.map.world end,         function(v) ns.db.map.world = v end },
    { L.MAP_VENDORS,      function() return ns.db.map.vendors end,       function(v) ns.db.map.vendors = v end },
    { L.MAP_ONLY_MISSING, function() return ns.db.map.onlyMissing end,   function(v) ns.db.map.onlyMissing = v end },
    { L.MAP_TRACKING,     function() return ns.db.map.blizzTracking end, function(v) ns.db.map.blizzTracking = v end },
  }
  for i, t in ipairs(toggles) do
    local tg = S.Toggle(card, t[1], t[2], t[3], CW - 30)
    tg:SetPoint("TOPLEFT", 14, -30 - (i - 1) * 32)
  end

  local data = S.Card(page, L.MAP_DATA)
  data:SetSize(CW, 150)
  data:SetPoint("TOPLEFT", 0, -214)
  data.stats = S.Text(data, 16)
  data.stats:SetPoint("TOPLEFT", 14, -30)
  data.info = S.Text(data, 11, S.DIM)
  data.info:SetPoint("TOPLEFT", 14, -56)
  data.info:SetPoint("RIGHT", -14, 0)
  data.info:SetWordWrap(true)
  data.info:SetText(L.MAP_INFO)
  local exp = S.Button(data, L.EXPORT, 120, 26)
  exp:SetPoint("BOTTOMLEFT", 14, 12)
  exp:SetScript("OnClick", function() ShowDialog("export") end)
  local imp = S.Button(data, L.IMPORT, 120, 26, "accent")
  imp:SetPoint("LEFT", exp, "RIGHT", 8, 0)
  imp:SetScript("OnClick", function() ShowDialog("import") end)

  function page:Refresh()
    local points, species, vendors = ns.Spawns:Stats()
    data.stats:SetText(L.MAP_STATS:format(points, species, vendors))
  end
  ns:Listen("SPAWNS_CHANGED", function() if page:IsVisible() then page:Refresh() end end)
end

---------------------------------------------------------------------------
-- Options
---------------------------------------------------------------------------
local function BuildOptions(page)
  local card = S.Card(page, L.NAV_OPTIONS)
  card:SetSize(CW, 326)
  card:SetPoint("TOPLEFT")
  local opts = {
    { L.OPT_ZONE,         function() return ns.db.zone.shown end,       function(v) ns.db.zone.shown = v end },
    { L.OPT_ONLY_MISSING, function() return ns.db.zone.onlyMissing end, function(v) ns.db.zone.onlyMissing = v end },
    { L.OPT_BATTLE,       function() return ns.db.battle.shown end,     function(v) ns.db.battle.shown = v end },
    { L.OPT_AUTOLOAD,     function() return ns.db.autoLoad end,         function(v) ns.db.autoLoad = v end },
    { L.OPT_LOCK,         function() return ns.db.locked end,           function(v) ns.db.locked = v end },
    { L.OPT_SUGGEST,      function() return ns.db.suggest.auto end,    function(v) ns.db.suggest.auto = v end },
    { L.OPT_GROUP,        function() return ns.db.journalGroup end,     function(v) ns.db.journalGroup = v end },
    { L.OPT_GROUP_FIRST,  function() return ns.db.journalGroupsFirst end, function(v) ns.db.journalGroupsFirst = v end },
    { L.OPT_MINIMAP_BTN,  function() return not ns.db.minimapButton.hide end, function(v) ns.db.minimapButton.hide = not v end },
  }
  for i, o in ipairs(opts) do
    local tg = S.Toggle(card, o[1], o[2], o[3], CW - 30)
    tg:SetPoint("TOPLEFT", 14, -30 - (i - 1) * 32)
  end
  local help = S.Text(page, 11, S.DIM)
  help:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 2, -12)
  help:SetText(L.HELP)
  function page:Refresh() end
end

---------------------------------------------------------------------------
-- Secure revive / bandage buttons
---------------------------------------------------------------------------
local function SecureButton(parent, kind, value, icon, size)
  local b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate,BackdropTemplate")
  b:SetSize(size, size)
  S.Panel(b, { 0, 0, 0, 0.6 }, S.BORDER)
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("type", kind)
  b:SetAttribute(kind, value)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 1, -1)
  b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.icon:SetTexture(icon)
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cd:SetAllPoints(b.icon)
  b.count = S.Text(b, 11, nil, "OUTLINE")
  b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  b:HookScript("OnLeave", function(self) self:SetBackdropBorderColor(unpack(S.BORDER)) GameTooltip_Hide() end)
  return b
end

local function BuildHeal(sidebar)
  local label = S.Text(sidebar, 10, S.DIM)
  label:SetPoint("BOTTOMLEFT", 16, 58)
  label:SetText(L.HEAL:upper())

  local revive = SecureButton(sidebar, "spell", C_Spell.GetSpellName(ns.REVIVE_SPELL) or ns.REVIVE_SPELL,
    C_Spell.GetSpellTexture(ns.REVIVE_SPELL), 38)
  revive:SetPoint("BOTTOMLEFT", 14, 14)
  revive:HookScript("OnEnter", function(self)
    self:SetBackdropBorderColor(unpack(S.ACCENT))
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetSpellByID(ns.REVIVE_SPELL)
    GameTooltip:Show()
  end)

  local bandage = SecureButton(sidebar, "item", "item:" .. ns.BANDAGE_ITEM, C_Item.GetItemIconByID(ns.BANDAGE_ITEM), 38)
  bandage:SetPoint("LEFT", revive, "RIGHT", 8, 0)
  bandage:HookScript("OnEnter", function(self)
    self:SetBackdropBorderColor(unpack(S.ACCENT))
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(ns.BANDAGE_ITEM)
    GameTooltip:Show()
  end)

  local function refresh()
    pcall(function()
      local info = C_Spell.GetSpellCooldown(ns.REVIVE_SPELL)
      if info and info.startTime and info.duration then revive.cd:SetCooldown(info.startTime, info.duration) end
    end)
    local n = C_Item.GetItemCount(ns.BANDAGE_ITEM) or 0
    bandage.count:SetText(n)
    bandage.icon:SetDesaturated(n == 0)
  end
  main:HookScript("OnShow", refresh)
  ns:On("SPELL_UPDATE_COOLDOWN", function() if main:IsShown() then refresh() end end)
  ns:On("BAG_UPDATE_DELAYED", function() if main:IsShown() then refresh() end end)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local NAV = {
  { L.NAV_OVERVIEW, L.SUB_OVERVIEW, "Interface\\Icons\\INV_Pet_BattlePetTraining", BuildOverview },
  { L.NAV_TEAMS,    L.SUB_TEAMS,    "Interface\\Icons\\Ability_Hunter_BeastTraining", BuildTeams },
  { L.NAV_QUEUE,    L.SUB_QUEUE,    "Interface\\Icons\\Achievement_Level_10", BuildQueue },
  { L.NAV_MAP,      L.SUB_MAP,      "Interface\\Icons\\INV_Misc_Map_01", BuildMap },
  { L.NAV_OPTIONS,  L.SUB_OPTIONS,  "Interface\\Icons\\INV_Misc_Gear_01", BuildOptions },
}

local function Select(index)
  for i, page in ipairs(pages) do
    page:SetShown(i == index)
    navButtons[i]:SetSelected(i == index)
  end
  main.pageTitle:SetText(NAV[index][1])
  main.pageSub:SetText(NAV[index][2])
  ns.db.main.tab = index
  pages[index]:Refresh()
end

local function Build()
  main = S.Frame(UIParent, S.BG, S.BORDER, "PetCompassMainFrame")
  main:SetSize(W, H)
  main:SetFrameStrata("HIGH")
  main:SetToplevel(true)
  ns.MakeMovable(main, ns.db.main, false)
  ns.RestorePos(main, ns.db.main, "CENTER", "CENTER", 0, 0)
  main:Hide()
  tinsert(UISpecialFrames, "PetCompassMainFrame")

  -- sidebar
  local side = S.Frame(main, { 0.04, 0.045, 0.06, 1 }, { 0, 0, 0, 0 })
  side:SetPoint("TOPLEFT", 1, -1)
  side:SetPoint("BOTTOMLEFT", 1, 1)
  side:SetWidth(SIDEBAR)
  local line = side:CreateTexture(nil, "ARTWORK")
  line:SetTexture(S.WHITE)
  line:SetVertexColor(unpack(S.BORDER))
  line:SetWidth(1)
  line:SetPoint("TOPRIGHT")
  line:SetPoint("BOTTOMRIGHT")

  local logo = side:CreateTexture(nil, "ARTWORK")
  logo:SetSize(30, 30)
  logo:SetPoint("TOPLEFT", 14, -14)
  logo:SetTexture("Interface\\Icons\\INV_Pet_BattlePetTraining")
  logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local brand = S.Text(side, 16)
  brand:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -1)
  brand:SetText("|cff4fc3f7Pet|rCompass")
  local ver = S.Text(side, 10, S.DIM)
  ver:SetPoint("BOTTOMLEFT", logo, "BOTTOMRIGHT", 10, 1)
  ver:SetText("v" .. ns.version .. "  ·  " .. L.DATA_VERSION:format(ns.Data and ns.Data.version or "?"))

  for i, nav in ipairs(NAV) do
    local b = S.Button(side, "", SIDEBAR - 16, 36, "nav")
    b:SetPoint("TOPLEFT", 8, -64 - (i - 1) * 40)
    b.bar = b:CreateTexture(nil, "OVERLAY")
    b.bar:SetTexture(S.WHITE)
    b.bar:SetVertexColor(unpack(S.ACCENT))
    b.bar:SetWidth(3)
    b.bar:SetPoint("TOPLEFT")
    b.bar:SetPoint("BOTTOMLEFT")
    b.bar:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(20, 20)
    b.icon:SetPoint("LEFT", 12, 0)
    b.icon:SetTexture(nav[3])
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetText(nav[1])
    b:GetFontString():ClearAllPoints()
    b:GetFontString():SetPoint("LEFT", b.icon, "RIGHT", 10, 0)
    b:SetScript("OnClick", function() Select(i) end)
    navButtons[i] = b
  end

  BuildHeal(side)

  -- header
  main.pageTitle = S.Text(main, 20)
  main.pageTitle:SetPoint("TOPLEFT", SIDEBAR + 16, -16)
  main.pageSub = S.Text(main, 11, S.DIM)
  main.pageSub:SetPoint("TOPLEFT", main.pageTitle, "BOTTOMLEFT", 0, -4)

  local close = S.Button(main, "X", 26, 26)
  close:SetPoint("TOPRIGHT", -12, -12)
  close:SetScript("OnClick", function() main:Hide() end)

  for i, nav in ipairs(NAV) do
    local page = CreateFrame("Frame", nil, main)
    page:SetPoint("TOPLEFT", SIDEBAR + 16, -70)
    page:SetPoint("BOTTOMRIGHT", -16, 16)
    page:Hide()
    nav[4](page)
    pages[i] = page
  end

  main:SetScript("OnShow", function()
    C:Need()
    Select(ns.db.main.tab or 1)
  end)
end

function UI:Toggle()
  if InCombatLockdown() then ns.Print(L.CANT_NOW) return end
  if not main then Build() end
  main:SetShown(not main:IsShown())
end

-- The window holds secure buttons, so it closes before combat lockdown starts
ns:On("PLAYER_REGEN_DISABLED", function()
  if main and main:IsShown() then main:Hide() end
  if dialog then dialog:Hide() end
end)
