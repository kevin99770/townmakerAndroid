# HANDOFF — 跨對話專案交接與快速接續指南

> **最後更新**：2026-12-30（對應版本：**`v1.20.0-test`／`versionCode 28`**）  
> **用途**：讓你在開啟全新對話時，AI 與開發者能於數秒內完整掌握目前進度、Git／PR 狀態、架構地圖、技術紅線與驗證指令，**直接無縫銜接下一版（`v1.21.0`）開發**，不重複掃描與浪費額度。

---

## 1. 目前狀態快照（Snapshot）

| 項目 | 目前現況 |
| :--- | :--- |
| **最新版本** | **`v1.20.0-test`**（`export_presets.cfg` `version/code=28`、`version/name="1.20.0-test"`，`HomelandModals.APP_VERSION_TEXT` 同） |
| **GitHub 倉庫** | `kevin99770/townmakerAndroid`（預設分支 `main`） |
| **分支與 PR 狀態** | **PR #1 與 PR #2（`v1.17.0`＋`v1.18.0`）皆已合併進 `main`（`ef7df68`）**；本次 `v1.20.0` 基於 `feat/v1.19.0` 推送至 **`feat/v1.20.0`** 並開啟 **PR #4**（完整涵蓋 `v1.19.0`＋`v1.20.0`），合併 PR #4 即可同步收斂 PR #3，勿手動單獨合併 PR #3。 |
| **最新測試 APK** | `townmaker-debug-1.20.0-20261230.apk`（`versionCode 28`，v2/v3 簽章驗證通過） |
| **Google Drive 私人上傳** | 目標資料夾 ID：`0AIhTUBfhaA8yUk9PVA`（嚴格僅限擁有者 `s558869s@gmail.com` 私人存取，每次上傳皆須驗證權限清單僅有 1 筆 owner） |
| **自動化驗證基準** | **44 份 JSON**（皆含 `schema_version`）、**全 6 套單元測試 `2,151` 項 100% PASS**、**全 5 場景＋新彈窗 `--verbose` 0 錯誤／0 警告／0 `ObjectDB` 洩漏**、**18 份 `.md` 文件 `BROKEN_LINKS=0`** |

---

## 2. 已實裝完整系統地圖（`v0.1.0` ～ `v1.20.0`）

### 2.1 五大場景與入口流程
1. **主標題畫面**（[main.tscn](../scenes/main/main.tscn) / [main_entry.gd](../scripts/ui/main_entry.gd)）：繼續冒險、建立新存檔、讀取／管理 3 槽位存檔（含時間戳／摘要／二次確認刪除）、全域系統設定（音效／BGM／預設戰鬥倍速）。
2. **家園村莊**（[homeland_placeholder.gd](../scripts/ui/homeland_placeholder.gd) / [homeland_canvas.gd](../scripts/world/homeland_canvas.gd) / [homeland_modals.gd](../scripts/ui/homeland_modals.gd)）：
   - `16×16` 2.5D 等角網格、四向 `90°` 視角旋轉（`0°/90°/180°/270°`）、透視（X-Ray）建造輔助、建築水平鏡像翻轉（`flip_h`）、直接拖曳建築換位、連續鋪／拆道路、3 組環境預設。
   - **8 步驟漸進式新手引導橫幅**（[tutorial_quests.json](../data/tutorial_quests.json) + [tutorial_guide.gd](../scripts/core/tutorial_guide.gd)）。
   - **冒險懸賞板（`📜懸賞(N)`）**（[bounties.json](../data/bounties.json) + [bounty_system.gd](../scripts/core/bounty_system.gd)）：16 張輪替契約（3 槽展示、解鎖秘境前不派發秘境單、每滿 3 單贈 `+15` 星鑽＋隨機功能卡、`35G` 刷新未完成契約）。
   - **領地總覽（`🏘領地`）**一鍵直達全設施（含懸賞提醒與入口）、**16 項里程碑成就（`🏆成就`）**、**圖鑑＋冒險生涯＋秘境戰績榜**、**鐵匠鋪**（5 欄格狀背包、5 種智慧排序＋`▲` 升級角標＋批次分解精準預覽、裝評、`S+～C` 評等、`⭐` 鎖定、一鍵配裝、流派快切、多元素注入鍛造、功能卡洗鍊、淬鍊升等、符文鑲嵌）、**煉金屋**、**商店**、**天賦石碑**（53 節點小／中／大三階四象限交聯星盤＋3 組含裝備全套流派預設）、**居民／3 條委託派遣**、**幸運拉霸攤**（5/15 抽雙保底）、**免費星鑽與純視覺外觀工坊**。
