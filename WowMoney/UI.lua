-- WowMoney UI: main window, navigation, opportunity tables, detail panel.
local addonName, ns = ...

local WM = ns
local UI = {}
WM.UI = UI

local C = {
  gold = { 1, 0.82, 0.25 },
  green = { 0.3, 0.92, 0.42 },
  red = { 0.95, 0.36, 0.32 },
  text = { 0.88, 0.88, 0.85 },
  dim = { 0.55, 0.55, 0.55 },
  panel = { 0.07, 0.07, 0.08, 0.97 },
  header = { 0.15, 0.13, 0.10, 1 },
  border = { 0.30, 0.25, 0.16, 1 },
}

local ROW_H = 24
local TABLE_W = 620
local CONTENT_W = 878
local CONTENT_H = 602

UI.activeTab = "overview"
UI.needsRefresh = false
UI.filters = {
  resale = { search = "", onlyProfit = true, skill = nil },
  craft = { search = "", onlyProfit = true, skill = nil },
  de = { search = "", onlyProfit = true, skill = nil },
  vendor = { search = "", onlyProfit = true, skill = nil },
  profession = { search = "" },
}
UI.data = {}
UI.skillList = nil

local function SetColor(fs, c)
  fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end

local function Panel(parent, r, g, b, a)
  local f = CreateFrame("Frame", nil, parent, WM.BACKDROP)
  f:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
  })
  f:SetBackdropColor(r or C.panel[1], g or C.panel[2], b or C.panel[3], a or C.panel[4])
  f:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 0.8)
  return f
end

local function Text(parent, template, width, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall")
  if width then fs:SetWidth(width) end
  if justify then fs:SetJustifyH(justify) end
  fs:SetWordWrap(false)
  SetColor(fs, C.text)
  return fs
end

local function Button(parent, text, width, height)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width or 90, height or 22)
  b:SetText(text)
  if b.GetFontString then
    local fs = b:GetFontString()
    if fs then fs:SetFontObject("GameFontNormalSmall") end
  end
  return b
end

function UI:ItemText(id, ilvl)
  local d = WM:ItemData(id)
  local _, _, _, hex = GetItemQualityColor(d.q or 1)
  local name = d.name
  if ilvl and ilvl > 0 and (d.cls == 2 or d.cls == 4) then
    name = name .. " |cff808080(" .. ilvl .. ")|r"
  end
  return "|c" .. (hex or "ffffffff") .. name .. "|r"
end

function UI:CompactNumber(n)
  n = math.floor(tonumber(n) or 0)
  if n >= 1000000 then return string.format("%.1fM", n / 1000000) end
  if n >= 10000 then return string.format("%.1fk", n / 1000) end
  return string.format("%d", n)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

