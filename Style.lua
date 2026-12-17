-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Flat, dark widget kit shared by all PetCompass frames.
local ADDON, ns = ...

local S = {}
ns.Style = S

local WHITE = "Interface\\Buttons\\WHITE8x8"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
S.WHITE = WHITE

S.ACCENT = { 0.31, 0.76, 0.97, 1 }
S.BG     = { 0.055, 0.063, 0.082, 0.97 }
S.BG2    = { 0.085, 0.095, 0.12, 1 }
S.BG3    = { 0.13, 0.14, 0.175, 1 }
S.BORDER = { 0.18, 0.20, 0.25, 1 }
S.DIM    = { 0.56, 0.6, 0.68, 1 }
S.RED    = { 0.95, 0.36, 0.36, 1 }
S.GREEN  = { 0.38, 0.88, 0.52, 1 }

function S.Panel(f, bg, border)
  f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  f:SetBackdropColor(unpack(bg or S.BG))
  f:SetBackdropBorderColor(unpack(border or S.BORDER))
end

function S.Frame(parent, bg, border, name, kind)
  local f = CreateFrame(kind or "Frame", name, parent, "BackdropTemplate")
  S.Panel(f, bg, border)
  return f
end

function S.Text(parent, size, color, flags, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  fs:SetFont(FONT, size or 12, flags or "")
  fs:SetTextColor(unpack(color or { 0.92, 0.94, 0.97, 1 }))
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

function S.QualityColor(q)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[(q or 1) - 1]
  if c then return c.r, c.g, c.b end
  return 1, 1, 1
end

function S.Tooltip(widget, text)
  widget:HookScript("OnEnter", function(self)
    local t = type(text) == "function" and text(self) or text
    if not t then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(t, 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  widget:HookScript("OnLeave", GameTooltip_Hide)
end

---------------------------------------------------------------------------
-- Buttons: style nil | "accent" | "danger" | "nav"
---------------------------------------------------------------------------
local function paint(b)
  local hover, sel = b.hover, b.selected
  if b.style == "accent" then
    local m = hover and 0.5 or 0.3
    b:SetBackdropColor(S.ACCENT[1] * m, S.ACCENT[2] * m, S.ACCENT[3] * m, 1)
    b:SetBackdropBorderColor(unpack(S.ACCENT))
  elseif b.style == "danger" then
    b:SetBackdropColor(hover and 0.35 or 0.16, 0.08, 0.09, 1)
    b:SetBackdropBorderColor(hover and S.RED[1] or 0.4, hover and S.RED[2] or 0.16, hover and S.RED[3] or 0.18, 1)
  elseif b.style == "nav" then
    if sel then
      b:SetBackdropColor(S.ACCENT[1] * 0.18, S.ACCENT[2] * 0.18, S.ACCENT[3] * 0.18, 1)
    else
      local v = hover and 0.12 or 0
      b:SetBackdropColor(v, v, v + 0.02, hover and 1 or 0)
    end
    b:SetBackdropBorderColor(0, 0, 0, 0)
    if b.bar then b.bar:SetShown(sel) end
  elseif sel then
    local m = hover and 0.5 or 0.3
    b:SetBackdropColor(S.ACCENT[1] * m, S.ACCENT[2] * m, S.ACCENT[3] * m, 1)
    b:SetBackdropBorderColor(unpack(S.ACCENT))
  else
    local v = hover and 0.19 or 0.13
    b:SetBackdropColor(v, v + 0.01, v + 0.045, 1)
    b:SetBackdropBorderColor(unpack(hover and S.ACCENT or S.BORDER))
  end
  local fs = b:GetFontString()
  if fs then
    if not b:IsEnabled() then fs:SetTextColor(0.4, 0.42, 0.46)
    elseif b.style == "nav" and not sel then fs:SetTextColor(unpack(S.DIM))
    else fs:SetTextColor(0.95, 0.97, 1) end
  end
end
S.Paint = paint

function S.Button(parent, text, w, h, style, template)
  local b = CreateFrame("Button", nil, parent, template and (template .. ",BackdropTemplate") or "BackdropTemplate")
  b:SetSize(w or 90, h or 24)
  b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  b.style = style
  local fs = S.Text(b, style == "nav" and 13 or ((h or 24) <= 20 and 10 or 11))
  fs:SetPoint("CENTER")
  b:SetFontString(fs)
  b:SetText(text or "")
  b:HookScript("OnEnter", function(self) self.hover = true; paint(self) end)
  b:HookScript("OnLeave", function(self) self.hover = false; paint(self) end)
  b:HookScript("OnEnable", paint)
  b:HookScript("OnDisable", paint)
  function b:SetSelected(v) self.selected = v; paint(self) end
  paint(b)
  return b
end

---------------------------------------------------------------------------
-- Toggle switch
---------------------------------------------------------------------------
function S.Toggle(parent, label, get, set, width)
  local t = CreateFrame("Button", nil, parent)
  t:SetSize(width or 460, 26)
  t.track = S.Frame(t, S.BG3, S.BORDER)
  t.track:SetSize(34, 18)
  t.track:SetPoint("LEFT")
  t.knob = t.track:CreateTexture(nil, "OVERLAY")
  t.knob:SetTexture(WHITE)
  t.knob:SetSize(12, 12)
  t.label = S.Text(t, 12)
  t.label:SetPoint("LEFT", t.track, "RIGHT", 10, 0)
  t.label:SetPoint("RIGHT")
  t.label:SetText(label)

  function t:Refresh()
    local on = get()
    self.knob:ClearAllPoints()
    if on then
      self.knob:SetPoint("RIGHT", -3, 0)
      self.knob:SetVertexColor(1, 1, 1)
      self.track:SetBackdropColor(S.ACCENT[1] * 0.55, S.ACCENT[2] * 0.55, S.ACCENT[3] * 0.55, 1)
      self.track:SetBackdropBorderColor(unpack(S.ACCENT))
    else
      self.knob:SetPoint("LEFT", 3, 0)
      self.knob:SetVertexColor(0.5, 0.53, 0.6)
      self.track:SetBackdropColor(unpack(S.BG3))
      self.track:SetBackdropBorderColor(unpack(S.BORDER))
    end
  end
  t:SetScript("OnClick", function(self)
    set(not get())
    self:Refresh()
    ns:Fire("SETTINGS_CHANGED")
  end)
  t:SetScript("OnShow", t.Refresh)
  t:SetScript("OnEnter", function(self) self.label:SetTextColor(unpack(S.ACCENT)) end)
  t:SetScript("OnLeave", function(self) self.label:SetTextColor(0.92, 0.94, 0.97) end)
  t:Refresh()
  return t
end

---------------------------------------------------------------------------
-- Edit box
---------------------------------------------------------------------------
function S.EditBox(parent, w, h, placeholder)
  local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  S.Panel(e, S.BG2, S.BORDER)
  e:SetSize(w, h or 24)
  e:SetFont(FONT, 12, "")
  e:SetTextColor(0.95, 0.97, 1)
  e:SetTextInsets(8, 8, 0, 0)
  e:SetAutoFocus(false)
  e.ph = S.Text(e, 11, S.DIM)
  e.ph:SetPoint("LEFT", 8, 0)
  e.ph:SetText(placeholder or "")
  e:HookScript("OnTextChanged", function(self) self.ph:SetShown(self:GetText() == "") end)
  e:SetScript("OnEscapePressed", e.ClearFocus)
  e:HookScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(S.ACCENT)) end)
  e:HookScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(unpack(S.BORDER)) end)
  return e
