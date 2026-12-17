-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Wowhead links in the client language + a small copy dialog.
local ADDON, ns = ...
local L = ns.L
local S = ns.Style

local LANG = {
  deDE = "de/", frFR = "fr/", esES = "es/", esMX = "mx/", itIT = "it/",
  ptBR = "pt/", ptPT = "pt/", ruRU = "ru/", koKR = "ko/", zhCN = "cn/", zhTW = "tw/",
}
local PATH = { pet = "battle-pet/", npc = "npc=", item = "item=" }

function ns.WowheadURL(kind, id)
  return "https://www.wowhead.com/" .. (LANG[GetLocale()] or "") .. PATH[kind] .. id
end

local dialog
function ns.ShowLink(kind, id, title)
  if not id then return end
  if not dialog then
    dialog = S.Frame(UIParent, S.BG, S.ACCENT, "PetCompassLinkDialog")
    dialog:SetSize(420, 92)
    dialog:SetPoint("TOP", 0, -200)
    dialog:SetFrameStrata("FULLSCREEN_DIALOG")
    dialog:EnableMouse(true)
    dialog.title = S.Text(dialog, 12)
    dialog.title:SetPoint("TOPLEFT", 12, -10)
    dialog.title:SetPoint("RIGHT", -40, 0)
    dialog.close = S.Button(dialog, "X", 22, 22)
    dialog.close:SetPoint("TOPRIGHT", -8, -6)
    dialog.close:SetScript("OnClick", function() dialog:Hide() end)
    dialog.edit = S.EditBox(dialog, 396, 26, "")
    dialog.edit:SetPoint("TOPLEFT", 12, -34)
    dialog.edit:SetScript("OnEscapePressed", function() dialog:Hide() end)
    dialog.edit:SetScript("OnEnterPressed", function() dialog:Hide() end)
    -- keep the text selected and unchanged
    dialog.edit:SetScript("OnTextChanged", function(self, user)
      if user then self:SetText(dialog.url); self:HighlightText() end
    end)
    dialog.edit:SetScript("OnKeyUp", function(self, key)
      if IsControlKeyDown() and (key == "C" or key == "X") then dialog:Hide() end
    end)
    dialog.hint = S.Text(dialog, 10, S.DIM)
    dialog.hint:SetPoint("TOPLEFT", 12, -68)
    dialog.hint:SetText(L.WOWHEAD_COPY)
    tinsert(UISpecialFrames, "PetCompassLinkDialog")
  end
  dialog.url = ns.WowheadURL(kind, id)
  dialog.title:SetText("Wowhead – " .. (title or ""))
  dialog.edit:SetText(dialog.url)
  dialog:Show()
  dialog.edit:SetFocus()
  dialog.edit:HighlightText()
end

-- shift-click on anything pet related opens the link
function ns.LinkClick(speciesID)
  if IsShiftKeyDown() and speciesID then
    local s = ns.Collection.species[speciesID]
    ns.ShowLink("pet", speciesID, s and s.name)
    return true
  end
end
