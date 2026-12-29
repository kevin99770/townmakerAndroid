# SKILLS_AND_TALENTS — 技能、屬性配點與類 PoE 天賦樹

本文件彙整 `townmakerAndroid` 目前實作的 **14 招主動技能（5 基礎＋9 裝備專屬，含 Lv.1～Lv.5 升級）**、**四大基礎屬性與角色升級成長**，以及 **53 節點四象限跨界交聯被動天賦星盤（9 核心大點＋3 組流派構築預設）**。

> **資料來源（Data-Driven）**：[skills.json](../data/skills.json)（`schema_version: 3`）、[combat_balance.json](../data/combat_balance.json)、[talent_tree.json](../data/talent_tree.json)  
> **核心規則引擎**：[combat_engine.gd](../scripts/core/combat_engine.gd)（`CombatEngine`）、[talent_calc.gd](../scripts/core/talent_calc.gd)（`TalentCalc`）、[enemy_scaler.gd](../scripts/core/enemy_scaler.gd)（`EnemyScaler`）、[game_state.gd](../scripts/autoload/game_state.gd)（`GameState`）  
> **迭代狀態**：依 [AGENTS.md](../AGENTS.md) 規範，技能與天賦樹皆屬「待試玩持續迭代」模組，調整數值請優先修改 JSON。

---

## 1. 主動技能與 4 槽位規則

- **嚴格攜帶上限**：`turn_rules.active_skill_slots = 4`（固定主塔與隨機秘境共用）。
- **技能池解鎖**：
  - 5 招基礎主動技（無裝備綁定）。
  - 9 招裝備專屬技（`source_type: "equipment"`）：穿戴對應進階基底／套裝／傳說裝備時解鎖進技能池，可在非戰鬥狀態自由配置至 4 個快捷戰鬥槽位（透過 `GameState.set_active_skill_slot()` 交換，避免重複佔槽）。
- **戰鬥限制**：戰鬥中不可更換技能槽或裝備；施放技能消耗 MP 與冷卻回合數（`cooldown`），使用道具耗費 1 回合。

### 1.1 全 14 招主動技能一覽表（Lv.1 基礎數值）

| ID | 中文名稱 | 屬性 | 目標 | MP 消耗 | 冷卻 | 傷害倍率 | 治療／護盾 | 附加狀態／特殊效果 | 來源 |
| :--- | :--- | :--- | :--- | :---: | :---: | :---: | :---: | :--- | :--- |
| `ember_slash` | 餘燼斬 | 火（`fire`） | 敵人 | 10 | 2 | `1.35×` | — | `burn`（100%，1 層） | 基礎技能 |
| `frost_wave` | 寒潮湧動 | 水（`water`） | 敵人（射 2） | 12 | 2 | `1.20×` | — | `wet`（100%，1 層，疊加可冰凍） | 基礎技能 |
| `thorn_dart` | 毒藤刺 | 木（`wood`） | 敵人（射 3） | 10 | 2 | `1.15×` | — | `poison`（100%，2 層） | 基礎技能 |
| `stone_guard` | 岩壁護盾 | 土（`earth`） | 自身 | 14 | 3 | `0.0×` | 護盾 `35` | `shield`（100%，1 層） | 基礎技能 |
| `crushing_blow` | 碎甲重擊 | 物理（`physical`） | 敵人 | 8 | 2 | `1.25×` | — | `armor_break`（100%，1 層） | 基礎技能 |
| `solar_burst` | 烈陽爆裂 | 火（`fire`） | 敵人（射 2） | 18 | 3 | `1.65×` | — | `burn`（100%，2 層）；對燃燒目標再 **`+35%` 倍率** | 裝備：`flame_greatsword`（熾焰大劍） |
| `glacier_lance` | 冰晶貫刺 | 水（`water`） | 敵人（射 3） | 16 | 3 | `1.45×` | — | `wet`（100%，2 層，易觸發冰凍） | 裝備：`frost_spear`（霜潮長槍） |
| `emerald_bloom` | 翡翠生機 | 木（`wood`） | 自身 | 14 | 3 | `0.0×` | 回血 `48`／護盾 `18` | `shield`（100%，1 層） | 裝備：`sylvan_robe`（森語法袍） |
| `quake_slam` | 震嶽重砸 | 土（`earth`） | 敵人 | 16 | 3 | `1.55×` | — | `armor_break`（100%，2 層） | 裝備：`obsidian_plate`（黑曜重甲） |
| `arcane_tempest` | 奧術風暴 | 水（`water`） | 敵人（射 2） | 16 | 3 | `1.40×` | — | `wet`（100%，1 層）；對**任意負面異常**目標再 **`+35%` 倍率** | 裝備：`arcane_staff`（奧術法杖） |
| `piercing_volley` | 穿心連矢 | 物理（`physical`） | 敵人（射 3） | 14 | 2 | `1.45×` | — | **必中不可閃避**、額外暴率 **`+25%`** | 裝備：`hunter_longbow`（獵影長弓） |
| `phantom_flurry` | 幻影雙連斬 | 物理（`physical`） | 敵人 | 14 | 2 | `0.85× × 2` | — | **連續 2 段打擊**（每段獨立判定暴擊與吸血）；`poison`（50%） | 裝備：`twin_daggers`（雙影匕首） |
| `crimson_cleave` | 血怒狂劈 | 火（`fire`） | 敵人 | 16 | 3 | `1.55×` | — | **自帶額外吸血 `+20%`**；對破甲目標再 **`+35%` 倍率** | 裝備：`berserker_axe`（狂戰巨斧） |
| `aegis_bash` | 壁壘盾擊 | 土（`earth`） | 敵人 | 14 | 2 | `1.30×` | 命中護盾 `+28` | 攻擊同時獲得護盾（隨技能等級成長）；`armor_break`（100%，1 層） | 裝備：`bastion_hammer`（堡壘戰鎚） |

