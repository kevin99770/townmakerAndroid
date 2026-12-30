class_name BountySystem
extends RefCounted
## 無頭家園冒險懸賞板引擎：管理 3 槽輪替契約、事件推進、連單大獎進度與秘境解鎖門檻過濾。


static func make_default_state() -> Dictionary:
	return {
		"active": [],
		"completed_total": 0,
		"streak_progress": 0,
		"board_version": 1
	}


static func get_all_bounties(bounties_data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v: Variant in bounties_data.get("bounties", []):
		if typeof(v) == TYPE_DICTIONARY:
			out.append(v as Dictionary)
	return out


static func get_bounty(bounties_data: Dictionary, bounty_id: String) -> Dictionary:
	for b: Dictionary in get_all_bounties(bounties_data):
		if str(b.get("id", "")) == bounty_id:
			return b
	return {}


static func roll_board(
	bounties_data: Dictionary,
	realm_unlocked: bool,
	exclude_ids: Array,
	rng: RandomNumberGenerator,
	count: int = 3
) -> Array[Dictionary]:
	var excl_set: Dictionary = {}
	for ex_v: Variant in exclude_ids:
		excl_set[str(ex_v)] = true

	var tactical_types := {"reaction_triggered": true, "barrier_broken": true, "charge_countered": true, "tactical_guard": true}
	var pool: Array[Dictionary] = []
	var tac_pool: Array[Dictionary] = []
	for b: Dictionary in get_all_bounties(bounties_data):
		if bool(b.get("requires_realm", false)) and not realm_unlocked:
			continue
		if excl_set.has(str(b.get("id", ""))):
			continue
		pool.append(b)
		if tactical_types.has(str(b.get("event_type", ""))):
			tac_pool.append(b)

	# 若排除清單過嚴導致不足，放寬排除清單再抽
	if pool.size() < count:
		pool.clear()
		tac_pool.clear()
		for b2: Dictionary in get_all_bounties(bounties_data):
			if bool(b2.get("requires_realm", false)) and not realm_unlocked:
				continue
			pool.append(b2)
			if tactical_types.has(str(b2.get("event_type", ""))):
				tac_pool.append(b2)

	var picked_ids: Dictionary = {}
	var board: Array[Dictionary] = []

	# 優先納入至少 1 張高互動戰術契約（元素反應／破盾／斷招）
	if count >= 1 and not tac_pool.is_empty():
		var t_idx: int = rng.randi_range(0, tac_pool.size() - 1)
		var t_def: Dictionary = tac_pool[t_idx]
		var t_id: String = str(t_def.get("id", ""))
		picked_ids[t_id] = true
		board.append({
			"id": t_id,
			"progress": 0,
			"target": max(1, int(t_def.get("target", 1))),
			"claimed": false
		})

	var rem_pool: Array[Dictionary] = []
	for p: Dictionary in pool:
		if not picked_ids.has(str(p.get("id", ""))):
			rem_pool.append(p)

	while board.size() < count and not rem_pool.is_empty():
		var r_idx: int = rng.randi_range(0, rem_pool.size() - 1)
		var r_def: Dictionary = rem_pool[r_idx]
		rem_pool.remove_at(r_idx)
		var r_id: String = str(r_def.get("id", ""))
		picked_ids[r_id] = true
		board.append({
			"id": r_id,
			"progress": 0,
			"target": max(1, int(r_def.get("target", 1))),
			"claimed": false
		})

	return board


static func advance_event(
	board_state: Dictionary,
	bounties_data: Dictionary,
	event_type: String,
	delta: int = 1
) -> int:
	if delta <= 0 or event_type.is_empty():
		return 0
	var active: Array = board_state.get("active", [])
	var newly_completed: int = 0
	for i in range(active.size()):
		if typeof(active[i]) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = active[i]
		if bool(entry.get("claimed", false)):
			continue
		var def: Dictionary = get_bounty(bounties_data, str(entry.get("id", "")))
		if def.is_empty() or str(def.get("event_type", "")) != event_type:
			continue
		var target: int = max(1, int(entry.get("target", def.get("target", 1))))
		var prev_p: int = int(entry.get("progress", 0))
		if prev_p >= target:
			continue
		var next_p: int = min(target, prev_p + delta)
		entry["progress"] = next_p
		entry["target"] = target
		active[i] = entry
		if next_p >= target:
			newly_completed += 1
	board_state["active"] = active
	return newly_completed


static func evaluate_board(board_state: Dictionary, bounties_data: Dictionary) -> Array[Dictionary]:
	var active: Array = board_state.get("active", [])
	var out: Array[Dictionary] = []
	for i in range(active.size()):
		if typeof(active[i]) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = active[i]
		var bid: String = str(entry.get("id", ""))
		var def: Dictionary = get_bounty(bounties_data, bid)
		if def.is_empty():
			continue
		var target: int = max(1, int(entry.get("target", def.get("target", 1))))
		var progress: int = clampi(int(entry.get("progress", 0)), 0, target)
		var claimed: bool = bool(entry.get("claimed", false))
		var completed: bool = progress >= target
		out.append({
			"slot_index": i,
			"id": bid,
			"def": def,
			"progress": progress,
			"target": target,
			"ratio": clampf(float(progress) / float(target), 0.0, 1.0),
			"completed": completed,
			"claimed": claimed,
			"claimable": completed and not claimed
		})
	return out


static func count_claimable(board_state: Dictionary, bounties_data: Dictionary) -> int:
	var n: int = 0
	for row: Dictionary in evaluate_board(board_state, bounties_data):
		if bool(row.get("claimable", false)):
			n += 1
	return n
