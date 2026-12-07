-- Synthetic benchmark for WowMoney analysis on a realistic-sized price DB.
-- Run: lua tests/bench_analysis.lua [itemCount]

local FIXED = os.time({ year = 2026, month = 11, day = 11, hour = 12, minute = 0, second = 0 })
local REAL_TIME = os.time
local REAL_DATE = os.date
time = function(t) if t then return REAL_TIME(t) end return FIXED end
date = REAL_DATE

DEFAULT_CHAT_FRAME = { AddMessage = function() end }
UIParent = { GetName = function() return "UIParent" end }
C_Timer = { After = function() end }
GetRealmName = function() return "测试服" end
UnitName = function() return "Tester" end
UnitFactionGroup = function() return "Alliance" end
GetItemInfo = function() return nil end
GetItemQualityColor = function(q) return 1, 1, 1, "ffffffff" end
C_Item = nil
GetAddOnMetadata = nil

local function FrameMock()
  local f = {}
  function f:RegisterEvent() end
  function f:SetScript() end
  function f:SetPoint() end
  function f:SetSize() end
  function f:Show() end
  function f:Hide() end
  return f
end
CreateFrame = function() return FrameMock() end

local ns = {}
local function Load(name)
  local chunk = assert(loadfile("WowMoney/" .. name .. ".lua"))
  chunk("WowMoney", ns)
end
Load("Data"); Load("Core"); Load("Auctionator"); Load("Analysis")
local WM = ns

-- Build a price DB roughly the size of a busy realm after a full scan.
local COUNT = tonumber(arg and arg[1]) or 8000
local days = {}
local today = WM:Day()
for offset = 13, 0, -1 do days[#days + 1] = today - offset end

local db = {}
local made = 0
for id in pairs(WM.ITEM) do
  if made >= COUNT then break end
  made = made + 1
  local base = 100 + (id % 9000) * 7
  local l, h, a = {}, {}, {}
  for i = 1, #days do
    local d = days[i]
    local wave = 1 + (((id + i * 37) % 21) - 10) / 100
    l[d] = math.floor(base * wave)
    h[d] = math.floor(base * wave * 1.2)
    a[d] = 10 + (id + i) % 60
  end
  db[tostring(id)] = { m = l[today], l = l, h = h, a = a }
end
AUCTIONATOR_PRICE_DATABASE = { ["测试服"] = db }

WM:InitializeDB()

local function bench(label, fn)
  collectgarbage("collect")
  local t0 = os.clock()
  local r = fn()
  local dt = os.clock() - t0
  print(string.format("%-28s %8.1f ms%s", label, dt * 1000,
    type(r) == "table" and #r and string.format("  (%d 行)", #r) or ""))
  return dt
end

print(string.format("行情条目 %d，历史 %d 天\n", made, #days))

bench("BuildStats (冷缓存)", function() return WM.Analysis:BuildStats(true) end)
bench("BuildStats (热缓存)", function() return WM.Analysis:BuildStats() end)
bench("Resale", function() return WM.Analysis:Resale() end)
bench("Craft (全专业)", function() return WM.Analysis:Craft() end)
bench("Craft (炼金单专业)", function() return WM.Analysis:Craft(2) end)
bench("Disenchant", function() return WM.Analysis:Disenchant() end)
bench("Vendor", function() return WM.Analysis:Vendor() end)
bench("Professions", function() return WM.Analysis:Professions() end)
bench("Overview (4 项合并)", function() return WM.Analysis:Overview() end)

-- Realistic interaction: the first open pays the full rebuild; tab switches
-- reuse it; closing the auction house invalidates, and the UI is served from
-- the previous table while a background rebuild runs.
print("\n模拟真实交互")
bench("首次打开（冷算，阻塞）", function()
  WM.state.stats, WM.state.statsAt = nil, 0
  return WM.Analysis:BuildStats()
end)
bench("切到 低买高卖", function() return WM.Analysis:Resale() end)
bench("切到 制造利润", function() return WM.Analysis:Craft() end)
bench("切到 分解套利", function() return WM.Analysis:Disenchant() end)
bench("切到 NPC 套利", function() return WM.Analysis:Vendor() end)
bench("关拍卖行后刷新（用旧数据）", function()
  WM:Invalidate()
  return WM.Analysis:BuildStats()
end)
bench("强制全量重建（后台用）", function() return WM.Analysis:BuildStats(true) end)
