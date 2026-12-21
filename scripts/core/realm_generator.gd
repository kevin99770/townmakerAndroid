class_name RealmGenerator
extends RefCounted
## 無頭隨機秘境生成器：依 seed 與家園環境權重快照生成連通的 11x11 格子地圖與強化怪物。

const EnvCalcRef = preload("res://scripts/core/environment_calc.gd")
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")

var realm_rules: Dictionary
var enemies_by_id: Dictionary
var env_calc: EnvCalcRef


func _init(p_realm_rules: Dictionary, p_enemies_by_id: Dictionary) -> void:
	realm_rules = p_realm_rules
	enemies_by_id = p_enemies_by_id
	env_calc = EnvCalcRef.new(realm_rules)


func generate_floor(run_seed: int, floor_index: int, env_snapshot: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(run_seed) + floor_index * 7919

	var map_cfg: Dictionary = realm_rules.get("map_generation", {})
	var sz_arr: Array = map_cfg.get("default_size", [11, 11])
	var width: int = int(sz_arr[0])
	var height: int = int(sz_arr[1])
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

	# 放置一些隨機內部石柱，確保起點→出口始終連通
	var pillar_candidates: Array[Vector2i] = []
	for y in range(2, height - 2):
		for x in range(2, width - 2):
			var c := Vector2i(x, y)
			if IsoGridRef.manhattan(c, start_cell) <= 1 or IsoGridRef.manhattan(c, exit_cell) <= 1:
				continue
			pillar_candidates.append(c)

	var desired_pillars: int = rng.randi_range(6, 12)
	var placed_pillars: int = 0
	var attempts: int = 0
	while placed_pillars < desired_pillars and attempts < 40 and not pillar_candidates.is_empty():
		attempts += 1
		var idx: int = rng.randi_range(0, pillar_candidates.size() - 1)
		var cell: Vector2i = pillar_candidates[idx]
		pillar_candidates.remove_at(idx)
		var key := "%d,%d" % [cell.x, cell.y]
		tiles[key] = "wall"
		var check_path: Array[Vector2i] = IsoGridRef.find_path(
			start_cell,
			exit_cell,
			grid_size,
			func(p: Vector2i) -> bool: return str(tiles.get("%d,%d" % [p.x, p.y], "wall")) != "wall"
		)
		if check_path.is_empty():
			tiles[key] = "floor"
		else:
			placed_pillars += 1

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

	var enemy_ids: Array[String] = []
	for eid_var: Variant in enemies_by_id.keys():
		var e_def: Dictionary = enemies_by_id[eid_var]
		if bool(e_def.get("is_boss", false)):
			continue
		enemy_ids.append(str(eid_var))
	enemy_ids.sort()

	var min_enemies: int = int(map_cfg.get("min_enemies", 4))
	var max_enemies: int = int(map_cfg.get("max_enemies", 8))
	var enemy_count: int = min(open_cells.size(), rng.randi_range(min_enemies, max_enemies))
	var enemies: Array[Dictionary] = []
	for i in range(enemy_count):
		var c: Vector2i = open_cells.pop_back()
		var eid: String = enemy_ids[rng.randi_range(0, enemy_ids.size() - 1)]
		var base_def: Dictionary = enemies_by_id[eid]
		var instance: Dictionary = env_calc.empower_enemy(base_def, env_snapshot, rng)
		instance["instance_id"] = "realm_e_%d_%d" % [floor_index, i]
		instance["cell"] = [c.x, c.y]
		instance["alive"] = true
		enemies.append(instance)

	var min_chests: int = int(map_cfg.get("min_chests", 1))
	var max_chests: int = int(map_cfg.get("max_chests", 3))
	var chest_count: int = min(open_cells.size(), rng.randi_range(min_chests, max_chests))
	var chests: Array[Dictionary] = []
	for i in range(chest_count):
		var c: Vector2i = open_cells.pop_back()
		chests.append({
			"id": "realm_c_%d_%d" % [floor_index, i],
			"cell": [c.x, c.y],
			"opened": false,
			"materials": {
				"gold": rng.randi_range(18, 36),
				"wood_log": rng.randi_range(2, 5),
				"stone_chunk": rng.randi_range(2, 5)
			}
		})

	return {
		"seed": run_seed,
		"floor_index": floor_index,
		"grid_size": [width, height],
		"tiles": tiles,
		"start_cell": [start_cell.x, start_cell.y],
		"exit_cell": [exit_cell.x, exit_cell.y],
		"enemies": enemies,
		"chests": chests,
		"rarity_bonus": env_calc.get_rarity_bonus(env_snapshot)
	}


func _shuffle(arr: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
