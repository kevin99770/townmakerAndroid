extends Node
## 管理執行期狀態：玩家資料、家園環境權重、固定主塔快照與隨機秘境風險撤離背包。

signal state_changed

const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const TalentCalcRef = preload("res://scripts/core/talent_calc.gd")
const SlotMachineRef = preload("res://scripts/core/slot_machine.gd")
const LootGeneratorRef = preload("res://scripts/core/loot_generator.gd")
const CraftCardSystemRef = preload("res://scripts/core/craft_card_system.gd")
const EnemyScalerRef = preload("res://scripts/core/enemy_scaler.gd")
const AchievementSystemRef = preload("res://scripts/core/achievement_system.gd")
const TutorialGuideRef = preload("res://scripts/core/tutorial_guide.gd")
const RealmBoonSystemRef = preload("res://scripts/core/realm_boon_system.gd")
const BountySystemRef = preload("res://scripts/core/bounty_system.gd")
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
		"attributes": {
			"str": 10,
			"agi": 10,
			"int": 10,
			"vit": 10
		},
		"unspent_stat_points": 0,
		"stats": {
			"atk": 18,
			"def": 6,
			"speed": 10
		},
		"equipment": {
			"weapon": {"uid": "starter_weapon_0", "item_id": "starter_sword", "name_zh": "鐵製短劍", "rarity": "common", "affixes": []},
			"armor": {"uid": "starter_armor_0", "item_id": "starter_armor", "name_zh": "旅人皮甲", "rarity": "common", "affixes": []},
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
		"skill_levels": {},
		"allocated_talents": [],
		"build_presets": [],
		"runes": {},
		"craft_cards": {},
		"relics": [],
		"residents": _get_starter_resident_ids(),
		"homeland_tutorial_done": false,
		"tutorial_progress": {
			"claimed_ids": [],
			"visited_forge": false,
			"hidden": false
		},
		"gacha": {
			"total_spins": 0,
			"spins_since_rare": 0,
			"spins_since_legendary": 0,
			"last_results": []
		},
		"gems": 0,
		"cosmetics": {
			"owned": ["aura_none", "trail_none", "theme_morning", "slot_carnival"],
			"equipped": {
				"hero_aura": "aura_none",
				"hero_trail": "trail_none",
				"homeland_theme": "theme_morning",
				"slot_skin": "slot_carnival"
			},
			"claimed_prosperity_milestones": [],
			"first_boss_gem_claims": []
		},
		"settings": {
			"combat_speed": 1
		},
		"stats_log": {
			"total_kills": 0,
			"realm_events_resolved": 0,
			"forge_actions": 0,
			"quick_sweeps": 0,
			"reactions_triggered": 0,
			"barriers_broken": 0,
			"charges_interrupted": 0,
			"boons_picked": 0,
			"bounties_completed": 0
		},
		"bounties": BountySystemRef.make_default_state(),
		"claimed_achievements": [],
		"bestiary_kills": {},
		"realm_records": {
			"total_runs": 0,
			"clears": 0,
			"retreats": 0,
			"deaths": 0,
			"best_floor": 0,
			"most_kills_in_run": 0,
			"most_gold_bosses_in_run": 0,
			"recent_runs": []
		}
	}

	homeland = {
		"grid_size": [16, 16],
		"placed_objects": [],
		"roads": [],
		"computed_env_weights": {},
		"env_presets": [],
		"expedition": {}
	}
	recompute_env_weights()

	tower = {
		"current_floor": 1,
		"theme_start_floor": 1,
		"player_cell": [0, 0],
		"unlocked_max_floor": 1,
		"floor_deltas": {},
		"difficulty": "normal",
		"nightmare_unlocked": false,
		"nightmare_unlocked_max_floor": 1,
		"nightmare_floor_deltas": {}
	}

	realm = {
		"active": false,
		"seed": 0,
		"env_snapshot": {},
		"floor_index": 1,
		"player_cell": [0, 0],
		"floor_state": {},
		"active_boons": [],
		"pending_boon_choices": [],
		"boon_rerolls_left": 1,
		"checkpoint_boon_offered": false,
		"pending_loot": {
			"materials": {},
			"equipment": [],
			"cards": {}
		}
	}

	ensure_bounty_board()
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


func place_homeland_object(building_id: String, cell: Vector2i, flip_h: bool = false) -> bool:
	var building_def: Dictionary = DataDB.get_building(building_id)
	if building_def.is_empty():
		return false

	var placed: Array = homeland.get("placed_objects", [])
	placed.append({
		"instance_id": "%s_%d" % [building_id, Time.get_ticks_usec()],
		"building_id": building_id,
		"cell": [cell.x, cell.y],
		"flip_h": flip_h
	})
	homeland["placed_objects"] = placed
	recompute_env_weights()
	state_changed.emit()
	return true


func toggle_homeland_object_flip(instance_id: String) -> bool:
	var placed: Array = homeland.get("placed_objects", [])
	for i in range(placed.size()):
		var obj: Dictionary = placed[i]
		if str(obj.get("instance_id", "")) == instance_id:
			obj["flip_h"] = not bool(obj.get("flip_h", false))
			placed[i] = obj
			homeland["placed_objects"] = placed
			state_changed.emit()
			return true
	return false


func toggle_homeland_object_flip_at(cell: Vector2i) -> Dictionary:
	var target: Dictionary = get_homeland_object_at(cell)
	if target.is_empty():
		return {"ok": false}
	var inst_id: String = str(target.get("instance_id", ""))
	if inst_id.is_empty() or not toggle_homeland_object_flip(inst_id):
		return {"ok": false}
	var updated: Dictionary = get_homeland_object_at(cell)
	return {
		"ok": true,
		"instance_id": inst_id,
		"building_id": str(updated.get("building_id", "")),
		"flip_h": bool(updated.get("flip_h", false))
	}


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


func is_tower_nightmare_unlocked() -> bool:
	return bool(tower.get("nightmare_unlocked", false))


func is_tower_nightmare() -> bool:
	return str(tower.get("difficulty", "normal")) == "nightmare" and is_tower_nightmare_unlocked()


func unlock_tower_nightmare() -> bool:
	if bool(tower.get("nightmare_unlocked", false)):
		return false
	tower["nightmare_unlocked"] = true
	if int(tower.get("nightmare_unlocked_max_floor", 0)) < 1:
		tower["nightmare_unlocked_max_floor"] = 1
	if not tower.has("nightmare_floor_deltas") or typeof(tower["nightmare_floor_deltas"]) != TYPE_DICTIONARY:
		tower["nightmare_floor_deltas"] = {}
	state_changed.emit()
	return true


func get_tower_unlocked_max_floor() -> int:
	if is_tower_nightmare():
		return max(1, int(tower.get("nightmare_unlocked_max_floor", 1)))
	return max(1, int(tower.get("unlocked_max_floor", 1)))


func set_tower_difficulty(diff: String) -> bool:
	if diff not in ["normal", "nightmare"]:
		return false
	if diff == "nightmare" and not is_tower_nightmare_unlocked():
		return false
	if str(tower.get("difficulty", "normal")) == diff:
		return true
	tower["difficulty"] = diff
	var f1: Dictionary = DataDB.get_tower_floor(1)
	var start_c: Array = f1.get("start_cell", [1, 7])
	tower["current_floor"] = 1
	tower["theme_start_floor"] = 1
	tower["player_cell"] = [int(start_c[0]), int(start_c[1])]
	state_changed.emit()
	return true


func reset_nightmare_tower_run() -> bool:
	if not is_tower_nightmare_unlocked():
		return false
	tower["difficulty"] = "nightmare"
	tower["nightmare_floor_deltas"] = {}
	var f1: Dictionary = DataDB.get_tower_floor(1)
	var start_c: Array = f1.get("start_cell", [1, 7])
	tower["current_floor"] = 1
	tower["theme_start_floor"] = 1
	tower["player_cell"] = [int(start_c[0]), int(start_c[1])]
	state_changed.emit()
	return true


func set_tower_floor(floor_number: int, start_cell_override: Array = []) -> void:
	var clamped_floor: int = max(1, floor_number)
	var theme: Dictionary = DataDB.get_theme_for_floor(clamped_floor)
	tower["current_floor"] = clamped_floor
	tower["theme_start_floor"] = int(theme.get("start_floor", 1))
	if is_tower_nightmare():
		tower["nightmare_unlocked_max_floor"] = max(int(tower.get("nightmare_unlocked_max_floor", 1)), clamped_floor)
	else:
		tower["unlocked_max_floor"] = max(int(tower.get("unlocked_max_floor", 1)), clamped_floor)
	if start_cell_override.size() == 2:
		tower["player_cell"] = [int(start_cell_override[0]), int(start_cell_override[1])]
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


## 檢查隨機秘境是否已解鎖（預設需通關固定主塔 20F 擊敗穹岩古王）。
func is_realm_unlocked() -> bool:
	if not bool(DataDB.realm_rules.get("require_tower_clear", true)):
		return true
	return is_tower_nightmare_unlocked()


func get_best_realm_floor() -> int:
	var rec: Dictionary = _ensure_realm_records()
	return max(int(player.get("best_realm_floor", 0)), int(rec.get("best_floor", 0)))


func get_realm_checkpoint_interval() -> int:
	return max(1, int(DataDB.realm_rules.get("checkpoint_interval", 5)))


## 回傳玩家目前可選之隨機秘境起始層（固定含 1F，並依歷史最高層每 5 層解鎖：5、10、15、20…）。
func get_available_realm_start_floors() -> Array[int]:
	var floors: Array[int] = [1]
	var best: int = get_best_realm_floor()
	var step: int = get_realm_checkpoint_interval()
	var cp: int = step
	while cp <= best:
		floors.append(cp)
		cp += step
	return floors


func get_next_realm_checkpoint_floor() -> int:
	var best: int = get_best_realm_floor()
	var step: int = get_realm_checkpoint_interval()
	return (int(floor(float(best) / float(step))) + 1) * step


func sanitize_realm_start_floor(requested_floor: int) -> int:
	var avail: Array[int] = get_available_realm_start_floors()
	if avail.has(requested_floor):
		return requested_floor
	var best_match: int = 1
	for f: int in avail:
		if f <= requested_floor and f > best_match:
			best_match = f
	return best_match


## 進入隨機秘境時鎖定當下家園環境快照、地圖裝置詞條、起始檢查點層數與臨時戰利品背包。
func start_realm_run(custom_seed: int = 0, map_device_mod_ids: Array = [], start_floor: int = 1) -> void:
	recompute_env_weights()
	is_in_combat = false
	var map_dev := preload("res://scripts/core/realm_map_device.gd")
	var safe_mods: Array[String] = map_dev.sanitize_selected_ids(DataDB.realm_rules, map_device_mod_ids)
	var eff: Dictionary = map_dev.aggregate_effects(DataDB.realm_rules, safe_mods)
	var run_seed: int = custom_seed if custom_seed != 0 else int(Time.get_unix_time_from_system())
	var env_snap: Dictionary = (homeland.get("computed_env_weights", {}) as Dictionary).duplicate(true)
	var prev_best_before_run: int = get_best_realm_floor()
	var safe_start_floor: int = sanitize_realm_start_floor(start_floor)
	var mod_names: Array[String] = []
	for mid_s: String in safe_mods:
		var mdef: Dictionary = map_dev.get_modifier_by_id(DataDB.realm_rules, mid_s)
		mod_names.append(str(mdef.get("name_zh", mid_s)))
	var dom_elem: String = ""
	var dom_w: int = 0
	for ek_v: Variant in env_snap.keys():
		var ew: int = int(env_snap[ek_v])
		if ew > dom_w:
			dom_w = ew
			dom_elem = str(ek_v)
	realm = {
		"active": true,
		"seed": run_seed,
		"env_snapshot": env_snap,
		"map_device_mods": Array(safe_mods),
		"map_device_effects": eff,
		"run_buffs": {},
		"active_boons": [],
		"pending_boon_choices": [],
		"boon_rerolls_left": int(DataDB.realm_boons_raw.get("rerolls_per_run", 1)),
		"checkpoint_boon_offered": false,
		"start_floor": safe_start_floor,
		"floor_index": safe_start_floor,
		"player_cell": [0, 0],
		"floor_state": {},
		"run_stats": {
			"start_floor": safe_start_floor,
			"max_floor_reached": safe_start_floor,
			"floors_cleared": 0,
			"kills": 0,
			"elites_slain": 0,
			"gold_bosses_slain": 0,
			"events_resolved": 0,
			"chests_opened": 0,
			"gems_earned": 0,
			"exp_earned": 0,
			"turns_taken": 0,
			"boons_picked": 0,
			"boon_names": [],
			"map_mod_names": Array(mod_names),
			"dominant_env": dom_elem,
			"prev_best_floor": prev_best_before_run
		},
		"pending_loot": {
			"materials": {},
			"equipment": [],
			"cards": {}
		}
	}
	if int(player.get("best_realm_floor", 0)) < safe_start_floor:
		player["best_realm_floor"] = safe_start_floor
	state_changed.emit()


func record_realm_run_stat(key: String, delta: int = 1) -> int:
	if not bool(realm.get("active", false)) or delta == 0:
		return 0
	var rs: Dictionary = realm.get("run_stats", {})
	var nxt: int = max(0, int(rs.get(key, 0)) + delta)
	rs[key] = nxt
	realm["run_stats"] = rs
	return nxt


func advance_realm_next_floor() -> int:
	var next_floor: int = int(realm.get("floor_index", 1)) + 1
	realm["floor_index"] = next_floor
	realm["floor_state"] = {}
	realm["player_cell"] = [0, 0]
	var rs: Dictionary = realm.get("run_stats", {})
	rs["floors_cleared"] = int(rs.get("floors_cleared", 0)) + 1
	rs["max_floor_reached"] = max(int(rs.get("max_floor_reached", 1)), next_floor)
	realm["run_stats"] = rs
	var prev_best: int = int(player.get("best_realm_floor", 0))
	if next_floor > prev_best:
		player["best_realm_floor"] = next_floor
	state_changed.emit()
	return next_floor


func add_realm_pending_material(item_id: String, amount: int) -> void:
	if amount <= 0:
		return
	var pending: Dictionary = realm.get("pending_loot", {"materials": {}, "equipment": [], "cards": {}})
	var mats: Dictionary = pending.get("materials", {})
	mats[item_id] = int(mats.get(item_id, 0)) + amount
	pending["materials"] = mats
	realm["pending_loot"] = pending
	state_changed.emit()


func add_realm_pending_equipment(equipment_entry: Dictionary) -> void:
	var pending: Dictionary = realm.get("pending_loot", {"materials": {}, "equipment": [], "cards": {}})
	var equip_list: Array = pending.get("equipment", [])
	equip_list.append(equipment_entry)
	pending["equipment"] = equip_list
	realm["pending_loot"] = pending
	state_changed.emit()


func add_realm_pending_card(card_id: String, amount: int = 1) -> void:
	if card_id.is_empty() or amount <= 0:
		return
	var pending: Dictionary = realm.get("pending_loot", {"materials": {}, "equipment": [], "cards": {}})
	var cards: Dictionary = pending.get("cards", {})
	cards[card_id] = int(cards.get(card_id, 0)) + amount
	pending["cards"] = cards
	realm["pending_loot"] = pending
	state_changed.emit()


## 結算隨機秘境出口：clear (100%/100%) / retreat (70%/100%) / death (20%/0%)；功能卡比照裝備保留規則並寫入歷史戰績。
func settle_realm_exit(exit_type: String) -> Dictionary:
	var retention_table: Dictionary = DataDB.realm_rules.get("exit_retention", {})
	var rule: Dictionary = retention_table.get(exit_type, {"materials": 0.0, "new_equipment": 0.0})
	var mat_ratio: float = float(rule.get("materials", 0.0))
	var equip_ratio: float = float(rule.get("new_equipment", 0.0))

	var pending: Dictionary = realm.get("pending_loot", {"materials": {}, "equipment": [], "cards": {}})
	var pending_mats: Dictionary = pending.get("materials", {})
	var pending_equip: Array = pending.get("equipment", [])
	var pending_cards: Dictionary = pending.get("cards", {})

	var run_stats: Dictionary = (realm.get("run_stats", {}) as Dictionary).duplicate(true)
	var cur_floor: int = max(1, int(realm.get("floor_index", 1)))
	run_stats["max_floor_reached"] = max(int(run_stats.get("max_floor_reached", cur_floor)), cur_floor)
	if exit_type == "clear":
		run_stats["floors_cleared"] = max(int(run_stats.get("floors_cleared", 0)) + 1, cur_floor)
	var act_boons: Array = realm.get("active_boons", [])
	var boon_names: Array[String] = []
	for ab_id_v: Variant in act_boons:
		var ab_def: Dictionary = DataDB.get_realm_boon(str(ab_id_v))
		boon_names.append(str(ab_def.get("name_zh", str(ab_id_v))))
	run_stats["boons_picked"] = act_boons.size()
	run_stats["boon_names"] = Array(boon_names)
	if exit_type in ["clear", "retreat"] and int(run_stats.get("floors_cleared", 0)) > 0:
		record_bounty_event("realm_floor_cleared", int(run_stats["floors_cleared"]))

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
	var kept_equipment_preview: Array[Dictionary] = []
	if equip_ratio >= 1.0:
		var inv_equip: Array = player.get("inventory_equipment", [])
		for eq_variant: Variant in pending_equip:
			inv_equip.append(eq_variant)
			kept_equipment_count += 1
			if typeof(eq_variant) == TYPE_DICTIONARY and kept_equipment_preview.size() < 8:
				var eq_d: Dictionary = eq_variant
				kept_equipment_preview.append({
					"name_zh": str(eq_d.get("name_zh", "裝備")),
					"rarity": str(eq_d.get("rarity", "common")),
					"item_level": int(eq_d.get("item_level", 1))
				})
		player["inventory_equipment"] = inv_equip
	elif equip_ratio > 0.0:
		kept_equipment_count = int(floor(float(pending_equip.size()) * equip_ratio))
		var inv_equip_partial: Array = player.get("inventory_equipment", [])
		for i in range(kept_equipment_count):
			var eq_v2: Variant = pending_equip[i]
			inv_equip_partial.append(eq_v2)
			if typeof(eq_v2) == TYPE_DICTIONARY and kept_equipment_preview.size() < 8:
				var eq_d2: Dictionary = eq_v2
				kept_equipment_preview.append({
					"name_zh": str(eq_d2.get("name_zh", "裝備")),
					"rarity": str(eq_d2.get("rarity", "common")),
					"item_level": int(eq_d2.get("item_level", 1))
				})
		player["inventory_equipment"] = inv_equip_partial

	var lost_equipment_count: int = pending_equip.size() - kept_equipment_count

	var kept_cards: Dictionary = {}
	var lost_cards_count: int = 0
	var player_cards: Dictionary = player.get("craft_cards", {})
	for cid_var: Variant in pending_cards.keys():
		var cid: String = str(cid_var)
		var raw_c: int = int(pending_cards[cid_var])
		if raw_c <= 0:
			continue
		if equip_ratio >= 1.0:
			kept_cards[cid] = raw_c
			player_cards[cid] = int(player_cards.get(cid, 0)) + raw_c
		else:
			lost_cards_count += raw_c
	player["craft_cards"] = player_cards

	# 寫入永久秘境歷史戰績與個人最佳紀錄
	var rec: Dictionary = _ensure_realm_records()
	var reached_f: int = int(run_stats.get("max_floor_reached", cur_floor))
	var prev_best_f: int = int(run_stats.get("prev_best_floor", int(rec.get("best_floor", 0))))
	var is_new_floor_record: bool = reached_f > prev_best_f and reached_f >= 1
	rec["total_runs"] = int(rec.get("total_runs", 0)) + 1
	if exit_type == "clear":
		rec["clears"] = int(rec.get("clears", 0)) + 1
	elif exit_type == "retreat":
		rec["retreats"] = int(rec.get("retreats", 0)) + 1
	elif exit_type == "death":
		rec["deaths"] = int(rec.get("deaths", 0)) + 1
	rec["best_floor"] = max(int(rec.get("best_floor", 0)), reached_f)
	rec["most_kills_in_run"] = max(int(rec.get("most_kills_in_run", 0)), int(run_stats.get("kills", 0)))
	rec["most_gold_bosses_in_run"] = max(int(rec.get("most_gold_bosses_in_run", 0)), int(run_stats.get("gold_bosses_slain", 0)))
	var recent: Array = (rec.get("recent_runs", []) as Array).duplicate(true)
	recent.push_front({
		"exit_type": exit_type,
		"max_floor": reached_f,
		"kills": int(run_stats.get("kills", 0)),
		"elites": int(run_stats.get("elites_slain", 0)),
		"gold_bosses": int(run_stats.get("gold_bosses_slain", 0)),
		"events": int(run_stats.get("events_resolved", 0)),
		"kept_equip": kept_equipment_count,
		"gems": int(run_stats.get("gems_earned", 0)),
		"mods": (run_stats.get("map_mod_names", []) as Array).duplicate()
	})
	while recent.size() > 5:
		recent.pop_back()
	rec["recent_runs"] = recent
	player["realm_records"] = rec

	is_in_combat = false
	if exit_type == "death":
		player["hp"] = int(player.get("max_hp", 120))

	realm["active"] = false
	realm["map_device_mods"] = []
	realm["map_device_effects"] = {}
	realm["run_buffs"] = {}
	realm["active_boons"] = []
	realm["pending_boon_choices"] = []
	realm["boon_rerolls_left"] = int(DataDB.realm_boons_raw.get("rerolls_per_run", 1))
	realm["checkpoint_boon_offered"] = false
	realm["run_stats"] = {}
	realm["pending_loot"] = {"materials": {}, "equipment": [], "cards": {}}
	realm["floor_state"] = {}
	state_changed.emit()

	return {
		"exit_type": exit_type,
		"material_ratio": mat_ratio,
		"kept_materials": kept_materials,
		"kept_equipment_count": kept_equipment_count,
		"kept_equipment_preview": kept_equipment_preview,
		"lost_equipment_count": lost_equipment_count,
		"kept_cards": kept_cards,
		"lost_cards_count": lost_cards_count,
		"run_stats": run_stats,
		"is_new_floor_record": is_new_floor_record
	}


