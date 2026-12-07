/* WowMoney web page for DSH.
 * Plain browser bundle: React comes from the host module table; no build step.
 * All data comes from /wowmoney/api (local host filesystem); no model calls.
 */
window.__ModuleLoader__.load({
  id: '@local/wowmoney-web',
  factory(require) {
    const React = require('react');
    const h = React.createElement;
    const { useState, useEffect, useMemo, useRef, useCallback } = React;
    const NS = 'wowmoney';
    const API = '/wowmoney/api';
    const PAGE_SIZE = 80;

    const QUALITY = ['#9d9d9d', '#ffffff', '#1eff00', '#0070dd', '#a335ee', '#ff8000', '#e6cc80', '#00ccff'];

    const zh = {
      nav: 'WowMoney',
      title: 'WowMoney · 无限拍卖行',
      subtitle: '读取 Auctionator 本地存档，离线分析行情与套利',
      footer: '本地解析 Auctionator 存档 · 不调用模型 · 不消耗 token · 数据只在本机',
      refresh: '刷新',
      settings: '设置',
      source: '数据源',
      close: '关闭',
      save: '保存',
      cancel: '取消',
      reset: '恢复默认',
      loading: '读取中…',
      retry: '重试',
      tab: { overview: '概览', resale: '低买高卖', craft: '制造利润', de: '分解套利', vendor: 'NPC 套利', profession: '专业配方', history: '历史行情' },
      card: { items: '可分析物品', deals: '折价机会', craft: '可赚配方', other: '分解 / NPC' },
      hint: { items: '有历史价格', deals: '低于中位', craft: '利润 > 0', other: '套利条目', arb: '套利条目' },
      list: { resale: '低买高卖', craft: '制造利润', de: '分解套利', vendor: 'NPC 套利' },
      col: {
        item: '物品', price: '现价', median: '中位', discount: '折价', profit: '利润', roi: 'ROI', supply: '供应',
        cost: '成本', net: '净售价', skill: '专业', vendor: '商人价', de: '分解值', recipes: '可定价',
        profitable: '可赚', total: '合计利润', best: '最佳配方', product: '成品',
      },
      search: { placeholder: '搜索物品 / 配方', history: '输入物品名或 ID，回车查找', button: '查找', noResult: '没有找到有行情的物品', results: '匹配物品' },
      count: { rows: '条' },
      page: { prev: '上一页', next: '下一页', info: '第 %s / %s 页' },
      empty: {
        resale: '暂无折价机会：需要 Auctionator 扫描数据，且物品现价低于历史中位。',
        craft: '暂无制造利润：材料或成品缺少拍卖行价格。',
        de: '暂无分解套利：需要附魔材料也有价格。',
        vendor: '暂无 NPC 套利：商人收购价高于拍卖行现价的物品。',
        profession: '暂无专业配方数据。',
      },
      status: { realm: '服务器', items: '物品', lastScan: '上次扫描', sourceFile: '文件', upload: '上传', auto: '自动', stale: '数据可能较旧' },
      setup: {
        title: '连接 Auctionator 存档',
        desc: '页面只读取本机的 Auctionator.lua，不会修改游戏文件。配置一次路径后，页面会定时检查文件变化并自动刷新。',
        path: '存档路径',
        pathPlaceholder: '粘贴 Auctionator.lua 的完整路径，或选择探测结果',
        read: '读取这个文件',
        detect: '重新探测',
        detected: '本机探测结果',
        use: '使用',
        upload: '或上传 Auctionator.lua',
        uploadHint: '浏览器无法自动读取游戏目录时，可上传一次；本次会话有效。',
        howto: '存档常见位置',
        win: 'Windows：<游戏目录>\\WTF\\Account\\<账号>\\SavedVariables\\Auctionator.lua（怀旧服在 _classic_era_ 下；无限客户端同级 WTF 目录）。',
        mac: 'macOS CrossOver / Wine：<瓶>/drive_c/<游戏目录>/WTF/Account/<账号>/SavedVariables/Auctionator.lua。',
        note: '如果游戏在另一台 Windows 上，把 Auctionator.lua 同步/拷贝到本机（iCloud、Syncthing、共享目录均可），再把路径填到这里。',
        error: '读取失败',
      },
      settings: {
        title: '分析阈值',
        window: '历史窗口（天）',
        minDays: '最少历史天数',
        discount: '折价阈值（%）',
        minProfit: '最低利润（金）',
        minROI: '最低 ROI（%）',
        minPrice: '忽略低于（金）',
        includeGear: '低买高卖包含装备',
        note: '利润已扣 5% 拍卖行手续费；材料按最低价，成品按中位价。',
      },
      detail: {
        close: '关闭详情', price: '现价', median: '中位', range: '区间', discount: '折价', supply: '日均供应',
        trend: '趋势', days: '历史天数', vendor: '商人价', turn: '转售利润', de: '分解利润', craftCost: '制造成本',
        craftProfit: '制造利润', recipes: '可制造它的配方', noOpportunity: '暂无套利空间', history: '30 天走势',
        loading: '读取物品详情…', noData: '没有该物品的 Auctionator 行情', search: '搜索物品查看走势',
      },
      unit: { gold: '金', silver: '银', copper: '铜', k: 'k', m: 'M' },
      misc: { allSkills: '全部专业', recipe: '配方', unknown: '未知', autoRefresh: '自动刷新', source: '数据源' },
    };

    const en = {
      nav: 'WowMoney',
      title: 'WowMoney · Forever Auction House',
      subtitle: 'Reads your local Auctionator data and analyzes it offline.',
      footer: 'Parsed locally · no model calls · no tokens · data stays on this machine',
      refresh: 'Refresh', settings: 'Settings', source: 'Data source', close: 'Close', save: 'Save', cancel: 'Cancel',
      reset: 'Reset', loading: 'Loading…', retry: 'Retry',
      tab: { overview: 'Overview', resale: 'Resale', craft: 'Crafting', de: 'Disenchant', vendor: 'NPC', profession: 'Professions', history: 'History' },
      card: { items: 'Items', deals: 'Deals', craft: 'Profitable recipes', other: 'DE / NPC' },
      hint: { items: 'with history', deals: 'below median', craft: 'profit > 0', other: 'arbitrage rows', arb: 'arbitrage rows' },
      list: { resale: 'Resale', craft: 'Crafting', de: 'Disenchant', vendor: 'NPC' },
      col: { item: 'Item', price: 'Price', median: 'Median', discount: 'Discount', profit: 'Profit', roi: 'ROI', supply: 'Supply', cost: 'Cost', net: 'Net', skill: 'Profession', vendor: 'Vendor', de: 'DE value', recipes: 'Priced', profitable: 'Profit', total: 'Total', best: 'Best', product: 'Product' },
      search: { placeholder: 'Search item / recipe', history: 'Item name or ID, then Enter', button: 'Find', noResult: 'No priced item found', results: 'Matches' },
      count: { rows: 'rows' },
      page: { prev: 'Prev', next: 'Next', info: 'Page %s / %s' },
      empty: { resale: 'No resale deals yet. Scan with Auctionator first.', craft: 'No crafting profit: missing material or product prices.', de: 'No disenchant arbitrage: enchanting materials need prices too.', vendor: 'No NPC arbitrage: vendor sell price above AH price.', profession: 'No profession data.' },
      status: { realm: 'Realm', items: 'items', lastScan: 'Last scan', sourceFile: 'File', upload: 'Upload', auto: 'Auto', stale: 'data may be stale' },
      setup: {
        title: 'Connect Auctionator SavedVariables',
        desc: 'The page only reads Auctionator.lua; it never modifies game files. Once a path is configured, it checks for changes and refreshes automatically.',
        path: 'SavedVariables path', pathPlaceholder: 'Paste the full path to Auctionator.lua, or pick a detected path',
        read: 'Read this file', detect: 'Detect again', detected: 'Detected on this machine', use: 'Use',
        upload: 'Or upload Auctionator.lua', uploadHint: 'If the browser cannot reach the game folder, upload it once; valid for this session.',
        howto: 'Common locations',
        win: 'Windows: <game>\\WTF\\Account\\<account>\\SavedVariables\\Auctionator.lua (Classic Era under _classic_era_; Forever uses the same WTF layout).',
        mac: 'macOS CrossOver / Wine: <bottle>/drive_c/<game>/WTF/Account/<account>/SavedVariables/Auctionator.lua.',
        note: 'If the game runs on another Windows PC, sync or copy Auctionator.lua to this machine (iCloud, Syncthing, a shared folder) and point the path here.',
        error: 'Could not read',
      },
      settings: { title: 'Analysis thresholds', window: 'History window (days)', minDays: 'Minimum history days', discount: 'Deal discount (%)', minProfit: 'Minimum profit (gold)', minROI: 'Minimum ROI (%)', minPrice: 'Ignore below (gold)', includeGear: 'Include gear in resale', note: 'Profit is after the 5% AH cut; materials at min price, products at median.' },
      detail: { close: 'Close details', price: 'Price', median: 'Median', range: 'Range', discount: 'Discount', supply: 'Supply', trend: 'Trend', days: 'History days', vendor: 'Vendor', turn: 'Resale profit', de: 'DE profit', craftCost: 'Craft cost', craftProfit: 'Craft profit', recipes: 'Recipes that make it', noOpportunity: 'No arbitrage right now', history: '30-day history', loading: 'Loading item…', noData: 'No Auctionator price for this item', search: 'Search an item to see its history' },
      unit: { gold: 'g', silver: 's', copper: 'c', k: 'k', m: 'M' },
      misc: { allSkills: 'All professions', recipe: 'Recipe', unknown: 'Unknown', autoRefresh: 'Auto refresh', source: 'Data source' },
    };

    const CSS = `
      .wm-root { position: relative; display: flex; flex-direction: column; width: 100%; height: 100%; min-height: 420px; overflow: hidden; background: var(--dsw-alias-bg-base); color: var(--dsw-alias-label-primary); font-size: 13px; }
      .wm-root * { box-sizing: border-box; }
      .wm-header { flex: 0 0 auto; display: flex; align-items: flex-start; gap: 16px; padding: 14px 20px 12px; background: var(--dsw-alias-bg-layer-1); border-bottom: 1px solid var(--dsw-alias-border-l1); }
      .wm-title { font-size: 18px; font-weight: 650; line-height: 1.3; }
      .wm-sub { margin-top: 3px; color: var(--dsw-alias-label-secondary); font-size: 12px; }
      .wm-header-right { margin-left: auto; display: flex; align-items: center; gap: 8px; flex-wrap: wrap; justify-content: flex-end; }
      .wm-stat { color: var(--dsw-alias-label-secondary); font-size: 12px; white-space: nowrap; }
      .wm-stat b { color: var(--dsw-alias-label-primary); font-weight: 600; }
      .wm-btn { border: 1px solid var(--dsw-alias-border-l2); background: var(--dsw-alias-bg-layer-2); color: var(--dsw-alias-label-primary); border-radius: 8px; padding: 6px 11px; font: inherit; cursor: pointer; white-space: nowrap; }
      .wm-btn:hover { background: var(--dsw-alias-bg-overlay); }
      .wm-btn.primary { border-color: var(--dsw-alias-brand-primary); color: var(--dsw-alias-brand-primary); }
      .wm-btn:disabled { opacity: .5; cursor: default; }
      .wm-tabs { flex: 0 0 auto; display: flex; gap: 2px; padding: 0 16px; background: var(--dsw-alias-bg-layer-1); border-bottom: 1px solid var(--dsw-alias-border-l1); overflow-x: auto; }
      .wm-tab { border: 0; background: transparent; color: var(--dsw-alias-label-secondary); padding: 11px 12px 9px; font: inherit; cursor: pointer; border-bottom: 2px solid transparent; white-space: nowrap; }
      .wm-tab:hover { color: var(--dsw-alias-label-primary); }
      .wm-tab.active { color: var(--dsw-alias-brand-primary); border-bottom-color: var(--dsw-alias-brand-primary); }
      .wm-tab .wm-badge { margin-left: 6px; padding: 1px 6px; border-radius: 999px; background: var(--dsw-alias-bg-layer-2); color: var(--dsw-alias-label-secondary); font-size: 11px; }
      .wm-main { flex: 1 1 auto; min-height: 0; display: flex; flex-direction: column; padding: 14px 16px 8px; overflow: hidden; }
      .wm-banner { margin-bottom: 10px; padding: 8px 12px; border: 1px solid var(--dsw-alias-state-warn-primary); border-radius: 8px; color: var(--dsw-alias-state-warn-primary); font-size: 12px; }
      .wm-cards { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 10px; }
      .wm-card { padding: 12px 14px; border: 1px solid var(--dsw-alias-border-l1); border-radius: 10px; background: var(--dsw-alias-bg-layer-1); }
      .wm-card .v { font-size: 24px; font-weight: 650; color: var(--dsw-alias-brand-primary); line-height: 1.2; }
      .wm-card .l { margin-top: 4px; font-size: 12px; }
      .wm-card .h { margin-top: 2px; font-size: 11px; color: var(--dsw-alias-label-secondary); }
      .wm-lists { flex: 1 1 auto; min-height: 0; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 10px; margin-top: 12px; overflow: auto; }
      .wm-list { border: 1px solid var(--dsw-alias-border-l1); border-radius: 10px; background: var(--dsw-alias-bg-layer-1); padding: 10px 12px 8px; min-height: 168px; }
      .wm-list-head { display: flex; align-items: center; gap: 8px; margin-bottom: 8px; }
      .wm-list-head .t { font-weight: 600; }
      .wm-mini { display: flex; align-items: center; gap: 8px; padding: 5px 6px; border-radius: 7px; cursor: pointer; }
      .wm-mini:hover { background: var(--dsw-alias-bg-layer-2); }
      .wm-mini .name { flex: 1 1 auto; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
      .wm-mini .sub { color: var(--dsw-alias-label-secondary); font-size: 11px; margin-left: 6px; }
      .wm-mini .value { flex: 0 0 auto; font-variant-numeric: tabular-nums; }
      .wm-empty { color: var(--dsw-alias-label-secondary); padding: 20px 4px; text-align: center; font-size: 12px; }
      .wm-toolbar { flex: 0 0 auto; display: flex; align-items: center; gap: 8px; margin-bottom: 8px; flex-wrap: wrap; }
      .wm-input { border: 1px solid var(--dsw-alias-border-l2); background: var(--dsw-alias-bg-layer-1); color: var(--dsw-alias-label-primary); border-radius: 8px; padding: 6px 10px; font: inherit; min-width: 200px; outline: none; }
      .wm-input:focus { border-color: var(--dsw-alias-brand-primary); }
      .wm-select { border: 1px solid var(--dsw-alias-border-l2); background: var(--dsw-alias-bg-layer-1); color: var(--dsw-alias-label-primary); border-radius: 8px; padding: 6px 8px; font: inherit; }
      .wm-count { margin-left: auto; color: var(--dsw-alias-label-secondary); font-size: 12px; }
      .wm-table { flex: 1 1 auto; min-height: 0; display: flex; flex-direction: column; border: 1px solid var(--dsw-alias-border-l1); border-radius: 10px; overflow: hidden; background: var(--dsw-alias-bg-layer-1); }
      .wm-thead, .wm-tr { display: flex; align-items: center; gap: 8px; padding: 0 10px; }
      .wm-thead { flex: 0 0 auto; height: 34px; background: var(--dsw-alias-bg-layer-2); color: var(--dsw-alias-label-secondary); font-size: 12px; border-bottom: 1px solid var(--dsw-alias-border-l1); }
      .wm-th { cursor: pointer; user-select: none; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
      .wm-th:hover { color: var(--dsw-alias-label-primary); }
      .wm-th .arrow { margin-left: 3px; font-size: 10px; }
      .wm-tbody { flex: 1 1 auto; min-height: 0; overflow: auto; }
      .wm-tr { min-height: 30px; border-bottom: 1px solid color-mix(in srgb, var(--dsw-alias-border-l1) 55%, transparent); cursor: pointer; font-variant-numeric: tabular-nums; }
      .wm-tr:nth-child(even) { background: color-mix(in srgb, var(--dsw-alias-label-primary) 2%, transparent); }
      .wm-tr:hover { background: color-mix(in srgb, var(--dsw-alias-brand-primary) 8%, transparent); }
      .wm-cell { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
      .wm-right { text-align: right; }
      .wm-item-cell { display: flex; align-items: center; gap: 7px; min-width: 0; }
      .wm-item-name { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
      .wm-item-sub { color: var(--dsw-alias-label-secondary); font-size: 11px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
      .wm-avatar { flex: 0 0 auto; display: inline-flex; align-items: center; justify-content: center; border-radius: 6px; font-weight: 650; background: var(--dsw-alias-bg-layer-2); border: 1px solid var(--dsw-alias-border-l2); }
      .wm-pos { color: var(--dsw-alias-state-success-primary); }
      .wm-neg { color: var(--dsw-alias-state-error-primary); }
      .wm-muted { color: var(--dsw-alias-label-secondary); }
      .wm-pager { flex: 0 0 auto; display: flex; align-items: center; justify-content: center; gap: 8px; padding: 7px 0 2px; }
      .wm-drawer-overlay { position: absolute; inset: 0; background: rgba(0,0,0,.28); z-index: 20; }
      .wm-drawer { position: absolute; top: 0; right: 0; bottom: 0; width: 440px; max-width: 92%; z-index: 21; display: flex; flex-direction: column; background: var(--dsw-alias-bg-layer-1); border-left: 1px solid var(--dsw-alias-border-l2); box-shadow: -12px 0 36px rgba(0,0,0,.22); }
      .wm-drawer-head { flex: 0 0 auto; display: flex; align-items: flex-start; gap: 10px; padding: 14px 16px; border-bottom: 1px solid var(--dsw-alias-border-l1); }
      .wm-drawer-body { flex: 1 1 auto; min-height: 0; overflow: auto; padding: 14px 16px 20px; }
      .wm-close { margin-left: auto; border: 0; background: transparent; color: var(--dsw-alias-label-secondary); font-size: 20px; line-height: 1; cursor: pointer; padding: 2px 6px; }
      .wm-close:hover { color: var(--dsw-alias-label-primary); }
      .wm-stat-grid { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 8px; }
      .wm-stat-box { border: 1px solid var(--dsw-alias-border-l1); border-radius: 8px; padding: 8px 10px; background: var(--dsw-alias-bg-base); }
      .wm-stat-box .k { font-size: 11px; color: var(--dsw-alias-label-secondary); }
      .wm-stat-box .v { margin-top: 2px; font-size: 14px; font-weight: 600; font-variant-numeric: tabular-nums; }
      .wm-chips { display: flex; flex-wrap: wrap; gap: 6px; margin: 10px 0; }
      .wm-chip { border-radius: 999px; padding: 4px 9px; background: var(--dsw-alias-bg-layer-2); font-size: 12px; }
      .wm-section-title { margin: 14px 0 6px; font-weight: 600; font-size: 12px; color: var(--dsw-alias-label-secondary); }
      .wm-recipe { display: flex; align-items: center; gap: 8px; padding: 6px 0; border-bottom: 1px solid var(--dsw-alias-border-l1); }
      .wm-recipe:last-child { border-bottom: 0; }
      .wm-chart { width: 100%; height: auto; display: block; overflow: visible; }
      .wm-chart text { fill: var(--dsw-alias-label-secondary); font-size: 10px; }
      .wm-chart .grid { stroke: var(--dsw-alias-border-l1); stroke-width: 1; }
      .wm-chart .low { fill: none; stroke: var(--dsw-alias-brand-primary); stroke-width: 2.2; }
      .wm-chart .high { fill: none; stroke: var(--dsw-alias-label-secondary); stroke-width: 1; stroke-dasharray: 4 4; opacity: .7; }
      .wm-chart .area { fill: color-mix(in srgb, var(--dsw-alias-brand-primary) 14%, transparent); }
      .wm-chart .dot { fill: var(--dsw-alias-brand-primary); }
      .wm-modal-overlay { position: absolute; inset: 0; background: rgba(0,0,0,.35); z-index: 30; display: flex; align-items: center; justify-content: center; padding: 20px; }
      .wm-modal { width: 560px; max-width: 100%; max-height: 86%; overflow: auto; background: var(--dsw-alias-bg-overlay); border: 1px solid var(--dsw-alias-border-l2); border-radius: 12px; padding: 16px 18px; box-shadow: 0 18px 50px rgba(0,0,0,.3); }
      .wm-modal h2 { margin: 0 0 10px; font-size: 16px; }
      .wm-modal .row { display: flex; align-items: center; gap: 10px; margin: 8px 0; }
      .wm-modal .row label { flex: 1 1 auto; }
      .wm-modal .row input[type=number], .wm-modal .row input[type=text] { width: 140px; }
      .wm-modal .actions { display: flex; justify-content: flex-end; gap: 8px; margin-top: 14px; }
      .wm-setup { flex: 1 1 auto; min-height: 0; overflow: auto; padding: 20px; }
      .wm-setup-card { max-width: 820px; margin: 0 auto; border: 1px solid var(--dsw-alias-border-l1); border-radius: 12px; background: var(--dsw-alias-bg-layer-1); padding: 20px 22px; }
      .wm-setup h2 { margin: 0 0 8px; font-size: 18px; }
      .wm-setup p { color: var(--dsw-alias-label-secondary); line-height: 1.6; }
      .wm-setup code { background: var(--dsw-alias-bg-base); padding: 1px 5px; border-radius: 5px; font-size: 12px; word-break: break-all; }
      .wm-detected { display: flex; align-items: center; gap: 10px; padding: 8px 10px; border: 1px solid var(--dsw-alias-border-l1); border-radius: 8px; margin: 6px 0; }
      .wm-detected .p { flex: 1 1 auto; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: 12px; }
      .wm-file-input { display: none; }
      .wm-footer { flex: 0 0 auto; padding: 6px 20px 8px; color: var(--dsw-alias-label-secondary); font-size: 11px; border-top: 1px solid var(--dsw-alias-border-l1); display: flex; gap: 10px; }
      .wm-error { color: var(--dsw-alias-state-error-primary); }
      @media (max-width: 900px) {
        .wm-cards { grid-template-columns: repeat(2, minmax(0, 1fr)); }
        .wm-lists { grid-template-columns: 1fr; }
        .wm-header { flex-wrap: wrap; }
        .wm-header-right { width: 100%; justify-content: flex-start; }
        .wm-drawer { width: 100%; }
      }
    `;

    function money(copper, t) {
      let c = Math.round(Number(copper) || 0);
      const sign = c < 0 ? '-' : '';
      c = Math.abs(c);
      const g = Math.floor(c / 10000);
      const s = Math.floor((c % 10000) / 100);
      const cu = c % 100;
      if (g > 0) return `${sign}${g}${t('unit.gold')}${s || cu ? ` ${s}${t('unit.silver')}${cu ? ` ${cu}${t('unit.copper')}` : ''}` : ''}`;
      if (s > 0) return `${sign}${s}${t('unit.silver')}${cu ? ` ${cu}${t('unit.copper')}` : ''}`;
      return `${sign}${cu}${t('unit.copper')}`;
    }

    function moneyShort(copper, t) {
      let c = Math.round(Number(copper) || 0);
      const sign = c < 0 ? '-' : '';
      c = Math.abs(c);
      const g = c / 10000;
      if (g >= 10000) return `${sign}${trim(g / 10000)}万${t('unit.gold')}`;
      if (g >= 100) return `${sign}${Math.round(g)}${t('unit.gold')}`;
      if (g >= 1) return `${sign}${trim(g)}${t('unit.gold')}`;
      if (c >= 100) return `${sign}${Math.round(c / 100)}${t('unit.silver')}`;
      return `${sign}${c}${t('unit.copper')}`;
    }

    function trim(n) {
      return String(Math.round(n * 100) / 100).replace(/\.0+$/, '').replace(/(\.\d*?)0+$/, '$1');
    }

    function pct(v) {
      const n = Number(v) || 0;
      if (Math.abs(n) >= 1000) return `${Math.round(n)}%`;
      return `${trim(n)}%`;
    }

    function num(v) {
      const n = Number(v) || 0;
      if (n >= 1e6) return `${trim(n / 1e6)}M`;
      if (n >= 1e4) return `${trim(n / 1e3)}k`;
      return String(Math.round(n));
    }

    function fmtTime(sec) {
      if (!sec) return '—';
      try { return new Date(sec * 1000).toLocaleString(); } catch { return '—'; }
    }

    function fmtAge(sec) {
      if (!sec) return '';
      const d = Math.max(0, Math.floor(Date.now() / 1000 - sec));
      if (d < 60) return `${d}s`;
      if (d < 3600) return `${Math.floor(d / 60)}m`;
      if (d < 86400) return `${Math.floor(d / 3600)}h`;
      return `${Math.floor(d / 86400)}d`;
    }

    function qualityColor(q) {
      return QUALITY[Number(q)] || QUALITY[1];
    }

    function ItemAvatar({ name, q, size = 24 }) {
      return h('span', {
        className: 'wm-avatar',
        style: { width: size, height: size, color: qualityColor(q), borderColor: qualityColor(q), fontSize: Math.max(10, size * 0.44) },
        title: name,
      }, String(name || '?').slice(0, 1));
    }

    function ItemCell({ row, t }) {
      return h('div', { className: 'wm-item-cell' }, [
        h(ItemAvatar, { key: 'a', name: row.name, q: row.q, size: 22 }),
        h('div', { key: 'n', style: { minWidth: 0 } }, [
          h('div', { key: 'name', className: 'wm-item-name', style: { color: qualityColor(row.q) } }, row.name || t('misc.unknown')),
          row.recipeName ? h('div', { key: 'sub', className: 'wm-item-sub' }, `${t('misc.recipe')}：${row.recipeName}`) : null,
        ]),
      ]);
    }

    function apiUrl(route, params = {}) {
      const base = (typeof window !== 'undefined' && window.location ? window.location.origin : '') + API + route;
      const url = new URL(base, typeof window !== 'undefined' && window.location ? window.location.href : 'http://localhost');
      for (const [key, value] of Object.entries(params)) {
        if (value !== undefined && value !== null && value !== '') url.searchParams.set(key, String(value));
      }
      return url.toString();
    }

    async function fetchJson(url, options) {
      const response = await fetch(url, { cache: 'no-store', ...options });
      let body = null;
      try { body = await response.json(); } catch {}
      if (!response.ok || (body && body.ok === false)) {
        const error = new Error(body?.error || `HTTP ${response.status}`);
        error.code = body?.code;
        error.detected = body?.detected;
        throw error;
      }
      return body;
    }

    function settingsParams(settings) {
      return {
        window: settings.window,
        minDays: settings.minDays,
        discount: settings.discount,
        minProfit: settings.minProfit,
        minROI: settings.minROI,
        minPrice: settings.minPrice,
        includeGear: settings.includeGear ? '1' : '0',
      };
    }

    function loadSettings() {
      try {
        const raw = localStorage.getItem('wowmoney.settings');
        if (raw) return { ...defaults(), ...JSON.parse(raw) };
      } catch {}
      return defaults();
    }

    function defaults() {
      return { window: 14, minDays: 3, discount: 25, minProfit: 10000, minROI: 15, minPrice: 0, includeGear: true };
    }

    function flatten(source, prefix = '', out = {}) {
      for (const [key, value] of Object.entries(source)) {
        const next = prefix ? `${prefix}.${key}` : key;
        if (value && typeof value === 'object' && !Array.isArray(value)) flatten(value, next, out);
        else out[next] = value;
      }
      return out;
    }

    function useSource(t) {
      const [path, setPath] = useState(() => {
        try { return localStorage.getItem('wowmoney.path') || ''; } catch { return ''; }
      });
      const [token, setToken] = useState('');
      const [status, setStatus] = useState(null);
      const [error, setError] = useState('');
      const [detected, setDetected] = useState([]);
      const [busy, setBusy] = useState(false);

      const setStoredPath = useCallback((next) => {
        setPath(next);
        try { if (next) localStorage.setItem('wowmoney.path', next); else localStorage.removeItem('wowmoney.path'); } catch {}
      }, []);

      const refreshStatus = useCallback(async () => {
        const body = await fetchJson(apiUrl('/status', { path, token }));
        setStatus(body);
        if (Array.isArray(body.detected)) setDetected(body.detected);
        if (body.active?.path && !path && !token) setStoredPath(body.active.path);
        return body;
      }, [path, token, setStoredPath]);

      const read = useCallback(async (nextPath, nextToken = '') => {
        setBusy(true);
        setError('');
        try {
          const body = await fetchJson(apiUrl('/status', { path: nextPath, token: nextToken }));
          setStatus(body);
          if (Array.isArray(body.detected)) setDetected(body.detected);
          if (!body.active) {
            setError(body.error?.message || 'No Auctionator data at this path.');
            return null;
          }
          if (body.active.path) setStoredPath(body.active.path);
          return body;
        } catch (err) {
          setError(err.message);
          if (err.detected) setDetected(err.detected);
          return null;
        } finally {
          setBusy(false);
        }
      }, [setStoredPath]);

      return { path, setPath: setStoredPath, token, setToken, status, setStatus, error, setError, detected, setDetected, busy, setBusy, refreshStatus, read };
    }

    function App({ t }) {
      const source = useSource(t);
      const [data, setData] = useState(null);
      const [error, setError] = useState('');
      const [busy, setBusy] = useState(false);
      const [tab, setTab] = useState('overview');
      const [selected, setSelected] = useState(null);
      const [detail, setDetail] = useState(null);
      const [detailLoading, setDetailLoading] = useState(false);
      const [settings, setSettings] = useState(loadSettings);
      const [settingsOpen, setSettingsOpen] = useState(false);
      const [sourceOpen, setSourceOpen] = useState(false);
      const [skill, setSkill] = useState('');
      const [historyQuery, setHistoryQuery] = useState('');
      const [historyResults, setHistoryResults] = useState([]);
      const [historySearching, setHistorySearching] = useState(false);
      const [booted, setBooted] = useState(false);

      const dataRef = useRef(data);
      dataRef.current = data;
      const sourceRef = useRef(source);
      sourceRef.current = source;
      const settingsRef = useRef(settings);
      settingsRef.current = settings;

      const loadData = useCallback(async (p, tk, st) => {
        p = p ?? sourceRef.current.path;
        tk = tk ?? sourceRef.current.token;
        st = st ?? settingsRef.current;
        if (!p && !tk) return;
        setBusy(true);
        setError('');
        try {
          const body = await fetchJson(apiUrl('/data', { path: p, token: tk, ...settingsParams(st) }));
          setData(body);
          source.setError('');
          if (body.meta?.source?.path && !p && !tk) source.setPath(body.meta.source.path);
        } catch (err) {
          setError(err.message);
          if (err.detected) source.setDetected(err.detected);
        } finally {
          setBusy(false);
        }
      }, [source.setPath, source.setDetected, source.setError]);

      useEffect(() => {
        let alive = true;
        (async () => {
          try {
            const body = await fetchJson(apiUrl('/status', { path: source.path, token: source.token }));
            if (!alive) return;
            source.setStatus(body);
            if (Array.isArray(body.detected)) source.setDetected(body.detected);
            if (body.active?.path) {
              if (!source.path) source.setPath(body.active.path);
            }
          } catch (err) {
            if (!alive) return;
            setError(err.message);
            if (err.detected) source.setDetected(err.detected);
          } finally {
            if (alive) setBooted(true);
          }
        })();
        return () => { alive = false; };
        // eslint-disable-next-line react-hooks/exhaustive-deps
      }, []);

      useEffect(() => {
        if (!booted) return;
        if (!source.path && !source.token) return;
        loadData(source.path, source.token);
        // eslint-disable-next-line react-hooks/exhaustive-deps
      }, [booted, source.path, source.token, settings]);

      useEffect(() => {
        let cancelled = false;
        if (!selected) { setDetail(null); return; }
        setDetailLoading(true);
        fetchJson(apiUrl('/item', { path: source.path, token: source.token, id: selected, ...settingsParams(settings) }))
          .then((body) => { if (!cancelled) setDetail(body.item); })
          .catch((err) => { if (!cancelled) setError(err.message); })
          .finally(() => { if (!cancelled) setDetailLoading(false); });
        return () => { cancelled = true; };
        // eslint-disable-next-line react-hooks/exhaustive-deps
      }, [selected, source.path, source.token, settings]);

      useEffect(() => {
        if (!source.path && !source.token) return;
        const id = setInterval(async () => {
          try {
            const body = await fetchJson(apiUrl('/status', { path: source.path, token: source.token }));
            const meta = dataRef.current?.meta?.source;
            if (body.active && meta && (Number(body.active.mtimeMs) !== Number(meta.mtimeMs) || body.active.size !== meta.size)) {
              loadData(source.path, source.token);
            }
          } catch {}
        }, 10000);
        return () => clearInterval(id);
      }, [source.path, source.token, loadData]);

      useEffect(() => {
        const onKey = (event) => {
          if (event.key !== 'Escape') return;
          if (settingsOpen) setSettingsOpen(false);
          else if (selected) setSelected(null);
          else if (sourceOpen) setSourceOpen(false);
        };
        window.addEventListener('keydown', onKey);
        return () => window.removeEventListener('keydown', onKey);
      }, [settingsOpen, selected, sourceOpen]);

      const saveSettings = (next) => {
        setSettings(next);
        try { localStorage.setItem('wowmoney.settings', JSON.stringify(next)); } catch {}
        setSettingsOpen(false);
      };

      const searchHistory = async () => {
        const q = historyQuery.trim();
        if (!q) return;
        setHistorySearching(true);
        try {
          const body = await fetchJson(apiUrl('/find', { path: source.path, token: source.token, q }));
          setHistoryResults(body.items || []);
        } catch (err) { setError(err.message); }
        finally { setHistorySearching(false); }
      };

      const sourceReady = Boolean(data);
      const sourceError = source.error || source.status?.error?.message || '';
      const showSetup = !sourceReady || sourceOpen;
      const active = source.status?.active || data?.meta?.source;
      const stamp = data?.meta?.generatedAt;

      const tabs = [
        ['overview', t('tab.overview'), null],
        ['resale', t('tab.resale'), data?.resale?.length],
        ['craft', t('tab.craft'), data?.craft?.filter((r) => r.profit > 0).length],
        ['de', t('tab.de'), data?.de?.length],
        ['vendor', t('tab.vendor'), data?.vendor?.length],
        ['profession', t('tab.profession'), data?.professions?.length],
        ['history', t('tab.history'), null],
      ];

      let content = null;
      if (showSetup) {
        content = h(SetupPanel, {
          t, source, onDone: (p, tk) => { setSourceOpen(false); if (p || tk) loadData(p, tk); else if (sourceRef.current.path || sourceRef.current.token) loadData(); },
          onCancel: data ? () => setSourceOpen(false) : null,
          error: error || sourceError,
        });
      } else if (tab === 'overview') {
        content = h(Overview, { t, data, onSelect: (id, nextTab) => { if (nextTab === 'craft') setSkill(''); setTab(nextTab); setSelected(id); } });
      } else if (tab === 'history') {
        content = h(HistoryTab, {
          t, data, detail, selected, setSelected, historyQuery, setHistoryQuery, historyResults,
          onSearch: searchHistory, searching: historySearching, detailLoading,
        });
      } else if (tab === 'profession') {
        content = h(ProfessionTable, {
          t, rows: data.professions,
          onPick: (row) => { setSkill(String(row.skill)); setTab('craft'); },
        });
      } else {
        content = h(TableTab, { key: tab, t, tab, data, settings, skill, setSkill, onSelect: setSelected });
      }

      return h('div', { className: 'wm-root' }, [
        h('style', { key: 'css' }, CSS),
        h('header', { key: 'h', className: 'wm-header' }, [
          h('div', { key: 'l' }, [
            h('div', { key: 't', className: 'wm-title' }, t('title')),
            h('div', { key: 's', className: 'wm-sub' }, t('subtitle')),
          ]),
          h('div', { key: 'r', className: 'wm-header-right' }, [
            active ? h('span', { key: 'realm', className: 'wm-stat' }, [t('status.realm'), ' ', h('b', { key: 'b' }, data?.meta?.realm || '—')]) : null,
            active ? h('span', { key: 'items', className: 'wm-stat' }, [t('status.items'), ' ', h('b', { key: 'b' }, String(data?.meta?.withHistory ?? '—'))]) : null,
            active ? h('span', { key: 'scan', className: 'wm-stat' }, `${t('status.lastScan')} ${fmtTime(data?.meta?.lastScan)}`) : null,
            busy ? h('span', { key: 'busy', className: 'wm-stat' }, t('loading')) : null,
            h('button', { key: 'src', className: 'wm-btn', onClick: () => setSourceOpen(true) }, t('source')),
            h('button', { key: 'ref', className: 'wm-btn', disabled: busy, onClick: () => loadData() }, t('refresh')),
            h('button', { key: 'set', className: 'wm-btn', onClick: () => setSettingsOpen(true) }, t('settings')),
          ]),
        ]),
        active ? h('div', { key: 'tabs', className: 'wm-tabs' }, tabs.map(([key, label, count]) => h('button', {
          key, className: `wm-tab${tab === key ? ' active' : ''}`, onClick: () => setTab(key),
        }, [label, count != null ? h('span', { key: 'c', className: 'wm-badge' }, String(count)) : null]))) : null,
        h('main', { key: 'm', className: 'wm-main' }, [
          error ? h('div', { key: 'err', className: 'wm-banner' }, error) : null,
          content,
        ]),
        h('footer', { key: 'f', className: 'wm-footer' }, [
          h('span', { key: 'a' }, t('footer')),
          h('span', { key: 'b', className: 'wm-muted' }, `Data ${data?.meta?.dataVersion || '1.60.1.70862'}`),
          h('span', { key: 'c', className: 'wm-muted', style: { marginLeft: 'auto' } }, stamp ? `#${stamp}` : ''),
        ]),
        selected && tab !== 'history' && !showSetup ? h(DetailDrawer, {
          t, detail, loading: detailLoading, onClose: () => setSelected(null),
          onSelectRecipe: (id) => { setSelected(id); },
        }) : null,
        settingsOpen ? h(SettingsModal, { t, settings, onClose: () => setSettingsOpen(false), onSave: saveSettings }) : null,
      ]);
    }

    function SetupPanel({ t, source, onDone, onCancel, error }) {
      const [input, setInput] = useState(source.path || '');
      const [uploading, setUploading] = useState(false);
      const fileRef = useRef(null);

      const readPath = async () => {
        const next = input.trim();
        if (!next) return;
        source.setToken('');
        const body = await source.read(next);
        if (body) onDone(next, '');
      };

      const upload = async (file) => {
        if (!file) return;
        setUploading(true);
        try {
          const text = await file.text();
          const body = await fetchJson(apiUrl('/upload', { name: file.name }), { method: 'POST', body: text });
          source.setToken(body.token);
          source.setPath('');
          source.setStatus(body);
          onDone('', body.token);
        } catch (err) {
          source.setError(err.message);
        } finally {
          setUploading(false);
        }
      };

      return h('div', { className: 'wm-setup' }, h('div', { className: 'wm-setup-card' }, [
        h('div', { key: 'top', style: { display: 'flex', alignItems: 'flex-start', gap: 10 } }, [
          h('h2', { key: 'h', style: { margin: 0 } }, t('setup.title')),
          onCancel ? h('button', { key: 'x', className: 'wm-btn', style: { marginLeft: 'auto' }, onClick: onCancel }, t('close')) : null,
        ]),
        h('p', { key: 'd' }, t('setup.desc')),
        error ? h('div', { key: 'e', className: 'wm-banner wm-error' }, `${t('setup.error')}：${error}`) : null,
        h('div', { key: 'row', className: 'wm-toolbar', style: { marginTop: 12 } }, [
          h('input', {
            key: 'i', className: 'wm-input', style: { flex: '1 1 auto', minWidth: 260 },
            value: input, placeholder: t('setup.pathPlaceholder'),
            onChange: (e) => setInput(e.target.value),
            onKeyDown: (e) => { if (e.key === 'Enter') readPath(); },
          }),
          h('button', { key: 'r', className: 'wm-btn primary', onClick: readPath }, t('setup.read')),
          h('button', { key: 'd', className: 'wm-btn', onClick: async () => {
            try { const body = await fetchJson(apiUrl('/detect')); source.setDetected(body.detected || []); } catch {}
          } }, t('setup.detect')),
        ]),
        h('div', { key: 'u', style: { marginTop: 10 } }, [
          h('button', { key: 'b', className: 'wm-btn', onClick: () => fileRef.current?.click() }, uploading ? t('loading') : t('setup.upload')),
          h('input', {
            key: 'f', ref: fileRef, type: 'file', accept: '.lua,text/plain', className: 'wm-file-input',
            onChange: (e) => upload(e.target.files?.[0]),
          }),
          h('div', { key: 'hint', className: 'wm-muted', style: { marginTop: 4, fontSize: 12 } }, t('setup.uploadHint')),
        ]),
        h('div', { key: 'det', style: { marginTop: 16 } }, [
          h('div', { key: 't', style: { fontWeight: 600, marginBottom: 6 } }, t('setup.detected')),
          (source.detected || []).length === 0
            ? h('div', { key: 'none', className: 'wm-muted' }, '—')
            : source.detected.map((item) => h('div', { key: item.path, className: 'wm-detected' }, [
              h('div', { key: 'p', className: 'p', title: item.path }, item.path),
              h('div', { key: 'm', className: 'wm-muted', style: { fontSize: 11 } }, `${Math.round(item.size / 1024)} KB`),
              h('button', { key: 'u', className: 'wm-btn', onClick: () => { setInput(item.path); source.setToken(''); source.setPath(item.path); onDone(item.path, ''); } }, t('setup.use')),
            ])),
        ]),
        h('div', { key: 'how', style: { marginTop: 18 } }, [
          h('div', { key: 't', style: { fontWeight: 600, marginBottom: 4 } }, t('setup.howto')),
          h('p', { key: 'w', style: { fontSize: 12 } }, t('setup.win')),
          h('p', { key: 'm', style: { fontSize: 12 } }, t('setup.mac')),
          h('p', { key: 'n', style: { fontSize: 12 } }, t('setup.note')),
        ]),
      ]));
    }

    function Overview({ t, data, onSelect }) {
      const ov = data.overview;
      const cards = [
        ['items', ov.withHistory, t('hint.items')],
        ['deals', ov.resaleCount, t('hint.deals')],
        ['craft', ov.profitableCraft, t('hint.craft')],
        ['other', ov.deCount + ov.vendorCount, t('hint.arb')],
      ];
      const lists = [
        ['resale', t('list.resale'), ov.topResale, (row) => ({ id: row.id, name: row.name, q: row.q, value: moneyShort(row.profit, t) })],
        ['craft', t('list.craft'), ov.topCraft, (row) => ({ id: row.productID, name: row.productName, q: row.productQ, value: moneyShort(row.profit, t), sub: row.recipeName })],
        ['de', t('list.de'), ov.topDe, (row) => ({ id: row.id, name: row.name, q: row.q, value: moneyShort(row.profit, t) })],
        ['vendor', t('list.vendor'), ov.topVendor, (row) => ({ id: row.id, name: row.name, q: row.q, value: moneyShort(row.profit, t) })],
      ];
      return h('div', { style: { display: 'flex', flexDirection: 'column', minHeight: 0, flex: '1 1 auto' } }, [
        h('div', { key: 'c', className: 'wm-cards' }, cards.map(([key, value, hint]) => h('div', { key, className: 'wm-card' }, [
          h('div', { key: 'v', className: 'v' }, String(value ?? 0)),
          h('div', { key: 'l', className: 'l' }, t(`card.${key}`)),
          h('div', { key: 'h', className: 'h' }, hint),
        ]))),
        h('div', { key: 'l', className: 'wm-lists' }, lists.map(([key, title, rows, map]) => h('div', { key, className: 'wm-list' }, [
          h('div', { key: 'h', className: 'wm-list-head' }, [
            h('span', { key: 't', className: 't' }, title),
            h('span', { key: 'c', className: 'wm-muted', style: { fontSize: 11 } }, `${(rows || []).length} / 5`),
            h('button', { key: 'm', className: 'wm-btn', style: { marginLeft: 'auto', padding: '3px 9px' }, onClick: () => onSelect(null, key) }, t('tab.' + (key === 'de' ? 'de' : key))),
          ]),
          (rows || []).length === 0 ? h('div', { key: 'e', className: 'wm-empty' }, t('empty.' + key)) : null,
          (rows || []).map((row) => {
            const view = map(row);
            return h('div', {
              key: `${view.id}-${view.name}`, className: 'wm-mini',
              onClick: () => onSelect(view.id, key === 'craft' ? 'craft' : key),
            }, [
              h(ItemAvatar, { key: 'a', name: view.name, q: view.q, size: 20 }),
              h('span', { key: 'n', className: 'name' }, view.name),
              view.sub ? h('span', { key: 's', className: 'sub' }, view.sub) : null,
              h('span', { key: 'v', className: 'value wm-pos' }, view.value),
            ]);
          }),
        ]))),
      ]);
    }

    function TableTab({ t, tab, data, settings, skill, setSkill, onSelect }) {
      const rows = tab === 'resale' ? data.resale : tab === 'craft' ? data.craft : tab === 'de' ? data.de : data.vendor;
      const columns = columnsFor(tab, t);
      const filtered = useMemo(() => {
        if (tab !== 'craft' || !skill) return rows;
        return rows.filter((row) => String(row.skill) === skill);
      }, [rows, tab, skill]);
      const skills = data.professions || [];
      return h('div', { style: { display: 'flex', flexDirection: 'column', minHeight: 0, flex: '1 1 auto' } }, [
        tab === 'craft' ? h('div', { key: 'sk', className: 'wm-toolbar' }, [
          h('select', {
            key: 's', className: 'wm-select', value: skill,
            onChange: (e) => setSkill(e.target.value),
          }, [h('option', { key: '', value: '' }, t('misc.allSkills')), ...skills.map((p) => h('option', { key: p.skill, value: String(p.skill) }, p.name))]),
        ]) : null,
        h(DataTable, {
          key: 't', t, columns, rows: filtered,
          onRow: (row) => onSelect(tab === 'craft' ? row.productID : row.id),
          emptyText: t('empty.' + tab),
          initialSort: { key: tab === 'resale' ? 'profit' : 'profit', desc: true },
        }),
      ]);
    }

    function columnsFor(tab, t) {
      const itemCol = { key: 'item', label: t('col.item'), flex: 2.4, sortKey: 'name', render: (row) => h(ItemCell, { row, t }) };
      if (tab === 'resale') {
        return [
          itemCol,
          { key: 'min', label: t('col.price'), flex: 1, right: true, render: (r) => moneyShort(r.min, t) },
          { key: 'med', label: t('col.median'), flex: 1, right: true, render: (r) => moneyShort(r.med, t) },
          { key: 'discount', label: t('col.discount'), flex: 0.8, right: true, render: (r) => h('span', { className: 'wm-pos' }, pct(r.discount)) },
          { key: 'profit', label: t('col.profit'), flex: 1.1, right: true, render: (r) => h('span', { className: r.profit >= 0 ? 'wm-pos' : 'wm-neg' }, moneyShort(r.profit, t)) },
          { key: 'roi', label: t('col.roi'), flex: 0.7, right: true, render: (r) => pct(r.roi) },
          { key: 'qty', label: t('col.supply'), flex: 0.7, right: true, render: (r) => num(r.qty) },
        ];
      }
      if (tab === 'craft') {
        return [
          { ...itemCol, key: 'item', render: (row) => h(ItemCell, { t, row: { name: row.productName, q: row.productQ, recipeName: row.recipeName } }) },
          { key: 'cost', label: t('col.cost'), flex: 1, right: true, render: (r) => moneyShort(r.cost, t) },
          { key: 'net', label: t('col.net'), flex: 1, right: true, render: (r) => moneyShort(r.net, t) },
          { key: 'profit', label: t('col.profit'), flex: 1.1, right: true, render: (r) => h('span', { className: r.profit >= 0 ? 'wm-pos' : 'wm-neg' }, moneyShort(r.profit, t)) },
          { key: 'roi', label: t('col.roi'), flex: 0.7, right: true, render: (r) => pct(r.roi) },
          { key: 'skill', label: t('col.skill'), flex: 0.8, sortKey: 'skillName', render: (r) => r.skillName },
        ];
      }
      if (tab === 'de') {
        return [
          itemCol,
          { key: 'min', label: t('col.price'), flex: 1, right: true, render: (r) => moneyShort(r.min, t) },
          { key: 'ev', label: t('col.de'), flex: 1, right: true, render: (r) => moneyShort(r.ev, t) },
          { key: 'profit', label: t('col.profit'), flex: 1.1, right: true, render: (r) => h('span', { className: r.profit >= 0 ? 'wm-pos' : 'wm-neg' }, moneyShort(r.profit, t)) },
          { key: 'roi', label: t('col.roi'), flex: 0.7, right: true, render: (r) => pct(r.roi) },
          { key: 'qty', label: t('col.supply'), flex: 0.7, right: true, render: (r) => num(r.qty) },
        ];
      }
      return [
        itemCol,
        { key: 'min', label: t('col.price'), flex: 1, right: true, render: (r) => moneyShort(r.min, t) },
        { key: 'vendor', label: t('col.vendor'), flex: 1, right: true, render: (r) => moneyShort(r.vendor, t) },
        { key: 'profit', label: t('col.profit'), flex: 1.1, right: true, render: (r) => h('span', { className: r.profit >= 0 ? 'wm-pos' : 'wm-neg' }, moneyShort(r.profit, t)) },
        { key: 'roi', label: t('col.roi'), flex: 0.7, right: true, render: (r) => pct(r.roi) },
        { key: 'qty', label: t('col.supply'), flex: 0.7, right: true, render: (r) => num(r.qty) },
      ];
    }

    function DataTable({ t, columns, rows, onRow, emptyText, initialSort }) {
      const [query, setQuery] = useState('');
      const [sort, setSort] = useState(initialSort);
      const [page, setPage] = useState(0);

      const filtered = useMemo(() => {
        const q = query.trim().toLowerCase();
        if (!q) return rows;
        return rows.filter((row) => searchText(row).toLowerCase().includes(q));
      }, [rows, query]);

      const sorted = useMemo(() => {
        const key = sort?.key;
        if (!key) return filtered;
        const col = columns.find((c) => c.key === key || c.sortKey === key);
        const value = (row) => col?.sortKey ? row[col.sortKey] : row[key];
        const copy = [...filtered];
        copy.sort((a, b) => {
          const va = value(a);
          const vb = value(b);
          if (typeof va === 'string' || typeof vb === 'string') return String(va ?? '').localeCompare(String(vb ?? ''), 'zh') * (sort.desc ? -1 : 1);
          return ((Number(va) || 0) - (Number(vb) || 0)) * (sort.desc ? -1 : 1);
        });
        return copy;
      }, [filtered, sort, columns]);

      useEffect(() => setPage(0), [query, rows]);
      const pages = Math.max(1, Math.ceil(sorted.length / PAGE_SIZE));
      const pageRows = sorted.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);

      return h('div', { style: { display: 'flex', flexDirection: 'column', minHeight: 0, flex: '1 1 auto' } }, [
        h('div', { key: 'bar', className: 'wm-toolbar' }, [
          h('input', {
            key: 'q', className: 'wm-input', placeholder: t('search.placeholder'), value: query,
            onChange: (e) => setQuery(e.target.value),
          }),
          h('span', { key: 'c', className: 'wm-count' }, `${sorted.length} ${t('count.rows')}`),
        ]),
        h('div', { key: 'table', className: 'wm-table' }, [
          h('div', { key: 'h', className: 'wm-thead' }, columns.map((col) => h('div', {
            key: col.key,
            className: `wm-th${col.right ? ' wm-right' : ''}`,
            style: { flex: `${col.flex} 1 0%` },
            onClick: () => setSort((prev) => ({ key: col.sortKey || col.key, desc: prev?.key === (col.sortKey || col.key) ? !prev.desc : true })),
          }, [col.label, sort?.key === (col.sortKey || col.key) ? h('span', { key: 'a', className: 'arrow' }, sort.desc ? '↓' : '↑') : null]))),
          h('div', { key: 'b', className: 'wm-tbody' }, pageRows.map((row, index) => h('div', {
            key: `${row.id}-${index}`, className: 'wm-tr', onClick: () => onRow(row),
          }, columns.map((col) => h('div', {
            key: col.key,
            className: `wm-cell${col.right ? ' wm-right' : ''}`,
            style: { flex: `${col.flex} 1 0%` },
          }, col.render(row))))),
          sorted.length === 0 ? h('div', { key: 'e', className: 'wm-empty' }, emptyText) : null),
        ]),
        sorted.length > PAGE_SIZE ? h('div', { key: 'p', className: 'wm-pager' }, [
          h('button', { key: 'l', className: 'wm-btn', disabled: page <= 0, onClick: () => setPage((p) => Math.max(0, p - 1)) }, t('page.prev')),
          h('span', { key: 'i', className: 'wm-muted' }, t('page.info').replace('%s', String(page + 1)).replace('%s', String(pages))),
          h('button', { key: 'r', className: 'wm-btn', disabled: page >= pages - 1, onClick: () => setPage((p) => Math.min(pages - 1, p + 1)) }, t('page.next')),
        ]) : null,
      ]);
    }

    function searchText(row) {
      return [row.name, row.productName, row.recipeName, row.skillName, row.best?.productName, row.id].filter(Boolean).join(' ');
    }

    function ProfessionTable({ t, rows, onPick }) {
      return h(DataTable, {
        t,
        columns: [
          { key: 'name', label: t('col.skill'), flex: 2, render: (r) => h('div', { className: 'wm-item-cell' }, [
            h(ItemAvatar, { key: 'a', name: r.name, q: 4, size: 22 }),
            h('span', { key: 'n', className: 'wm-item-name' }, r.name),
          ]) },
          { key: 'recipes', label: t('col.recipes'), flex: 0.8, right: true, render: (r) => String(r.recipes) },
          { key: 'profitable', label: t('col.profitable'), flex: 0.8, right: true, render: (r) => h('span', { className: r.profitable > 0 ? 'wm-pos' : '' }, String(r.profitable)) },
          { key: 'totalProfit', label: t('col.total'), flex: 1.1, right: true, render: (r) => h('span', { className: r.totalProfit > 0 ? 'wm-pos' : 'wm-neg' }, moneyShort(r.totalProfit, t)) },
          { key: 'best', label: t('col.best'), flex: 2, render: (r) => r.best ? `${r.best.productName} ${moneyShort(r.best.profit, t)}` : '—' },
        ],
        rows,
        onRow: onPick,
        emptyText: t('empty.profession'),
        initialSort: { key: 'totalProfit', desc: true },
      });
    }

    function HistoryTab({ t, data, detail, selected, setSelected, historyQuery, setHistoryQuery, historyResults, onSearch, searching, detailLoading }) {
      const [query, setQuery] = useState(historyQuery);
      return h('div', { style: { display: 'flex', flexDirection: 'column', minHeight: 0, flex: '1 1 auto', gap: 10 } }, [
        h('div', { key: 'bar', className: 'wm-toolbar' }, [
          h('input', {
            key: 'q', className: 'wm-input', style: { flex: '1 1 auto' },
            placeholder: t('search.history'), value: query,
            onChange: (e) => { setQuery(e.target.value); setHistoryQuery(e.target.value); },
            onKeyDown: (e) => { if (e.key === 'Enter') onSearch(); },
          }),
          h('button', { key: 'b', className: 'wm-btn primary', disabled: searching, onClick: onSearch }, searching ? t('loading') : t('search.button')),
        ]),
        historyResults.length > 0 ? h('div', { key: 'r', className: 'wm-toolbar', style: { flexWrap: 'wrap' } }, [
          h('span', { key: 'l', className: 'wm-muted', style: { fontSize: 12 } }, t('search.results')),
          ...historyResults.map((item) => h('button', {
            key: item.id, className: 'wm-btn', onClick: () => setSelected(item.id),
          }, `${item.name} · ${moneyShort(item.min, t)}`)),
        ]) : null,
        selected ? (detailLoading ? h('div', { key: 'p', className: 'wm-empty' }, t('detail.loading')) : h(ItemPanel, { key: 'p', t, detail, large: true })) : h('div', { key: 'e', className: 'wm-empty' }, t('detail.search')),
        historyResults.length === 0 && selected == null ? null : null,
      ]);
    }

    function DetailDrawer({ t, detail, loading, onClose }) {
      return h('div', { className: 'wm-drawer-overlay', onClick: onClose }, h('aside', {
        className: 'wm-drawer', onClick: (event) => event.stopPropagation(),
      }, [
        h('div', { key: 'h', className: 'wm-drawer-head' }, [
          h(ItemAvatar, { key: 'a', name: detail?.name, q: detail?.q, size: 36 }),
          h('div', { key: 'n', style: { minWidth: 0 } }, [
            h('div', { key: 't', style: { fontWeight: 650, fontSize: 15, color: qualityColor(detail?.q), overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' } }, detail?.name || '…'),
            h('div', { key: 's', className: 'wm-muted', style: { fontSize: 12, marginTop: 2 } }, detail ? `iLvl ${detail.ilvl} · ${detail.cls === 2 || detail.cls === 4 ? '装备' : '物品'}` : ''),
          ]),
          h('button', { key: 'x', className: 'wm-close', onClick: onClose, title: t('detail.close') }, '×'),
        ]),
        h('div', { key: 'b', className: 'wm-drawer-body' }, loading ? h('div', { className: 'wm-empty' }, t('detail.loading')) : detail ? h(ItemPanel, { t, detail }) : h('div', { className: 'wm-empty' }, t('detail.noData'))),
      ]));
    }

    function ItemPanel({ t, detail, large }) {
      if (!detail) return h('div', { className: 'wm-empty' }, t('detail.noData'));
      const s = detail.stats;
      const stats = [
        [t('detail.price'), moneyShort(s.min, t)],
        [t('detail.median'), moneyShort(s.med, t)],
        [t('detail.range'), `${moneyShort(s.low, t)} - ${moneyShort(s.high, t)}`],
        [t('detail.discount'), pct(s.discount)],
        [t('detail.supply'), num(s.qty)],
        [t('detail.trend'), pct(s.trend)],
        [t('detail.days'), String(s.days)],
        [t('detail.vendor'), moneyShort(detail.vendor, t)],
      ];
      const chips = [];
      if (detail.resale) chips.push([`${t('detail.turn')} ${moneyShort(detail.resale.profit, t)}`, 'wm-pos']);
      if (detail.de) chips.push([`${t('detail.de')} ${moneyShort(detail.de.profit, t)}`, 'wm-pos']);
      if (detail.vendorFlip) chips.push([`${t('detail.vendor')} ${moneyShort(detail.vendorFlip.profit, t)}`, 'wm-pos']);
      if (detail.craftCost != null) chips.push([`${t('detail.craftCost')} ${moneyShort(detail.craftCost, t)} · ${t('detail.craftProfit')} ${moneyShort(detail.craftProfit, t)}`, detail.craftProfit >= 0 ? 'wm-pos' : 'wm-neg']);
      return h('div', null, [
        h('div', { key: 'g', className: 'wm-stat-grid' }, stats.map(([k, v], index) => h('div', { key: index, className: 'wm-stat-box' }, [
          h('div', { key: 'k', className: 'k' }, k), h('div', { key: 'v', className: 'v' }, v),
        ]))),
        chips.length > 0 ? h('div', { key: 'c', className: 'wm-chips' }, chips.map(([label, cls], index) => h('span', { key: index, className: `wm-chip ${cls}` }, label))) : h('div', { key: 'n', className: 'wm-muted', style: { marginTop: 10, fontSize: 12 } }, t('detail.noOpportunity')),
        h('div', { key: 'ct', className: 'wm-section-title' }, t('detail.history')),
        h(Chart, { key: 'ch', rows: detail.history, t, height: large ? 240 : 160 }),
        detail.recipes?.length ? h('div', { key: 'r' }, [
          h('div', { key: 't', className: 'wm-section-title' }, t('detail.recipes')),
          ...detail.recipes.slice(0, 6).map((row) => h('div', { key: row.id, className: 'wm-recipe' }, [
            h(ItemAvatar, { key: 'a', name: row.productName, q: row.productQ, size: 20 }),
            h('span', { key: 'n', className: 'wm-item-name', style: { flex: 1 } }, row.recipeName),
            h('span', { key: 'p', className: row.profit >= 0 ? 'wm-pos' : 'wm-neg' }, moneyShort(row.profit, t)),
          ])),
        ]) : null,
      ]);
    }

    function Chart({ rows, t, height = 180 }) {
      const width = 620;
      const pad = { l: 52, r: 8, t: 8, b: 20 };
      if (!rows || rows.length === 0) return h('div', { className: 'wm-empty' }, t('detail.noData'));
      const min = Math.min(...rows.map((r) => r.low));
      const max = Math.max(...rows.map((r) => r.high));
      const span = Math.max(1, max - min);
      const x = (i) => pad.l + (rows.length === 1 ? (width - pad.l - pad.r) / 2 : i * (width - pad.l - pad.r) / (rows.length - 1));
      const y = (v) => height - pad.b - ((v - min) / span) * (height - pad.t - pad.b);
      const low = rows.map((r, i) => `${i === 0 ? 'M' : 'L'}${x(i).toFixed(1)},${y(r.low).toFixed(1)}`).join(' ');
      const high = rows.map((r, i) => `${i === 0 ? 'M' : 'L'}${x(i).toFixed(1)},${y(r.high).toFixed(1)}`).join(' ');
      const area = `${low} L${x(rows.length - 1).toFixed(1)},${y(min).toFixed(1)} L${x(0).toFixed(1)},${y(min).toFixed(1)} Z`;
      const grid = [0, 0.5, 1].map((k) => h('line', { key: k, className: 'grid', x1: pad.l, x2: width - pad.r, y1: pad.t + k * (height - pad.t - pad.b), y2: pad.t + k * (height - pad.t - pad.b) }));
      return h('svg', { className: 'wm-chart', viewBox: `0 0 ${width} ${height}`, role: 'img' }, [
        ...grid,
        h('text', { key: 'max', x: 4, y: pad.t + 4 }, moneyShort(max, t)),
        h('text', { key: 'min', x: 4, y: height - pad.b + 2 }, moneyShort(min, t)),
        h('text', { key: 'l', x: pad.l, y: height - 4 }, `D${rows[0].day}`),
        h('text', { key: 'r', x: width - pad.r, y: height - 4, textAnchor: 'end' }, `D${rows[rows.length - 1].day}`),
        h('path', { key: 'a', className: 'area', d: area }),
        h('path', { key: 'h', className: 'high', d: high }),
        h('path', { key: 'l2', className: 'low', d: low }),
        ...rows.map((r, i) => h('circle', { key: i, className: 'dot', cx: x(i), cy: y(r.low), r: 2.2 })),
      ]);
    }

    function SettingsModal({ t, settings, onClose, onSave }) {
      const [form, setForm] = useState({ ...settings });
      const set = (key, value) => setForm((prev) => ({ ...prev, [key]: value }));
      const number = (key, value) => set(key, Number(value) || 0);
      return h('div', { className: 'wm-modal-overlay', onClick: onClose }, h('div', {
        className: 'wm-modal', onClick: (e) => e.stopPropagation(),
      }, [
        h('h2', { key: 'h' }, t('settings.title')),
        h('div', { key: 'w', className: 'row' }, [h('label', null, t('settings.window')), h('input', { type: 'number', min: 7, max: 90, value: form.window, onChange: (e) => number('window', e.target.value) })]),
        h('div', { key: 'd', className: 'row' }, [h('label', null, t('settings.minDays')), h('input', { type: 'number', min: 1, max: 30, value: form.minDays, onChange: (e) => number('minDays', e.target.value) })]),
        h('div', { key: 'dc', className: 'row' }, [h('label', null, t('settings.discount')), h('input', { type: 'number', min: 0, max: 90, value: form.discount, onChange: (e) => number('discount', e.target.value) })]),
        h('div', { key: 'p', className: 'row' }, [h('label', null, t('settings.minProfit')), h('input', { type: 'number', min: 0, step: '0.1', value: form.minProfit / 10000, onChange: (e) => set('minProfit', Math.round((Number(e.target.value) || 0) * 10000)) })]),
        h('div', { key: 'r', className: 'row' }, [h('label', null, t('settings.minROI')), h('input', { type: 'number', min: 0, max: 1000, value: form.minROI, onChange: (e) => number('minROI', e.target.value) })]),
        h('div', { key: 'mp', className: 'row' }, [h('label', null, t('settings.minPrice')), h('input', { type: 'number', min: 0, step: '0.1', value: form.minPrice / 10000, onChange: (e) => set('minPrice', Math.round((Number(e.target.value) || 0) * 10000)) })]),
        h('div', { key: 'g', className: 'row' }, [h('label', null, t('settings.includeGear')), h('input', { type: 'checkbox', checked: form.includeGear, onChange: (e) => set('includeGear', e.target.checked) })]),
        h('div', { key: 'n', className: 'wm-muted', style: { fontSize: 12, marginTop: 8 } }, t('settings.note')),
        h('div', { key: 'a', className: 'actions' }, [
          h('button', { key: 'c', className: 'wm-btn', onClick: onClose }, t('cancel')),
          h('button', { key: 's', className: 'wm-btn primary', onClick: () => onSave(form) }, t('save')),
        ]),
      ]));
    }

    function CoinIcon({ size = 18, active }) {
      return h('svg', {
        viewBox: '0 0 24 24', width: size, height: size, 'aria-hidden': true,
        style: { display: 'block', color: active ? 'var(--dsw-alias-brand-primary)' : 'var(--dsw-alias-label-secondary)' },
      }, [
        h('circle', { key: 'c', cx: 12, cy: 12, r: 9, fill: 'none', stroke: 'currentColor', strokeWidth: 2 }),
        h('path', { key: 'p', d: 'M7 15l3-3 2 2 5-6', fill: 'none', stroke: 'currentColor', strokeWidth: 2, strokeLinecap: 'round', strokeLinejoin: 'round' }),
        h('path', { key: 'a', d: 'M14 8h3v3', fill: 'none', stroke: 'currentColor', strokeWidth: 2, strokeLinecap: 'round' }),
      ]);
    }

    return {
      inject: ['slots', 'locale'],
      apply(ctx) {
        const dict = (source) => flatten(source);
        ctx.effect(() => ctx.locale.register(NS, { zh: dict(zh), en: dict(en) }), 'wowmoney: dictionaries');
        const t = ctx.locale.bind(NS);

        ctx.slots.inject('main', () => ctx.slots.register({
          name: 'main',
          key: 'wowmoney',
          locale: NS,
          inject: () => ({ t }),
        }, () => h(App, { t })));

        ctx.slots.inject('sidebar.panellist', () => ctx.slots.register({
          name: 'sidebar.panellist',
          id: 'wowmoney',
          order: 2,
          label: () => t('nav'),
          locale: NS,
        }, (owner = {}) => h(CoinIcon, { size: owner.size ?? 18, active: owner.active })));
      },
    };
  },
});