3. **固定主塔（20 層＋惡夢 NG+）**（[tower_placeholder.gd](../scripts/ui/tower_placeholder.gd) / [tower_canvas.gd](../scripts/world/tower_canvas.gd)）：
   - 4 主題區（1–5F 森林／6–10F 地泉／11–15F 熔岩／16–20F 岩洞）、主題傳送點、非戰鬥隨時免費回家與儲物空間換裝喝藥。
   - **嚴格「破防（`hero_atk > enemy_def`）＋承傷存活（`>= 1 HP`）」單怪與整層批次清掃**（頭目禁止清掃）。
   - 怪物情資顯示頭目元素護盾與蓄力重擊；擊敗 20F 穹岩古王自動彈出 **`TowerClearModal` 通關榮耀與終局解鎖總覽**（[tower_clear_modal.gd](../scripts/ui/tower_clear_modal.gd)）；惡夢掉落觸發非阻塞 **`LootDropBanner` 即時比對浮卡**（[loot_drop_banner.gd](../scripts/ui/loot_drop_banner.gd)）。
4. **固定主塔獨立回合制戰鬥**（[combat_screen.gd](../scripts/ui/combat_screen.gd)）：
   - 普攻／4 招主動技能（共 14 招可升至 Lv.5）／防禦／道具（耗 1 回合）、戰鬥禁換裝／無撤退、`1×/2×` 倍速、`↻ 重複上次行動`、**四大跨屬性元素反應連鎖（爆燃／蒸發／蔓生／結晶）、敵方元素護盾破盾（暈眩 1T＋易傷 35% 2T）、蓄力大招預告／斷招反噬／`防禦(完美反擊!)`**、4 大頭目半血二階狂暴（20F 土轉火並補 4 格盾）、勝利結算惡夢裝備評比、**`ℹ 戰術手冊`**（[tactical_guide_modal.gd](../scripts/ui/tactical_guide_modal.gd)）。
5. **隨機秘境（終局 D3 式多層推進）**（[realm_placeholder.gd](../scripts/ui/realm_placeholder.gd) / [realm_canvas.gd](../scripts/world/realm_canvas.gd)）：
   - 20F 通關後解鎖；入口支援 **每 5 層起始檢查點（`1F / 5F / 10F / 15F / 20F...`）** 與 **8 種地圖裝置詞條（最多選 2 項）**。
   - 5 大程序地貌、5 環境詞綴、8 種奇遇事件房、**18 張三選一局內聖印（`RealmBoonModal`，深潛換層與 5F+ 開局觸發、重抽 1 次、略過回血 20%、單局清空）**、原格回合戰鬥（長弓 3 格／法杖 2 格與反風箏 AI）、藍光菁英（2 格盾＋蓄力）與雙屬金色小黃王（4 格盾＋蓄力）、**家園環境強化怪物＋嚴格逆向掉落**、`LootDropBanner` 比對浮卡、通關 100%／撤退 70%／死亡 20% 結算與單局戰報卡（含 `boons_picked` / `boon_names`）。

### 2.2 16 個無頭核心引擎（`scripts/core/`）
- `combat_engine.gd`（含元素反應／破盾／蓄力斷招與完美格擋）、`status_system.gd`、`enemy_scaler.gd`、`drop_resolver.gd`、`environment_calc.gd`、`loot_generator.gd`（含 `compare_equipment_against_equipped` / `sort_equipment_indices`）、`element_infusion.gd`、`craft_card_system.gd`、`talent_calc.gd`、`realm_generator.gd`、`realm_map_device.gd`、`realm_boon_system.gd`、`bounty_system.gd`、`slot_machine.gd`、`achievement_system.gd`、`tutorial_guide.gd`

### 2.3 5 個 Autoload（`scripts/autoload/`，載入順序即以下順序）
1. `DataDB`（載入全部 44 份 JSON）
2. `GameState`（全局狀態、存檔遷移、局內聖印 API、懸賞板 API 與結算入口）
3. `SaveManager`（3 槽位存檔 `save_slot_0～2.json` ＋ `.bak` ＋ `save_meta.json`）
4. `SceneRouter`（標題／家園／主塔／戰鬥／秘境路由與 `pending_tower_clear_summary`）
5. `AudioManager`（程序合成 SFX/BGM［含 `reaction`/`shield_break`/`charge_warn`］與 `user://settings.json`）

---

## 3. 必守技術紅線與踩雷備忘（新對話請務必遵守）

1. **核心開發規範（見 [AGENTS.md](../AGENTS.md)）**：
   - 繁體中文（台灣用語）溝通與寫文件；GDScript 識別符／JSON Key 一律英文；僅用 Godot `4.8-stable` Standard + GDScript（不用 `.NET/C#`）。
   - **Docs-First**、**Headless Core 共用**（主塔與秘境禁止寫兩套戰鬥公式）、**Data-Driven JSON**（調數值優先改 `data/*.json`）。
   - **V1 範圍紀律**：地形與場地機關（破壞牆、陷阱、開關、推方塊）與休息屋／旅館明確延後至 **V2+**，勿提前實作。
   - 未經明確要求，不要批次呼叫生圖工具消耗額度。