func _ensure_realm_records() -> Dictionary:
	var rec: Dictionary = player.get("realm_records", {}) if typeof(player.get("realm_records", null)) == TYPE_DICTIONARY else {}
	var defaults := {
		"total_runs": 0,
		"clears": 0,
		"retreats": 0,
		"deaths": 0,
		"best_floor": int(player.get("best_realm_floor", 0)),
		"most_kills_in_run": 0,
		"most_gold_bosses_in_run": 0,
		"recent_runs": []
	}
	for k: String in defaults.keys():
		if not rec.has(k):
			rec[k] = defaults[k]
	if typeof(rec.get("recent_runs", null)) != TYPE_ARRAY:
		rec["recent_runs"] = []
	player["realm_records"] = rec
	return rec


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
	if not player.has("runes") or typeof(player["runes"]) != TYPE_DICTIONARY:
		player["runes"] = {}
	if not player.has("craft_cards") or typeof(player["craft_cards"]) != TYPE_DICTIONARY:
		player["craft_cards"] = {}
	if not player.has("relics") or typeof(player["relics"]) != TYPE_ARRAY:
		player["relics"] = []
	if not player.has("build_presets") or typeof(player["build_presets"]) != TYPE_ARRAY:
		player["build_presets"] = []
	if not player.has("residents") or typeof(player["residents"]) != TYPE_ARRAY or (player["residents"] as Array).is_empty():
		player["residents"] = _get_starter_resident_ids()
	if not player.has("attributes") or typeof(player["attributes"]) != TYPE_DICTIONARY:
		player["attributes"] = {"str": 10, "agi": 10, "int": 10, "vit": 10}
	else:
		var attrs: Dictionary = player["attributes"]
		for ak: String in ["str", "agi", "int", "vit"]:
			if not attrs.has(ak):
				attrs[ak] = 10
		player["attributes"] = attrs
	if not player.has("unspent_stat_points"):
		var lv_cur: int = max(1, int(player.get("level", 1)))
		var pts_per: int = int(DataDB.get_leveling_config().get("stat_points_per_level", 5))
		var invested: int = 0
		for ak2: String in ["str", "agi", "int", "vit"]:
			invested += max(0, int((player["attributes"] as Dictionary).get(ak2, 10)) - 10)
		player["unspent_stat_points"] = max(0, (lv_cur - 1) * pts_per - invested)
	if not player.has("skill_levels") or typeof(player["skill_levels"]) != TYPE_DICTIONARY:
		player["skill_levels"] = {}
	if not player.has("homeland_tutorial_done"):
		player["homeland_tutorial_done"] = false
	if not player.has("gacha") or typeof(player["gacha"]) != TYPE_DICTIONARY:
		player["gacha"] = {"total_spins": 0, "spins_since_rare": 0, "spins_since_legendary": 0, "last_results": []}
	if not player.has("gems"):
		player["gems"] = 0
	if not player.has("cosmetics") or typeof(player["cosmetics"]) != TYPE_DICTIONARY:
		player["cosmetics"] = _make_default_cosmetics_state()
	else:
		var cos_d: Dictionary = player["cosmetics"]
		var def_cos: Dictionary = _make_default_cosmetics_state()
		if not cos_d.has("owned") or typeof(cos_d["owned"]) != TYPE_ARRAY:
			cos_d["owned"] = def_cos["owned"]
		if not cos_d.has("equipped") or typeof(cos_d["equipped"]) != TYPE_DICTIONARY:
			cos_d["equipped"] = def_cos["equipped"]
		else:
			var eq_d: Dictionary = cos_d["equipped"]
			for ck: String in (def_cos["equipped"] as Dictionary).keys():
				if not eq_d.has(ck):
					eq_d[ck] = (def_cos["equipped"] as Dictionary)[ck]
			cos_d["equipped"] = eq_d
		if not cos_d.has("claimed_prosperity_milestones") or typeof(cos_d["claimed_prosperity_milestones"]) != TYPE_ARRAY:
			cos_d["claimed_prosperity_milestones"] = []
		if not cos_d.has("first_boss_gem_claims") or typeof(cos_d["first_boss_gem_claims"]) != TYPE_ARRAY:
			cos_d["first_boss_gem_claims"] = []
		player["cosmetics"] = cos_d
	if not player.has("settings") or typeof(player["settings"]) != TYPE_DICTIONARY:
		player["settings"] = {"combat_speed": 1}
	else:
		var set_d: Dictionary = player["settings"]
		var cs_v: int = int(set_d.get("combat_speed", 1))
		set_d["combat_speed"] = 2 if cs_v >= 2 else 1
		player["settings"] = set_d
	if not player.has("stats_log") or typeof(player["stats_log"]) != TYPE_DICTIONARY:
		player["stats_log"] = {
			"total_kills": 0, "realm_events_resolved": 0, "forge_actions": 0, "quick_sweeps": 0,
			"reactions_triggered": 0, "barriers_broken": 0, "charges_interrupted": 0, "boons_picked": 0, "bounties_completed": 0
		}
	else:
		var sl_d: Dictionary = player["stats_log"]
		for sk_k: String in ["total_kills", "realm_events_resolved", "forge_actions", "quick_sweeps", "reactions_triggered", "barriers_broken", "charges_interrupted", "boons_picked", "bounties_completed"]:
			if not sl_d.has(sk_k):
				sl_d[sk_k] = 0
		player["stats_log"] = sl_d
	if not player.has("bounties") or typeof(player["bounties"]) != TYPE_DICTIONARY:
		player["bounties"] = BountySystemRef.make_default_state()
	if not player.has("claimed_achievements") or typeof(player["claimed_achievements"]) != TYPE_ARRAY:
		player["claimed_achievements"] = []
	if not player.has("bestiary_kills") or typeof(player["bestiary_kills"]) != TYPE_DICTIONARY:
		player["bestiary_kills"] = {}
	_ensure_realm_records()
	_ensure_tutorial_progress()
	if data.has("homeland") and typeof(data["homeland"]) == TYPE_DICTIONARY:
		homeland = (data["homeland"] as Dictionary).duplicate(true)
	if not homeland.has("roads") or typeof(homeland["roads"]) != TYPE_ARRAY:
		homeland["roads"] = []
	if not homeland.has("env_presets") or typeof(homeland["env_presets"]) != TYPE_ARRAY:
		homeland["env_presets"] = []
	if not homeland.has("expedition") or typeof(homeland["expedition"]) != TYPE_DICTIONARY:
		homeland["expedition"] = {}
	if data.has("tower") and typeof(data["tower"]) == TYPE_DICTIONARY:
		tower = (data["tower"] as Dictionary).duplicate(true)
	if not tower.has("difficulty") or str(tower.get("difficulty", "normal")) not in ["normal", "nightmare"]:
		tower["difficulty"] = "normal"
	if not tower.has("nightmare_unlocked"):
		tower["nightmare_unlocked"] = false
	if not tower.has("nightmare_unlocked_max_floor"):
		tower["nightmare_unlocked_max_floor"] = 1
	if not tower.has("nightmare_floor_deltas") or typeof(tower["nightmare_floor_deltas"]) != TYPE_DICTIONARY:
		tower["nightmare_floor_deltas"] = {}
	if not tower.has("floor_deltas") or typeof(tower["floor_deltas"]) != TYPE_DICTIONARY:
		tower["floor_deltas"] = {}
	if not bool(tower["nightmare_unlocked"]) and str(tower["difficulty"]) == "nightmare":
		tower["difficulty"] = "normal"
	if data.has("realm") and typeof(data["realm"]) == TYPE_DICTIONARY:
		realm = (data["realm"] as Dictionary).duplicate(true)
	if not realm.has("map_device_mods") or typeof(realm["map_device_mods"]) != TYPE_ARRAY:
		realm["map_device_mods"] = []
	if not realm.has("map_device_effects") or typeof(realm["map_device_effects"]) != TYPE_DICTIONARY:
		realm["map_device_effects"] = {}
	if not realm.has("run_buffs") or typeof(realm["run_buffs"]) != TYPE_DICTIONARY:
		realm["run_buffs"] = {}
	if not realm.has("active_boons") or typeof(realm["active_boons"]) != TYPE_ARRAY:
		realm["active_boons"] = []
	if not realm.has("pending_boon_choices") or typeof(realm["pending_boon_choices"]) != TYPE_ARRAY:
		realm["pending_boon_choices"] = []
	if not realm.has("boon_rerolls_left"):
		realm["boon_rerolls_left"] = int(DataDB.realm_boons_raw.get("rerolls_per_run", 1))
	if not realm.has("checkpoint_boon_offered"):
		realm["checkpoint_boon_offered"] = false
	if not realm.has("run_stats") or typeof(realm["run_stats"]) != TYPE_DICTIONARY:
		realm["run_stats"] = {}
	if not realm.has("pending_loot") or typeof(realm["pending_loot"]) != TYPE_DICTIONARY:
		realm["pending_loot"] = {"materials": {}, "equipment": [], "cards": {}}
	else:
		var pl_d: Dictionary = realm["pending_loot"]
		if not pl_d.has("cards") or typeof(pl_d["cards"]) != TYPE_DICTIONARY:
			pl_d["cards"] = {}
		realm["pending_loot"] = pl_d
	ensure_bounty_board()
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


func get_homeland_place_block_reason(building_id: String, origin: Vector2i) -> String:
	var b_def: Dictionary = DataDB.get_building(building_id)
	if b_def.is_empty():
		return "unknown_building"
	var max_count: int = int(b_def.get("max_count", 0))
	if max_count > 0 and count_homeland_building(building_id) >= max_count:
		return "limit_reached"
	var gs: Array = homeland.get("grid_size", [16, 16])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var fp: Array = b_def.get("footprint", [1, 1])
	var fw: int = int(fp[0])
	var fh: int = int(fp[1])
	for dy in range(fh):
		for dx in range(fw):
			var c := Vector2i(origin.x + dx, origin.y + dy)
			if not IsoGridRef.is_in_bounds(c, grid_size):
				return "out_of_bounds"
			if not get_homeland_object_at(c).is_empty():
				return "occupied"
	return ""


func can_place_homeland_object(building_id: String, origin: Vector2i) -> bool:
	return get_homeland_place_block_reason(building_id, origin).is_empty()


## 若家園尚無任何建築，於中央對稱預置 4 座主要功能建築（避免破壞空地單元測試）。
func ensure_starter_homeland_buildings() -> void:
	if not (homeland.get("placed_objects", []) as Array).is_empty():
		return
	var starters: Array = [
		["forge", Vector2i(4, 5)],
		["alchemy_lab", Vector2i(9, 5)],
		["lucky_stall", Vector2i(12, 5)],
		["shop_stall", Vector2i(4, 9)],
		["talent_monument", Vector2i(9, 9)],
		["citizen_house", Vector2i(12, 9)]
	]
	for entry: Array in starters:
		var bid: String = str(entry[0])
		var cell: Vector2i = entry[1]
		if can_place_homeland_object(bid, cell):
			place_homeland_object(bid, cell)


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


func get_homeland_move_block_reason(instance_id: String, new_origin: Vector2i) -> String:
	var placed: Array = homeland.get("placed_objects", [])
	var target: Dictionary = {}
	for obj_v: Variant in placed:
		if typeof(obj_v) == TYPE_DICTIONARY and str((obj_v as Dictionary).get("instance_id", "")) == instance_id:
			target = obj_v
			break
	if target.is_empty():
		return "not_found"
	var bid: String = str(target.get("building_id", ""))
	var b_def: Dictionary = DataDB.get_building(bid)
	if b_def.is_empty():
		return "unknown_building"
	var gs: Array = homeland.get("grid_size", [16, 16])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var fp: Array = b_def.get("footprint", [1, 1])
	var fw: int = int(fp[0])
	var fh: int = int(fp[1])
	for dy in range(fh):
		for dx in range(fw):
			var c := Vector2i(new_origin.x + dx, new_origin.y + dy)
			if not IsoGridRef.is_in_bounds(c, grid_size):
				return "out_of_bounds"
			var occ: Dictionary = get_homeland_object_at(c)
			if not occ.is_empty() and str(occ.get("instance_id", "")) != instance_id:
				return "occupied"
	return ""


func can_move_homeland_object(instance_id: String, new_origin: Vector2i) -> bool:
	return get_homeland_move_block_reason(instance_id, new_origin).is_empty()


func move_homeland_object(instance_id: String, new_origin: Vector2i) -> bool:
	if not can_move_homeland_object(instance_id, new_origin):
		return false
	var placed: Array = homeland.get("placed_objects", [])
	for i in range(placed.size()):
		var obj: Dictionary = placed[i]
		if str(obj.get("instance_id", "")) == instance_id:
			obj["cell"] = [new_origin.x, new_origin.y]
			placed[i] = obj
			homeland["placed_objects"] = placed
			recompute_env_weights()
			state_changed.emit()
			return true
	return false


## ─── 主塔樓層狀態差異（已開門／已拿道具／已擊殺怪） ───

func get_floor_delta(floor_number: int) -> Dictionary:
	var delta_key: String = "nightmare_floor_deltas" if is_tower_nightmare() else "floor_deltas"
	var deltas: Dictionary = tower.get(delta_key, {})
	var key := str(floor_number)
	if not deltas.has(key):
		deltas[key] = {
			"opened_doors": [],
			"collected_pickups": [],
			"defeated_enemies": []
		}
		tower[delta_key] = deltas
	return deltas[key] as Dictionary


func mark_tower_flag(floor_number: int, list_key: String, entry_id: String) -> void:
	var d: Dictionary = get_floor_delta(floor_number)
	var arr: Array = d.get(list_key, [])
	if not arr.has(entry_id):
		arr.append(entry_id)
		d[list_key] = arr
		state_changed.emit()


func is_tower_flag_set(floor_number: int, list_key: String, entry_id: String) -> bool:
	var d: Dictionary = get_floor_delta(floor_number)
	var arr: Array = d.get(list_key, [])
	return arr.has(entry_id)


## 建構可傳入 CombatEngine 的玩家戰鬥單位（含裝備等級基礎＋隨機詞綴＋鑲嵌符文＋天賦＋遺物加成，絕不含家園環境權重）。
func build_player_combat_unit() -> Dictionary:
	var dmg_cfg: Dictionary = DataDB.combat_balance.get("damage", {})
	var unarmed_crit: float = float(dmg_cfg.get("unarmed_crit_chance", 0.03))
	var base_stats: Dictionary = player.get("stats", {})
	var bonus_acc: Dictionary = {
		"str": 0,
		"agi": 0,
		"int": 0,
		"vit": 0,
		"atk": int(base_stats.get("atk", 18)),
		"def": int(base_stats.get("def", 6)),
		"max_hp": int(player.get("max_hp", 120)),
		"max_mp": int(player.get("max_mp", 50)),
		"speed": int(base_stats.get("speed", 10)),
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
		"first_turn_shield": 0,
		"start_mp_bonus": 0,
		"crit_vs_burn_bonus": 0.0,
		"res_wood": 0.0,
		"res_water": 0.0,
		"res_fire": 0.0,
		"res_earth": 0.0,
		"elem_dmg_wood": 0.0,
		"elem_dmg_water": 0.0,
		"elem_dmg_fire": 0.0,
		"elem_dmg_earth": 0.0
	}
	var raw_attrs: Dictionary = player.get("attributes", {"str": 10, "agi": 10, "int": 10, "vit": 10})
	for ak: String in ["str", "agi", "int", "vit"]:
		bonus_acc[ak] = int(raw_attrs.get(ak, 10))
	var weapon_base_crit: float = unarmed_crit
	var weapon_range: int = 1

	var equip: Dictionary = player.get("equipment", {})
	for slot_key: Variant in equip.keys():
		var eq_var: Variant = equip[slot_key]
		if typeof(eq_var) != TYPE_DICTIONARY:
			continue
		var eq: Dictionary = eq_var
		var eq_base: Dictionary = DataDB.get_equipment_base_stats(eq)
		if str(slot_key) == "weapon":
			weapon_range = DataDB.get_item_range(str(eq.get("item_id", "")))
			if eq_base.has("base_crit_chance"):
				weapon_base_crit = float(eq_base["base_crit_chance"])
			else:
				weapon_base_crit = 0.06
		_accumulate_effect_dict(bonus_acc, eq_base)
		for af_var: Variant in eq.get("affixes", []):
			if typeof(af_var) != TYPE_DICTIONARY:
				continue
			var af: Dictionary = af_var
			var stat_key: String = str(af.get("stat", ""))
			if not stat_key.is_empty():
				_accumulate_single_stat(bonus_acc, stat_key, float(af.get("value", 0.0)))
		for rune_id_var: Variant in eq.get("socketed_runes", []):
			var rune_def: Dictionary = DataDB.get_rune(str(rune_id_var))
			if not rune_def.is_empty():
				_accumulate_effect_dict(bonus_acc, rune_def.get("effects", {}))

	# 彙總類 PoE 天賦樹加成
	var talent_calc := TalentCalcRef.new(DataDB.talent_tree_data)
	var t_bonus: Dictionary = talent_calc.compute_bonuses(player.get("allocated_talents", []))
	_accumulate_effect_dict(bonus_acc, t_bonus)

	# 彙總 Boss 遺物全局被動加成
	for relic_id_var: Variant in player.get("relics", []):
		var relic_def: Dictionary = DataDB.get_relic(str(relic_id_var))
		if not relic_def.is_empty():
			_accumulate_effect_dict(bonus_acc, relic_def.get("effects", {}))

	# 彙總裝備套裝共鳴加成（v1.0.0）
	var active_set_entries: Array[Dictionary] = get_active_equipment_sets()
	var active_set_ids: Array[String] = []
	for s_entry: Dictionary in active_set_entries:
		if bool(s_entry.get("active", false)):
			var s_def: Dictionary = s_entry["def"]
			active_set_ids.append(str(s_def.get("id", "")))
			_accumulate_effect_dict(bonus_acc, s_def.get("effects", {}))

	# 換算超過基本 10 點的四大基礎屬性（STR/AGI/INT/VIT）加成
	var attr_cfg: Dictionary = DataDB.combat_balance.get("attributes", {})
	var base_attr_val: int = int(attr_cfg.get("base_value", 10))
	var pp: Dictionary = attr_cfg.get("per_point", {})
	var extra_str: int = max(0, int(bonus_acc["str"]) - base_attr_val)
	var extra_agi: int = max(0, int(bonus_acc["agi"]) - base_attr_val)
	var extra_int: int = max(0, int(bonus_acc["int"]) - base_attr_val)
	var extra_vit: int = max(0, int(bonus_acc["vit"]) - base_attr_val)

	var p_str: Dictionary = pp.get("str", {})
	bonus_acc["atk"] = int(bonus_acc["atk"]) + int(round(float(extra_str) * float(p_str.get("atk", 2.0))))
	bonus_acc["max_hp"] = int(bonus_acc["max_hp"]) + int(round(float(extra_str) * float(p_str.get("max_hp", 3.0))))
	bonus_acc["crit_multiplier_bonus"] = float(bonus_acc["crit_multiplier_bonus"]) + float(extra_str) * float(p_str.get("crit_multiplier_bonus", 0.01))

	var p_agi: Dictionary = pp.get("agi", {})
	bonus_acc["speed"] = int(bonus_acc["speed"]) + int(round(float(extra_agi) * float(p_agi.get("speed", 0.5))))
	bonus_acc["dodge_chance"] = float(bonus_acc["dodge_chance"]) + float(extra_agi) * float(p_agi.get("dodge_chance", 0.008))
	bonus_acc["crit_chance_increased_ratio"] = float(bonus_acc["crit_chance_increased_ratio"]) + float(extra_agi) * float(p_agi.get("crit_chance_increased_ratio", 0.04))

	var p_int: Dictionary = pp.get("int", {})
	bonus_acc["max_mp"] = int(bonus_acc["max_mp"]) + int(round(float(extra_int) * float(p_int.get("max_mp", 5.0))))
	bonus_acc["atk"] = int(bonus_acc["atk"]) + int(round(float(extra_int) * float(p_int.get("atk", 1.0))))
	bonus_acc["damage_bonus_ratio"] = float(bonus_acc["damage_bonus_ratio"]) + float(extra_int) * float(p_int.get("damage_bonus_ratio", 0.012))
	var mp_reg_ev: int = max(1, int(p_int.get("mp_regen_every", 4)))
	bonus_acc["mp_regen_per_turn"] = int(bonus_acc["mp_regen_per_turn"]) + int(floor(float(extra_int) / float(mp_reg_ev)))

	var p_vit: Dictionary = pp.get("vit", {})
	bonus_acc["max_hp"] = int(bonus_acc["max_hp"]) + int(round(float(extra_vit) * float(p_vit.get("max_hp", 14.0))))
	bonus_acc["def"] = int(bonus_acc["def"]) + int(round(float(extra_vit) * float(p_vit.get("def", 1.0))))
	var hp_reg_ev: int = max(1, int(p_vit.get("hp_regen_every", 3)))
	bonus_acc["hp_regen_per_turn"] = int(bonus_acc["hp_regen_per_turn"]) + int(floor(float(extra_vit) / float(hp_reg_ev)))

	var max_hp_total: int = max(1, int(bonus_acc["max_hp"]))
	var max_mp_total: int = max(0, int(bonus_acc["max_mp"]))
	var max_crit: float = float(dmg_cfg.get("max_crit_chance", 0.85))
	var max_dodge: float = float(dmg_cfg.get("max_dodge_chance", 0.60))
	var max_ls: float = float(dmg_cfg.get("max_lifesteal", 0.50))
	var disable_regen: bool = int(bonus_acc["disable_hp_regen"]) > 0
	var cannot_be_dodged: bool = int(bonus_acc["cannot_be_dodged"]) > 0
	var disable_crit: bool = int(bonus_acc["disable_crit"]) > 0
	var crit_inc: float = float(bonus_acc["crit_chance_increased_ratio"])
	var crit_flat: float = float(bonus_acc["crit_chance_bonus"])
	var resistances: Dictionary = {
		"wood": float(bonus_acc["res_wood"]),
		"water": float(bonus_acc["res_water"]),
		"fire": float(bonus_acc["res_fire"]),
		"earth": float(bonus_acc["res_earth"])
	}

	return {
		"name_zh": "勇者",
		"hp": min(max_hp_total, int(player.get("hp", max_hp_total))),
		"max_hp": max_hp_total,
		"mp": min(max_mp_total, int(player.get("mp", max_mp_total))),
		"max_mp": max_mp_total,
		"attributes": {
			"str": int(bonus_acc["str"]),
			"agi": int(bonus_acc["agi"]),
			"int": int(bonus_acc["int"]),
			"vit": int(bonus_acc["vit"])
		},
		"atk": max(1, int(bonus_acc["atk"])),
		"def": max(0, int(bonus_acc["def"])),
		"speed": max(1, int(bonus_acc["speed"])),
		"base_crit_chance": weapon_base_crit,
		"crit_chance_increased_ratio": crit_inc,
		"crit_chance_bonus": crit_flat,
		"total_crit_chance": 0.0 if disable_crit else clampf(weapon_base_crit * (1.0 + crit_inc) + crit_flat, 0.0, max_crit),
		"crit_vs_burn_bonus": float(bonus_acc["crit_vs_burn_bonus"]),
		"crit_multiplier_bonus": float(bonus_acc["crit_multiplier_bonus"]),
		"total_crit_multiplier": float(dmg_cfg.get("base_crit_multiplier", 1.5)) + float(bonus_acc["crit_multiplier_bonus"]),
		"dodge_chance": clampf(float(bonus_acc["dodge_chance"]), 0.0, max_dodge),
		"hp_regen_per_turn": 0 if disable_regen else max(0, int(bonus_acc["hp_regen_per_turn"])),
		"mp_regen_per_turn": max(0, int(bonus_acc["mp_regen_per_turn"])),
		"disable_hp_regen": disable_regen,
		"physical_lifesteal": clampf(float(bonus_acc["physical_lifesteal"]), 0.0, max_ls),
		"elemental_lifesteal": clampf(float(bonus_acc["elemental_lifesteal"]), 0.0, max_ls),
		"damage_bonus_ratio": float(bonus_acc["damage_bonus_ratio"]),
		"damage_reduction_ratio": float(bonus_acc["damage_reduction_ratio"]),
		"double_strike_bonus": maxf(0.0, float(bonus_acc["double_strike_bonus"])),
		"thorns_reflect_ratio": clampf(float(bonus_acc["thorns_reflect_ratio"]), 0.0, 1.0),
		"crit_shield_gain": max(0, int(bonus_acc["crit_shield_gain"])),
		"skill_mp_discount": max(0, int(bonus_acc["skill_mp_discount"])),
		"status_damage_bonus": maxf(0.0, float(bonus_acc["status_damage_bonus"])),
		"dodge_counter_ratio": clampf(float(bonus_acc["dodge_counter_ratio"]), 0.0, 1.5),
		"cannot_be_dodged": cannot_be_dodged,
		"disable_crit": disable_crit,
		"shield_on_defend": max(0, int(bonus_acc["shield_on_defend"])),
		"first_turn_shield": max(0, int(bonus_acc["first_turn_shield"])),
		"start_mp_bonus": max(0, int(bonus_acc["start_mp_bonus"])),
		"element": "physical",
		"attack_element": "physical",
		"weapon_range": weapon_range,
		"resistances": resistances,
		"element_damage_bonus": {
			"wood": float(bonus_acc["elem_dmg_wood"]),
			"water": float(bonus_acc["elem_dmg_water"]),
			"fire": float(bonus_acc["elem_dmg_fire"]),
			"earth": float(bonus_acc["elem_dmg_earth"])
		},
		"skill_levels": (player.get("skill_levels", {}) as Dictionary).duplicate(true),
		"active_sets": active_set_ids,
		"reaction_damage_bonus": 0.0,
		"reaction_refund_mp": 0,
		"reaction_cd_reduce": 0,
		"barrier_extra_shred": 0,
		"execute_damage_bonus": 0.0,
		"stunned_turns": 0,
		"broken_vuln_turns": 0,
		"statuses": {},
		"cooldowns": {},
		"shield": 0,
		"is_guarding": false
	}


