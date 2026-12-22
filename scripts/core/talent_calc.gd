class_name TalentCalc
extends RefCounted
## 無頭類 PoE 天賦樹計算器：驗證節點連線可達性、計算剩餘點數與匯總被動效果。

var tree_data: Dictionary
var nodes_by_id: Dictionary = {}
var start_node_id: String = ""


func _init(p_tree_data: Dictionary = {}) -> void:
	tree_data = p_tree_data
	start_node_id = str(tree_data.get("starting_node_id", "origin_core"))
	for n_var: Variant in tree_data.get("nodes", []):
		if typeof(n_var) == TYPE_DICTIONARY:
			var n: Dictionary = n_var
			nodes_by_id[str(n.get("id", ""))] = n


func get_node_def(node_id: String) -> Dictionary:
	return nodes_by_id.get(node_id, {})


func get_total_points(player_level: int) -> int:
	var base_pts: int = int(tree_data.get("default_talent_points", 5))
	var per_lvl: int = int(tree_data.get("points_per_level", 1))
	return base_pts + max(0, player_level - 1) * per_lvl


func get_spent_points(allocated: Array) -> int:
	var spent: int = 0
	for nid_var: Variant in allocated:
		if str(nid_var) != start_node_id and nodes_by_id.has(str(nid_var)):
			spent += 1
	return spent


func get_remaining_points(player_level: int, allocated: Array) -> int:
	return get_total_points(player_level) - get_spent_points(allocated)


func can_allocate(node_id: String, allocated: Array, player_level: int) -> bool:
	if node_id == start_node_id:
		return false
	if allocated.has(node_id):
		return false
	if not nodes_by_id.has(node_id):
		return false
	if get_remaining_points(player_level, allocated) <= 0:
		return false

	var active_set: Dictionary = {start_node_id: true}
	for nid_var: Variant in allocated:
		active_set[str(nid_var)] = true

	var target: Dictionary = nodes_by_id[node_id]
	for neighbor_var: Variant in target.get("connections", []):
		if active_set.has(str(neighbor_var)):
			return true
	return false


func compute_bonuses(allocated: Array) -> Dictionary:
	var bonuses: Dictionary = {
		"str": 0,
		"agi": 0,
		"int": 0,
		"vit": 0,
		"atk": 0,
		"def": 0,
		"max_hp": 0,
		"max_mp": 0,
		"speed": 0,
		"first_turn_shield": 0,
		"crit_chance_bonus": 0.0,
		"crit_chance_increased_ratio": 0.0,
		"crit_multiplier_bonus": 0.0,
		"dodge_chance": 0.0,
		"hp_regen_per_turn": 0,
		"mp_regen_per_turn": 0,
		"disable_hp_regen": 0,
		"physical_lifesteal": 0.0,
		"elemental_lifesteal": 0.0,
		"damage_bonus_ratio": 0.0,
		"damage_reduction_ratio": 0.0,
		"res_wood": 0.0,
		"res_water": 0.0,
		"res_fire": 0.0,
		"res_earth": 0.0
	}
	for nid_var: Variant in allocated:
		var node_def: Dictionary = get_node_def(str(nid_var))
		var eff: Dictionary = node_def.get("effects", {})
		for k: String in eff.keys():
			if k == "res_all":
				for elem_key: String in ["res_wood", "res_water", "res_fire", "res_earth"]:
					bonuses[elem_key] = float(bonuses[elem_key]) + float(eff[k])
			elif bonuses.has(k):
				bonuses[k] = bonuses[k] + eff[k]
	return bonuses