function UI:Build()
  if self.frame then return end

  local f = CreateFrame("Frame", "WowMoneyFrame", UIParent, WM.BACKDROP)
  f:SetSize(1060, 680)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetClampedToScreen(true)
  f:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 2,
  })
  f:SetBackdropColor(0.035, 0.035, 0.045, 0.98)
  f:SetBackdropBorderColor(0.45, 0.36, 0.18, 1)

  local pos = WM:Settings().pos
  if type(pos) == "table" and pos.point then
    f:SetPoint(pos.point, UIParent, pos.relative or pos.point, pos.x or 0, pos.y or 0)
  else
    f:SetPoint("CENTER")
  end

  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint(1)
    WM:Settings().pos = { point = point, relative = relativePoint, x = x, y = y }
  end)
  f:SetScript("OnShow", function() self:RequestRefresh(true) end)

  self.frame = f

  -- Header
  local header = CreateFrame("Frame", nil, f)
  header:SetPoint("TOPLEFT", 1, -1)
  header:SetPoint("TOPRIGHT", -1, -1)
  header:SetHeight(56)
  local hbg = header:CreateTexture(nil, "BACKGROUND")
  hbg:SetAllPoints()
  hbg:SetColorTexture(0.10, 0.09, 0.07, 1)

  local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -10)
  title:SetText("|cffffd100WowMoney|r  无限拍卖助手")
  title:SetFontObject("GameFontNormalLarge")

  local subtitle = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
  subtitle:SetText("基于 Auctionator 行情 · 低买高卖 / 制造 / 分解 / NPC / 配方")
  SetColor(subtitle, C.dim)
  self.subtitle = subtitle

  local status = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  status:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -2)
  self.statusText = status

  local close = CreateFrame("Button", nil, header, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  close:SetScript("OnClick", function() f:Hide() end)

  local settingsBtn = Button(header, "设置", 64, 22)
  settingsBtn:SetPoint("RIGHT", close, "LEFT", -6, 0)
  settingsBtn:SetScript("OnClick", function() UI:ShowSettings() end)

  local refreshBtn = Button(header, "刷新", 64, 22)
  refreshBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -6, 0)
  refreshBtn:SetScript("OnClick", function()
    WM:Invalidate()
    UI:RequestRefresh(true)
  end)

  -- Navigation
  local nav = CreateFrame("Frame", nil, f)
  nav:SetPoint("TOPLEFT", 1, -58)
  nav:SetPoint("BOTTOMLEFT", 1, 1)
  nav:SetWidth(158)
  local nbg = nav:CreateTexture(nil, "BACKGROUND")
  nbg:SetAllPoints()
  nbg:SetColorTexture(0.06, 0.06, 0.07, 1)

  self.navButtons = {}
  local items = {
    { key = "overview", label = "概览", desc = "今日机会" },
    { key = "resale", label = "低买高卖", desc = "折价转售" },
    { key = "craft", label = "制造利润", desc = "成本 vs 成品" },
    { key = "de", label = "分解套利", desc = "装备分解" },
    { key = "vendor", label = "NPC 套利", desc = "商人保底" },
    { key = "profession", label = "专业配方", desc = "按专业汇总" },
    { key = "history", label = "历史行情", desc = "走势与供应" },
  }
  self.tabItems = items
  for i, item in ipairs(items) do
    local b = CreateFrame("Button", nil, nav)
    b:SetSize(150, 46)
    b:SetPoint("TOPLEFT", 4, -(i - 1) * 50 - 6)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(1, 1, 1, 0)
    b.accent = b:CreateTexture(nil, "ARTWORK")
    b.accent:SetPoint("TOPLEFT", 0, -4)
    b.accent:SetPoint("BOTTOMLEFT", 0, 4)
    b.accent:SetWidth(3)
    b.accent:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.label:SetPoint("TOPLEFT", 12, -8)
    b.label:SetText(item.label)
    b.desc = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.desc:SetPoint("TOPLEFT", b.label, "BOTTOMLEFT", 0, -3)
    b.desc:SetText(item.desc)
    b:SetScript("OnClick", function() UI:ShowTab(item.key) end)
    b:SetScript("OnEnter", function()
      b.bg:SetColorTexture(1, 1, 1, 0.05)
    end)
    b:SetScript("OnLeave", function()
      if UI.activeTab ~= item.key then b.bg:SetColorTexture(1, 1, 1, 0) end
    end)
    self.navButtons[item.key] = b
  end

  -- Content
  local content = CreateFrame("Frame", nil, f)
  content:SetPoint("TOPLEFT", 159, -58)
  content:SetPoint("BOTTOMRIGHT", -1, 1)
  self.content = content

  self:BuildOverview(content)
  self:BuildTableTab(content, "resale", {
    title = "低买高卖：现价明显低于历史中位的物品",
    sortKey = "profit", sortDesc = true,
    columns = {
      { key = "item", label = "物品", width = 196 },
      { key = "min", label = "现价", width = 70, align = "RIGHT", sort = true, fmt = function(r) return WM:MoneyShort(r.min) end },
      { key = "med", label = "中位", width = 70, align = "RIGHT", sort = true, fmt = function(r) return WM:MoneyShort(r.med) end },
      { key = "discount", label = "折价", width = 52, align = "RIGHT", sort = true, fmt = function(r) return WM:Pct(r.discount) end, color = function() return C.gold end },
      { key = "profit", label = "利润", width = 78, align = "RIGHT", sort = true, fmt = function(r) return WM:MoneyShort(r.profit) end, color = function(r) return r.profit >= 0 and C.green or C.red end },
      { key = "roi", label = "ROI", width = 54, align = "RIGHT", sort = true, fmt = function(r) return WM:Pct(r.roi) end, color = function(r) return r.roi >= 0 and C.green or C.red end },
      { key = "qty", label = "供应", width = 48, align = "RIGHT", sort = true, fmt = function(r) return UI:CompactNumber(r.qty) end },
    },
    emptyText = "暂无折价机会：先打开拍卖行，用 Auctionator 扫描一次。",
  })

  self:BuildTableTab(content, "craft", {
    title = "制造利润：材料成本 vs 成品拍卖行价格（扣 5% 手续费；≈ 为材料价不全的估算）",
    sortKey = "profit", sortDesc = true,
    filterSkill = true,
    columns = {
      { key = "item", label = "成品", width = 220 },
      { key = "cost", label = "成本", width = 72, align = "RIGHT", sort = true, fmt = function(r) return (r.partial and "≈" or "") .. WM:MoneyShort(r.cost) end },
      { key = "net", label = "净售价", width = 72, align = "RIGHT", sort = true, fmt = function(r) return WM:MoneyShort(r.net) end },
      { key = "profit", label = "利润", width = 82, align = "RIGHT", sort = true, fmt = function(r) return (r.partial and "≈" or "") .. WM:MoneyShort(r.profit) end, color = function(r) return r.profit >= 0 and C.green or C.red end },
      { key = "roi", label = "ROI", width = 54, align = "RIGHT", sort = true, fmt = function(r) return WM:Pct(r.roi) end, color = function(r) return r.roi >= 0 and C.green or C.red end },
      { key = "skill", label = "专业", width = 60, align = "LEFT", sort = true, fmt = function(r) local p = WM.PROF[r.skill]; return p and p[1] or "?" end },
    },
    emptyText = "暂无制造利润：需要成品有拍卖行价格，且至少一种材料有价。",
  })

  self:BuildTableTab(content, "de", {
    title = "分解套利：装备现价 vs 分解材料期望价值（经典区间估算）",
    sortKey = "profit", sortDesc = true,
    columns = {
      { key = "item", label = "物品", width = 200 },
      { key = "min", label = "现价", width = 72, align = "RIGHT", sort = true, fmt = function(r) return WM:MoneyShort(r.min) end },
      { key = "ev", label = "分解值", width = 76, align = "RIGHT", sort = true, fmt = function(r) return WM:MoneyShort(r.ev) end, color = function() return C.gold end },
      { key = "profit", label = "利润", width = 82, align = "RIGHT", sort = true, fmt = function(r) return WM:MoneyShort(r.profit) end, color = function(r) return r.profit >= 0 and C.green or C.red end },
      { key = "roi", label = "ROI", width = 54, align = "RIGHT", sort = true, fmt = function(r) return WM:Pct(r.roi) end, color = function(r) return r.roi >= 0 and C.green or C.red end },
      { key = "qty", label = "供应", width = 48, align = "RIGHT", sort = true, fmt = function(r) return UI:CompactNumber(r.qty) end },
    },
    emptyText = "暂无分解套利：需要附魔材料也有拍卖行价格。",
  })

  self:BuildTableTab(content, "vendor", {
    title = "NPC 套利：拍卖行现价低于商人收购价",
    sortKey = "profit", sortDesc = true,
    columns = {
      { key = "item", label = "物品", width = 200 },
      { key = "min", label = "现价", width = 72, align = "RIGHT", sort = true, fmt = function(r) return WM:MoneyShort(r.min) end },
      { key = "vendor", label = "商人价", width = 76, align = "RIGHT", sort = true, fmt = function(r) return WM:MoneyShort(r.vendor) end, color = function() return C.gold end },
      { key = "profit", label = "利润", width = 82, align = "RIGHT", sort = true, fmt = function(r) return WM:MoneyShort(r.profit) end, color = function(r) return r.profit >= 0 and C.green or C.red end },
      { key = "roi", label = "ROI", width = 54, align = "RIGHT", sort = true, fmt = function(r) return WM:Pct(r.roi) end, color = function(r) return r.roi >= 0 and C.green or C.red end },
      { key = "qty", label = "供应", width = 48, align = "RIGHT", sort = true, fmt = function(r) return UI:CompactNumber(r.qty) end },
    },
    emptyText = "暂无 NPC 套利：需要商人收购价高于拍卖行现价的物品。",
  })

  self:BuildProfessionTab(content)
  self:BuildHistoryTab(content)
  self:BuildDetail(content)

  f:SetScript("OnUpdate", function(_, elapsed)
    UI.acc = (UI.acc or 0) + elapsed
    if UI.acc >= 0.3 then
      UI.acc = 0
      if UI.needsRefresh and f:IsShown() then
        UI.needsRefresh = false
        UI:Refresh()
      end
    end
  end)

  self:RefreshSkillButton()
  f:Hide()
  self:ShowTab("overview")
end

function UI:RequestRefresh(immediate)
  self.needsRefresh = true
  if immediate and self.frame and self.frame:IsShown() then
    self.needsRefresh = false
    self:Refresh()
  end
end

function UI:Toggle()
  if not self.frame then self:Build() end
  if self.frame:IsShown() then
    self.frame:Hide()
  else
    self.frame:Show()
  end
end

---------------------------------------------------------------------------
-- Overview tab
---------------------------------------------------------------------------