func _accumulate_effect_dict(acc: Dictionary, effects: Dictionary) -> void:
	for key_var: Variant in effects.keys():
		_accumulate_single_stat(acc, str(key_var), float(effects[key_var]))


func _accumulate_single_stat(acc: Dictionary, stat_key: String, val: float) -> void:
	match stat_key:
		"str", "agi", "int", "vit", "atk", "def", "max_hp", "max_mp", "speed", "first_turn_shield", "start_mp_bonus", "hp_regen_per_turn", "mp_regen_per_turn", "disable_hp_regen", "crit_shield_gain", "skill_mp_discount", "cannot_be_dodged", "disable_crit", "shield_on_defend":
			acc[stat_key] = int(acc.get(stat_key, 0)) + int(round(val))
		"crit_chance_bonus", "crit_chance_increased_ratio", "crit_vs_burn_bonus", "crit_multiplier_bonus", "dodge_chance", "physical_lifesteal", "elemental_lifesteal", "damage_bonus_ratio", "damage_reduction_ratio", "double_strike_bonus", "thorns_reflect_ratio", "status_damage_bonus", "dodge_counter_ratio", "res_wood", "res_water", "res_fire", "res_earth", "elem_dmg_wood", "elem_dmg_water", "elem_dmg_fire", "elem_dmg_earth":
			acc[stat_key] = float(acc.get(stat_key, 0.0)) + val
		"base_crit_chance":
			# 武器基礎暴率已獨立處理，避免重複加到 bonus
			pass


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


func get_equip_block_reason(candidate: Dictionary) -> String:
	if is_in_combat:
		return "戰鬥中禁止更換裝備"
	var req_lvl: int = max(1, int(candidate.get("req_level", 1)))
	var cur_lvl: int = max(1, int(player.get("level", 1)))
	if cur_lvl < req_lvl:
		return "需要勇者等級 Lv.%d（目前 Lv.%d）" % [req_lvl, cur_lvl]
	return ""


func can_equip_item(candidate: Dictionary) -> bool:
	return get_equip_block_reason(candidate).is_empty()


## 非戰鬥狀態且滿足需求等級才允許切換裝備（Q6＋裝備等級限制）。
func equip_from_inventory(inv_index: int) -> bool:
	if is_in_combat:
		return false
	var inv: Array = player.get("inventory_equipment", [])
	if inv_index < 0 or inv_index >= inv.size():
		return false
	var candidate: Dictionary = inv[inv_index]
	if not can_equip_item(candidate):
		return false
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
	sanitize_active_skills()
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


func deallocate_talent(node_id: String) -> bool:
	var tc := TalentCalcRef.new(DataDB.talent_tree_data)
	var allocated: Array = player.get("allocated_talents", [])
	if not tc.can_deallocate(node_id, allocated):
		return false
	allocated.erase(node_id)
	player["allocated_talents"] = allocated
	var unit: Dictionary = build_player_combat_unit()
	player["hp"] = min(int(player.get("hp", unit["max_hp"])), int(unit["max_hp"]))
	player["mp"] = min(int(player.get("mp", unit["max_mp"])), int(unit["max_mp"]))
	state_changed.emit()
	return true


func allocate_talent_path(target_node_id: String) -> Dictionary:
	var tc := TalentCalcRef.new(DataDB.talent_tree_data)
	var allocated: Array = (player.get("allocated_talents", []) as Array).duplicate()
	var lvl: int = int(player.get("level", 1))
	var path: Array[String] = tc.find_shortest_path(target_node_id, allocated)
	if path.is_empty():
		return {"ok": false, "reason": "目標節點已點亮或不可抵達。"}
	var remain: int = tc.get_remaining_points(lvl, allocated)
	if path.size() > remain:
		return {"ok": false, "reason": "天賦點不足（沿路需 %d 點，剩餘 %d 點）。" % [path.size(), remain], "needed": path.size(), "remaining": remain}
	for nid: String in path:
		if not tc.can_allocate(nid, allocated, lvl):
			return {"ok": false, "reason": "路徑節點 %s 驗證失敗。" % nid}
		allocated.append(nid)
	player["allocated_talents"] = allocated
	state_changed.emit()
	return {"ok": true, "allocated": path, "spent": path.size()}


func reset_talents() -> void:
	player["allocated_talents"] = []
	var unit: Dictionary = build_player_combat_unit()
	player["hp"] = min(int(player.get("hp", unit["max_hp"])), int(unit["max_hp"]))
	player["mp"] = min(int(player.get("mp", unit["max_mp"])), int(unit["max_mp"]))
	state_changed.emit()


## ─── 3 組流派構築預設（天賦點＋四大屬性配點＋4 招主動技能槽） ───

func get_build_presets() -> Array:
	var raw: Array = player.get("build_presets", [])
	var out: Array = []
	for i in range(3):
		if i < raw.size() and typeof(raw[i]) == TYPE_DICTIONARY:
			out.append(raw[i])
		else:
			out.append({})
	return out


func _ensure_equipment_uid(eq: Dictionary) -> String:
	var uid_s: String = str(eq.get("uid", ""))
	if uid_s.is_empty():
		uid_s = "eq_%s_%d_%d" % [str(eq.get("item_id", "item")), Time.get_ticks_usec(), randi() % 99999]
		eq["uid"] = uid_s
	return uid_s


func save_build_preset(slot_index: int, preset_name: String = "") -> Dictionary:
	if slot_index < 0 or slot_index >= 3:
		return {"ok": false, "reason": "無效的流派預設槽位。"}
	var presets: Array = get_build_presets()
	var label: String = preset_name.strip_edges()
	if label.is_empty():
		label = "流派 %d" % (slot_index + 1)
	var tc := TalentCalcRef.new(DataDB.talent_tree_data)
	var alloc_copy: Array = (player.get("allocated_talents", []) as Array).duplicate(true)
	var k_names: PackedStringArray = []
	for kd: Dictionary in tc.get_active_keystones(alloc_copy):
		k_names.append(str(kd.get("name_zh", "")).replace("核心：", ""))

	var equip: Dictionary = player.get("equipment", {})
	var equip_refs: Dictionary = {}
	var gear_parts: PackedStringArray = []
	for sk: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
		var ev: Variant = equip.get(sk, null)
		if typeof(ev) == TYPE_DICTIONARY and not (ev as Dictionary).is_empty():
			var eq_d: Dictionary = ev
			var uid_s: String = _ensure_equipment_uid(eq_d)
			equip[sk] = eq_d
			var nm: String = str(eq_d.get("name_zh", str(eq_d.get("item_id", ""))))
			equip_refs[sk] = {
				"uid": uid_s,
				"item_id": str(eq_d.get("item_id", "")),
				"name_zh": nm
			}
			if sk in ["weapon", "armor"]:
				gear_parts.append(nm)
		else:
			equip_refs[sk] = null
	player["equipment"] = equip

	var entry := {
		"name": label,
		"allocated_talents": alloc_copy,
		"attributes": (player.get("attributes", {"str": 10, "agi": 10, "int": 10, "vit": 10}) as Dictionary).duplicate(true),
		"unlocked_skills": (player.get("unlocked_skills", []) as Array).duplicate(true),
		"keystone_summary": "・".join(k_names) if not k_names.is_empty() else "自由構築",
		"equipment_refs": equip_refs,
		"gear_summary": "／".join(gear_parts) if not gear_parts.is_empty() else "空手"
	}
	presets[slot_index] = entry
	player["build_presets"] = presets
	state_changed.emit()
	return {"ok": true, "slot": slot_index, "preset": entry}


func apply_build_preset(slot_index: int) -> Dictionary:
	if is_in_combat:
		return {"ok": false, "reason": "戰鬥中不可切換流派構築預設。"}
	var presets: Array = get_build_presets()
	if slot_index < 0 or slot_index >= presets.size():
		return {"ok": false, "reason": "無效的流派預設槽位。"}
	var preset: Dictionary = presets[slot_index]
	if preset.is_empty():
		return {"ok": false, "reason": "此槽位尚未儲存流派配置。"}

	# 0. 先還原穿戴裝備（讓武器專屬技能在恢復技能槽時可正確解鎖並保留，保證裝備總件數完全守恆）
	var gear_swapped: int = 0
	var gear_missing: Array[String] = []
	if preset.has("equipment_refs") and typeof(preset["equipment_refs"]) == TYPE_DICTIONARY:
		var equip_refs: Dictionary = preset["equipment_refs"]
		var cur_equip: Dictionary = player.get("equipment", {})
		var cur_inv: Array = player.get("inventory_equipment", [])
		var pool: Array[Dictionary] = []
		var old_cids: Dictionary = {"weapon": -1, "armor": -1, "accessory_1": -1, "accessory_2": -1}
		var next_cid: int = 0
		for sk_o: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
			var ev_o: Variant = cur_equip.get(sk_o, null)
			if typeof(ev_o) == TYPE_DICTIONARY and not (ev_o as Dictionary).is_empty():
				var eq_o: Dictionary = ev_o
				var st_o: String = str(eq_o.get("slot", DataDB.get_item(str(eq_o.get("item_id", ""))).get("slot", "weapon")))
				pool.append({"cid": next_cid, "eq": eq_o, "slot_type": st_o, "orig_slot": sk_o, "eligible": true})
				old_cids[sk_o] = next_cid
				next_cid += 1
		for iv_o: Variant in cur_inv:
			if typeof(iv_o) != TYPE_DICTIONARY or (iv_o as Dictionary).is_empty():
				continue
			var eq_b: Dictionary = iv_o
			var st_b: String = str(eq_b.get("slot", DataDB.get_item(str(eq_b.get("item_id", ""))).get("slot", "weapon")))
			pool.append({"cid": next_cid, "eq": eq_b, "slot_type": st_b, "orig_slot": "", "eligible": can_equip_item(eq_b)})
			next_cid += 1

		var claimed: Dictionary = {}
		var new_equip: Dictionary = {"weapon": null, "armor": null, "accessory_1": null, "accessory_2": null}
		for sk_t: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
			var want_slot_type: String = "accessory" if sk_t.begins_with("accessory") else sk_t
			var ref_v: Variant = equip_refs.get(sk_t, null)
			if typeof(ref_v) != TYPE_DICTIONARY or (ref_v as Dictionary).is_empty():
				new_equip[sk_t] = null
				if int(old_cids[sk_t]) != -1:
					gear_swapped += 1
				continue
			var ref: Dictionary = ref_v
			var want_uid: String = str(ref.get("uid", ""))
			var want_iid: String = str(ref.get("item_id", ""))
			var found_entry: Dictionary = {}
			# 優先精確匹配 uid
			if not want_uid.is_empty():
				for pe: Dictionary in pool:
					if claimed.has(int(pe["cid"])) or not bool(pe["eligible"]) or str(pe["slot_type"]) != want_slot_type:
						continue
					if str((pe["eq"] as Dictionary).get("uid", "")) == want_uid:
						found_entry = pe
						break
			# 舊裝備無 uid 時退回 item_id 匹配
			if found_entry.is_empty() and not want_iid.is_empty():
				for pe2: Dictionary in pool:
					if claimed.has(int(pe2["cid"])) or not bool(pe2["eligible"]) or str(pe2["slot_type"]) != want_slot_type:
						continue
					if str((pe2["eq"] as Dictionary).get("item_id", "")) == want_iid:
						found_entry = pe2
						break
			if not found_entry.is_empty():
				var fcid: int = int(found_entry["cid"])
				claimed[fcid] = true
				new_equip[sk_t] = found_entry["eq"]
				if fcid != int(old_cids[sk_t]):
					gear_swapped += 1
			else:
				gear_missing.append(str(ref.get("name_zh", want_iid)))
				# 若目標裝已被分解／售出，盡量保留該格原本未被佔用的裝備避免裸裝
				var ocid: int = int(old_cids[sk_t])
				if ocid != -1 and not claimed.has(ocid):
					claimed[ocid] = true
					new_equip[sk_t] = cur_equip.get(sk_t, null)

		var new_inv: Array = []
		for pe3: Dictionary in pool:
			if not claimed.has(int(pe3["cid"])) and str(pe3["orig_slot"]).is_empty():
				new_inv.append(pe3["eq"])
		for pe4: Dictionary in pool:
			if not claimed.has(int(pe4["cid"])) and not str(pe4["orig_slot"]).is_empty():
				new_inv.append(pe4["eq"])
		player["equipment"] = new_equip
		player["inventory_equipment"] = new_inv

	# 1. 套用天賦點（依目前等級點數與連線規則安全重建）
	var tc := TalentCalcRef.new(DataDB.talent_tree_data)
	var lvl: int = int(player.get("level", 1))
	var applied_talents: Array = []
	var desired_talents: Array = preset.get("allocated_talents", [])
	# 多次掃描以支援任意存檔順序的合法連通子圖
	var progressed: bool = true
	while progressed:
		progressed = false
		for nid_v: Variant in desired_talents:
			var nid: String = str(nid_v)
			if tc.can_allocate(nid, applied_talents, lvl):
				applied_talents.append(nid)
				progressed = true
	player["allocated_talents"] = applied_talents

	# 2. 套用屬性配點（先重置，再依目前可用點數安全分配）
	var attr_cfg: Dictionary = DataDB.combat_balance.get("attributes", {})
	var base_val: int = int(attr_cfg.get("base_value", 10))
	var cur_attrs: Dictionary = player.get("attributes", {"str": base_val, "agi": base_val, "int": base_val, "vit": base_val})
	var total_pool: int = int(player.get("unspent_stat_points", 0))
	for ak: String in ["str", "agi", "int", "vit"]:
		total_pool += max(0, int(cur_attrs.get(ak, base_val)) - base_val)
	var desired_attrs: Dictionary = preset.get("attributes", {})
	var new_attrs: Dictionary = {"str": base_val, "agi": base_val, "int": base_val, "vit": base_val}
	var pool_left: int = total_pool
	for ak2: String in ["str", "agi", "int", "vit"]:
		var want_extra: int = max(0, int(desired_attrs.get(ak2, base_val)) - base_val)
		var give: int = min(want_extra, pool_left)
		new_attrs[ak2] = base_val + give
		pool_left -= give
	player["attributes"] = new_attrs
	player["unspent_stat_points"] = pool_left

	# 3. 套用 4 招主動技能槽（僅保留目前已解鎖技能）
	var max_slots: int = int(DataDB.combat_balance.get("turn_rules", {}).get("active_skill_slots", 4))
	var desired_skills: Array = preset.get("unlocked_skills", [])
	var new_skills: Array = []
	for sid_v: Variant in desired_skills:
		var sid: String = str(sid_v)
		if new_skills.size() < max_slots and is_skill_unlocked(sid) and not new_skills.has(sid):
			new_skills.append(sid)
	if not new_skills.is_empty():
		player["unlocked_skills"] = new_skills
		sanitize_active_skills()

	var unit: Dictionary = build_player_combat_unit()
	player["hp"] = min(int(player.get("hp", unit["max_hp"])), int(unit["max_hp"]))
	player["mp"] = min(int(player.get("mp", unit["max_mp"])), int(unit["max_mp"]))
	state_changed.emit()
	return {
		"ok": true,
		"name": str(preset.get("name", "流派 %d" % (slot_index + 1))),
		"talents_applied": applied_talents.size(),
		"unspent_stat_points": pool_left,
		"gear_swapped": gear_swapped,
		"gear_missing": gear_missing
	}


## ─── 符文鑲嵌與全局遺物操作 ───

func add_rune(rune_id: String, amount: int = 1) -> void:
	if amount <= 0 or rune_id.is_empty():
		return
	var runes: Dictionary = player.get("runes", {})
	runes[rune_id] = int(runes.get(rune_id, 0)) + amount
	player["runes"] = runes
	state_changed.emit()


func spend_rune(rune_id: String, amount: int = 1) -> bool:
	if amount <= 0:
		return false
	var runes: Dictionary = player.get("runes", {})
	if int(runes.get(rune_id, 0)) < amount:
		return false
	var left: int = int(runes[rune_id]) - amount
	if left <= 0:
		runes.erase(rune_id)
	else:
		runes[rune_id] = left
	player["runes"] = runes
	state_changed.emit()
	return true


func unlock_relic(relic_id: String) -> bool:
	if relic_id.is_empty() or DataDB.get_relic(relic_id).is_empty():
		return false
	var relics: Array = player.get("relics", [])
	if relics.has(relic_id):
		return false
	relics.append(relic_id)
	player["relics"] = relics
	state_changed.emit()
	return true


func socket_rune_into_equipped(slot_key: String, rune_id: String) -> bool:
	if is_in_combat:
		return false
	if DataDB.get_rune(rune_id).is_empty():
		return false
	var equip: Dictionary = player.get("equipment", {})
	var eq_var: Variant = equip.get(slot_key, null)
	if typeof(eq_var) != TYPE_DICTIONARY:
		return false
	var eq: Dictionary = eq_var
	var limit: int = DataDB.get_socket_limit(str(eq.get("rarity", "common")))
	var socketed: Array = eq.get("socketed_runes", [])
	if socketed.size() >= limit:
		return false
	if not spend_rune(rune_id, 1):
		return false
	socketed.append(rune_id)
	eq["socketed_runes"] = socketed
	equip[slot_key] = eq
	player["equipment"] = equip
	state_changed.emit()
	return true


func unsocket_runes_from_equipped(slot_key: String) -> int:
	if is_in_combat:
		return 0
	var equip: Dictionary = player.get("equipment", {})
	var eq_var: Variant = equip.get(slot_key, null)
	if typeof(eq_var) != TYPE_DICTIONARY:
		return 0
	var eq: Dictionary = eq_var
	var socketed: Array = eq.get("socketed_runes", [])
	if socketed.is_empty():
		return 0
	var removed_count: int = 0
	for rid_var: Variant in socketed:
		add_rune(str(rid_var), 1)
		removed_count += 1
	eq["socketed_runes"] = []
	equip[slot_key] = eq
	player["equipment"] = equip
	state_changed.emit()
	return removed_count


## ─── 裝備卸下（非戰鬥狀態允許，符合 Q6） ───

