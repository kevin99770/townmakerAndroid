# ROADMAP — 里程碑與進度追蹤

> 狀態圖示：`✅ 已完成` ／ `🚧 進行中` ／ `⏳ 待辦` ／ `🔮 未來擴充（V2+）`

---

## Phase 0：規劃與文件建置（目前階段）

- [x] ✅ 完成首輪 `/grill-me` 核心方向與介面範例確認（技術棧、雙模式、戰鬥方向、家園逆向掉落、橫式 2.5D 等角視角、美術雙場景反差）
- [x] ✅ 建立 [AGENTS.md](../AGENTS.md) 與 [README.md](../README.md)
- [x] ✅ 建立核心設計文件（[GDD.md](GDD.md)、[COMBAT_MECHANICS.md](COMBAT_MECHANICS.md)、[HOMELAND_AND_REALM.md](HOMELAND_AND_REALM.md)）
- [x] ✅ 建立架構、美術管線與工作流（[ARCHITECTURE.md](ARCHITECTURE.md)、[ART_PIPELINE.md](ART_PIPELINE.md)、[WORKFLOW.md](WORKFLOW.md)）
- [ ] ⏳ 補齊「待決定事項」中的 MVP 細節（見下方清單）
- [ ] ⏳ 本機桌機準備 Godot 4.8-stable 與 Android Export Templates

---

## Milestone 0：Godot 4 專案骨架與基礎建設

- [ ] ⏳ 建立 `project.godot`（橫式基準解析度、繁體中文字型、`.gitignore`）
- [ ] ⏳ 建立 `scripts/autoload/` 基礎框架（`GameState`、`DataDB`、`SaveManager`、`SceneRouter`）
- [ ] ⏳ 建立初版 JSON 範本（`elements.json`、`statuses.json`、`combat_balance.json`、`enemies.json`、`items.json`、`buildings.json`）
- [ ] ⏳ 驗證最簡單的「空白家園 ⇄ 空白塔層」一鍵切換與本地自動存檔

---

## Milestone 1：核心可玩原型（Vertical Slice / MVP）

> 目標：**用佔位圖跑通完整「主塔 ⇄ 家園 ⇄ 隨機秘境」核心循環**，在這個階段就能開始實際試玩與調整手感！

- [ ] ⏳ 實作無頭 `CombatEngine`（屬性克制、基礎異常狀態、技能／能量／CD、行動選項、傷害預估）與單元測試
- [ ] ⏳ 實作**固定主塔**最小版（3 層手工 JSON 樓層、鑰匙／門／寶箱／樓梯、**獨立回合制戰鬥畫面**）
- [ ] ⏳ 實作**家園**最小版（`16×16` 2.5D 等角網格、自由擺放與收回基礎火／水／木環境設施、即時統計環境屬性權重）
- [ ] ⏳ 實作**隨機秘境**最小版（程序生成小地圖、**原格回合戰鬥**、怪物受家園環境強化、**逆向掉落**）
- [ ] ⏳ 實作爬塔與家園之間**隨時無損切換**
- [ ] ⏳ **試玩檢討點**：評估戰鬥節奏、逆向掉落是否卡手、觸控操作是否流暢

---

## Milestone 2：V1 完整功能與美術整合

- [ ] ⏳ 串接家園四大功能建築 UI：**鐵匠鋪／工坊**、**煉金屋／廚房**、**商店／交易站**、**天賦樹／技能調整面板（類 PoE 骨架）**
- [ ] ⏳ 實作 D2 式**隨機裝備詞綴生成器**（白／藍／黃／橘稀有度、符文鑲嵌、洗鍊）與遺物系統
- [ ] ⏳ **依試玩體感迭代**技能與天賦樹節點設計（可能多輪調整）
- [ ] ⏳ 擴充固定主塔內容（例如 20 層與多個主題區＋ Boss 戰）與平衡表
- [ ] ⏳ 匯入透過 **Google Gemini** 生成的第一批正式美術資產（見 [ART_PIPELINE.md](ART_PIPELINE.md)）
- [ ] ⏳ Android 實機打包測試（Safe Area、觸控、背景恢復存檔、效能調校）

---

## Phase 2：V2+ 後期擴充（核心完成後再慢慢設計）

- [ ] 🔮 **地形與場地機關**（地板屬性、可破壞牆壁、陷阱、開關、推動方塊、光暗視野等） **[使用者明確延後]**
- [ ] 🔮 **休息屋／旅館**功能建築評估
- [ ] 🔮 **居民／NPC 系統**（入住、任務、定時基礎產出）
- [ ] 🔮 音效／BGM 完整化、過場與戰鬥演出打磨
- [ ] 🔮 多層次天賦樹擴充與進階秘境詞條（類似地圖裝置）
- [ ] 🔮 Google Play 上架準備（`.aab`、簽章金鑰、API 36 合規驗證）

---

## 待決定事項（Open Questions 彙整）

| 編號 | 議題 | 影響文件 | 狀態 |
| :--- | :--- | :--- | :--- |
| Q1 | 屬性清單採 5 屬性（火／水／木／光／暗）或精簡版（火／水／木／無）？ | `COMBAT_MECHANICS.md` | ⏳ 待討論 |
| Q2 | 主塔 V1 目標樓層數與主題分區規劃？ | `GDD.md` | ⏳ 待討論 |
| Q3 | 主塔與隨機秘境各自的死亡／撤退懲罰規則？ | `GDD.md` | ⏳ 待討論 |
| Q4 | 逆向掉落具體分布（嚴格排除自身 vs 極低機率掉自身；是否保留基礎中立材料保底）？ | `HOMELAND_AND_REALM.md` | ⏳ 待討論 |
| Q5 | 主塔獨立戰鬥中是否允許直接回家園（建議 MVP 先限非戰鬥時切換）？ | `HOMELAND_AND_REALM.md` | ⏳ 待討論 |
| Q6 | 回合內「換裝」與「用道具」是否消耗 1 回合行動？ | `COMBAT_MECHANICS.md` | ⏳ 待討論 |
| Q7 | 技能與類 PoE 天賦樹的具體結構與數值 | `HOMELAND_AND_REALM.md` | ⏳ 待試玩後調整 |
