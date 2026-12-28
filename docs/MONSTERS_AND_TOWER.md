# MONSTERS_AND_TOWER — 怪物圖鑑、20 層固定主塔與隨機秘境規則

本文件彙整遊戲中全部 **16 種怪物定義**、**固定主塔 20 層配置（4 主題區＋4 大頭目）**、共用 **層數強化與百分比詞綴縮放（`EnemyScaler`）**，以及 **隨機秘境（D3 式多層推進）地貌、菁英、詞條、事件房與逆向掉落表**。

> **資料來源（Data-Driven）**：[enemies.json](../data/enemies.json)、`data/tower_floors/floor_001.json`～`floor_020.json`、[combat_balance.json](../data/combat_balance.json)、[realm_rules.json](../data/realm_rules.json)、[realm_events.json](../data/realm_events.json)、[relics.json](../data/relics.json)、[elements.json](../data/elements.json)  
> **核心規則引擎**：[enemy_scaler.gd](../scripts/core/enemy_scaler.gd)、[environment_calc.gd](../scripts/core/environment_calc.gd)、[drop_resolver.gd](../scripts/core/drop_resolver.gd)、[realm_generator.gd](../scripts/core/realm_generator.gd)、[realm_map_device.gd](../scripts/core/realm_map_device.gd)

---

## 1. 元素相剋基準（`elements.json`）

- 四角循環：**木 → 土 → 水 → 火 → 木**（另有物理無屬性）。
- 倍率：克制（`strong`）**`1.35×`**、被克（`weak`）**`0.75×`**、同屬性（`same`）**`0.85×`**、中立／物理（`neutral`）**`1.0×`**。

---

## 2. 全部怪物圖鑑（共 16 種）

> 表中抗性順序為 **木／水／火／土**；負值代表弱點增傷。元素材料掉落（`element_drop_rolls`）在**隨機秘境**套用「嚴格排除自身（強化）屬性，剩餘 3 元素均勻隨機」逆向規則。

### 2.1 一般、進階與菁英怪物（12 種）

| ID | 中文名稱 | 屬性 | 階級 | HP / ATK / DEF / SPD | 抗性（木/水/火/土） | 命中附加狀態 | 基礎 EXP | 中立掉落（金幣／基礎材） | 元素掉落次數 |
| :--- | :--- | :---: | :---: | :--- | :--- | :--- | :---: | :--- | :--- |
| `wood_treant` | 森林樹妖 | 木 | T1 | `65 / 12 / 4 / 9` | `+25% / +10% / -15% / 0%` | `poison` (25%) | 18 | 金 8～14 (100%)、木 1～2 (70%) | 1～2 (85%) |
| `water_slime` | 湧泉史萊姆 | 水 | T1 | `58 / 13 / 3 / 11` | `0% / +25% / +10% / -15%` | `wet` (30%) | 18 | 金 8～14 (100%)、石 1 (50%) | 1～2 (85%) |
| `fire_imp` | 餘燼小魔 | 火 | T1 | `52 / 16 / 2 / 13` | `+10% / -15% / +25% / 0%` | `burn` (30%) | 20 | 金 10～16 (100%)、石 1～2 (60%) | 1～2 (90%) |
| `earth_golem` | 砂岩魔像 | 土 | T1 | `80 / 14 / 7 / 7` | `-15% / +10% / 0% / +25%` | `armor_break` (25%) | 22 | 金 10～18 (100%)、石 1～2 (85%) | 1～2 (90%) |
| `thorn_warden` | 棘甲衛士 | 木 | T2 | `96 / 18 / 7 / 10` | `+30% / +10% / -15% / +5%` | `poison` (30%) | 32 | 金 16～24 (100%)、木 2～3 (80%) | 1～2 (90%) |
| `frost_wraith` | 霜泉怨靈 | 水 | T2 | `110 / 22 / 8 / 13` | `+5% / +35% / +10% / -15%` | `wet` (35%) | 44 | 金 22～32 (100%)、石 2～3 (70%) | 2 (90%) |
| `ash_hound` | 灰燼焰衛 | 火 | T2 | `88 / 22 / 5 / 15` | `+15% / -20% / +30% / 0%` | `burn` (38%) | 38 | 金 18～28 (100%)、石 2～3 (65%) | 1～2 (92%) |
| `crystal_beetle` | 晶岩重甲蟲 | 土 | T2 | `118 / 19 / 12 / 8` | `-20% / +10% / +5% / +35%` | `armor_break` (30%) | 42 | 金 20～30 (100%)、石 2～4 (90%) | 1～2 (92%) |
| `vine_stalker` | 毒藤潛行者 | 木 | T3 | `128 / 26 / 8 / 15` | `+35% / +10% / -20% / +5%` | `poison` (40%) | 56 | 金 28～40 (100%)、木 3～4 (85%) | 2～3 (95%) |
| `tide_serpent` | 寒淵水靈 | 水 | T3 | `148 / 29 / 10 / 14` | `+5% / +40% / +15% / -20%` | `wet` (40%) | 62 | 金 30～44 (100%)、石 2～4 (75%) | 2～3 (95%) |
| `cinder_knight` | 熔甲騎士 | 火 | T3 | `145 / 27 / 11 / 13` | `+15% / -15% / +35% / +5%` | `burn` (35%) | 60 | 金 30～42 (100%)、石 2～4 (80%) | 2～3 (95%) |
| `basalt_sentinel` | 玄武岩哨兵 | 土 | T3 | `185 / 31 / 15 / 9` | `-15% / +15% / +5% / +40%` | `armor_break` (35%) | 78 | 金 38～52 (100%)、石 3～5 (90%) | 2～3 (95%) |

