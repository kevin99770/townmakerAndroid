class_name TutorialGuide
extends RefCounted
## 無頭漸進式新手冒險引導評估引擎（資料驅動 data/tutorial_quests.json）。


static func get_steps(raw_data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item_v: Variant in raw_data.get("steps", []):
		if typeof(item_v) == TYPE_DICTIONARY:
			out.append(item_v as Dictionary)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("order", 0)) < int(b.get("order", 0))
	)
	return out


static func get_metric_value(metric: String, player: Dictionary, homeland: Dictionary, tower: Dictionary, env_weights: Dictionary) -> int:
	var stats_log: Dictionary = player.get("stats_log", {}) if typeof(player.get("stats_log", null)) == TYPE_DICTIONARY else {}
	var tut_prog: Dictionary = player.get("tutorial_progress", {}) if typeof(player.get("tutorial_progress", null)) == TYPE_DICTIONARY else {}
	match metric:
		"visited_forge":
			if bool(tut_prog.get("visited_forge", false)) or int(stats_log.get("forge_actions", 0)) > 0:
				return 1
			return 0
		"total_kills":
			return int(stats_log.get("total_kills", 0))
		"forge_actions":
			return int(stats_log.get("forge_actions", 0))
		"growth_invested":
			var tal_cnt: int = (player.get("allocated_talents", []) as Array).size()
			var attrs: Dictionary = player.get("attributes", {})
			var attr_spent: int = 0
			for ak: String in ["str", "agi", "int", "vit"]:
				attr_spent += max(0, int(attrs.get(ak, 10)) - 10)
			return tal_cnt + attr_spent
		"tower_max_floor":
			var max_f: int = max(int(tower.get("unlocked_max_floor", 1)), int(tower.get("current_floor", 1)))
			if (player.get("relics", []) as Array).size() >= 1:
				max_f = max(max_f, 6)
			return max_f
		"realm_unlocked":
			return 1 if bool(tower.get("nightmare_unlocked", false)) else 0
		"env_weight_total":
			var total_w: int = 0
			for k: String in ["wood", "water", "fire", "earth"]:
				total_w += max(0, int(env_weights.get(k, 0)))
			return total_w
		"realm_runs":
			var rec: Dictionary = player.get("realm_records", {}) if typeof(player.get("realm_records", null)) == TYPE_DICTIONARY else {}
			return max(int(rec.get("total_runs", 0)), 1 if int(player.get("best_realm_floor", 0)) > 0 else 0)
		_:
			return 0


static func evaluate_all(raw_data: Dictionary, player: Dictionary, homeland: Dictionary, tower: Dictionary, env_weights: Dictionary) -> Dictionary:
	var steps: Array[Dictionary] = get_steps(raw_data)
	var tut_prog: Dictionary = player.get("tutorial_progress", {}) if typeof(player.get("tutorial_progress", null)) == TYPE_DICTIONARY else {}
	var claimed: Array = tut_prog.get("claimed_ids", []) if typeof(tut_prog.get("claimed_ids", null)) == TYPE_ARRAY else []
	var hidden: bool = bool(tut_prog.get("hidden", false))

	var entries: Array[Dictionary] = []
	var current_step: Dictionary = {}
	var claimed_count: int = 0
	var claimable_count: int = 0

	for st: Dictionary in steps:
		var sid: String = str(st.get("id", ""))
		var metric: String = str(st.get("metric", ""))
		var target: int = max(1, int(st.get("target", 1)))
		var cur_val: int = get_metric_value(metric, player, homeland, tower, env_weights)
		var is_claimed: bool = claimed.has(sid)
		var is_done: bool = cur_val >= target
		var is_claimable: bool = is_done and not is_claimed
		if is_claimed:
			claimed_count += 1
		if is_claimable:
			claimable_count += 1
		var entry := {
			"def": st,
			"id": sid,
			"order": int(st.get("order", 0)),
			"current": min(cur_val, target),
			"target": target,
			"completed": is_done,
			"claimed": is_claimed,
			"claimable": is_claimable
		}
		entries.append(entry)
		if current_step.is_empty() and not is_claimed:
			current_step = entry

	var all_done: bool = (not steps.is_empty()) and (claimed_count >= steps.size())
	return {
		"total_steps": steps.size(),
		"claimed_count": claimed_count,
		"claimable_count": claimable_count,
		"all_completed": all_done,
		"hidden": hidden,
		"current_step": current_step,
		"entries": entries
	}
