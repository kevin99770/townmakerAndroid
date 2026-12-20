class_name EnvironmentCalc
extends RefCounted
## 無頭家園環境計算器：將環境屬性權重轉嫁至隨機秘境怪物強化與稀有度加成（絕不直接強化主角）。

var realm_rules: Dictionary


func _init(p_realm_rules: Dictionary = {}) -> void:
	realm_rules = p_realm_rules


func get_total_weight(env_weights: Dictionary) -> int:
	var total: int = 0
	for key: Variant in env_weights.keys():
		total += max(0, int(env_weights[key]))
	return total


## 依家園環境快照挑選本次怪物受強化的屬性（權重全為 0 時保留怪物原屬性）。
func pick_empowered_element(env_weights: Dictionary, fallback_element: String, rng: RandomNumberGenerator) -> String:
	var total: int = get_total_weight(env_weights)
	if total <= 0:
		return fallback_element

	var roll: int = rng.randi_range(1, total)
	var accum: int = 0
	for elem_id: Variant in env_weights.keys():
		var w: int = max(0, int(env_weights[elem_id]))
		if w <= 0:
			continue
		accum += w
		if roll <= accum:
			return str(elem_id)
	return fallback_element


## 生成被家園環境強化後的秘境怪物實例（僅改怪物，不改主角）。
func empower_enemy(enemy_def: Dictionary, env_weights: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var generator := rng if rng != null else RandomNumberGenerator.new()
	var base_stats: Dictionary = enemy_def.get("stats", {})
	var base_res: Dictionary = (enemy_def.get("resistances", {}) as Dictionary).duplicate(true)
	var base_element: String = str(enemy_def.get("element", "physical"))
	var empowered_element: String = pick_empowered_element(env_weights, base_element, generator)
	var elem_weight: int = max(0, int(env_weights.get(empowered_element, 0)))

	var scaling: Dictionary = realm_rules.get("environment_scaling", {})
	var hp_mult: float = 1.0 + float(elem_weight) * float(scaling.get("enemy_hp_per_weight", 0.02))
	var atk_mult: float = 1.0 + float(elem_weight) * float(scaling.get("enemy_atk_per_weight", 0.015))
	var res_bonus: float = min(
		float(scaling.get("max_env_bonus_resistance", 0.5)),
		float(elem_weight) * float(scaling.get("enemy_res_per_weight", 0.005))
	)

	var max_hp: int = max(1, int(round(float(base_stats.get("max_hp", 50)) * hp_mult)))
	var atk: int = max(1, int(round(float(base_stats.get("atk", 10)) * atk_mult)))
	if elem_weight > 0:
		base_res[empowered_element] = float(base_res.get(empowered_element, 0.0)) + res_bonus

	return {
		"enemy_id": str(enemy_def.get("id", "")),
		"name_zh": str(enemy_def.get("name_zh", "")),
		"base_element": base_element,
		"element": empowered_element,
		"empowered_element": empowered_element,
		"env_weight_applied": elem_weight,
		"hp": max_hp,
		"max_hp": max_hp,
		"atk": atk,
		"def": int(base_stats.get("def", 0)),
		"speed": int(base_stats.get("speed", 10)),
		"resistances": base_res,
		"on_hit_status": enemy_def.get("on_hit_status", null),
		"statuses": {},
		"cooldowns": {},
		"shield": 0,
		"is_guarding": false
	}


func get_rarity_bonus(env_weights: Dictionary) -> float:
	var scaling: Dictionary = realm_rules.get("environment_scaling", {})
	var total: int = get_total_weight(env_weights)
	return float(total) * float(scaling.get("rarity_bonus_per_weight", 0.01))
