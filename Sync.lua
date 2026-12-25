-- PetCompass - Copyright (c) CompassFamilyDev. All Rights Reserved.
-- Guild exchange on button press: locations that are not shipped with the addon
-- yet. Received ones are stored like own finds, so one "report locations" from
-- any guild member brings them into the next data update.
--   H~1            "please send me what you have"
--   D~1~<segments> data: "mapID:speciesID:p,p" or "V:npcID:mapID:x:y:sp,sp", joined by ";"
--   R~1            "that was mine, now send me yours" (whoever is still asking reacts once)
-- Only guild members with the addon answer; they do not have to press anything.
local ADDON, ns = ...
local L = ns.L

local Sy = {}
ns.Sync = Sy

local PREFIX, PROTO = "PetCompass", "1"
local MAX_LEN = 250                -- WoW allows 255
local GAP, RETRY_GAP = 1.1, 5      -- WoW throttles to about 1 message per second
local RETRY = { [3] = true, [8] = true }
local MAX_TRIES = 8
local COOLDOWN = 60

local queue, heard = {}, {}        -- units still to send, units someone already sent
local first, after                 -- request before the data, "R" after it
local pumping, scheduled, tries = false, false, 0
local refresh = 0
local asked                        -- own request: { added, from = {} }
local lastAsk

local function secret(v) return issecretvalue and issecretvalue(v) end

local function me()
  return (UnitName("player")) .. "-" .. ((GetNormalizedRealmName and GetNormalizedRealmName()) or "")
end

local function mayTalk()
  if not IsInGuild() or InCombatLockdown() or C_PetBattles.IsInBattle() or IsInInstance() then return false end
  if C_ChatInfo.InChatMessagingLockdown then
    local locked = C_ChatInfo.InChatMessagingLockdown()
    if not secret(locked) and locked then return false end
  end
  return true
end

