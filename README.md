# WowMoney · 无限拍卖助手

《魔兽世界：无限》（WoW Forever，客户端 1.60.1）的拍卖行行情与套利插件。参考 [咕咕交易所 guguah.com](https://www.guguah.com) 的功能，直接读取 **Auctionator** 已采集的价格库，在游戏内给出低买高卖、制造利润、分解套利、NPC 套利和专业配方收益。

![形态](https://img.shields.io/badge/形态-WoW%20Lua%20插件-ffd100) ![接口](https://img.shields.io/badge/Interface-16001-1eff00) ![数据](https://img.shields.io/badge/客户端-1.60.1.70862-0070dd)

## 交付物

```
WowMoney/                 ← 插件本体（整个文件夹放进 Interface/AddOns）
  WowMoney.toc
  Data.lua                ← 1.60.1 物品 / 配方 / 专业 / 分解表（生成）
  Core.lua
  Auctionator.lua         ← 读取 Auctionator 价格库
  Analysis.lua            ← 六类分析引擎
  Chart.lua
  UI.lua
  Settings.lua
  Commands.lua
  README.md
  LICENSE
dsh-plugin/               ← DSH 内置网页（宿主只读 API + React 页面）
  index.js                ← /wowmoney/api 路由
  lib/lua.js              ← Lua SavedVariables 解析器
  lib/analyze.js          ← 与插件一致的行情/套利算法
  lib/source.js           ← 存档路径探测、读取、mtime 缓存
  client.js               ← 侧边栏入口 + 主面板
  data.js                 ← 从 wuxianwow 数据生成的 Web 数据包
tools/build_data.py       ← 从 wuxianwow.com 数据重新生成 Data.lua
tools/build_web_data.py   ← 生成 dsh-plugin/data.js
tools/make_fixture.py     ← 生成测试用 Auctionator.lua
tools/package.sh          ← 打包 dist/WowMoney-<version>.zip
tests/                    ← Lua 5.1 逻辑 / 数据 / UI 冒烟测试
dist/                     ← 打包输出（插件与 Web bundle 两个 zip）
```

## 快速开始

1. 关闭游戏，把 `WowMoney` 文件夹复制到：
   ```
   <游戏目录>/Interface/AddOns/WowMoney/
   ```
2. 确认已安装 **Auctionator**，并在插件列表启用 `WowMoney`。
3. 启动游戏 → 打开拍卖行 → 用 Auctionator 扫描一次。
4. 游戏内输入 `/wm`（或点小地图金币按钮）。

> 新插件需要完整重启游戏才会被客户端发现；`/reload` 不够。

## 功能

| 标签 | 说明 |
| --- | --- |
| 概览 | 可分析物品、折价/制造/分解/NPC 机会数量，四类 Top 5 |
| 低买高卖 | 现价低于历史中位的物品：折价、单件利润、ROI、日均供应 |
| 制造利润 | 2,337 条可定价配方：材料最低价 vs 成品中位价 × 95%；材料价不全的按同配方均价估算并标 `≈` |
| 分解套利 | 装备现价 vs 分解材料期望值（经典 1–92 装等概率） |
| NPC 套利 | 拍卖行现价低于商人收购价的物品 |
| 专业配方 | 14 个专业汇总 + 按专业筛选明细 |
| 历史行情 | 任意物品 30 天走势（最低价线、最高低价线、供应柱） |

点击条目看右侧详情；详情可跳转 Auctionator 搜索或历史走势。表头排序、搜索过滤、设置阈值、登录提示、小地图按钮、`/wm top`、`/wm diag` 都已内置。

## Web 端（DSH 内置页面）

除游戏内插件外，另提供一个 **DSH 页面**：左侧边栏的 **WowMoney** 入口 → 主面板。数据来自本机 Auctionator 存档，**在宿主里解析/计算，不调用模型，不消耗 token**。

1. 安装本地 bundle：`dsh-plugin`（已装入当前 profile，包名 `@local/wowmoney-web`）。
2. 首次打开页面，填入一次 `Auctionator.lua` 路径（或点探测结果/上传文件）。路径存进浏览器 `localStorage`。
3. 之后每次打开自动读取；宿主每 10 秒检查文件 `mtime/size`，游戏写盘后自动刷新。
4. 页面含概览、低买高卖、制造、分解、NPC、专业配方、历史行情，支持搜索/排序/分页与物品详情抽屉。

存档常见位置：

```
Windows: <游戏目录>\WTF\Account\<账号>\SavedVariables\Auctionator.lua
macOS CrossOver: ~/Library/Application Support/CrossOver/Bottles/<瓶>/drive_c/.../WTF/Account/<账号>/SavedVariables/Auctionator.lua
```

游戏在另一台 Windows 时，把 `Auctionator.lua` 用 iCloud/Syncthing/共享目录同步到本机，再把路径填进页面即可。详见 [dsh-plugin/README.md](dsh-plugin/README.md)。

> 页面只读存档、只接受文件名匹配 `Auctionator*.lua` 的文件；上传只在内存中保留本次会话。

## 数据来源

- **价格**：Auctionator 存档 `AUCTIONATOR_PRICE_DATABASE[realm][itemID]`，字段 `m`（最近最低价）、`l`/`h`（每日最低/最高低价）、`a`（每日供应）；兼容 `g:<id>:<ilvl>` 键与 `Auctionator.API.v1`。
- **物品/配方/专业**：[无限图鉴 wuxianwow.com](https://wuxianwow.com) 的客户端 1.60.1.70862 数据导出。
- **分解概率**：经典旧世通用概率表（1–92 装等），高装等物品不参与。

利润口径：拍卖行卖出扣 5% 手续费；材料按最低价、成品按中位价；不含押金与时间成本。

## 开发

```sh
python3 tools/build_data.py     # 重新生成 Data.lua（联网）
lua tests/test_data.lua         # 数据完整性
lua tests/test_logic.lua        # 分析引擎
lua tests/test_ui.lua           # UI 冒烟（模拟 WoW API）
lua tests/bench_analysis.lua    # 行情分析性能压测（可选传条目数）
python3 tools/build_web_data.py # 生成 DSH 页面数据
python3 tools/make_fixture.py   # 生成测试用 Auctionator.lua
node tests/web_host_test.mjs    # Web 宿主解析/分析/路由测试
node tests/parity_test.mjs      # Lua / JS 两套实现的统计结果对拍
sh tools/package.sh             # 生成 dist/WowMoney-1.0.0.zip
sh tools/package_web.sh         # 生成 dist/WowMoney-web-1.0.0.zip
```

测试用的 Lua 5.1 可访问 <https://www.lua.org/ftp/lua-5.1.5.tar.gz>，`make macosx` 即可；本机已编译在 `~/.workbuddy/binaries/lua/5.1.5/bin/lua`。`parity_test.mjs` 会自动查找 `LUA` 环境变量、`lua`、以及上面这个路径。

## 已知限制

- 必须有 Auctionator 的扫描数据；「现价」是最近一次扫描的最低价，不是实时挂单。
- 不主动调用 `C_AuctionHouse` 扫描，避免抢 Auctionator 配额与节流。
- 分解为估算；附魔类配方无成品价，不参与制造利润。
- 材料价不全的配方按同配方已知材料均价估算成本，数值前标 `≈`；估算成本通常偏低，利润会偏高，下单前自行核对。
- 首次打开面板需要约 0.2 秒做全量行情计算（2 万条价格库）；之后切标签走缓存，关拍卖行后的重算在后台进行，不阻塞界面。
- 暂不含中立拍卖行跨市场比价；Auctionator 存档按服务器聚合，阵营不互通时会混数据。
- 插件只做决策辅助，不自动买卖。
- Web 页面需要 DSH 能读到 `Auctionator.lua`：同机可直接读；游戏在另一台机器时需先同步文件。
- 页面视觉/交互需在实际 DSH Web 页面验收；本机安装已确认 Slot 注册与宿主 API，未做像素级截图验证。

## 相关

- [WowRP · AI 角色扮演助手](WowRP/README.md) — 无限服的 RP 角色卡、密语/频道记录与本地 AI 回复桥接。

## 许可

代码 MIT；游戏数据与素材版权归 Blizzard Entertainment, Inc.。本插件为玩家自制，与暴雪、网易、咕咕交易所均无隶属关系。