### 2.2 固定主塔階段／終極頭目（4 種）

> 擊敗頭目可取得對應**全局遺物**、**符文**與星鑽（首殺 **`25`**、重複擊殺 **`6`**，見 [cosmetics.json](../data/cosmetics.json)）。

| ID | 中文名稱 | 屬性 | 階級 | HP / ATK / DEF / SPD | 抗性（木/水/火/土） | 命中狀態 | EXP | 中立掉落（100%） | 元素掉落 | 專屬遺物／符文 |
| :--- | :--- | :---: | :---: | :--- | :--- | :--- | :---: | :--- | :--- | :--- |
| `boss_forest_guardian` | 翡翠樹衛（5F） | 木 | T2 | `160 / 20 / 8 / 10` | `+35% / +15% / -15% / +10%` | `poison` (35%) | 90 | 金 80～100、木 6～8 | 3～4 (100%) | `relic_emerald_bark`（翡翠樹心）／`rune_wood_vigor` |
| `boss_spring_leviathan` | 深泉水魔（10F） | 水 | T2 | `220 / 26 / 10 / 13` | `+10% / +40% / +15% / -15%` | `wet` (45%) | 130 | 金 120～150、石 6～8 | 3～4 (100%) | `relic_abyss_pearl`（深泉明珠）／`rune_water_flow` |
| `boss_magma_colossus` | 熔核炎像（15F） | 火 | T3 | `290 / 33 / 13 / 14` | `+15% / -15% / +45% / +10%` | `burn` (45%) | 180 | 金 170～210、石 8～10 | 4～5 (100%) | `relic_ember_heart`（餘燼之心）／`rune_fire_ember` |
| `boss_cavern_monarch` | 穹岩古王（20F） | 土 | T4 | `380 / 39 / 18 / 12` | `-15% / +15% / +15% / +45%` | `armor_break` (45%) | 260 | 金 250～320、石 12～15 | 5～6 (100%) | `relic_monolith_seal`（穹岩聖印）／`rune_earth_bastion` |

### 2.3 主塔 4 大頭目遺物效果（`relics.json`）

