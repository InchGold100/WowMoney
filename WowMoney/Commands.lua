-- Slash commands and the minimap launcher.
local addonName, ns = ...

local WM = ns
local UI = WM.UI
local Cmd = {}
WM.Commands = Cmd

local function PrintTop()
  local rows = WM.Analysis:Resale()
  WM:Print(string.format("折价机会 %d 条，前 5：", #rows))
  for i = 1, math.min(5, #rows) do
    local r = rows[i]
    WM:Print(string.format("  %s 现价 %s / 中位 %s，利润 %s（%s）",
      WM:ItemName(r.id), WM:MoneyShort(r.min), WM:MoneyShort(r.med),
      WM:MoneyShort(r.profit), WM:Pct(r.roi)))
  end

  local craft = WM.Analysis:Craft()
  local profitable = 0
  for i = 1, #craft do
    if craft[i].profit > 0 then profitable = profitable + 1 end
  end
  WM:Print(string.format("制造利润配方 %d 条，前 5：", profitable))
  local shown = 0
  for i = 1, #craft do
    local r = craft[i]
    if r.profit > 0 then
      WM:Print(string.format("  %s ← %s，成本 %s，利润 %s（%s）",
        WM:ItemName(r.productID), r.name, WM:MoneyShort(r.cost),
        WM:MoneyShort(r.profit), WM:Pct(r.roi)))
      shown = shown + 1
      if shown >= 5 then break end
    end
  end
end

local function Handle(msg)
  msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, rest = msg:match("^(%S*)%s*(.*)$")

  if cmd == "" or cmd == "show" or cmd == "toggle" or cmd == "ui" then
    UI:Toggle()
  elseif cmd == "top" then
    PrintTop()
  elseif cmd == "refresh" or cmd == "reload" then
    if WM.Auc then WM.Auc:Rebuild() end
    WM:Invalidate()
    UI:RequestRefresh(true)
    WM:Print("已重新读取 Auctionator 行情库。")
  elseif cmd == "diag" or cmd == "debug" then
    UI:PrintDiagnostics()
  elseif cmd == "config" or cmd == "settings" then
    UI:ShowSettings()
  elseif cmd == "reset" then
    local s = WM:Settings()
    s.discount, s.minProfit, s.minROI = 25, 10000, 15
    s.window, s.minDays, s.minPrice = 14, 3, 0
    s.includeGear, s.loginTip = true, true
    WM:Invalidate()
    UI:RequestRefresh(true)
    WM:Print("设置已恢复默认值。")
  elseif cmd == "scan" then
    WM:Print("行情由 Auctionator 采集：打开拍卖行，点 Auctionator 的「扫描」按钮即可；本插件只读取它的价格库。")
  else
    WM:Print("命令：/wm 打开；/wm top 聊天输出机会；/wm diag 诊断；/wm config 设置；/wm refresh 重新读取；/wm reset 恢复默认。")
  end
end

SLASH_WOWMONEY1 = "/wm"
SLASH_WOWMONEY2 = "/wowmoney"
SLASH_WOWMONEY3 = "/wwm"
SlashCmdList["WOWMONEY"] = Handle

---------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------

local MINIMAP_RADIUS = 80

local function UpdateMinimapPosition(btn)
  local angle = WM:Settings().minimapAngle or 220
  local rad = math.rad(angle)
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * MINIMAP_RADIUS, math.sin(rad) * MINIMAP_RADIUS)
end

function Cmd:CreateMinimap()
  if self.button then return end
  local btn = CreateFrame("Button", "WowMoneyMinimapButton", Minimap)
  btn:SetSize(32, 32)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(Minimap:GetFrameLevel() + 5)
  btn:SetMovable(true)

  local icon = btn:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER", 0, 0)
  icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  local border = btn:CreateTexture(nil, "OVERLAY")
  border:SetSize(54, 54)
  border:SetPoint("CENTER")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

  btn:RegisterForDrag("LeftButton")
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  btn:SetScript("OnClick", function(_, mouseButton)
    if mouseButton == "RightButton" then
      UI:ShowSettings()
    else
      UI:Toggle()
    end
  end)

  btn:SetScript("OnEnter", function()
    GameTooltip:SetOwner(btn, "ANCHOR_LEFT")
    GameTooltip:SetText("|cffffd100WowMoney|r 无限拍卖助手")
    local label = select(1, WM.Auc:Status())
    GameTooltip:AddLine("Auctionator：" .. label, 0.9, 0.9, 0.9)
    GameTooltip:AddLine("左键打开面板，右键设置", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  btn:SetScript("OnDragStart", function(self)
    self.dragging = true
    self:SetScript("OnUpdate", function(btn2)
      local mx, my = Minimap:GetCenter()
      local scale = Minimap:GetEffectiveScale()
      local cx, cy = GetCursorPosition()
      cx, cy = cx / scale, cy / scale
      local angle = math.deg(math.atan2(cy - my, cx - mx))
      WM:Settings().minimapAngle = angle
      UpdateMinimapPosition(btn2)
    end)
  end)
  btn:SetScript("OnDragStop", function(self)
    self.dragging = false
    self:SetScript("OnUpdate", nil)
  end)

  UpdateMinimapPosition(btn)
  self.button = btn
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", function()
  WM.Commands:CreateMinimap()
end)