-- one unit = one point or one vendor species, so nothing is ever too long
local function ownUnits()
  local points, vendors = ns.Spawns:NewEntries()
  local units = {}
  for _, entry in ipairs(points) do
    local head, list = entry:match("^(%d+:%d+):([%d,]+)$")
    for p in (list or ""):gmatch("%d+") do units[#units + 1] = { head, p } end
  end
  for _, entry in ipairs(vendors) do
    local npc, map, x, y, list = entry:match("^(%d+):(%d+):(%d+):(%d+)::([%d,]*)$")
    for s in (list or ""):gmatch("%d+") do
      units[#units + 1] = { "V:" .. npc .. ":" .. map .. ":" .. x .. ":" .. y, s }
    end
  end
  return units
end

-- next data message from the queue, or nil
local function pack()
  local segments, size, lastHead = {}, 4, nil
  while queue[1] do
    local head, value = queue[1][1], queue[1][2]
    if heard[head .. ":" .. value] then
      table.remove(queue, 1)
    else
      local add = head == lastHead and ("," .. value) or ((lastHead and ";" or "") .. head .. ":" .. value)
      if size + #add > MAX_LEN then break end
      segments[#segments + 1] = add
      size, lastHead = size + #add, head
      heard[head .. ":" .. value] = true   -- never twice, even if queued twice
      table.remove(queue, 1)
    end
  end
  if #segments > 0 then return "D~" .. PROTO .. "~" .. table.concat(segments) end
end

local pending                      -- message that has to be tried again

local function pump()
  if not mayTalk() then
    tries = tries + 1
    if tries > MAX_TRIES or not IsInGuild() then
      queue, first, after, pending, pumping = {}, nil, nil, nil, false
    else
      C_Timer.After(RETRY_GAP, pump)
    end
    return
  end
  local msg = pending
  if not msg and first then msg, first = first, nil end
  msg = msg or pack()
  if not msg and after then msg, after = after, nil end
  if not msg then pumping = false return end
  local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, "GUILD")
  local delay = GAP
  if ok and (res == nil or res == true or res == 0) then
    pending, tries = nil, 0
  elseif (not ok or res == false or RETRY[res]) and tries < MAX_TRIES then
    pending, tries, delay = msg, tries + 1, RETRY_GAP
  else
    pending, tries = nil, 0
  end
  C_Timer.After(delay, pump)
end

local function start(delay)
  if pumping then return end
  pumping, tries = true, 0
  C_Timer.After(delay, pump)
end

-- true while a round is running: then nothing is reset or queued a second time
local function busy() return pumping or scheduled end

-- the summary comes once no data has arrived for a while
local function watch(request)
  C_Timer.After(5, function()
    if asked ~= request then return end
    local now = GetTime()
    if now - request.started < 300 and (now - request.started < 25 or now - request.last < 15) then
      return watch(request)
    end
    if request.count == 0 then ns.Print(L.SYNC_NOBODY)
    else ns.Print(L.SYNC_DONE:format(request.added, request.count)) end
    asked = nil
  end)
end

-- button
function Sy:Ask()
  if not IsInGuild() then ns.Print(L.SYNC_NOGUILD) return end
  if not mayTalk() then ns.Print(L.SYNC_LATER) return end
  if lastAsk and GetTime() - lastAsk < COOLDOWN then ns.Print(L.SYNC_WAIT) return end
  lastAsk = GetTime()
  asked = { added = 0, from = {}, count = 0, started = lastAsk, last = lastAsk }
  if not busy() then heard = {} end
  first = "H~" .. PROTO          -- goes through the queue, so it is retried if throttled
  start(0.1)
  ns.Print(L.SYNC_START)
  watch(asked)
end

local function heardFrom(sender)
  if not asked then return end
  asked.last = GetTime()
  if not asked.from[sender] then asked.from[sender], asked.count = true, asked.count + 1 end
end

-- redraw the map once, after the last message
local function changed()
  refresh = refresh + 1
  local mine = refresh
  C_Timer.After(2, function()
    if mine == refresh then ns:Fire("SPAWNS_CHANGED") end
  end)
end

local function enqueueOwn()
  for _, u in ipairs(ownUnits()) do queue[#queue + 1] = u end
end

local function validCoord(v) return v and v > 0 and v < 1 end

local function take(segment)
  local species = ns.Collection.species
  local npc, map, x, y, list = segment:match("^V:(%d+):(%d+):(%d+):(%d+):([%d,]+)$")
  if npc then
    npc, map, x, y = tonumber(npc), tonumber(map), tonumber(x) / 1000, tonumber(y) / 1000
    local head = segment:match("^(V:%d+:%d+:%d+:%d+):")
    if map > 100000 or not validCoord(x) or not validCoord(y) then return 0 end
    local added = 0
    for s in list:gmatch("%d+") do
      heard[head .. ":" .. s] = true
      if species[tonumber(s)] then added = added + ns.Vendors:Learn(npc, map, x, y, tonumber(s)) end
    end
    return added
  end
  local head
  head, map, npc, list = segment:match("^((%d+):(%d+)):([%d,]+)$")
  if not head then return 0 end
  local mapID, speciesID = tonumber(map), tonumber(npc)
  if mapID > 100000 then return 0 end
  local added = 0
  for p in list:gmatch("%d+") do
    heard[head .. ":" .. p] = true
    local px, py = ns.Spawns.Unpack(tonumber(p))
    -- true = never push out an own point when the list is full
    if species[speciesID] and ns.Spawns:Add(mapID, speciesID, px, py, true) then added = added + 1 end
  end
  return added
end

function Sy:Receive(prefix, msg, channel, sender)
  if secret(prefix) or secret(msg) or secret(channel) or secret(sender) then return end
  if prefix ~= PREFIX or channel ~= "GUILD" or type(msg) ~= "string" or not ns.db then return end
  if sender == me() or sender == UnitName("player") then return end
  local kind, proto, body = msg:match("^(%u)~(%d+)~?(.*)$")
  if proto ~= PROTO then return end
  if kind == "H" then
    if busy() then            -- already answering: everybody in the guild hears it
      after = "R~" .. PROTO
      return
    end
    heard, scheduled = {}, true
    -- random delay: whoever answers first saves the others sending the same
    C_Timer.After(2 + math.random() * 10, function()
      scheduled = false
      enqueueOwn()
      after = "R~" .. PROTO
      start(0.1)
    end)
  elseif kind == "D" then
    local added = 0
    for segment in body:gmatch("[^;]+") do added = added + take(segment) end
    heardFrom(sender)
    if asked then asked.added = asked.added + added end
    if added > 0 then changed() end
  elseif kind == "R" then
    heardFrom(sender)
    if not asked or asked.answered then return end
    asked.answered = true
    C_Timer.After(3, function()
      enqueueOwn()
      start(0.1)
    end)
  end
end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
  C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end
ns:On("CHAT_MSG_ADDON", function(_, ...) Sy:Receive(...) end)
