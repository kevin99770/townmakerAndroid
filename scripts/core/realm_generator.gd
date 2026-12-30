class_name RealmGenerator
extends RefCounted
## 無頭隨機秘境生成器（D3 式多層推進）：依 seed、層數與家園環境快照生成變化地形主題、遞增強化怪物、藍光菁英與金色小黃王。

const EnvCalcRef = preload("res://scripts/core/environment_calc.gd")
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const EnemyScalerRef = preload("res://scripts/core/enemy_scaler.gd")

var realm_rules: Dictionary
var enemies_by_id: Dictionary
var env_calc: EnvCalcRef
var combat_balance: Dictionary
var enemy_scaler: EnemyScalerRef


func _init(p_realm_rules: Dictionary, p_enemies_by_id: Dictionary, p_combat_balance: Dictionary = {}) -> void:
	realm_rules = p_realm_rules
	enemies_by_id = p_enemies_by_id
	combat_balance = p_combat_balance
	env_calc = EnvCalcRef.new(realm_rules)
	enemy_scaler = EnemyScalerRef.new(combat_balance)


func pick_biome(run_seed: int, floor_index: int) -> Dictionary:
	var biomes: Array = realm_rules.get("biomes", [])
	if biomes.is_empty():
		return {
			"id": "void_sanctum", "name_zh": "虛空幽境", "layout": "pillars",
			"preferred_elements": ["wood", "water", "fire", "earth"],
			"bg_top": "#241730", "bg_bot": "#100917", "glow": "#9B58CC",
			"floor_a": "#B499C9", "floor_b": "#A288B8", "wall_tint": "#9D80B8"
		}
	var safe_floor: int = max(1, floor_index)
	var prev_id: String = ""
	var chosen: Dictionary = biomes[0] as Dictionary
	for f in range(1, safe_floor + 1):
		var eligible: Array[Dictionary] = []
		for b_var: Variant in biomes:
			var b: Dictionary = b_var
			if f >= int(b.get("min_floor", 1)):
				eligible.append(b)
		if eligible.is_empty():
			eligible.append(biomes[0] as Dictionary)
		var b_rng := RandomNumberGenerator.new()
		b_rng.seed = int(run_seed) + f * 1301
		var pick_idx: int = (f - 1 + b_rng.randi_range(0, eligible.size() - 1)) % eligible.size()
		if f > 1 and eligible.size() >= 2 and str(eligible[pick_idx].get("id", "")) == prev_id:
			pick_idx = (pick_idx + 1) % eligible.size()
		chosen = eligible[pick_idx]
		prev_id = str(chosen.get("id", ""))
	return chosen


func pick_floor_affix(run_seed: int, floor_index: int) -> Dictionary:
	var pool: Array = realm_rules.get("floor_affixes", [])
	if pool.is_empty():
		return {}
	var eligible: Array[Dictionary] = []
	for a_var: Variant in pool:
		var a: Dictionary = a_var
		if floor_index >= int(a.get("min_floor", 1)):
			eligible.append(a)
	if eligible.is_empty():
		return {}
	var a_rng := RandomNumberGenerator.new()
	a_rng.seed = int(run_seed) + floor_index * 3571
	# 1F 有一半機率無詞綴（或單純環境增益），2F+ 必出現一層環境詞綴
	if floor_index == 1 and a_rng.randf() < 0.35:
		return {}
	return (eligible[a_rng.randi_range(0, eligible.size() - 1)] as Dictionary).duplicate(true)


