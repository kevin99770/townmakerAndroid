# AGENTS.md — 專案協作規則與開發規範

本檔案定義 AI 代理程式與開發者在 `townmakerAndroid` 專案中的共同協作準則。所有對話與程式碼變更皆須遵循此規範。

## 1. 語言與溝通規則（支援中／英切換）

- **預設語言**：一律使用**繁體中文（台灣用語）**進行回覆、規劃、程式碼註解說明與 `.md` 文件撰寫。
- **專有名詞對照**：提到 Godot 編輯器介面按鈕、引擎類別、Android 設定項或 Antigravity 功能時，保留英文原名於括號內（例如：`TileMapLayer`、`Export Templates`、`Settings`），方便對照查找。
- **動態語言切換**：若使用者在對話中提出切換需求（例如「請改用英文回覆」或 `Switch to English`），立即切換為指定語言，直到再次要求切換為止。
- **程式碼與識別符**：GDScript 類別、函式、變數、檔名、JSON Key 一律使用**英文**（遵守 GDScript `snake_case` / `PascalCase` 命名慣例）。

## 2. 專案定位與核心技術基準

- **目標平台**：Android（橫式 Landscape、觸控優先）。
- **遊戲引擎**：Godot 4（建議 `4.8-stable` Standard 版，使用 **GDScript**，**不使用 `.NET/C#`**）。
- **視角規格**：2.5D 等角視角（Isometric，2:1 菱形底座）。
- **美術資產來源**：由開發者另行透過外部 **Google Gemini** 生成去背 PNG，再匯入 Godot。**未經明確要求，AI 不要在對話中批次生成大量美術資產，避免消耗過多 token。**

## 3. 文件優先（Docs-First）與架構原則

1. **任何系統實作前，先核對並同步更新對應的 `docs/*.md`**：
   - 遊戲總體與範圍：`docs/GDD.md`
   - 戰鬥規則與公式：`docs/COMBAT_MECHANICS.md`
   - 裝備、詞綴與灌注：`docs/EQUIPMENT_AND_AFFIXES.md`
   - 技能、屬性與天賦樹：`docs/SKILLS_AND_TALENTS.md`
   - 怪物、主塔與秘境數值：`docs/MONSTERS_AND_TOWER.md`
   - 家園、環境與逆向秘境：`docs/HOMELAND_AND_REALM.md`
   - 建築、居民、委託與外觀：`docs/BUILDINGS_AND_RESIDENTS.md`
   - 技術架構與資料格式：`docs/ARCHITECTURE.md`
   - 美術規格與 Gemini 提示詞：`docs/ART_PIPELINE.md`
   - 開發與驗證流程：`docs/WORKFLOW.md`
   - 測試、洩漏排查與上架：`docs/TESTING_AND_RELEASE.md`
   - Android 實機試玩清單：`docs/PLAYTEST_CHECKLIST.md`
   - 新對話交接快照：`docs/HANDOFF.md`
   - 里程碑與待辦清單：`docs/ROADMAP.md`
   - 版本演進紀錄：`docs/CHANGELOG.md`
   - 待討論事項追蹤：`docs/OPEN_QUESTIONS.md`
2. **核心邏輯與 UI 分離（Headless Core）**：
   - 「固定主塔（獨立回合制戰鬥畫面）」與「隨機秘境（原格回合操作）」**必須共用同一套戰鬥與數值規則引擎**，禁止撰寫兩份獨立公式。
3. **資料驅動（Data-Driven）**：
   - 怪物、屬性克制表、異常狀態、技能、裝備詞綴、建築物、家園環境權重、天賦樹節點皆以外部資料檔（JSON / Godot `Resource`）定義，**禁止寫死在 UI 腳本中**。
   - **技能與天賦樹**目前屬於「待試玩迭代」模組，設計時務必保持高彈性與可抽換性。
4. **階段範圍紀律**：
   - 「地形與場地機關（破壞牆、陷阱、推方塊等）」已明確延後至 **V2+**，在 MVP / V1 核心完成前不要提前實作。
   - 「休息屋／旅館」與「NPC 居民系統」同樣列為未來擴充候補。
5. **保持純文字、Git 友善**：
   - 優先修改 `.md`、`.gd`、`.json`、`.tres`、`.tscn` 等純文字檔；不要提交暫存檔、匯出的 `.apk` / `.aab` 或本機簽章金鑰（`.keystore`）。

## 4. 修改與驗證守則

- 每次完成一個功能切片或設計修改時，同步更新 `docs/ROADMAP.md` 的狀態或「待決定事項（Open Questions）」。
- 若變更涉及數值平衡、逆向掉落規則或檔案格式（如 JSON schema / 存檔格式），必須在對應 `.md` 記錄原因與遷移方式。
- 不確定設計細節時，優先提出選項與推薦方案與使用者確認，而非自行假設後大規模實作。
- 保留與本次任務無關的既有註解與文件內容。
