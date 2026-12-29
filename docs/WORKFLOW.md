# WORKFLOW — 開發、協作與驗證流程

本文件定義從「規劃 → 實作 → 美術整合 → 測試 → Android 打包」的標準工作流程，確保雲端 AI 協作與本機桌機開發順暢銜接。

---

## 1. 雙環境協作模式（雲端 VM ⇄ 本機桌機）

| 階段 | 主要地點 | 負責工作 |
| :--- | :--- | :--- |
| **設計文件、資料 JSON、核心 GDScript、單元測試** | 雲端開發環境（Antigravity）或本機 | 撰寫與維護 `.md`、`.json`、`.gd` 與場景架構，透過 Git 同步至 GitHub。 |
| **視覺化微調、手感試玩、Android 實機打包** | 使用者主力桌機 | 安裝 Godot 4.8-stable（Standard）＋ Android Export Templates，執行 `git pull` 開啟測試與匯出 `.apk` / `.aab`。 |
| **正式美術素材生成** | 外部 Google Gemini | 依 [ART_PIPELINE.md](ART_PIPELINE.md) 規格產圖、去背裁切後放入 `assets/`。 |

---

## 2. 本機桌機一次性環境準備清單

1. 下載安裝 **Godot 4.8-stable（Standard 版，不要選 `.NET` 版）**。
2. 開啟 Godot → `Editor` → `Manage Export Templates...` → 安裝完全相同版本的匯出範本。
3. 設定 Android 打包工具鏈（擇一）：
   - 使用 **Godot 4.8** 內建的自動設定 Android / Java SDK 功能。
   - 或沿用 **Android Studio**：確認具備 **OpenJDK 17** 與 **Android SDK**（含 `platform-tools`、`build-tools`、`cmdline-tools`），並於 `Editor Settings` → `Export` → `Android` 設定 `Java SDK Path` 與 `Android SDK Path`。
4. 安裝並登入 Git，將 `kevin99770/townmakerAndroid` clone 至本機。
5. （選用）準備一台開啟 USB 偵錯的 Android 實機或模擬器。

---

## 3. 標準功能開發流程（每個小任務都走這 6 步）

```text
1. 確認規格 ──► 檢閱對應 docs/*.md，有未決問題先討論確認
      │
2. 更新資料 ──► 若有新怪物／技能／詞綴／建築／天賦，先定義 data/*.json
      │
3. 撰寫核心 ──► 先寫純邏輯（scripts/core/），確保主塔與秘境共用
      │
4. 串接畫面 ──► 製作或更新 Godot 場景與 UI（先用佔位圖即可）
      │
5. 驗證測試 ──► 跑核心單元測試 + 實際在 Godot Play 模式試玩關鍵路徑
      │
6. 同步文件 ──► 更新 docs/ROADMAP.md 與相關說明，提交 Git commit
```

---

## 4. 數值與設計變更流程

由於「**技能／天賦樹**」與「**逆向掉落平衡**」預計會多次試玩調整，請遵循以下紀律：
- 調數值**優先修改 `data/*.json`**，不要在程式碼內寫死 magic number。
- 重大規則變更（例如逆向掉落改為 `weighted_other`、調整屬性克制倍率）需同步更新 `docs/COMBAT_MECHANICS.md` 或 `docs/HOMELAND_AND_REALM.md` 的紀錄。
- 變更存檔欄位時，務必同步提升 `schema_version` 並寫好舊檔升級處理。

---

## 5. Git 分支與提交規範

- **主分支**：`main`（盡量維持隨時可開啟、不報錯的狀態）。
- **功能分支**：較大的系統建議開短分支，例如 `feat/combat-engine`、`feat/homeland-grid`、`docs/balance-update`。
- **提交訊息前綴**：
  - `docs:` 文件與規劃更新
  - `feat:` 新增遊戲功能
  - `data:` 調整 JSON 數值／樓層／詞綴
  - `art:` 新增或替換美術／音效資產
  - `fix:` 修復錯誤
  - `refactor:` 重構（不改變玩法行為）
- **禁止提交至 Git**：`.keystore` 簽章金鑰、金鑰密碼、匯出的 `.apk` / `.aab`、`.godot/` 編輯器快取目錄。

---

## 6. Android 測試與發布驗證清單

在匯出給實機測試前，逐項檢查：
- [ ] Godot `Project Settings` 確認方向為 **Landscape（橫式）**，適配模式正確，無裁切到主要按鈕。
- [ ] Safe Area（瀏海／挖孔／系統列）未遮擋頂部「回家園／進塔」按鈕與資源列。
- [ ] 手機觸控點擊格子準確，底部技能與導覽按鈕好按不誤觸。
- [ ] **爬塔 ⇄ 家園隨時切換**後，樓層、怪物狀態、角色血量／CD 完整保留。
- [ ] 切換至背景／強制關閉再重開 App，存檔可正常讀取。
- [ ] 確認未將 debug 測試按鈕或測試金幣留在正式 Release build 中。
- [ ] 若目標為 Google Play 上架，確認 Target SDK 符合最新商店規範（如 API 36 / Android 16）並使用 `.aab` 格式打包與簽章。

---

## 7. 自動化 CI 與 Android 匯出輔助腳本

- **GitHub Actions CI**：[.github/workflows/godot-ci.yml](../.github/workflows/godot-ci.yml) — 每次 push / PR 至 `main` 時自動下載 Godot `4.8-stable` headless 版，驗證 42 份 JSON 語法、專案匯入、全部 **6 組**無頭測試套件與啟動檢查。完整驗證指令、`ObjectDB` 洩漏排查與 Google Play API 36 上架清單見 [TESTING_AND_RELEASE.md](TESTING_AND_RELEASE.md)。
- **版本演進紀錄**：各版本摘要與提交雜湊另獨立維護於 [CHANGELOG.md](CHANGELOG.md)。
- **Android 匯出腳本**：[scripts/tools/export_android.sh](../scripts/tools/export_android.sh) — 在本機桌機已安裝 Godot、Export Templates、JDK 17 與 Android SDK 並建立好 `export_presets.cfg` 後執行：
  - Debug APK：`./scripts/tools/export_android.sh debug`
  - Release AAB：`./scripts/tools/export_android.sh release`