func generate_floor(
	run_seed: int,
	floor_index: int,
	env_snapshot: Dictionary,
	map_device_effects: Dictionary = {},
	event_pool: Array = [],
	event_spawn_rules: Dictionary = {}
) -> Dictionary:
	var safe_floor: int = max(1, floor_index)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(run_seed) + safe_floor * 7919

	var map_cfg: Dictionary = realm_rules.get("map_generation", {})
	var scale_cfg: Dictionary = realm_rules.get("floor_scaling", {})
	var elite_cfg: Dictionary = realm_rules.get("elite_rules", {})
	var biome: Dictionary = pick_biome(run_seed, safe_floor)
	var layout_pool: Array = biome.get("layouts", [str(biome.get("layout", "pillars"))])
	var layout_style: String = str(layout_pool[rng.randi_range(0, layout_pool.size() - 1)]) if not layout_pool.is_empty() else "pillars"
	var floor_affix: Dictionary = pick_floor_affix(run_seed, safe_floor)

	var sz_arr: Array = map_cfg.get("default_size", [11, 11])
	var base_w: int = int(sz_arr[0])
	var base_h: int = int(sz_arr[1])
	var step_every: int = max(1, int(scale_cfg.get("map_size_step_every", 3)))
	var max_sz: int = int(scale_cfg.get("max_map_size", 13))
	var size_bonus: int = int(floor(float(safe_floor - 1) / float(step_every)))
	var width: int = min(max_sz, base_w + size_bonus)
	var height: int = min(max_sz, base_h + size_bonus)
	# 保持奇數尺寸讓十字/橋樑/祭壇佈局對稱
	if width % 2 == 0 and width < max_sz:
		width += 1
	if height % 2 == 0 and height < max_sz:
		height += 1
	var grid_size := Vector2i(width, height)

	# 預設外牆內地板
	var tiles: Dictionary = {}
	for y in range(height):
		for x in range(width):
			var key := "%d,%d" % [x, y]
			var is_border: bool = (x == 0 or y == 0 or x == width - 1 or y == height - 1)
			tiles[key] = "wall" if is_border else "floor"

	var start_cell := Vector2i(1, floori(height * 0.5))
	var exit_cell := Vector2i(width - 2, floori(height * 0.5))

	# 依地形結構雕刻深淵／橋樑／祭壇／洞穴／長廊並確保起點→出口連通
	_carve_layout_obstacles(tiles, grid_size, start_cell, exit_cell, layout_style, rng)

	# BFS 找出從起點真正可抵達的地板格，防止怪物、寶箱或事件房受困孤島
	var reachable_set: Dictionary = _collect_reachable_floor(tiles, grid_size, start_cell)
	var open_cells: Array[Vector2i] = []
	for key_var: Variant in reachable_set.keys():
		var c: Vector2i = reachable_set[key_var]
		if c == start_cell or c == exit_cell:
			continue
		open_cells.append(c)
	_shuffle(open_cells, rng)

	# 依層數篩選非 Boss 怪物池，並讓高層更容易出現進階怪與主題屬性怪
	var max_tier: int = 1 if safe_floor == 1 else (2 if safe_floor == 2 else 3)
	var preferred_elems: Array = biome.get("preferred_elements", [])
	var candidate_ids: Array[String] = []
	for eid_var: Variant in enemies_by_id.keys():
		var e_def: Dictionary = enemies_by_id[eid_var]
		if bool(e_def.get("is_boss", false)):
			continue
		var e_tier: int = int(e_def.get("tier", 1))
		if e_tier <= max_tier:
			candidate_ids.append(str(eid_var))
			if preferred_elems.has(str(e_def.get("element", ""))):
				candidate_ids.append(str(eid_var))
			if safe_floor >= 3 and e_tier >= 2:
				candidate_ids.append(str(eid_var))
	if candidate_ids.is_empty():
		for eid_var: Variant in enemies_by_id.keys():
			if not bool((enemies_by_id[eid_var] as Dictionary).get("is_boss", false)):
				candidate_ids.append(str(eid_var))
	candidate_ids.sort()

	# 層數遞增怪物數量（搭配地圖裝置詞條額外菁英需求）
	var mod_extra_elites: int = max(0, int(map_device_effects.get("extra_elites", 0)))
	var min_e: int = int(map_cfg.get("min_enemies", 4)) + int(floor(float(safe_floor - 1) * 0.7))
	var max_e: int = int(map_cfg.get("max_enemies", 7)) + int(floor(float(safe_floor - 1) * 0.9))
	var cap_e: int = int(scale_cfg.get("max_enemies_cap", 12)) + mod_extra_elites
	min_e = min(cap_e, min_e + mod_extra_elites)
	max_e = min(cap_e, max(min_e, max_e + mod_extra_elites))
	var enemy_count: int = min(open_cells.size(), rng.randi_range(min_e, max_e))

	# 決定本層「小黃王」與「藍光菁英」名額（支援 golden_hunt / elite_surge 地圖裝置詞條）
	var mod_force_gold: bool = bool(map_device_effects.get("force_gold_boss", false))
	var mod_extra_gold_chance: float = float(map_device_effects.get("extra_gold_boss_chance", 0.0))
	var gold_boss_count: int = 0
	var guar_floor: int = int(elite_cfg.get("gold_boss_guaranteed_from_floor", 2))
	if safe_floor >= guar_floor or mod_force_gold:
		gold_boss_count = 1
		var extra_g_floor: int = 2 if mod_force_gold else int(elite_cfg.get("gold_boss_extra_from_floor", 4))
		var extra_g_chance: float = float(elite_cfg.get("gold_boss_extra_chance", 0.35)) + mod_extra_gold_chance
		if safe_floor >= extra_g_floor and rng.randf() < minf(0.95, extra_g_chance):
			gold_boss_count = 2
	elif rng.randf() < float(elite_cfg.get("gold_boss_first_floor_chance", 0.65)):
		gold_boss_count = 1
	gold_boss_count = min(gold_boss_count, max(0, enemy_count - 1))

	var elite_chance: float = minf(
		0.88,
		minf(
			float(elite_cfg.get("elite_max_chance", 0.55)),
			float(elite_cfg.get("elite_base_chance", 0.25)) + float(safe_floor - 1) * float(elite_cfg.get("elite_chance_per_floor", 0.08))
		) + float(map_device_effects.get("elite_chance_bonus", 0.0))
	)
	var mod_hp_mult: float = float(map_device_effects.get("enemy_hp_mult", 1.0))
	var mod_atk_mult: float = float(map_device_effects.get("enemy_atk_mult", 1.0))
	var mod_def_mult: float = float(map_device_effects.get("enemy_def_mult", 1.0))
	var mod_crit_inc_add: float = float(map_device_effects.get("enemy_crit_inc_add", 0.0))
	var mod_drop_mult: float = float(map_device_effects.get("drop_mult", 1.0))
	var mod_exp_mult: float = float(map_device_effects.get("exp_mult", 1.0))
	var mod_eq_bonus: float = float(map_device_effects.get("equip_drop_bonus", 0.0))
	var mod_rarity_bonus: float = float(map_device_effects.get("rarity_bonus", 0.0))

	var base_hp_m: float = float(scale_cfg.get("base_hp_mult", 1.0))
	var base_atk_m: float = float(scale_cfg.get("base_atk_mult", 1.0))
	var base_def_m: float = float(scale_cfg.get("base_def_mult", 1.0))
	var hp_floor_mult: float = base_hp_m * (1.0 + float(safe_floor - 1) * float(scale_cfg.get("enemy_hp_per_floor", 0.22))) * mod_hp_mult
	var atk_floor_mult: float = base_atk_m * (1.0 + float(safe_floor - 1) * float(scale_cfg.get("enemy_atk_per_floor", 0.16))) * mod_atk_mult
	var def_floor_mult: float = base_def_m * (1.0 + float(safe_floor - 1) * float(scale_cfg.get("enemy_def_per_floor", 0.11))) * float(floor_affix.get("enemy_def_mult", 1.0)) * mod_def_mult
	var affix_drop_mult: float = float(floor_affix.get("drop_mult", 1.0)) * mod_drop_mult
	var affix_crit_mult_bonus: float = float(floor_affix.get("global_crit_mult_bonus", 0.0))

	var guaranteed_elites_left: int = mod_extra_elites
	var enemies: Array[Dictionary] = []
	for i in range(enemy_count):
		var c: Vector2i = open_cells.pop_back()
		var eid: String = candidate_ids[rng.randi_range(0, candidate_ids.size() - 1)]
		var base_def: Dictionary = enemies_by_id[eid]
		var instance: Dictionary = env_calc.empower_enemy(base_def, env_snapshot, rng)

		instance["max_hp"] = max(1, int(round(float(instance.get("max_hp", 40)) * hp_floor_mult)))
		instance["hp"] = int(instance["max_hp"])
		instance["atk"] = max(1, int(round(float(instance.get("atk", 10)) * atk_floor_mult)))
		instance["def"] = max(0, int(round(float(instance.get("def", 2)) * def_floor_mult)))
		instance["floor_index"] = safe_floor
		instance["rarity_tier"] = "normal"
		instance["affix_names"] = []
		instance["crit_multiplier_bonus"] = float(instance.get("crit_multiplier_bonus", 0.0)) + affix_crit_mult_bonus
		instance["crit_chance_increased_ratio"] = float(instance.get("crit_chance_increased_ratio", 0.0)) + mod_crit_inc_add
		instance["drop_mult"] = (1.0 + float(safe_floor - 1) * 0.12) * affix_drop_mult
		instance["exp_mult"] = (1.0 + float(safe_floor - 1) * 0.20) * mod_exp_mult
		instance["equip_chance"] = minf(
			0.92,
			minf(
				float(scale_cfg.get("max_equip_drop_chance", 0.72)),
				0.28 + float(safe_floor - 1) * float(scale_cfg.get("equip_drop_bonus_per_floor", 0.08))
			) + mod_eq_bonus
		)
		instance["min_rarity"] = ""

		var dual_cfg: Dictionary = realm_rules.get("dual_element_rules", {})
		var active_env_elems: Array[String] = env_calc.pick_active_elements(env_snapshot)
		var r_tier_now: String = ""
		if i < gold_boss_count:
			_apply_rarity_tier(instance, "gold_boss", 2, rng)
			r_tier_now = "gold_boss"
			c = _pick_far_cell(c, open_cells, start_cell, exit_cell)
		elif guaranteed_elites_left > 0 or rng.randf() < elite_chance or (safe_floor >= 2 and i == gold_boss_count):
			_apply_rarity_tier(instance, "elite", 1, rng)
			r_tier_now = "elite"
			if guaranteed_elites_left > 0:
				guaranteed_elites_left -= 1

		instance["bonus_rarity"] = 0.0
		if active_env_elems.size() >= 2 and (r_tier_now == "elite" or r_tier_now == "gold_boss"):
			var dual_ch: float = float(dual_cfg.get("gold_boss_chance", 0.65)) if r_tier_now == "gold_boss" else float(dual_cfg.get("elite_chance", 0.45))
			if rng.randf() < dual_ch and env_calc.apply_secondary_element(instance, env_snapshot, rng):
				instance["drop_mult"] = float(instance.get("drop_mult", 1.0)) * float(dual_cfg.get("drop_bonus_mult", 1.35))
				instance["equip_chance"] = minf(1.0, float(instance.get("equip_chance", 0.35)) + float(dual_cfg.get("equip_drop_bonus", 0.10)))
				instance["bonus_rarity"] = float(dual_cfg.get("rarity_bonus", 0.15))
				var raw_n: String = str(instance.get("name_zh", ""))
				if raw_n.begins_with("【黃王】"):
					instance["name_zh"] = raw_n.replace("【黃王】", "【黃王・雙屬】")
				elif raw_n.begins_with("【菁英】"):
					instance["name_zh"] = raw_n.replace("【菁英】", "【菁英・雙屬】")

		if not combat_balance.is_empty():
			enemy_scaler.apply_floor_scaling_and_affixes(instance, safe_floor, "realm", str(instance.get("rarity_tier", "normal")), int(run_seed) + safe_floor * 503 + i * 71)
		else:
			instance["floor_affixes"] = []
			instance["base_crit_chance"] = 0.08 if str(instance.get("rarity_tier", "normal")) == "gold_boss" else 0.05
			instance["crit_chance_increased_ratio"] = float(instance.get("crit_chance_increased_ratio", 0.0))
			instance["total_crit_chance"] = EnemyScalerRef.compute_effective_crit(instance, 0.85, float(instance["base_crit_chance"]))

		instance["instance_id"] = "realm_e_%d_%d" % [safe_floor, i]
		instance["cell"] = [c.x, c.y]
		instance["alive"] = true
		enemies.append(instance)

	# 寶箱隨層數、環境詞綴（treasure_surge）與地圖裝置詞條（event_convergence）增加數量與獎勵倍率
	var min_ch: int = int(map_cfg.get("min_chests", 1))
	var max_ch: int = min(int(scale_cfg.get("max_chests_cap", 4)), int(map_cfg.get("max_chests", 2)) + int(floor(float(safe_floor - 1) * 0.5)))
	var extra_ch: int = int(floor_affix.get("extra_chests", 0)) + max(0, int(map_device_effects.get("extra_chests", 0)))
	var chest_count: int = min(open_cells.size(), rng.randi_range(min_ch, max(min_ch, max_ch)) + extra_ch)
	var ch_mult: float = (1.0 + float(safe_floor - 1) * float(scale_cfg.get("chest_material_per_floor", 0.25))) * mod_drop_mult
	var chests: Array[Dictionary] = []
	for i in range(chest_count):
		var c: Vector2i = open_cells.pop_back()
		chests.append({
			"id": "realm_c_%d_%d" % [safe_floor, i],
			"cell": [c.x, c.y],
			"opened": false,
			"materials": {
				"gold": int(round(float(rng.randi_range(20, 38)) * ch_mult)),
				"wood_log": int(round(float(rng.randi_range(2, 5)) * ch_mult)),
				"stone_chunk": int(round(float(rng.randi_range(2, 5)) * ch_mult))
			}
		})

	# 秘境事件房（奇遇）：僅在有傳入 event_pool 時生成，避免影響既有測試與舊配置
	var events: Array[Dictionary] = []
	if not event_pool.is_empty() and not open_cells.is_empty():
		var ev_base: int = max(0, int(event_spawn_rules.get("base_count", 1)))
		var ev_extra_floor: int = max(1, int(event_spawn_rules.get("extra_from_floor", 3)))
		var ev_extra_chance: float = float(event_spawn_rules.get("extra_chance", 0.55))
		var ev_max: int = max(1, int(event_spawn_rules.get("max_per_floor", 3)))
		var ev_count: int = ev_base
		if safe_floor >= ev_extra_floor and rng.randf() < ev_extra_chance:
			ev_count += 1
		ev_count += max(0, int(map_device_effects.get("extra_events", 0)))
		ev_count = min(min(ev_max, ev_count), open_cells.size())
		var ev_candidates: Array = event_pool.duplicate(true)
		for ei in range(ev_count):
			if ev_candidates.is_empty():
				ev_candidates = event_pool.duplicate(true)
			var pick_i: int = rng.randi_range(0, ev_candidates.size() - 1)
			var ev_def: Dictionary = ev_candidates[pick_i]
			ev_candidates.remove_at(pick_i)
			var ec: Vector2i = open_cells.pop_back()
			events.append({
				"id": "realm_ev_%d_%d" % [safe_floor, ei],
				"event_id": str(ev_def.get("id", "")),
				"name_zh": str(ev_def.get("name_zh", "奇遇事件")),
				"short_label": str(ev_def.get("short_label", "奇遇")),
				"color_hex": str(ev_def.get("color_hex", "#C48CFF")),
				"cell": [ec.x, ec.y],
				"resolved": false
			})

	var total_rarity_bonus: float = env_calc.get_rarity_bonus(env_snapshot) + float(safe_floor - 1) * float(scale_cfg.get("rarity_bonus_per_floor", 0.12)) + float(floor_affix.get("rarity_bonus", 0.0)) + mod_rarity_bonus
	var elite_cnt: int = 0
	var dual_cnt: int = 0
	for e: Dictionary in enemies:
		if str(e.get("rarity_tier", "normal")) == "elite":
			elite_cnt += 1
		if bool(e.get("is_dual_element", false)):
			dual_cnt += 1

	return {
		"seed": run_seed,
		"floor_index": safe_floor,
		"biome": biome,
		"layout_style": layout_style,
		"floor_affix": floor_affix,
		"map_device_effects": map_device_effects.duplicate(true),
		"grid_size": [width, height],
		"tiles": tiles,
		"start_cell": [start_cell.x, start_cell.y],
		"exit_cell": [exit_cell.x, exit_cell.y],
		"enemies": enemies,
		"chests": chests,
		"events": events,
		"elite_count": elite_cnt,
		"gold_boss_count": gold_boss_count,
		"dual_element_count": dual_cnt,
		"rarity_bonus": total_rarity_bonus
	}


