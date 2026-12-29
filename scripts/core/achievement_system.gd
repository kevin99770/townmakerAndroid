class_name AchievementSystem
extends RefCounted
## 無頭成就評估引擎：依 data/achievements.json 與即時玩家統計指標評估 16 項里程碑進度與領獎資格。


static func get_all_definitions(ach_data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry_v: Variant in ach_data.get("achievements", []):
		if typeof(entry_v) == TYPE_DICTIONARY:
			out.append(entry_v as Dictionary)
	return out


static func get_definition(ach_data: Dictionary, ach_id: String) -> Dictionary:
	for entry: Dictionary in get_all_definitions(ach_data):
		if str(entry.get("id", "")) == ach_id:
			return entry
	return {}


static func get_categories(ach_data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cat_v: Variant in ach_data.get("categories", []):
		if typeof(cat_v) == TYPE_DICTIONARY:
			out.append(cat_v as Dictionary)
	return out


static func get_metric_value(metrics: Dictionary, metric_key: String) -> int:
	return max(0, int(metrics.get(metric_key, 0)))


static func evaluate_all(ach_data: Dictionary, metrics: Dictionary, claimed_ids: Array) -> Array[Dictionary]:
	var claimed_set: Dictionary = {}
	for cid_v: Variant in claimed_ids:
		claimed_set[str(cid_v)] = true
	var out: Array[Dictionary] = []
	for def: Dictionary in get_all_definitions(ach_data):
		var aid: String = str(def.get("id", ""))
		var target: int = max(1, int(def.get("target", 1)))
		var current: int = get_metric_value(metrics, str(def.get("metric", "")))
		var unlocked: bool = current >= target
		var claimed: bool = claimed_set.has(aid)
		var ratio: float = clampf(float(current) / float(target), 0.0, 1.0)
		out.append({
			"id": aid,
			"def": def,
			"current": current,
			"target": target,
			"ratio": ratio,
			"unlocked": unlocked,
			"claimed": claimed,
			"claimable": unlocked and not claimed
		})
	return out


static func count_claimable(ach_data: Dictionary, metrics: Dictionary, claimed_ids: Array) -> int:
	var n: int = 0
	for st: Dictionary in evaluate_all(ach_data, metrics, claimed_ids):
		if bool(st.get("claimable", false)):
			n += 1
	return n


static func can_claim(ach_data: Dictionary, ach_id: String, metrics: Dictionary, claimed_ids: Array) -> Dictionary:
	var def: Dictionary = get_definition(ach_data, ach_id)
	if def.is_empty():
		return {"ok": false, "reason": "找不到指定成就。"}
	for cid_v: Variant in claimed_ids:
		if str(cid_v) == ach_id:
			return {"ok": false, "reason": "該成就獎勵已領取過。"}
	var target: int = max(1, int(def.get("target", 1)))
	var current: int = get_metric_value(metrics, str(def.get("metric", "")))
	if current < target:
		return {"ok": false, "reason": "尚未達成條件（%d / %d）。" % [current, target]}
	return {"ok": true, "def": def, "current": current, "target": target}
