# CHANGELOG — 版本演進紀錄

本文件記錄 `townmakerAndroid` 自專案建立至目前版本的完整提交里程碑。總體未來規劃與待辦清單請參閱 [ROADMAP.md](ROADMAP.md)。

---

## v1.20.0（2026-12-30）

- **方向 1 — 戰術戰鬥深化：四大跨屬性元素反應、敵方元素護盾破盾與蓄力斷招／完美格擋反擊**（[elements.json](../data/elements.json) `schema_version: 2`、[combat_balance.json](../data/combat_balance.json) `schema_version: 6`、[enemies.json](../data/enemies.json) `schema_version: 4`、[combat_engine.gd](../scripts/core/combat_engine.gd)、[realm_generator.gd](../scripts/core/realm_generator.gd)、[audio_manager.gd](../scripts/autoload/audio_manager.gd)、[combat_vfx.gd](../scripts/ui/combat_vfx.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)、[tower_placeholder.gd](../scripts/ui/tower_placeholder.gd)、[realm_canvas.gd](../scripts/world/realm_canvas.gd)、[realm_placeholder.gd](../scripts/ui/realm_placeholder.gd)、[tactical_guide_modal.gd](../scripts/ui/tactical_guide_modal.gd)）：
  - **四大跨屬性元素反應連鎖**：新增 **`🔥爆燃（火×毒／木×燃）`**、**`💧蒸發（水×燃／火×濕）`**、**`🌿蔓生（木×濕凍／水×毒，保留冰凍；禁回血則轉護盾）`** 與 **`🪨結晶（土×任一元素異常，保留冰凍並額外削盾 +2）`**，支援聖印反應增傷、回魔（`reaction_refund_mp`）與冷卻縮減（`reaction_cd_reduce`）。
  - **敵方元素護盾破盾**：4 大主塔頭目（5F 木 3／10F 水 4／15F 火 4／20F 土 5，二階轉火補 4 格）與秘境菁英（2 格）／小黃王（4 格）配置元素護盾（有盾 `0.55×` 減傷；弱點削 2、中性削 1、同屬 0），擊碎時造成 `12%` MaxHP 額外傷、**暈眩 1T＋易傷 +35% 2T**。
  - **蓄力大招預告、斷招反噬與完美格擋反擊**：4 大頭目、4 隻中階精英怪（棘甲衛士／霜泉怨靈／熔甲騎士／玄武岩哨兵）與秘境菁英／小黃王定期蓄力重擊；遭受**冰凍或破盾**即斷招反噬 `14%` MaxHP，以**防禦架勢**接招則觸發 **`0.65×` 完美反擊＋`+10 MP`**。
  - 補齊 `reaction` / `shield_break` / `charge_warn` 程序音效（嚴守 `LOOP_DISABLED` 紅線）與特效色盤、主塔按鈕反應與破盾預覽、`防禦(完美反擊!)` 提示、秘境畫布護盾格點與閃爍 `⚡蓄力!` 標記，以及修復 `tower_placeholder.gd` 第 801 行未跳脫百分比字串格式化警告（`45%%`）。