2. **Android 16 音訊閃退紅線（Issue `#126555`）**：
   - `AudioStreamWAV` **嚴禁使用 `LOOP_FORWARD` 或非零 `loop_end`**；一律維持 `LOOP_DISABLED` ＋ `finished` 訊號循環與 32 樣本靜音尾段。
3. **Godot Autoload 編譯順序**：
   - `SaveManager` 在 `project.godot` 中早於 `SceneRouter` 載入，因此在 `save_manager.gd` 內必須用 `get_node_or_null("/root/SceneRouter")` 動態存取，不可直接寫 `SceneRouter.`；外部 `--script` 冒煙腳本若需呼叫引用 Autoload 的 `class_name` 腳本，請改於函式內用 `load("res://...")` 動態載入。
4. **`ObjectDB` 零洩漏守則**：
   - 凡於 UI 彈窗內以 `Dictionary` 保存遞迴 `Callable`（如 `render_ref`），必須在彈窗 `tree_exited` 訊號中清為 `Callable()` 並 `.clear()`，且所有改動後須跑 `--verbose` 驗證零洩漏。
5. **`SpriteLibrary` 靜態 API 名稱**：
   - 取得主角圖用 `SpriteLibrary.get_hero()`、建築圖用 `SpriteLibrary.get_building(id)`、怪物用 `SpriteLibrary.get_enemy(id)`（無 `get_character` / `get_homeland_object`）。
6. **Git 與雲端工具注意事項**：
   - **嚴禁提交**：`export_presets.cfg`、`.godot/`、`export/`、`*.apk`、`*.aab`、`*.keystore`。
   - **務必提交**：每次新增 `.gd` 後先跑 `godot --headless --path . --import` 並連同 `.gd.uid` 一併提交。
   - **GitHub 推送**：遠端沙盒直推 `main` 會被拒（HTTP 403），一律推送至新分支（例 `feat/v1.21.0`）並用 `gh pr create` 建立 PR。
   - **Google Drive CLI**：使用新版巢狀指令 `gdrive mutate upload ...` 與 `gdrive readonly permissions <ID> --json`，每次上傳 APK 後務必確認權限清單長度為 `1` 且僅有 `s558869s@gmail.com`（`owner`）。

---

## 4. 一鍵驗證指令集（開發環境基準）

```bash
# 1. 驗證 44 份 JSON 格式與 schema_version
python3 -c 'import json,pathlib; ps=sorted(pathlib.Path("data").rglob("*.json")); [json.loads(p.read_text())["schema_version"] for p in ps]; print(f"JSON_OK count={len(ps)}")'

# 2. 無頭資源匯入（更新 .uid 與全域 class_name）
/home/antigravity/.local/bin/godot --headless --path . --import

# 3. 跑完全 6 套無頭單元測試（基準：2,151 PASS）
for t in test_milestone0 test_milestone1_core test_milestone1_mvp test_milestone2 test_milestone2_v1 test_polish_v1; do
  timeout 45 /home/antigravity/.local/bin/godot --headless --path . --script "res://tests/${t}.gd"
done

# 4. 啟動冒煙（零洩漏檢查）
timeout 30 /home/antigravity/.local/bin/godot --headless --verbose --path . --quit-after 3
```

---

## 5. 待辦與下一階段建議（`v1.21.0+`）

1. **優先前置動作**：在 GitHub 合併 **PR #4**（`feat/v1.20.0` → `main`，已完整涵蓋 `v1.19.0`＋`v1.20.0`），並安裝 `townmaker-debug-1.20.0-20261230.apk` 依 [PLAYTEST_CHECKLIST.md](PLAYTEST_CHECKLIST.md) 實機試玩。
2. **依實機回饋優先微調項目**：
   - 元素反應倍率、破盾暈眩／易傷與蓄力斷招反噬傷害在實戰中的爽感與難度平衡。
   - 秘境 18 張局內聖印強度（如 `boon_glass_pact` / `boon_arcane_echo`）與 16 張懸賞契約目標量與星鑽／功能卡獎勵曲線。
   - `v1.18.0` 三階天賦樹（`Q7`）與 `T1～T5` 詞綴階級門檻（`Q9`）。
3. **後續高價值打磨候選**：
   - 實機各機型 Safe Area、橫式字體可讀性與效能調校；可選修補 `combat_engine.gd:1171` `preview_enemy_intent` 對 `hp_threshold` 鍵名對齊（現預設 0.50 無影響）。
   - Google Play 正式上架準備（API 36 `.aab`、獨立 Upload Keystore、正式圖文與資料安全表單）。
   - 若要展開 V2+ 擴充，再評估「地形與場地機關」與「休息屋／旅館／進階 NPC 互動」。

---

## 6. 新對話快速開場範本（直接複製貼上）

```text
我們繼續開發 kevin99770/townmakerAndroid！
請先閱讀 AGENTS.md 與 docs/HANDOFF.md 快速掌握 v1.20.0-test 現況、紅線與驗證方式（不必重掃全專案）。
這次我想調整／新增的項目如下：
1. （填入你的實機試玩回饋或新需求）
2. （選填）
```
