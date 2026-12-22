class_name EnemyScaler
extends RefCounted
## 無頭共用怪物層數強化與百分比詞綴生成器：固定主塔與隨機秘境共用同一套規則與相對暴擊公式。

var combat_balance: Dictionary


func _init(p_combat_balance: Dictionary = {}) -> void:
	combat_balance = p_combat_balance


static func compute_effective_crit(unit: Dictionary, max_crit: float = 0.85, default_base: float = 0.05) -> float:
	var base_crit: float = float(unit.get("base_crit_chance", default_base))
	var inc_ratio: float = float(unit.get("crit_chance_increased_ratio", 0.0))
	var flat_bonus: float = float(unit.get("crit_chance_bonus", 0.0))
	return clampf(base_crit * (1.0 + inc_ratio) + flat_bonus, 0.0, max_crit)


## 套用層數成長與隨機百分比強化詞綴（例：生命 +30%、傷害 +32%、暴率 +36%）。
func apply_floor_scaling_and_affixes(
	unit: Dictionary,
	floor_index: int,
	mode: String = "tower",
	tier_tag: String = "normal",
	deterministic_seed: int = 0
) -> Dictionary:
	var safe_floor: int = max(1, floor_index)
	var cfg: Dictionary = combat_balance.get("enemy_floor_scaling", {})
	var dmg_cfg: Dictionary = combat_balance.get("damage", {})
	var max_crit: float = float(dmg_cfg.get("max_crit_chance", 0.85))

	var is_boss_like: bool = (tier_tag == "boss" or tier_tag == "gold_boss")
	var base_crit: float = float(cfg.get("boss_base_crit_chance", 0.08)) if is_boss_like else float(cfg.get("enemy_base_crit_chance", 0.05))
	unit["base_crit_chance"] = base_crit
	unit["crit_chance_increased_ratio"] = float(unit.get("crit_chance_increased_ratio", 0.0))
	unit["crit_chance_bonus"] = float(unit.get("crit_chance_bonus", 0.0))

	# 1. 固定主塔套用溫和的層數線性強化（隨機秘境的層數倍率已由 RealmGenerator 先套用）
	if mode == "tower" and safe_floor > 1:
		var steps: float = float(safe_floor - 1)
		var hp_m: float = 1.0 + steps * float(cfg.get("tower_hp_per_floor", 0.06))
		var atk_m: float = 1.0 + steps * float(cfg.get("tower_atk_per_floor", 0.04))
		var def_m: float = 1.0 + steps * float(cfg.get("tower_def_per_floor", 0.03))
		unit["max_hp"] = max(1, int(round(float(unit.get("max_hp", 40)) * hp_m)))
		unit["hp"] = int(unit["max_hp"])
		unit["atk"] = max(1, int(round(float(unit.get("atk", 10)) * atk_m)))
		unit["def"] = max(0, int(round(float(unit.get("def", 2)) * def_m)))

	# 2. 決定詞綴數量
	var rng := RandomNumberGenerator.new()
	if deterministic_seed != 0:
		rng.seed = deterministic_seed
	else:
		rng.randomize()

	var affix_count: int = 0
	if mode == "tower":
		var tc: Dictionary = cfg.get("tower_affix_count", {})
		if safe_floor <= 1:
			affix_count = int(tc.get("floor_1", 0))
		elif safe_floor >= int(tc.get("high_start_floor", 6)):
			affix_count = rng.randi_range(1, 2)
		elif safe_floor >= int(tc.get("mid_start_floor", 2)):
			affix_count = 1
		if tier_tag == "boss":
			affix_count += int(tc.get("boss_bonus", 1))
	else:
		var rc: Dictionary = cfg.get("realm_affix_count", {})
		if safe_floor >= 5:
			affix_count = rng.randi_range(int(rc.get("normal_from_floor_5", 2)) - 1, int(rc.get("normal_from_floor_5", 2)))
		elif safe_floor >= 2:
			affix_count = int(rc.get("normal_from_floor_2", 1))
		else:
			affix_count = int(rc.get("normal_base", 0))
		if tier_tag == "elite":
			affix_count += int(rc.get("elite_bonus", 1))
		elif tier_tag == "gold_boss":
			affix_count += int(rc.get("gold_boss_bonus", 2))

	# 3. 抽取不重複百分比強化詞綴
	var pool: Array = (combat_balance.get("enemy_affix_pool", []) as Array).duplicate(true)
	var floor_scale: float = 1.0 + float(safe_floor - 1) * float(cfg.get("affix_scale_per_floor", 0.03))
	var applied_affixes: Array[Dictionary] = []
	var picks: int = min(affix_count, pool.size())
	for _i in range(picks):
		var idx: int = rng.randi_range(0, pool.size() - 1)
		var def: Dictionary = pool[idx]
		pool.remove_at(idx)
		var raw_pct: float = rng.randf_range(float(def.get("min", 0.10)), float(def.get("max", 0.30))) * floor_scale
		# 四捨五入到整數百分比方便玩家閱讀（如 0.30 / 0.32 / 0.36）
		var pct_int: int = max(1, int(round(raw_pct * 100.0)))
		var pct: float = float(pct_int) / 100.0
		var stat_key: String = str(def.get("stat", ""))
		match stat_key:
			"max_hp_inc":
				unit["max_hp"] = max(1, int(round(float(unit.get("max_hp", 40)) * (1.0 + pct))))
				unit["hp"] = int(unit["max_hp"])
			"damage_inc":
				unit["damage_bonus_ratio"] = float(unit.get("damage_bonus_ratio", 0.0)) + pct
			"crit_chance_inc":
				unit["crit_chance_increased_ratio"] = float(unit.get("crit_chance_increased_ratio", 0.0)) + pct
			"def_inc":
				unit["def"] = max(0, int(round(float(unit.get("def", 2)) * (1.0 + pct))))
			"speed_inc":
				unit["speed"] = max(1, int(round(float(unit.get("speed", 10)) * (1.0 + pct))))
			"physical_lifesteal":
				unit["physical_lifesteal"] = clampf(float(unit.get("physical_lifesteal", 0.0)) + pct, 0.0, float(dmg_cfg.get("max_lifesteal", 0.50)))
		var fmt: String = str(def.get("label_fmt", "%s +%d%%"))
		var label_str: String = fmt % pct_int
		applied_affixes.append({
			"id": str(def.get("id", "")),
			"name_zh": str(def.get("name_zh", "")),
			"stat": stat_key,
			"value": pct,
			"percent": pct_int,
			"label": label_str
		})

	unit["floor_affixes"] = applied_affixes
	unit["total_crit_chance"] = compute_effective_crit(unit, max_crit, base_crit)
	return unit


static func format_enemy_affixes(unit: Dictionary) -> String:
	var list: Array = unit.get("floor_affixes", [])
	if list.is_empty():
		return "無"
	var parts: PackedStringArray = []
	for entry_var: Variant in list:
		var entry: Dictionary = entry_var
		parts.append(str(entry.get("label", entry.get("name_zh", ""))))
	return "｜".join(parts)