- **方向 2 — 留存構築循環：隨機秘境三選一局內聖印（Run Boons）與家園冒險懸賞板（Bounty Board）**（[realm_boons.json](../data/realm_boons.json) `schema_version: 1`、[bounties.json](../data/bounties.json) `schema_version: 1`、[realm_boon_system.gd](../scripts/core/realm_boon_system.gd)、[bounty_system.gd](../scripts/core/bounty_system.gd)、[realm_boon_modal.gd](../scripts/ui/realm_boon_modal.gd)、[data_db.gd](../scripts/autoload/data_db.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[homeland_placeholder.gd](../scripts/ui/homeland_placeholder.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - **秘境三選一局內聖印**：實裝 18 張構築聖印（5 大流派、普通／稀有／史詩權重隨層數提升），於深潛新層與 `5F+` 檢查點起跳時彈出橫式 3 欄 `RealmBoonModal`（支援每局 `1` 次重抽、`略過並回復 20% HP` 與頂列 `✦ 選擇聖印` 重開），單局有效、離場記入 `run_stats` 與結算戰報後清空。
  - **家園冒險懸賞板**：實裝 16 張輪替契約（8 張主塔／工坊通用、8 張終局秘境／惡夢，解鎖秘境前不派發秘境單），同時掛出 3 張並於頂列 `📜懸賞(N)` 與 `🏘領地` 總覽顯示可領紅點；進度隨實戰與鍛造即時累計，每完成 `3` 單額外贈 **`+15` 星鑽＋隨機功能卡 ×1**，支援 **`35` 金幣**刷新未完成契約與滿輪自動補發。
  - **存檔遷移**：`GameState.from_save_dict()` 自動補齊 `player.bounties`、`player.stats_log` 新計數鍵與 `realm.active_boons` / `pending_boon_choices` / `boon_rerolls_left` / `checkpoint_boon_offered`。
- 驗證：44 份 JSON、無頭匯入（含 `realm_boon_system.gd.uid`、`bounty_system.gd.uid`、`realm_boon_modal.gd.uid`）、全 6 套測試共 **`2,151`** 項檢查通過（`test_polish_v1.gd` **`1,408`** 項）；`V1200_SMOKE_OK` 全 5 場景＋新彈窗 `--verbose` 零 `ObjectDB` 洩漏、零警告、零錯誤；`--quit-after 3` 零洩漏。

## v1.19.0（2026-12-29）

- **固定主塔／惡夢主塔 20F 通關榮耀慶祝總覽彈窗（`TowerClearModal`）**（[tower_clear_modal.gd](../scripts/ui/tower_clear_modal.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[scene_router.gd](../scripts/autoload/scene_router.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)、[tower_placeholder.gd](../scripts/ui/tower_placeholder.gd)）：
  - `GameState.settle_tower_enemy_victory()` 新增回傳 `cleared_tower_20f` 與 `first_tower_20f_clear` 旗標，並新增 `build_tower_clear_summary()` 彙整通關勇者等級、屬性、啟動大天賦、套裝共鳴、累計擊殺／掃蕩次數、遺物／居民／圖鑑進度與星鑽。
  - 擊敗 20F 終極頭目「穹岩古王」返回主塔後自動彈出 **`TowerClearModal`**：普通首通完整突顯解鎖 **① 無盡隨機秘境（每 5 層檢查點＋逆向環境掉寶）** 與 **② 惡夢主塔 NG+（高裝等＋星鑽／功能卡加碼）**，提供 **`🏡 返回家園開啟秘境`**、**`🔥 立即挑戰惡夢主塔`** 與 `留在 20F` 快捷操作；惡夢 20F 通關則切換為赤紅制霸風格與終局精通指引。
- **非阻塞掉寶即時比對浮卡（`LootDropBanner`）與戰鬥結算裝備評比**（[loot_drop_banner.gd](../scripts/ui/loot_drop_banner.gd)、[loot_generator.gd](../scripts/core/loot_generator.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)、[tower_placeholder.gd](../scripts/ui/tower_placeholder.gd)、[realm_placeholder.gd](../scripts/ui/realm_placeholder.gd)）：
  - 無頭核心新增 `LootGenerator.compare_equipment_against_equipped()` 與 `GameState.compare_equipment_to_worn()`：自動比對現穿裝備（飾品優先對比空槽或裝評較低槽位），計算 `score_delta`、`is_upgrade`、`can_equip_now`（等級鎖定提醒）、`S+～C` 品質評等與最高詞綴階級。
  - 新增共用無洩漏右下角浮卡 `LootDropBanner`（7.5 秒自動收合、不遮擋左下 `IsoDPad`、支援 Android 返回鍵）：主塔單怪／整層清掃掉落惡夢裝備時支援 **`⚡ 立即穿戴`**；秘境擊殺掉落與奇遇事件獲得裝備（`resolve_realm_event_choice()` 新增回傳 `dropped_equipment`）則顯示待結算比對與 **`查看儲物`** 入口（嚴守探索中禁換裝規則）。
  - 主塔獨立戰鬥勝利結算頁（`CombatResultOverlay`）同步顯示惡夢掉落裝備的戰力升降與屬性差值摘要。
- **鐵匠鋪背包智慧排序、方格 `▲` 升級角標與批次分解精準預覽**（[loot_generator.gd](../scripts/core/loot_generator.gd)、[equipment_grid_ui.gd](../scripts/ui/equipment_grid_ui.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 新增 `LootGenerator.sort_equipment_indices()` 支援 **5 種排序模式循環切換（預設／裝評↓／品質↓／裝等↓／稀有↓）**，不異動原背包陣列且保留正確原始索引供選取、穿戴、鎖定與分解。
  - `EquipmentGridUI.make_item_grid_tile()` 新增薄荷綠 **`▲Lv.X`** 升級角標（僅於可穿戴且裝評優於現裝之背包格顯示，不與 `★T1`／`◆T2`／`⭐鎖` 角標衝突）。
  - 新增 `GameState.preview_salvage_batch()`：於鐵匠鋪「分解普通／分解藍白」二次確認前精準顯示預計回收件數、金幣、石材、隨機靈碎數，以及已受保護的 `⭐收藏鎖定` 與高階裝備數量。
- 驗證：42 份 JSON、無頭匯入（含 `tower_clear_modal.gd.uid`、`loot_drop_banner.gd.uid`）、全 6 套測試共 **`2,078`** 項檢查通過（`test_polish_v1.gd` **`1,335`** 項）；`V1190_SMOKE_OK` 全 5 場景＋新元件 `--verbose` 零 `ObjectDB` 洩漏、零警告、零錯誤。

## v1.18.0（2026-12-29）

- **完整遊戲主標題畫面、3 槽位多存檔與全域系統設定**（[main_entry.gd](../scripts/ui/main_entry.gd)、[save_manager.gd](../scripts/autoload/save_manager.gd)、[scene_router.gd](../scripts/autoload/scene_router.gd)、[audio_manager.gd](../scripts/autoload/audio_manager.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 啟動 App 改為進入正式**主標題畫面**（程序繪製黃昏星辰天幕、魔塔剪影與村莊立繪），提供 **`▶ 繼續冒險`**、**`✦ 建立新存檔`**、**`📂 讀取／管理存檔（3 槽位）`** 與 **`⚙ 系統設定`**；支援 Android 返回鍵與雙次確認刪除存檔。
  - `SaveManager` 升級為 **3 槽位獨立存檔（`save_slot_0～2.json`，各維護 `.bak` 滾動備份）**，透過 `user://save_meta.json` 記錄最後遊玩槽位並於存檔中寫入 `saved_at` 時間戳、等級、最高主塔層數與秘境最高層摘要；標題畫面切背景時不會誤覆蓋現有進度。
  - `AudioManager` 持久化全域 `default_combat_speed` 至 `user://settings.json`；家園「設定」分頁新增目前槽位顯示、`🏠 返回標題（切換存檔）` 與新手引導橫幅開關。
- **隨機秘境 20F 通關解鎖門檻與每 5 層起始檢查點**（[realm_rules.json](../data/realm_rules.json) `schema_version: 7`、[game_state.gd](../scripts/autoload/game_state.gd)、[scene_router.gd](../scripts/autoload/scene_router.gd)、[homeland_placeholder.gd](../scripts/ui/homeland_placeholder.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 新增 `require_tower_clear: true`：玩家須先擊敗固定主塔 20F 終極頭目 **`boss_cavern_monarch`（穹岩古王）** 才能開啟隨機秘境（與惡夢主塔 NG+ 同步解鎖）；未解鎖時家園頂部顯示 **`🔒秘境`** 並提示目前主塔通關進度。
  - 新增 `checkpoint_interval: 5`：依歷史最佳秘境層數 `best_realm_floor` 自動解鎖 **`1F / 5F / 10F / 15F / 20F...`** 起始檢查點；於家園「隨機秘境預覽卡」可直接點選已解鎖起跳層數（並標示下一個檢查點解鎖門檻），避免重複刷前期低層。
- **嚴格「破防＋承傷存活」主塔掃蕩規則**（[combat_engine.gd](../scripts/core/combat_engine.gd)、[tower_placeholder.gd](../scripts/ui/tower_placeholder.gd)）：
  - 重寫 `CombatEngine.simulate_quick_sweep()` 與 `simulate_floor_quick_sweep()`：掃蕩門檻改為必須同時滿足 **(1) 勇者攻擊力嚴格大於怪物防禦力（`hero_atk > enemy_def`）**（否則回傳 `cannot_pierce_def`），以及 **(2) 確定性戰鬥模擬下勝後剩餘生命至少 `>= 1 HP`（`hp_cost < orig_hp`，防禦低於敵攻時必須承受得起累積扣血，否則回傳 `cannot_survive_damage`）**；整層批次掃蕩採依序連續扣血精算，絕不因掃蕩致死，頭目仍維持禁止掃蕩。
- **三階天賦樹重構（小天賦／中天賦／大天賦）**（[talent_tree.json](../data/talent_tree.json) `schema_version: 4`、[talent_calc.gd](../scripts/core/talent_calc.gd)、[talent_tree_canvas.gd](../scripts/world/talent_tree_canvas.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 保留全部 53 節點 ID 與四象限交聯閉環拓撲，初始天賦點收斂為 `3` 點並明確定調三階定位：**小天賦（`minor`，23 點，半徑 `14px`）**提供精簡基礎加成（如屬性 `+2`、傷害 `+2%`、攻／防 `+2`）；**中天賦（`notable`，20 點，菱形半徑 `22px`）**提供顯著流派強化（如暴率相對 `+10%～+12%`、連擊／吸血／閃避反擊）；**大天賦（`keystone`，9 點，雙環大星半徑 `31px`）**提供高倍率或改變戰鬥規則之質變核心；星盤新增三階圖例，詳情與統計列顯示 `小X・中Y・大Z`。
- **全局怪物強化與角色／裝備成長曲線重平衡**（[combat_balance.json](../data/combat_balance.json) `schema_version: 5`、[enemies.json](../data/enemies.json) `schema_version: 3`、[affixes.json](../data/affixes.json) `schema_version: 5`、[realm_rules.json](../data/realm_rules.json) `schema_version: 7`、[realm_generator.gd](../scripts/core/realm_generator.gd)）：
  - 調升 16 種怪物與 4 大頭目基礎攻防血量（保留 Lv.1 新手對 1F 森林樹妖可穩定破防通關）、強化主塔層數成長（`HP +11% / ATK +8% / DEF +6%`、詞綴倍率 `+4%/F`）、強化惡夢主塔（`1.75 / 1.50 / 1.40`）與終局秘境起始倍率（`base 1.40 / 1.32 / 1.25`，每層 `+22% / +16% / +11%`）。
  - 收斂角色升級曲線（`45 + 35×(Lv-1)`、`HP+11 / MP+4 / ATK+2 / DEF+1`、每 3 級速 +1）、四大屬性每點轉換率（`STR` 攻 `1.2`／`AGI` 閃 `0.5%`・暴增 `2.5%`／`INT` 傷 `0.7%`／`VIT` 血 `9`・防 `0.6`）、技能升級（`+0.10/Lv`）與裝備等級／`T1～T5` 詞綴倍率（`base_stat_per_level: 0.065`、`affix_scale_per_level: 0.035`）。
- **資料驅動 8 步驟漸進式新手冒險引導（`TutorialGuide`）**（[tutorial_quests.json](../data/tutorial_quests.json) `schema_version: 1`、[tutorial_guide.gd](../scripts/core/tutorial_guide.gd)、[data_db.gd](../scripts/autoload/data_db.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[homeland_placeholder.gd](../scripts/ui/homeland_placeholder.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 依序引導「認識鐵匠鋪 → 主塔首戰 → 點亮三階天賦 → 鍛造／洗鍊裝備 → 擊敗 5F 頭目 → 征服 20F 解鎖秘境 → 佈置逆向環境設施 → 初探無盡秘境」共 8 步，每步提供戰術提示、`前往 ▶` 捷徑與實用獎勵（金幣／藥水／材料／洗鍊功能卡／星鑽），於家園上方以可隱藏橫幅動態呈現（建造模式自動收合，舊存檔自動溯及已完成進度）。
- 驗證：42 份 JSON、無頭匯入（含 `tutorial_guide.gd.uid`）、全 6 套測試共 **`2,036`** 項檢查通過（`test_polish_v1.gd` **`1,293`** 項）；`V1180_SMOKE_OK` 全 5 場景（標題／家園／主塔／戰鬥／秘境 10F 起跳）`--verbose` 零 `ObjectDB` 洩漏、零警告、零錯誤。

## v1.17.0（2026-12-29）

- **全套流派構築預設升級（裝備＋天賦＋屬性＋4 招技能一鍵同步切換）**（[game_state.gd](../scripts/autoload/game_state.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - `GameState.save_build_preset()` 與 `apply_build_preset()` 升級為同步保存／還原四格穿戴裝備參照（`equipment_refs`，優先依 `uid` 精確匹配、向下相容舊裝備 `item_id` 退回匹配並維持總件數 100% 守恆），且**先還原裝備再還原技能槽**，確保切換武器（如獵影長弓 ⇄ 堡壘戰鎚）時對應裝備專屬技（穿心連矢／壁壘盾擊等）同步完整恢復；若預設裝備已售出或分解則優雅通報缺件並保留現裝防裸奔。
  - 天賦石碑預設卡新增「裝備摘要」，**鐵匠鋪背包頁亦同步加入精簡「流派快切」列**，無須往返天賦石碑即可一鍵切換主塔攻堅／秘境速刷全套配置。
- **裝備詞綴品質評等（`S+ / S / A / B / C`）與區間 Roll 百分比／`MAX!` 檢視**（[loot_generator.gd](../scripts/core/loot_generator.gd)、[equipment_grid_ui.gd](../scripts/ui/equipment_grid_ui.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 無頭核心新增 `LootGenerator.compute_affix_roll_ratio()` 與 `evaluate_equipment_roll_quality()`：綜合 T 階級與區間 Roll 進度評定 **`S+（神品）～C（常品）`**，並自動給出神聖重骰建議（`✦ 適合神聖重骰`／`✨ 區間近頂值`）。
  - 鐵匠鋪、主塔戰鬥儲物與秘境儲物詳情統一顯示 **`評等【S+ 神品 96%】`** 與各條詞綴 **`｜MAX!`／`｜75%`** 區間進度標註。
- **隨機秘境單局結算戰報卡與歷史最佳戰績榜**（[game_state.gd](../scripts/autoload/game_state.gd)、[realm_placeholder.gd](../scripts/ui/realm_placeholder.gd)、[homeland_placeholder.gd](../scripts/ui/homeland_placeholder.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 秘境進行期間即時紀錄 `realm.run_stats`（抵達最深層、通關層、總回合、擊殺／藍菁英／小黃王、奇遇次數、寶箱、EXP、星鑽、啟用詞條），結算返回家園自動彈出 **`RealmRunSummaryModal` 單局結算戰報卡**（含 ✨ 新紀錄標記、戰利品與入庫裝備列表、一鍵直達鐵匠鋪整裝）。
  - 新增持久化 `player.realm_records`（舊存檔無痛遷移），紀錄總出征／通關／撤退／陣亡次數、最高層、單場最多擊殺／最多小黃王與**最近 5 場詳細戰報**，於家園「圖鑑」頂部完整呈現。
- **雙模式戰鬥「戰術手冊」與家園「領地總覽」一鍵直達**（[tactical_guide_modal.gd](../scripts/ui/tactical_guide_modal.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)、[realm_placeholder.gd](../scripts/ui/realm_placeholder.gd)、[homeland_placeholder.gd](../scripts/ui/homeland_placeholder.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 新增共用無洩漏元件 `TacticalGuideModal`，於固定主塔戰鬥與隨機秘境頂列提供 **`ℹ 戰術手冊`**，資料驅動查閱目前出戰技能詳解（含實際耗魔／射程／連擊／必中／護盾）、場上即時狀態與 5 大異常規則（含潮濕→冰凍連段）、生效套裝共鳴、全局遺物與秘境本局奇遇增益。
  - 家園頂部新增 **`🏘領地`**（`overview` 分頁），一覽繁榮度、居民容量、環境權重與待領提醒（成就／繁榮星鑽／已完成委託一鍵領取），並提供全部核心功能建築之**一鍵直達入口**。
- 驗證：41 份 JSON、無頭匯入（含 `tactical_guide_modal.gd.uid`）、全 6 套測試共 **`1,995`** 項檢查通過（`test_polish_v1.gd` **`1,252`** 項）；`V1170_SMOKE_OK` 全四場景 `--verbose` 零 `ObjectDB` 洩漏、零警告、零錯誤。

## v1.16.0（2026-12-29）

- **主塔戰鬥敵方下回意圖與防禦減傷預告**（[combat_engine.gd](../scripts/core/combat_engine.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)）：
  - 無頭引擎新增 `CombatEngine.preview_enemy_intent()`：即時預估敵方下回合行動意圖（冰凍跳過 `0 傷`、普攻預期來傷、防禦減傷後來傷、暴擊來傷、命中附加異常機率與頭目半血二階覺醒血線預告），並在來傷大於等於勇者目前生命加護盾時亮紅警示 **`⚠ 致命威脅`**；防禦按鈕同步即時顯示 **`[降傷→X｜+8MP]`**。
- **固定主塔一鍵掃蕩本層弱怪（`⚡ 掃蕩弱怪(N)`）**（[combat_engine.gd](../scripts/core/combat_engine.gd)、[tower_placeholder.gd](../scripts/ui/tower_placeholder.gd)）：
  - 無頭引擎新增 `CombatEngine.simulate_floor_quick_sweep()`：自動過濾頭目、由弱到強連續模擬扣血並嚴守勝後剩餘 HP `>= 65%` 安全線；主塔頂列動態顯示 **`⚡ 掃蕩弱怪(N)`**，一鍵清剿本層可安全壓制之全部弱怪並共用 `GameState.settle_tower_enemy_victory()` 完整發放經驗、戰利品、惡夢掉落與成就計數。
- **鐵匠鋪裝備收藏鎖定（`⭐`）與一鍵最強配裝（`⚔ 一鍵最強配裝`）**（[loot_generator.gd](../scripts/core/loot_generator.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[equipment_grid_ui.gd](../scripts/ui/equipment_grid_ui.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 無頭核心新增 `LootGenerator.compute_equipment_power_score()` 計算單件裝備綜合戰力評分（底材、詞綴、稀有度、符文、元素灌注與裝備技能），於鐵匠鋪詳情顯示 **`裝評 X.X`**。
  - 新增 `GameState.toggle_equipment_favorite()` 支援穿戴與背包裝備收藏鎖定，方格角標顯示金星 **`⭐鎖`／`⭐`**，並在底層與 UI 雙重防呆阻擋出售、單件分解與一鍵批次分解誤刪。
  - 新增 `GameState.auto_equip_best_gear()`：嚴格遵守 `req_level <= player.level` 與非戰鬥限制，跨穿戴與背包自動選配綜合評分最高之武器、防具與雙飾品（確保總件數守恆、無裝備遺失且重複點擊冪等）。
- **圖鑑怪物狩獵統計與冒險生涯總覽**（[game_state.gd](../scripts/autoload/game_state.gd)、[realm_placeholder.gd](../scripts/ui/realm_placeholder.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 新增持久化 `player.bestiary_kills`（舊存檔無痛遷移），自動累計固定主塔（含掃蕩）與隨機秘境每種怪物之擊殺數；圖鑑頂部新增 **冒險生涯總覽卡**（累計擊殺、圖鑑解鎖／精通進度、主塔／秘境最高紀錄與掃蕩／奇遇／鍛造次數），各怪物條目顯示 **`？未遭遇`／`✓已遭遇(N殺)`／`★精通(≥10殺)`** 與頭目二階提示。
- 驗證：41 份 JSON、無頭匯入、全 6 套測試共 **`1,955`** 項檢查通過（`test_polish_v1.gd` **`1,212`** 項）；`V1160_SMOKE_OK` 全四場景 `--verbose` 零 `ObjectDB` 洩漏、零警告、零錯誤。

## v1.15.0（2026-12-28）

- **16 項資料驅動里程碑成就系統**（[achievements.json](../data/achievements.json) `schema_version: 1`、[achievement_system.gd](../scripts/core/achievement_system.gd)、[data_db.gd](../scripts/autoload/data_db.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[homeland_placeholder.gd](../scripts/ui/homeland_placeholder.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 橫跨 4 大分類（主塔征途、秘境探索、家園建設、流派養成）共 **16 項里程碑**，結合即時遊戲進度與持久化計數器 `player.stats_log`（累計擊殺、秘境奇遇次數、鍛造／洗鍊／淬鍊次數、主塔掃蕩次數）自動溯及既往進度，舊存檔無痛遷移。
  - 家園頂部新增 **`🏆成就(N)`** 即時可領紅點鈕，成就面板支援分類篩選、進度條、單筆領獎與 **`✨ 一鍵全領`**，免費發放星鑽、金幣與裝備洗鍊功能卡（鎖定洗鍊卡／神聖重骰卡／昇華升階卡）。
- **鐵匠鋪裝備淬鍊升等（`⬆ 淬鍊 Lv.X→Y`）**（[loot_generator.gd](../scripts/core/loot_generator.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 無頭核心新增 `LootGenerator.upgrade_equipment_level()` 與 `GameState.upgrade_equipment_level()`：消耗金幣／石材／木材（享鐵匠居民折扣）將穿戴或背包內的任意裝備（含翠綠套裝與橘傳說）提升 `iLv +1`，重新依等級公式強化底材基礎數值並**完整保留所有詞綴、符文、元素灌注與套裝屬性**；上限自動對齊目前勇者等級（最高 `iLv.30`），確保永不因升等無法穿戴。
- 驗證：41 份 JSON、無頭匯入（含 `achievement_system.gd.uid`）、全 6 套測試共 **`1,922`** 項檢查通過（`test_polish_v1.gd` **`1,179`** 項）；`V1150_SMOKE_OK` 全四場景 `--verbose` 零 `ObjectDB` 洩漏、零警告、零錯誤。

## v1.14.0（2026-12-28）

- **戰鬥演出倍速切換（`⚡ 1× 標準 / ⚡ 2× 疾速`）**（[game_state.gd](../scripts/autoload/game_state.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)、[realm_placeholder.gd](../scripts/ui/realm_placeholder.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 新增持久化設定 `player.settings.combat_speed`（舊存檔安全遷移預設 `1×`），於主塔戰鬥頂列、秘境頂列與系統設定皆可隨時一鍵切換，雙模式計時器與揮擊補間同步套用 `get_combat_speed_scale()`（`1.0`／`0.5`）。
- **固定主塔弱怪一鍵掃蕩（`⚡ 一鍵掃蕩`）與共用主塔結算**（[combat_engine.gd](../scripts/core/combat_engine.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[tower_placeholder.gd](../scripts/ui/tower_placeholder.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)）：
  - 無頭引擎新增 `CombatEngine.simulate_quick_sweep()`：禁止頭目掃蕩，以確定性保守普攻模擬（勇者不依賴運氣暴擊與閃避、套用開戰遺物）判定勝後剩餘 HP `>= 65%` 時開放一鍵掃蕩；抽離共用 `GameState.build_tower_enemy_unit()` 與 `GameState.settle_tower_enemy_victory()`，確保手動戰鬥與掃蕩共享完全一致的掉落、經驗、惡夢高裝等裝備與委託結算。
- **主塔戰鬥按鈕即時傷害／護盾預覽**（[combat_engine.gd](../scripts/core/combat_engine.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)）：
  - 無頭引擎新增 `CombatEngine.preview_action_damage()`，主塔普通攻擊與全部主動技能按鈕即時顯示預期非暴擊傷害（含多段 `2×N`、狀態追擊 `⚡`、命中護盾 `盾+X` 與支援回血／護盾量）。
- **隨機秘境奇遇與地圖裝置詞條擴充**（[realm_events.json](../data/realm_events.json) `schema_version: 2`、[realm_rules.json](../data/realm_rules.json) `schema_version: 6`、[realm_map_device.gd](../scripts/core/realm_map_device.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[realm_placeholder.gd](../scripts/ui/realm_placeholder.gd)）：
  - 事件房由 5 種擴充至 **8 種**：新增 **古鍛造鐵砧**（研磨兵刃／銘刻會心／拆解爐心）、**暗影試煉之鏡**（獻血換連擊＋閃避／回魔＋暴傷／擊碎拿星鑽）、**鍍金秘藏祭壇**（60G 抽高機率翠綠套裝／虔誠祈取保底功能卡／搬金磚）。
  - 地圖裝置詞條由 6 種擴充至 **8 種**：新增 **套裝獵手（`set_hunter`）**（大幅提升裝備掉率與翠綠套裝機率）與 **秘寶卡匣（`card_vault`）**（額外 +1 寶箱、洗鍊功能卡掉率 +18%）。
- 驗證：40 份 JSON、無頭匯入、全 6 套測試共 **`1,902`** 項檢查通過（`test_polish_v1.gd` **`1,159`** 項）。

## v1.13.0（2026-12-28）

- **5 招全新武器專屬主動技能（`9 → 14` 招）與無頭多段／必中／命中獲盾機制**（[skills.json](../data/skills.json) `schema_version: 3`、[items.json](../data/items.json) `schema_version: 4`、[recipes.json](../data/recipes.json) `schema_version: 2`、[combat_engine.gd](../scripts/core/combat_engine.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)、[realm_placeholder.gd](../scripts/ui/realm_placeholder.gd)）：
  - 為 `v1.6.0` 新增的 5 把自由元素武器補齊專屬技能：**奧術風暴**（奧術法杖：對任意異常目標倍率 +35%）、**穿心連矢**（獵影長弓：必中不可閃避＋額外暴率 +25%）、**幻影雙連斬**（雙影匕首：連續 2 段打擊）、**血怒狂劈**（狂戰巨斧：自帶額外 +20% 吸血＋對破甲目標追擊 +35%）、**壁壘盾擊**（堡壘戰鎚：攻擊同時獲得護盾 +28，隨技能等級成長）。
- **獨立 D2 式翠綠「套裝（`set`）」稀有度、7 大套裝共鳴、24 詞綴與 10 傳說**（[affixes.json](../data/affixes.json) `schema_version: 4`、[sets.json](../data/sets.json) `schema_version: 2`、[loot_generator.gd](../scripts/core/loot_generator.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[equipment_grid_ui.gd](../scripts/ui/equipment_grid_ui.gd)）：
  - 正式實作獨立翠綠 **`set`（`#66BB6A`）** 稀有度（固定 2 條專屬詞綴＋1 條隨機詞綴、批次分解藍白絕不誤刪、方格顯示翠綠 `✦套` 角標、8 件命名套裝範本）；新增 3 套跨界裝備套裝（**影舞絕殺**、**符文壁壘**、**瘟疫秘典**，`4 → 7` 套）、5 條跨界新詞綴（連擊／荊棘／暴擊護盾／狀態增傷／防禦獲盾，`19 → 24` 條）與 4 件新傳說武器（**星隕獵弓**、**夜影雙牙**、**噬血戰斧**、**星穹權杖**，`6 → 10` 件）。
- 驗證：40 份 JSON、無頭匯入、全 6 套測試共 **`1,874`** 項檢查通過（`test_polish_v1.gd` **`1,131`** 項）。

## v1.12.0（2026-12-28）

- **53 節點四象限跨界交聯天賦星盤**（[talent_tree.json](../data/talent_tree.json) `schema_version: 3`、[talent_calc.gd](../scripts/core/talent_calc.gd)）：
  - 保留全部既有 29 個節點 ID 向下相容，擴充至 **`53` 節點**（`1` 起點＋`23` 一般＋`20` 顯著＋**`9` 核心大點**）：四大主分支各新增 3 個深化特色節點，並建立 **4 條跨分支交聯橋樑**（北・狂戰⇄磐石、西・狂戰⇄迅影、東・磐石⇄秘法、南・迅影⇄秘法）與 **4 個跨界核心大點**（`不屈戰神`、`血影反擊`、`魔導壁壘`、`厄運編織`），使移除起點後的 52 個節點完全連成單一閉環。
  - `TalentCalc` 新增 BFS 連通性安全單點退點（`can_deallocate`）、多起點最短路徑預覽（`find_shortest_path`，同距離優先沿既有流派走跨界橋）、跨界連線辨識（`is_cross_branch_edge`）與已啟動核心查詢（`get_active_keystones`）。
- **8 項全新無頭天賦戰鬥機制（主塔與秘境 `CombatEngine` 共用）**（[combat_engine.gd](../scripts/core/combat_engine.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[data_db.gd](../scripts/autoload/data_db.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)、[realm_placeholder.gd](../scripts/ui/realm_placeholder.gd)）：
  - 實作 **疾速連擊天賦加成**（`double_strike_bonus`，上限放寬至 65%）、**荊棘反傷**（`thorns_reflect_ratio`）、**閃避反擊**（`dodge_counter_ratio`）、**暴擊護盾**（`crit_shield_gain`）、**防禦額外獲盾**（`shield_on_defend`）、**異常目標增傷**（`status_damage_bonus`）、**技能耗魔減免**（`skill_mp_discount`）、**必中／禁暴**（`cannot_be_dodged` / `disable_crit`）與 **全元素增傷**（`all_elem_dmg`），完整接入主塔戰報／飄字、秘境反殺結算獎勵與技能按鈕折抵後 MP 顯示。
- **天賦星盤互動體驗與 3 組流派構築預設升級**（[talent_tree_canvas.gd](../scripts/world/talent_tree_canvas.gd)、[touch_scroll_container.gd](../scripts/ui/touch_scroll_container.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - `TalentTreeCanvas` 升級為 `1760×1040` 可雙指捏合／滾輪縮放（`54%～185%`）與單指拖曳平移星盤，支援金色虛線跨界橋光軌、分支篩選高亮、發光青色最短路徑步驟預覽、`沿路點亮 (N點)` 與 `退回此點`；`TouchScrollContainer` 新增 `handles_own_drag` 子畫布防搶手勢保護。
  - 天賦石碑介面改為雙子分頁（`交聯天賦星盤`／`技能・流派預設・遺物`），新增 **3 組流派構築預設**（`player.build_presets`，一鍵同步儲存／切換天賦＋四大屬性配點＋4 招主動技能槽，舊存檔自動遷移），並同步強化人物進階屬性面板完整顯示跨界數值與已啟動核心大點。
- 驗證：40 份 JSON、無頭匯入、全 6 套測試共 **`1,875`** 項檢查通過（`test_polish_v1.gd` **`1,132`** 項）；`V1120_SMOKE_OK` 零 `ObjectDB` 洩漏、零警告、零錯誤。

## v1.11.0（2026-12-28）

- **家園 90° 四向視角旋轉（`0° / 90° / 180° / 270°`）**（[iso_grid.gd](../scripts/world/iso_grid.gd)、[homeland_canvas.gd](../scripts/world/homeland_canvas.gd)、[homeland_placeholder.gd](../scripts/ui/homeland_placeholder.gd)）：
  - 無頭幾何核心 `IsoGrid` 新增 `rotate_grid_vec()` / `rotate_grid_cell()` / `unrotate_grid_cell()` 嚴格可逆雙射轉換，並由 `HomelandCanvas` 委派使用；重寫繪製深度排序、圍界樹木前排標記、建築／道路／居民座標渲染與 `_screen_to_cell()` 螢幕點擊反算，確保任意角度皆可精準點擊、建造、鋪路與拖曳換位。
  - 家園右下角新增獨立視角控制列（`⟲` / 當前角度 `0°～270°` / `⟳`），點擊 `重設` 可一鍵復位縮放與 `0°` 視角。
- **家園建築水平鏡像翻轉（`flip_h`）與存檔持久化**（[sprite_library.gd](../scripts/world/sprite_library.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[homeland_canvas.gd](../scripts/world/homeland_canvas.gd)、[homeland_placeholder.gd](../scripts/ui/homeland_placeholder.gd)）：
  - `SpriteLibrary.draw_bottom_aligned()` 新增 `flip_h: bool = false` 支援以底座中心水平鏡像繪製立繪（含炊煙與裝飾偏移同步鏡像）；`GameState` 擴充 `place_homeland_object(..., flip_h)`、`toggle_homeland_object_flip()` 與 `toggle_homeland_object_flip_at()`，並將 `flip_h` 持久化於 `homeland.placed_objects`（舊存檔無欄位預設 `false` 向下相容）。
  - 建造模式工具列新增 **`⇄ 翻轉建築朝向`**（青色選取框高亮，點擊既有建築任意佔格即時切換朝向並防誤觸拖曳）；奇數次 `90° / 270°` 視角旋轉時自動連動異或（XOR）翻轉，使門面自然順應旋轉後的街道方向。
- **家園「透視（X-Ray）」半透明建造輔助**（[homeland_canvas.gd](../scripts/world/homeland_canvas.gd)、[homeland_placeholder.gd](../scripts/ui/homeland_placeholder.gd)）：
  - 右下角視角列新增 **`透視`** 切換鈕，開啟後既有建築淡化為半透明（`alpha 0.34`）、前方外圈圍界樹淡化（`alpha 0.22`），即使不旋轉視角也能看清建築後方與角落空地；一般進入建造模式亦會自動微幅淡化前排圍界樹（`alpha 0.48`）減少邊角遮擋。
- 驗證：40 份 JSON、無頭匯入、全 6 套測試共 **`1,840`** 項檢查通過（`test_polish_v1.gd` **`1,097`** 項）；`V1110_SMOKE_OK` 零 `ObjectDB` 洩漏、零警告、零錯誤。

## v1.10.0（2026-12-28）

- **主塔 4 大頭目半血第二階段機制**（[enemies.json](../data/enemies.json) `schema_version: 2`、[combat_engine.gd](../scripts/core/combat_engine.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)、[tower_placeholder.gd](../scripts/ui/tower_placeholder.gd)）：
  - 無頭引擎新增 `CombatEngine.check_and_trigger_boss_phase2()`（每場戰鬥 HP 首次降至 `<= 50%` 時觸發一次），實作 5F 翡翠樹衛「古木覺醒」（護盾 +35、回血 12%、ATK ×1.20、劇毒×2）、10F 深泉水魔「深淵怒潮」（護盾 +50、ATK ×1.22、潮濕×1）、15F 熔核炎像「熔核過載」（護盾 +45、ATK ×1.28、暴率 +15%、燃燒×2）、20F 穹岩古王「古王霸域」（護盾 +85、ATK ×1.25、DEF ×1.20、**元素由土轉為火並同步更新抗性**、破甲×1）。
  - 戰鬥中觸發時提供專屬狂暴橫幅飄字、元素特效、震動與戰報演出，並於敵人情資檢視彈窗預告二階效果（同時修復 `on_hit_status` 異常狀態名稱讀取鍵 `id`）。
- **惡夢主塔（NG+ 高難度重刷模式）**（[combat_balance.json](../data/combat_balance.json) `schema_version: 4`、[enemy_scaler.gd](../scripts/core/enemy_scaler.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[tower_canvas.gd](../scripts/world/tower_canvas.gd)、[tower_placeholder.gd](../scripts/ui/tower_placeholder.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)）：
  - 通關固定主塔 20F 擊敗 `boss_cavern_monarch` 後自動解鎖；惡夢樓層狀態（`nightmare_floor_deltas`）與最高層（`nightmare_unlocked_max_floor`）與普通主塔完全隔離，舊存檔自動遷移。
  - 主塔上方可隨時切換 `🔥惡夢主塔 / 🛡切回普通`，並支援二次確認 **`重置惡夢`** 重生 1～20F 怪物與寶箱（保留傳送點與背包）；`EnemyScaler.apply_nightmare_scaling()` 疊加 `HP ×1.65 / ATK ×1.45 / DEF ×1.35` 與 `+1` 不重複強化詞綴；擊殺獎勵 `EXP ×1.75 / 金 ×1.80 / 材 ×1.50`、一般怪 35%／頭目必掉稀有以上高裝等裝備（`iLv = 樓層 + 8`），頭目再加碼 `+10` 星鑽與 `+1` 張功能卡。
- **速度 `speed` 落地「疾速連擊」機制**（[combat_balance.json](../data/combat_balance.json)、[combat_engine.gd](../scripts/core/combat_engine.gd)、[combat_screen.gd](../scripts/ui/combat_screen.gd)、[realm_placeholder.gd](../scripts/ui/realm_placeholder.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 主塔與秘境共用 `CombatEngine.compute_double_strike_chance()`：普攻命中且目標存活時，依 `clamp(max(0, 攻速 - 10) × 1.5% + max(0, 攻速 - 防速) × 1.0%, 0%, 45%)` 觸發 `0.55×` 追加普攻（可暴擊與吸血、不遞迴），並同步於人物屬性面板、主塔資訊與雙模式戰報顯示 `⚡連擊`。
- **戰鬥與主塔 QoL 操作升級**：
  - 主塔戰鬥底部新增 **`↻ 重複上次行動`** 快捷鈕（記憶普攻／技能／防禦，技能冷卻或缺魔時自動安全降級為普攻）。
  - 主塔非戰鬥頂部新增 **`儲物空間`** 彈窗（採用 `EquipmentGridUI` + `TouchScrollContainer` + `tree_exited` 閉包清理），支援免返家園即時查看／穿戴／卸下裝備及飲用大小紅藍藥水。
- 驗證：40 份 JSON、無頭匯入、全 6 套測試共 **`1,804`** 項檢查通過（`test_polish_v1.gd` **`1,061`** 項）；`V1100_SMOKE_OK` 零 `ObjectDB` 洩漏、零警告、零錯誤。

## v1.9.0（2026-12-28）

- **裝備調整功能卡系統（原 `Q8`）**（[craft_cards.json](../data/craft_cards.json) `schema_version: 1`、[craft_card_system.gd](../scripts/core/craft_card_system.gd)、[loot_generator.gd](../scripts/core/loot_generator.gd)、[game_state.gd](../scripts/autoload/game_state.gd)、[homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
  - 新增 3 種功能卡：**鎖定洗鍊卡**（有卡時可消耗材料＋每條 1 張卡勾選多條詞綴留存、至少留 1 條重洗；無卡時僅能消耗材料全部重洗）、**神聖重骰卡**（保留詞綴與階級，於 `[tier_min, tier_max]` 區間內重骰數值）、**昇華升階卡**（藍／黃裝未滿詞綴時新增 1 條；已滿時隨機將 1 條未達 `T1` 詞綴升 1 階）。
  - 掉落與結算：固定主塔 Boss 必掉 1 張（[combat_screen.gd](../scripts/ui/combat_screen.gd)）；隨機秘境寶箱 12%、普通怪 2%、藍菁英 9%（雙屬 +4%）、小黃王 25%（雙屬 +10%）、封印寶庫成功 12%，比照裝備規則結算（通關／撤退 100% 帶回、陣亡遺失）；舊存檔自動遷移補齊 `player.craft_cards` 與 `realm.pending_loot.cards`。
- **全裝備格 `★T1`／`◆T2` 高階詞綴角標**（[equipment_grid_ui.gd](../scripts/ui/equipment_grid_ui.gd)）：新增 `get_best_affix_tier()` / `get_best_tier_badge()` 並統一鐵匠鋪與戰鬥／秘境儲物方格繪製，含 `T1` 詞綴顯示橘金 `★T1`、最高 `T2` 顯示亮紫 `◆T2`。
- **家園與主塔手機渲染效能統一最佳化**（[homeland_canvas.gd](../scripts/world/homeland_canvas.gd)、[tower_canvas.gd](../scripts/world/tower_canvas.gd)）：
  - `HomelandCanvas`：新增 `_rebuild_render_cache()`（快取 `PackedByteArray` 鋪地遮罩、預排序樹與建築清單、道路座標、居民資料、貼圖與拉霸色盤）、複用 `StyleBoxFlat`（消滅每幀物件配置）、加入視口裁切與待機 ~20 FPS 降頻（互動拖曳時恢復全速 60 FPS）。
  - `TowerCanvas`：新增 `_rebuild_floor_cache()` 預先算妥每隻怪物的 `EnemyScaler` 詞綴（徹底消滅 `_draw()` 每幀重新實例化 `EnemyScaler`）、補齊缺少的 `snap_camera_to_player()`、加入視口裁切與光環待機 ~16 FPS 降頻。
- 驗證：40 份 JSON、無頭匯入（含 `craft_card_system.gd.uid`）、全 6 套測試共 **`1,739`** 項檢查通過（`test_polish_v1.gd` **`996`** 項）；`V190_SMOKE_OK` 零 `ObjectDB` 洩漏、零警告、零錯誤。

## v1.8.0（2026-12-28）

- **修復天賦樹節點與連線不可見**（[talent_tree_canvas.gd](../scripts/world/talent_tree_canvas.gd)）：`min()` / `max()` 在 GDScript 4 不支援 `String` 型別，導致 `_draw()` 於繪製四象限背景與標籤後立即中斷；新增 `make_edge_key(a, b)` 以字典序（`a < b`）產生對稱連線鍵，完整恢復 29 個節點與連線繪製。
- **家園建築直接拖曳調整位置**（[game_state.gd](../scripts/autoload/game_state.gd)、[homeland_canvas.gd](../scripts/world/homeland_canvas.gd)、[homeland_placeholder.gd](../scripts/ui/homeland_placeholder.gd)）：新增 `get_homeland_move_block_reason()`、`can_move_homeland_object()` 與 `move_homeland_object()`（移動時排除自身舊佔格碰撞並自動重算環境權重）；建造模式下可直接拖曳既有建築換位，即時顯示綠／紅目標佔格框與半透明虛影預覽。
- **全介面觸控直滑捲動容器**（[touch_scroll_container.gd](../scripts/ui/touch_scroll_container.gd)）：新增 `TouchScrollContainer`（支援觸控／滑鼠按住按鈕上方直接上下或左右滑動、慣性減速、拖曳時取消按鈕誤觸與高層 `CanvasLayer` 遮擋判定），全面替換專案全部 **8 處** `ScrollContainer`（家園建造列與彈窗、主塔戰鬥技能列與儲物彈窗、秘境操作列與儲物彈窗）。
- **秘境手機渲染效能最佳化**（[iso_grid.gd](../scripts/world/iso_grid.gd)、[realm_canvas.gd](../scripts/world/realm_canvas.gd)）：`draw_diamond()` / `draw_iso_box()` 預設關閉折線 CPU 抗鋸齒（`antialiased = false`）；`RealmCanvas` 新增 `_rebuild_floor_cache()` / `_rebuild_los_cache()` 快取 `PackedInt32Array` 地表／雜湊、顏色、貼圖、光環與 LoS 射程（移除每幀 `"%d,%d"` 字串配置）、加入視口裁切（Viewport Culling）、閒置降頻至約 `16 FPS`（操作／動畫時恢復全幀率），並簡化背景條帶、粒子與小細節為 `draw_rect`。
- 驗證：39 份 JSON、無頭匯入（含 `TouchScrollContainer` `.uid`）、全 6 套測試共 **`1,702`** 項檢查通過（`test_polish_v1.gd` **`959`** 項）；`V180_SMOKE_OK`（涵蓋天賦樹、鐵匠鋪、戰鬥／秘境儲物與秘境主畫面）零 `ObjectDB` 洩漏、零警告、零錯誤。

## v1.7.0（2026-12-28）

- **家園線性環境係數微調**（`data/realm_rules.json` `schema_version: 5`）：維持設施無數量上限與線性成長，將 `enemy_hp_per_weight` 由 `0.02` 微調為 **`0.018`**、`enemy_atk_per_weight` 由 `0.015` 微調為 **`0.012`**。
- **混搭雙屬性菁英／小黃王**：`EnvironmentCalc` 新增 `apply_secondary_element()`；當家園快照有 `>= 2` 種權重 `> 0` 元素時，秘境菁英（**45%**）與金色小黃王（**65%**）有機會附帶第二不重複強化屬性（`HP +14% / ATK +10% / 副抗 ×0.75`），並獎勵掉落倍率 **`×1.35`**、掉裝率 **`+10%`**（上限保留 `1.0`）、稀有度 **`+15%`**；`DropResolver.resolve_realm_enemy_drops_multi()` **嚴格同時排除兩項屬性碎片**。同步更新 `RealmCanvas` 雙外環／`[火/水]` 角標、怪物情資與家園秘境預覽卡。
- **隨機秘境遠程射程與反風箏 AI**：`data/items.json`（`schema_version: 3`）設定 `獵影長弓` 射程 `3`、`奧術法杖` 射程 `2`；`data/skills.json`（`schema_version: 2`）設定 `寒潮湧動 (2)`、`毒藤刺 (3)`、`烈陽爆裂 (2)`、`冰晶貫刺 (3)`；`IsoGrid.has_line_of_sight()` 實作僅 `wall` 阻擋的 Bresenham 視線檢查；`RealmPlaceholder` 支援遠程點擊射擊、技能自動索敵、方向鍵中心遠射，以及被遠射警戒／菁英／小黃王的 **2 格急行追擊與元素反擊彈（`0.75×`）**。
- 驗證：39 份 JSON、無頭匯入、全 6 套測試共 **`1,683`** 項檢查通過（`test_polish_v1.gd` **`940`** 項）；`V170_SMOKE_OK` 零 `ObjectDB` 洩漏、零警告、零錯誤。

## v1.6.1 細項修正（2026-12-28，`890eefc`）

- 修正 [game_state.gd](../scripts/autoload/game_state.gd) `compute_homeland_prosperity()`：功能建築改為優先讀取 `data/buildings.json` 的 `prosperity` 欄位（未指定時維持預設 `20`，`lucky_stall` 正確計為 `28`）；稱號改由 `data/cosmetics.json` 的 `prosperity_milestones` 動態決定（補齊 **`500 奇蹟領地`**）。
- 同步更新 [BUILDINGS_AND_RESIDENTS.md](BUILDINGS_AND_RESIDENTS.md) 與 [test_polish_v1.gd](../tests/test_polish_v1.gd)（新增 8 項斷言，全 6 套無頭測試共 **`1,654`** 項通過）。

## v1.6.0（2026-12-28，`505fe60`）

- 新增 **5 把元素中立武器**：`奧術法杖`、`獵影長弓`（高傷／高暴／閃避，移除 `speed`）、`雙影匕首`、`狂戰巨斧`、`堡壘戰鎚`，基底總數擴充至 **16 種**（9 武器／4 防具／3 飾品）。
- 新增無頭模組 [element_infusion.gd](../scripts/core/element_infusion.gd)（`ElementInfusion`）與 `data/recipes.json` 的 `forge.infusion_rules`，支援 **0～4 種碎片風險注入鍛造**（失敗率 `0% / 12% / 28% / 45% / 62%`，失敗退 50% 強化石）：武器加對應元素傷害、防具加抗性、飾品加功能加成。
- [combat_engine.gd](../scripts/core/combat_engine.gd)、[data_db.gd](../scripts/autoload/data_db.gd)、[game_state.gd](../scripts/autoload/game_state.gd) 接入 `elem_dmg_*`（`element_damage_bonus`）。
- 鐵匠鋪鍛造分頁新增碎片切換與即時成功率顯示；成功後自動跳回背包選中 `[印]` 新裝備。
- 新增 [EQUIPMENT_AND_AFFIXES.md](EQUIPMENT_AND_AFFIXES.md)，並於 [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md) 記錄綠色套裝保留案與 `speed` 屬性現況。
- 驗證：39 份 JSON、全 6 套無頭測試共 **`1,646`** 項檢查通過、`--verbose` 零洩漏；APK `townmaker-debug-1.6.0-20261228.apk`（code `16`）。

## v1.5.0（2026-12-28，`5502f25`）

- `data/affixes.json`（`schema_version: 3`）新增 PoE 式 **`T1～T5` 詞綴階級與數值區間**，`LootGenerator` 依 `item_level` 解鎖階級與動態權重；`EquipmentGridUI` 與鐵匠鋪顯示 `[T1]～[T5]` 徽章與 `(min～max)` 範圍。
- 修復 `CombatStorageModal` / `RealmStorageModal` 的 `render_ref` 閉包循環參照（`tree_exited` 清理），`--verbose` 驗證 **0 個 `ObjectDB` 洩漏與 0 個殘留資源**。
- 彙整所有未決議題至 [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md)。

## v1.4.0（2026-12-28，`5502f25`）

- 抽離共用 `EquipmentGridUI`，統一主塔與隨機秘境的格狀儲物空間與右側詳情卡。
- 新增 `RealmMapDevice` 與 `data/realm_rules.json`（`schema_version: 4`）**6 種地圖裝置詞條**（每局最多啟用 2 項，具入場成本與風險報酬倍率）。
- 新增 `data/realm_events.json` **5 種程序秘境事件房**（`run_buffs` 單局有效、完成標記 `resolved`）。
- 驗證：全 6 套無頭測試 **`1,157`** 項（v1.4.0）→ **`1,600`** 項（v1.5.0）檢查通過。

## v1.3.0（2026-12-27，`fb1f2b6`）

- 鐵匠鋪重構為 **三子分頁**（裝備背包／鍛造裝備／符文鑲嵌），採 4 穿戴格＋5 欄格狀背包、分類篩選與右側數值差值詳情卡。
- 新增單件與安全二次確認批次分解（僅限普通／魔法裝）及鎖定 1 條詞綴洗鍊（`data/recipes.json` + `LootGenerator`）。
- 驗證：全 6 套無頭測試共 **`1,127`** 項檢查通過。

## v1.2.1（2026-12-23，`0838823`）

- **Android 16 閃退熱修復**：修復 Godot `4.8.stable` OpenSL 搭配 `AudioStreamWAV.LOOP_FORWARD`（`loop_end = total`）觸發 `AudioStreamPlaybackWAV::decode_samples` 越界讀取閃退（上游 Issue `#126555`）。
- 改用 `LOOP_DISABLED` ＋ `finished` 訊號主執行緒安全循環、32 樣本靜音保護尾段、淡入淡出及背景暫停恢復。

## v1.1.0 & v1.2.0（2026-12-22，`afaf8e6`）

- **v1.1.0 幸運拉霸攤**：新增 `data/gacha.json`、`SlotMachine` 無頭引擎、家園攤位 `lucky_stall`、三軸交錯動畫、透明機率表、5/15 抽雙保底、單抽／5 連抽折扣與抽獎紀錄（`1,047` 項檢查）。
- **v1.2.0 免費星鑽與外觀工坊**：新增 `data/cosmetics.json`、`CosmeticVFX`、勇者光環／星屑拖尾、家園 4 種天色主題、拉霸攤 3 款造型與繁榮度里程碑星鑽（零 Pay-to-Win，`1,071` 項檢查）。

## v1.0.0（2026-12-22，`469e3e2`）

- 新增秘境進入前威脅／逆向掉落預覽卡、怪物詞綴地圖角標、4 大裝備套裝（2 件共鳴）。
- 新增主動技能 Lv.1～Lv.5 升級、4 種零威脅裝飾與繁榮度系統、炊煙／野花／氣泡互動。
- 擴充 **8 位居民**職能加成、**3 條委託派遣路線**、**3 組家園環境預設**、圖鑑／首次導覽與獨立程序 BGM。

## v0.9.0（2026-12-22，`b8ef781`）

- 實作 Lv.1 四大基礎屬性（力／敏／智／體各 10 點）、每升 1 級 `+1` 天賦點與 `+5` 自由屬性點。
- 擴充類 PoE 四象限天賦樹至 **29 節點**（含 5 個 Keystone 與節點預覽確認）。
- 實作相對暴擊率公式（`基本暴率 × (1 + 增加%) + 固定加成`）與共用 `EnemyScaler` 層數百分比強化詞綴。

## v0.8.0（2026-12-22，`2c29e2c`）

- 秘境程序地貌大改造（不規則版型、地表／深淵／障礙／環境粒子與每層環境詞綴）。
- 新增閃避、回合回血／回魔、物理／元素吸血、暴傷與屬性詳情面板。
- 裝備改為依掉落層數動態生成 `item_level`／`req_level` 與成長基礎數值，武器決定初始暴率。
- 主動技能嚴格上限 **4 招**（裝備技能解鎖進技能池自由選配）。

## v0.7.0（2026-12-22，`05dc012`）

- 隨機秘境升級為 **D3 式多層推進**（傳送門三選一：繼續探索／深潛下一層／安全撤離 100%），5 大主題輪替、藍光菁英與金色小黃王、`best_realm_floor` 紀錄。
- 主塔與秘境全面升級自動跟隨鏡頭、雙指捏合縮放／拖曳平移、左下角 `IsoDPad` 虛擬方向鍵與全格點擊波紋回饋。

## v0.6.0（2026-12-21，`591b0c1`）

- 怪物擴充至 **16 種**（含 8 張專屬菁英／頭目去背立繪）；裝備底材擴充至 11 件（含 6 件傳說、14 詞綴與 6 張裝備圖示）。
- 新增 4 招裝備專屬技能（烈陽爆裂、冰晶貫刺、翡翠生機、震嶽重砸）與 `CombatVFX` 程序屬性打擊特效層、閃白震動／頓幀／死亡淡出演出。

## v0.5.0（2026-12-21，`c09b52e`）

- 體驗打磨：等級經驗升級、4 槽戰鬥技能配置（含碎甲重擊）、背包裝備差值比較／售裝、大型藥水、獨立戰鬥勝負結算頁、主塔主題傳送點（1/6/11/16F）、怪物情資檢視與撤退確認。
- 工程品質：程序合成音效（`AudioManager`）、滾動備份存檔（`.bak`）、Android Safe Area 與返回鍵、動態家園（漫步村民／飄雲／微光）及應用程式圖示。

## v0.4.0 及早期里程碑（2026-12-20～2026-12-21）

- **`5f340bf`**（2026-12-21）：修復主塔／秘境瞬移 Bug，新增鋪設道路、市民房屋與居民系統、鐵匠鋪右側詳情與戰鬥儲物空間。
- **`7924eaa`**（2026-12-21）：重構全螢幕溫馨家園（林木圍界／點擊建築／縮放拖曳／主要建築上限 1 座）並修復 Android 雙重觸控。
- **`de52de2`**（2026-12-21）：匯入 29 張 MVP 正式去背 PNG 美術資產並串接 `SpriteLibrary`。
- **`a46bc6a`**（2026-12-21）：完成符文鑲嵌與遺物系統，擴充固定主塔 **4F～20F**（4 主題區＋4 Boss）。
- **`e16b039`／`edf0226`／`47a2aba`**（2026-12-20）：逐格平滑移動／路徑預覽／攻擊前傾動畫、顯式 `preload` 冷啟動修復與警告清理。
- **`bac5493`**（2026-12-20，Milestone 2）：詞綴生成器、家園四大功能 UI、天賦樹骨架、GitHub Actions CI 與 Android 匯出腳本。
- **`ce40c74`／`cf3af4d`**（2026-12-20，Milestone 1）：`Noto Sans TC` 字型、無頭核心規則引擎與可玩原型（家園／主塔 3 層／獨立戰鬥／隨機秘境）。
- **`0faa7a5`／`fa55b65`**（2026-12-20，Milestone 0）：Godot `4.8-stable` 專案骨架、Autoload、目錄與初版 7 份資料驅動 JSON。
- **`a87d9fc`／`e167165`／`d7b9631`**（2026-12-20）：專案初始化、協作規範、`docs/` 設計架構建立與 Q1～Q6 定案。
