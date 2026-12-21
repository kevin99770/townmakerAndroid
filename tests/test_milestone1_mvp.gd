extends SceneTree
## Milestone 1 可玩原型驗證測試：驗證 IsoGrid、主塔 3 層 JSON、家園佔格、RealmGenerator 與全場景載入。

var failures: Array[String] = []
var checks_passed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	var data_db: Node = root.get_node_or_null("DataDB")
	var game_state: Node = root.get_node_or_null("GameState")

	_assert_true(data_db != null and data_db.is_loaded, "DataDB 應成功載入全部資料")
	_assert_true(game_state != null, "GameState 應已註冊")

	# 1. IsoGrid 座標往返與尋路驗證
	var origin := Vector2(640.0, 120.0)
	for y in range(6):
		for x in range(6):
			var c := Vector2i(x, y)
			var w: Vector2 = IsoGrid.cell_to_world(c, origin, 128.0, 64.0)
			var back: Vector2i = IsoGrid.world_to_cell(w, origin, 128.0, 64.0)
			_assert_eq(back, c, "IsoGrid 中心座標往返應一致 (%d,%d)" % [x, y])

	var blocked_path: Array[Vector2i] = IsoGrid.find_path(
		Vector2i(0, 0),
		Vector2i(2, 0),
		Vector2i(3, 3),
		func(p: Vector2i) -> bool: return p != Vector2i(1, 0)
	)
	_assert_true(not blocked_path.is_empty() and blocked_path[-1] == Vector2i(2, 0), "BFS 尋路應能繞過障礙物到達終點")

	# 2. 固定主塔手工 JSON 驗證（已擴充至 20 層）
	_assert_true(data_db.tower_floors_by_number.size() >= 20, "應載入至少 20 層主塔 JSON（目前 %d）" % data_db.tower_floors_by_number.size())
	for floor_num in [1, 2, 3]:
		var f: Dictionary = data_db.get_tower_floor(floor_num)
		_assert_true(not f.is_empty(), "第 %d 層資料應存在" % floor_num)
		var gs: Array = f.get("grid_size", [9, 9])
		var gsz := Vector2i(int(gs[0]), int(gs[1]))
		var start_arr: Array = f.get("start_cell", [0, 0])
		_assert_true(IsoGrid.is_in_bounds(Vector2i(int(start_arr[0]), int(start_arr[1])), gsz), "%dF 起點應在地圖內" % floor_num)
		for e_var: Variant in f.get("enemies", []):
			var e: Dictionary = e_var
			_assert_true(not data_db.get_enemy(str(e.get("enemy_id", ""))).is_empty(), "%dF 怪物 ID 應存在：%s" % [floor_num, str(e.get("enemy_id", ""))])
		for d_var: Variant in f.get("doors", []):
			var d: Dictionary = d_var
			_assert_true(not data_db.get_item(str(d.get("key_id", ""))).is_empty(), "%dF 門鑰匙 ID 應存在" % floor_num)

	# 3. 家園 2x2 / 1x1 佔格碰撞與免費收回驗證
	game_state.reset_new_game()
	_assert_true(game_state.can_place_homeland_object("forge", Vector2i(2, 2)), "空地應允許放置 2x2 鐵匠鋪")
	game_state.place_homeland_object("forge", Vector2i(2, 2))
	_assert_true(not game_state.can_place_homeland_object("env_fire_crystal", Vector2i(3, 3)), "2x2 鐵匠鋪覆蓋格 (3,3) 不應再允許放置")
	_assert_true(not game_state.can_place_homeland_object("forge", Vector2i(15, 15)), "超出 16x16 邊界的 2x2 建築應被阻擋")
	_assert_true(game_state.remove_homeland_object_at(Vector2i(3, 3)), "點擊 2x2 建築任一佔格應能免費收回")
	_assert_true(game_state.can_place_homeland_object("env_fire_crystal", Vector2i(3, 3)), "收回後該格應恢復可放置")

	# 4. 玩家戰鬥單位裝備加成與主塔樓層 delta 驗證
	var hero_unit: Dictionary = game_state.build_player_combat_unit()
	_assert_eq(int(hero_unit["atk"]), 28, "基礎攻擊 18 + 鐵製短劍 10 應為 28")
	_assert_eq(int(hero_unit["def"]), 11, "基礎防禦 6 + 旅人皮甲 5 應為 11")
	_assert_eq(int(hero_unit["max_hp"]), 145, "基礎 HP 120 + 旅人皮甲 25 應為 145")
	game_state.mark_tower_flag(1, "opened_doors", "f1_door_1")
	_assert_true(game_state.get_floor_delta(1)["opened_doors"].has("f1_door_1"), "主塔已開門應記錄於 floor_deltas")

	# 5. RealmGenerator 可重現性與起點→出口連通性驗證
	var gen := RealmGenerator.new(data_db.realm_rules, data_db.enemies_by_id)
	var env_snap := {"wood": 0, "water": 0, "fire": 30, "earth": 0}
	var realm_a: Dictionary = gen.generate_floor(777, 1, env_snap)
	var realm_b: Dictionary = gen.generate_floor(777, 1, env_snap)
	_assert_eq(realm_a["exit_cell"], realm_b["exit_cell"], "相同 Seed 生成的秘境出口位置應一致")
	_assert_eq(realm_a["enemies"].size(), realm_b["enemies"].size(), "相同 Seed 生成的怪物數應一致")
	var sc_arr: Array = realm_a["start_cell"]
	var ec_arr: Array = realm_a["exit_cell"]
	var gs_arr: Array = realm_a["grid_size"]
	var tiles: Dictionary = realm_a["tiles"]
	var r_path: Array[Vector2i] = IsoGrid.find_path(
		Vector2i(int(sc_arr[0]), int(sc_arr[1])),
		Vector2i(int(ec_arr[0]), int(ec_arr[1])),
		Vector2i(int(gs_arr[0]), int(gs_arr[1])),
		func(p: Vector2i) -> bool: return str(tiles.get("%d,%d" % [p.x, p.y], "wall")) != "wall"
	)
	_assert_true(not r_path.is_empty(), "秘境起點到通關出口必須保證連通")
	_assert_eq(str(realm_a["enemies"][0]["empowered_element"]), "fire", "僅有火權重快照時秘境怪物應受火強化")

	# 6. 全部 5 個場景資源載入驗證
	for scene_path: String in [
		"res://scenes/main/main.tscn",
		"res://scenes/homeland/homeland.tscn",
		"res://scenes/tower/tower.tscn",
		"res://scenes/combat/combat_screen.tscn",
		"res://scenes/realm/realm.tscn"
	]:
		var packed: Resource = load(scene_path)
		_assert_true(packed is PackedScene, "場景應可正常載入：%s" % scene_path)

	_finish()


func _assert_true(condition: bool, message: String) -> void:
	if condition:
		checks_passed += 1
	else:
		failures.append("FAIL: %s" % message)


func _assert_eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual == expected:
		checks_passed += 1
	else:
		failures.append("FAIL: %s (expected=%s, actual=%s)" % [message, str(expected), str(actual)])


func _finish() -> void:
	if failures.is_empty():
		print("PASS: Milestone 1 MVP headless tests passed (%d checks)." % checks_passed)
		quit(0)
	else:
		for f: String in failures:
			printerr(f)
		printerr("FAILED: %d/%d checks failed." % [failures.size(), checks_passed + failures.size()])
		quit(1)