| ID | 名稱 | 來源 | 被動效果 |
| :--- | :--- | :--- | :--- |
| `relic_emerald_bark` | 翡翠樹心 | 5F 翡翠樹衛 | 首回合護盾 `+25`、木抗性 `+10%` |
| `relic_abyss_pearl` | 深泉明珠 | 10F 深泉水魔 | MP上限 `+20`、開戰額外回 `+15 MP`、水抗性 `+10%` |
| `relic_ember_heart` | 餘燼之心 | 15F 熔核炎像 | 對燃燒目標暴擊率 `+25%`、總傷害 `+8%`、火抗性 `+10%` |
| `relic_monolith_seal` | 穹岩聖印 | 20F 穹岩古王 | 防禦 `+8`、減傷 `+8%`、首回合護盾 `+35`、土抗性 `+10%` |

---

## 3. 固定主塔 20 層結構總覽

- **規則**：非戰鬥隨時免費切換回家園（保留進度）；遇敵切換至**獨立回合制戰鬥畫面**；**無撤退**；死亡後退回當前主題區首層（`1F / 6F / 11F / 16F`）。傳送點直達各主題區首層。
- **主題分區**：每 5 層 1 個主題（`forest` 木 1–5F、`spring` 水 6–10F、`magma` 火 11–15F、`cavern` 土 16–20F）。全 20 層皆為 **`9×9`** 網格。

| 樓層 | 主題 | 名稱 | 門／鑰匙 | 寶箱／消耗品／材料 | 守關怪物 | 突破里程碑 |
| :---: | :---: | :--- | :---: | :---: | :--- | :--- |
| 1F | 森林（木） | 森林之層 1F — 苔石入口 | 1 / 1 | 1 / 1 / 1 | `wood_treant`×2、`water_slime`×1 | 主題首層傳送點 |
| 2F | 森林（木） | 森林之層 2F — 元素迴廊 | 1 / 1 | 1 / 1 / 1 | `fire_imp`×1、`earth_golem`×1、`water_slime`×1 | — |
| 3F | 森林（木） | 森林之層 3F — 苔岩關口 | 0 / 0 | 1 / 1 / 0 | `fire_imp`×1、`wood_treant`×1、`earth_golem`×1 | 解鎖居民「小艾」 |
| 4F | 森林（木） | 森林之層 4F | 1 / 1 | 1 / 1 / 1 | `wood_treant`×1、`thorn_warden`×1、`water_slime`×1 | — |
| **5F** | 森林（木） | **領主殿堂（頭目戰）** | 0 / 0 | 1 / 1 / 1 | `thorn_warden`×1、`wood_treant`×1、**`boss_forest_guardian`×1** | 遺物／符文／解鎖居民「阿葉」 |
| 6F | 地泉（水） | 地泉之層 6F | 1 / 1 | 1 / 1 / 1 | `earth_golem`×1、`wood_treant`×1、`water_slime`×1 | 主題首層傳送點 |
| 7F | 地泉（水） | 地泉之層 7F | 1 / 1 | 1 / 1 / 1 | `wood_treant`×1、`water_slime`×1、`frost_wraith`×1 | — |
| 8F | 地泉（水） | 地泉之層 8F | 1 / 1 | 1 / 1 / 1 | `water_slime`×1、`frost_wraith`×1、`earth_golem`×1 | — |
| 9F | 地泉（水） | 地泉之層 9F | 1 / 1 | 1 / 1 / 1 | `frost_wraith`×1、`earth_golem`×1、`wood_treant`×1 | — |
| **10F** | 地泉（水） | **領主殿堂（頭目戰）** | 0 / 0 | 1 / 1 / 1 | `frost_wraith`×1、`water_slime`×1、**`boss_spring_leviathan`×1** | 遺物／符文／解鎖居民「小嵐」 |
| 11F | 熔岩（火） | 熔岩之層 11F | 1 / 1 | 1 / 1 / 1 | `thorn_warden`×1、`fire_imp`×1、`cinder_knight`×1 | 主題首層傳送點 |
| 12F | 熔岩（火） | 熔岩之層 12F | 1 / 1 | 1 / 1 / 1 | `fire_imp`×1、`cinder_knight`×1、`frost_wraith`×1 | — |
| 13F | 熔岩（火） | 熔岩之層 13F | 1 / 1 | 1 / 1 / 1 | `cinder_knight`×1、`frost_wraith`×1、`thorn_warden`×1 | — |
| 14F | 熔岩（火） | 熔岩之層 14F | 1 / 1 | 1 / 1 / 1 | `frost_wraith`×1、`thorn_warden`×1、`fire_imp`×1 | — |
| **15F** | 熔岩（火） | **領主殿堂（頭目戰）** | 0 / 0 | 1 / 1 / 1 | `cinder_knight`×1、`fire_imp`×1、**`boss_magma_colossus`×1** | 遺物／符文／解鎖居民「阿火」 |
| 16F | 岩洞（土） | 岩洞之層 16F | 1 / 1 | 1 / 1 / 1 | `earth_golem`×1、`basalt_sentinel`×1、`cinder_knight`×1 | 主題首層傳送點 |
| 17F | 岩洞（土） | 岩洞之層 17F | 1 / 1 | 1 / 1 / 1 | `basalt_sentinel`×1、`cinder_knight`×1、`frost_wraith`×1 | — |
| 18F | 岩洞（土） | 岩洞之層 18F | 1 / 1 | 1 / 1 / 1 | `cinder_knight`×1、`frost_wraith`×1、`earth_golem`×1 | — |
| 19F | 岩洞（土） | 岩洞之層 19F | 1 / 1 | 1 / 1 / 1 | `frost_wraith`×1、`earth_golem`×1、`basalt_sentinel`×1 | — |
| **20F** | 岩洞（土） | **領主殿堂（頭目戰）** | 0 / 0 | 1 / 1 / 1 | `basalt_sentinel`×1、`earth_golem`×1、**`boss_cavern_monarch`×1** | 遺物／符文／解鎖居民「石叔」 |

