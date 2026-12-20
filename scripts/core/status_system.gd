class_name StatusSystem
extends RefCounted
## 無頭異常狀態管理系統：負責套用、疊層、潮濕→冰凍升級、回合初／末結算與屬性修正。

var statuses_by_id: Dictionary


func _init(p_statuses_by_id: Dictionary = {}) -> void:
	statuses_by_id = p_statuses_by_id


func ensure_container(unit: Dictionary) -> Dictionary:
	if not unit.has("statuses") or typeof(unit["statuses"]) != TYPE_DICTIONARY:
		unit["statuses"] = {}
	return unit["statuses"] as Dictionary


## 對單位套用異常狀態；若目標已有 wet 且再次套用 wet，自動升級為 freeze。
func apply_status(unit: Dictionary, status_id: String, stacks_to_add: int = 1, duration_override: int = -1, source_atk: float = 0.0, shield_amount: int = 0) -> Dictionary:
	var def: Dictionary = statuses_by_id.get(status_id, {})
	if def.is_empty():
		return {"applied": false, "status_id": status_id}

	var active: Dictionary = ensure_container(unit)
	var actual_id: String = status_id
	var upgraded_to_freeze: bool = false

	# 潮濕狀態下再受水系 wet 異常，升級為冰凍
	if status_id == "wet" and active.has("wet"):
		var wet_effects: Dictionary = def.get("effects", {})
		if bool(wet_effects.get("upgrades_to_freeze_on_water_hit", false)) and statuses_by_id.has("freeze"):
			active.erase("wet")
			actual_id = "freeze"
			def = statuses_by_id["freeze"]
			upgraded_to_freeze = true

	var duration: int = duration_override if duration_override > 0 else int(def.get("default_duration", 2))
	var stackable: bool = bool(def.get("stackable", false))
	var max_stacks: int = int(def.get("max_stacks", 1))

	if active.has(actual_id):
		var cur: Dictionary = active[actual_id]
		if stackable:
			cur["stacks"] = min(max_stacks, int(cur.get("stacks", 1)) + max(1, stacks_to_add))
		cur["duration"] = max(int(cur.get("duration", 0)), duration)
		if source_atk > 0.0:
			cur["source_atk"] = max(float(cur.get("source_atk", 0.0)), source_atk)
		if actual_id == "shield" and shield_amount > 0:
			cur["shield_hp"] = int(cur.get("shield_hp", 0)) + shield_amount
		active[actual_id] = cur
	else:
		var entry: Dictionary = {
			"stacks": min(max_stacks, max(1, stacks_to_add)) if stackable else 1,
			"duration": duration,
			"source_atk": source_atk
		}
		if actual_id == "shield":
			entry["shield_hp"] = max(0, shield_amount)
		active[actual_id] = entry

	if actual_id == "shield" and shield_amount > 0:
		unit["shield"] = int(unit.get("shield", 0)) + shield_amount

	return {
		"applied": true,
		"status_id": actual_id,
		"upgraded_to_freeze": upgraded_to_freeze,
		"stacks": int(active[actual_id].get("stacks", 1)),
		"duration": int(active[actual_id].get("duration", duration))
	}


func has_status(unit: Dictionary, status_id: String) -> bool:
	var active: Dictionary = ensure_container(unit)
	return active.has(status_id)


func get_armor_break_ratio(unit: Dictionary) -> float:
	var active: Dictionary = ensure_container(unit)
	if not active.has("armor_break"):
		return 0.0
	var def: Dictionary = statuses_by_id.get("armor_break", {})
	return float(def.get("effects", {}).get("defense_reduction_ratio", 0.3))


func get_attack_multiplier(unit: Dictionary) -> float:
	var active: Dictionary = ensure_container(unit)
	if not active.has("weaken"):
		return 1.0
	var def: Dictionary = statuses_by_id.get("weaken", {})
	return float(def.get("effects", {}).get("attack_multiplier", 0.8))


func get_speed_multiplier(unit: Dictionary) -> float:
	var active: Dictionary = ensure_container(unit)
	if not active.has("wet"):
		return 1.0
	var def: Dictionary = statuses_by_id.get("wet", {})
	return float(def.get("effects", {}).get("speed_multiplier", 0.8))