func unequip_to_inventory(slot_key: String) -> bool:
	if is_in_combat:
		return false
	var equip: Dictionary = player.get("equipment", {})
	var eq_var: Variant = equip.get(slot_key, null)
	if typeof(eq_var) != TYPE_DICTIONARY:
		return false
	var inv: Array = player.get("inventory_equipment", [])
	inv.append((eq_var as Dictionary).duplicate(true))
	equip[slot_key] = null
	player["equipment"] = equip
	player["inventory_equipment"] = inv
	sanitize_active_skills()
	state_changed.emit()
	return true


## ─── 家園地表道路層（模擬市民風格，不佔建築碰撞格） ───

func has_road(cell: Vector2i) -> bool:
	var key := "%d,%d" % [cell.x, cell.y]
	return (homeland.get("roads", []) as Array).has(key)


func set_road(cell: Vector2i, enabled: bool) -> bool:
	var gs: Array = homeland.get("grid_size", [16, 16])
	if not IsoGridRef.is_in_bounds(cell, Vector2i(int(gs[0]), int(gs[1]))):
		return false
	var roads: Array = homeland.get("roads", [])
	var key := "%d,%d" % [cell.x, cell.y]
	if enabled:
		if roads.has(key):
			return false
		roads.append(key)
		homeland["roads"] = roads
		state_changed.emit()
		return true
	var idx: int = roads.find(key)
	if idx < 0:
		return false
	roads.remove_at(idx)
	homeland["roads"] = roads
	state_changed.emit()
	return true


## ─── 市民房屋與居民系統（初始 3 位，主塔闖關招募） ───

func _get_starter_resident_ids() -> Array:
	var ids: Array = []
	for r_var: Variant in DataDB.get_all_residents():
		if typeof(r_var) == TYPE_DICTIONARY:
			var r: Dictionary = r_var
			if int(r.get("unlock_floor", 0)) <= 0:
				ids.append(str(r.get("id", "")))
	if ids.is_empty():
		return ["res_ming", "res_lina", "res_chen"]
	return ids


func get_housing_capacity() -> int:
	var cap: int = DataDB.get_base_housing_capacity()
	for obj_var: Variant in homeland.get("placed_objects", []):
		if typeof(obj_var) != TYPE_DICTIONARY:
			continue
		var b_def: Dictionary = DataDB.get_building(str((obj_var as Dictionary).get("building_id", "")))
		cap += int(b_def.get("housing_capacity", 0))
	return cap


func check_and_unlock_residents(reached_floor: int) -> Array[Dictionary]:
	var unlocked: Array = player.get("residents", [])
	var newly_joined: Array[Dictionary] = []
	var max_reached: int = max(reached_floor, int(tower.get("unlocked_max_floor", 1)))
	for r_var: Variant in DataDB.get_all_residents():
		if typeof(r_var) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = r_var
		var rid: String = str(r.get("id", ""))
		var req_floor: int = int(r.get("unlock_floor", 0))
		if rid.is_empty() or req_floor <= 0:
			continue
		if req_floor <= max_reached and not unlocked.has(rid):
			unlocked.append(rid)
			newly_joined.append(r)
	if not newly_joined.is_empty():
		player["residents"] = unlocked
		state_changed.emit()
	return newly_joined


## ─── 角色等級成長、技能槽配置與出售裝備 ───

func get_exp_to_next_level(level: int = -1) -> int:
	var lv: int = level if level > 0 else int(player.get("level", 1))
	var cfg: Dictionary = DataDB.get_leveling_config()
	return int(cfg.get("base_exp", 40)) + (lv - 1) * int(cfg.get("exp_per_level", 30))


func add_exp(amount: int) -> Dictionary:
	if amount <= 0:
		return {"leveled_up": false, "levels_gained": 0, "new_level": int(player.get("level", 1))}
	var cfg: Dictionary = DataDB.get_leveling_config()
	var max_lv: int = int(cfg.get("max_level", 30))
	var cur_lv: int = int(player.get("level", 1))
	var cur_exp: int = int(player.get("exp", 0)) + amount
	var gained: int = 0
	var stats: Dictionary = player.get("stats", {"atk": 18, "def": 6, "speed": 10})
	var hp_inc: int = int(cfg.get("hp_per_level", 16))
	var mp_inc: int = int(cfg.get("mp_per_level", 6))
	var atk_inc: int = int(cfg.get("atk_per_level", 3))
	var def_inc: int = int(cfg.get("def_per_level", 2))
	var spd_every: int = max(1, int(cfg.get("speed_every_n_levels", 2)))

	while cur_lv < max_lv and cur_exp >= get_exp_to_next_level(cur_lv):
		cur_exp -= get_exp_to_next_level(cur_lv)
		cur_lv += 1
		gained += 1
		player["max_hp"] = int(player.get("max_hp", 120)) + hp_inc
		player["max_mp"] = int(player.get("max_mp", 50)) + mp_inc
		stats["atk"] = int(stats.get("atk", 18)) + atk_inc
		stats["def"] = int(stats.get("def", 6)) + def_inc
		if (cur_lv % spd_every) == 0:
			stats["speed"] = int(stats.get("speed", 10)) + 1

	var stat_pts_per_lv: int = int(cfg.get("stat_points_per_level", 5))
	var talent_pts_per_lv: int = int(cfg.get("talent_points_per_level", 1))
	var stat_pts_gained: int = gained * stat_pts_per_lv
	var talent_pts_gained: int = gained * talent_pts_per_lv

	player["level"] = cur_lv
	player["exp"] = cur_exp
	player["stats"] = stats
	if stat_pts_gained > 0:
		player["unspent_stat_points"] = int(player.get("unspent_stat_points", 0)) + stat_pts_gained
	if gained > 0 and bool(cfg.get("full_heal_on_level_up", true)):
		var unit: Dictionary = build_player_combat_unit()
		player["hp"] = int(unit["max_hp"])
		player["mp"] = int(unit["max_mp"])
	state_changed.emit()
	return {
		"leveled_up": gained > 0,
		"levels_gained": gained,
		"new_level": cur_lv,
		"exp": cur_exp,
		"next_exp": get_exp_to_next_level(cur_lv),
		"stat_points_gained": stat_pts_gained,
		"talent_points_gained": talent_pts_gained
	}


func allocate_attribute(attr_key: String, amount: int = 1) -> bool:
	var valid_keys: Array = DataDB.combat_balance.get("attributes", {}).get("keys", ["str", "agi", "int", "vit"])
	if amount <= 0 or not valid_keys.has(attr_key):
		return false
	var unspent: int = int(player.get("unspent_stat_points", 0))
	if unspent < amount:
		return false
	var base_val: int = int(DataDB.combat_balance.get("attributes", {}).get("base_value", 10))
	var attrs: Dictionary = (player.get("attributes", {}) as Dictionary).duplicate(true)
	for k: String in ["str", "agi", "int", "vit"]:
		if not attrs.has(k):
			attrs[k] = base_val
	attrs[attr_key] = int(attrs.get(attr_key, base_val)) + amount
	player["attributes"] = attrs
	player["unspent_stat_points"] = unspent - amount
	state_changed.emit()
	return true


func reset_attributes() -> void:
	var base_val: int = int(DataDB.combat_balance.get("attributes", {}).get("base_value", 10))
	var attrs: Dictionary = player.get("attributes", {})
	var refunded: int = 0
	for k: String in ["str", "agi", "int", "vit"]:
		refunded += max(0, int(attrs.get(k, base_val)) - base_val)
	player["attributes"] = {
		"str": base_val,
		"agi": base_val,
		"int": base_val,
		"vit": base_val
	}
	player["unspent_stat_points"] = int(player.get("unspent_stat_points", 0)) + refunded
	var unit: Dictionary = build_player_combat_unit()
	player["hp"] = min(int(player.get("hp", unit["max_hp"])), int(unit["max_hp"]))
	player["mp"] = min(int(player.get("mp", unit["max_mp"])), int(unit["max_mp"]))
	state_changed.emit()


func get_granted_equipment_skills() -> Array[String]:
	var result: Array[String] = []
	var equip: Dictionary = player.get("equipment", {})
	for slot_key: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
		var eq_var: Variant = equip.get(slot_key, null)
		if typeof(eq_var) != TYPE_DICTIONARY:
			continue
		var item_id: String = str((eq_var as Dictionary).get("item_id", ""))
		var item_def: Dictionary = DataDB.get_item(item_id)
		var gsid: String = str(item_def.get("granted_skill_id", ""))
		if not gsid.is_empty() and not DataDB.get_skill(gsid).is_empty() and not result.has(gsid):
			result.append(gsid)
	return result


func is_skill_unlocked(skill_id: String) -> bool:
	var sk: Dictionary = DataDB.get_skill(skill_id)
	if sk.is_empty():
		return false
	if str(sk.get("source_type", "base")) != "equipment":
		return true
	return get_granted_equipment_skills().has(skill_id)


func get_all_owned_skills() -> Array[String]:
	var result: Array[String] = []
	for s_var: Variant in DataDB.get_all_skills():
		if typeof(s_var) == TYPE_DICTIONARY:
			var sid: String = str((s_var as Dictionary).get("id", ""))
			if not sid.is_empty() and is_skill_unlocked(sid):
				result.append(sid)
	return result


## 回傳戰鬥行動列要呈現的技能清單：嚴格上限 4 招主動技能（裝備專屬技能穿戴後可從技能池選入）。
func get_combat_skill_bar() -> Array[String]:
	var max_slots: int = int(DataDB.combat_balance.get("turn_rules", {}).get("active_skill_slots", 4))
	var result: Array[String] = []
	for s_var: Variant in player.get("unlocked_skills", []):
		if result.size() >= max_slots:
			break
		var sid: String = str(s_var)
		if not sid.is_empty() and is_skill_unlocked(sid) and not result.has(sid):
			result.append(sid)
	return result


## 當卸下或替換裝備導致某個快捷槽位的裝備專屬技能失效時，自動補回可用的基礎主動技能。
func sanitize_active_skills() -> void:
	var max_slots: int = int(DataDB.combat_balance.get("turn_rules", {}).get("active_skill_slots", 4))
	var base_fallback: Array[String] = []
	for sk_var: Variant in DataDB.get_all_skills():
		if typeof(sk_var) == TYPE_DICTIONARY:
			var sk: Dictionary = sk_var
			if str(sk.get("source_type", "base")) != "equipment":
				base_fallback.append(str(sk.get("id", "")))
	if base_fallback.is_empty():
		base_fallback = ["ember_slash", "frost_wave", "thorn_dart", "stone_guard"]

	var active: Array = player.get("unlocked_skills", [])
	var cleaned: Array[String] = []
	for s_var: Variant in active:
		if cleaned.size() >= max_slots:
			break
		var sid: String = str(s_var)
		if not sid.is_empty() and is_skill_unlocked(sid) and not cleaned.has(sid):
			cleaned.append(sid)
	for fb_id: String in base_fallback:
		if cleaned.size() >= max_slots:
			break
		if not cleaned.has(fb_id):
			cleaned.append(fb_id)
	player["unlocked_skills"] = cleaned


## 在非戰鬥狀態下將已擁有的技能替換至 4 個快捷戰鬥槽位之一。
func set_active_skill_slot(slot_idx: int, skill_id: String) -> bool:
	if is_in_combat:
		return false
	var max_slots: int = int(DataDB.combat_balance.get("turn_rules", {}).get("active_skill_slots", 4))
	if slot_idx < 0 or slot_idx >= max_slots:
		return false
	if not is_skill_unlocked(skill_id):
		return false
	var active: Array = player.get("unlocked_skills", [])
	while active.size() < max_slots:
		active.append("ember_slash")
	var existing_idx: int = active.find(skill_id)
	if existing_idx == slot_idx:
		return true
	if existing_idx >= 0:
		# 與目標槽位對調，避免重複技能佔兩格
		var prev_id: String = str(active[slot_idx])
		active[slot_idx] = skill_id
		active[existing_idx] = prev_id
	else:
		active[slot_idx] = skill_id
	player["unlocked_skills"] = active
	state_changed.emit()
	return true


## 非戰鬥狀態出售背包裝備換取金幣（套用石叔商店加成）。
func sell_inventory_equipment(inv_index: int) -> int:
	if is_in_combat:
		return 0
	var inv: Array = player.get("inventory_equipment", [])
	if inv_index < 0 or inv_index >= inv.size():
		return 0
	var eq: Dictionary = inv[inv_index]
	if bool(eq.get("is_favorite", false)):
		return 0
	var value: int = get_equipment_sell_value_with_perks(eq)
	inv.remove_at(inv_index)
	player["inventory_equipment"] = inv
	add_material("gold", value)
	state_changed.emit()
	return value


## ─── v1.3.0 裝備分解與批次分解（僅回收背包裝備，絕不觸及穿戴中、⭐收藏鎖定、稀有、套裝或傳說裝） ───

func get_salvage_preview(eq: Dictionary) -> Dictionary:
	var forge_cfg: Dictionary = DataDB.recipes_data.get("forge", {})
	var table: Dictionary = forge_cfg.get("salvage_rewards", {})
	var rid: String = str(eq.get("rarity", "common"))
	var rule: Dictionary = table.get(rid, table.get("common", {"stone_chunk": 2, "gold": 8, "random_shards": 0}))
	var ilvl: int = max(1, int(eq.get("item_level", 1)))
	var gold_per_lv: int = int(forge_cfg.get("salvage_gold_per_level", 2))
	return {
		"stone_chunk": max(1, int(rule.get("stone_chunk", 2))),
		"gold": max(1, int(rule.get("gold", 8)) + (ilvl - 1) * gold_per_lv),
		"random_shards": max(0, int(rule.get("random_shards", 0)))
	}


func count_salvageable_by_max_rarity(max_rarity: String) -> int:
	var allowed: Array[String] = ["common"]
	if max_rarity == "magic":
		allowed = ["common", "magic"]
	elif max_rarity != "common":
		return 0
	var count: int = 0
	for eq_v: Variant in player.get("inventory_equipment", []):
		if typeof(eq_v) == TYPE_DICTIONARY:
			var eq_d: Dictionary = eq_v
			if not bool(eq_d.get("is_favorite", false)) and allowed.has(str(eq_d.get("rarity", "common"))):
				count += 1
	return count


func salvage_inventory_equipment(inv_index: int, rng: RandomNumberGenerator = null) -> Dictionary:
	if is_in_combat:
		return {"ok": false, "error": "in_combat"}
	var inv: Array = player.get("inventory_equipment", [])
	if inv_index < 0 or inv_index >= inv.size():
		return {"ok": false, "error": "invalid_index"}
	var eq: Dictionary = inv[inv_index]
	if bool(eq.get("is_favorite", false)):
		return {"ok": false, "error": "favorite_locked"}
	var preview: Dictionary = get_salvage_preview(eq)
	var use_rng: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		use_rng.randomize()
	var rewards: Dictionary = {
		"stone_chunk": int(preview["stone_chunk"]),
		"gold": int(preview["gold"])
	}
	var shard_pool: Array[String] = ["wood_shard", "water_shard", "fire_shard", "earth_shard"]
	for _i in range(int(preview["random_shards"])):
		var sh: String = shard_pool[use_rng.randi_range(0, shard_pool.size() - 1)]
		rewards[sh] = int(rewards.get(sh, 0)) + 1
	inv.remove_at(inv_index)
	player["inventory_equipment"] = inv
	for k_v: Variant in rewards.keys():
		add_material(str(k_v), int(rewards[k_v]))
	state_changed.emit()
	return {"ok": true, "name_zh": str(eq.get("name_zh", "")), "rewards": rewards}


func salvage_inventory_by_max_rarity(max_rarity: String, rng: RandomNumberGenerator = null) -> Dictionary:
	if is_in_combat:
		return {"ok": false, "error": "in_combat"}
	var allowed: Array[String] = []
	if max_rarity == "common":
		allowed = ["common"]
	elif max_rarity == "magic":
		allowed = ["common", "magic"]
	else:
		return {"ok": false, "error": "unsupported_rarity"}
	var use_rng: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		use_rng.randomize()
	var shard_pool: Array[String] = ["wood_shard", "water_shard", "fire_shard", "earth_shard"]
	var inv: Array = player.get("inventory_equipment", [])
	var kept: Array = []
	var salvaged_cnt: int = 0
	var total_rewards: Dictionary = {}
	for eq_v: Variant in inv:
		if typeof(eq_v) != TYPE_DICTIONARY:
			continue
		var eq: Dictionary = eq_v
		if not bool(eq.get("is_favorite", false)) and allowed.has(str(eq.get("rarity", "common"))):
			var preview: Dictionary = get_salvage_preview(eq)
			total_rewards["stone_chunk"] = int(total_rewards.get("stone_chunk", 0)) + int(preview["stone_chunk"])
			total_rewards["gold"] = int(total_rewards.get("gold", 0)) + int(preview["gold"])
			for _i in range(int(preview["random_shards"])):
				var sh: String = shard_pool[use_rng.randi_range(0, shard_pool.size() - 1)]
				total_rewards[sh] = int(total_rewards.get(sh, 0)) + 1
			salvaged_cnt += 1
		else:
			kept.append(eq)
	if salvaged_cnt == 0:
		return {"ok": false, "error": "none_matched", "count": 0, "rewards": {}}
	player["inventory_equipment"] = kept
	for k_v: Variant in total_rewards.keys():
		add_material(str(k_v), int(total_rewards[k_v]))
	state_changed.emit()
	return {"ok": true, "count": salvaged_cnt, "rewards": total_rewards}


## ─── v1.0.0 裝備套裝共鳴、主動技能升級、居民職能、委託與環境預設 ───

func get_active_equipment_sets() -> Array[Dictionary]:
	var worn_entries: Array[Dictionary] = []
	var equip: Dictionary = player.get("equipment", {})
	for slot_key: Variant in equip.keys():
		var ev: Variant = equip[slot_key]
		if typeof(ev) == TYPE_DICTIONARY:
			var ed: Dictionary = ev
			var iid: String = str(ed.get("item_id", ""))
			if not iid.is_empty():
				worn_entries.append({"slot": str(slot_key), "item_id": iid, "set_id": str(ed.get("set_id", ""))})
	var result: Array[Dictionary] = []
	for s_var: Variant in DataDB.get_all_sets():
		if typeof(s_var) != TYPE_DICTIONARY:
			continue
		var s_def: Dictionary = s_var
		var sid: String = str(s_def.get("id", ""))
		var req_items: Array = s_def.get("item_ids", [])
		var matched_ids: Dictionary = {}
		var matched_slots: Dictionary = {}
		for we: Dictionary in worn_entries:
			var w_iid: String = str(we["item_id"])
			var w_sid: String = str(we["set_id"])
			var w_slot: String = str(we["slot"])
			if (w_sid == sid or req_items.has(w_iid)) and not matched_ids.has(w_iid) and not matched_slots.has(w_slot):
				matched_ids[w_iid] = true
				matched_slots[w_slot] = true
		var cnt: int = matched_slots.size()
		var req_cnt: int = max(1, int(s_def.get("required_count", 2)))
		result.append({
			"def": s_def,
			"count": cnt,
			"required": req_cnt,
			"active": cnt >= req_cnt
		})
	return result


