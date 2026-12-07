-- WowMoney analysis engines.
--
-- Everything here reads from the Auctionator bridge (WM.Auc) and the bundled
-- recipe / item / disenchant tables (Data.lua). No auction house API calls are
-- made: the addon is a decision layer on top of Auctionator's scan database.
local addonName, ns = ...

local WM = ns
local A = {}
WM.Analysis = A

local AH_CUT = 0.95

---------------------------------------------------------------------------
-- Per-item statistics
---------------------------------------------------------------------------
--
-- These buffers are reused across every item. ComputeStats runs once per
-- priced item on each rebuild (19k+ on a full scan) and the original version
-- allocated ~17 small tables per item, which dominated the refresh cost.
local S = { day = {}, low = {}, high = {}, qty = {}, sorted = {}, old = {}, new = {} }

-- Insertion sort on the first n entries: n is at most the history window, so
-- this beats table.sort's C/Lua boundary crossings.
local function SortNumeric(arr, n)
  for i = 2, n do
    local v = arr[i]
    local j = i - 1
    while j >= 1 and arr[j] > v do
      arr[j + 1] = arr[j]
      j = j - 1
    end
    arr[j + 1] = v
  end
end

local function MedianOf(arr, n)
  if n == 0 then return nil end
  if n % 2 == 1 then return arr[(n + 1) / 2] end
  return (arr[n / 2] + arr[n / 2 + 1]) / 2
end

-- ctx carries window/today so they are not re-read (and time() not re-called)
-- for every single item.
local function ComputeStats(id, entry, ilvl, ctx)
  if not entry then return nil end

  local l = entry.l
  local h = entry.h
  local a = entry.a
  if type(l) ~= "table" then l = {} end
  if type(h) ~= "table" then h = {} end
  if type(a) ~= "table" then a = {} end
  local today = ctx.today
  local cutoff = today - ctx.window

  -- One slot per day, filled from l and then from h-only days.
  local day, low, high, qty = S.day, S.low, S.high, S.qty
  local n = 0
  for d, lo in pairs(l) do
    if type(d) == "number" and d > cutoff then
      n = n + 1
      day[n], low[n], high[n], qty[n] = d, lo, h[d] or lo, a[d] or 0
    end
  end
  for d, hi in pairs(h) do
    if type(d) == "number" and d > cutoff and l[d] == nil then
      n = n + 1
      day[n], low[n], high[n], qty[n] = d, hi, hi, a[d] or 0
    end
  end
  -- Sort the four parallel arrays by day (chronological order).
  for i = 2, n do
    local d, lo, hi, q = day[i], low[i], high[i], qty[i]
    local j = i - 1
    while j >= 1 and day[j] > d do
      day[j + 1], low[j + 1], high[j + 1], qty[j + 1] = day[j], low[j], high[j], qty[j]
      j = j - 1
    end
    day[j + 1], low[j + 1], high[j + 1], qty[j + 1] = d, lo, hi, q
  end

  -- Some Auctionator versions only expose the current minimum price (no daily
  -- history). Keep the item usable for crafting/vendor math, but mark it as
  -- zero-history so resale filters ignore it.
  if n == 0 then
    local only = entry.m
    if type(only) ~= "number" or only <= 0 then return nil end
    return {
      id = id, ilvl = ilvl or 0, min = only, med = only, avg = only,
      low = only, high = only, qty = 0, lastQty = 0, days = 0,
      lastDay = nil, age = nil, trend = 0, discount = 0, spread = 0,
    }
  end

  local maxHigh = high[1]
  local sumLow, sumQty = 0, 0
  for i = 1, n do
    if high[i] > maxHigh then maxHigh = high[i] end
    sumLow = sumLow + low[i]
    sumQty = sumQty + qty[i]
  end

  local sorted = S.sorted
  for i = 1, n do sorted[i] = low[i] end
  SortNumeric(sorted, n)

  local med = MedianOf(sorted, n)
  local minPrice = entry.m
  if type(minPrice) ~= "number" or minPrice <= 0 then
    minPrice = sorted[1]
  end
  if not minPrice or minPrice <= 0 then return nil end
  if not med or med <= 0 then med = minPrice end

  local lastDay = day[n]
  local lastQty = qty[n] or 0

  -- Trend: median of the newest third vs the oldest third, in day order.
  local trend = 0
  if n >= 4 then
    local third = math.max(1, math.floor(n / 3))
    local oldA, newA = S.old, S.new
    for i = 1, third do oldA[i] = low[i] end
    for i = 1, third do newA[i] = low[n - third + i] end
    SortNumeric(oldA, third)
    SortNumeric(newA, third)
    local oldMed = MedianOf(oldA, third)
    local newMed = MedianOf(newA, third)
    if oldMed and oldMed > 0 and newMed then
      trend = (newMed / oldMed - 1) * 100
    end
  end

  return {
    id = id,
    ilvl = ilvl or 0,
    min = minPrice,
    med = med,
    avg = sumLow / n,
    low = sorted[1],
    high = maxHigh,
    qty = sumQty / n,
    lastQty = lastQty,
    days = n,
    lastDay = lastDay,
    age = lastDay and (today - lastDay) or nil,
    trend = trend,
    discount = (1 - minPrice / med) * 100,
    spread = med - minPrice,
  }
