-- UI smoke test with a permissive WoW widget mock. Lua 5.1:
--   lua tests/test_ui.lua
-- It builds the window, visits every tab, selects an item, opens settings and
-- creates the minimap button. It cannot validate layout, but it catches nil
-- calls and most runtime errors in the UI code.

local FIXED = os.time({ year = 2026, month = 11, day = 11, hour = 12 })
local REAL_TIME = os.time
local REAL_DATE = os.date
time = function(t) if t then return REAL_TIME(t) end return FIXED end
date = REAL_DATE

---------------------------------------------------------------------------
-- Widget mock
---------------------------------------------------------------------------

local WidgetMethods = {}
local WidgetMT = {}

local function Widget(name)
  local w = {
    _w = 100, _h = 100, _shown = true, _text = "", _scripts = {},
    _checked = false, _scroll = 0, _point = { "CENTER", "UIParent", "CENTER", 0, 0 },
  }
  return setmetatable(w, WidgetMT)
end

WidgetMT.__index = function(t, key)
  local fn = WidgetMethods[key]
  if fn then return fn end
  if type(key) == "string" and string.match(key, "^%u") then
    return function() end
  end
  return nil
end

function WidgetMethods:SetSize(w, h) self._w, self._h = w, h end
function WidgetMethods:SetWidth(w) self._w = w end
function WidgetMethods:SetHeight(h) self._h = h end
function WidgetMethods:GetWidth() return self._w end
function WidgetMethods:GetHeight() return self._h end
function WidgetMethods:SetPoint(point, rel, relPoint, x, y)
  if type(rel) == "number" then
    self._point = { point, "UIParent", point, rel, relPoint }
  else
    self._point = { point, rel, relPoint, x or 0, y or 0 }
  end
end
function WidgetMethods:GetPoint() return unpack(self._point) end
function WidgetMethods:SetAllPoints() end
function WidgetMethods:SetShown(v) self._shown = v end
function WidgetMethods:Show() self._shown = true end
function WidgetMethods:Hide() self._shown = false end
function WidgetMethods:IsShown() return self._shown end
function WidgetMethods:SetScript(k, fn) self._scripts[k] = fn end
function WidgetMethods:GetScript(k) return self._scripts[k] end
function WidgetMethods:RegisterEvent() end
function WidgetMethods:UnregisterEvent() end
function WidgetMethods:CreateTexture() return Widget("texture") end
function WidgetMethods:CreateFontString() return Widget("fontstring") end
function WidgetMethods:SetText(text) self._text = text end
function WidgetMethods:GetText() return self._text end
function WidgetMethods:SetTextColor() end
function WidgetMethods:SetJustifyH() end
function WidgetMethods:SetWordWrap() end
function WidgetMethods:SetFontObject() end
function WidgetMethods:GetFontString() return self end
function WidgetMethods:SetFont() end
function WidgetMethods:SetTexture() end
function WidgetMethods:SetColorTexture() end
function WidgetMethods:SetTexCoord() end
function WidgetMethods:SetRotation() end
function WidgetMethods:SetAlpha() end
function WidgetMethods:GetAlpha() return 1 end
function WidgetMethods:SetBackdrop() end
function WidgetMethods:SetBackdropColor() end
function WidgetMethods:SetBackdropBorderColor() end
function WidgetMethods:SetMovable() end
function WidgetMethods:EnableMouse() end
function WidgetMethods:EnableMouseWheel() end
function WidgetMethods:RegisterForDrag() end
function WidgetMethods:RegisterForClicks() end
function WidgetMethods:SetClampedToScreen() end
function WidgetMethods:SetToplevel() end
function WidgetMethods:SetFrameStrata() end
function WidgetMethods:GetFrameLevel() return 1 end
function WidgetMethods:SetFrameLevel() end
function WidgetMethods:GetEffectiveScale() return 1 end
function WidgetMethods:GetCenter() return 0, 0 end
function WidgetMethods:SetScrollChild(child) self._child = child end
function WidgetMethods:GetScrollChild() return self._child end
function WidgetMethods:GetVerticalScroll() return self._scroll end
function WidgetMethods:SetVerticalScroll(v) self._scroll = v end
function WidgetMethods:SetChecked(v) self._checked = v end
function WidgetMethods:GetChecked() return self._checked end
function WidgetMethods:SetAutoFocus() end
function WidgetMethods:SetTextInsets() end
function WidgetMethods:SetHighlightTexture() end
function WidgetMethods:StartMoving() end
function WidgetMethods:StopMovingOrSizing() end
function WidgetMethods:Click() end
function WidgetMethods:SetAlpha() end
function WidgetMethods:SetParent(p) self._parent = p end
function WidgetMethods:GetParent() return self._parent end