func get_item_set_badges(item_id: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for s_entry: Dictionary in get_active_equipment_sets():
		var s_def: Dictionary = s_entry["def"]
		if (s_def.get("item_ids", []) as Array).has(item_id):
			var mark: String = "★" if bool(s_entry["active"]) else ""
			out.append("%s%s(%d/%d)" % [str(s_def.get("name_zh", "")), mark, int(s_entry["count"]), int(s_entry["required"])])
	return out


func get_skill_level(skill_id: String) -> int:
	var lv_map: Dictionary = player.get("skill_levels", {})
	var max_lv: int = max(1, int(DataDB.get_skill_upgrade_config().get("max_level", 5)))
	return clampi(int(lv_map.get(skill_id, 1)), 1, max_lv)


func get_skill_upgrade_cost(skill_id: String) -> Dictionary:
	var sk: Dictionary = DataDB.get_skill(skill_id)
	if sk.is_empty():
		return {}
	var cfg: Dictionary = DataDB.get_skill_upgrade_config()
	var cur_lv: int = get_skill_level(skill_id)
	var max_lv: int = max(1, int(cfg.get("max_level", 5)))
	if cur_lv >= max_lv:
		return {}
	var gold_raw: int = int(cfg.get("base_gold_cost", 35)) + (cur_lv - 1) * int(cfg.get("gold_per_level", 25))
	var elem: String = str(sk.get("element", "physical"))
	var shard_amt: int = max(1, cur_lv * int(cfg.get("shard_per_level", 1)))
	var cost: Dictionary = {"gold": gold_raw}
	if elem in ["wood", "water", "fire", "earth"]:
		cost["%s_shard" % elem] = shard_amt
	else:
		cost["stone_chunk"] = shard_amt + 1
	return get_discounted_cost(cost, "skill_upgrade_discount")


func upgrade_skill(skill_id: String) -> bool:
	if is_in_combat:
		return false
	var cost: Dictionary = get_skill_upgrade_cost(skill_id)
	if cost.is_empty() or not spend_materials(cost):
		return false
	var lv_map: Dictionary = (player.get("skill_levels", {}) as Dictionary).duplicate(true)
	lv_map[skill_id] = get_skill_level(skill_id) + 1
	player["skill_levels"] = lv_map
	state_changed.emit()
	return true


func get_resident_perk_value(stat_key: String) -> float:
	var total: float = 0.0
	for rid_v: Variant in player.get("residents", []):
		var r_def: Dictionary = DataDB.get_resident(str(rid_v))
		var perk: Dictionary = r_def.get("perk", {})
		if str(perk.get("stat", "")) == stat_key:
			total += float(perk.get("value", 0.0))
	return total


func get_discounted_cost(raw_cost: Dictionary, discount_stat: String) -> Dictionary:
	var disc: float = clampf(get_resident_perk_value(discount_stat), 0.0, 0.50)
	var out: Dictionary = {}
	for k: Variant in raw_cost.keys():
		var amt: int = int(raw_cost[k])
		if amt <= 0:
			continue
		out[str(k)] = max(1, int(round(float(amt) * (1.0 - disc))))
	return out


func get_material_sell_value_with_perks(base_val: int) -> int:
	var bonus: float = get_resident_perk_value("shop_sell_bonus")
	return max(1, int(round(float(base_val) * (1.0 + bonus))))


func get_equipment_sell_value_with_perks(eq: Dictionary) -> int:
	var base_val: int = DataDB.get_equipment_sell_value(eq)
	var bonus: float = get_resident_perk_value("shop_sell_bonus")
	return max(1, int(round(float(base_val) * (1.0 + bonus))))


func compute_homeland_prosperity() -> Dictionary:
	var decor_cnt: int = 0
	var bldg_cnt: int = 0
	var env_cnt: int = 0
	var score: int = 0
	for obj_v: Variant in homeland.get("placed_objects", []):
		if typeof(obj_v) != TYPE_DICTIONARY:
			continue
		var b_def: Dictionary = DataDB.get_building(str((obj_v as Dictionary).get("building_id", "")))
		var cat: String = str(b_def.get("category", ""))
		if cat == "decor":
			decor_cnt += 1
			score += int(b_def.get("prosperity", 10))
		elif cat == "functional":
			bldg_cnt += 1
			score += int(b_def.get("prosperity", 20))
		elif cat == "environment":
			env_cnt += 1
			score += 8
	var road_cnt: int = (homeland.get("roads", []) as Array).size()
	var res_cnt: int = (player.get("residents", []) as Array).size()
	score += min(40, road_cnt) * 2 + res_cnt * 15
	var pros_bonus: float = get_resident_perk_value("prosperity_bonus_ratio")
	score = int(round(float(score) * (1.0 + pros_bonus)))
	var rank_zh: String = "拓荒營地"
	if score >= 100:
		rank_zh = "初興小村"
	var best_thr: int = 0
	for m_v: Variant in DataDB.cosmetics_data.get("prosperity_milestones", []):
		if typeof(m_v) != TYPE_DICTIONARY:
			continue
		var m_def: Dictionary = m_v
		var thr: int = int(m_def.get("threshold", 0))
		if thr > best_thr and score >= thr:
			best_thr = thr
			rank_zh = str(m_def.get("rank_zh", rank_zh))
	return {
		"score": score,
		"rank_zh": rank_zh,
		"decor_count": decor_cnt,
		"road_count": road_cnt,
		"building_count": bldg_cnt,
		"env_count": env_cnt,
		"resident_count": res_cnt
	}


func start_expedition(exp_id: String) -> bool:
	var active_exp: Dictionary = homeland.get("expedition", {})
	if not active_exp.is_empty():
		return false
	var def: Dictionary = DataDB.get_expedition(exp_id)
	if def.is_empty():
		return false
	homeland["expedition"] = {
		"id": exp_id,
		"progress": 0,
		"required": max(1, int(def.get("battles_required", 1)))
	}
	state_changed.emit()
	return true


func advance_expedition_battle(count: int = 1) -> void:
	var active_exp: Dictionary = homeland.get("expedition", {})
	if active_exp.is_empty() or count <= 0:
		return
	var req: int = max(1, int(active_exp.get("required", 1)))
	var next_prog: int = min(req, int(active_exp.get("progress", 0)) + count)
	if next_prog != int(active_exp.get("progress", 0)):
		active_exp["progress"] = next_prog
		homeland["expedition"] = active_exp
		state_changed.emit()


func get_expedition_speedup_cost() -> int:
	var active_exp: Dictionary = homeland.get("expedition", {})
	if active_exp.is_empty():
		return 0
	var def: Dictionary = DataDB.get_expedition(str(active_exp.get("id", "")))
	var base_cost: int = int(def.get("speedup_gold_cost", 20))
	var disc: float = clampf(get_resident_perk_value("expedition_speedup_discount"), 0.0, 0.50)
	return max(5, int(round(float(base_cost) * (1.0 - disc))))


func claim_expedition(speedup_with_gold: bool = false, rng: RandomNumberGenerator = null) -> Dictionary:
	var active_exp: Dictionary = homeland.get("expedition", {})
	if active_exp.is_empty():
		return {"ok": false, "error": "no_active_expedition"}
	var def: Dictionary = DataDB.get_expedition(str(active_exp.get("id", "")))
	if def.is_empty():
		homeland["expedition"] = {}
		return {"ok": false, "error": "unknown_expedition"}
	var prog: int = int(active_exp.get("progress", 0))
	var req: int = max(1, int(active_exp.get("required", 1)))
	if prog < req:
		if not speedup_with_gold:
			return {"ok": false, "error": "not_ready"}
		var gold_cost: int = get_expedition_speedup_cost()
		if not spend_materials({"gold": gold_cost}):
			return {"ok": false, "error": "insufficient_gold"}

	var use_rng: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		use_rng.randomize()
	var res_cnt: int = max(1, (player.get("residents", []) as Array).size())
	var bonus_mult: float = 1.0 + get_resident_perk_value("expedition_bonus_ratio") + get_resident_perk_value("realm_material_bonus") + float(res_cnt - 3) * 0.05
	var rewards: Dictionary = {}
	var base_r: Dictionary = def.get("base_rewards", {})
	for k: Variant in base_r.keys():
		var iid: String = str(k)
		var amt: int = max(1, int(round(float(base_r[k]) * maxf(1.0, bonus_mult))))
		rewards[iid] = amt
		add_material(iid, amt)

	var shards_pool: Array[String] = ["wood_shard", "water_shard", "fire_shard", "earth_shard"]
	var guaranteed: int = int(def.get("guaranteed_shards", 0))
	for _s in range(guaranteed):
		var sh: String = shards_pool[use_rng.randi_range(0, shards_pool.size() - 1)]
		rewards[sh] = int(rewards.get(sh, 0)) + 1
		add_material(sh, 1)
	if guaranteed == 0 and use_rng.randf() < float(def.get("random_shard_chance", 0.0)):
		var sh_b: String = shards_pool[use_rng.randi_range(0, shards_pool.size() - 1)]
		rewards[sh_b] = int(rewards.get(sh_b, 0)) + 1
		add_material(sh_b, 1)

	homeland["expedition"] = {}
	state_changed.emit()
	return {"ok": true, "name_zh": str(def.get("name_zh", "")), "rewards": rewards}


func save_env_preset(slot_idx: int, preset_name: String = "") -> bool:
	if slot_idx < 0 or slot_idx >= 3:
		return false
	var presets: Array = homeland.get("env_presets", [])
	while presets.size() < 3:
		presets.append({})
	var env_objs: Array = []
	for obj_v: Variant in homeland.get("placed_objects", []):
		if typeof(obj_v) != TYPE_DICTIONARY:
			continue
		var obj: Dictionary = obj_v
		var b_def: Dictionary = DataDB.get_building(str(obj.get("building_id", "")))
		if str(b_def.get("category", "")) == "environment":
			var c_arr: Array = obj.get("cell", [0, 0])
			env_objs.append({"building_id": str(obj.get("building_id", "")), "cell": [int(c_arr[0]), int(c_arr[1])]})
	var label: String = preset_name.strip_edges()
	if label.is_empty():
		var w: Dictionary = homeland.get("computed_env_weights", {})
		label = "木%d 水%d 火%d 土%d" % [int(w.get("wood", 0)), int(w.get("water", 0)), int(w.get("fire", 0)), int(w.get("earth", 0))]
	presets[slot_idx] = {
		"name": label,
		"objects": env_objs,
		"weights": (homeland.get("computed_env_weights", {}) as Dictionary).duplicate(true)
	}
	homeland["env_presets"] = presets
	state_changed.emit()
	return true


func apply_env_preset(slot_idx: int) -> Dictionary:
	var presets: Array = homeland.get("env_presets", [])
	if slot_idx < 0 or slot_idx >= presets.size() or typeof(presets[slot_idx]) != TYPE_DICTIONARY:
		return {"ok": false, "placed": 0, "skipped": 0}
	var p: Dictionary = presets[slot_idx]
	if p.is_empty() or not p.has("objects"):
		return {"ok": false, "placed": 0, "skipped": 0}
	# 僅替換 category=="environment"，保留全部功能建築、房屋、裝飾與道路
	var kept: Array = []
	for obj_v: Variant in homeland.get("placed_objects", []):
		if typeof(obj_v) != TYPE_DICTIONARY:
			continue
		var obj: Dictionary = obj_v
		var b_def: Dictionary = DataDB.get_building(str(obj.get("building_id", "")))
		if str(b_def.get("category", "")) != "environment":
			kept.append(obj)
	homeland["placed_objects"] = kept

	var placed_cnt: int = 0
	var skipped_cnt: int = 0
	for entry_v: Variant in p.get("objects", []):
		var entry: Dictionary = entry_v
		var bid: String = str(entry.get("building_id", ""))
		var c_arr: Array = entry.get("cell", [0, 0])
		var cell := Vector2i(int(c_arr[0]), int(c_arr[1]))
		if can_place_homeland_object(bid, cell):
			place_homeland_object(bid, cell)
			placed_cnt += 1
		else:
			skipped_cnt += 1
	recompute_env_weights()
	state_changed.emit()
	return {"ok": true, "placed": placed_cnt, "skipped": skipped_cnt}


func clear_env_preset(slot_idx: int) -> bool:
	var presets: Array = homeland.get("env_presets", [])
	if slot_idx < 0 or slot_idx >= presets.size():
		return false
	presets[slot_idx] = {}
	homeland["env_presets"] = presets
	state_changed.emit()
	return true


## ─── v1.1.0 幸運拉霸攤（純遊戲內金幣娛樂抽獎，雙重保底） ───

func get_gacha_cost(spin_count: int = 1) -> int:
	if spin_count >= 5:
		return int(DataDB.gacha_data.get("five_spin_cost_gold", 180))
	return int(DataDB.gacha_data.get("spin_cost_gold", 40))


func spin_lucky_slot(spin_count: int = 1, rng: RandomNumberGenerator = null) -> Dictionary:
	if is_in_combat:
		return {"ok": false, "error": "in_combat"}
	var count: int = 5 if spin_count >= 5 else 1
	var cost_gold: int = get_gacha_cost(count)
	if not spend_materials({"gold": cost_gold}):
		return {"ok": false, "error": "insufficient_gold", "cost_gold": cost_gold}

	var use_rng: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		use_rng.randomize()
	var machine := SlotMachineRef.new(DataDB.gacha_data)
	var loot_gen := LootGeneratorRef.new(DataDB.affixes_data)
	var gacha_state: Dictionary = (player.get("gacha", {}) as Dictionary).duplicate(true)
	if not gacha_state.has("last_results"):
		gacha_state["last_results"] = []
	var base_ilvl: int = max(1, max(int(player.get("level", 1)), int(player.get("best_realm_floor", 1))))

	var results: Array[Dictionary] = []
	var history: Array = gacha_state.get("last_results", [])
	for _i in range(count):
		var spin_res: Dictionary = machine.evaluate_spin(gacha_state, base_ilvl, 0.08, use_rng, loot_gen)
		gacha_state["total_spins"] = int(gacha_state.get("total_spins", 0)) + 1
		gacha_state["spins_since_rare"] = int(spin_res["next_spins_since_rare"])
		gacha_state["spins_since_legendary"] = int(spin_res["next_spins_since_legendary"])

		# 發放獎勵
		var mats: Dictionary = spin_res.get("materials", {})
		for mid_v: Variant in mats.keys():
			add_material(str(mid_v), int(mats[mid_v]))
		var cons: Dictionary = spin_res.get("consumables", {})
		for cid_v: Variant in cons.keys():
			add_consumable(str(cid_v), int(cons[cid_v]))
		var bonus_gems: int = int(spin_res.get("bonus_gems", 0))
		if bonus_gems > 0:
			add_gems(bonus_gems)
		var eq_out: Dictionary = spin_res.get("equipment", {})
		if not eq_out.is_empty():
			var inv: Array = player.get("inventory_equipment", [])
			inv.append(eq_out)
			player["inventory_equipment"] = inv

		# 精簡歷史紀錄
		var sym_icons: PackedStringArray = []
		for sid_r: String in spin_res.get("reels", []):
			sym_icons.append(str(machine.get_symbol_def(sid_r).get("icon", "✦")))
		var reward_summary: String = str(spin_res.get("label_zh", ""))
		if not eq_out.is_empty():
			reward_summary += " → [Lv.%d %s]%s" % [
				int(eq_out.get("item_level", 1)),
				DataDB.get_rarity_display_name(str(eq_out.get("rarity", "common"))),
				str(eq_out.get("name_zh", ""))
			]
		if not str(spin_res.get("pity_triggered", "")).is_empty():
			reward_summary = "[保底] " + reward_summary
		history.push_front("%s｜%s" % ["".join(sym_icons), reward_summary])
		while history.size() > 8:
			history.pop_back()
		spin_res["summary_line"] = "%s｜%s" % ["".join(sym_icons), reward_summary]
		results.append(spin_res)

	gacha_state["last_results"] = history
	player["gacha"] = gacha_state
	state_changed.emit()
	return {
		"ok": true,
		"cost_gold": cost_gold,
		"count": count,
		"results": results,
		"gacha_state": gacha_state
	}


## ─── v1.2.0 免費可肝星鑽（Gems）與純視覺外觀工坊（零 Pay-to-Win） ───

func _make_default_cosmetics_state() -> Dictionary:
	return {
		"owned": ["aura_none", "trail_none", "theme_morning", "slot_carnival"],
		"equipped": {
			"hero_aura": "aura_none",
			"hero_trail": "trail_none",
			"homeland_theme": "theme_morning",
			"slot_skin": "slot_carnival"
		},
		"claimed_prosperity_milestones": [],
		"first_boss_gem_claims": []
	}


func get_gems() -> int:
	return max(0, int(player.get("gems", 0)))


func add_gems(amount: int) -> void:
	if amount <= 0:
		return
	player["gems"] = get_gems() + amount
	state_changed.emit()


func spend_gems(amount: int) -> bool:
	if amount < 0:
		return false
	if get_gems() < amount:
		return false
	player["gems"] = get_gems() - amount
	state_changed.emit()
	return true


func _ensure_cosmetics_state() -> Dictionary:
	if not player.has("cosmetics") or typeof(player["cosmetics"]) != TYPE_DICTIONARY:
		player["cosmetics"] = _make_default_cosmetics_state()
	return player["cosmetics"] as Dictionary


func is_cosmetic_owned(cosmetic_id: String) -> bool:
	var c_state: Dictionary = _ensure_cosmetics_state()
	return (c_state.get("owned", []) as Array).has(cosmetic_id)


func get_equipped_cosmetic(category: String) -> String:
	var c_state: Dictionary = _ensure_cosmetics_state()
	var eq_d: Dictionary = c_state.get("equipped", {})
	if eq_d.has(category):
		return str(eq_d[category])
	for cat_v: Variant in DataDB.get_cosmetic_categories():
		var cd: Dictionary = cat_v
		if str(cd.get("id", "")) == category:
			return str(cd.get("default_id", ""))
	return ""


func get_equipped_cosmetic_def(category: String) -> Dictionary:
	var cid: String = get_equipped_cosmetic(category)
	var def: Dictionary = DataDB.get_cosmetic(cid)
	if not def.is_empty():
		return def
	return {"id": cid, "category": category, "style": "none", "color_hex": "#64B5F6", "secondary_hex": "#B3E5FC"}


func buy_cosmetic(cosmetic_id: String) -> Dictionary:
	var def: Dictionary = DataDB.get_cosmetic(cosmetic_id)
	if def.is_empty():
		return {"ok": false, "error": "unknown_cosmetic"}
	var c_state: Dictionary = _ensure_cosmetics_state()
	var owned: Array = c_state.get("owned", [])
	if owned.has(cosmetic_id):
		return {"ok": false, "error": "already_owned"}
	var cost: int = max(0, int(def.get("cost_gems", 0)))
	if not spend_gems(cost):
		return {"ok": false, "error": "insufficient_gems", "cost_gems": cost}
	owned.append(cosmetic_id)
	c_state["owned"] = owned
	var cat: String = str(def.get("category", ""))
	var eq_d: Dictionary = c_state.get("equipped", {})
	if not cat.is_empty():
		eq_d[cat] = cosmetic_id
	c_state["equipped"] = eq_d
	player["cosmetics"] = c_state
	state_changed.emit()
	return {"ok": true, "cosmetic": def, "cost_gems": cost}


func equip_cosmetic(cosmetic_id: String) -> bool:
	var def: Dictionary = DataDB.get_cosmetic(cosmetic_id)
	if def.is_empty() or not is_cosmetic_owned(cosmetic_id):
		return false
	var c_state: Dictionary = _ensure_cosmetics_state()
	var cat: String = str(def.get("category", ""))
	if cat.is_empty():
		return false
	var eq_d: Dictionary = c_state.get("equipped", {})
	eq_d[cat] = cosmetic_id
	c_state["equipped"] = eq_d
	player["cosmetics"] = c_state
	state_changed.emit()
	return true


func get_claimable_prosperity_milestones() -> Array[Dictionary]:
	var pros_score: int = int(compute_homeland_prosperity().get("score", 0))
	var c_state: Dictionary = _ensure_cosmetics_state()
	var claimed: Array = c_state.get("claimed_prosperity_milestones", [])
	var ready: Array[Dictionary] = []
	for m_v: Variant in DataDB.cosmetics_data.get("prosperity_milestones", []):
		if typeof(m_v) != TYPE_DICTIONARY:
			continue
		var md: Dictionary = m_v
		var thr: int = int(md.get("threshold", 0))
		if pros_score >= thr and not claimed.has(thr):
			ready.append(md)
	return ready


func claim_prosperity_gem_milestone(threshold: int) -> Dictionary:
	var pros_score: int = int(compute_homeland_prosperity().get("score", 0))
	var target: Dictionary = {}
	for m_v: Variant in DataDB.cosmetics_data.get("prosperity_milestones", []):
		if typeof(m_v) == TYPE_DICTIONARY and int((m_v as Dictionary).get("threshold", -1)) == threshold:
			target = m_v
			break
	if target.is_empty():
		return {"ok": false, "error": "unknown_milestone"}
	if pros_score < threshold:
		return {"ok": false, "error": "not_reached"}
	var c_state: Dictionary = _ensure_cosmetics_state()
	var claimed: Array = c_state.get("claimed_prosperity_milestones", [])
	if claimed.has(threshold):
		return {"ok": false, "error": "already_claimed"}
	var reward_gems: int = max(0, int(target.get("gems", 0)))
	claimed.append(threshold)
	c_state["claimed_prosperity_milestones"] = claimed
	player["cosmetics"] = c_state
	add_gems(reward_gems)
	return {"ok": true, "threshold": threshold, "gems": reward_gems, "rank_zh": str(target.get("rank_zh", ""))}


func award_tower_boss_gems(boss_id: String) -> Dictionary:
	var rewards: Dictionary = DataDB.get_cosmetic_rewards()
	var c_state: Dictionary = _ensure_cosmetics_state()
	var claims: Array = c_state.get("first_boss_gem_claims", [])
	var is_first: bool = (not boss_id.is_empty() and not claims.has(boss_id))
	var amt: int = int(rewards.get("tower_boss_first_kill", 25)) if is_first else int(rewards.get("tower_boss_repeat_kill", 6))
	if is_first:
		claims.append(boss_id)
		c_state["first_boss_gem_claims"] = claims
		player["cosmetics"] = c_state
	add_gems(amt)
	return {"gems": amt, "is_first_kill": is_first}


func award_realm_gold_boss_gems(floor_index: int, extra_bonus: int = 0) -> int:
	var rewards: Dictionary = DataDB.get_cosmetic_rewards()
	var base_g: int = int(rewards.get("realm_gold_boss_base", 12))
	var per_5: int = int(rewards.get("realm_gold_boss_per_5_floors", 3))
	var tier_bonus: int = int(floor(float(max(1, floor_index) - 1) / 5.0)) * per_5
	var total_g: int = max(1, base_g + tier_bonus + max(0, extra_bonus))
	add_gems(total_g)
	record_realm_run_stat("gems_earned", total_g)
	return total_g


func _pick_random_shards(shard_kinds: int, shard_amount: int, rng: RandomNumberGenerator) -> Dictionary:
	var pool: Array[String] = ["wood_shard", "water_shard", "fire_shard", "earth_shard"]
	var picked: Dictionary = {}
	var count: int = mini(max(1, shard_kinds), pool.size())
	for _i in range(count):
		var idx: int = rng.randi_range(0, pool.size() - 1)
		var sid: String = pool[idx]
		pool.remove_at(idx)
		picked[sid] = int(picked.get(sid, 0)) + max(1, shard_amount)
	return picked


## 結算秘境奇遇事件房選項：檢查重複觸發與消耗、更新 run_buffs / 臨時戰利品 / 資源並標記 resolved = true。
func resolve_realm_event_choice(
	event_entry: Dictionary,
	choice_id: String,
	hero_unit: Dictionary,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	if bool(event_entry.get("resolved", false)):
		return {"ok": false, "error": "already_resolved"}
	var ev_def: Dictionary = DataDB.get_realm_event(str(event_entry.get("event_id", "")))
	if ev_def.is_empty():
		return {"ok": false, "error": "unknown_event"}
	var choice_def: Dictionary = {}
	for ch_v: Variant in ev_def.get("choices", []):
		if typeof(ch_v) == TYPE_DICTIONARY and str((ch_v as Dictionary).get("id", "")) == choice_id:
			choice_def = ch_v
			break
	if choice_def.is_empty():
		return {"ok": false, "error": "unknown_choice"}

	var mat_cost: Dictionary = choice_def.get("cost", {})
	if not mat_cost.is_empty() and not has_materials(mat_cost):
		return {"ok": false, "error": "insufficient_materials"}
	var gen := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		gen.randomize()

	if not mat_cost.is_empty():
		spend_materials(mat_cost)

	var max_hp: int = max(1, int(hero_unit.get("max_hp", player.get("max_hp", 120))))
	var cur_hp: int = max(1, int(hero_unit.get("hp", max_hp)))
	var max_mp: int = max(1, int(hero_unit.get("max_mp", player.get("max_mp", 50))))
	var cur_mp: int = max(0, int(hero_unit.get("mp", max_mp)))
	var hp_lost: int = 0
	var hp_pct_cost: float = float(choice_def.get("hp_pct_cost", 0.0))
	if hp_pct_cost > 0.0:
		var want_loss: int = max(1, int(round(float(max_hp) * hp_pct_cost)))
		hp_lost = mini(max(0, cur_hp - 1), want_loss)
		hero_unit["hp"] = max(1, cur_hp - hp_lost)
		cur_hp = int(hero_unit["hp"])

	var eff: Dictionary = choice_def.get("effect", {})
	var kind: String = str(eff.get("kind", "none"))
	var floor_idx: int = max(1, int(realm.get("floor_index", 1)))
	var rar_bonus: float = float((realm.get("floor_state", {}) as Dictionary).get("rarity_bonus", 0.0))
	var summary_parts: PackedStringArray = []
	var hp_healed: int = 0
	var dropped_eq: Dictionary = {}

	if hp_lost > 0:
		summary_parts.append("獻祭 HP -%d" % hp_lost)

	match kind:
		"heal_pct":
			hp_healed = max(1, int(round(float(max_hp) * float(eff.get("hp_pct", 0.35)))))
			var mp_healed: int = max(1, int(round(float(max_mp) * float(eff.get("mp_pct", 0.35)))))
			hero_unit["hp"] = mini(max_hp, cur_hp + hp_healed)
			hero_unit["mp"] = mini(max_mp, cur_mp + mp_healed)
			summary_parts.append("回復 HP +%d、MP +%d" % [hp_healed, mp_healed])
		"run_buff":
			var rb: Dictionary = realm.get("run_buffs", {})
			var buffs: Dictionary = eff.get("buffs", {})
			var b_parts: PackedStringArray = []
			for bk_v: Variant in buffs.keys():
				var bk: String = str(bk_v)
				var bv: float = float(buffs[bk_v])
				rb[bk] = float(rb.get(bk, 0.0)) + bv
				b_parts.append(DataDB.format_stat_entry(bk, bv))
			realm["run_buffs"] = rb
			var sh_add: int = int(eff.get("instant_shield", 0))
			if sh_add > 0:
				hero_unit["shield"] = int(hero_unit.get("shield", 0)) + sh_add
				b_parts.append("護盾 +%d" % sh_add)
			var mp_pct_b: float = float(eff.get("mp_pct", 0.0))
			if mp_pct_b > 0.0:
				var mp_add_b: int = max(1, int(round(float(max_mp) * mp_pct_b)))
				hero_unit["mp"] = mini(max_mp, cur_mp + mp_add_b)
				b_parts.append("回復 MP +%d" % mp_add_b)
			summary_parts.append("本局增益：%s" % "、".join(b_parts))
		"pending_materials":
			var pm: Dictionary = eff.get("materials", {})
			for mid_v: Variant in pm.keys():
				add_realm_pending_material(str(mid_v), int(pm[mid_v]))
			summary_parts.append("獲臨時材料：%s" % DataDB.format_materials(pm))
		"pending_materials_and_shards":
			var pms: Dictionary = eff.get("materials", {})
			for mid_ms: Variant in pms.keys():
				add_realm_pending_material(str(mid_ms), int(pms[mid_ms]))
			var ms_shards: Dictionary = _pick_random_shards(int(eff.get("shard_kinds", 2)), int(eff.get("shard_amount", 2)), gen)
			for sid_ms: String in ms_shards.keys():
				add_realm_pending_material(sid_ms, int(ms_shards[sid_ms]))
			summary_parts.append("獲臨時材料：%s、靈碎：%s" % [DataDB.format_materials(pms), DataDB.format_materials(ms_shards)])
		"pending_equipment":
			var loot_gen := LootGeneratorRef.new(DataDB.affixes_data)
			var min_r: String = str(eff.get("min_rarity", "rare"))
			var eq_roll: float = gen.randf()
			var u_ch: float = float(eff.get("unique_chance", 0.0))
			var s_ch: float = float(eff.get("set_chance", 0.0))
			var force_r: String = min_r
			if eq_roll < u_ch:
				force_r = "unique"
			elif eq_roll < u_ch + s_ch:
				force_r = "set"
			var eq: Dictionary = loot_gen.generate_equipment("", rar_bonus, gen, force_r, floor_idx + 1)
			add_realm_pending_equipment(eq)
			dropped_eq = eq
			summary_parts.append("獲臨時裝備：[Lv.%d %s]%s" % [int(eq.get("item_level", floor_idx + 1)), DataDB.get_rarity_display_name(str(eq.get("rarity", force_r))), str(eq.get("name_zh", ""))])
		"pending_card":
			var c_src: String = str(eff.get("source", "realm_gold_boss"))
			var got_cid: String = CraftCardSystemRef.roll_card_drop(DataDB.craft_cards_raw, c_src, gen, 1.0)
			if not got_cid.is_empty():
				add_realm_pending_card(got_cid, 1)
				summary_parts.append("獲臨時功能卡：【%s】×1" % str(DataDB.get_craft_card(got_cid).get("name_zh", got_cid)))
			else:
				summary_parts.append("祈禱回音未化為卡片。")
		"consumables":
			var cons: Dictionary = player.get("consumables", {})
			var items_m: Dictionary = eff.get("items", {})
			for cid_v: Variant in items_m.keys():
				var cid: String = str(cid_v)
				cons[cid] = int(cons.get(cid, 0)) + int(items_m[cid_v])
			player["consumables"] = cons
			summary_parts.append("獲補給：%s" % DataDB.format_materials(items_m))
		"random_shards":
			var shards: Dictionary = _pick_random_shards(int(eff.get("shard_kinds", 2)), int(eff.get("shard_amount", 3)), gen)
			for sid: String in shards.keys():
				add_realm_pending_material(sid, int(shards[sid]))
			summary_parts.append("獲臨時靈碎：%s" % DataDB.format_materials(shards))
		"gems_and_shards":
			var g_amt: int = max(0, int(eff.get("gems", 0)))
			if g_amt > 0:
				add_gems(g_amt)
				record_realm_run_stat("gems_earned", g_amt)
			var g_shards: Dictionary = _pick_random_shards(int(eff.get("shard_kinds", 2)), int(eff.get("shard_amount", 2)), gen)
			for sid2: String in g_shards.keys():
				add_realm_pending_material(sid2, int(g_shards[sid2]))
			summary_parts.append("星鑽 +%d、臨時靈碎：%s" % [g_amt, DataDB.format_materials(g_shards)])
		"gems_and_materials":
			var gm_gems: int = max(0, int(eff.get("gems", 0)))
			if gm_gems > 0:
				add_gems(gm_gems)
				record_realm_run_stat("gems_earned", gm_gems)
			var gm_mats: Dictionary = eff.get("materials", {})
			for mid_gm: Variant in gm_mats.keys():
				add_realm_pending_material(str(mid_gm), int(gm_mats[mid_gm]))
			summary_parts.append("星鑽 +%d、臨時材料：%s" % [gm_gems, DataDB.format_materials(gm_mats)])
		"gamble_cache":
			if gen.randf() < float(eff.get("success_chance", 0.70)):
				var gm: Dictionary = eff.get("materials", {})
				for mid2_v: Variant in gm.keys():
					add_realm_pending_material(str(mid2_v), int(gm[mid2_v]))
				var lg2 := LootGeneratorRef.new(DataDB.affixes_data)
				var eq2: Dictionary = lg2.generate_equipment("", rar_bonus + 0.15, gen, str(eff.get("min_rarity", "magic")), floor_idx)
				add_realm_pending_equipment(eq2)
				dropped_eq = eq2
				var ev_card: String = CraftCardSystemRef.roll_card_drop(DataDB.craft_cards_raw, "realm_chest", gen)
				var ev_card_note := ""
				if not ev_card.is_empty():
					add_realm_pending_card(ev_card, 1)
					ev_card_note = " ＋ 功能卡【%s】×1" % str(DataDB.get_craft_card(ev_card).get("name_zh", ev_card))
				summary_parts.append("破封大吉！獲 %s ＋ [Lv.%d %s]%s%s" % [DataDB.format_materials(gm), int(eq2.get("item_level", floor_idx)), DataDB.get_rarity_display_name(str(eq2.get("rarity", "magic"))), str(eq2.get("name_zh", "")), ev_card_note])
			else:
				var trap_loss: int = mini(max(0, cur_hp - 1), max(1, int(round(float(max_hp) * float(eff.get("trap_hp_pct", 0.10))))))
				hero_unit["hp"] = max(1, cur_hp - trap_loss)
				hp_lost += trap_loss
				var cg: int = max(0, int(eff.get("consolation_gold", 15)))
				if cg > 0:
					add_realm_pending_material("gold", cg)
				summary_parts.append("觸發機關 HP -%d，僅拾獲金幣×%d" % [trap_loss, cg])
		_:
			summary_parts.append("安然離開了奇遇地點。")

	event_entry["resolved"] = true
	record_stat("realm_events_resolved", 1)
	record_realm_run_stat("events_resolved", 1)
	sync_player_after_combat(hero_unit)
	state_changed.emit()
	return {
		"ok": true,
		"event_name": str(ev_def.get("name_zh", "")),
		"message": "｜".join(summary_parts),
		"hp_lost": hp_lost,
		"hp_healed": hp_healed,
		"effect_kind": kind,
		"dropped_equipment": dropped_eq
	}


## ─── 裝備調整功能卡背包與鐵匠鋪卡片操作 ───

func get_craft_card_count(card_id: String) -> int:
	var cards: Dictionary = player.get("craft_cards", {})
	return max(0, int(cards.get(card_id, 0)))


func get_total_craft_cards() -> int:
	var cards: Dictionary = player.get("craft_cards", {})
	var total: int = 0
	for v: Variant in cards.values():
		total += max(0, int(v))
	return total


func add_craft_card(card_id: String, amount: int = 1) -> void:
	if card_id.is_empty() or amount <= 0:
		return
	var cards: Dictionary = player.get("craft_cards", {})
	cards[card_id] = max(0, int(cards.get(card_id, 0)) + amount)
	player["craft_cards"] = cards
	state_changed.emit()


func spend_craft_card(card_id: String, amount: int = 1) -> bool:
	if amount <= 0:
		return true
	if get_craft_card_count(card_id) < amount:
		return false
	var cards: Dictionary = player.get("craft_cards", {})
	var left: int = max(0, int(cards.get(card_id, 0)) - amount)
	if left == 0:
		cards.erase(card_id)
	else:
		cards[card_id] = left
	player["craft_cards"] = cards
	state_changed.emit()
	return true


func _resolve_target_equipment(source: String, slot_or_index: Variant) -> Dictionary:
	if source == "inventory":
		var inv: Array = player.get("inventory_equipment", [])
		var idx: int = int(slot_or_index)
		if idx < 0 or idx >= inv.size() or typeof(inv[idx]) != TYPE_DICTIONARY:
			return {}
		return inv[idx] as Dictionary
	var equip: Dictionary = player.get("equipment", {})
	var sk: String = str(slot_or_index)
	var eq_v: Variant = equip.get(sk, null)
	return eq_v as Dictionary if typeof(eq_v) == TYPE_DICTIONARY else {}


func _write_target_equipment(source: String, slot_or_index: Variant, updated: Dictionary) -> void:
	if source == "inventory":
		var inv: Array = player.get("inventory_equipment", [])
		var idx: int = int(slot_or_index)
		if idx >= 0 and idx < inv.size():
			inv[idx] = updated
			player["inventory_equipment"] = inv
	else:
		var equip: Dictionary = player.get("equipment", {})
		equip[str(slot_or_index)] = updated
		player["equipment"] = equip
	state_changed.emit()


## 詞綴洗鍊：無鎖定卡時僅能全洗；有鎖定卡時可勾選多條留存（每條耗 1 張鎖定卡＋洗鍊材料）。
func apply_equipment_reroll(source: String, slot_or_index: Variant, locked_indices: Array = [], rng: RandomNumberGenerator = null) -> Dictionary:
	var eq: Dictionary = _resolve_target_equipment(source, slot_or_index)
	if eq.is_empty():
		return {"ok": false, "reason": "找不到目標裝備。"}
	var owned_lock: int = get_craft_card_count(CraftCardSystemRef.CARD_LOCK_REROLL)
	var chk: Dictionary = CraftCardSystemRef.can_reroll_with_locks(eq, locked_indices, owned_lock)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "reason": str(chk.get("reason", "無法洗鍊。"))}

	var safe_locks: Array = chk.get("sanitized_indices", [])
	var cards_needed: int = int(chk.get("cards_needed", 0))
	var forge_cfg: Dictionary = DataDB.recipes_data.get("forge", {})
	var base_rr: Dictionary = forge_cfg.get("reroll_cost", {"gold": 30, "stone_chunk": 3})
	var raw_mat_cost: Dictionary = CraftCardSystemRef.compute_lock_reroll_material_cost(base_rr, DataDB.craft_cards_raw, cards_needed)
	var mat_cost: Dictionary = get_discounted_cost(raw_mat_cost, "forge_discount")
	if not has_materials(mat_cost):
		return {"ok": false, "reason": "材料不足，需 %s。" % DataDB.format_materials(mat_cost)}
	if cards_needed > 0 and get_craft_card_count(CraftCardSystemRef.CARD_LOCK_REROLL) < cards_needed:
		return {"ok": false, "reason": "鎖定洗鍊卡不足。"}

	if not spend_materials(mat_cost):
		return {"ok": false, "reason": "扣除材料失敗。"}
	if cards_needed > 0:
		spend_craft_card(CraftCardSystemRef.CARD_LOCK_REROLL, cards_needed)

	var lg := LootGeneratorRef.new(DataDB.affixes_data)
	var updated: Dictionary = lg.reroll_equipment(eq, rng, -1, safe_locks)
	record_stat("forge_actions", 1)
	_write_target_equipment(source, slot_or_index, updated)
	return {
		"ok": true,
		"equipment": updated,
		"locked_count": cards_needed,
		"material_cost": mat_cost
	}


## 神聖重骰卡：不變更詞綴與階級，重新骰取各詞綴在其 T1～T5 區間內的數值。
func apply_equipment_divine_card(source: String, slot_or_index: Variant, rng: RandomNumberGenerator = null) -> Dictionary:
	var eq: Dictionary = _resolve_target_equipment(source, slot_or_index)
	if eq.is_empty():
		return {"ok": false, "reason": "找不到目標裝備。"}
	var owned: int = get_craft_card_count(CraftCardSystemRef.CARD_DIVINE_ROLL)
	var chk: Dictionary = CraftCardSystemRef.can_divine_reroll(eq, DataDB.affixes_data, owned)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "reason": str(chk.get("reason", "無法使用神聖重骰卡。"))}

	var raw_cost: Dictionary = CraftCardSystemRef.get_card_material_cost(DataDB.craft_cards_raw, CraftCardSystemRef.CARD_DIVINE_ROLL)
	var mat_cost: Dictionary = get_discounted_cost(raw_cost, "forge_discount")
	if not has_materials(mat_cost):
		return {"ok": false, "reason": "材料不足，需 %s。" % DataDB.format_materials(mat_cost)}
	if not spend_materials(mat_cost):
		return {"ok": false, "reason": "扣除材料失敗。"}
	spend_craft_card(CraftCardSystemRef.CARD_DIVINE_ROLL, 1)

	var lg := LootGeneratorRef.new(DataDB.affixes_data)
	var updated: Dictionary = lg.divine_reroll_equipment(eq, rng)
	record_stat("forge_actions", 1)
	_write_target_equipment(source, slot_or_index, updated)
	return {
		"ok": true,
		"equipment": updated,
		"material_cost": mat_cost
	}