> 戰鬥中的基礎動作另包含普攻（回復 **`+4 MP`**）與防禦（承受傷害 **`×0.5`**、回復 **`+8 MP`**），見 [combat_balance.json](../data/combat_balance.json)。

---

## 2. 技能升級系統（Lv.1～Lv.5）

統一由 `CombatEngine.get_effective_skill_stats()` 與 `GameState.get_skill_upgrade_cost()` 計算（不可於戰鬥中升級）。

### 2.1 等級成長公式

| 項目 | 公式（`lv` 介於 `1～5`） | Lv.1 → Lv.5 總變化 |
| :--- | :--- | :--- |
| 傷害倍率（僅 `base_mult > 0`） | `base_mult + (lv - 1) × 0.12` | **`+0.48×`** |
| 治療／護盾量 | `round(base × (1 + (lv - 1) × 0.18))` | **`×1.72`（+72%）** |
| MP 消耗 | `lv >= 3` 減 `1`、`lv >= 5` 再減 `1`（最低 `1`） | **`-2 MP`**（於 Lv.3 與 Lv.5 生效） |

### 2.2 升級消耗（折扣前原價）

- 若已招募主塔 5F 居民「阿葉（翡翠學者）」，全部消耗套用 **`-15%`**（`skill_upgrade_discount`，最低 1）。

| 升級階段 | 金幣消耗 | 元素技能（木／水／火／土）額外消耗 | 物理技能（`crushing_blow`）額外消耗 |
| :--- | :---: | :--- | :--- |
| Lv.1 → Lv.2 | `35` | 對應元素碎片 × `1` | 石材（`stone_chunk`）× `2` |
| Lv.2 → Lv.3 | `60` | 對應元素碎片 × `2` | 石材（`stone_chunk`）× `3` |
| Lv.3 → Lv.4 | `85` | 對應元素碎片 × `3` | 石材（`stone_chunk`）× `4` |
| Lv.4 → Lv.5 | `110` | 對應元素碎片 × `4` | 石材（`stone_chunk`）× `5` |

---

## 3. 角色等級成長與四大基礎屬性

### 3.1 升級曲線（Lv.1～Lv.30）

定義於 [combat_balance.json](../data/combat_balance.json) `leveling` 與 `GameState.add_exp()`：

- **升級所需經驗**：`40 + (level - 1) × 30`
- **每升 1 級自動成長**：
  - `HP上限 +16`、`MP上限 +6`、`ATK +3`、`DEF +2`
  - 每 **2 級** `speed +1`
  - **`+5` 自由屬性點**
  - **`+1` 天賦點**
  - 升級時**全額回滿 HP／MP**（`full_heal_on_level_up: true`）

### 3.2 四大基礎屬性轉換（`attributes`）

Lv.1 時四項屬性初始值皆為 **`10`**；在 `GameState.build_player_combat_unit()` 中，**僅計算超過基本值 `10` 的點數（含配點與天賦加成）**：