func get_shatter_multiplier(unit: Dictionary) -> float:
	var active: Dictionary = ensure_container(unit)
	if not active.has("freeze"):
		return 1.0
	var def: Dictionary = statuses_by_id.get("freeze", {})
	return float(def.get("effects", {}).get("shatter_bonus_multiplier", 1.25))


## 回合開始時結算（目前主要處理冰凍跳過回合與持續時間）。
func tick_turn_start(unit: Dictionary) -> Dictionary:
	var active: Dictionary = ensure_container(unit)
	var skip_turn: bool = false
	var expired: Array[String] = []

	for status_id: String in active.keys().duplicate():
		var def: Dictionary = statuses_by_id.get(status_id, {})
		if str(def.get("tick_timing", "turn_end")) != "turn_start":
			continue
		var effects: Dictionary = def.get("effects", {})
		if bool(effects.get("skip_turn", false)):
			skip_turn = true
		var cur: Dictionary = active[status_id]
		cur["duration"] = int(cur.get("duration", 1)) - 1
		if int(cur["duration"]) <= 0:
			active.erase(status_id)
			expired.append(status_id)
		else:
			active[status_id] = cur

	return {"skip_turn": skip_turn, "expired": expired}


## 回合結束時結算（燃燒／中毒持續傷害與剩餘回合遞減）。
func tick_turn_end(unit: Dictionary) -> Dictionary:
	var active: Dictionary = ensure_container(unit)
	var total_dot_damage: int = 0
	var events: Array[Dictionary] = []
	var expired: Array[String] = []

	for status_id: String in active.keys().duplicate():
		var def: Dictionary = statuses_by_id.get(status_id, {})
		if str(def.get("tick_timing", "turn_end")) != "turn_end":
			continue

		var cur: Dictionary = active[status_id]
		var stacks: int = int(cur.get("stacks", 1))
		var effects: Dictionary = def.get("effects", {})
		var dmg: int = 0

		if effects.has("dot_flat_per_stack") or effects.has("dot_atk_ratio_per_stack"):
			var flat_part: float = float(effects.get("dot_flat_per_stack", 0.0))
			var atk_part: float = float(effects.get("dot_atk_ratio_per_stack", 0.0)) * float(cur.get("source_atk", 0.0))
			dmg += int(round((flat_part + atk_part) * float(stacks)))

		if effects.has("dot_max_hp_ratio_per_stack"):
			var max_hp: float = float(unit.get("max_hp", 100))
			dmg += max(1, int(round(max_hp * float(effects.get("dot_max_hp_ratio_per_stack", 0.0)) * float(stacks))))

		if dmg > 0:
			total_dot_damage += dmg
			events.append({"status_id": status_id, "damage": dmg, "stacks": stacks})

		cur["duration"] = int(cur.get("duration", 1)) - 1
		if int(cur["duration"]) <= 0:
			active.erase(status_id)
			expired.append(status_id)
			if status_id == "shield":
				unit["shield"] = 0
		else:
			active[status_id] = cur

	if total_dot_damage > 0:
		apply_damage_with_shield(unit, total_dot_damage)

	return {
		"total_dot_damage": total_dot_damage,
		"events": events,
		"expired": expired
	}


## 先扣抵護盾再扣真實 HP。
func apply_damage_with_shield(unit: Dictionary, raw_damage: int) -> Dictionary:
	var dmg: int = max(0, raw_damage)
	var shield: int = max(0, int(unit.get("shield", 0)))
	var absorbed: int = min(shield, dmg)
	var hp_damage: int = dmg - absorbed
	unit["shield"] = shield - absorbed
	unit["hp"] = max(0, int(unit.get("hp", 0)) - hp_damage)
	if int(unit["shield"]) <= 0:
		var active: Dictionary = ensure_container(unit)
		if active.has("shield"):
			active.erase("shield")
	return {"absorbed": absorbed, "hp_damage": hp_damage, "remaining_hp": int(unit["hp"]), "remaining_shield": int(unit["shield"])}
