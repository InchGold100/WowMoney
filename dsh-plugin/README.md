# WowMoney Web（DSH 内置页面）

在 DeepSeek Harness 里查看《魔兽世界：无限》Auctionator 行情与套利。**页面只读本机存档、在宿主里计算，不调用模型，不消耗 token。**

## 打开

- 安装后，左侧边栏出现 **WowMoney** 金币图标，点击进入主面板。
- 主面板 key：`wowmoney`；侧边栏 id：`wowmoney`。
- 页面数据来自本插件宿主注册的只读接口：`GET /wowmoney/api/status|data|item|find|detect`，`POST /wowmoney/api/refresh|upload`。

## 配置一次，自动读取

1. 首次打开显示「连接 Auctionator 存档」。
2. 填一次 `Auctionator.lua` 的完整路径（或点探测结果/上传文件），路径存进浏览器 `localStorage`。
3. 之后每次打开页面自动读取；宿主每 10 秒检查文件 mtime/size，游戏退出/重载写盘后自动刷新，无需再次操作。

常见路径：

```
Windows: <游戏目录>\WTF\Account\<账号>\SavedVariables\Auctionator.lua
macOS CrossOver: ~/Library/Application Support/CrossOver/Bottles/<瓶>/drive_c/.../WTF/Account/<账号>/SavedVariables/Auctionator.lua
```

游戏在另一台 Windows 上时，用 iCloud/Syncthing/共享目录把 `Auctionator.lua` 同步到本机，再把路径填进页面。

## 页面

- 概览：可分析物品、折价、可赚配方、分解/NPC 条目，四类 Top 5。
- 低买高卖 / 制造利润 / 分解套利 / NPC 套利：可搜索、排序、分页的表格。
- 专业配方：按专业汇总；点专业跳到该专业技能筛选后的制造表。
- 历史行情：按名字/ID 搜索，30 天最低/最高低价走势与每日数据。
- 详情抽屉：现价/中位/区间/折价/供应/趋势/商人价，以及转售、分解、卖店、制造成本与利润。

## 实现

- `index.js`：宿主 `apply`，注册 `/wowmoney/api` 路由。
- `lib/lua.js`：Lua 5.1 SavedVariables 字面量解析器（不 eval）。
- `lib/analyze.js`：与插件一致的中位数/转售/制造/分解/NPC/专业算法。
- `lib/source.js`：路径解析、自动探测、`fs` 读取、mtime 缓存、上传会话。
- `client.js`：`window.__ModuleLoader__` 浏览器 bundle，注册 `main` 与 `sidebar.panellist`，React 来自宿主模块表。
- `data.js`：由 `tools/build_web_data.py` 从 wuxianwow 1.60.1.70862 数据生成。

## 测试

```sh
python3 tools/build_web_data.py
python3 tools/make_fixture.py
node tests/web_host_test.mjs   # 解析/分析/路由（可选）
```

无浏览器控制时，验证范围是 JS 语法、manifest、实时 Slot 注册与宿主 API；页面像素级/视觉验证需在实际 DSH 页面中完成。

## 安全与边界

- 只读：不写游戏目录；路径只接受文件名匹配 `Auctionator*.lua` 的文件。
- 上传只在内存中保留本次会话；不落盘。
- 不调用任何模型接口，因此打开/刷新页面不产生 token。