---

## 4. 共用怪物層數強化與百分比詞綴（`EnemyScaler`）

主塔與秘境共用 [enemy_scaler.gd](../scripts/core/enemy_scaler.gd) 與 [combat_balance.json](../data/combat_balance.json) `enemy_floor_scaling`／`enemy_affix_pool`。

- **怪物基礎暴擊率**：一般怪 `5%`、頭目／小黃王 `8%`（套用同一套相對暴擊公式 `base × (1 + inc%) + flat`）。
- **固定主塔線性成長**（每高於 1F 一層）：`HP +6%`、`ATK +4%`、`DEF +3%`。
- **詞綴數量**：
  - **主塔**：1F `0` 個；2～5F `1` 個；6F+ `1～2` 個；Boss 額外 **`+1`** 個。
  - **秘境**：1F `0` 個；2～4F `1` 個；5F+ `1～2` 個；藍光菁英額外 **`+1`** 個；金色小黃王額外 **`+2`** 個。
- **層數詞綴倍率**：`floor_scale = 1 + (floor - 1) × 0.03`，再乘以下表基礎區間並四捨五入至整數百分比：

| ID | 名稱 | 影響屬性 | 基礎區間 | 顯示格式 |
| :--- | :--- | :--- | :---: | :--- |
| `vital_surge` | 生命強化 | `max_hp_inc` | `15%～38%` | `生命 +X%` |
| `fierce_strike` | 傷害增強 | `damage_inc` | `14%～36%` | `傷害 +X%` |
| `keen_eye` | 暴擊強化 | `crit_chance_inc`（相對增幅） | `20%～50%` | `暴率 +X%` |
| `iron_hide` | 護甲強化 | `def_inc` | `15%～35%` | `防禦 +X%` |
| `swift_wind` | 疾速強化 | `speed_inc` | `12%～30%` | `速度 +X%` |
| `vampiric` | 嗜血 | `physical_lifesteal`（上限 50%） | `8%～18%` | `吸血 +X%` |

---

## 5. 隨機秘境（D3 式多層推進）規則

