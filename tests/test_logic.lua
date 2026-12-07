-- WowMoney logic tests, run with Lua 5.1:
--   lua tests/test_logic.lua
-- Mocks just enough of the WoW API for Core/Auctionator/Analysis.

local FIXED = os.time({ year = 2026, month = 11, day = 11, hour = 12, minute = 0, second = 0 })
local REAL_TIME = os.time
local REAL_DATE = os.date

time = function(t)
  if t then return REAL_TIME(t) end
  return FIXED
end
date = REAL_DATE

-- WoW globals used during load
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) print("[chat] " .. tostring(msg)) end }
UIParent = { GetName = function() return "UIParent" end }
C_Timer = { After = function(_, fn) end }
GetRealmName = function() return "测试服" end
UnitName = function() return "Tester" end
UnitFactionGroup = function() return "Alliance" end
GetItemInfo = function() return nil end
GetItemQualityColor = function(q)
  local colors = {
    [0] = "ff9d9d9d", [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd",
    [4] = "ffa335ee", [5] = "ffff8000",
  }
  return 1, 1, 1, colors[q] or "ffffffff"
end
C_Item = nil
GetAddOnMetadata = nil

local function CreateFrameMock()
  local f = {}
  function f:RegisterEvent() end
  function f:SetScript() end
  function f:SetPoint() end
  function f:SetSize() end
  function f:Show() end
  function f:Hide() end
  return f
end
CreateFrame = function() return CreateFrameMock() end

---------------------------------------------------------------------------
-- Load the addon modules
---------------------------------------------------------------------------

local ns = {}
local function Load(name)
  local chunk = assert(loadfile("WowMoney/" .. name .. ".lua"))
  chunk("WowMoney", ns)
end

Load("Data")
Load("Core")
Load("Auctionator")
Load("Analysis")

local WM = ns
assert(WM.ITEM[2589], "item data present")
assert(#WM.RECIPE > 1000, "recipe data present")

WM:InitializeDB()
WM.db.settings.minProfit = 0
WM.db.settings.minROI = 0
WM.db.settings.discount = 10
WM.db.settings.minDays = 1
WM.db.settings.window = 14
WM.db.settings.minPrice = 0

local D = WM:Day()
local db = {
  __dbversion = 6,
  ["测试服"] = {
    ["2592"] = { m = 300, l = { [D - 3] = 900, [D - 2] = 1000, [D - 1] = 1100 }, h = { [D - 3] = 1200, [D - 2] = 1300, [D - 1] = 1400 }, a = { [D - 3] = 50, [D - 2] = 60, [D - 1] = 70 } },
    ["2302"] = { m = 100000, l = { [D - 3] = 150000, [D - 2] = 150000 }, h = { [D - 3] = 180000, [D - 2] = 170000 }, a = { [D - 3] = 5, [D - 2] = 4 } },
    ["2318"] = { m = 2000, l = { [D - 2] = 2000 }, h = { [D - 2] = 2000 }, a = { [D - 2] = 500 } },
    ["2320"] = { m = 100, l = { [D - 2] = 100 }, h = { [D - 2] = 100 }, a = { [D - 2] = 200 } },
    ["283480"] = { m = 3000, l = { [D - 2] = 4000 }, h = { [D - 2] = 4200 }, a = { [D - 2] = 3 } },
    ["10940"] = { m = 3000, l = { [D - 2] = 3000 }, h = { [D - 2] = 3100 }, a = { [D - 2] = 300 } },
    ["10938"] = { m = 8000, l = { [D - 2] = 8000 }, h = { [D - 2] = 8200 }, a = { [D - 2] = 200 } },
    ["12345"] = nil,
    ["g:12345:80"] = { m = 5000, l = { [D - 1] = 5000 }, h = { [D - 1] = 5000 }, a = { [D - 1] = 1 } },
  },
}
AUCTIONATOR_PRICE_DATABASE = db
Auctionator = {
  API = {
    v1 = {
      GetAuctionPriceByItemID = function(_, id) return 123 end,
      RegisterForDBUpdate = function() return true end,
    },
  },
}

---------------------------------------------------------------------------
-- Assertions
---------------------------------------------------------------------------

local failures = 0
local function check(name, cond, extra)
  if cond then
    print("PASS " .. name)
  else
    failures = failures + 1
    print("FAIL " .. name .. (extra and (" — " .. tostring(extra)) or ""))
  end
end

local function near(a, b, eps)
  return math.abs((a or 0) - (b or 0)) <= (eps or 1)
end

-- Adapter
check("db detected", WM.Auc:GetDB() ~= nil)
check("item count", WM.Auc:GetItemCount() == 8, WM.Auc:GetItemCount())
check("price 2592", WM.Auc:GetPrice(2592) == 300)
check("gear key fallback", WM.Auc:GetPrice(12345) == 5000)
local hist = WM.Auc:GetHistory(2592, 14)
check("history rows", #hist == 3, #hist)
check("history sorted", hist[1].day < hist[3].day)

-- Stats
local stats = WM.Analysis:BuildStats(true)
local s = stats[2592]
check("stats low", s.low == 900, s.low)
check("stats low (median)", s.med == 1000, s.med)
check("stats discount", near(s.discount, 70, 0.1), s.discount)
check("stats days", s.days == 3, s.days)
check("stats qty avg", near(s.qty, 60, 0.1), s.qty)

-- Resale
local resale = WM.Analysis:Resale()
local found
for i = 1, #resale do if resale[i].id == 2592 then found = resale[i] end end
check("resale found 2592", found ~= nil)
check("resale profit", found and found.profit == 650, found and found.profit)
check("resale roi", found and near(found.roi, 216.67, 0.1), found and found.roi)

-- Craft
local craft = WM.Analysis:Craft()
local row
for i = 1, #craft do if craft[i].productID == 2302 then row = craft[i] end end
check("craft 2302 found", row ~= nil)
check("craft cost", row and row.cost == 4100, row and row.cost)
check("craft net", row and row.net == 142500, row and row.net)
check("craft profit", row and row.profit == 138400, row and row.profit)

-- Disenchant
local de = WM.Analysis:Disenchant()
local derow
for i = 1, #de do if de[i].id == 283480 then derow = de[i] end end
check("de row found", derow ~= nil)
check("de ev", derow and derow.ev == 6000, derow and derow.ev)
check("de profit", derow and derow.profit == 3000, derow and derow.profit)

-- Vendor
local vendor = WM.Analysis:Vendor()
local vrow
for i = 1, #vendor do if vendor[i].id == 283480 then vrow = vendor[i] end end
check("vendor row", vrow ~= nil)
check("vendor profit", vrow and vrow.profit == 1785, vrow and vrow.profit)

-- Profession
local profs = WM.Analysis:Professions()
local skin
for i = 1, #profs do if profs[i].skill == 165 then skin = profs[i] end end
check("profession leatherworking", skin ~= nil)
check("profession best", skin and skin.best and skin.best.productID == 2302)

-- Overview
local ov = WM.Analysis:Overview()
check("overview count", ov.count == 8, ov.count)
check("overview profitable craft", ov.profitableCraft > 0, ov.profitableCraft)
check("overview de", ov.deCount >= 1, ov.deCount)
check("overview vendor", ov.vendorCount >= 1, ov.vendorCount)

-- Detail
local detail = WM.Analysis:Detail(2302)
check("detail stats", detail and detail.stats and detail.stats.id == 2302)
check("detail craft cost", detail and detail.craftCost == 4100)

-- Partial crafting: one unpriced reagent is estimated, not dropped.
-- 2302 costs 2x2318 (2000) + 1x2320 (100) = 4100; removing 2320 leaves the
-- priced average unit at 2000, so the estimate is 4000 + 2000 = 6000.
db["测试服"]["2320"] = nil
WM.Auc:Rebuild()
WM.Analysis:BuildStats(true)
local craft2 = WM.Analysis:Craft()
local part
for i = 1, #craft2 do if craft2[i].productID == 2302 then part = craft2[i] end end
check("craft partial found", part ~= nil)
check("craft partial flag", part and part.partial == true)
check("craft partial cost", part and part.cost == 6000, part and part.cost)
check("craft full row keeps no flag", row and row.partial ~= true)

print(string.format("\n%d failure(s)", failures))
if failures > 0 then os.exit(1) end
