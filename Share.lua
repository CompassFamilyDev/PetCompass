-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Bundles newly learned spawn points / vendors. Once enough have piled up
-- since the last export, a small notice offers to submit them on GitHub.
local ADDON, ns = ...
local L = ns.L
local S = ns.Style

local Sh = {}
ns.Share = Sh

local THRESHOLD = 25   -- new points + vendors before the notice appears

local toast, dialog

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

-- WoW cannot open links: the address is selected in a box, the player presses
-- Ctrl+C. For GitHub the report is part of the address, so the form is filled in.
local ISSUE_URL = "https://github.com/CompassFamilyDev/PetCompass/issues/new?template=locations.yml"
  .. "&title=Locations%3A%20PetCompass&export="
local CURSEFORGE_URL = "https://www.curseforge.com/wow/addons/petcompass/comments"
local MAX_LINK = 7000   -- GitHub refuses longer addresses

local function encode(text)
  return (text:gsub("[^%w%-_%.~:]", function(c) return string.format("%%%02X", c:byte()) end))
end

-- the one report (nil without new data), see Spawns:ExportReport
function Sh:Report()
  return ns.Spawns:ExportReport(function(str) return #ISSUE_URL + #encode(str) <= MAX_LINK end)
end

local function select(box)
  box:SetCursorPosition(0)
  box:SetFocus()
  box:HighlightText()
end

-- page: "github", "address" (CurseForge page) or "text" (the comment).
-- There is only one box, so there is only ever one thing to copy.
local function showPage(page)
  dialog.page = page
  local curse = page ~= "github"
  local value = ISSUE_URL .. encode(dialog.report)
  local steps = L.SUBMIT_STEPS
  if page == "address" then value, steps = CURSEFORGE_URL, L.SUBMIT_CF_STEPS end
  if page == "text" then value, steps = dialog.report, L.SUBMIT_CF_STEPS2 end
  if dialog.partial then steps = steps .. "\n" .. L.SUBMIT_REST end
  dialog.title:SetText(curse and L.SUBMIT_CF_TITLE or L.SUBMIT_TITLE)
  dialog.steps:SetText(steps)
  dialog.other:SetText(curse and "GitHub" or "CurseForge")
  dialog.step:SetShown(curse)
  dialog.step:SetText(page == "text" and L.SUBMIT_CF_BACK or L.SUBMIT_CF_NEXT)
  dialog.box.value = value
  dialog.box:SetText(value)
  dialog.box:SetCursorPosition(0)
  dialog.box:SetFocus()
  dialog.box:HighlightText()
end

-- only copying counts as reported, not just opening the window
local function copied()
  if not dialog.commit then return end
  dialog.commit()
  dialog.commit = nil
  Sh:Reset()
end

local function buildDialog()
  dialog = S.Frame(UIParent, S.BG, S.ACCENT, "PetCompassSubmitDialog")
  dialog:SetSize(460, 190)
  dialog:SetPoint("CENTER")
  dialog:SetFrameStrata("FULLSCREEN_DIALOG")
  dialog:EnableMouse(true)
  dialog.title = S.Text(dialog, 12, S.ACCENT)
  dialog.title:SetPoint("TOPLEFT", 12, -12)
  dialog.title:SetPoint("RIGHT", -12, 0)
  dialog.title:SetJustifyH("LEFT")
  local box = S.EditBox(dialog, 436, 26, "")
  dialog.box = box
  box:SetPoint("TOPLEFT", 12, -36)
  box:SetScript("OnEscapePressed", function() dialog:Hide() end)
  -- selected on click, never changed by typing
  box:SetScript("OnTextChanged", function(self, user)
    if user then self:SetText(self.value); self:HighlightText() end
  end)
  box:SetScript("OnMouseUp", function(self) self:HighlightText() end)
  box:SetScript("OnKeyDown", function(_, key)
    if (key == "C" or key == "X") and IsControlKeyDown() and dialog.page ~= "address" then copied() end
  end)
  dialog.steps = S.Text(dialog, 11)
  dialog.steps:SetPoint("TOPLEFT", 12, -72)
  dialog.steps:SetPoint("RIGHT", -12, 0)
  dialog.steps:SetJustifyH("LEFT")
  dialog.steps:SetWordWrap(true)
  dialog.other = S.Button(dialog, "CurseForge", 120, 26)
  dialog.other:SetPoint("BOTTOMLEFT", 12, 12)
  dialog.other:SetScript("OnClick", function() showPage(dialog.page == "github" and "address" or "github") end)
  dialog.step = S.Button(dialog, L.SUBMIT_CF_NEXT, 150, 26, "accent")
  dialog.step:SetPoint("BOTTOM", 0, 12)
  dialog.step:SetScript("OnClick", function() showPage(dialog.page == "address" and "text" or "address") end)
  dialog.close = S.Button(dialog, L.CLOSE, 120, 26)
  dialog.close:SetPoint("BOTTOMRIGHT", -12, 12)
  dialog.close:SetScript("OnClick", function() dialog:Hide() end)
  tinsert(UISpecialFrames, "PetCompassSubmitDialog")
end

function Sh:Submit()
  local report, partial, commit = self:Report()
  if not report then ns.Print(L.SUBMIT_EMPTY) return end
  if not dialog then buildDialog() end
  dialog.report, dialog.partial, dialog.commit = report, partial, commit
  local d = state()
  if d then d.snooze = d.pending end   -- no new notice right away
  dialog:Show()
  showPage("github")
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
  toast.export = S.Button(toast, L.SUBMIT, 130, 22, "accent")
  toast.export:SetPoint("BOTTOMLEFT", 10, 8)
  toast.export:SetScript("OnClick", function()
    toast:Hide()
    Sh:Submit()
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
