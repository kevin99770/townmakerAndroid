# ROADMAP — 里程碑與進度追蹤

> 狀態圖示：`✅ 已完成` ／ `🚧 進行中` ／ `⏳ 待辦` ／ `🔮 未來擴充（V2+）`  
> 各版本詳細異動已獨立拆至 [CHANGELOG.md](CHANGELOG.md)

---

## Phase 0：規劃與文件建置（已完成）

- [x] ✅ 完成首輪 `/grill-me` 核心方向與介面範例確認（技術棧、雙模式、戰鬥方向、家園逆向掉落、橫式 2.5D 等角視角、美術雙場景反差）
- [x] ✅ 建立 [AGENTS.md](../AGENTS.md) 與 [README.md](../README.md)
- [x] ✅ 建立核心設計文件（[GDD.md](GDD.md)、[COMBAT_MECHANICS.md](COMBAT_MECHANICS.md)、[HOMELAND_AND_REALM.md](HOMELAND_AND_REALM.md)）
- [x] ✅ 建立架構、美術管線與工作流（[ARCHITECTURE.md](ARCHITECTURE.md)、[ART_PIPELINE.md](ART_PIPELINE.md)、[WORKFLOW.md](WORKFLOW.md)）
- [x] ✅ 補齊完整數值參考與工程文件（[EQUIPMENT_AND_AFFIXES.md](EQUIPMENT_AND_AFFIXES.md)、[SKILLS_AND_TALENTS.md](SKILLS_AND_TALENTS.md)、[MONSTERS_AND_TOWER.md](MONSTERS_AND_TOWER.md)、[BUILDINGS_AND_RESIDENTS.md](BUILDINGS_AND_RESIDENTS.md)、[TESTING_AND_RELEASE.md](TESTING_AND_RELEASE.md)、[CHANGELOG.md](CHANGELOG.md)、[OPEN_QUESTIONS.md](OPEN_QUESTIONS.md)、[HANDOFF.md](HANDOFF.md)）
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

