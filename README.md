# townmakerAndroid

一款針對 **Android（橫式 Landscape）** 開發的 **2.5D 等角視角（Isometric）** 策略遊戲，結合：

- **固定主塔（經典魔塔模式）**：手工固定樓層、鑰匙與資源精算，遇敵進入**獨立回合制戰鬥畫面**。
- **隨機秘境（類魔法門 Roguelite 模式）**：單一角色、回合制格子探索、**地圖原格直接戰鬥**，並融合 **D2 式隨機詞綴掉寶**。
- **隨時切換的家園系統**：爬塔過程中可隨時返回家園並保留進度；提供鐵匠鋪、煉金屋、商店、類 PoE 天賦樹／技能調整，以及核心特色——**「家園環境影響秘境怪物屬性與逆向掉落」**。

> 目前階段：**V1 擴充與實機打磨（`v1.12.0-test`）**  
> 遊戲引擎：**Godot 4（`4.8-stable` Standard / GDScript）**  
> 美術管線：**外部 Google Gemini 生成 → 去背與裁切 → 匯入 Godot**

---

## 文件導覽

| 文件 | 說明 |
| :--- | :--- |
| [AGENTS.md](AGENTS.md) | AI 代理程式與開發者協作規則（含預設繁體中文／動態英文切換規則） |
| [docs/GDD.md](docs/GDD.md) | 遊戲總體設計文件：核心願景、雙模式循環、功能範圍與非目標 |
| [docs/COMBAT_MECHANICS.md](docs/COMBAT_MECHANICS.md) | 戰鬥與策略機制：屬性克制、異常狀態、速度疾速連擊、8 項跨界天賦機制與頭目二階 |
| [docs/EQUIPMENT_AND_AFFIXES.md](docs/EQUIPMENT_AND_AFFIXES.md) | 裝備系統總覽：稀有度、16 種基底、`T1～T5` 詞綴階級、功能卡洗鍊／重骰／升階、符文與多元素碎片灌注 |
| [docs/SKILLS_AND_TALENTS.md](docs/SKILLS_AND_TALENTS.md) | 9 招主動技能（Lv.1～Lv.5 升級）、四大基礎屬性、53 節點四樹跨界交聯天賦星盤（9 核心）與 3 組流派預設 |
| [docs/MONSTERS_AND_TOWER.md](docs/MONSTERS_AND_TOWER.md) | 16 種怪物圖鑑、固定主塔 20 層（4 大頭目二階＋惡夢主塔 NG+）、共用詞綴與隨機秘境規則 |
| [docs/HOMELAND_AND_REALM.md](docs/HOMELAND_AND_REALM.md) | 家園建造、四向視角旋轉／透視／建築翻轉、環境影響秘境與逆向掉落核心設計 |
| [docs/BUILDINGS_AND_RESIDENTS.md](docs/BUILDINGS_AND_RESIDENTS.md) | 14 種建築／設施／裝飾、繁榮度公式、8 位居民、3 條委託、拉霸機率與外觀工坊 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Godot 4 技術架構、目錄結構、Isometric 實作、無頭核心引擎與存檔格式 |
| [docs/ART_PIPELINE.md](docs/ART_PIPELINE.md) | 視覺風格規範、統一 2:1 等角規格、Google Gemini 產圖提示詞範本與資產清單 |
| [docs/WORKFLOW.md](docs/WORKFLOW.md) | 開發流程、Git 規範、環境準備、資料變更與 Android 打包驗證清單 |
| [docs/TESTING_AND_RELEASE.md](docs/TESTING_AND_RELEASE.md) | 無頭 CI、6 套測試、`ObjectDB` 洩漏排查、Android 紅線與 Google Play 上架清單 |
| [docs/ROADMAP.md](docs/ROADMAP.md) | 里程碑規劃（MVP → V1 → V2+）、任務追蹤與待決定事項彙整 |
| [docs/CHANGELOG.md](docs/CHANGELOG.md) | `v0.1.0`（Milestone 0）～`v1.12.0` 完整版本演進與提交紀錄 |
| [docs/OPEN_QUESTIONS.md](docs/OPEN_QUESTIONS.md) | 待討論／保留設計議題集中追蹤（綠色套裝、`T1～T5` 門檻與天賦試玩微調等） |

---

## 快速開始（準備進入實作前）

1. 在開發機安裝 **Godot 4.8-stable（Standard 版，非 `.NET` 版）**。
2. 於 Godot 編輯器中安裝對應版本的 **Export Templates**（`Editor` → `Manage Export Templates...`）。
3. 配置 Android 打包工具鏈（Godot 4.8 自動安裝，或沿用 Android Studio 的 **OpenJDK 17** 與 **Android SDK**）。
4. 依據 [docs/WORKFLOW.md](docs/WORKFLOW.md) 的順序展開 **Milestone 0（Godot 專案骨架）**。
5. 產生美術圖前，請先閱讀 [docs/ART_PIPELINE.md](docs/ART_PIPELINE.md) 鎖定尺寸與風格提示詞，避免素材規格不一致。