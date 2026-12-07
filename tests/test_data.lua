-- Data.lua integrity checks, run with Lua 5.1:
--   lua tests/test_data.lua
local ns = {}
local chunk = assert(loadfile("WowMoney/Data.lua"))
chunk("WowMoney", ns)

local failures = 0
local function check(name, cond, extra)
  if cond then
    print("PASS " .. name)
  else
    failures = failures + 1
    print("FAIL " .. name .. (extra and (" — " .. tostring(extra)) or ""))
  end
end

local items, recipes = 0, #ns.RECIPE
for _ in pairs(ns.ITEM) do items = items + 1 end

check("items > 19000", items > 19000, items)
check("recipes > 2000", recipes > 2000, recipes)

local missingRefs, badNames, emptyReagents, emptyProducts = 0, 0, 0, 0
for i = 1, #ns.RECIPE do
  local r = ns.RECIPE[i]
  if r.name == nil or r.name == "" then badNames = badNames + 1 end
  if #r.reagents == 0 then emptyReagents = emptyReagents + 1 end
  if #r.products == 0 then emptyProducts = emptyProducts + 1 end
  for j = 1, #r.reagents do
    if not ns.ITEM[r.reagents[j][1]] then missingRefs = missingRefs + 1 end
  end
  for j = 1, #r.products do
    if not ns.ITEM[r.products[j][1]] then missingRefs = missingRefs + 1 end
  end
end

check("recipe refs resolve", missingRefs == 0, missingRefs)
check("recipe names", badNames == 0, badNames)
check("recipe reagents", emptyReagents == 0, emptyReagents)
check("recipe products", emptyProducts == 0, emptyProducts)

local missingMats = 0
for _, byQuality in pairs(ns.DE) do
  for _, ranges in pairs(byQuality) do
    for _, range in ipairs(ranges) do
      for i = 3, #range do
        if not ns.ITEM[range[i][4]] then missingMats = missingMats + 1 end
      end
    end
  end
end
check("DE materials exist", missingMats == 0, missingMats)

local professions = 0
for _ in pairs(ns.PROF) do professions = professions + 1 end
check("professions", professions >= 10, professions)

check("classic DE mats present", ns.ITEM[10940] ~= nil and ns.ITEM[10938] ~= nil and ns.ITEM[14344] ~= nil)

print(string.format("\n%d failure(s)", failures))
if failures > 0 then os.exit(1) end