end

local STALE_AFTER = 20

function A:BuildStats(force)
  local now = time()
  local stats = WM.state.stats
  local age = now - (WM.state.statsAt or 0)

  if not force then
    if stats and age < STALE_AFTER then
      return stats
    end
    -- A full rebuild takes ~200 ms on a 19k-item price database, which is a
    -- visible freeze on the main thread. Serve the previous results and
    -- refresh them once, shortly after, instead of blocking the UI now.
    if stats then
      if not WM.state.rebuilding then
        WM.state.rebuilding = true
        WM:After(0.5, function()
          WM.state.rebuilding = false
          A:BuildStats(true)
          if WM.UI and WM.UI.RequestRefresh then WM.UI:RequestRefresh() end
        end)
      end
      return stats
    end
  end

  local fresh = {}
  local auc = WM.Auc
  if auc and auc:IsAvailable() and auc:GetDB() then
    auc:EnsureIndex()
    local ctx = { window = WM:Settings().window or 14, today = WM:Day() }
    -- Fast path: two pcall()s per item cost ~40% of the rebuild. Run the loop
    -- unprotected and fall back to per-item pcall only if something throws.
    local ok = pcall(function()
      for id in pairs(auc.index) do
        local entry, ilvl = auc:GetEntry(id)
        if entry then
          local s = ComputeStats(id, entry, ilvl, ctx)
          if s then fresh[id] = s end
        end
      end
    end)
    if not ok then
      fresh = {}
      for id in pairs(auc.index) do
        local ok1, entry, ilvl = pcall(auc.GetEntry, auc, id)
        if ok1 and entry then
          local ok2, s = pcall(ComputeStats, id, entry, ilvl, ctx)
          if ok2 and s then fresh[id] = s end
        end
      end
    end
  end

  WM.state.stats = fresh
  WM.state.statsAt = now
  return fresh
end

function A:GetStats(id)
  local stats = self:BuildStats()
  return stats[id]
end

function A:History(id, days)
  return WM.Auc:GetHistory(id, days or (WM:Settings().window or 14))
end

---------------------------------------------------------------------------
-- Common helpers
---------------------------------------------------------------------------

function A:Price(id)
  local s = self:BuildStats()[id]
  if s then return s.min, s.med, s end
  return WM.Auc:GetPrice(id), nil, nil
end

function A:ItemValue(id, mode)
  local s = self:BuildStats()[id]
  if not s then return nil end
  if mode == "min" then return s.min end
  return s.med or s.min
end

---------------------------------------------------------------------------
-- 1) Resale: item listed below its own historical price
---------------------------------------------------------------------------