| 屬性鍵值 | 名稱 | 每超過 10 點的 +1 效果 | 備註 |
| :--- | :--- | :--- | :--- |
| `str` | 力量 | 攻擊 `+2`、HP上限 `+3`、暴擊傷害 `+1%` | 物理／高爆發流派主軸 |
| `agi` | 敏捷 | 速度 `+0.5`（四捨五入，影響疾速連擊率）、閃避 `+0.8%`、武器暴率相對 `+4%` | 連擊／閃避／暴擊流派主軸 |
| `int` | 智力 | MP上限 `+5`、攻擊 `+1`、總傷害 `+1.2%`；**每滿 4 點**每回合回魔 `+1` | 法術／技能循環流派主軸 |
| `vit` | 體質 | HP上限 `+14`、防禦 `+1`；**每滿 3 點**每回合回血 `+1` | 坦度／持久戰流派主軸 |

### 3.3 全域戰鬥數值上限與相對暴擊公式

| 項目 | 數值／公式 |
| :--- | :--- |
| 最低傷害 | `1` |
| 基礎／徒手暴擊率 | `0.05`（通用預設）／`0.03`（未裝備武器） |
| 相對暴擊率公式 | `clamp(base_crit × (1 + crit_chance_increased_ratio) + crit_chance_bonus, 0, 0.85)`（若啟用 `disable_crit` 則為 `0%`） |
| 基礎暴擊倍率 | `1.5×`（再加 `crit_multiplier_bonus`） |
| 暴擊率上限 | `85%`（`0.85`） |
| 閃避率上限 | `60%`（`0.60`；若攻擊方具備 `cannot_be_dodged` 則必中） |
| 物理／元素吸血上限 | 各 `50%`（`0.50`） |
| 單一元素抗性上限 | `75%`（`0.75`） |
| 疾速連擊率上限 | 基礎速度上限 `45%`，疊加天賦 `double_strike_bonus` 後上限 **`65%`** |

> 註：遺物 `relic_ember_heart`（餘燼之心）另有條件式 `crit_vs_burn_bonus: +25%`（攻擊燃燒目標時額外疊加）。

---

## 4. 類 PoE 四分支跨象限交聯天賦星盤（53 節點，v1.12.0）

- **資料來源**：[talent_tree.json](../data/talent_tree.json)（`schema_version: 3`）
- **天賦點數**：Lv.1 預設 **`5` 點**，每升 1 級 **`+1` 點**（`TalentCalc.get_total_points()`）。
- **交聯拓撲與操作便利性**：
  - **四樹互連閉環**：四大主象限（狂戰／磐石／迅影／秘法）透過 **4 條跨界交聯橋樑（北・戰盾／西・刃影／東・聖盾秘／南・幻術）** 在內環、中環顯著被動與外環核心大點三個層級完全互連（即使移除 `origin_core`，其餘 52 節點仍連成單一閉環），玩家可自由跨區混搭流派。
  - **可縮放平移星盤（`TalentTreeCanvas`）**：支援雙指捏合／滑鼠滾輪縮放（`54%～185%`）、單指拖曳平移、分支篩選高亮（`全部 / 狂戰 / 磐石 / 迅影 / 秘法 / ✦跨界橋`）與金色虛線跨界光軌標示。
  - **最短路徑沿路點亮（`TalentCalc.find_shortest_path()` / `GameState.allocate_talent_path()`）**：點選任一遠處未點亮節點即於星盤繪製發光青色最短路徑與步驟編號（等距時優先沿目前已投入分支走跨界橋），點數足夠即可一鍵沿路點亮。
  - **安全免費單點退點（`TalentCalc.can_deallocate()` / `GameState.deallocate_talent()`）**：透過 BFS 檢查移除該點後剩餘天賦是否仍全數連通起點核心，凡末端或冗餘環路節點皆可免費單點退還，不需整張重置。
  - **3 組流派構築預設（`player.build_presets`）**：於天賦石碑「技能配置・流派預設・遺物」子分頁提供 3 槽位，一鍵同步儲存／切換**天賦點＋四大屬性配點＋4 招主動技能槽**（戰鬥中禁切換，舊存檔自動遷移）。
- **節點類型分布**：起點（`start`）**1** ＋ 一般（`minor`）**23** ＋ 顯著被動（`notable`）**20** ＋ 核心大點（`keystone`）**9**（原 5 ＋ 跨界核心 4）＝ **53 節點**。

### 4.1 中心起點（1 節點）

| ID | 名稱 | 連線節點 | 效果 |
| :--- | :--- | :--- | :--- |
| `origin_core` | 起點核心 | `atk_1`, `def_1`, `hp_1`, `mp_1` | 免費啟動（無加成） |

