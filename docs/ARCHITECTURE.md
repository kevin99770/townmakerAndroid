# ARCHITECTURE — Godot 4 技術架構規劃

> 技術基準：**Godot 4（建議 `4.8-stable` Standard / GDScript）**  
> 目標平台：**Android（橫式 Landscape，基準解析度 `1920×1080` [已確認]，`canvas_items` + `expand` 適配）**

---

## 1. 核心架構原則

1. **無頭規則引擎（Headless Core Logic）**：
   - 所有數值計算、回合結算、異常狀態、屬性克制、逆向掉落、天賦加成皆放在純邏輯腳本（不依賴畫面節點 `Node` / `Control`），方便：
     - **固定主塔（獨立回合制戰鬥 UI）** 與 **隨機秘境（地圖原格戰鬥 UI）** 共用完全相同的引擎。
     - 未來直接撰寫自動化單元測試（不需要開視窗也能跑測試）。
2. **資料驅動（Data-Driven Design）**：
   - 所有平衡數值、怪物表、樓層藍圖、詞綴池、家園建築、環境權重、天賦樹節點集中在 `data/` 目錄（JSON 格式為主，或配合自訂 Godot `Resource` `.tres`），改設定免改程式。
3. **場景無縫快照切換（Snapshot Switching）**：
   - 「家園」、「固定主塔」、「隨機秘境」為獨立場景模組，由全局 `GameState` 與 `SceneRouter` 管理狀態快照，實現**爬塔隨時回家園、回來不丟位置與狀態**。
4. **純文字、Git 友善**：
   - 全專案採 GDScript 與純文字場景／資源檔（`.tscn`、`.tres`、`.json`），確保版本控制 diff 清晰。

---

## 2. 專案目錄結構（現況 `v1.20.0`）

