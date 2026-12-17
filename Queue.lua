-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Leveling queue: refills a loadout slot when its pet hits level 25.
local ADDON, ns = ...
local L = ns.L

local Q = {}
ns.Queue = Q

local function petLevel(petID)
  local speciesID, customName, level, _, _, _, _, name = C_PetJournal.GetPetInfoByPetID(petID)
  if not speciesID then return nil end
  return level or 1, customName or name
end

function Q:Contains(petID)
  for i, id in ipairs(ns.db.queue) do
    if id == petID then return i end
  end
end

-- removes released pets and pets at max level
function Q:Clean()
  local q = ns.db.queue
  for i = #q, 1, -1 do
    local level = petLevel(q[i])
    if not level or level >= ns.MAX_LEVEL then table.remove(q, i) end
  end
end

function Q:Top()
  self:Clean()
  return ns.db.queue[1]
end

function Q:Add(petID)
  if not petID or self:Contains(petID) then return end
  local level, name = petLevel(petID)
  if not level or level >= ns.MAX_LEVEL then return end
  table.insert(ns.db.queue, petID)
  ns.Print(L.QUEUE_ADDED:format(name or "?"))
  ns:Fire("QUEUE_CHANGED")
end

function Q:Remove(index)
  table.remove(ns.db.queue, index)
  ns:Fire("QUEUE_CHANGED")
end

function Q:MoveToTop(index)
  local id = table.remove(ns.db.queue, index)
  if id then table.insert(ns.db.queue, 1, id) end
  ns:Fire("QUEUE_CHANGED")
end

function Q:LoadNext()
  if not ns.CanChangeLoadout() then ns.Print(L.CANT_NOW) return end
  local top = self:Top()
  if not top then ns.Print(L.QUEUE_EMPTY) return end
  C_PetJournal.SetPetLoadOutInfo(ns.db.queueSlot, top)
  if PetJournal_UpdatePetLoadOut then pcall(PetJournal_UpdatePetLoadOut) end
  ns:Fire("QUEUE_CHANGED")
end

-- After a battle: if the slot pet came from the queue and is now 25, swap in the next one
function Q:Check()
  if not ns.db.queueEnabled or not ns.CanChangeLoadout() then return end
  local slotPet = C_PetJournal.GetPetLoadOutInfo(ns.db.queueSlot)
  if not slotPet or not self:Contains(slotPet) then return end
  local level, name = petLevel(slotPet)
  if level and level < ns.MAX_LEVEL then return end

  local top = self:Top()   -- cleans the finished pet out
  if top then
    C_PetJournal.SetPetLoadOutInfo(ns.db.queueSlot, top)
    local _, nextName = petLevel(top)
    ns.Print(L.QUEUE_DONE:format(name or "?", nextName or "?"))
  else
    ns.Print(L.QUEUE_DONE_EMPTY:format(name or "?"))
  end
  ns:Fire("QUEUE_CHANGED")
end

local checkPending = false
ns:On("PET_BATTLE_CLOSE", function()
  if checkPending then return end
  checkPending = true
  C_Timer.After(1, function()
    checkPending = false
    Q:Check()
  end)
end)
