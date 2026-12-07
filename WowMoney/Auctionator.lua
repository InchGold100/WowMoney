-- Auctionator bridge: reads Auctionator's public API and its price database.
--
-- Auctionator (v8.3+ database format) stores, per connected realm:
--   AUCTIONATOR_PRICE_DATABASE[realm][dbKey] = {
--     m = last seen minimum buyout (copper),
--     l = { [scanDay] = lowest low seen that day },
--     h = { [scanDay] = highest low seen that day },
--     a = { [scanDay] = highest quantity seen that day },
--   }
-- dbKey is "<itemID>" for normal items, or "g:<itemID>:<itemLevel>" for gear
-- with item level >= Auctionator's ITEM_LEVEL_THRESHOLD (168 in retail, so the
-- 1.60 client should normally only produce plain "<itemID>" keys).
local addonName, ns = ...

local WM = ns
local Auc = {}
WM.Auc = Auc

Auc.db = nil
Auc.index = nil          -- itemID -> { dbKey, ... }
Auc.keyInfo = nil        -- dbKey -> { id = itemID, ilvl = number }
Auc.entryCount = 0
Auc.registered = false
Auc.lastRealm = nil

function Auc:GetAPI()
  if type(Auctionator) == "table"
    and type(Auctionator.API) == "table"
    and type(Auctionator.API.v1) == "table" then
    return Auctionator.API.v1
  end
  return nil
end

function Auc:IsAvailable()
  if self:GetAPI() ~= nil then return true end
  -- Older Auctionator builds may not expose API v1 but still have the price
  -- database; the analysis layer only needs the database.
  return self:GetDB() ~= nil
end

function Auc:Version()
  if GetAddOnMetadata then
    local ok, version = pcall(GetAddOnMetadata, "Auctionator", "Version")
    if ok then return version end
  end
  return nil
end

-- Best-effort scan of the Auctionator global. Modern versions keep the price
-- database in AUCTIONATOR_PRICE_DATABASE; if it is missing we look for a
-- realm->keyed table inside Auctionator itself.
local function FindPriceDB()
  local sv = AUCTIONATOR_PRICE_DATABASE
  if type(sv) == "table" then
    return sv
  end
  if type(Auctionator) == "table" then
    local db = Auctionator.db
    if type(db) == "table" then
      if type(db.global) == "table" and type(db.global.prices) == "table" then
        return db.global.prices
      end
      if type(db.prices) == "table" then
        return db.prices
      end
    end
  end
  return nil
end