function A:Resale(opts)
  opts = opts or {}
  local s = WM:Settings()
  local minProfit = opts.minProfit or s.minProfit
  local minROI = opts.minROI or s.minROI
  local discount = opts.discount or s.discount
  local stats = self:BuildStats()
  local rows = {}

  for id, v in pairs(stats) do
    if v.min and v.min >= s.minPrice and v.days >= s.minDays then
      local disc = v.discount
      if disc >= discount then
        local revenue = math.floor(v.med * AH_CUT)
        local profit = revenue - v.min
        if profit >= minProfit then
          local roi = (profit / v.min) * 100
          if roi >= minROI then
            if s.includeGear or not WM:IsGear(id) then
              rows[#rows + 1] = {
                id = id,
                min = v.min,
                med = v.med,
                profit = profit,
                roi = roi,
                discount = disc,
                qty = v.qty,
                days = v.days,
                trend = v.trend,
                score = profit * (1 + math.min(roi, 300) / 100),
              }
            end
          end
        end
      end
    end
  end

  table.sort(rows, function(a, b) return a.profit > b.profit end)
  return rows
end

---------------------------------------------------------------------------
-- 2) Crafting profit: recipe cost vs product value
---------------------------------------------------------------------------

local function CraftRow(recipe, stats)
  if not recipe.products or #recipe.products == 0 then return nil end
  if not recipe.reagents or #recipe.reagents == 0 then return nil end

  local knownCost, knownQty, missingQty = 0, 0, 0
  for i = 1, #recipe.reagents do
    local rid, qty = recipe.reagents[i][1], recipe.reagents[i][2]
    local rs = stats[rid]
    local unit = rs and (rs.min or rs.med)
    if unit and unit > 0 then
      knownCost = knownCost + unit * qty
      knownQty = knownQty + qty
    else
      missingQty = missingQty + qty
    end
  end

  -- A single unpriced reagent used to drop the whole recipe. Estimate it from
  -- the average unit price of the priced reagents in the same recipe (they are
  -- usually the same tier of material) and flag the row as partial instead.
  local cost, partial = knownCost, false
  if missingQty > 0 then
    local avgUnit = knownQty > 0 and (knownCost / knownQty) or 0
    if avgUnit <= 0 then return nil end
    cost = cost + avgUnit * missingQty
    partial = true
  end
  cost = math.floor(cost)

  local revenue, vendorRevenue, valueMissing = 0, 0, 0
  for i = 1, #recipe.products do
    local pid, qty = recipe.products[i][1], recipe.products[i][2]
    local ps = stats[pid]
    if ps and (ps.med or ps.min) then
      revenue = revenue + (ps.med or ps.min) * qty
    else
      valueMissing = valueMissing + 1
    end
    local sell = WM:ItemVendorSell(pid)
    if sell and sell > 0 then
      vendorRevenue = vendorRevenue + sell * qty
    end
  end
  if valueMissing > 0 or revenue <= 0 then return nil end

  local net = math.floor(revenue * AH_CUT)
  local profit = net - cost
  local vendorProfit = vendorRevenue - cost
  local roi = cost > 0 and (profit / cost * 100) or 0

  return {
    id = recipe.id,
    skill = recipe.skill,
    name = recipe.name,
    icon = recipe.icon,
    productID = recipe.products[1][1],
    productQty = recipe.products[1][2],
    cost = cost,
    partial = partial,
    revenue = revenue,
    net = net,
    profit = profit,
    vendorProfit = vendorProfit,
    roi = roi,
  }
end

function A:Craft(skill)
  local stats = self:BuildStats()
  local rows, seen = {}, {}
  for i = 1, #(WM.RECIPE or {}) do
    local recipe = WM.RECIPE[i]
    if not skill or recipe.skill == skill then
      local row = CraftRow(recipe, stats)
      if row then
        -- Keep the cheapest recipe per product within the current view.
        local key = tostring(row.skill) .. ":" .. tostring(row.productID)
        local prev = seen[key]
        if prev then
          -- Prefer a recipe whose reagents are all priced; an estimated cost
          -- only wins against another estimated one.
          local better = (prev.partial and not row.partial)
            or (prev.partial == row.partial and row.cost < prev.cost)
          if better then
            for j = 1, #rows do
              if rows[j].productID == row.productID and rows[j].skill == row.skill then
                rows[j] = row
                break
              end
            end
            seen[key] = row
          end
        else
          seen[key] = row
          rows[#rows + 1] = row
        end
      end
    end
  end

  table.sort(rows, function(a, b)
    if a.profit == b.profit then return a.roi > b.roi end
    return a.profit > b.profit
  end)
  return rows
end

---------------------------------------------------------------------------
-- 3) Disenchant arbitrage
---------------------------------------------------------------------------

