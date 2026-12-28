# SKILLS_AND_TALENTS — 技能、屬性配點與類 PoE 天賦樹

本文件彙整 `townmakerAndroid` 目前實作的 **9 招主動技能（含 Lv.1～Lv.5 升級）**、**四大基礎屬性與角色升級成長**，以及 **四分支 29 節點被動天賦樹**。

> **資料來源（Data-Driven）**：[skills.json](../data/skills.json)、[combat_balance.json](../data/combat_balance.json)、[talent_tree.json](../data/talent_tree.json)  
> **核心規則引擎**：[combat_engine.gd](../scripts/core/combat_engine.gd)（`CombatEngine`）、[talent_calc.gd](../scripts/core/talent_calc.gd)（`TalentCalc`）、[enemy_scaler.gd](../scripts/core/enemy_scaler.gd)（`EnemyScaler`）、[game_state.gd](../scripts/autoload/game_state.gd)（`GameState`）  
> **迭代狀態**：依 [AGENTS.md](../AGENTS.md) 規範，技能與天賦樹皆屬「待試玩持續迭代」模組，調整數值請優先修改 JSON。

---

## 1. 主動技能與 4 槽位規則

- **嚴格攜帶上限**：`turn_rules.active_skill_slots = 4`（固定主塔與隨機秘境共用）。
- **技能池解鎖**：
  - 5 招基礎主動技（無裝備綁定）。
  - 4 招裝備專屬技（`source_type: "equipment"`）：穿戴對應進階基底／傳說裝備時解鎖進技能池，可在非戰鬥狀態自由配置至 4 個快捷戰鬥槽位（透過 `GameState.set_active_skill_slot()` 交換，避免重複佔槽）。
- **戰鬥限制**：戰鬥中不可更換技能槽或裝備；施放技能消耗 MP 與冷卻回合數（`cooldown`），使用道具耗費 1 回合。

### 1.1 全 9 招主動技能一覽表（Lv.1 基礎數值）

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
| `agi` | 敏捷 | 速度 `+0.5`（四捨五入）、閃避 `+0.8%`、武器暴率相對 `+4%` | `speed` 尚未接入回合順序（見 [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md)） |
| `int` | 智力 | MP上限 `+5`、攻擊 `+1`、總傷害 `+1.2%`；**每滿 4 點**每回合回魔 `+1` | 法術／技能循環流派主軸 |
| `vit` | 體質 | HP上限 `+14`、防禦 `+1`；**每滿 3 點**每回合回血 `+1` | 坦度／持久戰流派主軸 |

### 3.3 全域戰鬥數值上限與相對暴擊公式

| 項目 | 數值／公式 |
| :--- | :--- |
| 最低傷害 | `1` |
| 基礎／徒手暴擊率 | `0.05`（通用預設）／`0.03`（未裝備武器） |
| 相對暴擊率公式 | `clamp(base_crit × (1 + crit_chance_increased_ratio) + crit_chance_bonus, 0, 0.85)` |
| 基礎暴擊倍率 | `1.5×`（再加 `crit_multiplier_bonus`） |
| 暴擊率上限 | `85%`（`0.85`） |
| 閃避率上限 | `60%`（`0.60`） |
| 物理／元素吸血上限 | 各 `50%`（`0.50`） |
| 單一元素抗性上限 | `75%`（`0.75`） |

> 註：遺物 `relic_ember_heart`（餘燼之心）另有條件式 `crit_vs_burn_bonus: +25%`（攻擊燃燒目標時額外疊加）。

---

## 4. 類 PoE 四分支被動天賦樹（29 節點）

- **天賦點數**：Lv.1 預設 **`5` 點**，每升 1 級 **`+1` 點**（`TalentCalc.get_total_points()`）。
- **點選規則**：必須與 `origin_core` 或已啟動節點有直接連線（`connections`）方可投入 1 點（`TalentCalc.can_allocate()`）；可透過 `GameState.reset_talents()` 免費重置。
- **節點類型分布**：起點（`start`）**1** ＋ 一般（`minor`）**15** ＋ 顯著被動（`notable`）**8** ＋ 核心天賦（`keystone`）**5** ＝ **29 節點**。

### 4.1 中心起點（1 節點）

| ID | 名稱 | 連線節點 | 效果 |
| :--- | :--- | :--- | :--- |
| `origin_core` | 起點核心 | `atk_1`, `def_1`, `hp_1`, `mp_1` | 免費啟動（無加成） |

### 4.2 狂戰物理分支（`berserk`，`#FF8A65`，9 節點）

