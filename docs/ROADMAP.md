# ROADMAP — 里程碑與進度追蹤

> 狀態圖示：`✅ 已完成` ／ `🚧 進行中` ／ `⏳ 待辦` ／ `🔮 未來擴充（V2+）`

---

## Phase 0：規劃與文件建置（目前階段）

- [x] ✅ 完成首輪 `/grill-me` 核心方向與介面範例確認（技術棧、雙模式、戰鬥方向、家園逆向掉落、橫式 2.5D 等角視角、美術雙場景反差）
- [x] ✅ 建立 [AGENTS.md](../AGENTS.md) 與 [README.md](../README.md)
- [x] ✅ 建立核心設計文件（[GDD.md](GDD.md)、[COMBAT_MECHANICS.md](COMBAT_MECHANICS.md)、[HOMELAND_AND_REALM.md](HOMELAND_AND_REALM.md)）
- [x] ✅ 建立架構、美術管線與工作流（[ARCHITECTURE.md](ARCHITECTURE.md)、[ART_PIPELINE.md](ART_PIPELINE.md)、[WORKFLOW.md](WORKFLOW.md)）
- [x] ✅ 補齊「待決定事項」中的 MVP 核心細節（Q1～Q6 已全部定案）
- [ ] ⏳ 本機桌機準備 Godot 4.8-stable 與 Android Export Templates

---

## Milestone 0：Godot 4 專案骨架與基礎建設

- [x] ✅ 建立 `.gitignore` 與完整目錄骨架（`assets/`、`data/`、`scenes/`、`scripts/`、`tests/`）
- [x] ✅ 建立初版 7 份 JSON 範本（`elements.json`、`statuses.json`、`combat_balance.json`、`realm_rules.json`、`items.json`、`enemies.json`、`buildings.json`）
- [x] ✅ 雲端驗證環境安裝 Godot `4.8-stable` headless（可執行腳本解析與無頭測試）
- [x] ✅ 建立 `project.godot`（橫式基準解析度 `1920×1080`、Mobile renderer、`Noto Sans TC Regular` 預設字型）
- [x] ✅ 建立 `scripts/autoload/` 基礎框架（`GameState`、`DataDB`、`SaveManager`、`SceneRouter`）
- [x] ✅ 驗證最簡單的「空白家園 ⇄ 空白主塔 ⇄ 空白秘境」一鍵切換與本地自動存檔（Godot `4.8-stable --headless` 42 項檢查通過）

---

## Milestone 1：核心可玩原型（Vertical Slice / MVP）

> 目標：**用佔位圖跑通完整「主塔 ⇄ 家園 ⇄ 隨機秘境」核心循環**，在這個階段就能開始實際試玩與調整手感！

- [x] ✅ 實作無頭 `CombatEngine`、`StatusSystem`、`EnvironmentCalc`、`DropResolver` 與 `data/skills.json`（木／水／火／土＋物理克制、異常狀態與潮濕→冰凍升級、技能／能量／CD、戰鬥中禁換裝、用道具耗 1 回合、主塔無撤退、逆向掉落；Godot `4.8-stable --headless` 37 項核心檢查通過）
- [x] ✅ 實作**固定主塔**最小版（3 層手工 JSON `floor_001`～`003`、2.5D 等角移動、鑰匙／門／寶箱／樓梯、**獨立回合制戰鬥畫面**、無撤退、死亡退回主題首層）
- [x] ✅ 實作**家園**最小版（`16×16` 2.5D 等角網格、佔格碰撞檢查、自由擺放與免費收回 4 功能建築＋4 元素環境設施、即時統計環境屬性權重）
- [x] ✅ 實作**隨機秘境**最小版（`RealmGenerator` 連通程序生成、**原格回合戰鬥**、怪物受家園環境強化、**逆向掉落**＋通關 100%／撤退 70%／死亡 20% 結算）
- [x] ✅ 實作固定主塔（非戰鬥）與家園之間**隨時無損切換**（Godot `4.8-stable --headless` `test_milestone1_mvp.gd` 75 項檢查通過）
- [ ] ⏳ **試玩檢討點**：由開發者在 Godot 編輯器／Android 實機試玩，評估戰鬥節奏、逆向掉落是否卡手、撤離比例與觸控操作是否流暢