function UI:BuildOverview(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetAllPoints()
  self.overviewFrame = f

  self.cards = {}
  local cardDefs = {
    { key = "items", label = "可分析物品", hint = "有历史价格" },
    { key = "resale", label = "折价机会", hint = "低于中位" },
    { key = "craft", label = "可赚配方", hint = "利润 > 0" },
    { key = "other", label = "分解 / NPC", hint = "套利条目" },
  }
  local cardW = (CONTENT_W - 30) / 4
  for i, def in ipairs(cardDefs) do
    local card = Panel(f, 0.09, 0.085, 0.07, 1)
    card:SetSize(cardW, 78)
    card:SetPoint("TOPLEFT", (i - 1) * (cardW + 10), 0)
    local value = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    value:SetPoint("TOPLEFT", 12, -10)
    value:SetText("0")
    SetColor(value, C.gold)
    local label = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", value, "BOTTOMLEFT", 0, -2)
    label:SetText(def.label)
    local hint = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPRIGHT", -10, -12)
    hint:SetText(def.hint)
    self.cards[def.key] = { frame = card, value = value, label = label }
  end

  local listDefs = {
    { key = "resale", title = "低买高卖", color = C.gold },
    { key = "craft", title = "制造利润", color = C.green },
    { key = "de", title = "分解套利", color = C.gold },
    { key = "vendor", title = "NPC 套利", color = C.green },
  }
  self.overviewHint = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  self.overviewHint:SetPoint("BOTTOMLEFT", 4, 4)
  self.overviewHint:SetWidth(CONTENT_W - 8)
  self.overviewHint:SetJustifyH("CENTER")
  self.overviewHint:SetText("")
  self.overviewHint:Hide()

  self.overviewLists = {}
  local listW = (CONTENT_W - 10) / 2
  for i, def in ipairs(listDefs) do
    local col = (i - 1) % 2
    local row = math.floor((i - 1) / 2)
    local panel = Panel(f, 0.07, 0.07, 0.08, 1)
    panel:SetSize(listW, 190)
    panel:SetPoint("TOPLEFT", col * (listW + 10), -92 - row * 200)
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -8)
    title:SetText(def.title)
    SetColor(title, def.color)
    local more = Button(panel, "查看全部", 70, 20)
    more:SetPoint("TOPRIGHT", -8, -6)
    more:SetScript("OnClick", function() UI:ShowTab(def.key) end)

    local rows = {}
    for r = 1, 5 do
      local b = CreateFrame("Button", nil, panel)
      b:SetSize(listW - 16, 28)
      b:SetPoint("TOPLEFT", 8, -30 - (r - 1) * 29)
      b.icon = b:CreateTexture(nil, "ARTWORK")
      b.icon:SetSize(18, 18)
      b.icon:SetPoint("LEFT", 2, 0)
      b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
      b.name:SetSize(listW - 190, 18)
      b.name:SetJustifyH("LEFT")
      b.value = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      b.value:SetPoint("RIGHT", -4, 0)
      b.value:SetJustifyH("RIGHT")
      b:SetScript("OnEnter", function() b.bg:SetColorTexture(1, 1, 1, 0.05) end)
      b:SetScript("OnLeave", function() b.bg:SetColorTexture(1, 1, 1, 0) end)
      b.bg = b:CreateTexture(nil, "BACKGROUND")
      b.bg:SetAllPoints()
      b.bg:SetColorTexture(1, 1, 1, 0)
      rows[r] = b
    end
    self.overviewLists[def.key] = { panel = panel, rows = rows, title = title }
  end
end

function UI:RefreshOverview()
  local ov = WM.Analysis:Overview()

  self.cards.items.value:SetText(tostring(ov.withHistory))
  self.cards.resale.value:SetText(tostring(ov.resaleCount))
  self.cards.craft.value:SetText(tostring(ov.profitableCraft))
  self.cards.other.value:SetText(tostring(ov.deCount + ov.vendorCount))

  local sets = {
    resale = ov.topResale,
    craft = ov.topCraft,
    de = ov.topDe,
    vendor = ov.topVendor,
  }
  for key, list in pairs(self.overviewLists) do
    local data = sets[key] or {}
    for i = 1, #list.rows do
      local b = list.rows[i]
      local row = data[i]
      if row then
        b:Show()
        local id = row.id
        local name
        if key == "craft" then
          id = row.productID
          name = WM:ItemName(id) .. " |cff808080← " .. row.name .. "|r"
          b.value:SetText(WM:MoneyShort(row.profit))
          SetColor(b.value, row.profit >= 0 and C.green or C.red)
        elseif key == "de" then
          name = UI:ItemText(id)
          b.value:SetText(WM:MoneyShort(row.profit))
          SetColor(b.value, C.green)
        elseif key == "vendor" then
          name = UI:ItemText(id)
          b.value:SetText(WM:MoneyShort(row.profit))
          SetColor(b.value, C.green)
        else
          name = UI:ItemText(id)
          b.value:SetText(WM:MoneyShort(row.profit))
          SetColor(b.value, C.green)
        end
        b.name:SetText(name)
        b.icon:SetTexture(WM:ItemIcon(id))
        b.itemID = id
        b.category = key
        b:SetScript("OnClick", function()
          local target = key
          UI:ShowTab(target)
          UI:SelectItem(id)
        end)
      else
        b:Hide()
      end
    end
  end

  local hint = self.overviewHint
  if not WM.Auc:IsAvailable() then
    hint:SetText("|cffff5555未检测到 Auctionator|r：安装并启用后，打开拍卖行扫描一次。")
    hint:Show()
  elseif ov.count == 0 then
    hint:SetText("|cffffd100Auctionator 还没有价格数据|r：打开拍卖行扫描一次，再点右上角「刷新」。")
    hint:Show()
  else
    hint:Hide()
  end
end

---------------------------------------------------------------------------
-- Table tabs
---------------------------------------------------------------------------