local function CountEntries(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

local function LooksLikePrices(t)
  if type(t) ~= "table" then return false end
  local checked = 0
  for k, v in pairs(t) do
    if type(k) == "number" or (type(k) == "string" and (tonumber(k) or string.match(k, "^g:%d+:%d+$"))) then
      if type(v) == "number" or (type(v) == "table" and (v.m or v.l or v.h)) then
        return true
      end
    end
    checked = checked + 1
    if checked >= 40 then break end
  end
  return false
end

function Auc:GetDB()
  if self.db then return self.db end
  local sv = FindPriceDB()
  if type(sv) ~= "table" then return nil end

  local realm = GetRealmName() or ""
  local db
  if LooksLikePrices(sv) then
    db = sv
  else
    db = sv[realm]
  end
  if type(db) ~= "table" then
    -- Connected realms store under the connected-realm root; older data may
    -- be under a realm name we are not currently on. Pick the biggest table.
    local best, bestN = nil, -1
    for k, v in pairs(sv) do
      if k ~= "__dbversion" and type(v) == "table" then
        local n = CountEntries(v)
        if n > bestN then best, bestN = v, n end
      end
    end
    db = best
  end
  if type(db) ~= "table" then return nil end

  -- Some versions key the database by faction inside the realm table.
  if not LooksLikePrices(db) then
    local faction = UnitFactionGroup("player")
    if faction and type(db[faction]) == "table" and LooksLikePrices(db[faction]) then
      db = db[faction]
    else
      for _, v in pairs(db) do
        if type(v) == "table" and LooksLikePrices(v) then db = v break end
      end
    end
  end
  if not LooksLikePrices(db) then return nil end

  self.db = db
  self.lastRealm = realm
  self:BuildIndex()
  return db
end

function Auc:Rebuild()
  self.db = nil
  self.index = nil
  self.keyInfo = nil
  self:GetDB()
  return self.db ~= nil
end

function Auc:BuildIndex()
  self.index = {}
  self.keyInfo = {}
  self.entryCount = 0
  self.indexDirty = false

  for key, entry in pairs(self.db) do
    if type(entry) == "number" then entry = { m = entry } end
    if type(entry) == "table" and (entry.m or entry.l or entry.h) then
      local id, ilvl
      if type(key) == "number" then
        id = key
      elseif type(key) == "string" then
        local gid, gilvl = string.match(key, "^g:(%d+):(%d+)$")
        if gid then
          id, ilvl = tonumber(gid), tonumber(gilvl)
        else
          id = tonumber(key)
        end
      end
      if id then
        local list = self.index[id]
        if not list then
          list = {}
          self.index[id] = list
        end
        list[#list + 1] = key
        self.keyInfo[key] = { id = id, ilvl = ilvl or 0 }
        self.entryCount = self.entryCount + 1
      end
    end
  end
end

function Auc:EnsureIndex()
  if self.db and self.index and not self.indexDirty then return end
  if not self.db then self:GetDB() end
  if self.db and (not self.index or self.indexDirty) then
    self:BuildIndex()
  end
end

function Auc:MarkStale()
  self.indexDirty = true
end

-- Representative entry for an item: the plain itemID key when present,
-- otherwise the highest item-level variant. Returns entry, ilvl.
function Auc:GetEntry(id)
  self:EnsureIndex()
  if not self.index then return nil end
  local keys = self.index[id]
  if not keys then return nil end

  local base = self.db[tostring(id)] or self.db[id]
  if type(base) == "number" then base = { m = base } end
  if type(base) == "table" and (base.m or base.l or base.h) then
    return base, 0
  end

  local best, bestIlvl = nil, -1
  for i = 1, #keys do
    local key = keys[i]
    local info = self.keyInfo[key]
    local entry = self.db[key]
    if info and type(entry) == "table" and (entry.m or entry.l or entry.h) then
      if info.ilvl > bestIlvl then
        best, bestIlvl = entry, info.ilvl
      end
    end
  end
  return best, math.max(bestIlvl, 0)
end

function Auc:GetPrice(id)
  local entry = self:GetEntry(id)
  if entry and type(entry.m) == "number" and entry.m > 0 then
    return entry.m
  end
  return nil
end

-- Vendor buy price (what a vendor charges for unlimited stock), not the
-- price a vendor pays. NPC arbitrage uses WM:ItemVendorSell instead.
function Auc:GetVendorPrice(id)
  local api = self:GetAPI()
  if api and type(api.GetVendorPriceByItemID) == "function" then
    local ok, price = pcall(api.GetVendorPriceByItemID, "WowMoney", id)
    if ok and type(price) == "number" and price > 0 then
      return price
    end
  end

  local cache = AUCTIONATOR_VENDOR_PRICE_CACHE
  if type(cache) == "table" then
    local price = cache[tostring(id)]
    if type(price) == "number" and price > 0 then return price end
    price = cache[id]
    if type(price) == "number" and price > 0 then return price end
  end
  return nil
end

-- Returns a sorted array of { day, low, high, qty } for the last `days` days.
function Auc:GetHistory(id, days)
  local entry = self:GetEntry(id)
  if not entry then return {} end

  local l = entry.l
  local h = entry.h
  local a = entry.a
  if type(l) ~= "table" then l = {} end
  if type(h) ~= "table" then h = {} end
  if type(a) ~= "table" then a = {} end
  local dayset = {}
  local today = WM:Day()
  local cutoff = today - (days or 14)

  for day in pairs(h) do
    if type(day) == "number" and day > cutoff then dayset[day] = true end
  end
  for day in pairs(l) do
    if type(day) == "number" and day > cutoff then dayset[day] = true end
  end

  local sorted = {}
  for day in pairs(dayset) do sorted[#sorted + 1] = day end
  table.sort(sorted)

  local rows = {}
  for _, day in ipairs(sorted) do
    local low = l[day] or h[day]
    local high = h[day] or l[day]
    if low and low > 0 then
      rows[#rows + 1] = {
        day = day,
        low = low,
        high = high or low,
        qty = a[day] or 0,
      }
    end
  end
  return rows
end

function Auc:HasItem(id)
  self:EnsureIndex()
  return self.index ~= nil and self.index[id] ~= nil
end

function Auc:GetItemCount()
  self:EnsureIndex()
  return self.entryCount
end

-- Registers a callback for Auctionator's "prices processed" event, when the
-- running Auctionator version supports it.
function Auc:Register()
  if self.registered then return end
  local api = self:GetAPI()
  if not api or type(api.RegisterForDBUpdate) ~= "function" then return end
  local ok = pcall(api.RegisterForDBUpdate, "WowMoney", function()
    WM:Invalidate()
  end)
  if ok then self.registered = true end
end

function Auc:Status()
  if not self:IsAvailable() then
    return "未安装", "Auctionator 未加载：请安装并启用 Auctionator，扫描一次拍卖行"
  end
  local db = self:GetDB()
  if not db then
    return "等待数据", "Auctionator 已加载但没有价格库：打开拍卖行并执行一次扫描"
  end
  local label = string.format("已连接 (%d 项)", self:GetItemCount())
  local vars = AUCTIONATOR_SAVEDVARS
  if type(vars) == "table" then
    local last = vars.TimeOfLastReplicateScan or vars.TimeOfLastBrowseScan
    if type(last) == "number" and last > 0 then
      label = label .. " · 上次扫描 " .. WM:Ago(time() - last)
    end
  end
  return label, nil
end

-- Opens Auctionator's shopping search for a name. Requires the auction house
-- frame to be open; returns true when the search was started.
function Auc:Search(name)
  if not self:IsAvailable() then return false end
  -- AuctionHouseFrame is the modern global; 1.x-3.x clients call it AuctionFrame.
  local ah = AuctionHouseFrame or AuctionFrame
  if not ah or not ah:IsShown() then
    return false
  end
  local api = self:GetAPI()
  if not api or type(api.MultiSearchExact) ~= "function" then return false end
  local ok = pcall(api.MultiSearchExact, "WowMoney", { name })
  return ok
end