```text
townmakerAndroid/
├── AGENTS.md                  # AI 協作與語言規則
├── README.md                  # 專案導覽
├── docs/                      # 設計、數值、架構、美術、試玩與驗證文件
├── project.godot              # Godot 4.8-stable 專案檔（1920×1080 Landscape / mobile）
├── export_presets.cfg         # 本機 Android 匯出設定（嚴禁提交至 Git）
├── assets/                    # 外部 Google Gemini 正式去背美術與字型
│   ├── tiles/                 # 等角地面／牆壁磚塊
│   ├── homeland/              # 家園建築與環境設施（3+4 溫和賽璐璐奇幻風）
│   ├── tower/                 # 魔塔／秘境物件、門、寶箱、樓梯（沉穩奇幻風）
│   ├── characters/            # 主角與 16 種怪物／頭目立繪
│   ├── icons/                 # 技能、道具、裝備、材料與 UI 圖示
│   └── fonts/                 # 繁體中文字型（NotoSansTC-Regular.otf + OFL 授權）
├── data/                      # 資料驅動設定檔（共 44 份 JSON，皆含 schema_version）
│   ├── elements.json          # 屬性列表、克制倍率與四大跨屬性元素反應（v2）
│   ├── statuses.json          # 異常狀態定義與潮濕→冰凍升級
│   ├── combat_balance.json    # 傷害公式、破盾/蓄力/完美格擋參數（v6）、升級、屬性轉換、技能強化、頭目二階與惡夢主塔
│   ├── skills.json            # 14 招主動技能（5 基礎＋9 裝備專屬）
│   ├── enemies.json           # 16 種怪物資料、頭目二階、元素護盾／蓄力重擊（v4）與基礎掉落
│   ├── items.json             # 材料、藥水、16 種裝備基底與消耗品
│   ├── affixes.json           # 5 稀有度（含翠綠套裝）、T1～T5 詞綴階級、24 詞綴、8 套裝範本、10 傳說
│   ├── sets.json              # 7 套雙件裝備共鳴
│   ├── runes.json             # 符文定義與鑲嵌加成
│   ├── relics.json            # 主塔 Boss 全局遺物
│   ├── craft_cards.json       # 3 種裝備調整功能卡與掉落率
│   ├── recipes.json           # 鐵匠鋪／煉金屋／商店配方、分解與淬鍊規則
│   ├── buildings.json         # 14 種家園功能建築、環境設施與繁榮裝飾
│   ├── residents.json         # 8 位家園居民職能與招募條件
│   ├── expeditions.json       # 3 條居民委託派遣任務
│   ├── bounties.json          # 家園冒險懸賞板 16 張輪替契約與連單大獎（v1）
│   ├── realm_boons.json       # 隨機秘境 18 張三選一局內聖印與樓層稀有度權重（v1）
│   ├── gacha.json             # 幸運拉霸攤機率表與雙保底規則
│   ├── cosmetics.json         # 免費星鑽與純視覺外觀工坊
│   ├── achievements.json      # 4 大分類 16 項里程碑成就
│   ├── tutorial_quests.json   # 8 步驟漸進式新手冒險引導任務與獎勵
│   ├── talent_tree.json       # 53 節點三階（小／中／大天賦）四象限交聯天賦星盤（9 核心）
│   ├── realm_rules.json       # 隨機秘境 20F 解鎖、5 層檢查點、5 地貌、5 環境詞綴、8 地圖裝置詞條、逆向掉落、遠程反風箏
│   ├── realm_events.json      # 8 種秘境程序奇遇事件房
│   └── tower_floors/          # 固定主塔 20 層手工樓層（floor_001.json ～ floor_020.json）
├── scenes/                    # Godot 場景檔（.tscn）
│   ├── main/                  # 正式主標題畫面（main.tscn：繼續／新檔／3 槽讀刪／全域設定）
│   ├── homeland/              # 家園場景（homeland.tscn）
│   ├── tower/                 # 固定主塔場景（tower.tscn）
│   ├── realm/                 # 隨機秘境場景（realm.tscn）
│   └── combat/                # 固定主塔專用：獨立回合制戰鬥場景（combat_screen.tscn）
├── scripts/
│   ├── autoload/              # GameState, DataDB, SaveManager, SceneRouter, AudioManager
│   ├── core/                  # 16 個純無頭邏輯引擎（不依賴畫面節點）
│   │   ├── combat_engine.gd   # 戰鬥公式、元素反應連鎖、元素護盾破盾、蓄力斷招/完美格擋、連擊、二階、意圖預告、破防＋承傷掃蕩
│   │   ├── status_system.gd   # 異常狀態疊層、DOT 與冰凍升級
│   │   ├── enemy_scaler.gd    # 主塔／秘境共用層數成長、百分比詞綴與惡夢縮放
│   │   ├── drop_resolver.gd   # 單屬／雙屬嚴格排除逆向掉落
│   │   ├── environment_calc.gd# 家園環境權重計算與怪物強化轉換
│   │   ├── loot_generator.gd  # D2 隨機裝、T1～T5、翠綠套裝、淬鍊升等、裝評、比對、排序與品質評等（S+～C）
│   │   ├── element_infusion.gd# 0～4 種元素碎片風險注入鍛造
│   │   ├── craft_card_system.gd # 鎖定／神聖／昇華三類功能卡演算
│   │   ├── talent_calc.gd     # 53 節點三階星盤（小／中／大天賦）、BFS 退點、最短路徑與核心效果匯總
│   │   ├── realm_generator.gd # 秘境連通地貌、終局倍率、菁英／雙屬小黃王（含護盾＋蓄力）與事件房程序生成
│   │   ├── realm_map_device.gd# 地圖裝置詞條疊加與成本計算
│   │   ├── realm_boon_system.gd # 隨機秘境 18 張三選一局內聖印抽選、聚合與套用
│   │   ├── bounty_system.gd   # 家園冒險懸賞板 16 張輪替契約、秘境門檻過濾與連單獎勵
│   │   ├── slot_machine.gd    # 幸運拉霸機率與 5/15 抽雙保底
│   │   ├── achievement_system.gd # 16 項里程碑成就進度評估與領獎驗證
│   │   └── tutorial_guide.gd  # 8 步驟漸進式新手引導進度判斷、自動溯及與發獎
│   ├── world/                 # 2.5D 等角核心與自繪畫布（iso_grid.gd、homeland/tower/realm/talent_tree_canvas.gd、sprite_library.gd、cosmetic_vfx.gd）
│   ├── ui/                    # 主標題（main_entry.gd）、場景控制器與共用元件（combat_screen.gd、homeland_modals.gd、equipment_grid_ui.gd、tactical_guide_modal.gd、tower_clear_modal.gd、loot_drop_banner.gd、realm_boon_modal.gd、touch_scroll_container.gd、iso_dpad.gd、combat_vfx.gd、ui_theme_helper.gd）
│   └── tools/                 # Android 打包與資產處理輔助腳本
└── tests/                     # 6 套純 GDScript 無頭自動化測試（2,151 項檢查）
```