## 昇華升階卡：詞綴未滿時新增 1 條詞綴；已滿時隨機將 1 條未達 T1 的詞綴升 1 階。
func apply_equipment_exalt_card(source: String, slot_or_index: Variant, rng: RandomNumberGenerator = null) -> Dictionary:
	var eq: Dictionary = _resolve_target_equipment(source, slot_or_index)
	if eq.is_empty():
		return {"ok": false, "reason": "找不到目標裝備。"}
	var owned: int = get_craft_card_count(CraftCardSystemRef.CARD_EXALT_TIER)
	var chk: Dictionary = CraftCardSystemRef.can_exalt_or_upgrade(eq, DataDB.affixes_data, owned)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "reason": str(chk.get("reason", "無法使用昇華升階卡。"))}

	var raw_cost: Dictionary = CraftCardSystemRef.get_card_material_cost(DataDB.craft_cards_raw, CraftCardSystemRef.CARD_EXALT_TIER)
	var mat_cost: Dictionary = get_discounted_cost(raw_cost, "forge_discount")
	if not has_materials(mat_cost):
		return {"ok": false, "reason": "材料不足，需 %s。" % DataDB.format_materials(mat_cost)}

	var lg := LootGeneratorRef.new(DataDB.affixes_data)
	var ex_res: Dictionary = lg.exalt_or_upgrade_equipment(eq, rng)
	if not bool(ex_res.get("ok", false)):
		return {"ok": false, "reason": str(ex_res.get("reason", "昇華失敗。"))}

	if not spend_materials(mat_cost):
		return {"ok": false, "reason": "扣除材料失敗。"}
	spend_craft_card(CraftCardSystemRef.CARD_EXALT_TIER, 1)

	var updated: Dictionary = ex_res["equipment"]
	record_stat("forge_actions", 1)
	_write_target_equipment(source, slot_or_index, updated)
	return {
		"ok": true,
		"mode": str(ex_res.get("mode", "")),
		"equipment": updated,
		"changed_affix": ex_res.get("changed_affix", {}),
		"old_tier": int(ex_res.get("old_tier", 0)),
		"new_tier": int(ex_res.get("new_tier", 0)),
		"material_cost": mat_cost
	}


## ─── v1.14.0 戰鬥倍速偏好（1×／2× 持久化）與共用主塔敵人／勝利結算 ───

func get_combat_speed() -> int:
	var set_d: Dictionary = player.get("settings", {})
	return 2 if int(set_d.get("combat_speed", 1)) >= 2 else 1


func set_combat_speed(spd: int) -> int:
	var clamped: int = 2 if spd >= 2 else 1
	var set_d: Dictionary = player.get("settings", {})
	set_d["combat_speed"] = clamped
	player["settings"] = set_d
	state_changed.emit()
	return clamped


func toggle_combat_speed() -> int:
	return set_combat_speed(2 if get_combat_speed() == 1 else 1)


func get_combat_speed_scale() -> float:
	return 0.5 if get_combat_speed() >= 2 else 1.0


## 統一建構固定主塔戰鬥單位（供獨立戰鬥畫面、主塔檢視與一鍵掃蕩共用）。
func build_tower_enemy_unit(enemy_entry: Dictionary, floor_num: int) -> Dictionary:
	var eid: String = str(enemy_entry.get("enemy_id", "wood_treant"))
	var def: Dictionary = DataDB.get_enemy(eid)
	if def.is_empty():
		def = DataDB.get_enemy("wood_treant")
	var base_stats: Dictionary = def.get("stats", {})
	var mults: Dictionary = enemy_entry.get("stat_multiplier", {})
	var max_hp: int = int(round(float(base_stats.get("max_hp", 60)) * float(mults.get("max_hp", 1.0))))
	var atk: int = int(round(float(base_stats.get("atk", 12)) * float(mults.get("atk", 1.0))))
	var def_val: int = int(round(float(base_stats.get("def", 4)) * float(mults.get("def", 1.0))))
	var name_zh: String = str(enemy_entry.get("name_override", def.get("name_zh", "怪物")))
	var inst_key: String = str(enemy_entry.get("instance_id", enemy_entry.get("id", eid)))
	var bar_cfg_raw: Variant = def.get("elemental_barrier", null)
	var bar_cfg: Dictionary = (bar_cfg_raw as Dictionary) if typeof(bar_cfg_raw) == TYPE_DICTIONARY else {}
	var bar_max: int = max(0, int(bar_cfg.get("max_points", 0)))
	var bar_elem: String = str(bar_cfg.get("element", def.get("element", "wood")))
	var chg_cfg_raw: Variant = def.get("charge_skill", null)
	var chg_cfg: Dictionary = (chg_cfg_raw as Dictionary).duplicate(true) if typeof(chg_cfg_raw) == TYPE_DICTIONARY else {}
	var unit := {
		"enemy_id": eid,
		"name_zh": name_zh,
		"element": str(def.get("element", "physical")),
		"is_boss": bool(def.get("is_boss", false)),
		"hp": max_hp,
		"max_hp": max_hp,
		"atk": atk,
		"def": def_val,
		"speed": int(base_stats.get("speed", 10)),
		"resistances": (def.get("resistances", {}) as Dictionary).duplicate(true),
		"on_hit_status": def.get("on_hit_status", null),
		"barrier_element": bar_elem,
		"barrier_max": bar_max,
		"barrier_points": bar_max,
		"charge_skill": chg_cfg,
		"charge_counter": 0,
		"charge_state": "",
		"stunned_turns": 0,
		"broken_vuln_turns": 0,
		"statuses": {},
		"cooldowns": {},
		"shield": 0,
		"is_guarding": false,
		"_def": def
	}
	var tier_tag: String = "boss" if bool(def.get("is_boss", false)) else "normal"
	var det_seed: int = floor_num * 997 + inst_key.hash()
	var scaler := EnemyScalerRef.new(DataDB.combat_balance)
	scaler.apply_floor_scaling_and_affixes(unit, floor_num, "tower", tier_tag, det_seed)
	if is_tower_nightmare():
		scaler.apply_nightmare_scaling(unit, floor_num, det_seed)
		unit["name_zh"] = "【惡夢】" + str(unit["name_zh"])
	return unit


