# BUILDINGS_AND_RESIDENTS — 建築、繁榮度、居民、委託、拉霸與外觀系統

本文件彙整家園全部 **14 種建築／設施／裝飾**、**地表道路與繁榮度公式**、**8 位居民職能加成**、**3 條委託路線**、**幸運拉霸攤機率與保底**，以及 **免費星鑽與純視覺外觀工坊**。

> **資料來源（Data-Driven）**：[buildings.json](../data/buildings.json)、[residents.json](../data/residents.json)、[expeditions.json](../data/expeditions.json)、[gacha.json](../data/gacha.json)、[cosmetics.json](../data/cosmetics.json)  
> **核心邏輯**：[game_state.gd](../scripts/autoload/game_state.gd)（`GameState`）、[slot_machine.gd](../scripts/core/slot_machine.gd)（`SlotMachine`）、[environment_calc.gd](../scripts/core/environment_calc.gd)（`EnvironmentCalc`）

---

## 1. 家園 14 種建築、環境設施與裝飾（`buildings.json`）

- 家園網格為 **`16×16`** 2.5D 等角空間；新局啟動時 `GameState.ensure_starter_homeland_buildings()` 會在中央自動配置 **6 座功能建築**。
- 主要功能建築除 `citizen_house` 外皆限制 **`max_count: 1`**。

### 1.1 功能建築（6 種，皆為 `2×2`）

| ID | 名稱 | 上限 | 建造費用 | 解鎖功能／特殊屬性 |
| :--- | :--- | :---: | :--- | :--- |
| `forge` | 鐵匠鋪／工坊 | 1 | 木 10、石 10、金 50 | `forge`（裝備背包、多元素風險灌注鍛造、分解、鎖詞綴洗鍊、符文鑲嵌） |
| `alchemy_lab` | 煉金屋／廚房 | 1 | 木 12、石 6、金 50 | `alchemy`（合成大小紅藍藥水） |
| `shop_stall` | 商店／交易站 | 1 | 木 8、石 4、金 40 | `shop`（材料買賣與裝備出售） |
| `talent_monument` | 天賦石碑 | 1 | 石 12、金 60 | `talent_tree`（屬性配點、29 節點天賦樹、主動技能升級） |
| `citizen_house` | 市民房屋 | 無上限 (`0`) | 木 10、石 6、金 40 | `residents`（每棟增加 **`+3` 住房容量**） |
| `lucky_stall` | 幸運拉霸攤 | 1 | 木 8、石 6、金 60 | `lucky_slot`（金幣三軸娛樂抽獎，`prosperity: 28`） |

### 1.2 環境屬性設施（4 種，皆為 `1×1`，可免費收回）

> ※ **重要原則**：環境設施**不直接強化主角**，僅依權重強化隨機秘境怪物並提高稀有度加成（見 [MONSTERS_AND_TOWER.md](MONSTERS_AND_TOWER.md)）。

| ID | 名稱 | 屬性 | 建造費用 | 環境權重 |
| :--- | :--- | :---: | :--- | :---: |
| `env_spirit_tree` | 靈樹（木） | 木 | 木 4、木靈碎 2 | `wood: +10` |
| `env_water_spring` | 冰泉／水池（水） | 水 | 石 4、水靈碎 2 | `water: +10` |
| `env_fire_crystal` | 火水晶（火） | 火 | 石 4、火靈碎 2 | `fire: +10` |
| `env_earth_pillar` | 土晶簇／岩柱（土） | 土 | 石 6、土靈碎 2 | `earth: +10` |

### 1.3 零威脅溫馨裝飾（4 種，皆為 `1×1`，可免費收回）

| ID | 名稱 | 建造費用 | 繁榮度 |
| :--- | :--- | :--- | :---: |
| `decor_flower_bed` | 向日葵花圃 | 木 2、金 10 | `+12` |
| `decor_lantern` | 暖光石燈籠 | 石 2、金 12 | `+14` |
| `decor_fountain` | 村莊小噴泉 | 石 5、金 25 | `+24` |
| `decor_bench` | 木造休憩長椅 | 木 3、金 8 | `+10` |

---