function UI:CreateTable(parent, opts)
  local t = {
    opts = opts,
    columns = opts.columns,
    all = {},
    view = {},
    sortKey = opts.sortKey,
    sortDesc = opts.sortDesc ~= false,
    pool = {},
    selectedID = nil,
  }

  t.frame = CreateFrame("Frame", nil, parent)
  t.frame:SetPoint("TOPLEFT", 0, -opts.top)
  t.frame:SetSize(TABLE_W, CONTENT_H - opts.top)

  t.header = CreateFrame("Frame", nil, t.frame)
  t.header:SetPoint("TOPLEFT", 0, 0)
  t.header:SetPoint("TOPRIGHT", -24, 0)
  t.header:SetHeight(24)
  local hbg = t.header:CreateTexture(nil, "BACKGROUND")
  hbg:SetAllPoints()
  hbg:SetColorTexture(C.header[1], C.header[2], C.header[3], 1)

  t.headerCells = {}
  local x = 0
  for i, col in ipairs(t.columns) do
    local fs = t.header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("LEFT", t.header, "LEFT", x + 6, 0)
    fs:SetSize(col.width - 10, 20)
    fs:SetJustifyH(col.align == "RIGHT" and "RIGHT" or "LEFT")
    fs:SetText(col.label)
    SetColor(fs, C.dim)
    t.headerCells[col.key] = fs
    if col.sort then
      local b = CreateFrame("Button", nil, t.header)
      b:SetPoint("TOPLEFT", t.header, "TOPLEFT", x, 0)
      b:SetSize(col.width, 24)
      b:SetScript("OnClick", function()
        if t.sortKey == col.key then
          t.sortDesc = not t.sortDesc
        else
          t.sortKey = col.key
          t.sortDesc = true
        end
        t:ApplySort()
        t:RefreshHeader()
        UI:ApplyTabFilter(opts.kind)
      end)
      b:SetScript("OnEnter", function()
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText("点击排序：" .. col.label, 1, 1, 1)
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    t.colX = t.colX or {}
    t.colX[col.key] = x
    x = x + col.width
  end

  t.sf = CreateFrame("ScrollFrame", nil, t.frame, "UIPanelScrollFrameTemplate")
  t.sf:SetPoint("TOPLEFT", 0, -24)
  t.sf:SetPoint("BOTTOMRIGHT", -24, 0)
  t.sf:EnableMouseWheel(true)

  t.child = CreateFrame("Frame", nil, t.sf)
  t.child:SetWidth(TABLE_W - 28)
  t.sf:SetScrollChild(t.child)

  t.sf:SetScript("OnVerticalScroll", function() t:UpdateVisible() end)
  t.sf:SetScript("OnMouseWheel", function(self, delta)
    local maxScroll = math.max(0, #t.view * ROW_H - self:GetHeight())
    local new = WM:Clamp(self:GetVerticalScroll() - delta * ROW_H * 2, 0, maxScroll)
    self:SetVerticalScroll(new)
    t:UpdateVisible()
  end)
  t.sf:SetScript("OnSizeChanged", function() t:UpdateVisible() end)

  local poolSize = math.ceil((CONTENT_H - 120) / ROW_H) + 4
  for i = 1, poolSize do
    local row = CreateFrame("Button", nil, t.child)
    row:SetHeight(ROW_H)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(1, 1, 1, 0.02)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 4, 0)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", 26, 0)
    row.name:SetSize(170, 18)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.cells = {}
    for _, col in ipairs(t.columns) do
      if col.key ~= "item" then
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", t.colX[col.key] + 4, 0)
        fs:SetSize(col.width - 8, 18)
        fs:SetJustifyH(col.align == "RIGHT" and "RIGHT" or "LEFT")
        SetColor(fs, C.text)
        row.cells[col.key] = fs
      end
    end
    row:SetScript("OnClick", function()
      local data = row.data
      if not data then return end
      if opts.kind == "profession" then
        UI.filters.craft.skill = data.skill
        UI:RefreshSkillButton()
        UI:ShowTab("craft")
      else
        UI:SelectItem(data.id)
      end
    end)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta)
      local maxScroll = math.max(0, #t.view * ROW_H - t.sf:GetHeight())
      local new = WM:Clamp(t.sf:GetVerticalScroll() - delta * ROW_H * 2, 0, maxScroll)
      t.sf:SetVerticalScroll(new)
      t:UpdateVisible()
    end)
    row:SetScript("OnEnter", function()
      row.bg:SetColorTexture(1, 1, 1, 0.06)
      if row.data then UI:ShowRowTooltip(row, row.data, opts.kind) end
    end)
    row:SetScript("OnLeave", function()
      if t.selectedID ~= (row.data and row.data.id) then
        row.bg:SetColorTexture(1, 1, 1, 0.02)
      end
      GameTooltip:Hide()
    end)
    t.pool[i] = row
  end

  t.RefreshHeader = function(self)
    for _, col in ipairs(self.columns) do
      local fs = self.headerCells[col.key]
      local label = col.label
      if col.sort and self.sortKey == col.key then
        label = label .. (self.sortDesc and " ↓" or " ↑")
      end
      fs:SetText(label)
    end
  end

  t.Populate = function(self, row, data, index)
    row.data = data
    row.bg:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.035 or 0.02)
    local id = data.id
    if opts.kind == "profession" then
      row.icon:SetTexture(data.icon)
      row.name:SetText(data.name)
    else
      row.icon:SetTexture(WM:ItemIcon(id))
      row.name:SetText(UI:ItemText(id, data.ilvl))
      row.name:SetWidth((self.columns[1].width or 196) - 30)
    end
    row.name:SetJustifyH("LEFT")
    for _, col in ipairs(self.columns) do
      if col.key ~= "item" then
        local fs = row.cells[col.key]
        local value = col.fmt and col.fmt(data) or data[col.key]
        fs:SetText(value ~= nil and tostring(value) or "")
        if col.color then
          SetColor(fs, col.color(data) or C.text)
        else
          SetColor(fs, C.text)
        end
      end
    end
    if t.selectedID and data.id == t.selectedID then
      row.bg:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.12)
    end
  end

  t.UpdateVisible = function(self)
    if not self.view then return end
    local offset = math.max(0, math.floor(self.sf:GetVerticalScroll() / ROW_H + 0.5))
    for i = 1, #self.pool do
      local row = self.pool[i]
      local index = offset + i
      local data = self.view[index]
      if data then
        row:Show()
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.child, "TOPLEFT", 0, -(index - 1) * ROW_H)
        row:SetPoint("TOPRIGHT", self.child, "TOPRIGHT", 0, -(index - 1) * ROW_H)
        self:Populate(row, data, index)
      else
        row:Hide()
      end
    end
  end

  t.SetView = function(self, view)
    self.view = view
    self.child:SetHeight(math.max(1, #view * ROW_H + 2))
    self.sf:SetVerticalScroll(0)
    self:UpdateVisible()
  end

  t.ApplySort = function(self)
    local key = self.sortKey
    if key == "item" then key = "sortName" end
    WM:SortRows(self.view, key, self.sortDesc)
  end

  t.Select = function(self, id)
    self.selectedID = id
    self:UpdateVisible()
  end

  t:ApplySort()
  t:RefreshHeader()
  return t
end

function UI:BuildTableTab(parent, key, opts)
  opts.kind = key
  opts.top = opts.top or 62

  local tab = CreateFrame("Frame", nil, parent)
  tab:SetAllPoints()
  tab:Hide()
  self["tab_" .. key] = tab

  local title = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 0, 0)
  title:SetText(opts.title)
  SetColor(title, C.gold)

  -- Filter bar
  local bar = CreateFrame("Frame", nil, tab)
  bar:SetPoint("TOPLEFT", 0, -22)
  bar:SetSize(TABLE_W, 28)

  local search = CreateFrame("EditBox", nil, bar, WM.BACKDROP)
  search:SetSize(170, 22)
  search:SetPoint("LEFT", 0, 0)
  search:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
  })
  search:SetBackdropColor(0.05, 0.05, 0.06, 1)
  search:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
  search:SetAutoFocus(false)
  search:SetFontObject("ChatFontNormal")
  search:SetTextInsets(6, 6, 0, 0)
  search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  search:SetScript("OnTextChanged", function(self)
    UI.filters[key].search = self:GetText() or ""
    UI:ApplyTabFilter(key)
  end)
  tab.searchBox = search

  local placeholder = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  placeholder:SetPoint("LEFT", search, "LEFT", 7, 0)
  placeholder:SetText("搜索物品 / 配方")
  placeholder:SetAlpha(0.8)
  search:SetScript("OnEditFocusGained", function() placeholder:Hide() end)
  search:SetScript("OnEditFocusLost", function()
    if search:GetText() == "" then placeholder:Show() end
  end)

  local onlyProfit = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
  onlyProfit:SetSize(20, 20)
  onlyProfit:SetPoint("LEFT", search, "RIGHT", 10, 0)
  onlyProfit:SetChecked(UI.filters[key].onlyProfit)
  onlyProfit:SetScript("OnClick", function(self)
    UI.filters[key].onlyProfit = self:GetChecked() and true or false
    UI:ApplyTabFilter(key)
  end)
  tab.onlyProfit = onlyProfit

  local onlyLabel = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  onlyLabel:SetPoint("LEFT", onlyProfit, "RIGHT", 2, 0)
  onlyLabel:SetText("只看正收益")

  if opts.filterSkill then
    local skillBtn = Button(bar, "专业：全部", 118, 22)
    skillBtn:SetPoint("LEFT", onlyLabel, "RIGHT", 14, 0)
    skillBtn:SetScript("OnClick", function() UI:CycleSkill() end)
    tab.skillBtn = skillBtn
    self.skillButton = skillBtn
  end

  local count = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  count:SetPoint("RIGHT", bar, "RIGHT", -24, 0)
  count:SetJustifyH("RIGHT")
  tab.countText = count

  local table = self:CreateTable(tab, {
    kind = key,
    top = 58,
    columns = opts.columns,
    sortKey = opts.sortKey,
    sortDesc = opts.sortDesc,
  })
  self.tables = self.tables or {}
  self.tables[key] = table
  tab.table = table
  tab.emptyText = opts.emptyText

  self["tab_" .. key] = tab