local function FindDERange(cls, quality, ilvl)
  local byClass = WM.DE and WM.DE[cls]
  local ranges = byClass and byClass[quality]
  if not ranges then return nil end
  for i = 1, #ranges do
    local range = ranges[i]
    if ilvl >= range[1] and ilvl <= range[2] then
      return range
    end
  end
  return nil
end

function A:Disenchant()
  local s = WM:Settings()
  local stats = self:BuildStats()
  local rows = {}

  for id, v in pairs(stats) do
    if WM:IsDisenchantable(id) and v.min and v.min >= s.minPrice then
      local d = WM:ItemData(id)
      local range = FindDERange(d.cls, d.q, d.ilvl)
      if range then
        local ev, missing = 0, false
        for i = 3, #range do
          local loot = range[i]
          local chance, minQty, maxQty, matID = loot[1], loot[2], loot[3], loot[4]
          local mat = stats[matID]
          local matPrice = mat and (mat.med or mat.min)
          if not matPrice or matPrice <= 0 then
            missing = true
            break
          end
          local avgQty = (minQty + maxQty) / 2
          ev = ev + (chance / 100) * avgQty * matPrice
        end
        if not missing and ev > 0 then
          local profit = math.floor(ev) - v.min
          local roi = (profit / v.min) * 100
          if profit >= s.minProfit and roi >= s.minROI then
            rows[#rows + 1] = {
              id = id,
              min = v.min,
              ev = math.floor(ev),
              profit = profit,
              roi = roi,
              qty = v.qty,
              ilvl = d.ilvl,
              quality = d.q,
              range = range,
            }
          end
        end
      end
    end
  end

  table.sort(rows, function(a, b) return a.profit > b.profit end)
  return rows
end

---------------------------------------------------------------------------
-- 4) NPC arbitrage: buy on AH below the vendor's sell price
---------------------------------------------------------------------------

function A:Vendor()
  local s = WM:Settings()
  local stats = self:BuildStats()
  local rows = {}

  for id, v in pairs(stats) do
    if v.min and v.min >= s.minPrice then
      local vendor = WM:ItemVendorSell(id)
      if vendor and vendor > 0 and vendor > v.min then
        local profit = vendor - v.min
        local roi = (profit / v.min) * 100
        if profit >= s.minProfit and roi >= s.minROI then
          rows[#rows + 1] = {
            id = id,
            min = v.min,
            vendor = vendor,
            profit = profit,
            roi = roi,
            qty = v.qty,
          }
        end
      end
    end
  end

  table.sort(rows, function(a, b) return a.profit > b.profit end)
  return rows
end

---------------------------------------------------------------------------
-- 5) Profession summary
---------------------------------------------------------------------------