func _apply_rarity_tier(instance: Dictionary, tier_id: String, affix_count: int, rng: RandomNumberGenerator) -> void:
	var tier_mults: Dictionary = realm_rules.get("elite_rules", {}).get("multipliers", {}).get(tier_id, {})
	instance["rarity_tier"] = tier_id
	var hp_m: float = float(tier_mults.get("hp", 1.45 if tier_id == "elite" else 2.05))
	var atk_m: float = float(tier_mults.get("atk", 1.18 if tier_id == "elite" else 1.30))
	var def_m: float = float(tier_mults.get("def", 1.15 if tier_id == "elite" else 1.25))
	var spd_add: int = 0

	var pool: Array = (realm_rules.get("elite_affixes", []) as Array).duplicate(true)
	var chosen_names: PackedStringArray = []
	for _k in range(min(affix_count, pool.size())):
		var idx: int = rng.randi_range(0, pool.size() - 1)
		var af: Dictionary = pool[idx]
		pool.remove_at(idx)
		chosen_names.append(str(af.get("name_zh", "")))
		hp_m *= float(af.get("hp_mult", 1.0))
		atk_m *= float(af.get("atk_mult", 1.0))
		def_m *= float(af.get("def_mult", 1.0))
		spd_add += int(af.get("speed_add", 0))

	instance["max_hp"] = max(1, int(round(float(instance.get("max_hp", 40)) * hp_m)))
	instance["hp"] = int(instance["max_hp"])
	instance["atk"] = max(1, int(round(float(instance.get("atk", 10)) * atk_m)))
	instance["def"] = max(0, int(round(float(instance.get("def", 2)) * def_m)))
	instance["speed"] = int(instance.get("speed", 10)) + spd_add
	instance["affix_names"] = Array(chosen_names)
	instance["drop_mult"] = float(instance.get("drop_mult", 1.0)) * float(tier_mults.get("drop_mult", 1.6))
	instance["exp_mult"] = float(instance.get("exp_mult", 1.0)) * float(tier_mults.get("exp_mult", 1.7))
	instance["equip_chance"] = maxf(float(instance.get("equip_chance", 0.35)), float(tier_mults.get("equip_chance", 0.65)))
	instance["min_rarity"] = str(tier_mults.get("min_rarity", "magic" if tier_id == "elite" else "rare"))

	# v1.20.0：菁英與金色小黃王配置元素護盾與蓄力大招（資料驅動讀取 combat_balance.tactical_mechanics）
	var tac_cfg: Dictionary = combat_balance.get("tactical_mechanics", {})
	var bar_elem: String = str(instance.get("empowered_element", instance.get("element", "wood")))
	var bar_pts: int = int(tac_cfg.get("realm_gold_boss_barrier_points", 4)) if tier_id == "gold_boss" else int(tac_cfg.get("realm_elite_barrier_points", 2))
	var chg_iv: int = int(tac_cfg.get("realm_gold_boss_charge_interval", 3)) if tier_id == "gold_boss" else int(tac_cfg.get("realm_elite_charge_interval", 3))
	instance["barrier_element"] = bar_elem
	instance["barrier_max"] = max(0, bar_pts)
	instance["barrier_points"] = max(0, bar_pts)
	instance["charge_skill"] = {
		"every_turns": max(2, chg_iv),
		"name_zh": "霸主重擊" if tier_id == "gold_boss" else "菁英強襲",
		"damage_mult": 1.90 if tier_id == "gold_boss" else 1.70,
		"element": bar_elem
	}
	instance["charge_counter"] = 0
	instance["charge_state"] = ""
	instance["stunned_turns"] = 0
	instance["broken_vuln_turns"] = 0

	var prefix: String = "【黃王】" if tier_id == "gold_boss" else "【菁英】"
	var affix_str: String = ("·".join(chosen_names) + "・") if not chosen_names.is_empty() else ""
	instance["name_zh"] = "%s%s%s" % [prefix, affix_str, str(instance.get("name_zh", "怪物"))]