---

## 3. 2.5D 等角視角（Isometric）實作重點

- **自繪 2:1 等角引擎（`IsoGrid` + `*Canvas`）**：為確保家園 `0° / 90° / 180° / 270°` 四向旋轉、建築鏡像翻轉（`flip_h`）、透視（X-Ray）半透明建造、程序地貌與手機效能可控，三大探索畫面皆採統一無頭幾何核心 [iso_grid.gd](../scripts/world/iso_grid.gd) 搭配專屬自繪畫布（`HomelandCanvas`、`TowerCanvas`、`RealmCanvas`）：
  - 深度排序採旋轉後等角深度（`rot_x + rot_y`）搭配 `SpriteLibrary.draw_bottom_aligned()` 底座中心對齊，避免穿模或浮空。
  - 手機效能最佳化：採視口裁切、地板靜態多邊形快取、關閉高開銷抗鋸齒折線與待機降頻重繪。
- **行動端觸控操作（Android 橫式）**：
  - 全介面捲動區統一使用 [touch_scroll_container.gd](../scripts/ui/touch_scroll_container.gd)，支援單指直滑與慣性捲動，並具備 `handles_own_drag` 防與星盤／地圖畫布搶手勢保護。
  - 主塔與秘境配置左下角 2.5D 等角虛擬方向鍵 [iso_dpad.gd](../scripts/ui/iso_dpad.gd)、點擊地板波紋尋路、雙指捏合縮放與單指拖曳平移。
  - 點擊遠處怪物可開啟情資彈窗（主塔附破防／承傷掃蕩評估、元素護盾與蓄力技能；秘境明示強化屬性、護盾／蓄力與逆向排除碎片）。

---

## 4. 狀態快照、多槽位存檔與全域設定設計

- **多槽位存檔與中繼檔（`v1.18.0`）**：
  - 存檔槽位：`user://save_slot_0.json`、`user://save_slot_1.json`、`user://save_slot_2.json`（純單機離線本地存檔，各槽獨立維護 `.bak` 滾動備份）。
  - 槽位中繼檔：`user://save_meta.json` 記錄最後啟動槽位 `active_slot`，供主標題畫面 **`▶ 繼續冒險`** 直接接續最近進度。
  - 全域裝置設定：`user://settings.json`（由 [audio_manager.gd](../scripts/autoload/audio_manager.gd) 管理）獨立保存 SFX／BGM 開關與音量，以及預設戰鬥倍速 `default_combat_speed`，跨 3 個存檔槽位共用。