## 2. 道路、環境預設與繁榮度計算

- **地表道路**：透過 `GameState.set_road()` 鋪設／移除（儲存於 `homeland.roads`），**不佔用建築碰撞格**，可自由穿行。
- **環境預設（3 組）**：`save_env_preset()` / `apply_env_preset()` / `clear_env_preset()` **僅替換 `category == "environment"` 設施**，完整保留所有功能建築、市民房屋、裝飾與道路。
- **繁榮度公式**（`GameState.compute_homeland_prosperity()`）：
  ```text
  base_score = Σ(裝飾 prosperity)
             + Σ(功能建築 prosperity，未指定時預設 20；lucky_stall 為 28)
             + 環境設施數 × 8
             + min(40, 道路格數) × 2
             + 居民數 × 15
  final_score = round(base_score × (1 + prosperity_bonus_ratio))
  ```
  > 稱號門檻：`<100 拓荒營地`、`100 初興小村`，`180` 以上直接對齊 [cosmetics.json](../data/cosmetics.json) `prosperity_milestones`（`180 溫馨聚落`、`260 繁華商鎮`、`360 璀璨聖都`、`500 奇蹟領地`）。

---

## 3. 居民名冊與職能加成（8 位，`residents.json`）

- 基礎住房容量（`base_housing_capacity`）為 **`3`**，初始即擁有 3 位居民；其餘隨主塔最高抵達樓層透過 `GameState.check_and_unlock_residents()` 自動解鎖招募。

| ID | 名稱 | 職稱 | 解鎖樓層 | 家園職能被動（`perk`） |
| :--- | :--- | :--- | :---: | :--- |
| `res_ming` | 阿明 | 村莊木匠 | 初始 (`0`) | 村莊繁榮度 **`+15%`**（`prosperity_bonus_ratio`） |
| `res_lina` | 莉娜 | 草藥學徒 | 初始 (`0`) | 煉金 **`25%`** 機率多產 1 瓶（`alchemy_bonus_chance`） |
| `res_chen` | 陳伯 | 老守衛 | 初始 (`0`) | 村莊委託收益 **`+15%`**（`expedition_bonus_ratio`） |
| `res_xiao_ai` | 小艾 | 森林偵察兵 | 主塔 **3F** | 秘境開箱／委託材料 **`+10%`**（`realm_material_bonus`） |
| `res_ye` | 阿葉 | 翡翠學者 | 主塔 **5F** | 主動技能升級消耗 **`-15%`**（`skill_upgrade_discount`） |
| `res_lan` | 小嵐 | 潮汐歌者 | 主塔 **10F** | 委託加速金幣消耗 **`-25%`**（`expedition_speedup_discount`） |
| `res_huo` | 阿火 | 熔爐學徒 | 主塔 **15F** | 鐵匠鍛造與洗鍊費用 **`-15%`**（`forge_discount`） |
| `res_shi` | 石叔 | 穹岩長老 | 主塔 **20F** | 出售材料與裝備價格 **`+20%`**（`shop_sell_bonus`） |

---

## 4. 居民委託派遣路線（3 條，`expeditions.json`）

- 同一時間最多執行 **1 條**委託；以完成戰鬥場次推進，或花費金幣立即領取（`res_lan` 折扣上限 `50%`，最低 `5G`）。
- **收益倍率公式**：`bonus_mult = 1 + expedition_bonus_ratio + realm_material_bonus + (居民數 - 3) × 0.05`（套用於 `base_rewards` 四捨五入，保底 1）。

| ID | 路線名稱 | 需求戰數 | 加速費用（原價） | 基礎報酬（倍率前） | 碎片報酬 |
| :--- | :--- | :---: | :---: | :--- | :--- |
| `exp_timber` | 晨霧林地伐木 | `1` 場 | `18G` | 木材 `6`、金幣 `24` | `25%` 機率隨機碎片 × `1` |
| `exp_quarry` | 溪谷岩脈採礦 | `1` 場 | `20G` | 石材 `6`、金幣 `26` | `30%` 機率隨機碎片 × `1` |
| `exp_ruins` | 古道秘寶巡查 | `2` 場 | `35G` | 金幣 `48`、木材 `3`、石材 `3` | 保底隨機碎片 × `2` |