end

function UI:CycleSkill()
  if not self.skillList then
    self.skillList = {}
    for skill in pairs(WM.PROF) do self.skillList[#self.skillList + 1] = skill end
    table.sort(self.skillList)
  end
  local filter = UI.filters.craft
  local idx = 0
  if filter.skill then
    for i, skill in ipairs(self.skillList) do
      if skill == filter.skill then idx = i; break end
    end
  end
  idx = idx + 1
  if idx > #self.skillList then idx = nil end
  filter.skill = idx and self.skillList[idx] or nil
  self:RefreshSkillButton()
  if UI.activeTab == "craft" then UI:RefreshTable("craft") end
end

function UI:RefreshSkillButton()
  if not self.skillButton then return end
  local skill = UI.filters.craft.skill
  local name = "全部"
  if skill and WM.PROF[skill] then name = WM.PROF[skill][1] end
  self.skillButton:SetText("专业：" .. name)
end

function UI:ApplyTabFilter(key)
  local t = self.tables and self.tables[key]
  if not t then return end
  local filter = UI.filters[key]
  local rows = self.data[key] or {}
  local out = {}

  for i = 1, #rows do
    local row = rows[i]
    local ok = true
    if filter.onlyProfit and key ~= "profession" and (row.profit or 0) <= 0 then
      ok = false
    end
    if ok and key == "craft" and filter.skill and row.skill ~= filter.skill then
      ok = false
    end
    if ok and filter.search ~= "" then
      local name
      if key == "profession" then
        name = row.name
      elseif key == "craft" then
        name = WM:ItemName(row.productID) .. " " .. (row.name or "")
      else
        name = WM:ItemName(row.id)
      end
      if not WM:SearchMatch(name, filter.search) and not WM:SearchMatch(row.id, filter.search) then
        ok = false
      end
    end
    if ok then out[#out + 1] = row end
  end

  local sortKey = t.sortKey == "item" and "sortName" or t.sortKey
  WM:SortRows(out, sortKey, t.sortDesc)
  t:SetView(out)

  if t.frame and self["tab_" .. key] and self["tab_" .. key].countText then
    local txt = string.format("%d 条", #out)
    self["tab_" .. key].countText:SetText(txt)
  end

  local tab = self["tab_" .. key]
  if tab and tab.emptyText then
    if #out == 0 then
      if not tab.emptyLabel then
        tab.emptyLabel = tab:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        tab.emptyLabel:SetPoint("TOP", tab.table.frame, "TOP", 0, -80)
        tab.emptyLabel:SetWidth(360)
        tab.emptyLabel:SetJustifyH("CENTER")
      end
      tab.emptyLabel:SetText(tab.emptyText)
      tab.emptyLabel:Show()
    elseif tab.emptyLabel then
      tab.emptyLabel:Hide()
    end
  end
end

function UI:Decorate(rows, kind)
  for i = 1, #rows do
    local row = rows[i]
    if kind == "craft" then
      -- Keep the recipe id: row.id is re-pointed at the product so the detail
      -- panel opens the crafted item, but callers still need the recipe.
      row.craftId = row.id
      row.sortName = WM:ItemName(row.productID) .. "|" .. (row.name or "")
      row.id = row.productID
    else
      row.sortName = WM:ItemName(row.id)
    end
  end
end

function UI:RefreshTable(key)
  local rows
  if key == "resale" then
    rows = WM.Analysis:Resale()
  elseif key == "craft" then
    rows = WM.Analysis:Craft()
  elseif key == "de" then
    rows = WM.Analysis:Disenchant()
  elseif key == "vendor" then
    rows = WM.Analysis:Vendor()
  else
    rows = {}
  end
  self.data[key] = rows
  self:Decorate(rows, key)
  self:ApplyTabFilter(key)
end

---------------------------------------------------------------------------
-- Profession tab
---------------------------------------------------------------------------

function UI:BuildProfessionTab(parent)
  local tab = CreateFrame("Frame", nil, parent)
  tab:SetAllPoints()
  tab:Hide()
  self.tab_profession = tab

  local title = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 0, 0)
  title:SetText("专业配方收益：按专业汇总可赚配方（点击专业查看配方明细）")
  SetColor(title, C.gold)

  local table = self:CreateTable(tab, {
    kind = "profession",
    top = 34,
    columns = {
      { key = "item", label = "专业", width = 150 },
      { key = "recipes", label = "可定价", width = 60, align = "RIGHT", sort = true, fmt = function(r) return tostring(r.recipes) end },
      { key = "profitable", label = "可赚", width = 60, align = "RIGHT", sort = true, fmt = function(r) return tostring(r.profitable) end, color = function(r) return r.profitable > 0 and C.green or C.text end },
      { key = "totalProfit", label = "合计利润", width = 100, align = "RIGHT", sort = true, fmt = function(r) return WM:MoneyShort(r.totalProfit) end, color = function(r) return r.totalProfit > 0 and C.green or C.red end },
      { key = "best", label = "最佳配方", width = 190, align = "LEFT", sort = false, fmt = function(r) return r.best and (WM:ItemName(r.best.productID) .. " " .. WM:MoneyShort(r.best.profit)) or "—" end },
    },
    sortKey = "totalProfit",
    sortDesc = true,
  })
  self.tables.profession = table
  tab.table = table

  local hint = tab:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("BOTTOMLEFT", 0, 0)
  hint:SetText("利润按拍卖行中位价扣 5% 手续费；材料成本按最低价；附魔配方无成品，不计入。")
end

function UI:RefreshProfession()
  local rows = WM.Analysis:Professions()
  for i = 1, #rows do
    rows[i].sortName = rows[i].name
  end
  self.data.profession = rows
  local filter = UI.filters.profession
  local out = {}
  for i = 1, #rows do
    if filter.search == "" or WM:SearchMatch(rows[i].name, filter.search) then
      out[#out + 1] = rows[i]
    end
  end
  WM:SortRows(out, "totalProfit", true)
  self.tables.profession:SetView(out)
end

---------------------------------------------------------------------------
-- History tab
---------------------------------------------------------------------------

function UI:BuildHistoryTab(parent)
  local tab = CreateFrame("Frame", nil, parent)
  tab:SetAllPoints()
  tab:Hide()
  self.tab_history = tab

  local title = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 0, 0)
  title:SetText("历史行情：每日最低价 / 最高低价 / 供应量")
  SetColor(title, C.gold)

  local box = CreateFrame("EditBox", nil, tab, WM.BACKDROP)
  box:SetSize(260, 24)
  box:SetPoint("TOPLEFT", 0, -26)
  box:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
  })
  box:SetBackdropColor(0.05, 0.05, 0.06, 1)
  box:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
  box:SetFontObject("ChatFontNormal")
  box:SetTextInsets(6, 6, 0, 0)
  box:SetAutoFocus(false)
  box:SetScript("OnEnterPressed", function(self)
    UI:HistorySearch(self:GetText())
    self:ClearFocus()
  end)
  box:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    UI:ShowHistory(UI.selectedID)
  end)
  tab.searchBox = box

  local placeholder = tab:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  placeholder:SetPoint("LEFT", box, "LEFT", 7, 0)
  placeholder:SetText("输入物品名或物品 ID，回车")
  box:SetScript("OnEditFocusGained", function() placeholder:Hide() end)
  box:SetScript("OnEditFocusLost", function()
    if box:GetText() == "" then placeholder:Show() end
  end)

  local searchBtn = Button(tab, "查询", 60, 22)
  searchBtn:SetPoint("LEFT", box, "RIGHT", 8, 0)
  searchBtn:SetScript("OnClick", function() UI:HistorySearch(box:GetText()) end)

  local itemPanel = Panel(tab, 0.07, 0.07, 0.08, 1)
  itemPanel:SetPoint("TOPLEFT", 0, -58)
  itemPanel:SetSize(CONTENT_W - 10, 116)

  tab.itemIcon = itemPanel:CreateTexture(nil, "ARTWORK")
  tab.itemIcon:SetSize(44, 44)
  tab.itemIcon:SetPoint("TOPLEFT", 12, -12)

  tab.itemName = itemPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  tab.itemName:SetPoint("TOPLEFT", 66, -12)
  tab.itemName:SetWidth(420)
  tab.itemName:SetWordWrap(false)

  tab.itemSub = itemPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  tab.itemSub:SetPoint("TOPLEFT", 66, -38)
  tab.itemSub:SetText("")

  tab.statLine = itemPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  tab.statLine:SetPoint("TOPLEFT", 66, -58)
  tab.statLine:SetWidth(CONTENT_W - 120)
  tab.statLine:SetText("")
  SetColor(tab.statLine, C.text)

  tab.itemHint = itemPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  tab.itemHint:SetPoint("TOPRIGHT", -12, -40)
  tab.itemHint:SetText("")
  tab.itemHint:SetJustifyH("RIGHT")

  tab.chart = CreateFrame("Frame", nil, tab, WM.BACKDROP)
  tab.chart:SetPoint("TOPLEFT", 0, -186)
  tab.chart:SetSize(560, 230)
  tab.chart:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
  })
  tab.chart:SetBackdropColor(0.04, 0.04, 0.05, 1)
  tab.chart:SetBackdropBorderColor(0.22, 0.2, 0.16, 1)

  tab.dailyTitle = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  tab.dailyTitle:SetPoint("TOPLEFT", tab.chart, "TOPRIGHT", 16, 4)
  tab.dailyTitle:SetText("每日数据")
  SetColor(tab.dailyTitle, C.dim)

  tab.daily = {}
  for i = 1, 16 do
    local fs = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", tab.chart, "TOPRIGHT", 16, -14 - (i - 1) * 15)
    fs:SetWidth(240)
    fs:SetJustifyH("LEFT")
    fs:SetText("")
    tab.daily[i] = fs
  end

  self.historyID = nil
  self.historyTab = tab