CreateFrame = function()
  return Widget("frame")
end

GameTooltip = Widget("tooltip")
UIParent = Widget("uiparent")
Minimap = Widget("minimap")
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) print("[chat] " .. tostring(msg)) end }

C_Timer = { After = function(_, fn) fn() end }
GetRealmName = function() return "测试服" end
UnitName = function() return "Tester" end
UnitFactionGroup = function() return "Alliance" end
GetItemInfo = function() return nil end
GetItemQualityColor = function(q)
  local colors = { [0] = "ff9d9d9d", [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee" }
  return 1, 1, 1, colors[q] or "ffffffff"
end
GetCursorPosition = function() return 0, 0 end
SlashCmdList = {}
C_Item = nil
GetAddOnMetadata = nil

---------------------------------------------------------------------------
-- Load modules and data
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
Load("Chart")
Load("UI")
Load("Settings")
Load("Commands")

local WM = ns
local UI = WM.UI

WM:InitializeDB()
WM.db.settings.minProfit = 0
WM.db.settings.minROI = 0
WM.db.settings.discount = 10
WM.db.settings.minDays = 1
WM.db.settings.window = 14

local D = WM:Day()
AUCTIONATOR_PRICE_DATABASE = {
  __dbversion = 6,
  ["测试服"] = {
    ["2592"] = { m = 300, l = { [D - 3] = 900, [D - 2] = 1000, [D - 1] = 1100 }, h = { [D - 3] = 1200, [D - 2] = 1300, [D - 1] = 1400 }, a = { [D - 3] = 50, [D - 2] = 60, [D - 1] = 70 } },
    ["2302"] = { m = 100000, l = { [D - 3] = 150000, [D - 2] = 150000 }, h = { [D - 2] = 150000 }, a = { [D - 2] = 5 } },
    ["2318"] = { m = 2000, l = { [D - 2] = 2000 }, h = { [D - 2] = 2000 } },
    ["2320"] = { m = 100, l = { [D - 2] = 100 }, h = { [D - 2] = 100 } },
    ["283480"] = { m = 3000, l = { [D - 2] = 4000 }, h = { [D - 2] = 4200 } },
    ["10940"] = { m = 3000, l = { [D - 2] = 3000 }, h = { [D - 2] = 3000 } },
    ["10938"] = { m = 8000, l = { [D - 2] = 8000 }, h = { [D - 2] = 8000 } },
  },
}
Auctionator = {
  API = {
    v1 = {
      GetAuctionPriceByItemID = function() return 1 end,
      RegisterForDBUpdate = function() end,
      MultiSearchExact = function() return true end,
    },
  },
}
AuctionHouseFrame = Widget("ah")

---------------------------------------------------------------------------
-- Exercise the UI
---------------------------------------------------------------------------

local ok, err = xpcall(function()
  UI:Build()
  UI.frame:Show()
  UI:ShowTab("overview")
  for _, key in ipairs({ "resale", "craft", "de", "vendor", "profession", "history" }) do
    UI:ShowTab(key)
    assert(UI.activeTab == key, "tab " .. key)
  end
  UI:ShowTab("resale")
  UI:SelectItem(2592)
  assert(UI.selectedID == 2592, "selected")
  UI:UpdateDetail(2592)
  UI:ShowHistory(2592)
  UI:HistorySearch("2592")
  UI:ShowSettings()
  UI:SaveSettings()
  UI:CycleSkill()
  UI:CycleSkill()
  WM.Commands:CreateMinimap()
  UI:PrintDiagnostics()
  UI:LoginTip()

  -- No Auctionator at all: every tab must still render an empty state.
  Auctionator = nil
  AUCTIONATOR_PRICE_DATABASE = nil
  WM.Auc.db = nil
  WM.Auc.index = nil
  WM.Auc.keyInfo = nil
  for _, key in ipairs({ "overview", "resale", "craft", "de", "vendor", "profession", "history" }) do
    UI:ShowTab(key)
    UI:Refresh()
  end
  UI:UpdateDetail(2592)
  UI:LoginTip()
end, debug.traceback)

if not ok then
  print("FAIL UI smoke test")
  print(err)
  os.exit(1)
end
print("PASS UI smoke test")
