-- WowMoney core: namespace, saved variables, utilities, item helpers, events.
local addonName, ns = ...

local WM = ns
WM.NAME = addonName or "WowMoney"
WM.VERSION = "1.0.1"
WM.DAY = 86400

-- Auctionator uses the same epoch for its daily price history keys.
WM.SCAN_DAY_0 = time({ year = 2020, month = 1, day = 1, hour = 0 }) or 1577836800

WM.CLASS_NAME = {
  [0] = "消耗品", [1] = "容器", [2] = "武器", [3] = "宝石", [4] = "护甲",
  [5] = "试剂", [6] = "弹药", [7] = "贸易品", [8] = "物品强化", [9] = "配方",
  [10] = "任务", [11] = "任务", [12] = "任务", [13] = "钥匙", [14] = "永久",
  [15] = "杂项", [16] = "雕文", [17] = "宠物", [18] = "坐骑", [19] = "战利品",
}

local DEFAULT_SETTINGS = {
  discount = 25,        -- % below the historical median before an item is a "deal"
  minProfit = 10000,    -- copper; ignore opportunities below this profit per unit
  minROI = 15,          -- % return on investment
  window = 14,          -- days of history used for the median
  minDays = 3,          -- minimum history days before an item is trusted
  minPrice = 0,         -- copper; ignore items cheaper than this
  onlyProfit = true,    -- table filter default
  loginTip = true,      -- print a short summary on login
  includeGear = true,   -- include weapons/armor in resale list
  maxRows = 400,
  minimapAngle = 220,   -- degrees, where the minimap button sits
}

WM._items = {}
WM._itemLinks = {}

---------------------------------------------------------------------------
-- Client compatibility
---------------------------------------------------------------------------
--
-- The "BackdropTemplate" frame template only exists on 9.0+ clients. On older
-- kernels CreateFrame() throws for an unknown template, which would take the
-- whole window down. Pass nil instead: those clients already carry SetBackdrop
-- on every frame, so the drawing code below works either way.
WM.BACKDROP = (BackdropTemplateMixin and "BackdropTemplate") or nil

-- C_Timer arrived in 4.x; fall back to a one-shot OnUpdate frame.
function WM:After(delay, fn)
  if C_Timer and C_Timer.After then
    return C_Timer.After(delay, fn)
  end
  local f = CreateFrame("Frame")
  local elapsedTotal = 0
  local target = delay or 0
  f:SetScript("OnUpdate", function(self, elapsed)
    elapsedTotal = elapsedTotal + (elapsed or 0)
    if elapsedTotal >= target then
      self:SetScript("OnUpdate", nil)
      self:Hide()
      if fn then fn() end
    end
  end)
  return f
end


