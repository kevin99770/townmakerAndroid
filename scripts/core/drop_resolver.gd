class_name DropResolver
extends RefCounted
## 無頭掉落結算器：基礎中立材料正常掉落；元素材料套用 Q4「嚴格排除自身屬性＋剩餘平均隨機」逆向掉落。

var realm_rules: Dictionary


func _init(p_realm_rules: Dictionary = {}) -> void:
	realm_rules = p_realm_rules


## 取得某強化屬性怪物允許掉落的元素材料池。
func get_allowed_drop_elements(empowered_element: String) -> Array[String]:
	var reverse_cfg: Dictionary = realm_rules.get("reverse_drop", {})
	var mat_map: Dictionary = reverse_cfg.get("element_material_map", {})
	var mode: String = str(reverse_cfg.get("mode", "strict_exclude_uniform"))
	var result: Array[String] = []

	for elem_id_variant: Variant in mat_map.keys():
		var elem_id: String = str(elem_id_variant)
		if mode == "strict_exclude_uniform" and elem_id == empowered_element:
			continue
		result.append(elem_id)

	# 安全性保底：若設定誤排除全部，回退完整清單避免當機
	if result.is_empty():
		for elem_id_variant: Variant in mat_map.keys():
			result.append(str(elem_id_variant))
	return result


## 結算擊殺單隻隨機秘境怪物的材料掉落（支援菁英／小黃王／層數倍率，仍嚴格遵守逆向排除）。
func resolve_realm_enemy_drops(enemy_def: Dictionary, empowered_element: String, rng: RandomNumberGenerator = null, drop_multiplier: float = 1.0) -> Dictionary:
	var generator := rng if rng != null else RandomNumberGenerator.new()
	var drops: Dictionary = {}
	var mult: float = maxf(1.0, drop_multiplier)

	# 1. 基礎中立材料（木／石／金幣）固定正常掉落，不受逆向排除限制
	var neutral_list: Array = enemy_def.get("neutral_drops", [])
	for drop_variant: Variant in neutral_list:
		if typeof(drop_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = drop_variant
		if generator.randf() <= float(entry.get("chance", 1.0)):
			var item_id: String = str(entry.get("item_id", ""))
			var min_amt: int = int(entry.get("min", 1))
			var max_amt: int = int(entry.get("max", min_amt))
			var amt: int = max(1, int(round(float(generator.randi_range(min_amt, max_amt)) * mult)))
			if amt > 0 and not item_id.is_empty():
				drops[item_id] = int(drops.get(item_id, 0)) + amt

	# 2. 元素材料套用逆向掉落規則
	var elem_cfg: Dictionary = enemy_def.get("element_drop_rolls", {})
	if generator.randf() <= float(elem_cfg.get("chance", 0.0)):
		var min_rolls: int = int(elem_cfg.get("min", 1))
		var max_rolls: int = int(elem_cfg.get("max", min_rolls))
		var rolls: int = max(1, int(round(float(generator.randi_range(min_rolls, max_rolls)) * mult)))
		var mat_map: Dictionary = realm_rules.get("reverse_drop", {}).get("element_material_map", {})
		var allowed_elements: Array[String] = get_allowed_drop_elements(empowered_element)
		for _i in range(rolls):
			var picked_elem: String = allowed_elements[generator.randi_range(0, allowed_elements.size() - 1)]
			var mat_id: String = str(mat_map.get(picked_elem, ""))
			if not mat_id.is_empty():
				drops[mat_id] = int(drops.get(mat_id, 0)) + 1

	return drops
