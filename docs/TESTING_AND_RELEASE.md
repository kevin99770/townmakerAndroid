# TESTING_AND_RELEASE — 自動化測試、記憶體洩漏檢查與 Android 發布清單

本文件彙整 `townmakerAndroid` 的 **無頭驗證（Headless Verification）**、**GitHub Actions CI**、**`ObjectDB`／資源洩漏排查**、**Android 打包與簽章驗證**，以及 **Google Play 上架前（API 36）檢查清單**。日常開發與 Git 分支規範請參閱 [WORKFLOW.md](WORKFLOW.md)。

---

## 1. 基準環境與專案設定

| 項目 | 基準設定 | 來源 |
| :--- | :--- | :--- |
| 遊戲引擎 | **Godot `4.8-stable` Standard**（GDScript，不使用 `.NET/C#`） | [godot-ci.yml](../.github/workflows/godot-ci.yml) |
| 基準解析度／方向 | `1920×1080`、Landscape（`window/handheld/orientation=4`） | [project.godot](../project.godot) |
| 渲染器（Renderer） | `mobile`（`renderer/rendering_method="mobile"`） | [project.godot](../project.godot) |
| Android JDK | OpenJDK 17（或相容 `apksigner` 工具鏈之 OpenJDK） | [WORKFLOW.md](WORKFLOW.md) |
| JSON 資料檔數量 | **44 份**（24 份主資料＋20 份 `data/tower_floors/floor_*.json`，皆須含 `schema_version`） | `data/` |

---

## 2. 本機與 CI 標準驗證指令

每次推送至 `main` 或發起 PR 時，[godot-ci.yml](../.github/workflows/godot-ci.yml) 會依序執行下列步驟；本機修改完成後建議照順序跑一遍：

### 2.1 JSON 格式與 `schema_version` 檢查

```bash
python3 - <<'EOF'
import json, pathlib

paths = sorted(pathlib.Path("data").rglob("*.json"))
for p in paths:
    data = json.loads(p.read_text(encoding="utf-8"))
    assert "schema_version" in data, f"Missing schema_version in {p}"
print(f"JSON_OK count={len(paths)}")
EOF
```

### 2.2 無頭資源匯入（Headless Import）

修改新腳本、類別名稱（`class_name`）或新增 PNG 後務必先匯入一次，避免缺少 `.godot/` 快取或 `.uid`：

```bash
godot --headless --path . --import
```

### 2.3 全 6 套無頭單元測試

```bash
timeout 30 godot --headless --path . --script res://tests/test_milestone0.gd
timeout 30 godot --headless --path . --script res://tests/test_milestone1_core.gd
timeout 30 godot --headless --path . --script res://tests/test_milestone1_mvp.gd
timeout 30 godot --headless --path . --script res://tests/test_milestone2.gd
timeout 30 godot --headless --path . --script res://tests/test_milestone2_v1.gd
timeout 30 godot --headless --path . --script res://tests/test_polish_v1.gd
```

| 測試腳本 | 涵蓋範圍 | 最近一次（`v1.20.0`）檢查數 |
| :--- | :--- | :---: |
| [test_milestone0.gd](../tests/test_milestone0.gd) | 專案骨架、Autoload、空白場景切換與自動存檔 | `42` |
| [test_milestone1_core.gd](../tests/test_milestone1_core.gd) | `CombatEngine`、`StatusSystem`、`EnvironmentCalc`、`DropResolver` 核心公式 | `37` |
| [test_milestone1_mvp.gd](../tests/test_milestone1_mvp.gd) | 主塔 3 層基礎流程、家園網格、隨機秘境進出與結算 | `75` |
| [test_milestone2.gd](../tests/test_milestone2.gd) | `LootGenerator` 詞綴、家園建築功能與天賦樹計算 | `34` |
| [test_milestone2_v1.gd](../tests/test_milestone2_v1.gd) | 20 層主塔、Boss 遺物／符文、V1 擴充與相容性 | `555` |
| [test_polish_v1.gd](../tests/test_polish_v1.gd) | **四大元素反應連鎖、敵方元素護盾破盾／暈眩易傷、蓄力斷招與完美格擋、20F 二階轉火補盾、秘境 18 張三選一局內聖印、家園 16 張冒險懸賞板與連單大獎**、裝備即時比對／5 種排序／批次分解精準預覽、主塔 20F 通關榮耀總覽、3 槽位多存檔與全域設定、秘境 20F 通關解鎖與 5 層檢查點、破防＋承傷清掃規則、53 節點三階天賦星盤、全局重平衡、8 步新手引導、14 主動技、全套裝備流派預設、翠綠套裝＋7 套裝＋24 詞綴＋10 傳說、2× 倍速、敵方意圖預告、即時傷害預覽、8 奇遇／8 詞條、秘境戰報與戰績、16 成就、淬鍊升等、裝評／`S+～C` 評等／收藏鎖定／一鍵配裝、圖鑑狩獵、拉霸、星鑽外觀、功能卡、四頭目二階、惡夢 NG+、家園旋轉與翻轉 | `1,408` |
| **合計** | **全 6 套** | **`2,151` PASS** |

> 註：`test_polish_v1.gd` 會刻意模擬損毀存檔以驗證 `.bak` 還原機制，終端輸出預期會出現一筆模擬損毀錯誤／警告訊息，只要結尾印出 `POLISH_V1_TESTS_PASS` 且 exit code 為 `0` 即為正常。

