extends Node
## 管理執行期狀態：玩家資料、家園環境權重、固定主塔快照與隨機秘境風險撤離背包。

signal state_changed

const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const TalentCalcRef = preload("res://scripts/core/talent_calc.gd")
const SAVE_SCHEMA_VERSION: int = 1

var active_scene: String = "homeland"
var is_in_combat: bool = false
var pending_combat: Dictionary = {}

var player: Dictionary = {}
var homeland: Dictionary = {}
var tower: Dictionary = {}
var realm: Dictionary = {}


func _ready() -> void:
	reset_new_game()


func reset_new_game() -> void:
	active_scene = "homeland"
	is_in_combat = false
	pending_combat = {}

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
		"unlocked_skills": ["ember_slash", "frost_wave", "thorn_dart", "stone_guard"],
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


## ─── 資源／消耗品／鑰匙輔助 ───

func add_material(item_id: String, amount: int) -> void:
	if amount == 0:
		return
	var mats: Dictionary = player.get("materials", {})
	mats[item_id] = max(0, int(mats.get(item_id, 0)) + amount)
	player["materials"] = mats
	state_changed.emit()


func add_consumable(item_id: String, amount: int) -> void:
	var cons: Dictionary = player.get("consumables", {})
	cons[item_id] = max(0, int(cons.get(item_id, 0)) + amount)
	player["consumables"] = cons
	state_changed.emit()


func spend_consumable(item_id: String, amount: int = 1) -> bool:
	var cons: Dictionary = player.get("consumables", {})
	if int(cons.get(item_id, 0)) < amount:
		return false
	cons[item_id] = int(cons.get(item_id, 0)) - amount
	player["consumables"] = cons
	state_changed.emit()
	return true


func add_key(key_id: String, amount: int = 1) -> void:
	var keys: Dictionary = player.get("keys", {})
	keys[key_id] = max(0, int(keys.get(key_id, 0)) + amount)
	player["keys"] = keys
	state_changed.emit()


func spend_key(key_id: String, amount: int = 1) -> bool:
	var keys: Dictionary = player.get("keys", {})
	if int(keys.get(key_id, 0)) < amount:
		return false
	keys[key_id] = int(keys.get(key_id, 0)) - amount
	player["keys"] = keys
	state_changed.emit()
	return true


## ─── 家園網格佔格檢查與操作 ───

func get_homeland_object_at(cell: Vector2i) -> Dictionary:
	var placed: Array = homeland.get("placed_objects", [])
	for obj_variant: Variant in placed:
		if typeof(obj_variant) != TYPE_DICTIONARY:
			continue
		var obj: Dictionary = obj_variant
		var c_arr: Array = obj.get("cell", [0, 0])
		var origin := Vector2i(int(c_arr[0]), int(c_arr[1]))
		var b_def: Dictionary = DataDB.get_building(str(obj.get("building_id", "")))
		var fp: Array = b_def.get("footprint", [1, 1])
		var fw: int = int(fp[0])
		var fh: int = int(fp[1])
		if cell.x >= origin.x and cell.x < origin.x + fw and cell.y >= origin.y and cell.y < origin.y + fh:
			return obj
	return {}


func can_place_homeland_object(building_id: String, origin: Vector2i) -> bool:
	var b_def: Dictionary = DataDB.get_building(building_id)
	if b_def.is_empty():
		return false
	var gs: Array = homeland.get("grid_size", [16, 16])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var fp: Array = b_def.get("footprint", [1, 1])
	var fw: int = int(fp[0])
	var fh: int = int(fp[1])
	for dy in range(fh):
		for dx in range(fw):
			var c := Vector2i(origin.x + dx, origin.y + dy)
			if not IsoGridRef.is_in_bounds(c, grid_size):
				return false
			if not get_homeland_object_at(c).is_empty():
				return false
	return true


