-- Minimal line/quantity chart used by the detail panel and history tab.
local addonName, ns = ...

local WM = ns
local Chart = {}
WM.Chart = Chart

local GOLD = { 1, 0.82, 0.25 }
local DIM = { 0.45, 0.45, 0.48 }
local QTY = { 0.35, 0.55, 0.9 }

local function HideFrom(list, first)
  for i = first, #list do list[i]:Hide() end
end

local function GetTexture(chart, index)
  local tex = chart.pool[index]
  if not tex then
    tex = chart:CreateTexture(nil, "ARTWORK")
    chart.pool[index] = tex
  end
  tex:Show()
  return tex
end

-- rows: { {day=, low=, high=, qty=}, ... } sorted by day ascending
function Chart.Draw(chart, rows, opts)
  opts = opts or {}
  if not chart:IsShown() then
    chart.drawRetries = nil
    return
  end
  local w, h = chart:GetWidth(), chart:GetHeight()
  if not w or w <= 1 or not h or h <= 1 then
    -- The frame was just shown and has no size yet. Retry for a few frames,
    -- then give up: an unconditional re-queue would spin forever whenever the
    -- parent stays at zero size while the chart itself is still "shown".
    local retries = (chart.drawRetries or 0) + 1
    chart.drawRetries = retries
    if retries > 8 then return end
    WM:After(0, function() Chart.Draw(chart, rows, opts) end)
    return
  end
  chart.drawRetries = nil

  local atan2 = math.atan2

  chart.pool = chart.pool or {}
  local idx = 0
  local function nextTex()
    idx = idx + 1
    return GetTexture(chart, idx)
  end

  local n = #rows
  local axisBottom = 14
  local plotH = h - axisBottom - 6
  local plotW = w - 56

  if n == 0 then
    HideFrom(chart.pool, 1)
    if not chart.emptyText then
      chart.emptyText = chart:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
      chart.emptyText:SetPoint("CENTER")
    end
    chart.emptyText:SetText(opts.emptyText or "暂无历史数据")
    chart.emptyText:Show()
    if chart.minLabel then chart.minLabel:Hide() end
    if chart.maxLabel then chart.maxLabel:Hide() end
    if chart.leftLabel then chart.leftLabel:Hide() end
    if chart.rightLabel then chart.rightLabel:Hide() end
    return
  end
  if chart.emptyText then chart.emptyText:Hide() end

  local minPrice, maxPrice = rows[1].low, rows[1].high
  local maxQty = 1
  for i = 1, n do
    local r = rows[i]
    if r.low < minPrice then minPrice = r.low end
    if r.high > maxPrice then maxPrice = r.high end
    if (r.qty or 0) > maxQty then maxQty = r.qty end
  end
  if maxPrice <= minPrice then
    maxPrice = minPrice + math.max(1, minPrice * 0.1)
  end
  local span = maxPrice - minPrice

  local function X(i)
    if n == 1 then return plotW / 2 end
    return ((i - 1) / (n - 1)) * plotW
  end
  local function Y(v)
    return 6 + ((v - minPrice) / span) * plotH
  end

  -- Quantity bars behind the price lines.
  local qtyH = plotH * 0.25
  for i = 1, n do
    local q = rows[i].qty or 0
    if q > 0 then
      local tex = nextTex()
      local bh = (q / maxQty) * qtyH
      tex:SetColorTexture(QTY[1], QTY[2], QTY[3], 0.18)
      tex:SetRotation(0)
      tex:SetSize(math.max(2, plotW / n - 1), math.max(1, bh))
      tex:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", X(i), 6)
    end
  end

  -- Connecting segments (low price line).
  if n >= 2 then
    for i = 1, n - 1 do
      local x1, y1 = X(i), Y(rows[i].low)
      local x2, y2 = X(i + 1), Y(rows[i + 1].low)
      local dx, dy = x2 - x1, y2 - y1
      local len = math.sqrt(dx * dx + dy * dy)
      if len > 0 then
        local tex = nextTex()
        tex:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
        tex:SetSize(len, 1.6)
        tex:SetPoint("CENTER", chart, "BOTTOMLEFT", (x1 + x2) / 2, (y1 + y2) / 2)
        tex:SetRotation(atan2 and atan2(dy, dx) or math.atan(dy / dx))
      end
    end
    -- High line, dim.
    for i = 1, n - 1 do
      local x1, y1 = X(i), Y(rows[i].high)
      local x2, y2 = X(i + 1), Y(rows[i + 1].high)
      local dx, dy = x2 - x1, y2 - y1
      local len = math.sqrt(dx * dx + dy * dy)
      if len > 0 then
        local tex = nextTex()
        tex:SetColorTexture(DIM[1], DIM[2], DIM[3], 0.5)
        tex:SetSize(len, 1)
        tex:SetPoint("CENTER", chart, "BOTTOMLEFT", (x1 + x2) / 2, (y1 + y2) / 2)
        tex:SetRotation(atan2 and atan2(dy, dx) or math.atan(dy / dx))
      end
    end
  end

  -- Points.
  for i = 1, n do
    local tex = nextTex()
    tex:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    tex:SetRotation(0)
    tex:SetSize(3, 3)
    tex:SetPoint("CENTER", chart, "BOTTOMLEFT", X(i), Y(rows[i].low))
  end

  HideFrom(chart.pool, idx + 1)

  -- Axis labels.
  if not chart.minLabel then
    chart.minLabel = chart:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    chart.minLabel:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 2, 1)
    chart.maxLabel = chart:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    chart.maxLabel:SetPoint("TOPLEFT", chart, "TOPLEFT", 2, 1)
    chart.leftLabel = chart:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    chart.leftLabel:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 58, 1)
    chart.rightLabel = chart:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    chart.rightLabel:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", -2, 1)
  end

  chart.minLabel:SetText(WM:MoneyShort(minPrice))
  chart.maxLabel:SetText(WM:MoneyShort(maxPrice))
  chart.leftLabel:SetText(WM:DayLabel(rows[1].day))
  chart.rightLabel:SetText(WM:DayLabel(rows[n].day))
  chart.minLabel:Show(); chart.maxLabel:Show()
  chart.leftLabel:Show(); chart.rightLabel:Show()
end