- **核心鐵則**：踏入後不可暫存回家（`allow_mid_run_home_visit: false`），採**原格回合戰鬥**。
- **結算保留率**：通關撤離（`clear`）材料 **`100%`**／新裝 **`100%`**；主動撤退（`retreat`）材料 **`70%`**／新裝 **`100%`**；陣亡（`death`）材料 **`20%`**／新裝 **`0%`**（已穿戴裝備永遠保護）。
- **家園環境轉嫁**（`EnvironmentCalc`）：絕不強化主角，僅按權重轉嫁給秘境怪物：
  - 依快照權重比例抽取每隻怪的 `empowered_element`（權重全 0 則保留原屬性）。
  - 每 1 點強化權重：`HP +2.0%`、`ATK +1.5%`、對應元素抗性 `+0.5%`（抗性上限 `+50%`）。
  - 總環境權重每 1 點提供裝備稀有度加成 **`+1.0%`**。
- **逆向掉落規則**（`DropResolver`，`mode: "strict_exclude_uniform"`）：
  - **中立材料**（`gold`、`wood_log`、`stone_chunk`）：正常掉落，不受排除。
  - **元素碎片**（`wood_shard` / `water_shard` / `fire_shard` / `earth_shard`）：**嚴格排除怪物強化屬性**，由其餘 **3 種元素均勻隨機**（各 1/3）。

### 5.1 地圖與層數遞增（`map_generation` / `floor_scaling`）

- 預設大小 `11×11`（每 3 層尺寸 `+1`，維持奇數對稱，上限 **`13×13`**）；基礎敵人 `4～7`（上限 `12`）、基礎寶箱 `1～2`（上限 `4`）。
- 每層遞增：怪 `HP +18%`、`ATK +12%`、`DEF +8%`；裝備稀有度 `+12%`；掉裝率 `+8%`（上限 `72%`）；寶箱材料 `+25%`。

### 5.2 菁英與金色小黃王（`elite_rules` / `elite_affixes`）

- **藍光菁英**：出現率 `25% + 層數遞增 8%`（上限 `55%`）；倍率 `HP ×1.45 / ATK ×1.18 / DEF ×1.15`、掉落 `×1.6`、經驗 `×1.7`、掉裝率 `65%`（保底魔法 `magic`）；隨機帶 **1 個**菁英詞綴。
- **金色小黃王**：1F 出現率 `65%`、**2F+ 必出**；4F+ 有 `35%` 機率出現第 2 隻；倍率 `HP ×2.05 / ATK ×1.30 / DEF ×1.25`、掉落 `×2.5`、經驗 `×2.8`、掉裝率 **`100%`**（保底稀有 `rare`）；另獎勵星鑽 `12 + floor(層數/5) × 3`；隨機帶 **2 個**菁英詞綴。
- **5 種菁英詞綴**：`frenzied`（狂暴：`ATK ×1.22, SPD +1`）、`armored`（堅甲：`HP ×1.18, DEF ×1.35`）、`swift`（迅影：`ATK ×1.08, SPD +4`）、`juggernaut`（重裝：`HP ×1.28, ATK ×1.12, DEF ×1.12`）、`arcane`（強韌：`HP/ATK/DEF ×1.14, SPD +2`）。

### 5.3 5 大程序地貌主題（`biomes`）

| ID | 中文名稱 | 最低層數 | 地貌版型池（`layouts`） | 障礙風格 | 粒子 | 地形名詞 | 偏好元素 |
| :--- | :--- | :---: | :--- | :--- | :--- | :--- | :--- |
| `moss_ruins` | 苔石遺跡 | 1F | `cavern`, `bridges`, `pillars` | `moss_pillar` | `spores` | 沼澤 | 木、土 |
| `frost_grotto` | 霜泉冰窟 | 1F | `bridges`, `labyrinth`, `cavern` | `ice_crystal` | `snow` | 冰河 | 水、木 |
| `magma_rift` | 熔岩裂隙 | 2F | `bridges`, `arena`, `cavern` | `magma_spire` | `embers` | 岩漿 | 火、土 |
| `amber_chasm` | 岩晶深穴 | 2F | `arena`, `cavern`, `cross` | `amber_cluster` | `dust` | 深淵 | 土、火 |
| `void_sanctum` | 虛空幽境 | 4F | `arena`, `bridges`, `labyrinth` | `void_monolith` | `runes` | 虛空 | 全元素 |