func remove_homeland_object_at(cell: Vector2i) -> bool:
	var target: Dictionary = get_homeland_object_at(cell)
	if target.is_empty():
		return false
	var target_id: String = str(target.get("instance_id", ""))
	var placed: Array = homeland.get("placed_objects", [])
	for i in range(placed.size()):
		var obj: Dictionary = placed[i]
		if str(obj.get("instance_id", "")) == target_id:
			placed.remove_at(i)
			homeland["placed_objects"] = placed
			recompute_env_weights()
			state_changed.emit()
			return true
	return false


## ─── 主塔樓層狀態差異（已開門／已拿道具／已擊殺怪） ───

func get_floor_delta(floor_number: int) -> Dictionary:
	var deltas: Dictionary = tower.get("floor_deltas", {})
	var key := str(floor_number)
	if not deltas.has(key):
		deltas[key] = {
			"opened_doors": [],
			"collected_pickups": [],
			"defeated_enemies": []
		}
		tower["floor_deltas"] = deltas
	return deltas[key] as Dictionary


func mark_tower_flag(floor_number: int, list_key: String, entry_id: String) -> void:
	var d: Dictionary = get_floor_delta(floor_number)
	var arr: Array = d.get(list_key, [])
	if not arr.has(entry_id):
		arr.append(entry_id)
		d[list_key] = arr
		state_changed.emit()


## 建構可傳入 CombatEngine 的玩家戰鬥單位（含裝備基礎＋隨機詞綴＋天賦加成，絕不含家園環境權重）。
func build_player_combat_unit() -> Dictionary:
	var base_stats: Dictionary = player.get("stats", {})
	var atk_total: int = int(base_stats.get("atk", 18))
	var def_total: int = int(base_stats.get("def", 6))
	var max_hp_total: int = int(player.get("max_hp", 120))
	var max_mp_total: int = int(player.get("max_mp", 50))
	var spd_total: int = int(base_stats.get("speed", 10))
	var crit_bonus: float = 0.0
	var dmg_bonus: float = 0.0
	var dmg_reduction: float = 0.0
	var resistances: Dictionary = {"wood": 0.0, "water": 0.0, "fire": 0.0, "earth": 0.0}

	var equip: Dictionary = player.get("equipment", {})
	for slot_key: Variant in equip.keys():
		var eq_var: Variant = equip[slot_key]
		if typeof(eq_var) != TYPE_DICTIONARY:
			continue
		var eq: Dictionary = eq_var
		var item_def: Dictionary = DataDB.get_item(str(eq.get("item_id", "")))
		var b_stats: Dictionary = item_def.get("base_stats", {})
		atk_total += int(b_stats.get("atk", 0))
		def_total += int(b_stats.get("def", 0))
		max_hp_total += int(b_stats.get("max_hp", 0))
		spd_total += int(b_stats.get("speed", 0))
		for af_var: Variant in eq.get("affixes", []):
			if typeof(af_var) != TYPE_DICTIONARY:
				continue
			var af: Dictionary = af_var
			var stat_key: String = str(af.get("stat", ""))
			var val: float = float(af.get("value", 0.0))
			match stat_key:
				"atk": atk_total += int(val)
				"def": def_total += int(val)
				"max_hp": max_hp_total += int(val)
				"max_mp": max_mp_total += int(val)
				"speed": spd_total += int(val)
				"crit_chance_bonus": crit_bonus += val
				"damage_bonus_ratio": dmg_bonus += val
				"damage_reduction_ratio": dmg_reduction += val
				"res_wood": resistances["wood"] = float(resistances["wood"]) + val
				"res_water": resistances["water"] = float(resistances["water"]) + val
				"res_fire": resistances["fire"] = float(resistances["fire"]) + val
				"res_earth": resistances["earth"] = float(resistances["earth"]) + val

	# 彙總類 PoE 天賦樹加成
	var talent_calc := TalentCalcRef.new(DataDB.talent_tree_data)
	var t_bonus: Dictionary = talent_calc.compute_bonuses(player.get("allocated_talents", []))
	atk_total += int(t_bonus.get("atk", 0))
	def_total += int(t_bonus.get("def", 0))
	max_hp_total += int(t_bonus.get("max_hp", 0))
	max_mp_total += int(t_bonus.get("max_mp", 0))
	spd_total += int(t_bonus.get("speed", 0))
	crit_bonus += float(t_bonus.get("crit_chance_bonus", 0.0))
	dmg_bonus += float(t_bonus.get("damage_bonus_ratio", 0.0))
	dmg_reduction += float(t_bonus.get("damage_reduction_ratio", 0.0))
	for elem_id: String in ["wood", "water", "fire", "earth"]:
		resistances[elem_id] = float(resistances[elem_id]) + float(t_bonus.get("res_%s" % elem_id, 0.0))

	return {
		"name_zh": "勇者",
		"hp": min(max_hp_total, int(player.get("hp", max_hp_total))),
		"max_hp": max_hp_total,
		"mp": min(max_mp_total, int(player.get("mp", max_mp_total))),
		"max_mp": max_mp_total,
		"atk": max(1, atk_total),
		"def": max(0, def_total),
		"speed": max(1, spd_total),
		"crit_chance_bonus": crit_bonus,
		"damage_bonus_ratio": dmg_bonus,
		"damage_reduction_ratio": dmg_reduction,
		"element": "physical",
		"attack_element": "physical",
		"resistances": resistances,
		"statuses": {},
		"cooldowns": {},
		"shield": 0,
		"is_guarding": false
	}


