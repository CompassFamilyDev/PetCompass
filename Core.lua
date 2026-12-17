-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
local ADDON, ns = ...
local L = ns.L

ns.version = ((C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "dev"):gsub("^v", "")
if ns.version:find("@") then ns.version = "dev" end
ns.ALLY  = (Enum.BattlePetOwner and Enum.BattlePetOwner.Ally) or 1
ns.ENEMY = (Enum.BattlePetOwner and Enum.BattlePetOwner.Enemy) or 2
ns.MAX_LEVEL = 25
ns.REVIVE_SPELL = 125439   -- Revive Battle Pets
ns.BANDAGE_ITEM = 86143    -- Battle Pet Bandage

-- Pet families: 1 Humanoid, 2 Dragonkin, 3 Flying, 4 Undead, 5 Critter,
-- 6 Magic, 7 Elemental, 8 Beast, 9 Aquatic, 10 Mechanical
-- attack type -> defender family it deals +50% to
ns.STRONG = { [1]=2, [2]=6, [3]=9, [4]=1, [5]=4, [6]=3, [7]=10, [8]=5, [9]=7, [10]=8 }
-- attack type -> defender family it deals -33% to
ns.WEAK   = { [1]=8, [2]=4, [3]=2, [4]=9, [5]=1, [6]=10, [7]=5, [8]=3, [9]=6, [10]=7 }

function ns.BestAttackVs(family)
  for atk, def in pairs(ns.STRONG) do if def == family then return atk end end
end
function ns.WorstAttackVs(family)
  for atk, def in pairs(ns.WEAK) do if def == family then return atk end end
end

function ns.FamilyName(t)
  return _G["BATTLE_PET_NAME_" .. tostring(t)] or "?"
end

function ns.FamilyIcon(t)
  local suffix = PET_TYPE_SUFFIX and PET_TYPE_SUFFIX[t]
  if suffix then return "Interface\\PetBattles\\PetIcon-" .. suffix end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

function ns.FamilyIconString(t, size)
  size = size or 14
  local suffix = PET_TYPE_SUFFIX and PET_TYPE_SUFFIX[t]
  if not suffix then return "" end
  return ("|TInterface\\PetBattles\\PetIcon-%s:%d:%d:0:0:128:256:63:102:129:168|t"):format(suffix, size, size)
end

function ns.QualityHex(q)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[(q or 1) - 1]
  return (c and c.hex) or "|cffffffff"
end

function ns.Print(...)
  print("|cff4fc3f7PetCompass|r:", ...)
end

function ns.CanChangeLoadout()
  return not InCombatLockdown() and not C_PetBattles.IsInBattle()
end

-- Strips colour codes and line breaks from journal source texts
function ns.StripText(s)
  if not s then return "" end
  s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
  s = s:gsub("|r", "")
  s = s:gsub("|n", "\n")
  return s
end

---------------------------------------------------------------------------
-- Events + internal messages
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers, listeners = {}, {}

function ns:On(event, fn)
  if not handlers[event] then
    if not pcall(eventFrame.RegisterEvent, eventFrame, event) then return end
    handlers[event] = {}
  end
  table.insert(handlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event]) do fn(event, ...) end
end)

function ns:Listen(msg, fn)
  listeners[msg] = listeners[msg] or {}
  table.insert(listeners[msg], fn)
end

function ns:Fire(msg, ...)
  if listeners[msg] then
    for _, fn in ipairs(listeners[msg]) do fn(...) end
  end
end

---------------------------------------------------------------------------
-- Frame helpers
---------------------------------------------------------------------------
function ns.MakeMovable(frame, store, respectLock)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetClampedToScreen(true)
  frame:SetScript("OnDragStart", function(f)
    if respectLock and ns.db.locked then return end
    f:StartMoving()
  end)
  frame:SetScript("OnDragStop", function(f)
    f:StopMovingOrSizing()
    local p, _, rp, x, y = f:GetPoint()
    store.point = { p, rp, x, y }
  end)
end

function ns.RestorePos(frame, store, p, rp, x, y)
  frame:ClearAllPoints()
  local s = store.point
  if s then
    frame:SetPoint(s[1], UIParent, s[2], s[3], s[4])
  else
    frame:SetPoint(p, UIParent, rp, x, y)
  end
end

-- frames must be created with "BackdropTemplate"
function ns.ApplyBackdrop(frame)
  ns.Style.Panel(frame)
end

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------
local defaults = {
  zone = { shown = true, onlyMissing = false },
  battle = { shown = true },
  map = { minimap = true, world = true, onlyMissing = true, blizzTracking = true, vendors = true, panel = true },
  minimapButton = { hide = false, angle = 225 },
  suggest = { auto = true },
  enemyTeams = {},  -- [npcID] = { name, pets = { { species, level } } }
  journalGroup = true,
  journalGroupsFirst = false,
  vendors = {},     -- [npcID] = { name, mapID, x, y, species = { ... } }
  spawns = {},      -- [mapID][speciesID] = { packed points }
  share = { pending = 0, snooze = 0, installID = 0, seq = 0 },  -- new points learned since the last export
  main = {},
  teams = {},       -- [id] = { name, npcID, npcName, pets = { [slot] = { petID, abilities = {a,b,c}, leveling } } }
  nextTeamID = 1,
  autoLoad = false,
  locked = false,
  queue = {},       -- ordered list of petIDs
  queueEnabled = true,
  queueSlot = 1,
}

local function applyDefaults(src, dst)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      applyDefaults(v, dst[k])
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

ns:On("ADDON_LOADED", function(_, name)
  if name ~= ADDON then return end
  PetCompassDB = PetCompassDB or {}
  applyDefaults(defaults, PetCompassDB)
  ns.db = PetCompassDB
  ns:Fire("INIT")
end)

ns:On("PLAYER_LOGIN", function()
  ns:Fire("LOGIN")
end)

---------------------------------------------------------------------------
-- Slash commands + addon compartment
---------------------------------------------------------------------------
SLASH_PETCOMPASS1 = "/petc"
SLASH_PETCOMPASS2 = "/petcompass"
SlashCmdList.PETCOMPASS = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "zone" then
    ns.db.zone.shown = not ns.db.zone.shown
    ns:Fire("SETTINGS_CHANGED")
  elseif msg == "battle" then
    ns.db.battle.shown = not ns.db.battle.shown
    ns:Fire("SETTINGS_CHANGED")
  elseif msg == "debug" then
    ns.Vendors:Debug()
  elseif msg == "help" then
    ns.Print(L.HELP)
  else
    ns.UI:Toggle()
  end
end

function PetCompass_OnCompartmentClick()
  ns.UI:Toggle()
end