end

---------------------------------------------------------------------------
-- Pet icon with quality border and level badge
---------------------------------------------------------------------------
function S.PetIcon(parent, size)
  local f = CreateFrame("Button", nil, parent, "BackdropTemplate")
  f:SetSize(size, size)
  f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
  f:SetBackdropColor(0, 0, 0, 0.6)
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetPoint("TOPLEFT", 2, -2)
  f.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.badge = f:CreateTexture(nil, "OVERLAY")
  f.badge:SetTexture(WHITE)
  f.badge:SetVertexColor(0, 0, 0, 0.75)
  f.level = S.Text(f, math.max(8, math.floor(size / 3.4)), nil, "OUTLINE")
  f.level:SetPoint("BOTTOMRIGHT", -3, 3)
  f.badge:SetPoint("TOPLEFT", f.level, "TOPLEFT", -2, 1)
  f.badge:SetPoint("BOTTOMRIGHT", f.level, "BOTTOMRIGHT", 2, -1)

  function f:SetPet(icon, quality, level, missing)
    self.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    self.icon:SetDesaturated(missing and true or false)
    self.icon:SetAlpha(missing and 0.55 or 1)
    if missing then
      self:SetBackdropBorderColor(0.45, 0.18, 0.2, 1)
    else
      local r, g, b = S.QualityColor(quality)
      self:SetBackdropBorderColor(r, g, b, 1)
    end
    if level then
      self.level:SetText(level)
      self.level:Show(); self.badge:Show()
    else
      self.level:Hide(); self.badge:Hide()
    end
  end
  return f