func sync_player_after_combat(unit: Dictionary) -> void:
	player["hp"] = clampi(int(unit.get("hp", 1)), 0, int(unit.get("max_hp", player.get("max_hp", 120))))
	player["mp"] = clampi(int(unit.get("mp", 0)), 0, int(unit.get("max_mp", player.get("max_mp", 50))))
	state_changed.emit()


## ─── 鐵匠鋪／煉金屋／商店與天賦操作 ───

func has_materials(cost: Dictionary) -> bool:
	var mats: Dictionary = player.get("materials", {})
	for item_id: String in cost.keys():
		if int(mats.get(item_id, 0)) < int(cost[item_id]):
			return false
	return true


func spend_materials(cost: Dictionary) -> bool:
	if not has_materials(cost):
		return false
	var mats: Dictionary = player.get("materials", {})
	for item_id: String in cost.keys():
		mats[item_id] = int(mats.get(item_id, 0)) - int(cost[item_id])
	player["materials"] = mats
	state_changed.emit()
	return true


## 非戰鬥狀態才允許切換裝備（Q6 規則）。
func equip_from_inventory(inv_index: int) -> bool:
	if is_in_combat:
		return false
	var inv: Array = player.get("inventory_equipment", [])
	if inv_index < 0 or inv_index >= inv.size():
		return false
	var candidate: Dictionary = inv[inv_index]
	var slot_type: String = str(candidate.get("slot", DataDB.get_item(str(candidate.get("item_id", ""))).get("slot", "weapon")))
	var equip: Dictionary = player.get("equipment", {})
	var target_slot: String = slot_type
	if slot_type == "accessory":
		target_slot = "accessory_1" if equip.get("accessory_1", null) == null else "accessory_2"

	var previous: Variant = equip.get(target_slot, null)
	equip[target_slot] = candidate
	inv.remove_at(inv_index)
	if typeof(previous) == TYPE_DICTIONARY:
		inv.append(previous)
	player["equipment"] = equip
	player["inventory_equipment"] = inv
	state_changed.emit()
	return true


func allocate_talent(node_id: String) -> bool:
	var tc := TalentCalcRef.new(DataDB.talent_tree_data)
	var allocated: Array = player.get("allocated_talents", [])
	var lvl: int = int(player.get("level", 1))
	if not tc.can_allocate(node_id, allocated, lvl):
		return false
	allocated.append(node_id)
	player["allocated_talents"] = allocated
	state_changed.emit()
	return true


func reset_talents() -> void:
	player["allocated_talents"] = []
	state_changed.emit()
