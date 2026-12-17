-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Teams: save/load loadouts, link teams to NPCs.
local ADDON, ns = ...
local L = ns.L

local T = {}
ns.Teams = T

local function petExists(petID)
  return petID and C_PetJournal.GetPetInfoByPetID(petID) ~= nil
end

function T:Sorted(filter)
  local list = {}
  filter = filter and filter:lower() or ""
  for id, team in pairs(ns.db.teams) do
    if filter == "" or team.name:lower():find(filter, 1, true)
      or (team.npcName and team.npcName:lower():find(filter, 1, true)) then
      table.insert(list, id)
    end
  end
  table.sort(list, function(a, b) return ns.db.teams[a].name:lower() < ns.db.teams[b].name:lower() end)
  return list
end

function T:SaveCurrent(name)
  name = name and strtrim(name) or ""
  if name == "" then name = "Team " .. ns.db.nextTeamID end
  local team = { name = name, pets = {} }
  local queueTop = ns.Queue:Top()
  for slot = 1, 3 do
    local petID, a1, a2, a3 = C_PetJournal.GetPetLoadOutInfo(slot)
    team.pets[slot] = {
      petID = petID,
      abilities = { a1, a2, a3 },
      leveling = (slot == ns.db.queueSlot and petID ~= nil and petID == queueTop) or nil,
    }
  end
  local id = ns.db.nextTeamID
  ns.db.nextTeamID = id + 1
  ns.db.teams[id] = team
  ns.Print(L.TEAM_SAVED:format(name))
  ns:Fire("TEAMS_CHANGED")
  return id
end

function T:Load(id)
  local team = ns.db.teams[id]
  if not team then return end
  if not ns.CanChangeLoadout() then ns.Print(L.CANT_NOW) return end

  local targets = {}
  for slot = 1, 3 do
    local p = team.pets[slot]
    if p then
      local petID = p.petID
      if p.leveling and ns.db.queueEnabled then
        petID = ns.Queue:Top() or petID
      end
      if petExists(petID) then
        targets[slot] = petID
        C_PetJournal.SetPetLoadOutInfo(slot, petID)
      elseif petID then
        ns.Print(L.TEAM_MISSING_PET:format(team.name, slot))
      end
    end
  end
  -- abilities after all pets are in place (swaps can reset them)
  for slot = 1, 3 do
    local p = team.pets[slot]
    if p and targets[slot] == p.petID then
      for a = 1, 3 do
        if p.abilities[a] then C_PetJournal.SetAbility(slot, a, p.abilities[a]) end
      end
    end
  end
  if PetJournal_UpdatePetLoadOut then pcall(PetJournal_UpdatePetLoadOut) end
  ns.Print(L.TEAM_LOADED:format(team.name))
end

function T:IsLoaded(id)
  local team = ns.db.teams[id]
  if not team then return false end
  for slot = 1, 3 do
    local p = team.pets[slot]
    local current = C_PetJournal.GetPetLoadOutInfo(slot)
    if p and p.petID and not p.leveling and current ~= p.petID then return false end
  end
  return true
end

function T:Delete(id)
  local team = ns.db.teams[id]
  if not team then return end
  ns.db.teams[id] = nil
  ns.Print(L.TEAM_DELETED:format(team.name))
  ns:Fire("TEAMS_CHANGED")
end

local function targetNpc()
  if not UnitExists("target") or UnitIsPlayer("target") then return end
  local guid = UnitGUID("target")
  if not guid or (issecretvalue and issecretvalue(guid)) then return end
  local unitType, _, _, _, _, npcID = strsplit("-", guid)
  if unitType ~= "Creature" and unitType ~= "Vehicle" then return end
  return tonumber(npcID), UnitName("target")
end

function T:LinkTarget(id)
  local team = ns.db.teams[id]
  if not team then return end
  local npcID, npcName = targetNpc()
  if not npcID then ns.Print(L.NO_TARGET) return end
  -- one team per NPC
  for _, other in pairs(ns.db.teams) do
    if other.npcID == npcID then other.npcID, other.npcName = nil, nil end
  end
  team.npcID, team.npcName = npcID, npcName
  ns.Print(L.TEAM_LINKED:format(team.name, npcName or npcID))
  ns:Fire("TEAMS_CHANGED")
end

function T:FindByNpc(npcID)
  for id, team in pairs(ns.db.teams) do
    if team.npcID == npcID then return id end
  end
end

---------------------------------------------------------------------------
-- Load prompt when targeting a linked NPC
---------------------------------------------------------------------------
local prompt
local function createPrompt()
  local S = ns.Style
  prompt = S.Frame(UIParent, S.BG, S.ACCENT, "PetCompassPrompt")
  prompt:SetSize(320, 74)
  prompt:SetPoint("TOP", 0, -180)
  prompt:SetFrameStrata("DIALOG")
  prompt.text = S.Text(prompt, 13)
  prompt.text:SetPoint("TOP", 0, -14)
  prompt.text:SetJustifyH("CENTER")
  prompt.load = S.Button(prompt, L.LOAD, 110, 24, "accent")
  prompt.load:SetPoint("BOTTOMRIGHT", prompt, "BOTTOM", -4, 10)
  prompt.load:SetScript("OnClick", function() T:Load(prompt.teamID); prompt:Hide() end)
  prompt.close = S.Button(prompt, L.CLOSE, 110, 24)
  prompt.close:SetPoint("BOTTOMLEFT", prompt, "BOTTOM", 4, 10)
  prompt.close:SetScript("OnClick", function() prompt:Hide() end)
end

ns:On("PLAYER_TARGET_CHANGED", function()
  if not ns.db or not ns.CanChangeLoadout() then return end
  local npcID, npcName = targetNpc()
  local id = npcID and T:FindByNpc(npcID)
  if not id then
    if prompt then prompt:Hide() end
    return
  end
  if T:IsLoaded(id) then return end
  if ns.db.autoLoad then
    T:Load(id)
    return
  end
  if not prompt then createPrompt() end
  prompt.teamID = id
  prompt.text:SetText(L.LOAD_PROMPT:format(ns.db.teams[id].name, npcName or "?"))
  prompt:Show()
end)

ns:On("PET_BATTLE_OPENING_START", function() if prompt then prompt:Hide() end end)