### 2.4 啟動冒煙測試與 `ObjectDB` 洩漏排查

```bash
# 基本 3 幀啟動檢查
timeout 30 godot --headless --path . --quit-after 3

# 若改動 UI 彈窗、閉包 Callable 或動態建立 Node，額外加 --verbose 檢查退出時有無殘留
timeout 30 godot --headless --verbose --path . --quit-after 3
```

**最近一次（`v1.20.0`）冒煙紀錄**：
- `smoke_v1200.gd`（Title → Homeland `overview`/`bounties` → Tower 20F boss inspect → Combat live reaction/charge/`TacticalGuideModal` → Realm `RealmBoonModal`/boon pick/exit）：`V1200_SMOKE_OK`（`0` 錯誤、`0` 警告、`0` `ObjectDB` 洩漏；途中抓出並修復 `tower_placeholder.gd:801` 未跳脫百分比 `45%%`）。
- `--verbose --quit-after 3`：`CLEAN_EXIT_ZERO_LEAKS`（exit `0`）。

**排查重點**：
- 退出時確認**不得出現** `ObjectDB instances leaked at exit` 或 `resources still in use at exit`。
- **歷史案例（`v1.5.0` 修復）**：在 UI 彈窗內若以 `Dictionary` 保存遞迴 `Callable`（例如 `render_ref["fn"] = func(): ... render_ref["fn"].call()`），會產生循環參照導致退出洩漏；務必在彈窗 `tree_exited` 訊號中清為 `Callable()` 並呼叫 `.clear()`。

---

## 3. Android 已知相容性紅線

- **禁止在 `AudioStreamWAV` 使用 `LOOP_FORWARD` 或非零 `loop_end`**：Godot `4.8.stable` 在 Android 16 + OpenSL 下會觸發 `AudioStreamPlaybackWAV::decode_samples` 越界閃退（上游 Issue `#126555`）。本專案在 `v1.2.1` 已改採 `LOOP_DISABLED` ＋ `finished` 訊號主執行緒循環與靜音保護尾段（[audio_manager.gd](../scripts/autoload/audio_manager.gd)），未來調整音訊時請勿回退此做法。
- **Android 觸控雙重觸發與 Safe Area**：新增全螢幕介面或按鈕時需避開瀏海／系統列，並驗證拖曳／雙指捏合不會誤觸移動格子。

---

## 4. Android 打包與產物驗證

使用輔助腳本 [export_android.sh](../scripts/tools/export_android.sh)（需具備 `Export Templates`、Android SDK 與本機 `export_presets.cfg`）：

```bash
# 匯出測試用 Debug APK → export/android/townmaker-debug.apk
./scripts/tools/export_android.sh debug

# 匯出上架用 Release AAB → export/android/townmaker-release.aab
./scripts/tools/export_android.sh release
```

### 4.1 APK 產物檢查（建議每次發給實機測試前執行）

1. **簽章驗證**：
   ```bash
   "$ANDROID_HOME/build-tools/<version>/apksigner" verify --verbose export/android/townmaker-debug.apk
   ```
2. **版本號與內容物抽查**：
   - 確認 `version/code` 遞增、`version/name` 與 `HomelandModals` 顯示版本一致。
   - 確認 APK 壓縮包內已打包全部 `data/**/*.json`（44 份）、匯入後 `.ctex` 貼圖與 `arm64-v8a` `.so` 函式庫。
   - 記錄檔案大小與 SHA-256 前綴供測試回報比對。

---

## 5. Git 與敏感檔案衛生規範

**嚴禁提交至 Git**（已於 [.gitignore](../.gitignore) 排除大部分項目，`export_presets.cfg` 亦須維持不納入版控）：
- `export_presets.cfg`（若含本機路徑或簽章設定）、`*.local.cfg`
- `*.keystore`、`*.jks` 及任何金鑰密碼
- `export/`、`builds/`、`*.apk`、`*.aab`、`*.pck`、`*.zip`
- `.godot/` 快取、`*.tmp`、`*.log`

> **必備檔案**：每次新增 `.gd` 腳本時，記得連同 Godot 自動產生的對應 `.gd.uid` sidecar 一併提交。

---

## 6. Google Play 上架前最終檢查清單（API 36）

- [ ] `targetSdkVersion` 符合 Google Play 最新規定（如 **API 36 / Android 16**），以 **`.aab`** 格式打包。
- [ ] 使用正式 **Upload Keystore**（獨立保存並異地備份，絕不進 Git）完成 Release 簽章。
- [ ] 確認已移除任何 Debug 測試按鈕、測試資源或開發者訊息。
- [ ] 實機確認 **橫式（Landscape）**、**Safe Area**、**雙指縮放／虛擬方向鍵 `IsoDPad`**、**背景切換暫停音訊與恢復存檔**皆正常。
- [ ] 實機確認 **主塔 ⇄ 家園隨時切換**、**秘境深潛與撤離／陣亡結算**、**拉霸與星鑽外觀**（零 Pay-to-Win 說明一致）。
- [ ] 若未來導入內購或雲端存檔，補齊隱私權政策 URL、資料安全性表單（Data Safety）與商店分級問卷。