## 統一結算固定主塔敵人擊敗（同時服務手動戰鬥與弱怪一鍵掃蕩，確保經驗、掉落、惡夢裝、居民與委託完全一致）。
func settle_tower_enemy_victory(
	enemy_unit: Dictionary,
	floor_num: int,
	instance_id: String,
	rng: RandomNumberGenerator = null,
	is_quick_sweep: bool = false
) -> Dictionary:
	if not instance_id.is_empty():
		mark_tower_flag(floor_num, "defeated_enemies", instance_id)
	record_stat("total_kills", 1)
	record_bounty_event("enemy_kill", 1)
	if is_quick_sweep:
		record_stat("quick_sweeps", 1)

	var is_nm: bool = is_tower_nightmare()
	if is_nm:
		record_bounty_event("nightmare_kill", 1)
	var nm_cfg: Dictionary = (DataDB.combat_balance.get("tower_rules", {}) as Dictionary).get("nightmare_mode", {})
	var gold_mult: float = float(nm_cfg.get("gold_mult", 1.80)) if is_nm else 1.0
	var mat_mult: float = float(nm_cfg.get("material_mult", 1.50)) if is_nm else 1.0
	var exp_mult: float = float(nm_cfg.get("exp_mult", 1.75)) if is_nm else 1.0

	var enemy_def: Dictionary = enemy_unit.get("_def", {})
	if enemy_def.is_empty():
		enemy_def = DataDB.get_enemy(str(enemy_unit.get("enemy_id", "")))
	record_enemy_kill(str(enemy_def.get("id", enemy_unit.get("enemy_id", ""))))
	var base_drops: Dictionary = {}
	for drop_var: Variant in enemy_def.get("neutral_drops", []):
		var d: Dictionary = drop_var
		var raw_amt: int = int(d.get("min", 1))
		var iid: String = str(d.get("item_id", ""))
		if not iid.is_empty():
			var amt: int = max(1, int(round(float(raw_amt) * (gold_mult if iid == "gold" else mat_mult))))
			add_material(iid, amt)
			base_drops[iid] = amt

	var elem_map: Dictionary = DataDB.realm_rules.get("reverse_drop", {}).get("element_material_map", {})
	var base_elem: String = str(enemy_def.get("element", enemy_unit.get("element", "")))
	var elem_mat: String = str(elem_map.get(base_elem, ""))
	if not elem_mat.is_empty():
		var shard_amt: int = max(1, int(round(1.0 * mat_mult)))
		add_material(elem_mat, shard_amt)
		base_drops[elem_mat] = int(base_drops.get(elem_mat, 0)) + shard_amt

	var exp_gain: int = max(1, int(round(float(int(enemy_def.get("base_exp", 15))) * exp_mult)))
	var lv_res: Dictionary = add_exp(exp_gain)
	advance_expedition_battle(1)

	var bonus_notes: PackedStringArray = []
	if bool(lv_res.get("leveled_up", false)):
		bonus_notes.append("★ 升級 Lv.%d（HP／MP 全回復！）" % int(lv_res["new_level"]))
	var boss_relic_id: String = str(enemy_def.get("boss_relic_id", ""))
	if not boss_relic_id.is_empty():
		if unlock_relic(boss_relic_id):
			var r_def: Dictionary = DataDB.get_relic(boss_relic_id)
			bonus_notes.append("遺物【%s】" % str(r_def.get("name_zh", boss_relic_id)))
	var boss_rune_id: String = str(enemy_def.get("boss_rune_id", ""))
	if not boss_rune_id.is_empty():
		add_rune(boss_rune_id, 1)
		var rn_def: Dictionary = DataDB.get_rune(boss_rune_id)
		bonus_notes.append("符文【%s】×1" % str(rn_def.get("name_zh", boss_rune_id)))

	var drop_rng := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		drop_rng.randomize()
	var is_boss: bool = bool(enemy_def.get("is_boss", false))
	if is_boss:
		record_bounty_event("tower_boss_kill", 1)
		var gem_res: Dictionary = award_tower_boss_gems(str(enemy_def.get("id", "")))
		var g_amt: int = int(gem_res.get("gems", 0))
		if g_amt > 0:
			bonus_notes.append("星鑽 +%d%s" % [g_amt, "（首殺！）" if bool(gem_res.get("is_first_kill", false)) else ""])
		var boss_card_id: String = CraftCardSystemRef.roll_card_drop(DataDB.craft_cards_raw, "tower_boss", drop_rng)
		if not boss_card_id.is_empty():
			add_craft_card(boss_card_id, 1)
			var c_def: Dictionary = DataDB.get_craft_card(boss_card_id)
			bonus_notes.append("功能卡【%s】×1" % str(c_def.get("name_zh", boss_card_id)))

	var dropped_eq: Dictionary = {}
	var cleared_tower_20f: bool = false
	var first_tower_20f_clear: bool = false

	if is_nm:
		var eq_ilvl: int = floor_num + int(nm_cfg.get("equip_ilvl_bonus", 8))
		var should_drop_eq: bool = is_boss or (drop_rng.randf() < float(nm_cfg.get("equip_drop_chance", 0.35)))
		if should_drop_eq:
			var loot_gen := LootGeneratorRef.new(DataDB.affixes_data)
			var force_rar: String = ""
			if is_boss:
				var boss_rar_roll: float = drop_rng.randf()
				force_rar = "unique" if boss_rar_roll < 0.25 else ("set" if boss_rar_roll < 0.50 else str(nm_cfg.get("boss_equip_min_rarity", "rare")))
			var nm_eq: Dictionary = loot_gen.generate_equipment("", 0.35, drop_rng, force_rar, eq_ilvl)
			var inv: Array = player.get("inventory_equipment", [])
			inv.append(nm_eq)
			player["inventory_equipment"] = inv
			dropped_eq = nm_eq
			bonus_notes.append("惡夢裝備【%s】(iLv.%d)" % [str(nm_eq.get("name_zh", "裝備")), int(nm_eq.get("item_level", eq_ilvl))])
		if is_boss:
			var nm_gems: int = int(nm_cfg.get("boss_bonus_gems", 10))
			if nm_gems > 0:
				add_gems(nm_gems)
				bonus_notes.append("惡夢頭目星鑽 +%d" % nm_gems)
			var extra_cards: int = max(0, int(nm_cfg.get("boss_bonus_cards", 1)))
			for _ci in range(extra_cards):
				var nm_cid: String = CraftCardSystemRef.roll_card_drop(DataDB.craft_cards_raw, "tower_boss", drop_rng)
				if not nm_cid.is_empty():
					add_craft_card(nm_cid, 1)
					var nm_cdef: Dictionary = DataDB.get_craft_card(nm_cid)
					bonus_notes.append("惡夢加碼卡【%s】×1" % str(nm_cdef.get("name_zh", nm_cid)))

	if str(enemy_def.get("id", "")) == str(nm_cfg.get("unlock_boss_id", "boss_cavern_monarch")):
		cleared_tower_20f = true
		var joined_20: Array[Dictionary] = check_and_unlock_residents(floor_num)
		for rd: Dictionary in joined_20:
			bonus_notes.append("新居民【%s】" % str(rd.get("name_zh", "")))
		if is_nm:
			bonus_notes.append("🔥 恭喜制霸惡夢主塔 20F！（可於主塔重置惡夢再次挑戰）")
		else:
			bonus_notes.append("★ 恭喜通關固定主塔 20F！")
			if unlock_tower_nightmare():
				first_tower_20f_clear = true
				bonus_notes.append("🔥 已正式解鎖【無盡隨機秘境】與【惡夢主塔 NG+】！回村可佈置環境挑戰無盡秘境")
	elif is_boss:
		var joined_b: Array[Dictionary] = check_and_unlock_residents(floor_num)
		for rd: Dictionary in joined_b:
			bonus_notes.append("新居民【%s】" % str(rd.get("name_zh", "")))

	var extra_text: String = ("｜" + "、".join(bonus_notes)) if not bonus_notes.is_empty() else ""
	var notice: String = "擊敗【%s】！EXP +%d、戰利品 %s%s" % [
		str(enemy_unit.get("name_zh", "")),
		exp_gain,
		DataDB.format_materials(base_drops),
		extra_text
	]
	state_changed.emit()
	return {
		"exp_gain": exp_gain,
		"lv_res": lv_res,
		"drops": base_drops,
		"bonus_notes": bonus_notes,
		"notice": notice,
		"dropped_equipment": dropped_eq,
		"cleared_tower_20f": cleared_tower_20f,
		"first_tower_20f_clear": first_tower_20f_clear
	}


## ─── v1.15.0 16 項里程碑成就系統與鐵匠鋪裝備淬鍊升等（iLv +1） ───

func record_stat(stat_key: String, delta: int = 1) -> int:
	if delta == 0:
		return int((player.get("stats_log", {}) as Dictionary).get(stat_key, 0))
	var sl: Dictionary = player.get("stats_log", {})
	var nxt: int = max(0, int(sl.get(stat_key, 0)) + delta)
	sl[stat_key] = nxt
	player["stats_log"] = sl
	if delta > 0:
		match stat_key:
			"forge_actions":
				record_bounty_event("forge_action", delta)
			"realm_events_resolved":
				record_bounty_event("realm_event_resolved", delta)
			"reactions_triggered":
				record_bounty_event("reaction_triggered", delta)
			"barriers_broken":
				record_bounty_event("barrier_broken", delta)
			"charges_interrupted":
				record_bounty_event("charge_countered", delta)
	return nxt


func get_achievement_metrics() -> Dictionary:
	var sl: Dictionary = player.get("stats_log", {})
	var pros: Dictionary = compute_homeland_prosperity()
	var tc := TalentCalcRef.new(DataDB.talent_tree_data)
	var active_ks: int = tc.get_active_keystones(player.get("allocated_talents", [])).size()
	var active_sets_n: int = 0
	for s_entry: Dictionary in get_active_equipment_sets():
		if bool(s_entry.get("active", false)):
			active_sets_n += 1
	return {
		"total_kills": int(sl.get("total_kills", 0)),
		"tower_max_floor": int(tower.get("unlocked_max_floor", 1)),
		"nightmare_unlocked": 1 if is_tower_nightmare_unlocked() else 0,
		"best_realm_floor": int(player.get("best_realm_floor", 0)),
		"realm_events_resolved": int(sl.get("realm_events_resolved", 0)),
		"prosperity_score": int(pros.get("score", 0)),
		"residents_count": (player.get("residents", []) as Array).size(),
		"forge_actions": int(sl.get("forge_actions", 0)),
		"gacha_spins": int((player.get("gacha", {}) as Dictionary).get("total_spins", 0)),
		"talents_allocated": (player.get("allocated_talents", []) as Array).size(),
		"active_keystones": active_ks,
		"active_sets_count": active_sets_n,
		"quick_sweeps": int(sl.get("quick_sweeps", 0))
	}


func get_achievements_status() -> Array[Dictionary]:
	return AchievementSystemRef.evaluate_all(
		DataDB.achievements_raw,
		get_achievement_metrics(),
		player.get("claimed_achievements", [])
	)


func get_claimable_achievement_count() -> int:
	return AchievementSystemRef.count_claimable(
		DataDB.achievements_raw,
		get_achievement_metrics(),
		player.get("claimed_achievements", [])
	)


func claim_achievement(ach_id: String) -> Dictionary:
	var metrics: Dictionary = get_achievement_metrics()
	var claimed: Array = player.get("claimed_achievements", [])
	var chk: Dictionary = AchievementSystemRef.can_claim(DataDB.achievements_raw, ach_id, metrics, claimed)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "reason": str(chk.get("reason", "無法領取成就。"))}
	var def: Dictionary = chk["def"]
	var rew: Dictionary = def.get("rewards", {})
	var gems_gained: int = max(0, int(rew.get("gems", 0)))
	if gems_gained > 0:
		add_gems(gems_gained)
	var mats_gained: Dictionary = {}
	var rew_mats: Dictionary = rew.get("materials", {})
	for mk_v: Variant in rew_mats.keys():
		var mk: String = str(mk_v)
		var mv: int = max(0, int(rew_mats[mk_v]))
		if mv > 0:
			add_material(mk, mv)
			mats_gained[mk] = mv
	var cards_gained: Dictionary = {}
	var rew_cards: Dictionary = rew.get("cards", {})
	for ck_v: Variant in rew_cards.keys():
		var ck: String = str(ck_v)
		var cv: int = max(0, int(rew_cards[ck_v]))
		if cv > 0:
			add_craft_card(ck, cv)
			cards_gained[ck] = cv
	claimed.append(ach_id)
	player["claimed_achievements"] = claimed
	state_changed.emit()
	return {
		"ok": true,
		"id": ach_id,
		"name_zh": str(def.get("name_zh", ach_id)),
		"gems": gems_gained,
		"materials": mats_gained,
		"cards": cards_gained
	}


func claim_all_achievements() -> Dictionary:
	var claimed_names: PackedStringArray = []
	var total_gems: int = 0
	var total_mats: Dictionary = {}
	var total_cards: Dictionary = {}
	for st: Dictionary in get_achievements_status():
		if not bool(st.get("claimable", false)):
			continue
		var r: Dictionary = claim_achievement(str(st.get("id", "")))
		if bool(r.get("ok", false)):
			claimed_names.append(str(r.get("name_zh", "")))
			total_gems += int(r.get("gems", 0))
			for mk_v: Variant in (r.get("materials", {}) as Dictionary).keys():
				var mk: String = str(mk_v)
				total_mats[mk] = int(total_mats.get(mk, 0)) + int((r["materials"] as Dictionary)[mk_v])
			for ck_v: Variant in (r.get("cards", {}) as Dictionary).keys():
				var ck: String = str(ck_v)
				total_cards[ck] = int(total_cards.get(ck, 0)) + int((r["cards"] as Dictionary)[ck_v])
	return {
		"ok": not claimed_names.is_empty(),
		"count": claimed_names.size(),
		"names": claimed_names,
		"gems": total_gems,
		"materials": total_mats,
		"cards": total_cards
	}


func get_equipment_temper_cap() -> int:
	var scale_cfg: Dictionary = DataDB.affixes_data.get("level_scaling", {})
	var global_max: int = max(1, int(scale_cfg.get("max_item_level", 30)))
	return clampi(int(player.get("level", 1)), 1, global_max)


func get_equipment_temper_cost(eq: Dictionary) -> Dictionary:
	var ilvl: int = max(1, int(eq.get("item_level", 1)))
	var raw_cost := {
		"gold": 35 + ilvl * 12,
		"stone_chunk": 3 + int(ilvl / 3),
		"wood_log": 2 + int(ilvl / 4)
	}
	return get_discounted_cost(raw_cost, "forge_discount")


func upgrade_equipment_level(source: String, slot_or_index: Variant) -> Dictionary:
	if is_in_combat:
		return {"ok": false, "reason": "戰鬥中不可淬鍊裝備。"}
	var eq: Dictionary = _resolve_target_equipment(source, slot_or_index)
	if eq.is_empty():
		return {"ok": false, "reason": "找不到目標裝備。"}
	var cap: int = get_equipment_temper_cap()
	var old_ilvl: int = max(1, int(eq.get("item_level", 1)))
	if old_ilvl >= cap:
		return {"ok": false, "reason": "已達勇者等級淬鍊上限（Lv.%d，提升勇者等級可繼續淬鍊）。" % cap}
	var mat_cost: Dictionary = get_equipment_temper_cost(eq)
	if not has_materials(mat_cost):
		return {"ok": false, "reason": "材料不足，需 %s。" % DataDB.format_materials(mat_cost)}
	var lg := LootGeneratorRef.new(DataDB.affixes_data)
	var up_res: Dictionary = lg.upgrade_equipment_level(eq, cap)
	if not bool(up_res.get("ok", false)):
		return {"ok": false, "reason": str(up_res.get("reason", "淬鍊升等失敗。"))}
	if not spend_materials(mat_cost):
		return {"ok": false, "reason": "扣除材料失敗。"}
	var updated: Dictionary = up_res["equipment"]
	record_stat("forge_actions", 1)
	_write_target_equipment(source, slot_or_index, updated)
	return {
		"ok": true,
		"equipment": updated,
		"old_ilvl": int(up_res["old_ilvl"]),
		"new_ilvl": int(up_res["new_ilvl"]),
		"cost": mat_cost
	}


## ─── v1.16.0 裝備收藏鎖定、一鍵最強配裝與圖鑑怪物狩獵統計 ───

func toggle_equipment_favorite(source: String, slot_or_index: Variant) -> Dictionary:
	var eq: Dictionary = _resolve_target_equipment(source, slot_or_index)
	if eq.is_empty():
		return {"ok": false, "is_favorite": false, "name_zh": ""}
	var updated: Dictionary = eq.duplicate(true)
	var next_fav: bool = not bool(updated.get("is_favorite", false))
	updated["is_favorite"] = next_fav
	_write_target_equipment(source, slot_or_index, updated)
	return {
		"ok": true,
		"is_favorite": next_fav,
		"name_zh": str(updated.get("name_zh", "裝備"))
	}


func get_equipment_power_score(eq: Dictionary) -> float:
	if eq.is_empty():
		return 0.0
	var item_def: Dictionary = DataDB.get_item(str(eq.get("item_id", "")))
	return LootGeneratorRef.compute_equipment_power_score(eq, item_def)


func auto_equip_best_gear() -> Dictionary:
	if is_in_combat:
		return {"ok": false, "changed_count": 0, "changed_slots": [], "reason": "戰鬥中不可更換裝備。"}
	var equip: Dictionary = player.get("equipment", {})
	var inv: Array = player.get("inventory_equipment", [])
	var pool: Array[Dictionary] = []
	var old_cids: Dictionary = {"weapon": -1, "armor": -1, "accessory_1": -1, "accessory_2": -1}
	var next_cid: int = 0

	for sk: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
		var ev: Variant = equip.get(sk, null)
		if typeof(ev) == TYPE_DICTIONARY and not (ev as Dictionary).is_empty():
			var eq_d: Dictionary = ev
			var slot_type: String = str(eq_d.get("slot", DataDB.get_item(str(eq_d.get("item_id", ""))).get("slot", "weapon")))
			pool.append({
				"cid": next_cid,
				"eq": eq_d,
				"slot_type": slot_type,
				"orig_slot": sk,
				"score": get_equipment_power_score(eq_d),
				"eligible": true
			})
			old_cids[sk] = next_cid
			next_cid += 1

	for i in range(inv.size()):
		var iv: Variant = inv[i]
		if typeof(iv) != TYPE_DICTIONARY or (iv as Dictionary).is_empty():
			continue
		var eq_b: Dictionary = iv
		var slot_type_b: String = str(eq_b.get("slot", DataDB.get_item(str(eq_b.get("item_id", ""))).get("slot", "weapon")))
		pool.append({
			"cid": next_cid,
			"eq": eq_b,
			"slot_type": slot_type_b,
			"orig_slot": "",
			"score": get_equipment_power_score(eq_b),
			"eligible": can_equip_item(eq_b)
		})
		next_cid += 1

	var by_slot: Dictionary = {"weapon": [], "armor": [], "accessory": []}
	for entry: Dictionary in pool:
		if not bool(entry["eligible"]):
			continue
		var st: String = str(entry["slot_type"])
		if by_slot.has(st):
			(by_slot[st] as Array).append(entry)

	var cmp := func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["score"])
		var sb: float = float(b["score"])
		if absf(sa - sb) > 0.001:
			return sa > sb
		var a_worn: bool = not str(a["orig_slot"]).is_empty()
		var b_worn: bool = not str(b["orig_slot"]).is_empty()
		if a_worn != b_worn:
			return a_worn
		return int(a["cid"]) < int(b["cid"])

	for st_k: String in ["weapon", "armor", "accessory"]:
		(by_slot[st_k] as Array).sort_custom(cmp)

	var chosen: Dictionary = {"weapon": null, "armor": null, "accessory_1": null, "accessory_2": null}
	if not (by_slot["weapon"] as Array).is_empty():
		chosen["weapon"] = (by_slot["weapon"] as Array)[0]
	if not (by_slot["armor"] as Array).is_empty():
		chosen["armor"] = (by_slot["armor"] as Array)[0]

	var acc_list: Array = by_slot["accessory"]
	if acc_list.size() == 1:
		var only_acc: Dictionary = acc_list[0]
		if str(only_acc["orig_slot"]) == "accessory_2":
			chosen["accessory_2"] = only_acc
		else:
			chosen["accessory_1"] = only_acc
	elif acc_list.size() >= 2:
		var a0: Dictionary = acc_list[0]
		var a1: Dictionary = acc_list[1]
		var c0: int = int(a0["cid"])
		var c1: int = int(a1["cid"])
		var o1: int = int(old_cids["accessory_1"])
		var o2: int = int(old_cids["accessory_2"])
		if (c0 == o1 and c1 == o2) or (c0 == o2 and c1 == o1):
			chosen["accessory_1"] = a0 if c0 == o1 else a1
			chosen["accessory_2"] = a1 if c1 == o2 else a0
		elif c0 == o2 or c1 == o1:
			chosen["accessory_1"] = a1 if c1 == o1 else a0
			chosen["accessory_2"] = a0 if c0 == o2 else a1
		else:
			chosen["accessory_1"] = a0
			chosen["accessory_2"] = a1

	var chosen_cids: Dictionary = {}
	var changed_slots: Array[String] = []
	var total_score: float = 0.0
	var new_equip: Dictionary = {}
	for sk2: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
		var pick_v: Variant = chosen[sk2]
		if typeof(pick_v) == TYPE_DICTIONARY:
			var pick: Dictionary = pick_v
			var pcid: int = int(pick["cid"])
			chosen_cids[pcid] = true
			new_equip[sk2] = pick["eq"]
			total_score += float(pick["score"])
			if pcid != int(old_cids[sk2]):
				changed_slots.append(sk2)
		else:
			new_equip[sk2] = null
			if int(old_cids[sk2]) != -1:
				changed_slots.append(sk2)

	if changed_slots.is_empty():
		return {
			"ok": true,
			"changed_count": 0,
			"changed_slots": [],
			"total_score": snappedf(total_score, 0.1),
			"reason": "目前已穿戴各部位最強裝備！"
		}

	var new_inv: Array = []
	for entry2: Dictionary in pool:
		if not chosen_cids.has(int(entry2["cid"])) and str(entry2["orig_slot"]).is_empty():
			new_inv.append(entry2["eq"])
	for entry3: Dictionary in pool:
		if not chosen_cids.has(int(entry3["cid"])) and not str(entry3["orig_slot"]).is_empty():
			new_inv.append(entry3["eq"])

	player["equipment"] = new_equip
	player["inventory_equipment"] = new_inv
	sanitize_active_skills()
	var unit: Dictionary = build_player_combat_unit()
	player["hp"] = min(int(player.get("hp", unit["max_hp"])), int(unit["max_hp"]))
	player["mp"] = min(int(player.get("mp", unit["max_mp"])), int(unit["max_mp"]))
	state_changed.emit()
	return {
		"ok": true,
		"changed_count": changed_slots.size(),
		"changed_slots": changed_slots,
		"total_score": snappedf(total_score, 0.1),
		"reason": ""
	}