## Milestone 2：V1 完整功能與美術整合（目前階段：`v1.20.0-test` 實機試玩與迭代）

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
- [x] ✅ 完成 v0.9.0 四大基礎屬性、4 分支 29 節點天賦樹與主塔／秘境怪物強化詞綴：Lv.1 力／敏／智／體各 10 點、每升 1 級 +1 天賦點與 +5 自由屬性點；擴充類 PoE 四象限被動天賦樹（29 節點、5 核心 Keystone 與節點預覽確認）；實作相對暴擊率公式（`基本暴率 + 基本暴率 × 增加%`）與主塔／秘境共用怪物層數百分比強化詞綴（生命／傷害／暴率／防禦／疾速／吸血）
- [x] ✅ 完成 v1.0.0 家園生氣與雙循環深化：秘境進入前威脅／逆向掉落預覽卡、怪物詞綴地圖角標、4 大裝備套裝（2 件共鳴）、主動技能 Lv.1～Lv.5 升級、4 種零威脅裝飾與繁榮度、炊煙／野花／氣泡互動、8 位居民職能加成與委託派遣、3 組家園環境預設、圖鑑／首次導覽與獨立程序 BGM
- [x] ✅ 完成 v1.1.0 娛樂系統「幸運拉霸攤」：新增 `data/gacha.json`、`SlotMachine` 無頭引擎、家園跑馬燈拉霸攤（`lucky_stall`）、三軸交錯停止動畫、透明機率表、5/15 抽雙保底（稀有／傳說 `unique`）、單抽／5 連抽折扣與抽獎紀錄（全 6 套無頭測試共 1,047 項檢查通過）
- [x] ✅ 完成 v1.2.0 免費可肝「星鑽」與純視覺外觀工坊：新增 `data/cosmetics.json`、`CosmeticVFX`、勇者光環／移動星屑拖尾（主塔＋秘境）、家園 4 種天色主題、拉霸攤 3 款造型、繁榮度里程碑與 Boss／小黃王／頭獎星鑽來源（零 Pay-to-Win；全 6 套無頭測試共 1,071 項檢查通過）
- [x] ✅ 完成 v1.2.1 Android 閃退熱修復：修復 Godot `4.8.stable` OpenSL + `AudioStreamWAV.LOOP_FORWARD`（`loop_end = total`）在 Android 16 觸發 `AudioStreamPlaybackWAV::decode_samples` 越界讀取閃退（對齊上游 Issue `#126555`）；改用 `LOOP_DISABLED`＋`finished` 訊號主執行緒安全循環、32 樣本靜音保護尾段、淡入淡出及背景暫停恢復
- [x] ✅ 完成 v1.3.0 鐵匠鋪升級與格狀裝備重構：三子分頁（裝備背包／鍛造裝備／符文鑲嵌）、穿戴 4 格與 5 欄格狀背包（點擊後右側顯示完整數值與差值）、分類篩選、單件與批次分解（普通／藍白，二次確認防誤刪）、鎖定 1 條詞綴洗鍊（`data/recipes.json` + `LootGenerator`；全 6 套無頭測試共 1,127 項檢查通過）
- [x] ✅ 完成 v1.4.0 戰鬥儲物格狀檢視、地圖裝置詞條與秘境事件房：抽離共用 `EquipmentGridUI` 統一主塔／秘境儲物空間為方格＋右側詳情卡；新增 `RealmMapDevice` 與 6 種可選地圖裝置詞條（最多啟用 2 項）；新增 `data/realm_events.json` 5 種程序事件房（`run_buffs` 單局有效；全 6 套無頭測試共 1,157 項檢查通過）
- [x] ✅ 完成 v1.5.0 PoE 式 `T1～T5` 詞綴階級區間與儲物空間閉包洩漏修復：`data/affixes.json`（`schema_version: 3`）新增 `affix_tiers`、`LootGenerator` 依 `item_level` 解鎖階級與區間、`EquipmentGridUI`/鐵匠鋪顯示 `[T1]～[T5]` 徽章與 `(min～max)` 範圍；修復 `CombatStorageModal`/`RealmStorageModal` `render_ref` 循環參照（`--verbose` 零洩漏）；彙整 [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md)（全 6 套無頭測試共 1,600 項檢查通過）
- [x] ✅ 完成 v1.6.0 武器擴充與自由多元素碎片注入鍛造：新增 5 種武器（奧術法杖、獵影長弓［高傷／高暴／閃避］、雙影匕首、狂戰巨斧、堡壘戰鎚）、`ElementInfusion` 支援 0～4 種碎片風險注入（武器元素傷害／防具抗性／飾品功能）、`CombatEngine` 套用 `element_damage_bonus`；建立 [EQUIPMENT_AND_AFFIXES.md](EQUIPMENT_AND_AFFIXES.md)（全 6 套無頭測試共 1,646 項檢查通過）
- [x] ✅ 完成 v1.6.1 繁榮度與稱號對齊：`compute_homeland_prosperity()` 改讀功能建築 `prosperity`（`lucky_stall=28`）與 `cosmetics.json` 里程碑稱號（補齊 `500 奇蹟領地`；全 6 套無頭測試共 1,654 項檢查通過）
- [x] ✅ 完成 v1.7.0 家園／秘境深度強化：環境係數線性微調（`0.018 / 0.012`）、混搭雙屬性菁英／小黃王與逆向雙排除掉寶、秘境武器／技能遠程射程（`長弓3/法杖2`＋4 招遠程元素技＋Bresenham 視線檢查）與反風箏 AI（2 格追擊＋元素反擊彈；全 6 套無頭測試共 1,683 項檢查通過、`V170_SMOKE_OK` 零洩漏）
- [x] ✅ 完成 v1.8.0 實機體感與效能修復：修復天賦樹 `String min/max` 繪製中斷問題（`make_edge_key`）、新增家園建造模式直接拖曳建築換位、建立 `TouchScrollContainer` 全面替換 8 處捲動區支援直滑與慣性捲動、最佳化 `RealmCanvas` / `IsoGrid`（快取、視口裁切、關抗鋸齒折線、閒置降頻；全 6 套無頭測試共 1,702 項檢查通過、`V180_SMOKE_OK` 零洩漏）
- [x] ✅ 完成 v1.9.0 裝備調整功能卡、方格 `★T1`/`◆T2` 角標與家園／主塔手機渲染最佳化：新增 `craft_cards.json` + `CraftCardSystem`（鎖定洗鍊卡支援多條鎖定、無卡只能全洗；神聖重骰卡區間衝頂；昇華升階卡增詞／升階；主塔 Boss 必掉＋秘境低機率掉落）；`EquipmentGridUI` 統一加上 `★T1`/`◆T2` 角標；`HomelandCanvas` / `TowerCanvas` 全面導入快取、視口裁切與待機降頻（全 6 套無頭測試共 1,739 項檢查通過、`V190_SMOKE_OK` 零洩漏）
- [x] ✅ 完成 v1.10.0 主塔 4 大頭目二階狂暴、惡夢主塔 NG+、速度疾速連擊與戰鬥／主塔 QoL：4 位主塔頭目皆實作半血二階機制（20F 穹岩古王土轉火）；通關 20F 解鎖獨立進度惡夢主塔 NG+（高難度＋額外詞綴＋高裝等裝備／星鑽／功能卡，可切換與重置重刷）；無頭 `CombatEngine` 落地 `speed` 疾速連擊（主塔＋秘境共用）；新增戰鬥 `↻ 重複上次行動` 鈕與主塔非戰鬥 `儲物空間`（可即時換裝／補紅藍藥；全 6 套無頭測試共 1,804 項檢查通過、`V1100_SMOKE_OK` 零洩漏）
- [x] ✅ 完成 v1.11.0 家園 90° 四向視角旋轉、建築水平鏡像翻轉與透視（X-Ray）建造輔助：無頭 `IsoGrid` 新增 90° 旋轉雙射轉換，`HomelandCanvas` 支援 `0°/90°/180°/270°` 四向深度重排與點擊／建造／拖曳／鋪路完全對齊；新增 `SpriteLibrary` 底座鏡像與 `placed_objects[i].flip_h` 持久化（建造模式 `⇄ 翻轉建築朝向`＋奇數次旋轉門面自動連動）；新增右下角 `⟲ / ⟳ / 透視` 視角列半透明淡化建築與前排圍界樹（全 6 套無頭測試共 1,840 項檢查通過、`V1110_SMOKE_OK` 零洩漏）
- [x] ✅ 完成 v1.12.0 53 節點四象限跨界交聯天賦星盤、8 項新無頭戰鬥機制與 3 組流派構築預設：`talent_tree.json`（`schema_version: 3`）擴充至 53 節點／9 核心大點與 4 條跨分支交聯橋樑（移除起點仍全連通閉環）；無頭 `CombatEngine` 落地荊棘反傷、閃避反擊、暴擊護盾、防禦獲盾、異常目標增傷、技能耗魔減免、疾速連擊天賦加成與必中／禁暴；`TalentTreeCanvas` 支援雙指縮放平移、分支篩選、最短路徑沿路一鍵點亮與 BFS 安全單點退點；天賦石碑升級雙子分頁並新增 3 組流派構築預設（全 6 套無頭測試共 1,875 項檢查通過、`V1120_SMOKE_OK` 零洩漏）
- [x] ✅ 完成 v1.13.0 5 招新武器專屬技能、獨立翠綠「套裝」稀有度、7 大套裝共鳴與 24 詞綴／10 傳說：`skills.json`（`schema_version: 3`）擴充至 14 招主動技能（支援 2 段連擊、必中、任意異常追擊、額外吸血、命中護盾）；`affixes.json`（`schema_version: 4`）新增翠綠 `set` 獨立稀有度（8 件套裝範本、`✦套` 角標、批次分解保護）、5 條跨界詞綴與 4 件新傳說；`sets.json`（`schema_version: 2`）擴充至 7 套雙件共鳴（全 6 套無頭測試共 1,874 項檢查通過）
- [x] ✅ 完成 v1.14.0 戰鬥倍速 `1×/2×`、固定主塔弱怪一鍵掃蕩、即時傷害預覽與秘境 3 新奇遇／2 新詞條：持久化 `combat_speed` 支援雙模式＋設定切換；無頭 `CombatEngine.simulate_quick_sweep()` 開放非頭目安全壓制（`>= 65% HP`）一鍵掃蕩並統一 `GameState.settle_tower_enemy_victory()`；`preview_action_damage()` 提供主塔按鈕即時預估傷害與護盾；`realm_events.json` 擴充至 8 種事件房、`realm_rules.json` 擴充至 8 種地圖裝置詞條（套裝獵手／秘寶卡匣；全 6 套無頭測試共 1,902 項檢查通過）
- [x] ✅ 完成 v1.15.0 16 項里程碑成就系統與鐵匠鋪裝備淬鍊升等（`iLv +1`）：新增 `data/achievements.json` + `AchievementSystem`（4 大分類 16 項里程碑、家園 `🏆成就(N)` 紅點與一鍵全領星鑽／金幣／功能卡）；新增 `LootGenerator.upgrade_equipment_level()` 與 `GameState.upgrade_equipment_level()` 保留詞綴／符文／套裝並依勇者等級上限重算底材成長（全 41 份 JSON、6 套測試共 1,922 項檢查通過、`V1150_SMOKE_OK` 零洩漏）
- [x] ✅ 完成 v1.16.0 主塔敵方意圖預告、本層弱怪批次掃蕩、裝備收藏鎖定／一鍵最強配裝與圖鑑狩獵統計：無頭 `CombatEngine.preview_enemy_intent()` 預告下回普攻／防禦／暴擊傷害、異常機率、致命警示與頭目二階血線；`simulate_floor_quick_sweep()` 開放主塔頂列 `⚡ 掃蕩弱怪(N)` 連續安全清剿本層弱怪；新增 `LootGenerator.compute_equipment_power_score()`、裝備 `⭐` 收藏鎖定（防誤賣／誤分解）與 `GameState.auto_equip_best_gear()` 一鍵配裝；圖鑑新增冒險生涯總覽與 `player.bestiary_kills` 怪物解鎖／`★精通` 統計（全 41 份 JSON、6 套測試共 1,955 項檢查通過、`V1160_SMOKE_OK` 零洩漏）
- [x] ✅ 完成 v1.17.0 全套裝備流派預設、詞綴品質評等與 Roll% 檢視、秘境單局戰報／歷史戰績、雙模式戰術手冊與家園領地總覽：`save_build_preset`/`apply_build_preset` 支援同步換裝並還原武器專屬技（鐵匠鋪同步提供快切列）；`LootGenerator.evaluate_equipment_roll_quality()` 計算 `S+～C` 評等、神聖重骰提示與 `｜MAX!` 區間進度；秘境結算彈出 `RealmRunSummaryModal` 並持久記錄 `player.realm_records`（最佳紀錄＋最近 5 場）；新增共用 `TacticalGuideModal`（主塔戰鬥／秘境 `ℹ 戰術手冊`）與家園 `🏘領地` 一鍵直達總覽（全 41 份 JSON、6 套測試共 1,995 項檢查通過、`V1170_SMOKE_OK` 零洩漏）
- [x] ✅ 完成 v1.18.0 主標題畫面與 3 槽位多存檔、秘境 20F 通關解鎖與每 5 層檢查點、破防＋承傷掃蕩規則、三階天賦樹（小／中／大天賦）、全局難度與成長重平衡、8 步驟漸進式新手引導：新增正式標題畫面（繼續／新檔／3 槽讀刪管理／全域系統設定）與 `save_slot_0～2.json`；隨機秘境須擊敗主塔 20F 穹岩古王方解鎖，並於入口開放 `1F / 5F / 10F / 15F / 20F...` 檢查點起跳；重寫 `simulate_quick_sweep`／`simulate_floor_quick_sweep` 嚴格檢核 `hero_atk > enemy_def` 且勝後存活 `>= 1 HP`；重構 53 節點為小／中／大三階天賦並同步重平衡怪物／屬性／裝備成長曲線；新增 `data/tutorial_quests.json`＋`TutorialGuide` 8 步家園動態引導橫幅（全 42 份 JSON、6 套測試共 2,036 項檢查通過、`V1180_SMOKE_OK` 零洩漏）
- [x] ✅ 完成 v1.19.0 主塔 20F 通關榮耀慶祝總覽、掉寶即時比對浮卡、鐵匠鋪背包智慧排序／`▲` 升級角標／批次分解精準預覽：新增 `TowerClearModal`（20F 普通首通／惡夢制霸慶祝並引導無盡隨機秘境與惡夢 NG+）、`LootDropBanner`（右下角非阻塞比對浮卡，主塔惡夢掉落支援 `⚡ 立即穿戴`、秘境掉落／奇遇顯示待結算比對與儲物入口）、無頭 `compare_equipment_against_equipped()` / `sort_equipment_indices()` / `preview_salvage_batch()` 與戰鬥結算裝備評比（全 42 份 JSON、6 套測試共 2,078 項檢查通過、`V1190_SMOKE_OK` 零洩漏）
- [x] ✅ 完成 v1.20.0 四大跨屬性元素反應連鎖、敵方元素護盾破盾、蓄力預告／斷招／完美格擋、隨機秘境 18 張三選一局內聖印與家園 16 張冒險懸賞板：新增 `elements.json` v2（爆燃／蒸發／蔓生［保留冰凍＋禁回轉盾］／結晶［保留冰凍＋額外削盾+2］）、`combat_balance.json` v6、`enemies.json` v4（4 頭目＋4 中階精英＋秘境菁英/小黃王護盾與蓄力）、`realm_boons.json` + `RealmBoonSystem` + `RealmBoonModal`（深潛／5F+ 開局、重抽 1 次、略過回血 20%、離場清空）、`bounties.json` + `BountySystem`（3 槽輪替、未解鎖秘境排除秘境單、滿 3 單贈 15 星鑽＋功能卡、35G 刷新）（全 44 份 JSON、6 套測試共 2,151 項檢查通過、`V1200_SMOKE_OK` 零洩漏）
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