func _pick_far_cell(current: Vector2i, pool: Array[Vector2i], start_cell: Vector2i, exit_cell: Vector2i) -> Vector2i:
	if pool.is_empty():
		return current
	var best_idx: int = -1
	var best_score: int = IsoGridRef.manhattan(current, start_cell) - IsoGridRef.manhattan(current, exit_cell)
	for i in range(pool.size()):
		var cand: Vector2i = pool[i]
		var score: int = IsoGridRef.manhattan(cand, start_cell) - IsoGridRef.manhattan(cand, exit_cell)
		if score > best_score:
			best_score = score
			best_idx = i
	if best_idx >= 0:
		var chosen: Vector2i = pool[best_idx]
		pool[best_idx] = current
		return chosen
	return current


func _is_floor_tile(tiles: Dictionary, p: Vector2i) -> bool:
	return str(tiles.get("%d,%d" % [p.x, p.y], "wall")) == "floor"


func _collect_reachable_floor(tiles: Dictionary, grid_size: Vector2i, start_cell: Vector2i) -> Dictionary:
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = [start_cell]
	visited["%d,%d" % [start_cell.x, start_cell.y]] = start_cell
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for n: Vector2i in IsoGridRef.get_neighbors4(cur):
			if not IsoGridRef.is_in_bounds(n, grid_size):
				continue
			var k := "%d,%d" % [n.x, n.y]
			if visited.has(k) or not _is_floor_tile(tiles, n):
				continue
			visited[k] = n
			queue.append(n)
	return visited


