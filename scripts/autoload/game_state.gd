extends Node
## 管理執行期狀態：玩家資料、家園環境權重、固定主塔快照與隨機秘境風險撤離背包。

signal state_changed

const SAVE_SCHEMA_VERSION: int = 1

var active_scene: String = "homeland"
var is_in_combat: bool = false

var player: Dictionary = {}
var homeland: Dictionary = {}
var tower: Dictionary = {}
var realm: Dictionary = {}


func _ready() -> void:
	reset_new_game()


func reset_new_game() -> void:
	active_scene = "homeland"
	is_in_combat = false

	player = {
		"level": 1,
		"exp": 0,
		"hp": 120,
		"max_hp": 120,
		"mp": 50,
		"max_mp": 50,
		"stats": {
			"atk": 18,
			"def": 6,
			"speed": 10
		},
		"equipment": {
			"weapon": {"item_id": "starter_sword", "name_zh": "鐵製短劍", "rarity": "common", "affixes": []},
			"armor": {"item_id": "starter_armor", "name_zh": "旅人皮甲", "rarity": "common", "affixes": []},
			"accessory_1": null,
			"accessory_2": null
		},
		"inventory_equipment": [],
		"materials": {
			"gold": 100,
			"wood_log": 10,
			"stone_chunk": 10,
			"wood_shard": 2,
			"water_shard": 2,
			"fire_shard": 2,
			"earth_shard": 2
		},
		"consumables": {
			"hp_potion_small": 3,
			"mp_potion_small": 2
		},
		"keys": {
			"key_gold": 1
		},
		"unlocked_skills": [],
		"allocated_talents": []
	}

	homeland = {
		"grid_size": [16, 16],
		"placed_objects": [],
		"computed_env_weights": {}
	}
	recompute_env_weights()

	tower = {
		"current_floor": 1,
		"theme_start_floor": 1,
		"player_cell": [0, 0],
		"unlocked_max_floor": 1,
		"floor_deltas": {}
	}

	realm = {
		"active": false,
		"seed": 0,
		"env_snapshot": {},
		"floor_index": 1,
		"player_cell": [0, 0],
		"floor_state": {},
		"pending_loot": {
			"materials": {},
			"equipment": []
		}
	}

	state_changed.emit()


## 統計家園所有環境設施的屬性權重（不加成主角，僅強化隨機秘境怪物）。
func recompute_env_weights() -> Dictionary:
	var weights: Dictionary = {}
	for element_id: String in DataDB.get_element_ids(true):
		weights[element_id] = 0

	var placed: Array = homeland.get("placed_objects", [])
	for obj_variant: Variant in placed:
		if typeof(obj_variant) != TYPE_DICTIONARY:
			continue
		var obj: Dictionary = obj_variant
		var building_def: Dictionary = DataDB.get_building(str(obj.get("building_id", "")))
		var env_weights: Dictionary = building_def.get("env_weights", {})
		for element_id: String in env_weights.keys():
			weights[element_id] = int(weights.get(element_id, 0)) + int(env_weights[element_id])

	homeland["computed_env_weights"] = weights
	return weights


func place_homeland_object(building_id: String, cell: Vector2i) -> bool:
	var building_def: Dictionary = DataDB.get_building(building_id)
	if building_def.is_empty():
		return false

	var placed: Array = homeland.get("placed_objects", [])
	placed.append({
		"instance_id": "%s_%d" % [building_id, Time.get_ticks_usec()],
		"building_id": building_id,
		"cell": [cell.x, cell.y]
	})
	homeland["placed_objects"] = placed
	recompute_env_weights()
	state_changed.emit()
	return true


func remove_last_building_of_type(building_id: String) -> bool:
	var placed: Array = homeland.get("placed_objects", [])
	for i in range(placed.size() - 1, -1, -1):
		var obj: Dictionary = placed[i]
		if str(obj.get("building_id", "")) == building_id:
			placed.remove_at(i)
			homeland["placed_objects"] = placed
			recompute_env_weights()
			state_changed.emit()
			return true
	return false


func count_homeland_building(building_id: String) -> int:
	var count: int = 0
	for obj_variant: Variant in homeland.get("placed_objects", []):
		var obj: Dictionary = obj_variant
		if str(obj.get("building_id", "")) == building_id:
			count += 1
	return count


## 主塔規則：僅非戰鬥狀態允許免費切換回家園並保留進度。
func can_switch_to_home() -> bool:
	if active_scene == "tower":
		var tower_rules: Dictionary = DataDB.combat_balance.get("tower_rules", {})
		if not is_in_combat:
			return bool(tower_rules.get("allow_home_switch_out_of_combat", true))
		return false
	if active_scene == "realm":
		return bool(DataDB.realm_rules.get("allow_mid_run_home_visit", false))
	return true


func set_tower_floor(floor_number: int) -> void:
	var clamped_floor: int = max(1, floor_number)
	var theme: Dictionary = DataDB.get_theme_for_floor(clamped_floor)
	tower["current_floor"] = clamped_floor
	tower["theme_start_floor"] = int(theme.get("start_floor", 1))
	tower["unlocked_max_floor"] = max(int(tower.get("unlocked_max_floor", 1)), clamped_floor)
	state_changed.emit()