> 詳細背景、選項與討論紀錄已獨立彙整至 **[OPEN_QUESTIONS.md](OPEN_QUESTIONS.md)**。

| 編號 | 議題 | 結論／狀態 | 影響文件 | 狀態 |
| :--- | :--- | :--- | :--- | :--- |
| Q1 | 屬性清單 | **木／水／火／土 ＋ 物理（無屬性）**（未來可擴充光／暗） | `COMBAT_MECHANICS.md` | ✅ 已定案 |
| Q2 | 主塔 V1 目標樓層數與主題分區 | **MVP 3～5 層 → V1 20 層**（每 5 層 1 主題區＋階段 Boss） | `GDD.md` | ✅ 已定案 |
| Q3 | 主塔與秘境的死亡／撤退規則 | **主塔**：無撤退，死回主題第 1 層<br>**秘境**：通關 100% 材料＋新裝／撤退 70% 材料＋新裝／死留 20% 材料、失本次新裝 | `GDD.md` / `HOMELAND_AND_REALM.md` | ✅ 已定案 |
| Q4 | 逆向掉落具體分布與保底 | **嚴格排除自身屬性**＋剩餘 3 元素平均隨機＋**基礎中立材料固定掉落** | `HOMELAND_AND_REALM.md` | ✅ 已定案 |
| Q5 | 隨時回家園與秘境撤退界線 | **主塔非戰鬥**隨時免費回家保留進度；**秘境踏入後**不可暫存回家，僅靠出口／撤退／死亡結算 | `HOMELAND_AND_REALM.md` | ✅ 已定案 |
| Q6 | 回合內「換裝」與「用道具」規則 | **戰鬥中禁換裝**（非戰鬥可換）；**用道具耗 1 回合** | `COMBAT_MECHANICS.md` | ✅ 已定案 |
| Q7 | 技能與類 PoE 天賦樹的具體結構與數值 | 保留資料驅動骨架，試玩原型後反覆打磨 | `OPEN_QUESTIONS.md` | ⏳ 待試玩後調整 |
| Q8 | 裝備調整卡片系統（低機率掉落） | **`v1.9.0` 已實作**：鎖定洗鍊卡（有卡＋材料可勾選多條留存、無卡只能全洗）、神聖重骰卡、昇華升階卡 | `EQUIPMENT_AND_AFFIXES.md` / `craft_cards.json` | ✅ 已定案並實作 |
| Q9 | PoE 式詞綴階級（`T1～T5`） | **`v1.5.0` 已初版實作、`v1.9.0` 補齊方格 `★T1`/`◆T2` 角標**；門檻待試玩微調 | `OPEN_QUESTIONS.md` / `data/affixes.json` | ✅ 已初版實作 |
