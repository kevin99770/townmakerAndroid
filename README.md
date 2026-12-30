# townmakerAndroid

一款針對 **Android（橫式 Landscape）** 開發的 **2.5D 等角視角（Isometric）** 策略遊戲，結合：

- **固定主塔（經典魔塔模式）**：手工固定樓層、鑰匙與資源精算，遇敵進入**獨立回合制戰鬥畫面**。
- **隨機秘境（類魔法門 Roguelite 模式）**：單一角色、回合制格子探索、**地圖原格直接戰鬥**，並融合 **D2 式隨機詞綴掉寶**。
- **隨時切換的家園系統**：爬塔過程中可隨時返回家園並保留進度；提供鐵匠鋪、煉金屋、商店、類 PoE 天賦樹／技能調整，以及核心特色——**「家園環境影響秘境怪物屬性與逆向掉落」**。

> 目前階段：**V1 擴充與實機打磨（`v1.20.0-test`）**  
> 遊戲引擎：**Godot 4（`4.8-stable` Standard / GDScript）**  
> 美術管線：**外部 Google Gemini 生成 → 去背與裁切 → 匯入 Godot**

---

## 文件導覽

| 文件 | 說明 |
| :--- | :--- |
| [AGENTS.md](AGENTS.md) | AI 代理程式與開發者協作規則（含預設繁體中文／動態英文切換規則） |
| [docs/HANDOFF.md](docs/HANDOFF.md) | **新對話快速交接指南**：目前版本快照、系統地圖、技術紅線、驗證指令與新對話開場範本 |
| [docs/GDD.md](docs/GDD.md) | 遊戲總體設計文件：核心願景、雙模式循環、功能範圍與非目標 |
| [docs/COMBAT_MECHANICS.md](docs/COMBAT_MECHANICS.md) | 戰鬥與策略機制：屬性克制、**四大元素反應連鎖／元素護盾破盾／蓄力斷招與完美格擋**、異常狀態、速度連擊、2× 倍速、破防＋承傷清掃與戰術手冊 |
| [docs/EQUIPMENT_AND_AFFIXES.md](docs/EQUIPMENT_AND_AFFIXES.md) | 裝備系統總覽：5 稀有度（含翠綠套裝）、16 基底、24 詞綴 `T1～T5` 與 `S+～C` 評等、掉寶即時比對浮卡、背包智慧排序與 `▲` 升級角標、批次分解預覽、7 套裝、10 傳說、功能卡、淬鍊升等與灌注 |
| [docs/SKILLS_AND_TALENTS.md](docs/SKILLS_AND_TALENTS.md) | 14 招主動技能（5 基礎＋9 裝備專屬，Lv.1～Lv.5）、四大基礎屬性、53 節點三階（小／中／大天賦）交聯星盤（9 核心）與 3 組全套裝備流派預設 |
| [docs/MONSTERS_AND_TOWER.md](docs/MONSTERS_AND_TOWER.md) | 16 種怪物狩獵圖鑑（含擊殺／精通統計、**護盾與蓄力重擊表**）、固定主塔 20 層（4 頭目二階＋通關榮耀總覽＋惡夢主塔 NG+ 與隨機秘境）、共用詞綴與秘境 5 層檢查點 |
| [docs/HOMELAND_AND_REALM.md](docs/HOMELAND_AND_REALM.md) | 家園建造、**冒險懸賞板（16 契約輪替＋連單星鑽卡）**、8 步驟新手引導、領地總覽、四向視角旋轉／透視／翻轉、16 項成就、秘境 20F 解鎖與 5 層起跳點、**18 張局內三選一聖印**、8 奇遇／8 詞條、單局戰報與逆向掉落 |
| [docs/BUILDINGS_AND_RESIDENTS.md](docs/BUILDINGS_AND_RESIDENTS.md) | 14 種建築／設施／裝飾、繁榮度公式、8 位居民、3 條委託、拉霸機率與外觀工坊 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Godot 4 技術架構、主標題＋3 槽多存檔系統、44 份 JSON、16 個無頭核心引擎與存檔格式 |
| [docs/ART_PIPELINE.md](docs/ART_PIPELINE.md) | 視覺風格規範、統一 2:1 等角規格、Google Gemini 產圖提示詞範本與資產清單 |
| [docs/WORKFLOW.md](docs/WORKFLOW.md) | 開發流程、Git 規範、環境準備、資料變更與 Android 打包驗證清單 |
| [docs/TESTING_AND_RELEASE.md](docs/TESTING_AND_RELEASE.md) | 無頭 CI、6 套測試（2,151 項檢查）、`ObjectDB` 洩漏排查、Android 紅線與 Google Play 上架清單 |
| [docs/PLAYTEST_CHECKLIST.md](docs/PLAYTEST_CHECKLIST.md) | Android 實機試玩驗收手冊（`v1.20.0-test` 12～18 分鐘實測步驟與回饋範本） |
| [docs/ROADMAP.md](docs/ROADMAP.md) | 里程碑規劃（MVP → V1 → V2+）、任務追蹤與待決定事項彙整 |
| [docs/CHANGELOG.md](docs/CHANGELOG.md) | `v0.1.0`（Milestone 0）～`v1.20.0` 完整版本演進與提交紀錄 |
| [docs/OPEN_QUESTIONS.md](docs/OPEN_QUESTIONS.md) | 待討論／保留設計議題集中追蹤（`T1～T5` 門檻與天賦／技能試玩平衡微調等） |

---

## 快速開始（本機開專案／新對話接續）

1. **新對話繼續開發**：直接閱讀 [docs/HANDOFF.md](docs/HANDOFF.md) 並貼上文末開場範本即可接續。
2. **本機開啟編輯器**：安裝 **Godot 4.8-stable（Standard 版，非 `.NET` 版）** 並匯入本專案 `project.godot`。
3. **Android 打包**：於 Godot 編輯器安裝對應版本 **Export Templates**（`Editor` → `Manage Export Templates...`），並依 [docs/WORKFLOW.md](docs/WORKFLOW.md) 與 [docs/TESTING_AND_RELEASE.md](docs/TESTING_AND_RELEASE.md) 配置 OpenJDK 17 與 Android SDK。
4. **產生美術圖**：請先閱讀 [docs/ART_PIPELINE.md](docs/ART_PIPELINE.md) 鎖定尺寸與風格提示詞，避免素材規格不一致。