### 5.4 5 種每層環境詞綴（`floor_affixes`）

1F 有 `35%` 機率無詞綴，2F+ 每層必出 1 個：

| ID | 名稱 | 最低層數 | 效果 |
| :--- | :--- | :---: | :--- |
| `scorching_ground` | 灼熱地熱 | 1F | 每 3 回合場上全員受 `5` 點灼熱傷害 |
| `spring_mist` | 靈泉湧動 | 1F | 勇者每回合額外回復 `+2 MP` |
| `blood_moon` | 血月狂熱 | 2F | 敵我雙方暴擊傷害倍率 `+25%` |
| `thick_fog` | 迷霧重重 | 1F | 勇者閃避 `+10%`、怪物防禦 `×1.12`、掉落 `×1.15` |
| `treasure_surge` | 寶藏潮湧 | 1F | 額外 `+1` 個寶箱、稀有度加成 `+20%` |

### 5.5 6 種地圖裝置詞條（`map_device_modifiers`，最多啟用 2 項）

| ID | 名稱 | 入場成本 | 風險與獎勵效果 |
| :--- | :--- | :--- | :--- |
| `blood_bounty` | 血戰懸賞 | 免費 | 怪 HP `+25%`、攻 `+15%` → 掉落 `×1.30`、經驗 `×1.25` |
| `elite_surge` | 菁英潮湧 | 金 30、石 4 | 菁英率 `+25%`、額外 `+1` 菁英 → 掉裝 `+12%`、稀有 `+25%` |
| `golden_hunt` | 金王獵場 | 金 50、火碎 1 | 必出小黃王（2F+ 雙王率 `+50%`）→ 星鑽 `+4`、稀有 `+30%` |
| `event_convergence` | 奇遇匯聚 | 木 6、石 4 | 額外 `+1` 事件房、`+1` 寶箱 → 稀有度 `+15%` |
| `reverse_amplified` | 逆向增幅 | 水碎 1、土碎 1 | 怪防 `+18%`、暴率增幅 `+25%` → 材料／碎片 `×1.55` |
| `glass_cannon` | 極限破境 | 免費 | 怪攻 `+25%` → 勇者暴傷 `+35%`、稀有 `+35%`、經驗 `×1.35` |

### 5.6 5 種秘境事件房（`realm_events.json`）

每層基礎生成 **`1` 個**（3F+ 有 `55%` 機率額外 `+1`，每層上限 `3` 個），觸發解決後標記 `resolved`，增益型（`run_buffs`）僅當局秘境有效。

| ID | 名稱（簡稱） | 選項摘要 |
| :--- | :--- | :--- |
| `ancient_shrine` | 古老聖泉祭壇（聖泉） | 飲用回復 40% HP/MP ／ 銘刻本局總傷害 `+12%`、防禦 `+4` |
| `cursed_altar` | 血契祭壇（祭壇） | 扣 25% HP 必得稀有+裝（14% 傳說） ／ 40G 換星鑽 +6 與 2 種碎片×2 ／ 離開 |
| `wandering_peddler` | 迷途旅商（旅商） | 35G 購大紅×1+大藍×1 ／ 木6+石6 換隨機 2 種碎片各 3 ／ 離開 |
| `forgotten_cache` | 封塵密藏（密藏） | 穩開獲 32G+木4+石4 ／ 扣 15% HP 強破（70% 得魔法裝+雙倍材；失敗扣 10% HP 慰問 18G） |
| `element_conduit` | 元素導脈（導脈） | 本局暴率 `+6%`+總傷 `+10%` ／ 本局閃避 `+8%`+回血 `+4`+即盾 `25` ／ 萃取 2 種碎片各 3 |