function A:Professions()
  local craft = self:Craft()
  local bySkill = {}
  local order = {}

  for i = 1, #craft do
    local row = craft[i]
    local bucket = bySkill[row.skill]
    if not bucket then
      bucket = { skill = row.skill, rows = {}, profitable = 0, best = nil, totalProfit = 0 }
      bySkill[row.skill] = bucket
      order[#order + 1] = bucket
    end
    bucket.rows[#bucket.rows + 1] = row
    if row.profit > 0 then
      bucket.profitable = bucket.profitable + 1
      bucket.totalProfit = bucket.totalProfit + row.profit
      if not bucket.best or row.profit > bucket.best.profit then
        bucket.best = row
      end
    end
  end

  local result = {}
  for i = 1, #order do
    local b = order[i]
    local prof = WM.PROF[b.skill]
    result[#result + 1] = {
      skill = b.skill,
      name = prof and prof[1] or ("专业 #" .. b.skill),
      icon = prof and prof[2] or 134400,
      recipes = #b.rows,
      profitable = b.profitable,
      best = b.best,
      totalProfit = b.totalProfit,
      rows = b.rows,
    }
  end

  table.sort(result, function(a, b)
    if a.totalProfit == b.totalProfit then return a.profitable > b.profitable end
    return a.totalProfit > b.totalProfit
  end)
  return result
end

---------------------------------------------------------------------------
-- Overview dashboard
---------------------------------------------------------------------------

function A:Overview()
  local stats = self:BuildStats()
  local count, withHistory, fresh = 0, 0, 0
  local today = WM:Day()
  local totalDiscount, discountCount = 0, 0

  for id, v in pairs(stats) do
    count = count + 1
    if v.days >= 1 then withHistory = withHistory + 1 end
    if v.lastDay and v.lastDay >= today - 1 then fresh = fresh + 1 end
    -- Only items trading below their median are a discount; the rest carry a
    -- negative value and used to drag the average below zero.
    if v.discount and v.discount > 0 then
      totalDiscount = totalDiscount + v.discount
      discountCount = discountCount + 1
    end
  end

  local resale = self:Resale()
  local craft = self:Craft()
  local de = self:Disenchant()
  local vendor = self:Vendor()

  local profitableCraft = 0
  for i = 1, #craft do
    if craft[i].profit > 0 then profitableCraft = profitableCraft + 1 end
  end

  local topResale, topCraft, topDe, topVendor = {}, {}, {}, {}
  for i = 1, math.min(5, #resale) do topResale[#topResale + 1] = resale[i] end
  for i = 1, math.min(5, #craft) do
    if craft[i].profit > 0 then topCraft[#topCraft + 1] = craft[i] end
  end
  for i = 1, math.min(5, #de) do topDe[#topDe + 1] = de[i] end
  for i = 1, math.min(5, #vendor) do topVendor[#topVendor + 1] = vendor[i] end

  return {
    count = count,
    withHistory = withHistory,
    fresh = fresh,
    avgDiscount = discountCount > 0 and totalDiscount / discountCount or 0,
    resaleCount = #resale,
    craftCount = #craft,
    profitableCraft = profitableCraft,
    deCount = #de,
    vendorCount = #vendor,
    topResale = topResale,
    topCraft = topCraft,
    topDe = topDe,
    topVendor = topVendor,
  }
end

---------------------------------------------------------------------------
-- Single item deep dive (detail panel)
---------------------------------------------------------------------------

function A:Detail(id)
  local stats = self:BuildStats()
  local v = stats[id]
  if not v then return nil end

  local detail = { id = id, stats = v }

  -- Resale
  local s = WM:Settings()
  local resale = nil
  if v.days >= s.minDays and v.discount >= s.discount and v.min > 0 then
    local profit = math.floor(v.med * AH_CUT) - v.min
    resale = { profit = profit, roi = (profit / v.min) * 100, discount = v.discount }
  end
  detail.resale = resale

  -- Vendor
  local vendor = WM:ItemVendorSell(id)
  if vendor and vendor > 0 and v.min and vendor > v.min then
    detail.vendor = { vendor = vendor, profit = vendor - v.min, roi = (vendor - v.min) / v.min * 100 }
  end

  -- Disenchant
  if WM:IsDisenchantable(id) then
    local d = WM:ItemData(id)
    local range = FindDERange(d.cls, d.q, d.ilvl)
    if range then
      local ev, missing = 0, false
      for i = 3, #range do
        local chance, minQty, maxQty, matID = range[i][1], range[i][2], range[i][3], range[i][4]
        local mat = stats[matID]
        local matPrice = mat and (mat.med or mat.min)
        if not matPrice or matPrice <= 0 then missing = true; break end
        ev = ev + (chance / 100) * ((minQty + maxQty) / 2) * matPrice
      end
      if not missing and ev > 0 then
        detail.de = { ev = math.floor(ev), profit = math.floor(ev) - v.min, roi = ((math.floor(ev) - v.min) / v.min) * 100 }
      end
    end
  end

  -- Craft: recipes that make this item
  detail.recipes = {}
  for i = 1, #(WM.RECIPE or {}) do
    local r = WM.RECIPE[i]
    if r.products and r.products[1] and r.products[1][1] == id then
      local row = CraftRow(r, stats)
      if row then detail.recipes[#detail.recipes + 1] = row end
    end
  end
  table.sort(detail.recipes, function(a, b) return a.profit > b.profit end)

  -- Craft: cost of making it (best recipe), useful for resale risk
  if detail.recipes[1] then
    detail.craftCost = detail.recipes[1].cost
    detail.craftProfit = detail.recipes[1].profit
  end

  return detail
end
