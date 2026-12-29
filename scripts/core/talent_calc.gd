class_name TalentCalc
extends RefCounted
## 無頭類 PoE 跨象限交聯天賦樹計算器：驗證連線可達性、安全單點退點、最短路徑預覽與全被動效果彙總。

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


## 單點退點連通性檢查：移除 node_id 後，剩餘所有已點亮節點仍須可由 start_node_id 透過 BFS 抵達。
func can_deallocate(node_id: String, allocated: Array) -> bool:
	if node_id == start_node_id or not allocated.has(node_id):
		return false
	var remaining: Dictionary = {start_node_id: true}
	for nid_var: Variant in allocated:
		var sid: String = str(nid_var)
		if sid != node_id and nodes_by_id.has(sid):
			remaining[sid] = true
	if remaining.size() <= 1:
		return true

	var visited: Dictionary = {start_node_id: true}
	var queue: Array[String] = [start_node_id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		var cur_def: Dictionary = nodes_by_id.get(cur, {})
		for nb_var: Variant in cur_def.get("connections", []):
			var nb: String = str(nb_var)
			if remaining.has(nb) and not visited.has(nb):
				visited[nb] = true
				queue.append(nb)
	return visited.size() == remaining.size()


## 多起點 BFS 計算由目前已點亮天賦樹抵達 target_id 的最短未點亮路徑（依可依序點亮順序排列）。
func find_shortest_path(target_id: String, allocated: Array) -> Array[String]:
	if target_id == start_node_id or allocated.has(target_id) or not nodes_by_id.has(target_id):
		return []
	var active_set: Dictionary = {}
	var queue: Array[String] = []
	var parent_map: Dictionary = {}
	# 優先由玩家目前已投入的分支節點展開，同距離時自然走跨界橋樑而非重開起點分枝
	for idx in range(allocated.size() - 1, -1, -1):
		var sid: String = str(allocated[idx])
		if nodes_by_id.has(sid) and not active_set.has(sid):
			active_set[sid] = true
			queue.append(sid)
			parent_map[sid] = ""
	if nodes_by_id.has(start_node_id) and not active_set.has(start_node_id):
		active_set[start_node_id] = true
		queue.append(start_node_id)
		parent_map[start_node_id] = ""

	var found: bool = false
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if cur == target_id:
			found = true
			break
		var cur_def: Dictionary = nodes_by_id.get(cur, {})
		for nb_var: Variant in cur_def.get("connections", []):
			var nb: String = str(nb_var)
			if nodes_by_id.has(nb) and not parent_map.has(nb):
				parent_map[nb] = cur
				queue.append(nb)

	if not found:
		return []
	var path: Array[String] = []
	var step: String = target_id
	while not step.is_empty() and not active_set.has(step):
		path.push_front(step)
		step = str(parent_map.get(step, ""))
	return path


## 判斷連線是否屬於跨分支交聯橋樑（用於視覺差異化標示）。
func is_cross_branch_edge(a_id: String, b_id: String) -> bool:
	var a_def: Dictionary = nodes_by_id.get(a_id, {})
	var b_def: Dictionary = nodes_by_id.get(b_id, {})
	var ba: String = str(a_def.get("branch", "core"))
	var bb: String = str(b_def.get("branch", "core"))
	if ba == "hybrid" or bb == "hybrid":
		return true
	if ba != "core" and bb != "core" and ba != bb:
		return true
	return false


func get_active_keystones(allocated: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for nid_var: Variant in allocated:
		var nd: Dictionary = get_node_def(str(nid_var))
		if str(nd.get("type", "")) == "keystone":
			result.append(nd)
	return result


func get_tier_display_name(node_type: String) -> String:
	var tier_defs: Dictionary = tree_data.get("tier_defs", {})
	if tier_defs.has(node_type) and typeof(tier_defs[node_type]) == TYPE_DICTIONARY:
		return str((tier_defs[node_type] as Dictionary).get("name_zh", node_type))
	match node_type:
		"keystone": return "大天賦"
		"notable": return "中天賦"
		"start": return "起點"
		_: return "小天賦"


func get_tier_counts(allocated_only: Array = []) -> Dictionary:
	var counts := {"minor": 0, "notable": 0, "keystone": 0, "start": 0}
	var use_filter: bool = not allocated_only.is_empty()
	for nid: String in nodes_by_id.keys():
		if use_filter and not allocated_only.has(nid):
			continue
		var ntype: String = str((nodes_by_id[nid] as Dictionary).get("type", "minor"))
		if counts.has(ntype):
			counts[ntype] = int(counts[ntype]) + 1
	return counts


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
		"double_strike_bonus": 0.0,
		"thorns_reflect_ratio": 0.0,
		"crit_shield_gain": 0,
		"skill_mp_discount": 0,
		"status_damage_bonus": 0.0,
		"dodge_counter_ratio": 0.0,
		"cannot_be_dodged": 0,
		"disable_crit": 0,
		"shield_on_defend": 0,
		"res_wood": 0.0,
		"res_water": 0.0,
		"res_fire": 0.0,
		"res_earth": 0.0,
		"elem_dmg_wood": 0.0,
		"elem_dmg_water": 0.0,
		"elem_dmg_fire": 0.0,
		"elem_dmg_earth": 0.0
	}
	for nid_var: Variant in allocated:
		var node_def: Dictionary = get_node_def(str(nid_var))
		var eff: Dictionary = node_def.get("effects", {})
		for k: String in eff.keys():
			if k == "res_all":
				for elem_key: String in ["res_wood", "res_water", "res_fire", "res_earth"]:
					bonuses[elem_key] = float(bonuses[elem_key]) + float(eff[k])
			elif k == "all_elem_dmg":
				for dmg_key: String in ["elem_dmg_wood", "elem_dmg_water", "elem_dmg_fire", "elem_dmg_earth"]:
					bonuses[dmg_key] = float(bonuses[dmg_key]) + float(eff[k])
			elif bonuses.has(k):
				bonuses[k] = bonuses[k] + eff[k]
	return bonuses