end

function UI:HistorySearch(text)
  text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return end
  local id = tonumber(text)
  if id and WM.ITEM[id] then
    self:ShowHistory(id)
    return
  end
  local stats = WM.Analysis:BuildStats()
  local found
  for itemID in pairs(stats) do
    local name = WM:ItemName(itemID)
    if WM:SearchMatch(name, text) then
      found = itemID
      break
    end
  end
  if found then
    self:ShowHistory(found)
  else
    WM:Print("没有找到有行情的物品：" .. text)
  end
end

function UI:ShowHistory(id)
  if not self.historyTab then return end
  if not id then id = self.selectedID end
  if id then
    self.historyID = id
    self.historyTab.searchBox:SetText("")
  end
  self:RefreshHistory()
end

function UI:RefreshHistory()
  local tab = self.historyTab
  if not tab then return end
  local id = self.historyID or self.selectedID
  if not id then
    local rows = WM.Analysis:Resale()
    if rows[1] then id = rows[1].id end
  end
  self.historyID = id
  if not id then
    tab.itemName:SetText("|cff808080输入物品名或 ID 查询走势|r")
    tab.itemSub:SetText("")
    tab.statLine:SetText("")
    tab.itemHint:SetText("")
    tab.itemIcon:SetTexture(134400)
    tab.chart.pool = tab.chart.pool or {}
    for i = 1, #tab.chart.pool do tab.chart.pool[i]:Hide() end
    for i = 1, #tab.daily do tab.daily[i]:SetText("") end
    return
  end

  local d = WM:ItemData(id)
  local s = WM.Analysis:GetStats(id)
  tab.itemIcon:SetTexture(d.icon)
  tab.itemName:SetText(UI:ItemText(id))
  local vendorSell = WM:ItemVendorSell(id)
  tab.itemSub:SetText(string.format("%s · 物品等级 %d · 商人价 %s",
    WM.CLASS_NAME[d.cls or 0] or "其他", d.ilvl or 0, vendorSell > 0 and WM:MoneyShort(vendorSell) or "—"))

  if not s then
    tab.statLine:SetText("|cffff5555没有 Auctionator 行情数据|r")
    tab.itemHint:SetText("打开拍卖行并扫描一次")
    for i = 1, #tab.daily do tab.daily[i]:SetText("") end
    WM.Chart.Draw(tab.chart, {}, { emptyText = "暂无数据" })
    return
  end

  tab.statLine:SetText(string.format(
    "现价 %s   |   中位 %s   |   区间 %s - %s   |   日均供应 %s   |   趋势 %s   |   历史 %d 天",
    WM:MoneyShort(s.min), WM:MoneyShort(s.med),
    WM:MoneyShort(s.low), WM:MoneyShort(s.high),
    UI:CompactNumber(s.qty),
    (s.trend >= 0 and "|cff33dd55+" or "|cffdd5544") .. WM:Pct(s.trend) .. "|r",
    s.days))
  tab.itemHint:SetText(s.lastDay and ("最后数据：" .. WM:DayLabel(s.lastDay)) or "")

  local rows = WM.Analysis:History(id, 30)
  WM.Chart.Draw(tab.chart, rows, { emptyText = "暂无历史数据" })

  for i = 1, #tab.daily do
    local r = rows[#rows - (i - 1)]
    if r then
      tab.daily[i]:SetText(string.format("%s   %s   %s   %s",
        WM:DayLabel(r.day), WM:MoneyShort(r.low), WM:MoneyShort(r.high), UI:CompactNumber(r.qty)))
      SetColor(tab.daily[i], C.dim)
    else
      tab.daily[i]:SetText("")
    end
  end
end

---------------------------------------------------------------------------
-- Detail panel
---------------------------------------------------------------------------

function UI:BuildDetail(parent)
  local f = Panel(parent, 0.07, 0.07, 0.08, 1)
  f:SetSize(248, CONTENT_H)
  f:SetPoint("TOPRIGHT", 0, 0)
  self.detailPanel = f

  local icon = f:CreateTexture(nil, "ARTWORK")
  icon:SetSize(40, 40)
  icon:SetPoint("TOPLEFT", 12, -12)
  f.icon = icon

  local name = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  name:SetPoint("TOPLEFT", 60, -12)
  name:SetWidth(176)
  name:SetWordWrap(true)
  f.name = name

  local sub = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  sub:SetPoint("TOPLEFT", 60, -48)
  sub:SetWidth(176)
  sub:SetWordWrap(true)
  f.sub = sub

  f.stats = {}
  for i = 1, 8 do
    local label = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    label:SetPoint("TOPLEFT", 12, -70 - (i - 1) * 18)
    label:SetText("")
    local value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("TOPRIGHT", -12, -70 - (i - 1) * 18)
    value:SetJustifyH("RIGHT")
    value:SetText("")
    f.stats[i] = { label = label, value = value }
  end

  local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", 12, -224)
  hint:SetWidth(224)
  hint:SetText("点击左侧条目查看详情；利润已扣 5% 拍卖行手续费。")
  f.hint = hint

  local chart = CreateFrame("Frame", nil, f, WM.BACKDROP)
  chart:SetPoint("TOPLEFT", 12, -306)
  chart:SetSize(224, 96)
  chart:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
  })
  chart:SetBackdropColor(0.03, 0.03, 0.04, 1)
  chart:SetBackdropBorderColor(0.2, 0.18, 0.14, 1)
  f.chart = chart

  local search = Button(f, "拍卖行搜索", 104, 24)
  search:SetPoint("BOTTOMLEFT", 12, 44)
  search:SetScript("OnClick", function()
    local id = UI.selectedID
    if not id then return end
    if WM.Auc:Search(WM:ItemName(id)) then
      WM:Print("已在 Auctionator 中发起搜索：" .. WM:ItemName(id))
    else
      WM:Print("无法搜索：请先打开拍卖行，并确认 Auctionator 已启用。")
    end
  end)

  local history = Button(f, "查看走势", 104, 24)
  history:SetPoint("BOTTOMRIGHT", -12, 44)
  history:SetScript("OnClick", function()
    if UI.selectedID then
      UI:ShowTab("history")
      UI:ShowHistory(UI.selectedID)
    end
  end)

  f:SetShown(false)
