-- Dump per-item statistics so the Lua engine can be diffed against the JS
-- re-implementation in dsh-plugin/lib/analyze.js.
--
-- Usage: lua tools/dump_stats.lua [fixturePath]
-- Output: id|min|med|low|high|days|discount|qty|trend  (one line per item,
-- sorted by id, fixed 4-decimal floats).

local FIXTURE = arg[1] or "tools/fixtures/Auctionator.lua"

local REAL_TIME = os.time
time = function(t) if t then return REAL_TIME(t) end return REAL_TIME() end
date = os.date

DEFAULT_CHAT_FRAME = { AddMessage = function() end }
C_Timer = { After = function() end }
GetRealmName = function() return "测试服" end
UnitName = function() return "Parity" end
UnitFactionGroup = function() return "Alliance" end
GetItemInfo = function() return nil end
GetItemQualityColor = function() return 1, 1, 1, "ffffffff" end
CreateFrame = function()
  local f = {}
  f.RegisterEvent = function() end
  f.SetScript = function() end
  return f
end
BackdropTemplateMixin = nil

assert(loadfile(FIXTURE))("Auctionator")

local ns = {}
for _, name in ipairs({ "Data", "Core", "Auctionator", "Analysis" }) do
  assert(loadfile("WowMoney/" .. name .. ".lua"))("WowMoney", ns)
end

ns:InitializeDB()
ns.db.settings.window = 14
ns.db.settings.minDays = 3

local stats = ns.Analysis:BuildStats(true)
local ids = {}
for id in pairs(stats) do ids[#ids + 1] = id end
table.sort(ids)

for _, id in ipairs(ids) do
  local v = stats[id]
  print(string.format("%d|%.4f|%.4f|%.4f|%.4f|%d|%.4f|%.4f|%.4f",
    id, v.min, v.med, v.low, v.high, v.days,
    v.discount or 0, v.qty or 0, v.trend or 0))
end