---

## 5. 幸運拉霸攤（`gacha.json` / `SlotMachine`）

- **純遊戲內金幣娛樂**：單抽 **`40G`**、5 連抽 **`180G`**（省 20G）。
- **雙重保底**：連續 **5 抽**未獲稀有（`rare`）以上 → 觸發 `gem×3` 大獎（必出黃裝）；連續 **15 抽**未獲傳說（`unique`） → 觸發 `crown×3` 頭獎（必出橘裝＋彩金＋星鑽）。

### 5.1 符號權重與三軸自然機率（總權重 = `100`）

| 符號 | 名稱 | 權重（單軸） | 三連（`p³`） | 雙星（`3p²(1-p)`） | 三連報酬 | 雙星報酬 |
| :---: | :---: | :---: | :---: | :---: | :--- | :--- |
| `crown` | 金冠 👑 | `5`（5%） | `0.0125%` | `0.71%` | **頭獎**：傳說橘裝（ilvl+1）＋120G＋星鑽 10 | 稀有黃裝 |
| `gem` | 晶鑽 💎 | `14`（14%） | `0.2744%` | `5.06%` | **大獎**：稀有黃裝＋碎片×2 | 魔法藍裝 |
| `sword` | 兵刃 ⚔ | `26`（26%） | `1.7576%` | `15.01%` | 魔法藍裝＋碎片×1 | 隨機白／藍裝（藍率 55%） |
| `flask` | 藥瓶 🧪 | `28`（28%） | `2.1952%` | `16.93%` | 大紅×2＋大藍×1 | 小紅×2＋小藍×1 |
| `shard` | 靈碎 ✦ | `27`（27%） | `1.9683%` | `15.97%` | 四元素碎片各×2 | 隨機元素碎片×2 |

- **合計自然機率**：三連 **`6.21%`**、雙星 **`53.68%`**、安慰獎（退 `12G` ＋ 隨機木／石 `×2`）**`40.12%`**（未計入保底提升）。

---

## 6. 免費星鑽與純視覺外觀工坊（`cosmetics.json`）

- **零 Pay-to-Win**：所有外觀僅具視覺效果，不提供任何戰鬥數值。
- **星鑽（`gems`）免費來源**：
  - 主塔頭目首殺 **`+25`** ／ 重複擊殺 **`+6`**
  - 秘境金色小黃王擊殺 **`12 + floor(層數 / 5) × 3`**（若啟用「金王獵場」詞條再 `+4`）
  - 拉霸攤金冠三連頭獎 **`+10`**
  - 繁榮度里程碑一次性獎勵：`180`（溫馨聚落 **`+15`**）、`260`（繁華商鎮 **`+25`**）、`360`（璀璨聖都 **`+40`**）、`500`（奇蹟領地 **`+60`**）

### 6.1 外觀工坊全部品項（4 分類 × 共 15 款）

| 分類（適用範圍） | ID | 名稱 | 星鑽價格 |
| :--- | :--- | :--- | :---: |
| `hero_aura` 勇者腳底光環（主塔＋秘境） | `aura_none` / `aura_solar` / `aura_frost` / `aura_sakura` | 簡潔標準 / 烈陽金環 / 霜星符陣 / 櫻語靈環 | `0 / 25 / 30 / 40` |
| `hero_trail` 移動星屑拖尾（主塔＋秘境） | `trail_none` / `trail_gold` / `trail_azure` / `trail_prism` | 無拖尾 / 金芒星屑 / 蒼藍流螢 / 虹彩幻塵 | `0 / 20 / 25 / 35` |
| `homeland_theme` 家園天色主題（家園背景） | `theme_morning` / `theme_sunset` / `theme_starlight` / `theme_sakura` | 溫馨晨光 / 晚霞琥珀 / 星夜螢火 / 春日花見 | `0 / 30 / 45 / 40` |
| `slot_skin` 拉霸攤外觀（家園攤位） | `slot_carnival` / `slot_royal` / `slot_emerald` | 慶典紅金 / 皇家曜金 / 森靈翠玉 | `0 / 30 / 25` |
