-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Bundles newly learned spawn points / vendors. Once enough have piled up
-- since the last export, a small notice offers to prepare the export string.
local ADDON, ns = ...
local L = ns.L
local S = ns.Style

local Sh = {}
ns.Share = Sh

local THRESHOLD = 25   -- new points + vendors before the notice appears

local toast

local function state()
  local d = ns.db and ns.db.share
  return d
end

function Sh:Pending()
  local d = state()
  return d and d.pending or 0
end

-- called for every genuinely new point / vendor learned in game
function Sh:Count(n)
  local d = state()
  if not d then return end
  d.pending = d.pending + (n or 1)
  self:Check()
end

-- the export string was shown: start a new bundle
function Sh:Reset()
  local d = state()
  if not d then return end
  d.pending, d.snooze = 0, 0
  if toast then toast:Hide() end
end

local function build()
  toast = S.Frame(UIParent, { 0.055, 0.063, 0.082, 0.96 }, S.ACCENT)
  toast:SetSize(300, 78)
  toast:SetPoint("TOP", UIParent, "TOP", 0, -140)
  toast:SetFrameStrata("DIALOG")
  toast:EnableMouse(true)
  toast.title = S.Text(toast, 11, S.ACCENT)
  toast.title:SetPoint("TOPLEFT", 10, -8)
  toast.title:SetText("PetCompass")
  toast.text = S.Text(toast, 11)
  toast.text:SetPoint("TOPLEFT", 10, -24)
  toast.text:SetPoint("RIGHT", -10, 0)
  toast.text:SetJustifyH("LEFT")
  toast.text:SetWordWrap(true)
  toast.export = S.Button(toast, L.EXPORT, 130, 22, "accent")
  toast.export:SetPoint("BOTTOMLEFT", 10, 8)
  toast.export:SetScript("OnClick", function()
    toast:Hide()
    if ns.ShowDataDialog then ns.ShowDataDialog("export") end
  end)
  toast.later = S.Button(toast, L.SHARE_LATER, 130, 22)
  toast.later:SetPoint("BOTTOMRIGHT", -10, 8)
  toast.later:SetScript("OnClick", function()
    local d = state()
    if d then d.snooze = d.pending end   -- ask again after another THRESHOLD
    toast:Hide()
  end)
  toast:Hide()
end

-- show the notice only when enough is bundled, and never mid-fight / mid-battle
function Sh:Check()
  local d = state()
  if not d or d.pending - (d.snooze or 0) < THRESHOLD then return end
  if InCombatLockdown() or C_PetBattles.IsInBattle() then return end
  if not toast then build() end
  if toast:IsShown() then return end
  toast.text:SetText(L.SHARE_TEXT:format(d.pending))
  toast:Show()
end

ns:On("PLAYER_REGEN_ENABLED", function() C_Timer.After(2, function() Sh:Check() end) end)
ns:On("PET_BATTLE_CLOSE", function() C_Timer.After(2, function() Sh:Check() end) end)
ns:Listen("LOGIN", function() C_Timer.After(10, function() Sh:Check() end) end)
