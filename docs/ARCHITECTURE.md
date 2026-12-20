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

## 2. 預定專案目錄結構（Milestone 0 建立）

```text
townmakerAndroid/
├── AGENTS.md                  # AI 協作與語言規則
├── README.md                  # 專案導覽
├── docs/                      # 設計、架構、美術與流程文件
├── project.godot              # Godot 4 專案檔（Milestone 0 建立）
├── export_presets.cfg         # Android 匯出設定（不含金鑰密碼）
├── assets/                    # 外部 Google Gemini 產出的正式美術與音效
│   ├── tiles/                 # 等角地面／牆壁磚塊
│   ├── homeland/              # 家園建築與環境設施（3+4 溫和賽璐璐奇幻風）
│   ├── tower/                 # 魔塔／秘境物件、門、寶箱、樓梯（沉穩奇幻風）
│   ├── characters/            # 主角與怪物立繪／地圖精靈
│   ├── icons/                 # 技能、道具、材料、屬性、UI 圖示
│   ├── fonts/                 # 繁體中文字型（NotoSansTC-Regular.otf + OFL 授權）
│   └── audio/                 # BGM 與 SFX
├── data/                      # 資料驅動設定檔（JSON）
│   ├── elements.json          # 屬性列表與克制倍率表
│   ├── statuses.json          # 異常狀態定義
│   ├── combat_balance.json    # 傷害公式常數、抗性上限等
│   ├── skills.json            # 技能資料
│   ├── enemies.json           # 怪物資料與基礎掉落
│   ├── items.json             # 材料、藥水、裝備基底與消耗品
│   ├── affixes.json           # D2 式隨機詞綴池與稀有度權重
│   ├── buildings.json         # 家園建築與環境設施屬性權重
│   ├── talent_tree.json       # 類 PoE 天賦樹節點與連線圖
│   ├── realm_rules.json       # 隨機秘境生成規則與逆向掉落參數
│   └── tower_floors/          # 固定主塔手工樓層 JSON（floor_001.json ...）
├── scenes/                    # Godot 場景檔（.tscn）
│   ├── main/                  # App 啟動與 SceneRouter
│   ├── homeland/              # 家園 2.5D 等角地圖與建造模式
│   ├── tower/                 # 固定主塔探索場景
│   ├── realm/                 # 隨機秘境探索場景
│   ├── combat/                # 固定主塔專用：獨立回合制戰鬥畫面
│   └── ui/                    # HUD、背包、鐵匠鋪、煉金屋、商店、天賦樹面板
├── scripts/
│   ├── autoload/              # GameState, DataDB, SaveManager, SceneRouter
│   ├── core/                  # 純邏輯規則引擎（不依賴畫面）
│   │   ├── combat_engine.gd
│   │   ├── status_system.gd
│   │   ├── drop_resolver.gd   # 含「逆向掉落」規則
│   │   ├── environment_calc.gd# 家園環境權重計算
│   │   ├── loot_generator.gd  # 隨機詞綴裝備生成
│   │   ├── talent_calc.gd     # 天賦樹效果匯總
│   │   └── realm_generator.gd # 隨機秘境地圖生成
│   ├── world/                 # Isometric 地圖渲染（iso_grid.gd、homeland/tower/realm_canvas.gd）與尋路
│   └── ui/                    # UI 面板控制器（含獨立戰鬥 combat_screen.gd）
└── tests/                     # 核心邏輯單元測試（例如 GUT 或純 GDScript test runner）
```

---

## 3. 2.5D 等角視角（Isometric）實作重點

- **地塊引擎**：使用 Godot 4 原生 **`TileMapLayer`**，將 `TileSet` 設為 **`TILE_SHAPE_ISOMETRIC`**（2:1 菱形比例，例如邏輯格尺寸 `128×64` 或 `256×128`）。
- **深度遮擋排序**：建築、環境水晶、樹木、主角、怪物統一放在同一個開啟 **`y_sort_enabled = true`** 的父節點下，並將每個物件圖片的視覺錨點對齊**底座中心底部**（Footprint Bottom-Center），避免穿模或浮空。
- **觸控操作（Android 橫式）**：
  - 單指點擊地板／相鄰怪物：移動一格（或 A* 尋路前往）或發起攻擊／互動。
  - 單指拖曳／雙指縮放：檢視家園全貌或探索較大地圖（`Camera2D` 邊界夾取）。
  - 長按（或點擊資訊圖示）：顯示怪物詳細數值、抗性與**預期掉落屬性**。

---

## 4. 狀態快照與存檔設計

- **存檔位置**：Godot `user://save_slot_0.json`（純單機離線本地存檔，Android 會自動存入 App 私有儲存區）。
- **存檔結構概要**：
  ```json
  {
    "schema_version": 1,
    "active_scene": "homeland | tower | realm",
    "player": {
      "level": 1,
      "exp": 0,
      "hp": 100,
      "mp": 50,
      "stats": {},
      "equipment": {},
      "inventory": {},
      "materials": {},
      "unlocked_skills": [],
      "allocated_talents": []
    },
    "homeland": {
      "grid_size": [20, 20],
      "placed_objects": [],
      "computed_env_weights": {}
    },
    "tower": {
      "current_floor": 1,
      "theme_start_floor": 1,
      "player_cell": [0, 0],
      "unlocked_max_floor": 1,
      "floor_deltas": {}
    },
    "realm": {
      "active": false,
      "seed": 0,
      "env_snapshot": {},
      "floor_index": 1,
      "player_cell": [0, 0],
      "floor_state": {},
      "pending_loot": {
        "materials": {},
        "equipment": []
      }
    }
  }
  ```
- **版本遷移**：每次存檔結構異動時遞增 `schema_version`，由 `SaveManager` 負責升級舊存檔，避免開發期間改欄位就壞檔。
- **安全寫入**：採「先寫暫存檔 `.tmp` → 驗證成功再覆蓋原檔」策略，防止 Android 背景強制關閉時損毀存檔。

---

## 5. Android 適配與效能考量

- **安全區（Safe Area）**：頂部與左右 UI 需避開瀏海／挖孔鏡頭與系統手勢條（讀取 `DisplayServer.get_display_safe_area()`）。
- **觸控按鈕尺寸**：Android 手指操作按鈕建議最小 `48dp` 以上（換算畫素避免誤觸）。
- **紋理記憶體**：2.5D 圖檔匯入時啟用適當的壓縮設定（行動端支援 ETC2/ASTC），避免單張圖過大塞爆記憶體。
- **自動存檔時機**：切換場景（塔⇄家園）、完成建築擺放、戰鬥結束，以及收到 Android `NOTIFICATION_APPLICATION_PAUSED`（切回桌面）時自動存檔。