local function MergeDefaults(dst, defaults)
  for k, v in pairs(defaults) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      MergeDefaults(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

function WM:Print(msg, ...)
  if select("#", ...) > 0 then msg = string.format(msg, ...) end
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100WowMoney|r " .. tostring(msg))
end

function WM:Debug(msg, ...)
  if self.db and self.db.settings and self.db.settings.debug then
    self:Print("|cff808080" .. tostring(msg) .. "|r", ...)
  end
end

function WM:InitializeDB()
  if type(WowMoneyDB) ~= "table" then WowMoneyDB = {} end
  self.db = WowMoneyDB
  self.db.settings = self.db.settings or {}
  MergeDefaults(self.db.settings, DEFAULT_SETTINGS)
  self.db.realms = self.db.realms or {}
  self.db.meta = self.db.meta or {}
  self.db.meta.firstRun = self.db.meta.firstRun or time()
  self.realm = GetRealmName() or "未知"
  self.charName = UnitName("player") or "?"
  self.faction = UnitFactionGroup("player") or "?"
  self.db.meta.lastLogin = time()
  self.ready = true
end

function WM:Settings()
  return (self.db and self.db.settings) or DEFAULT_SETTINGS
end

function WM:RealmDB()
  if not self.db then return nil end
  local r = self.db.realms[self.realm]
  if not r then
    r = { snapshots = {}, lists = {} }
    self.db.realms[self.realm] = r
  end
  return r
end

---------------------------------------------------------------------------
-- Number / money / time helpers
---------------------------------------------------------------------------

function WM:Clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function WM:Round(v)
  return math.floor((tonumber(v) or 0) + 0.5)
end

local function TrimZeros(s)
  local sign, int, frac = string.match(s, "^(%-?)(%d+)%.(%d+)$")
  if not frac then return s end
  frac = string.gsub(frac, "0+$", "")
  if frac == "" then return sign .. int end
  return sign .. int .. "." .. frac
end

-- Compact, human friendly money: 1.25万金 / 320金 / 45银 / 80铜
function WM:MoneyShort(copper)
  copper = math.floor(tonumber(copper) or 0)
  local sign = ""
  if copper < 0 then
    sign = "-"
    copper = -copper
  end
  local gold = copper / 10000
  if gold >= 10000 then
    return sign .. TrimZeros(string.format("%.2f", gold / 10000)) .. "万金"
  elseif gold >= 100 then
    return sign .. string.format("%d", math.floor(gold + 0.5)) .. "金"
  elseif gold >= 1 then
    return sign .. TrimZeros(string.format("%.2f", gold)) .. "金"
  elseif copper >= 100 then
    return sign .. string.format("%d", math.floor(copper / 100 + 0.5)) .. "银"
  end
  return sign .. string.format("%d", copper) .. "铜"
end

-- Exact money for tooltips: 1金 23银 45铜
function WM:Money(copper)
  copper = math.floor(tonumber(copper) or 0)
  local sign = ""
  if copper < 0 then sign = "-"; copper = -copper end
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  if g > 0 then
    if s > 0 or c > 0 then
      return string.format("%s%d金 %d银 %d铜", sign, g, s, c)
    end
    return string.format("%s%d金", sign, g)
  elseif s > 0 then
    if c > 0 then return string.format("%s%d银 %d铜", sign, s, c) end
    return string.format("%s%d银", sign, s)
  end
  return string.format("%s%d铜", sign, c)
end

function WM:Pct(v)
  v = tonumber(v) or 0
  if v >= 1000 then return string.format("%d%%", math.floor(v + 0.5)) end
  return TrimZeros(string.format("%.1f", v)) .. "%"
end

function WM:Day()
  return math.floor((time() - WM.SCAN_DAY_0) / WM.DAY)
end

function WM:DayLabel(day)
  return date("%m-%d", day * WM.DAY + WM.SCAN_DAY_0)
end

function WM:Ago(seconds)
  seconds = math.max(0, math.floor(tonumber(seconds) or 0))
  if seconds < 60 then return string.format("%d秒前", seconds) end
  if seconds < 3600 then return string.format("%d分钟前", math.floor(seconds / 60)) end
  if seconds < 86400 then return string.format("%d小时前", math.floor(seconds / 3600)) end
  return string.format("%d天前", math.floor(seconds / 86400))
end

---------------------------------------------------------------------------
-- Item helpers (bundled data first, client item cache second)
---------------------------------------------------------------------------

function WM:ItemData(id)
  id = tonumber(id)
  if not id then return nil end
  local cached = self._items[id]
  if cached then return cached end

  local e = self.ITEM[id]
  local d
  if e then
    d = {
      id = id, name = e[1], q = e[2], ilvl = e[3], sell = e[4],
      icon = e[5], cls = e[6], sub = e[7],
    }
    -- Prefer the client link once the item is known (adds bonuses, etc.).
    local _, link = GetItemInfo(id)
    if link then d.link = link end
  else
    local name, link, q, ilvl, req, cls, sub, stack, equip, icon, sell = GetItemInfo(id)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then
      pcall(C_Item.RequestLoadItemDataByID, id)
    end
    d = {
      id = id, name = name or ("物品 #" .. tostring(id)), link = link,
      q = q or 1, ilvl = ilvl or 0, sell = sell or 0,
      icon = icon or 134400, cls = cls or 0, sub = sub or 0,
    }
  end
  self._items[id] = d
  return d
end

function WM:ItemName(id)
  local d = self:ItemData(id)
  return d and d.name or tostring(id)
end

function WM:ItemQuality(id)
  local d = self:ItemData(id)
  return d and d.q or 1
end

function WM:ItemIcon(id)
  local d = self:ItemData(id)
  return d and d.icon or 134400
end

function WM:ItemVendorSell(id)
  local d = self:ItemData(id)
  if d and d.sell and d.sell > 0 then return d.sell end
  local sell = select(11, GetItemInfo(id))
  if sell and sell > 0 then
    d.sell = sell
    return sell
  end
  return 0
end

function WM:ItemLink(id)
  local d = self:ItemData(id)
  if d.link then return d.link end
  local link = select(2, GetItemInfo(id))
  if link then
    d.link = link
    return link
  end
  local _, _, _, hex = GetItemQualityColor(d.q or 1)
  hex = hex or "ffffffff"
  local linkStr = string.format("|c%s|Hitem:%d|h[%s]|h|r", hex, d.id, d.name)
  return linkStr
end

function WM:QualityRGB(q)
  local r, g, b = GetItemQualityColor(q or 1)
  return r or 1, g or 1, b or 1
end

function WM:ClassLabel(id)
  local d = self:ItemData(id)
  return self.CLASS_NAME[d.cls or 0] or "其他"
end

function WM:IsGear(id)
  local d = self:ItemData(id)
  return d.cls == 2 or d.cls == 4
end

function WM:IsDisenchantable(id)
  local d = self:ItemData(id)
  if d.cls ~= 2 and d.cls ~= 4 then return false end
  if d.q < 2 or d.q > 4 then return false end
  if d.ilvl < 1 or d.ilvl > 92 then return false end
  return true
end

function WM:FormatItemName(id, suffixIlvl)
  local d = self:ItemData(id)
  local name = d.name
  if suffixIlvl and suffixIlvl > 0 and (d.cls == 2 or d.cls == 4) then
    name = name .. " |cff808080(" .. suffixIlvl .. ")|r"
  end
  return name
end

function WM:SearchMatch(haystack, needle)
  if needle == nil or needle == "" then return true end
  haystack = tostring(haystack or "")
  needle = tostring(needle)
  local ok = string.find(string.lower(haystack), string.lower(needle), 1, true)
  return ok ~= nil
end

function WM:Contains(list, value)
  for i = 1, #list do
    if list[i] == value then return true end
  end
  return false
end

---------------------------------------------------------------------------
-- Sorting helpers
---------------------------------------------------------------------------

function WM:SortRows(rows, key, desc)
  table.sort(rows, function(a, b)
    local va, vb = a[key], b[key]
    if type(va) == "string" or type(vb) == "string" then
      va, vb = tostring(va or ""), tostring(vb or "")
      if va == vb then return (a.id or 0) < (b.id or 0) end
      if desc then return va > vb end
      return va < vb
    end
    va, vb = tonumber(va) or 0, tonumber(vb) or 0
    if va == vb then
      return (a.id or 0) < (b.id or 0)
    end
    if desc then return va > vb end
    return va < vb
  end)
  return rows
end

---------------------------------------------------------------------------
-- State invalidation
---------------------------------------------------------------------------

function WM:Invalidate()
  if self.Auc and self.Auc.MarkStale then self.Auc:MarkStale() end
  -- Keep the previous stats table around: the analysis layer serves it while
  -- rebuilding in the background, so closing the auction house does not freeze
  -- the UI. statsAt = 0 marks it stale.
  self.state.statsAt = 0
  if self.UI and self.UI.RequestRefresh then
    self.UI:RequestRefresh()
  end
end

function WM:OnEvent(event, ...)
  if event == "ADDON_LOADED" then
    local loaded = ...
    if loaded == self.NAME and not self.ready then
      self:InitializeDB()
    end
  elseif event == "PLAYER_LOGIN" then
    if not self.ready then self:InitializeDB() end
    if self.UI and self.UI.Build then self.UI:Build() end
    if self.Auc and self.Auc.Register then self.Auc:Register() end
    self:Invalidate()
    if self.db.settings.loginTip then
      WM:After(3, function()
        if self.UI and self.UI.LoginTip then self.UI:LoginTip() end
      end)
    end
  elseif event == "PLAYER_ENTERING_WORLD" then
    self.realm = GetRealmName() or self.realm
    self.faction = UnitFactionGroup("player") or self.faction
    self:Invalidate()
  elseif event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED" then
    self:Invalidate()
  elseif event == "ITEM_DATA_LOAD_RESULT" then
    local itemID = ...
    if itemID then
      local d = self._items[itemID]
      if d then
        local name, link, q, ilvl, req, cls, sub, stack, equip, icon, sell = GetItemInfo(itemID)
        if name then
          d.name, d.link, d.q, d.ilvl, d.icon = name, link, q or d.q, ilvl or d.ilvl, icon or d.icon
          d.sell = sell or d.sell
          d.cls, d.sub = cls or d.cls, sub or d.sub
        end
      end
    end
  end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("AUCTION_HOUSE_SHOW")
eventFrame:RegisterEvent("AUCTION_HOUSE_CLOSED")
eventFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
eventFrame:SetScript("OnEvent", function(_, event, ...)
  WM:OnEvent(event, ...)
end)

WM.state = { stats = nil, statsAt = 0, rebuilding = false }