end

---------------------------------------------------------------------------
-- Progress bar
---------------------------------------------------------------------------
function S.Bar(parent, h, color)
  local b = CreateFrame("StatusBar", nil, parent)
  b:SetHeight(h or 4)
  b:SetStatusBarTexture(WHITE)
  b:SetStatusBarColor(unpack(color or S.ACCENT))
  b:SetMinMaxValues(0, 1)
  b:SetValue(0)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.bg:SetColorTexture(1, 1, 1, 0.07)
  return b
end

---------------------------------------------------------------------------
-- Card with title
---------------------------------------------------------------------------
function S.Card(parent, title)
  local c = S.Frame(parent, S.BG2, S.BORDER)
  c.title = S.Text(c, 11, S.DIM)
  c.title:SetPoint("TOPLEFT", 12, -10)
  c.title:SetText(title and title:upper() or "")
  return c
end

---------------------------------------------------------------------------
-- Fixed-row list with mouse-wheel scrolling and a thin scroll indicator
---------------------------------------------------------------------------
function S.List(parent, rowH, numRows, createRow, updateRow, gap)
  gap = gap or 4
  local l = CreateFrame("Frame", nil, parent)
  l:SetHeight(numRows * (rowH + gap) - gap)
  l.rows, l.data, l.offset = {}, {}, 0
  for i = 1, numRows do
    local r = createRow(l)
    r:SetHeight(rowH)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * (rowH + gap))
    r:SetPoint("RIGHT", -8, 0)
    l.rows[i] = r
  end
  l.track = l:CreateTexture(nil, "BACKGROUND")
  l.track:SetTexture(WHITE)
  l.track:SetVertexColor(1, 1, 1, 0.05)
  l.track:SetWidth(3)
  l.track:SetPoint("TOPRIGHT")
  l.track:SetPoint("BOTTOMRIGHT")
  l.thumb = l:CreateTexture(nil, "ARTWORK")
  l.thumb:SetTexture(WHITE)
  l.thumb:SetVertexColor(S.ACCENT[1], S.ACCENT[2], S.ACCENT[3], 0.7)
  l.thumb:SetWidth(3)
  l.empty = S.Text(l, 12, S.DIM)
  l.empty:SetPoint("TOPLEFT", 4, -8)
  l.empty:SetPoint("RIGHT", -12, 0)
  l.empty:SetWordWrap(true)

  function l:SetData(data)
    self.data = data
    self:Refresh()
  end

  function l:Refresh()
    local n, vis = #self.data, #self.rows
    self.offset = math.max(0, math.min(self.offset, n - vis))
    for i = 1, vis do
      local item = self.data[i + self.offset]
      local r = self.rows[i]
      if item ~= nil then
        r:Show()
        updateRow(r, item, i + self.offset)
      else
        r:Hide()
      end
    end
    self.empty:SetShown(n == 0)
    local h = self:GetHeight()
    if n > vis and h > 0 then
      local th = math.max(16, h * vis / n)
      self.thumb:SetHeight(th)
      self.thumb:ClearAllPoints()
      self.thumb:SetPoint("TOPRIGHT", 0, -(h - th) * self.offset / (n - vis))
      self.thumb:Show(); self.track:Show()
    else
      self.thumb:Hide(); self.track:Hide()
    end
  end

  l:EnableMouseWheel(true)
  l:SetScript("OnMouseWheel", function(self, delta)
    self.offset = self.offset - delta
    self:Refresh()
  end)
  return l
end