---

## Milestone 2：V1 完整功能與美術整合

- [x] ✅ 串接家園四大功能建築 UI：**鐵匠鋪／工坊**、**煉金屋／廚房**、**商店／交易站**、**天賦樹／技能調整面板（類 PoE 骨架）**（`data/recipes.json`、`data/talent_tree.json`、`TalentCalc`、`HomelandModals`、`TalentTreeCanvas`）
- [x] ✅ 實作 D2 式**隨機裝備詞綴生成器**（`data/affixes.json`、`LootGenerator`，支援白／藍／黃／橘稀有度、環境稀有度加成、洗鍊詞綴與非戰鬥換裝）
- [x] ✅ 建立 GitHub Actions CI 無頭驗證（`.github/workflows/godot-ci.yml`）與 Android 匯出輔助腳本（`scripts/tools/export_android.sh`）
- [ ] ⏳ **依試玩體感迭代**技能與天賦樹節點設計（可能多輪調整）
- [x] ✅ 擴充固定主塔內容（**20 層／4 主題區**：森林／地泉／熔岩／岩洞＋4 個階段 Boss，`floor_001`～`020`、`data/enemies.json` 12 種怪物）
- [x] ✅ 匯入透過 **Google Gemini** 生成的第一批正式美術資產（**29 / 29 張**去背 PNG 全數匯入並串接 `SpriteLibrary`；見 [ART_PIPELINE.md](ART_PIPELINE.md)）
- [x] ✅ 實作符文鑲嵌與遺物系統（`data/runes.json`、`data/relics.json`、鐵匠鋪製作／鑲嵌／免費拆卸、Boss 遺物開戰與燃燒暴擊連動、舊存檔向下相容）
- [x] ✅ 實作家園道路鋪設、市民房屋與基礎居民名冊（初始 3 位＋主塔 3/5/10/15/20F 招募）、鐵匠鋪右側裝備詳情欄、戰鬥中人物儲物空間
- [x] ✅ 完成 v0.5.0 體驗打磨：等級經驗升級系統、4 槽戰鬥技能配置（含碎甲重擊）、背包裝備差值比較／售裝／稀有度中文化、大型藥水、獨立戰鬥勝負結算頁與受擊動畫跳字、主塔主題傳送點（1/6/11/16F）、怪物情資檢視（秘境明示逆向掉落排除屬性）、撤退確認、程序合成音效 (`AudioManager`)、滾動備份存檔 (`.bak`)、Android Safe Area 與返回鍵、動態家園（漫步村民／飄雲／微光）、自製應用程式圖示
- [x] ✅ 完成 v0.6.0 內容擴充與打擊特效：怪物擴充至 16 種並生成 8 張專屬菁英／頭目去背立繪；裝備底材擴充至 11 件（含 6 件傳說、14 詞綴與 6 張裝備圖示）；新增 4 招裝備專屬技能（烈陽爆裂、冰晶貫刺、翡翠生機、震嶽重砸）；新增 `CombatVFX` 程序屬性打擊特效層，修復戰鬥瞬間結束問題並補齊前傾／閃白震動／頓幀／怪物死亡淡出演出
- [x] ✅ 完成 v0.7.0 D3 式多層秘境與橫式觸控操作重構：隨機秘境改為可無限深潛的多層堆疊推進（傳送門三選一：繼續探索／深潛下一層／安全撤離 100%）、5 大地形主題輪替與障礙結構變化、層數強度／地圖／掉率遞增、藍光菁英（1 詞綴）與金色小黃王（2 詞綴、2F+ 必出、必掉稀有以上裝備）、紀錄最高層數 `best_realm_floor`；主塔與秘境全面升級自動跟隨鏡頭＋雙指捏合縮放／拖曳平移、縮小側邊欄放大視野、左下角 2.5D 等角虛擬方向鍵 `IsoDPad` 與全格點擊波紋回饋
- [x] ✅ 完成 v0.8.0 秘境地貌大改造＋細節屬性＋裝備等級化＋武器暴率＋4 主動技上限：程序化 5 主題地表／深淵／專屬障礙／環境粒子／不規則地形（橋樑、祭壇、洞穴、長廊）與每層環境詞綴；新增閃避、回合回血／回魔、物理／元素吸血、暴傷與角色屬性詳情面板；裝備依掉落層數動態生成 `item_level`／`req_level` 與成長基礎數值（保留普通／魔法／稀有／傳說名稱）、武器決定初始暴擊率；主動技能嚴格上限 4 招（裝備技能解鎖進技能池自由選配）
- [ ] ⏳ Android 實機打包測試（Safe Area、觸控、背景恢復存檔、效能調校）