func record_enemy_kill(enemy_id: String, delta: int = 1) -> int:
	if enemy_id.is_empty() or delta <= 0:
		return get_enemy_kill_count(enemy_id)
	var bk: Dictionary = player.get("bestiary_kills", {})
	var nxt: int = max(0, int(bk.get(enemy_id, 0)) + delta)
	bk[enemy_id] = nxt
	player["bestiary_kills"] = bk
	return nxt


func get_enemy_kill_count(enemy_id: String) -> int:
	if enemy_id.is_empty():
		return 0
	return max(0, int((player.get("bestiary_kills", {}) as Dictionary).get(enemy_id, 0)))


func get_bestiary_summary() -> Dictionary:
	var bk: Dictionary = player.get("bestiary_kills", {})
	var total_species: int = DataDB.enemies_by_id.size()
	var discovered: int = 0
	var mastered: int = 0
	var total_bestiary_kills: int = 0
	for eid_v: Variant in DataDB.enemies_by_id.keys():
		var cnt: int = max(0, int(bk.get(str(eid_v), 0)))
		total_bestiary_kills += cnt
		if cnt >= 1:
			discovered += 1
		if cnt >= 10:
			mastered += 1
	return {
		"total_species": total_species,
		"discovered": discovered,
		"mastered": mastered,
		"total_kills": total_bestiary_kills
	}


func _ensure_tutorial_progress() -> Dictionary:
	var tp: Dictionary = player.get("tutorial_progress", {}) if typeof(player.get("tutorial_progress", null)) == TYPE_DICTIONARY else {}
	if not tp.has("claimed_ids") or typeof(tp["claimed_ids"]) != TYPE_ARRAY:
		tp["claimed_ids"] = []
	if not tp.has("visited_forge"):
		tp["visited_forge"] = false
	if not tp.has("hidden"):
		tp["hidden"] = false
	player["tutorial_progress"] = tp
	return tp


func mark_tutorial_flag(flag_key: String, value: bool = true) -> void:
	if flag_key.is_empty():
		return
	var tp: Dictionary = _ensure_tutorial_progress()
	if bool(tp.get(flag_key, false)) == value:
		return
	tp[flag_key] = value
	player["tutorial_progress"] = tp
	state_changed.emit()


func set_tutorial_hidden(is_hidden: bool) -> void:
	var tp: Dictionary = _ensure_tutorial_progress()
	tp["hidden"] = is_hidden
	player["tutorial_progress"] = tp
	state_changed.emit()


func get_tutorial_status() -> Dictionary:
	_ensure_tutorial_progress()
	var env_w: Dictionary = homeland.get("computed_env_weights", {})
	return TutorialGuideRef.evaluate_all(DataDB.tutorial_quests_raw, player, homeland, tower, env_w)


func claim_tutorial_step(step_id: String) -> Dictionary:
	var status: Dictionary = get_tutorial_status()
	var target_entry: Dictionary = {}
	for e_v: Variant in status.get("entries", []):
		var e: Dictionary = e_v
		if str(e.get("id", "")) == step_id:
			target_entry = e
			break
	if target_entry.is_empty():
		return {"ok": false, "reason": "找不到對應的新手引導步驟。"}
	if bool(target_entry.get("claimed", false)):
		return {"ok": false, "reason": "此引導步驟獎勵已領取。"}
	if not bool(target_entry.get("completed", false)):
		return {"ok": false, "reason": "尚未達成此引導步驟目標。"}

	var tp: Dictionary = _ensure_tutorial_progress()
	var claimed: Array = (tp.get("claimed_ids", []) as Array).duplicate()
	claimed.append(step_id)
	tp["claimed_ids"] = claimed
	player["tutorial_progress"] = tp

	var st_def: Dictionary = target_entry.get("def", {})
	var rew: Dictionary = st_def.get("rewards", {})
	var reward_parts: PackedStringArray = []
	var gems_g: int = int(rew.get("gems", 0))
	if gems_g > 0:
		add_gems(gems_g)
		reward_parts.append("星鑽 +%d" % gems_g)
	var mats_r: Dictionary = rew.get("materials", {})
	for mk: Variant in mats_r.keys():
		var amt: int = int(mats_r[mk])
		if amt > 0:
			add_material(str(mk), amt)
			var m_def: Dictionary = DataDB.get_item(str(mk))
			reward_parts.append("%s×%d" % [str(m_def.get("name_zh", str(mk))), amt])
	var cons_r: Dictionary = rew.get("consumables", {})
	for ck: Variant in cons_r.keys():
		var camt: int = int(cons_r[ck])
		if camt > 0:
			add_consumable(str(ck), camt)
			var c_def: Dictionary = DataDB.get_item(str(ck))
			reward_parts.append("%s×%d" % [str(c_def.get("name_zh", str(ck))), camt])
	var cards_r: Dictionary = rew.get("craft_cards", {})
	for crk: Variant in cards_r.keys():
		var cr_amt: int = int(cards_r[crk])
		if cr_amt > 0:
			add_craft_card(str(crk), cr_amt)
			var cr_def: Dictionary = DataDB.get_craft_card(str(crk))
			reward_parts.append("%s×%d" % [str(cr_def.get("name_zh", str(crk))), cr_amt])

	state_changed.emit()
	return {
		"ok": true,
		"step_id": step_id,
		"title_zh": str(st_def.get("title_zh", step_id)),
		"reward_text": "、".join(reward_parts)
	}


## ─── v1.19.0 裝備即時比對、批次分解預覽與主塔 20F 通關榮耀總覽 ───

func compare_equipment_to_worn(candidate: Dictionary) -> Dictionary:
	return LootGeneratorRef.compare_equipment_against_equipped(
		candidate,
		player.get("equipment", {}),
		DataDB.items_by_id,
		int(player.get("level", 1))
	)


func preview_salvage_batch(max_rarity: String) -> Dictionary:
	var allowed: Array[String] = []
	if max_rarity == "common":
		allowed = ["common"]
	elif max_rarity == "magic":
		allowed = ["common", "magic"]
	else:
		return {"ok": false, "count": 0, "gold": 0, "stone_chunk": 0, "random_shards": 0, "skipped_favorites": 0, "skipped_protected": 0}
	var count: int = 0
	var gold: int = 0
	var stone: int = 0
	var shards: int = 0
	var fav_skip: int = 0
	var prot_skip: int = 0
	for eq_v: Variant in player.get("inventory_equipment", []):
		if typeof(eq_v) != TYPE_DICTIONARY:
			continue
		var eq: Dictionary = eq_v
		var rid: String = str(eq.get("rarity", "common"))
		if bool(eq.get("is_favorite", false)):
			fav_skip += 1
			continue
		if allowed.has(rid):
			var prev: Dictionary = get_salvage_preview(eq)
			count += 1
			gold += int(prev.get("gold", 0))
			stone += int(prev.get("stone_chunk", 0))
			shards += int(prev.get("random_shards", 0))
		else:
			prot_skip += 1
	return {
		"ok": count > 0,
		"count": count,
		"gold": gold,
		"stone_chunk": stone,
		"random_shards": shards,
		"skipped_favorites": fav_skip,
		"skipped_protected": prot_skip
	}


func build_tower_clear_summary(is_nightmare: bool, first_normal_clear: bool) -> Dictionary:
	var hero_u: Dictionary = build_player_combat_unit()
	var tc := TalentCalcRef.new(DataDB.talent_tree_data)
	var ks_names: Array[String] = []
	for nd: Dictionary in tc.get_active_keystones(player.get("allocated_talents", [])):
		ks_names.append(str(nd.get("name_zh", nd.get("id", ""))))
	var set_names: Array[String] = []
	for sd: Dictionary in get_active_equipment_sets():
		set_names.append(str(sd.get("name_zh", sd.get("id", ""))))
	var best_sum: Dictionary = get_bestiary_summary()
	var stats_log: Dictionary = player.get("stats_log", {})
	var nm_cfg: Dictionary = (DataDB.combat_balance.get("tower_rules", {}) as Dictionary).get("nightmare_mode", {})
	return {
		"is_nightmare": is_nightmare,
		"first_normal_clear": first_normal_clear,
		"level": int(player.get("level", 1)),
		"atk": int(hero_u.get("atk", 0)),
		"def": int(hero_u.get("def", 0)),
		"speed": int(hero_u.get("speed", 10)),
		"max_hp": int(hero_u.get("max_hp", 120)),
		"active_keystones": ks_names,
		"active_sets": set_names,
		"total_kills": int(stats_log.get("total_kills", 0)),
		"quick_sweeps": int(stats_log.get("quick_sweeps", 0)),
		"relic_count": (player.get("relics", []) as Array).size(),
		"resident_count": (player.get("residents", []) as Array).size(),
		"bestiary_discovered": int(best_sum.get("discovered", 0)),
		"bestiary_total": int(best_sum.get("total_species", 16)),
		"gems": get_gems(),
		"nightmare_ilvl_bonus": int(nm_cfg.get("equip_ilvl_bonus", 8)),
		"realm_unlocked": is_realm_unlocked()
	}


## ─── v1.20.0 隨機秘境三選一局內聖印（Run Boons） ───

func get_realm_boon_effects() -> Dictionary:
	return RealmBoonSystemRef.aggregate_boon_effects(DataDB.realm_boons_raw, realm.get("active_boons", []))


func roll_realm_boon_choices(rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var owned: Array = realm.get("active_boons", [])
	var floor_idx: int = max(1, int(realm.get("floor_index", 1)))
	var cnt: int = max(1, int(DataDB.realm_boons_raw.get("choices_per_offer", 3)))
	var choices: Array[Dictionary] = RealmBoonSystemRef.roll_boon_choices(DataDB.realm_boons_raw, owned, floor_idx, r, cnt)
	var stored: Array = []
	for c: Dictionary in choices:
		stored.append(c.duplicate(true))
	realm["pending_boon_choices"] = stored
	state_changed.emit()
	return choices


func reroll_realm_boon_choices(rng: RandomNumberGenerator = null) -> Dictionary:
	var left: int = int(realm.get("boon_rerolls_left", 0))
	if left <= 0:
		return {"ok": false, "error": "本局重抽次數已用盡。", "rerolls_left": 0, "choices": realm.get("pending_boon_choices", [])}
	realm["boon_rerolls_left"] = left - 1
	var choices: Array[Dictionary] = roll_realm_boon_choices(rng)
	return {"ok": true, "rerolls_left": left - 1, "choices": choices}


func pick_realm_boon(boon_id: String, hero_unit: Dictionary = {}) -> Dictionary:
	var pending: Array = realm.get("pending_boon_choices", [])
	var valid_in_pending: bool = false
	for p_v: Variant in pending:
		if typeof(p_v) == TYPE_DICTIONARY and str((p_v as Dictionary).get("id", "")) == boon_id:
			valid_in_pending = true
			break
	if not pending.is_empty() and not valid_in_pending:
		return {"ok": false, "error": "此聖印不在目前的候選名單中。"}
	var bdef: Dictionary = DataDB.get_realm_boon(boon_id)
	if bdef.is_empty():
		return {"ok": false, "error": "找不到指定的秘境聖印。"}
	var active: Array = realm.get("active_boons", [])
	active.append(boon_id)
	realm["active_boons"] = active
	realm["pending_boon_choices"] = []
	record_stat("boons_picked", 1)
	record_bounty_event("boon_picked", 1)
	var rs: Dictionary = realm.get("run_stats", {})
	rs["boons_picked"] = active.size()
	realm["run_stats"] = rs

	var eff: Dictionary = bdef.get("effects", {})
	var instant_shield: int = max(0, int(eff.get("grant_shield", 0)))
	var instant_hp: int = 0
	var instant_mp: int = 0
	if not hero_unit.is_empty():
		if instant_shield > 0:
			hero_unit["shield"] = int(hero_unit.get("shield", 0)) + instant_shield
		var hp_pct: float = float(eff.get("instant_heal_hp_pct", 0.0))
		if hp_pct > 0.0:
			var hp_b: int = int(hero_unit.get("hp", 1))
			var max_h: int = max(1, int(hero_unit.get("max_hp", 120)))
			hero_unit["hp"] = min(max_h, hp_b + max(1, int(round(float(max_h) * hp_pct))))
			instant_hp = int(hero_unit["hp"]) - hp_b
		var mp_pct: float = float(eff.get("instant_heal_mp_pct", 0.0))
		if mp_pct > 0.0:
			var mp_b: int = int(hero_unit.get("mp", 0))
			var max_m: int = max(1, int(hero_unit.get("max_mp", 50)))
			hero_unit["mp"] = min(max_m, mp_b + max(1, int(round(float(max_m) * mp_pct))))
			instant_mp = int(hero_unit["mp"]) - mp_b
	state_changed.emit()
	return {
		"ok": true,
		"boon": bdef,
		"instant_shield": instant_shield,
		"instant_hp": instant_hp,
		"instant_mp": instant_mp
	}


func skip_realm_boon_for_heal(hero_unit: Dictionary = {}) -> Dictionary:
	var pct: float = float(DataDB.realm_boons_raw.get("skip_heal_hp_pct", 0.20))
	realm["pending_boon_choices"] = []
	var healed: int = 0
	if not hero_unit.is_empty():
		var hp_b: int = int(hero_unit.get("hp", 1))
		var max_h: int = max(1, int(hero_unit.get("max_hp", 120)))
		hero_unit["hp"] = min(max_h, hp_b + max(1, int(round(float(max_h) * pct))))
		healed = int(hero_unit["hp"]) - hp_b
	else:
		var p_hp_b: int = int(player.get("hp", 1))
		var p_max_h: int = max(1, int(player.get("max_hp", 120)))
		player["hp"] = min(p_max_h, p_hp_b + max(1, int(round(float(p_max_h) * pct))))
		healed = int(player["hp"]) - p_hp_b
	state_changed.emit()
	return {"ok": true, "healed_hp": healed}


## ─── v1.20.0 家園冒險懸賞板（Bounty Board） ───

func ensure_bounty_board(rng: RandomNumberGenerator = null) -> Dictionary:
	if not player.has("bounties") or typeof(player["bounties"]) != TYPE_DICTIONARY:
		player["bounties"] = BountySystemRef.make_default_state()
	var bs: Dictionary = player["bounties"]
	var active: Array = bs.get("active", [])
	var target_sz: int = max(1, int(DataDB.bounties_raw.get("board_size", 3)))
	if active.is_empty() and not DataDB.get_all_bounties().is_empty():
		var r := rng if rng != null else RandomNumberGenerator.new()
		if rng == null:
			r.randomize()
		bs["active"] = BountySystemRef.roll_board(DataDB.bounties_raw, is_realm_unlocked(), [], r, target_sz)
		player["bounties"] = bs
	return bs


func record_bounty_event(event_type: String, delta: int = 1) -> int:
	if delta <= 0 or event_type.is_empty() or DataDB.get_all_bounties().is_empty():
		return 0
	var bs: Dictionary = ensure_bounty_board()
	var newly: int = BountySystemRef.advance_event(bs, DataDB.bounties_raw, event_type, delta)
	if newly > 0:
		state_changed.emit()
	return newly


func get_bounty_board_status() -> Dictionary:
	var bs: Dictionary = ensure_bounty_board()
	var entries: Array[Dictionary] = BountySystemRef.evaluate_board(bs, DataDB.bounties_raw)
	return {
		"entries": entries,
		"completed_total": int(bs.get("completed_total", 0)),
		"streak_progress": int(bs.get("streak_progress", 0)),
		"streak_every": max(1, int(DataDB.bounties_raw.get("streak_bonus_every", 3))),
		"streak_gems": int(DataDB.bounties_raw.get("streak_bonus_gems", 15)),
		"reroll_gold_cost": int(DataDB.bounties_raw.get("reroll_gold_cost", 35))
	}


func get_claimable_bounty_count() -> int:
	if not player.has("bounties") or typeof(player["bounties"]) != TYPE_DICTIONARY:
		return 0
	return BountySystemRef.count_claimable(player["bounties"], DataDB.bounties_raw)


func claim_bounty(slot_index: int, rng: RandomNumberGenerator = null) -> Dictionary:
	var bs: Dictionary = ensure_bounty_board(rng)
	var active: Array = bs.get("active", [])
	if slot_index < 0 or slot_index >= active.size():
		return {"ok": false, "error": "找不到指定的懸賞契約。"}
	var entry: Dictionary = active[slot_index]
	if bool(entry.get("claimed", false)):
		return {"ok": false, "error": "此懸賞獎勵已領取。"}
	var def: Dictionary = DataDB.get_bounty(str(entry.get("id", "")))
	var target: int = max(1, int(entry.get("target", def.get("target", 1))))
	if int(entry.get("progress", 0)) < target:
		return {"ok": false, "error": "懸賞進度尚未達成（%d / %d）。" % [int(entry.get("progress", 0)), target]}

	entry["claimed"] = true
	active[slot_index] = entry
	bs["active"] = active
	bs["completed_total"] = int(bs.get("completed_total", 0)) + 1
	var streak_every: int = max(1, int(DataDB.bounties_raw.get("streak_bonus_every", 3)))
	var next_streak: int = int(bs.get("streak_progress", 0)) + 1

	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()

	var rewards: Dictionary = def.get("rewards", {})
	var mats_out: Dictionary = {}
	for mk_v: Variant in (rewards.get("materials", {}) as Dictionary).keys():
		var amt: int = int(rewards["materials"][mk_v])
		if amt > 0:
			add_material(str(mk_v), amt)
			mats_out[str(mk_v)] = amt
	var cons_out: Dictionary = {}
	for ck_v: Variant in (rewards.get("consumables", {}) as Dictionary).keys():
		var c_amt: int = int(rewards["consumables"][ck_v])
		if c_amt > 0:
			add_consumable(str(ck_v), c_amt)
			cons_out[str(ck_v)] = c_amt
	var cards_out: Dictionary = {}
	for cr_v: Variant in (rewards.get("cards", {}) as Dictionary).keys():
		var cr_amt: int = int(rewards["cards"][cr_v])
		if cr_amt > 0:
			add_craft_card(str(cr_v), cr_amt)
			cards_out[str(cr_v)] = cr_amt
	var gems_out: int = max(0, int(rewards.get("gems", 0)))
	if gems_out > 0:
		add_gems(gems_out)

	var streak_triggered: bool = false
	var streak_gems: int = 0
	var streak_card_id: String = ""
	if next_streak >= streak_every:
		streak_triggered = true
		next_streak = 0
		streak_gems = max(0, int(DataDB.bounties_raw.get("streak_bonus_gems", 15)))
		if streak_gems > 0:
			add_gems(streak_gems)
			gems_out += streak_gems
		var pool: Array = DataDB.bounties_raw.get("streak_bonus_card_pool", ["card_lock_reroll", "card_divine_roll", "card_exalt_tier"])
		if not pool.is_empty():
			streak_card_id = str(pool[r.randi_range(0, pool.size() - 1)])
			add_craft_card(streak_card_id, 1)
			cards_out[streak_card_id] = int(cards_out.get(streak_card_id, 0)) + 1
	bs["streak_progress"] = next_streak

	# 若本輪 3 張懸賞全數領取，自動補發新一輪 3 張不重複契約
	var all_claimed: bool = true
	var prev_ids: Array = []
	for e_v: Variant in active:
		var ed: Dictionary = e_v
		prev_ids.append(str(ed.get("id", "")))
		if not bool(ed.get("claimed", false)):
			all_claimed = false
	var board_rotated: bool = false
	if all_claimed:
		var sz: int = max(1, int(DataDB.bounties_raw.get("board_size", 3)))
		bs["active"] = BountySystemRef.roll_board(DataDB.bounties_raw, is_realm_unlocked(), prev_ids, r, sz)
		board_rotated = true

	player["bounties"] = bs
	record_stat("bounties_completed", 1)
	state_changed.emit()
	return {
		"ok": true,
		"bounty_id": str(def.get("id", "")),
		"title_zh": str(def.get("title_zh", "")),
		"materials": mats_out,
		"consumables": cons_out,
		"cards": cards_out,
		"gems": gems_out,
		"streak_triggered": streak_triggered,
		"streak_gems": streak_gems,
		"streak_card_id": streak_card_id,
		"board_rotated": board_rotated
	}


func refresh_bounty_board(pay_gold: bool = true, rng: RandomNumberGenerator = null) -> Dictionary:
	var bs: Dictionary = ensure_bounty_board(rng)
	var cost_g: int = int(DataDB.bounties_raw.get("reroll_gold_cost", 35))
	if pay_gold and cost_g > 0:
		if not spend_materials({"gold": cost_g}):
			return {"ok": false, "error": "金幣不足（需要 %dG）。" % cost_g}
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var active: Array = bs.get("active", [])
	var kept_slots: Array = []
	var keep_ids: Array = []
	var need_count: int = 0
	for e_v: Variant in active:
		var ed: Dictionary = e_v
		var t_v: int = max(1, int(ed.get("target", 1)))
		var is_claimable: bool = (not bool(ed.get("claimed", false))) and (int(ed.get("progress", 0)) >= t_v)
		if is_claimable:
			kept_slots.append(ed)
			keep_ids.append(str(ed.get("id", "")))
		else:
			keep_ids.append(str(ed.get("id", "")))
			need_count += 1
	var target_sz: int = max(1, int(DataDB.bounties_raw.get("board_size", 3)))
	var to_roll: int = max(0, target_sz - kept_slots.size())
	var fresh: Array[Dictionary] = BountySystemRef.roll_board(DataDB.bounties_raw, is_realm_unlocked(), keep_ids, r, to_roll)
	for nf: Dictionary in fresh:
		kept_slots.append(nf)
	bs["active"] = kept_slots
	player["bounties"] = bs
	state_changed.emit()
	return {"ok": true, "gold_spent": cost_g if pay_gold else 0, "rerolled_count": to_roll}