| ID | 名稱 | 類型 | 連線 | 效果 |
| :--- | :--- | :--- | :--- | :--- |
| `atk_1` | 利刃訓練 | minor | `origin_core`, `atk_2`, `crit_1`, `str_1` | 攻擊 `+4` |
| `str_1` | 蠻力鍛鍊 | minor | `atk_1`, `phys_leech_1` | 力量 `+4`、攻擊 `+3` |
| `phys_leech_1` | 嗜血渴望 | minor | `str_1`, `phys_rend`, `keystone_bloodpact` | 物理吸血 `+8%` |
| `atk_2` | 破敵之心 | minor | `atk_1`, `keystone_glass`, `phys_rend` | 總傷害 `+8%` |
| `phys_rend` | 破軍之刃 | notable | `atk_2`, `phys_leech_1`, `keystone_bloodpact` | 攻擊 `+5`、暴擊傷害 `+20%` |
| `crit_1` | 銳利直覺 | minor | `atk_1`, `keystone_glass`, `crit_inc_1` | 固定暴擊率 `+8%` |
| `crit_inc_1` | 精準殺機 | notable | `crit_1`, `keystone_glass` | 武器暴擊率相對增加 `+30%` |
| `keystone_glass` | 核心：孤注一擲 | **keystone** | `atk_2`, `crit_1`, `crit_inc_1` | 總傷害 `+22%`，**承受傷害 `+10%`**（`damage_reduction_ratio: -0.10`） |
| `keystone_bloodpact` | 核心：血債血償 | **keystone** | `phys_leech_1`, `phys_rend` | 物理吸血 `+18%`、總傷害 `+12%`，**回合自然回血歸零**（`disable_hp_regen: 1`） |

### 4.3 磐石生存分支（`bastion`，`#81C784`，7 節點）

| ID | 名稱 | 類型 | 連線 | 效果 |
| :--- | :--- | :--- | :--- | :--- |
| `def_1` | 堅盾姿態 | minor | `origin_core`, `def_2`, `vit_1`, `shield_1` | 防禦 `+3` |
| `vit_1` | 鋼鐵體魄 | minor | `def_1`, `regen_1` | 體質 `+4`、HP上限 `+30` |
| `regen_1` | 自然復甦 | notable | `vit_1`, `thorns_ward` | 每回合回血 `+8` |
| `shield_1` | 開戰壁壘 | minor | `def_1`, `keystone_iron` | 開戰護盾 `+25`、防禦 `+3` |
| `def_2` | 元素耐性 | minor | `def_1`, `keystone_iron`, `thorns_ward` | 四元素抗性各 `+8%` |
| `thorns_ward` | 元素庇護 | notable | `def_2`, `regen_1`, `keystone_iron` | 四元素抗性各 `+6%`、減傷 `+6%`、每回合回血 `+5` |
| `keystone_iron` | 核心：岩壁堡壘 | **keystone** | `def_2`, `shield_1`, `thorns_ward` | HP上限 `+60`、減傷 `+10%`，**速度 `-2`** |

### 4.4 迅影暴擊分支（`shadow`，`#4DD0E1`，6 節點）

| ID | 名稱 | 類型 | 連線 | 效果 |
| :--- | :--- | :--- | :--- | :--- |
| `hp_1` | 韌體鍛鍊 | minor | `origin_core`, `spd_1`, `dodge_1` | HP上限 `+35` |
| `spd_1` | 輕靈步伐 | minor | `hp_1`, `agi_1` | 速度 `+3`（※ 尚未接入回合順序） |
| `dodge_1` | 殘影閃避 | minor | `hp_1`, `crit_dmg_1`, `keystone_phantom` | 閃避率 `+8%` |
| `agi_1` | 獵鷹直覺 | notable | `spd_1`, `crit_dmg_1`, `keystone_phantom` | 敏捷 `+4`、暴擊率相對增加 `+20%` |
| `crit_dmg_1` | 要害洞穿 | notable | `dodge_1`, `agi_1`, `keystone_phantom` | 暴擊傷害 `+25%` |
| `keystone_phantom` | 核心：幻影賭徒 | **keystone** | `dodge_1`, `agi_1`, `crit_dmg_1` | 閃避 `+18%`、暴擊率相對增加 `+40%`，**HP上限 `-45`** |

### 4.5 元素秘法分支（`arcane`，`#BA68C8`，6 節點）

| ID | 名稱 | 類型 | 連線 | 效果 |
| :--- | :--- | :--- | :--- | :--- |
| `mp_1` | 魔力湧動 | minor | `origin_core`, `mp_2`, `elem_leech_1` | MP上限 `+20` |
| `mp_2` | 法術共鳴 | minor | `mp_1`, `int_1` | 攻擊 `+3`、MP上限 `+15` |
| `elem_leech_1` | 靈魂虹吸 | notable | `mp_1`, `elem_amp_1`, `keystone_overload` | 元素吸血 `+10%` |
| `int_1` | 奧術專注 | minor | `mp_2`, `elem_amp_1`, `keystone_overload` | 智力 `+4`、每回合回魔 `+2` |
| `elem_amp_1` | 元素共鳴 | notable | `elem_leech_1`, `int_1`, `keystone_overload` | 總傷害 `+10%`、暴擊率相對增加 `+18%` |
| `keystone_overload` | 核心：元素過載 | **keystone** | `elem_leech_1`, `int_1`, `elem_amp_1` | 總傷害 `+24%`、元素吸血 `+10%`，**暴擊傷害 `-25%`** |

---

## 5. 延伸文件與待辦

- 傷害計算、屬性相剋與異常狀態結算：見 [COMBAT_MECHANICS.md](COMBAT_MECHANICS.md)
- 武器基礎暴率、裝備詞綴階級與碎片灌注：見 [EQUIPMENT_AND_AFFIXES.md](EQUIPMENT_AND_AFFIXES.md)
- `speed` 屬性定位、技能平衡與天賦擴充議題：見 [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md)（`Q7`、`Q10`）