---

## Phase 2：V2+ 後期擴充（核心完成後再慢慢設計）

- [ ] 🔮 **地形與場地機關**（地板屬性、可破壞牆壁、陷阱、開關、推動方塊、光暗視野等） **[使用者明確延後]**
- [ ] 🔮 **休息屋／旅館**功能建築評估
- [ ] 🔮 **居民／NPC 進階互動**（任務、定時基礎產出、專屬民居立繪）
- [ ] 🔮 音效／BGM 完整化、過場與戰鬥演出打磨
- [ ] 🔮 多層次天賦樹擴充與進階秘境詞條（類似地圖裝置）
- [ ] 🔮 額外屬性擴充評估（如光／暗）
- [ ] 🔮 Google Play 上架準備（`.aab`、簽章金鑰、API 36 合規驗證）

---

## 待決定事項（Open Questions 彙整）

| 編號 | 議題 | 結論／狀態 | 影響文件 | 狀態 |
| :--- | :--- | :--- | :--- | :--- |
| Q1 | 屬性清單 | **木／水／火／土 ＋ 物理（無屬性）**（未來可擴充光／暗） | `COMBAT_MECHANICS.md` | ✅ 已定案 |
| Q2 | 主塔 V1 目標樓層數與主題分區 | **MVP 3～5 層 → V1 20 層**（每 5 層 1 主題區＋階段 Boss） | `GDD.md` | ✅ 已定案 |
| Q3 | 主塔與秘境的死亡／撤退規則 | **主塔**：無撤退，死回主題第 1 層<br>**秘境**：通關 100% 材料＋新裝／撤退 70% 材料＋新裝／死留 20% 材料、失本次新裝 | `GDD.md` / `HOMELAND_AND_REALM.md` | ✅ 已定案 |
| Q4 | 逆向掉落具體分布與保底 | **嚴格排除自身屬性**＋剩餘 3 元素平均隨機＋**基礎中立材料固定掉落** | `HOMELAND_AND_REALM.md` | ✅ 已定案 |
| Q5 | 隨時回家園與秘境撤退界線 | **主塔非戰鬥**隨時免費回家保留進度；**秘境踏入後**不可暫存回家，僅靠出口／撤退／死亡結算 | `HOMELAND_AND_REALM.md` | ✅ 已定案 |
| Q6 | 回合內「換裝」與「用道具」規則 | **戰鬥中禁換裝**（非戰鬥可換）；**用道具耗 1 回合** | `COMBAT_MECHANICS.md` | ✅ 已定案 |
| Q7 | 技能與類 PoE 天賦樹的具體結構與數值 | 保留資料驅動骨架，試玩原型後反覆打磨 | `HOMELAND_AND_REALM.md` | ⏳ 待試玩後調整 |
