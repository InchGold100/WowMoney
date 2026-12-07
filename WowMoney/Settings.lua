-- Settings dialog and diagnostics for WowMoney.
local addonName, ns = ...

local WM = ns
local UI = WM.UI

local function FieldLabel(parent, text, y)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  fs:SetPoint("TOPLEFT", 20, y)
  fs:SetWidth(180)
  fs:SetText(text)
  fs:SetJustifyH("LEFT")
  return fs
end

local function FieldBox(parent, y, width)
  local box = CreateFrame("EditBox", nil, parent, WM.BACKDROP)
  box:SetSize(width or 120, 24)
  box:SetPoint("TOPRIGHT", -20, y)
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
  box:SetJustifyH("RIGHT")
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  return box
end

function UI:ShowSettings()
  if not self.settingsFrame then
    local f = CreateFrame("Frame", "WowMoneySettings", UIParent, WM.BACKDROP)
    f:SetSize(440, 420)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = 2,
    })
    f:SetBackdropColor(0.05, 0.05, 0.06, 0.99)
    f:SetBackdropBorderColor(0.45, 0.36, 0.18, 1)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 20, -14)
    title:SetText("|cffffd100WowMoney|r 设置")

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    local fields = {
      { key = "discount", label = "折价阈值（%，低于中位才算机会）", suffix = "%" },
      { key = "minProfit", label = "最低利润（金/件）", gold = true, suffix = "金" },
      { key = "minROI", label = "最低回报率 ROI（%）", suffix = "%" },
      { key = "window", label = "历史窗口（天）", suffix = "天" },
      { key = "minDays", label = "最少历史天数", suffix = "天" },
      { key = "minPrice", label = "忽略低于（金）", gold = true, suffix = "金" },
    }
    f.boxes = {}
    local y = -48
    for _, def in ipairs(fields) do
      FieldLabel(f, def.label, y)
      f.boxes[def.key] = FieldBox(f, y)
      local suffix = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
      suffix:SetPoint("LEFT", f.boxes[def.key], "RIGHT", 6, 0)
      suffix:SetText(def.suffix)
      y = y - 36
    end

    local gear = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    gear:SetPoint("TOPLEFT", 20, y - 4)
    local gearLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    gearLabel:SetPoint("LEFT", gear, "RIGHT", 4, 0)
    gearLabel:SetText("低买高卖包含装备（武器/护甲）")
    f.gear = gear

    local tip = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    tip:SetPoint("TOPLEFT", 20, y - 32)
    local tipLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tipLabel:SetPoint("LEFT", tip, "RIGHT", 4, 0)
    tipLabel:SetText("登录时提示今日机会")
    f.tip = tip

    local note = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 20, 52)
    note:SetWidth(400)
    note:SetText("价格来自 Auctionator 的扫描库；利润已扣 5% 拍卖行手续费。分解为经典区间估算。")
    note:SetJustifyH("LEFT")

    local save = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    save:SetSize(90, 24)
    save:SetPoint("BOTTOMRIGHT", -20, 16)
    save:SetText("保存")
    save:SetScript("OnClick", function() UI:SaveSettings() end)

    local cancel = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    cancel:SetSize(90, 24)
    cancel:SetPoint("RIGHT", save, "LEFT", -8, 0)
    cancel:SetText("取消")
    cancel:SetScript("OnClick", function() f:Hide() end)

    local diag = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    diag:SetSize(90, 24)
    diag:SetPoint("LEFT", 20, 16)
    diag:SetText("诊断")
    diag:SetScript("OnClick", function() UI:PrintDiagnostics() end)

    f:Hide()
    self.settingsFrame = f
  end

  local f = self.settingsFrame
  local s = WM:Settings()
  f.boxes.discount:SetText(tostring(s.discount))
  f.boxes.minProfit:SetText(tostring(s.minProfit / 10000))
  f.boxes.minROI:SetText(tostring(s.minROI))
  f.boxes.window:SetText(tostring(s.window))
  f.boxes.minDays:SetText(tostring(s.minDays))
  f.boxes.minPrice:SetText(tostring(s.minPrice / 10000))
  f.gear:SetChecked(s.includeGear and true or false)
  f.tip:SetChecked(s.loginTip and true or false)
  f:Show()
end

function UI:SaveSettings()
  local f = self.settingsFrame
  if not f then return end
  local s = WM:Settings()

  local function Num(box, default)
    local v = tonumber(box:GetText() or "")
    if not v then return default end
    return v
  end

  s.discount = WM:Clamp(Num(f.boxes.discount, s.discount), 0, 90)
  s.minProfit = math.max(0, math.floor(Num(f.boxes.minProfit, s.minProfit / 10000) * 10000))
  s.minROI = WM:Clamp(Num(f.boxes.minROI, s.minROI), 0, 1000)
  s.window = WM:Clamp(math.floor(Num(f.boxes.window, s.window)), 7, 90)
  s.minDays = WM:Clamp(math.floor(Num(f.boxes.minDays, s.minDays)), 1, 30)
  s.minPrice = math.max(0, math.floor(Num(f.boxes.minPrice, s.minPrice / 10000) * 10000))
  s.includeGear = f.gear:GetChecked() and true or false
  s.loginTip = f.tip:GetChecked() and true or false

  f:Hide()
  WM:Invalidate()
  UI:RequestRefresh(true)
  WM:Print("设置已保存。")
end

function UI:PrintDiagnostics()
  local auc = WM.Auc
  WM:Print("版本 " .. WM.VERSION .. " · 数据 " .. tostring(WM.DATA_VERSION))
  WM:Print("角色：" .. (WM.charName or "?") .. " · 服务器：" .. (WM.realm or "?") .. " · 阵营：" .. (WM.faction or "?"))
  if not auc:IsAvailable() then
    WM:Print("|cffff5555Auctionator 未加载|r：请确认它已安装并在插件列表中启用。")
    return
  end
  local db = auc:GetDB()
  WM:Print("Auctionator " .. (auc:Version() or "?") .. " · 价格条目 " .. tostring(auc:GetItemCount()))
  if not db then
    WM:Print("|cffff5555未找到价格库|r：打开拍卖行并扫描一次。")
    return
  end
  local stats = WM.Analysis:BuildStats(true)
  local count = 0
  local withHistory = 0
  for _, s in pairs(stats) do
    count = count + 1
    if s.days > 0 then withHistory = withHistory + 1 end
  end
  WM:Print(string.format("可分析物品 %d，其中有历史 %d；配方表 %d 条。", count, withHistory, #(WM.RECIPE or {})))
end