### 4.2 四大主分支總覽（40 節點：狂戰 12／磐石 10／迅影 9／秘法 9）

- **狂戰物理（`berserk`，`#FF8A65`，12 節點）**：保留既有 9 節點（`atk_1`、`str_1`、`phys_leech_1`、`atk_2`、`phys_rend`、`crit_1`、`crit_inc_1`、`keystone_glass`、`keystone_bloodpact`），新增 `berserk_fury`（力+6、暴擊獲盾+8）、`berserk_frenzy`（顯著：連擊率+8%、速+3）、`berserk_execute`（顯著：異常目標增傷+15%、攻+6）。
- **磐石生存（`bastion`，`#81C784`，10 節點）**：保留既有 7 節點（`def_1`、`vit_1`、`regen_1`、`shield_1`、`def_2`、`thorns_ward`、`keystone_iron`），新增 `bastion_thorns`（荊棘反傷+20%、防+4）、`bastion_guard`（顯著：防禦獲盾+22、HP+40）、`bastion_vital`（顯著：體+6、回血+6、HP+35）。
- **迅影暴擊（`shadow`，`#4DD0E1`，9 節點）**：保留既有 6 節點（`hp_1`、`spd_1`、`dodge_1`、`agi_1`、`crit_dmg_1`、`keystone_phantom`），新增 `shadow_flurry`（連擊率+10%、敏+4）、`shadow_venom`（顯著：異常目標增傷+18%、暴傷+15%）、`shadow_evade`（顯著：閃避反擊 40%、速+3、閃避+5%）。
- **元素秘法（`arcane`，`#BA68C8`，9 節點）**：保留既有 6 節點（`mp_1`、`mp_2`、`elem_leech_1`、`int_1`、`elem_amp_1`、`keystone_overload`），新增 `arcane_flow`（技能耗魔-1、回魔+2）、`arcane_prism`（顯著：木水火土全元素傷+12%、智+5）、`arcane_ward`（顯著：開戰盾+30、暴擊獲盾+10、MP+20）。

### 4.3 四條跨分支交聯橋樑與跨界核心大點（`hybrid`，`#FFE082`，12 節點）

| 跨界橋樑 | 交匯象限 | 內環橋（minor） | 中環混合顯著（notable） | 外環跨界核心（keystone） |
| :--- | :--- | :--- | :--- | :--- |
| **北橋・戰盾交匯** | 狂戰 ⇄ 磐石 | `bridge_bb_1` 鋼鐵意志（攻+4、防+4、HP+20） | `notable_warlord_aegis` 戰神壁壘（暴擊獲盾+14、攻+5、防+4） | `keystone_juggernaut` **不屈戰神**（必中不可閃避、總傷+18%、防+8，**無法暴擊**） |
| **西橋・刃影交匯** | 狂戰 ⇄ 迅影 | `bridge_bs_1` 血影步法（速+3、物吸+5%、閃避+4%） | `notable_blade_dancer` 刀鋒舞者（連擊率+12%、閃避+6%、攻+4） | `keystone_riposte` **血影反擊**（閃避敵襲時以 **75% 威力即時反擊**、閃避+10%，**防禦-6**） |
| **東橋・聖盾秘交** | 磐石 ⇄ 秘法 | `bridge_ba_1` 符文護甲（MP+18、防+3、四抗+5%） | `notable_aegis_thorns` 秘法荊棘（荊棘反傷+25%、防禦獲盾+18、回魔+1） | `keystone_runic_fortress` **魔導壁壘**（開戰盾+45、荊棘反傷+35%、防禦獲盾+25，**直接傷害-10%**） |
| **南橋・幻術交匯** | 迅影 ⇄ 秘法 | `bridge_sa_1` 疾咒迅詠（速+3、技耗-1MP、MP+15） | `notable_hex_assassin` 詭咒刺客（異常目標增傷+22%、固暴+6%、技耗-1MP） | `keystone_plague_weaver` **厄運編織**（異常目標增傷+35%、全元素傷+14%，**HP上限-35**） |

---

## 5. 延伸文件與待辦

- 傷害計算、屬性相剋、異常狀態與 8 項天賦新戰鬥機制：見 [COMBAT_MECHANICS.md](COMBAT_MECHANICS.md)
- 武器基礎暴率、裝備詞綴階級與碎片灌注：見 [EQUIPMENT_AND_AFFIXES.md](EQUIPMENT_AND_AFFIXES.md)
- 技能平衡與後續試玩微調議題：見 [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md)（`Q7`、`Q10`）