func _carve_layout_obstacles(
	tiles: Dictionary,
	grid_size: Vector2i,
	start_cell: Vector2i,
	exit_cell: Vector2i,
	layout_style: String,
	rng: RandomNumberGenerator
) -> void:
	var width: int = grid_size.x
	var height: int = grid_size.y
	var cx: int = floori(width * 0.5)
	var cy: int = floori(height * 0.5)

	match layout_style:
		"bridges":
			# 中央裂谷／熔岩河／冰河分隔兩岸，僅保留 1～2 座窄橋連通！
			var river_cols: Array[int] = [cx - 1, cx]
			if width >= 13:
				river_cols = [cx - 1, cx, cx + 1]
			var bridge_y1: int = rng.randi_range(2, max(2, cy - 1))
			var bridge_y2: int = rng.randi_range(min(height - 3, cy + 1), height - 3)
			for y in range(1, height - 1):
				for x: int in river_cols:
					if y == bridge_y1 or y == bridge_y2:
						continue
					tiles["%d,%d" % [x, y]] = "chasm"
			# 兩岸角落點綴主題柱體
			for c: Vector2i in [Vector2i(2, 2), Vector2i(2, height - 3), Vector2i(width - 3, 2), Vector2i(width - 3, height - 3)]:
				if IsoGridRef.manhattan(c, start_cell) > 1 and IsoGridRef.manhattan(c, exit_cell) > 1:
					tiles["%d,%d" % [c.x, c.y]] = "wall"

		"arena":
			# 八角形祭壇競技場：四角化為深淵／岩漿池，中心留空開戰並對稱豎立 4 根主題石柱
			for y in range(1, height - 1):
				for x in range(1, width - 1):
					var corner_dist: int = mini(x, width - 1 - x) + mini(y, height - 1 - y)
					var c := Vector2i(x, y)
					if corner_dist <= 2 and IsoGridRef.manhattan(c, start_cell) > 1 and IsoGridRef.manhattan(c, exit_cell) > 1:
						tiles["%d,%d" % [x, y]] = "chasm"
			for off: Vector2i in [Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2)]:
				var pc := Vector2i(cx + off.x, cy + off.y)
				if IsoGridRef.is_in_bounds(pc, grid_size) and IsoGridRef.manhattan(pc, start_cell) > 1 and IsoGridRef.manhattan(pc, exit_cell) > 1:
					tiles["%d,%d" % [pc.x, pc.y]] = "wall"

		"cavern":
			# 不規則洞穴：外圈隨機侵蝕為深淵／沼澤／虛空，形成有機洞窟輪廓
			for y in range(1, height - 1):
				for x in range(1, width - 1):
					var is_outer_ring: bool = (x == 1 or y == 1 or x == width - 2 or y == height - 2)
					var c := Vector2i(x, y)
					if is_outer_ring and IsoGridRef.manhattan(c, start_cell) > 1 and IsoGridRef.manhattan(c, exit_cell) > 1 and rng.randf() < 0.55:
						tiles["%d,%d" % [x, y]] = "chasm"
			# 內部隨機開鑿幾小塊岩塊＋裂溝
			for _k in range(rng.randi_range(6, 11)):
				var rx: int = rng.randi_range(2, width - 3)
				var ry: int = rng.randi_range(2, height - 3)
				var rc := Vector2i(rx, ry)
				if IsoGridRef.manhattan(rc, start_cell) <= 1 or IsoGridRef.manhattan(rc, exit_cell) <= 1:
					continue
				var key := "%d,%d" % [rx, ry]
				tiles[key] = "chasm" if rng.randf() < 0.35 else "wall"
				if IsoGridRef.find_path(start_cell, exit_cell, grid_size, func(p: Vector2i) -> bool: return _is_floor_tile(tiles, p)).is_empty():
					tiles[key] = "floor"

		"labyrinth":
			# 迴旋長廊：交錯直牆搭配少量深淵凹槽，節奏緊湊
			var col1: int = max(3, int(width * 0.33))
			var col2: int = min(width - 4, int(width * 0.67))
			var gap1: int = 2 if rng.randf() < 0.5 else height - 3
			var gap2: int = height - 3 if gap1 == 2 else 2
			for y in range(2, height - 2):
				if y != gap1 and y != cy:
					tiles["%d,%d" % [col1, y]] = "wall"
				if y != gap2:
					tiles["%d,%d" % [col2, y]] = "wall"
			# 邊角點綴裂隙
			tiles["%d,%d" % [1, 1]] = "chasm"
			tiles["%d,%d" % [width - 2, height - 2]] = "chasm"
			tiles["%d,%d" % [1, height - 2]] = "chasm"
			tiles["%d,%d" % [width - 2, 1]] = "chasm"

		"cross":
			# 中央十字祭壇＋四角裂隙
			for c: Vector2i in [
				Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2),
				Vector2i(width - 2, 1), Vector2i(width - 3, 1), Vector2i(width - 2, 2),
				Vector2i(1, height - 2), Vector2i(2, height - 2), Vector2i(1, height - 3),
				Vector2i(width - 2, height - 2), Vector2i(width - 3, height - 2), Vector2i(width - 2, height - 3)
			]:
				if IsoGridRef.manhattan(c, start_cell) > 1 and IsoGridRef.manhattan(c, exit_cell) > 1:
					tiles["%d,%d" % [c.x, c.y]] = "chasm"
			for off: Vector2i in [Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2), Vector2i(0, -2), Vector2i(0, 2)]:
				var pc := Vector2i(cx + off.x, cy + off.y)
				if IsoGridRef.is_in_bounds(pc, grid_size) and IsoGridRef.manhattan(pc, start_cell) > 1 and IsoGridRef.manhattan(pc, exit_cell) > 1:
					tiles["%d,%d" % [pc.x, pc.y]] = "wall"

		_:
			# 強化柱陣＋少量水窪／裂縫
			for y in range(2, height - 2):
				for x in range(2, width - 2):
					if x % 2 == 0 and y % 2 == 0 and rng.randf() < 0.55:
						var c := Vector2i(x, y)
						if IsoGridRef.manhattan(c, start_cell) > 1 and IsoGridRef.manhattan(c, exit_cell) > 1:
							var key := "%d,%d" % [x, y]
							tiles[key] = "chasm" if rng.randf() < 0.3 else "wall"
							if IsoGridRef.find_path(start_cell, exit_cell, grid_size, func(p: Vector2i) -> bool: return _is_floor_tile(tiles, p)).is_empty():
								tiles[key] = "floor"

	# 確保起點與出口必為地板，且兩點之間至少有一條連通路徑
	tiles["%d,%d" % [start_cell.x, start_cell.y]] = "floor"
	tiles["%d,%d" % [exit_cell.x, exit_cell.y]] = "floor"
	if IsoGridRef.find_path(start_cell, exit_cell, grid_size, func(p: Vector2i) -> bool: return _is_floor_tile(tiles, p)).is_empty():
		var px: int = start_cell.x
		var py: int = start_cell.y
		while px != exit_cell.x:
			tiles["%d,%d" % [px, py]] = "floor"
			px += 1 if exit_cell.x > px else -1
		while py != exit_cell.y:
			tiles["%d,%d" % [px, py]] = "floor"
			py += 1 if exit_cell.y > py else -1


func _shuffle(arr: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