- **核心存檔結構概要（`v1.20.0`）**：
  ```json
  {
    "schema_version": 1,
    "saved_at": "2026-12-30 14:30:00",
    "active_scene": "homeland | tower | realm",
    "is_in_combat": false,
    "player": {
      "level": 1, "exp": 0, "hp": 120, "max_hp": 120, "mp": 50, "max_mp": 50,
      "attributes": { "str": 10, "agi": 10, "int": 10, "vit": 10 },
      "unspent_stat_points": 0,
      "equipment": { "weapon": {}, "armor": {}, "accessory_1": null, "accessory_2": null },
      "inventory_equipment": [],
      "materials": {}, "consumables": {}, "keys": {},
      "unlocked_skills": [], "skill_levels": {},
      "allocated_talents": [], "build_presets": [],
      "runes": {}, "craft_cards": {}, "relics": [], "residents": [],
      "bounties": { "active": [], "completed_total": 0, "streak_progress": 0 },
      "gacha": {}, "gems": 0, "cosmetics": {},
      "settings": { "combat_speed": 1 },
      "stats_log": { "total_kills": 0, "realm_events_resolved": 0, "forge_actions": 0, "quick_sweeps": 0, "reactions_triggered": 0, "barriers_broken": 0, "charges_interrupted": 0, "boons_picked": 0, "bounties_completed": 0 },
      "claimed_achievements": [],
      "tutorial_progress": { "claimed_steps": [], "flags": {}, "hidden": false },
      "bestiary_kills": {},
      "realm_records": { "total_runs": 0, "safe_clears": 0, "retreats": 0, "deaths": 0, "best_floor": 0, "recent_runs": [] },
      "best_realm_floor": 0
    },
    "homeland": {
      "grid_size": [16, 16],
      "placed_objects": [],
      "roads": [],
      "computed_env_weights": {},
      "env_presets": [],
      "expedition": {}
    },
    "tower": {
      "difficulty": "normal | nightmare",
      "nightmare_unlocked": false,
      "current_floor": 1,
      "player_cell": [1, 7],
      "unlocked_max_floor": 1,
      "floor_deltas": {},
      "nightmare_unlocked_max_floor": 1,
      "nightmare_floor_deltas": {}
    },
    "realm": {
      "active": false,
      "seed": 0,
      "env_snapshot": {},
      "start_floor": 1,
      "floor_index": 1,
      "player_cell": [0, 0],
      "floor_state": {},
      "map_device_mods": [],
      "map_device_effects": {},
      "run_buffs": {},
      "active_boons": [],
      "pending_boon_choices": [],
      "boon_rerolls_left": 1,
      "checkpoint_boon_offered": false,
      "run_stats": { "kills": 0, "elites_slain": 0, "gold_bosses_slain": 0, "events_resolved": 0, "chests_opened": 0, "gems_earned": 0, "exp_earned": 0, "turns_taken": 0, "boons_picked": 0, "boon_names": [] },
      "pending_loot": { "materials": {}, "equipment": [], "cards": {} }
    }
  }
  ```
- **向下相容與舊存檔遷移**：`GameState.from_save_dict()` 對所有後續版本新增欄位皆提供預設值自動補齊（含 `attributes`、`craft_cards`、`bounties`、`build_presets`（無 `equipment_refs` 舊預設照常安全套用）、`settings`、`stats_log` 新戰術與懸賞計數鍵、`claimed_achievements`、`tutorial_progress`、`bestiary_kills`、`realm_records`、`realm.start_floor`、`realm.run_stats`、`realm.active_boons` / `pending_boon_choices` / `boon_rerolls_left` / `checkpoint_boon_offered`、`nightmare_*`、`placed_objects[].flip_h` 等），確保舊版存檔無痛升級。
- **安全寫入與自動復原**：採「先寫 `.tmp` → 驗證成功後備份舊檔至 `.bak` 再取代主檔」策略；讀取時若主檔損毀將自動退回 `.bak` 還原；處於主標題畫面（`SceneRouter.is_on_title_screen == true`）切出背景時不自動覆寫任何槽位。

---

## 5. Android 適配與效能考量

- **安全區（Safe Area）**：透過 [ui_theme_helper.gd](../scripts/ui/ui_theme_helper.gd) 的 `apply_safe_margins()` 自動讀取 `DisplayServer.get_display_safe_area()`，避開瀏海／挖孔鏡頭與系統手勢條。
- **音訊相容性紅線**：[audio_manager.gd](../scripts/autoload/audio_manager.gd) 全面採用程序合成 WAV ＋ `LOOP_DISABLED` ＋ `finished` 訊號主執行緒循環與靜音尾段，避開 Godot `4.8.stable` 在 Android 16 OpenSL 下 `LOOP_FORWARD` 閃退問題（上游 Issue `#126555`）。
- **觸控按鈕尺寸**：主要互動按鈕與道具方格維持大面積點擊區，避免橫式手機誤觸。
- **自動存檔時機**：切換場景（塔⇄家園）、完成建築擺放／翻轉、裝備異動、戰鬥／掃蕩結算、返回主標題前，以及於遊玩中收到 Android `NOTIFICATION_APPLICATION_PAUSED`（切回桌面）時自動存檔。
