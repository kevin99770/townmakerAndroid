class_name RealmGenerator
extends RefCounted
## 無頭隨機秘境生成器（D3 式多層推進）：依 seed、層數與家園環境快照生成變化地形主題、遞增強化怪物、藍光菁英與金色小黃王。

const EnvCalcRef = preload("res://scripts/core/environment_calc.gd")
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")

var realm_rules: Dictionary
var enemies_by_id: Dictionary
var env_calc: EnvCalcRef


func _init(p_realm_rules: Dictionary, p_enemies_by_id: Dictionary) -> void:
	realm_rules = p_realm_rules
	enemies_by_id = p_enemies_by_id
	env_calc = EnvCalcRef.new(realm_rules)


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


func generate_floor(run_seed: int, floor_index: int, env_snapshot: Dictionary) -> Dictionary:
	var safe_floor: int = max(1, floor_index)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(run_seed) + safe_floor * 7919

	var map_cfg: Dictionary = realm_rules.get("map_generation", {})
	var scale_cfg: Dictionary = realm_rules.get("floor_scaling", {})
	var elite_cfg: Dictionary = realm_rules.get("elite_rules", {})
	var biome: Dictionary = pick_biome(run_seed, safe_floor)
	var layout_style: String = str(biome.get("layout", "pillars"))

	var sz_arr: Array = map_cfg.get("default_size", [11, 11])
	var base_w: int = int(sz_arr[0])
	var base_h: int = int(sz_arr[1])
	var step_every: int = max(1, int(scale_cfg.get("map_size_step_every", 3)))
	var max_sz: int = int(scale_cfg.get("max_map_size", 13))
	var size_bonus: int = int(floor(float(safe_floor - 1) / float(step_every)))
	var width: int = min(max_sz, base_w + size_bonus)
	var height: int = min(max_sz, base_h + size_bonus)
	# 保持奇數尺寸讓十字/房間佈局對稱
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

	# 依地形主題繪製不同內部結構（仍確保起點→出口連通）
	_carve_layout_obstacles(tiles, grid_size, start_cell, exit_cell, layout_style, rng)

	# 蒐集可放置物件的地板格
	var open_cells: Array[Vector2i] = []
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			var c := Vector2i(x, y)
			if c == start_cell or c == exit_cell:
				continue
			if str(tiles.get("%d,%d" % [c.x, c.y], "wall")) == "floor":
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
			# 主題偏好屬性與當前適齡高階怪稍微提高抽籤權重
			if preferred_elems.has(str(e_def.get("element", ""))):
				candidate_ids.append(str(eid_var))
			if safe_floor >= 3 and e_tier >= 2:
				candidate_ids.append(str(eid_var))
	if candidate_ids.is_empty():
		for eid_var: Variant in enemies_by_id.keys():
			if not bool((enemies_by_id[eid_var] as Dictionary).get("is_boss", false)):
				candidate_ids.append(str(eid_var))
	candidate_ids.sort()

	# 層數遞增怪物數量
	var min_e: int = int(map_cfg.get("min_enemies", 4)) + int(floor(float(safe_floor - 1) * 0.7))
	var max_e: int = int(map_cfg.get("max_enemies", 7)) + int(floor(float(safe_floor - 1) * 0.9))
	var cap_e: int = int(scale_cfg.get("max_enemies_cap", 12))
	min_e = min(cap_e, min_e)
	max_e = min(cap_e, max(min_e, max_e))
	var enemy_count: int = min(open_cells.size(), rng.randi_range(min_e, max_e))

	# 決定本層「小黃王」與「藍光菁英」名額
	var gold_boss_count: int = 0
	var guar_floor: int = int(elite_cfg.get("gold_boss_guaranteed_from_floor", 2))
	if safe_floor >= guar_floor:
		gold_boss_count = 1
		if safe_floor >= int(elite_cfg.get("gold_boss_extra_from_floor", 4)) and rng.randf() < float(elite_cfg.get("gold_boss_extra_chance", 0.35)):
			gold_boss_count = 2
	elif rng.randf() < float(elite_cfg.get("gold_boss_first_floor_chance", 0.65)):
		gold_boss_count = 1
	gold_boss_count = min(gold_boss_count, max(0, enemy_count - 1))

	var elite_chance: float = minf(
		float(elite_cfg.get("elite_max_chance", 0.55)),
		float(elite_cfg.get("elite_base_chance", 0.25)) + float(safe_floor - 1) * float(elite_cfg.get("elite_chance_per_floor", 0.08))
	)
	var hp_floor_mult: float = 1.0 + float(safe_floor - 1) * float(scale_cfg.get("enemy_hp_per_floor", 0.18))
	var atk_floor_mult: float = 1.0 + float(safe_floor - 1) * float(scale_cfg.get("enemy_atk_per_floor", 0.12))
	var def_floor_mult: float = 1.0 + float(safe_floor - 1) * float(scale_cfg.get("enemy_def_per_floor", 0.08))

	# 將小黃王優先放在偏靠近後半場（離起點較遠）的開闊格，營造層底首領感
	var enemies: Array[Dictionary] = []
	for i in range(enemy_count):
		var c: Vector2i = open_cells.pop_back()
		var eid: String = candidate_ids[rng.randi_range(0, candidate_ids.size() - 1)]
		var base_def: Dictionary = enemies_by_id[eid]
		var instance: Dictionary = env_calc.empower_enemy(base_def, env_snapshot, rng)

		# 套用秘境層數強度倍率
		instance["max_hp"] = max(1, int(round(float(instance.get("max_hp", 40)) * hp_floor_mult)))
		instance["hp"] = int(instance["max_hp"])
		instance["atk"] = max(1, int(round(float(instance.get("atk", 10)) * atk_floor_mult)))
		instance["def"] = max(0, int(round(float(instance.get("def", 2)) * def_floor_mult)))
		instance["floor_index"] = safe_floor
		instance["rarity_tier"] = "normal"
		instance["affix_names"] = []
		instance["drop_mult"] = 1.0 + float(safe_floor - 1) * 0.12
		instance["exp_mult"] = 1.0 + float(safe_floor - 1) * 0.20
		instance["equip_chance"] = minf(
			float(scale_cfg.get("max_equip_drop_chance", 0.72)),
			0.28 + float(safe_floor - 1) * float(scale_cfg.get("equip_drop_bonus_per_floor", 0.08))
		)
		instance["min_rarity"] = ""

		if i < gold_boss_count:
			_apply_rarity_tier(instance, "gold_boss", 2, rng)
			# 把小黃王放得遠離起點
			c = _pick_far_cell(c, open_cells, start_cell, exit_cell)
		elif rng.randf() < elite_chance or (safe_floor >= 2 and i == gold_boss_count):
			_apply_rarity_tier(instance, "elite", 1, rng)

		instance["instance_id"] = "realm_e_%d_%d" % [safe_floor, i]
		instance["cell"] = [c.x, c.y]
		instance["alive"] = true
		enemies.append(instance)

	# 寶箱隨層數增加數量與獎勵倍率
	var min_ch: int = int(map_cfg.get("min_chests", 1))
	var max_ch: int = min(int(scale_cfg.get("max_chests_cap", 4)), int(map_cfg.get("max_chests", 2)) + int(floor(float(safe_floor - 1) * 0.5)))
	var chest_count: int = min(open_cells.size(), rng.randi_range(min_ch, max(min_ch, max_ch)))
	var ch_mult: float = 1.0 + float(safe_floor - 1) * float(scale_cfg.get("chest_material_per_floor", 0.25))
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

	var total_rarity_bonus: float = env_calc.get_rarity_bonus(env_snapshot) + float(safe_floor - 1) * float(scale_cfg.get("rarity_bonus_per_floor", 0.12))
	var elite_cnt: int = 0
	for e: Dictionary in enemies:
		if str(e.get("rarity_tier", "normal")) == "elite":
			elite_cnt += 1

	return {
		"seed": run_seed,
		"floor_index": safe_floor,
		"biome": biome,
		"grid_size": [width, height],
		"tiles": tiles,
		"start_cell": [start_cell.x, start_cell.y],
		"exit_cell": [exit_cell.x, exit_cell.y],
		"enemies": enemies,
		"chests": chests,
		"elite_count": elite_cnt,
		"gold_boss_count": gold_boss_count,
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
	var desired: Array[Vector2i] = []

	match layout_style:
		"corridors":
			# 交錯直牆走廊，節奏緊湊
			var col1: int = int(width * 0.35)
			var col2: int = int(width * 0.65)
			for y in range(2, height - 2):
				if y != 2 and y != height - 4:
					desired.append(Vector2i(col1, y))
				if y != 3 and y != height - 3:
					desired.append(Vector2i(col2, y))
		"rooms":
			# 四角對稱厚柱營造石室廳堂感
			var rx1: int = 3
			var rx2: int = width - 4
			var ry1: int = 3
			var ry2: int = height - 4
			for c: Vector2i in [
				Vector2i(rx1, ry1), Vector2i(rx1 + 1, ry1),
				Vector2i(rx2, ry1), Vector2i(rx2 - 1, ry1),
				Vector2i(rx1, ry2), Vector2i(rx1 + 1, ry2),
				Vector2i(rx2, ry2), Vector2i(rx2 - 1, ry2)
			]:
				desired.append(c)
		"cross":
			# 中央十字祭壇石柱
			var cx: int = floori(width * 0.5)
			var cy: int = floori(height * 0.5)
			for off: Vector2i in [
				Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2),
				Vector2i(0, -2), Vector2i(0, 2)
			]:
				desired.append(Vector2i(cx + off.x, cy + off.y))

	# 套用主題結構牆（逐格確認連通）
	for c: Vector2i in desired:
		if c.x <= 1 or c.y <= 1 or c.x >= width - 2 or c.y >= height - 2:
			continue
		if IsoGridRef.manhattan(c, start_cell) <= 1 or IsoGridRef.manhattan(c, exit_cell) <= 1:
			continue
		var key := "%d,%d" % [c.x, c.y]
		tiles[key] = "wall"
		if IsoGridRef.find_path(start_cell, exit_cell, grid_size, func(p: Vector2i) -> bool: return str(tiles.get("%d,%d" % [p.x, p.y], "wall")) != "wall").is_empty():
			tiles[key] = "floor"

	# 再隨機補幾根掩體石柱增加變化
	var pillar_candidates: Array[Vector2i] = []
	for y in range(2, height - 2):
		for x in range(2, width - 2):
			var c := Vector2i(x, y)
			if str(tiles.get("%d,%d" % [x, y], "wall")) != "floor":
				continue
			if IsoGridRef.manhattan(c, start_cell) <= 1 or IsoGridRef.manhattan(c, exit_cell) <= 1:
				continue
			pillar_candidates.append(c)

	var extra_pillars: int = rng.randi_range(5, 9) if layout_style == "pillars" else rng.randi_range(2, 5)
	var placed: int = 0
	var attempts: int = 0
	while placed < extra_pillars and attempts < 36 and not pillar_candidates.is_empty():
		attempts += 1
		var idx: int = rng.randi_range(0, pillar_candidates.size() - 1)
		var cell: Vector2i = pillar_candidates[idx]
		pillar_candidates.remove_at(idx)
		var key := "%d,%d" % [cell.x, cell.y]
		tiles[key] = "wall"
		if IsoGridRef.find_path(start_cell, exit_cell, grid_size, func(p: Vector2i) -> bool: return str(tiles.get("%d,%d" % [p.x, p.y], "wall")) != "wall").is_empty():
			tiles[key] = "floor"
		else:
			placed += 1


func _shuffle(arr: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