end

function UI:SelectItem(id)
  self.selectedID = id
  if self.tables then
    for _, t in pairs(self.tables) do t:Select(id) end
  end
  if self.activeTab == "resale" or self.activeTab == "craft" or self.activeTab == "de" or self.activeTab == "vendor" then
    self:UpdateDetail(id)
  end
end

function UI:UpdateDetail(id)
  local f = self.detailPanel
  if not f then return end
  if not id then
    f:Hide()
    return
  end

  local d = WM:ItemData(id)
  local s = WM.Analysis:GetStats(id)
  f:Show()
  f.icon:SetTexture(d.icon)
  f.name:SetText(UI:ItemText(id))
  f.sub:SetText(string.format("%s · 装等 %d", WM.CLASS_NAME[d.cls or 0] or "其他", d.ilvl or 0))

  local lines = {}
  if s then
    lines[#lines + 1] = { "现价", WM:MoneyShort(s.min), C.gold }
    lines[#lines + 1] = { "中位价", WM:MoneyShort(s.med), C.text }
    lines[#lines + 1] = { "区间", WM:MoneyShort(s.low) .. " - " .. WM:MoneyShort(s.high), C.text }
    lines[#lines + 1] = { "折价", WM:Pct(s.discount), s.discount > 0 and C.green or C.red }
    lines[#lines + 1] = { "日均供应", UI:CompactNumber(s.qty), C.text }
    lines[#lines + 1] = { "趋势", WM:Pct(s.trend), s.trend >= 0 and C.green or C.red }
    lines[#lines + 1] = { "历史天数", tostring(s.days), C.dim }
    local vendorSell = WM:ItemVendorSell(id)
    lines[#lines + 1] = { "商人价", vendorSell > 0 and WM:MoneyShort(vendorSell) or "—", C.dim }
  else
    lines[#lines + 1] = { "行情", "无数据", C.red }
  end

  for i = 1, 8 do
    local line = lines[i]
    local row = f.stats[i]
    if line then
      row.label:SetText(line[1])
      row.value:SetText(line[2])
      SetColor(row.value, line[3])
      row.label:Show(); row.value:Show()
    else
      row.label:SetText(""); row.value:SetText("")
    end
  end

  local detail = WM.Analysis:Detail(id)
  local extra = {}
  if detail then
    if detail.resale and detail.resale.profit > 0 then
      extra[#extra + 1] = string.format("转售利润 %s（%s）", WM:MoneyShort(detail.resale.profit), WM:Pct(detail.resale.roi))
    end
    if detail.vendor and detail.vendor.profit > 0 then
      extra[#extra + 1] = string.format("卖店利润 %s", WM:MoneyShort(detail.vendor.profit))
    end
    if detail.de and detail.de.profit > 0 then
      extra[#extra + 1] = string.format("分解利润 %s", WM:MoneyShort(detail.de.profit))
    end
    if detail.craftCost then
      extra[#extra + 1] = string.format("制造成本 %s，利润 %s", WM:MoneyShort(detail.craftCost), WM:MoneyShort(detail.craftProfit))
    end
  end
  if #extra > 0 then
    f.hint:SetText(table.concat(extra, "\n"))
  else
    f.hint:SetText("暂无套利空间。")
  end

  local rows = WM.Analysis:History(id, 30)
  WM.Chart.Draw(f.chart, rows, { emptyText = "暂无走势" })
end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------

function UI:ShowRowTooltip(owner, row, kind)
  local id = row.id
  if kind == "profession" then
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.name .. " · 配方 " .. row.recipes .. " 条", 1, 1, 1)
    GameTooltip:AddLine(string.format("可赚配方：%d 条", row.profitable), 0.3, 0.9, 0.4)
    GameTooltip:AddLine(string.format("合计利润：%s", WM:MoneyShort(row.totalProfit)), 0.3, 0.9, 0.4)
    GameTooltip:Show()
    return
  end
  if kind == "craft" then id = row.productID end
  if not id then return end

  local s = WM.Analysis:GetStats(id)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(UI:ItemText(id), 1, 1, 1, true)

  if kind == "craft" then
    GameTooltip:AddLine("配方：" .. (row.name or "?"), 0.8, 0.8, 0.8)
    GameTooltip:AddLine("材料成本：" .. WM:MoneyShort(row.cost), 1, 0.82, 0.25)
    GameTooltip:AddLine("拍卖行净售价：" .. WM:MoneyShort(row.net), 1, 0.82, 0.25)
    GameTooltip:AddLine("利润：" .. WM:MoneyShort(row.profit) .. "（" .. WM:Pct(row.roi) .. "）", row.profit >= 0 and 0.3 or 0.9, row.profit >= 0 and 0.9 or 0.3, row.profit >= 0 and 0.4 or 0.3)
    if row.vendorProfit then
      GameTooltip:AddLine("直接卖店利润：" .. WM:MoneyShort(row.vendorProfit), 0.75, 0.75, 0.75)
    end
  elseif kind == "de" then
    GameTooltip:AddLine("分解期望：" .. WM:MoneyShort(row.ev), 1, 0.82, 0.25)
    GameTooltip:AddLine("利润：" .. WM:MoneyShort(row.profit) .. "（" .. WM:Pct(row.roi) .. "）", 0.3, 0.9, 0.4)
    GameTooltip:AddLine("分解有随机性，期望值按经典概率估算。", 0.6, 0.6, 0.6)
  elseif kind == "vendor" then
    GameTooltip:AddLine("商人收购：" .. WM:MoneyShort(row.vendor), 1, 0.82, 0.25)
    GameTooltip:AddLine("利润：" .. WM:MoneyShort(row.profit) .. "（" .. WM:Pct(row.roi) .. "）", 0.3, 0.9, 0.4)
  end

  if s then
    GameTooltip:AddLine(string.format("现价 %s · 中位 %s · 折价 %s",
      WM:MoneyShort(s.min), WM:MoneyShort(s.med), WM:Pct(s.discount)), 0.8, 0.8, 0.8)
  end
  GameTooltip:AddLine("点击查看详情", 0.5, 0.5, 0.5)
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Tab switching & refresh
---------------------------------------------------------------------------

function UI:ShowTab(key)
  if not self.frame then return end
  self.activeTab = key
  local frames = {
    overview = self.overviewFrame,
    resale = self.tab_resale,
    craft = self.tab_craft,
    de = self.tab_de,
    vendor = self.tab_vendor,
    profession = self.tab_profession,
    history = self.tab_history,
  }
  for _, f in pairs(frames) do
    if f then f:Hide() end
  end
  local target = frames[key]
  if target then target:Show() end

  for tabKey, b in pairs(self.navButtons) do
    local active = tabKey == key
    b.bg:SetColorTexture(1, 1, 1, active and 0.07 or 0)
    b.accent:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], active and 1 or 0)
    SetColor(b.label, active and C.gold or C.text)
  end

  if key == "overview" or key == "profession" or key == "history" then
    self.detailPanel:Hide()
  else
    self.detailPanel:Show()
    if self.selectedID then self:UpdateDetail(self.selectedID) end
  end

  self:Refresh()
end

function UI:Refresh()
  if not self.frame or not self.frame:IsShown() then return end

  local label, hint = WM.Auc:Status()
  if WM.Auc:IsAvailable() then
    self.statusText:SetText("|cff55dd55数据源：Auctionator " .. label .. "|r")
  else
    self.statusText:SetText("|cffff5555" .. label .. "|r")
  end

  local key = self.activeTab
  if key == "overview" then
    self:RefreshOverview()
  elseif key == "resale" or key == "craft" or key == "de" or key == "vendor" then
    self:RefreshTable(key)
  elseif key == "profession" then
    self:RefreshProfession()
  elseif key == "history" then
    self:RefreshHistory()
  end
end

function UI:LoginTip()
  if not WM.Auc:IsAvailable() then
    WM:Print("未检测到 Auctionator。安装并扫描一次拍卖行后，输入 |cffffd100/wm|r 开始分析。")
    return
  end
  if not WM.Auc:GetDB() then
    WM:Print("Auctionator 还没有价格数据。打开拍卖行扫描一次后再输入 |cffffd100/wm|r。")
    return
  end
  local ov = WM.Analysis:Overview()
  if ov.resaleCount + ov.profitableCraft + ov.deCount + ov.vendorCount == 0 then
    WM:Print("暂无套利机会。行情更新后输入 |cffffd100/wm|r 再看。")
  else
    WM:Print(string.format("今日机会：折价 %d · 制造 %d · 分解 %d · NPC %d。输入 |cffffd100/wm|r 查看。",
      ov.resaleCount, ov.profitableCraft, ov.deCount, ov.vendorCount))
  end
end