## 主塔死亡：退回當前主題區第一層，恢復基礎血量與結束戰鬥旗標。
func handle_tower_death() -> int:
	is_in_combat = false
	var current_floor: int = int(tower.get("current_floor", 1))
	var theme: Dictionary = DataDB.get_theme_for_floor(current_floor)
	var respawn_floor: int = int(theme.get("start_floor", 1))
	tower["current_floor"] = respawn_floor
	tower["theme_start_floor"] = respawn_floor
	tower["player_cell"] = [0, 0]
	player["hp"] = int(player.get("max_hp", 120))
	state_changed.emit()
	return respawn_floor


## 進入隨機秘境時鎖定當下家園環境快照與臨時戰利品背包。
func start_realm_run(custom_seed: int = 0) -> void:
	recompute_env_weights()
	is_in_combat = false
	var run_seed: int = custom_seed if custom_seed != 0 else int(Time.get_unix_time_from_system())
	realm = {
		"active": true,
		"seed": run_seed,
		"env_snapshot": (homeland.get("computed_env_weights", {}) as Dictionary).duplicate(true),
		"floor_index": 1,
		"player_cell": [0, 0],
		"floor_state": {},
		"pending_loot": {
			"materials": {},
			"equipment": []
		}
	}
	state_changed.emit()


func add_realm_pending_material(item_id: String, amount: int) -> void:
	if amount <= 0:
		return
	var pending: Dictionary = realm.get("pending_loot", {"materials": {}, "equipment": []})
	var mats: Dictionary = pending.get("materials", {})
	mats[item_id] = int(mats.get(item_id, 0)) + amount
	pending["materials"] = mats
	realm["pending_loot"] = pending
	state_changed.emit()


func add_realm_pending_equipment(equipment_entry: Dictionary) -> void:
	var pending: Dictionary = realm.get("pending_loot", {"materials": {}, "equipment": []})
	var equip_list: Array = pending.get("equipment", [])
	equip_list.append(equipment_entry)
	pending["equipment"] = equip_list
	realm["pending_loot"] = pending
	state_changed.emit()


## 結算隨機秘境出口：clear (100%/100%) / retreat (70%/100%) / death (20%/0%)。
func settle_realm_exit(exit_type: String) -> Dictionary:
	var retention_table: Dictionary = DataDB.realm_rules.get("exit_retention", {})
	var rule: Dictionary = retention_table.get(exit_type, {"materials": 0.0, "new_equipment": 0.0})
	var mat_ratio: float = float(rule.get("materials", 0.0))
	var equip_ratio: float = float(rule.get("new_equipment", 0.0))

	var pending: Dictionary = realm.get("pending_loot", {"materials": {}, "equipment": []})
	var pending_mats: Dictionary = pending.get("materials", {})
	var pending_equip: Array = pending.get("equipment", [])

	var kept_materials: Dictionary = {}
	var player_mats: Dictionary = player.get("materials", {})
	for item_id: String in pending_mats.keys():
		var raw_amount: int = int(pending_mats[item_id])
		var kept_amount: int = int(floor(float(raw_amount) * mat_ratio))
		if kept_amount > 0:
			kept_materials[item_id] = kept_amount
			player_mats[item_id] = int(player_mats.get(item_id, 0)) + kept_amount
	player["materials"] = player_mats

	var kept_equipment_count: int = 0
	if equip_ratio >= 1.0:
		var inv_equip: Array = player.get("inventory_equipment", [])
		for eq_variant: Variant in pending_equip:
			inv_equip.append(eq_variant)
			kept_equipment_count += 1
		player["inventory_equipment"] = inv_equip
	elif equip_ratio > 0.0:
		kept_equipment_count = int(floor(float(pending_equip.size()) * equip_ratio))
		var inv_equip_partial: Array = player.get("inventory_equipment", [])
		for i in range(kept_equipment_count):
			inv_equip_partial.append(pending_equip[i])
		player["inventory_equipment"] = inv_equip_partial

	var lost_equipment_count: int = pending_equip.size() - kept_equipment_count

	is_in_combat = false
	if exit_type == "death":
		player["hp"] = int(player.get("max_hp", 120))

	realm["active"] = false
	realm["pending_loot"] = {"materials": {}, "equipment": []}
	realm["floor_state"] = {}
	state_changed.emit()

	return {
		"exit_type": exit_type,
		"material_ratio": mat_ratio,
		"kept_materials": kept_materials,
		"kept_equipment_count": kept_equipment_count,
		"lost_equipment_count": lost_equipment_count
	}


func to_save_dict() -> Dictionary:
	recompute_env_weights()
	return {
		"schema_version": SAVE_SCHEMA_VERSION,
		"active_scene": active_scene,
		"is_in_combat": is_in_combat,
		"player": player.duplicate(true),
		"homeland": homeland.duplicate(true),
		"tower": tower.duplicate(true),
		"realm": realm.duplicate(true)
	}


func from_save_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	active_scene = str(data.get("active_scene", "homeland"))
	is_in_combat = bool(data.get("is_in_combat", false))
	if data.has("player") and typeof(data["player"]) == TYPE_DICTIONARY:
		player = (data["player"] as Dictionary).duplicate(true)
	if data.has("homeland") and typeof(data["homeland"]) == TYPE_DICTIONARY:
		homeland = (data["homeland"] as Dictionary).duplicate(true)
	if data.has("tower") and typeof(data["tower"]) == TYPE_DICTIONARY:
		tower = (data["tower"] as Dictionary).duplicate(true)
	if data.has("realm") and typeof(data["realm"]) == TYPE_DICTIONARY:
		realm = (data["realm"] as Dictionary).duplicate(true)
	recompute_env_weights()
	state_changed.emit()
