extends SceneTree
## V1 擴充驗證測試：符文鑲嵌／拆卸、Boss 遺物開戰與燃燒暴擊連動、20 層固定主塔連通性與秘境排除 Boss。

const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const CombatEngineRef = preload("res://scripts/core/combat_engine.gd")
const RealmGeneratorRef = preload("res://scripts/core/realm_generator.gd")

var failures: Array[String] = []
var checks_passed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	var data_db: Node = root.get_node_or_null("DataDB")
	var game_state: Node = root.get_node_or_null("GameState")

	_assert_true(data_db != null and data_db.is_loaded, "DataDB 應成功載入包含 runes 與 relics 的全部資料")
	_assert_eq(data_db.runes_by_id.size(), 5, "符文數量應為 5")
	_assert_eq(data_db.relics_by_id.size(), 4, "遺物數量應為 4")
	_assert_true(data_db.enemies_by_id.size() >= 12, "怪物數量應至少為 12（目前 %d）" % data_db.enemies_by_id.size())
	_assert_eq(data_db.tower_floors_by_number.size(), 20, "主塔應有完整 20 層 JSON")

	# 1. 主塔 1F～20F 參照完整性與 BFS 連通性驗證（忽略上鎖門）
	var boss_floors := {
		5: "boss_forest_guardian",
		10: "boss_spring_leviathan",
		15: "boss_magma_colossus",
		20: "boss_cavern_monarch"
	}
	for floor_num in range(1, 21):
		var f: Dictionary = data_db.get_tower_floor(floor_num)
		_assert_true(not f.is_empty(), "%dF 資料應存在" % floor_num)
		var gs: Array = f.get("grid_size", [9, 9])
		var gsz := Vector2i(int(gs[0]), int(gs[1]))
		var wall_set: Dictionary = {}
		for w_var: Variant in f.get("walls", []):
			var w_arr: Array = w_var
			wall_set["%d,%d" % [int(w_arr[0]), int(w_arr[1])]] = true
		var sc_arr: Array = f.get("start_cell", [0, 0])
		var start_cell := Vector2i(int(sc_arr[0]), int(sc_arr[1]))
		_assert_true(IsoGridRef.is_in_bounds(start_cell, gsz), "%dF 起點應在邊界內" % floor_num)

		var walkable_fn := func(p: Vector2i) -> bool:
			return not wall_set.has("%d,%d" % [p.x, p.y])

		var stairs_var: Variant = f.get("stairs_up", null)
		if typeof(stairs_var) == TYPE_ARRAY:
			var st_arr: Array = stairs_var
			var st_cell := Vector2i(int(st_arr[0]), int(st_arr[1]))
			_assert_true(IsoGridRef.is_in_bounds(st_cell, gsz), "%dF 樓梯應在邊界內" % floor_num)
			var st_path: Array[Vector2i] = IsoGridRef.find_path(start_cell, st_cell, gsz, walkable_fn)
			_assert_true(not st_path.is_empty(), "%dF 起點至上樓梯必須連通" % floor_num)

		var found_boss := false
		for e_var: Variant in f.get("enemies", []):
			var e: Dictionary = e_var
			var eid: String = str(e.get("enemy_id", ""))
			var e_def: Dictionary = data_db.get_enemy(eid)
			_assert_true(not e_def.is_empty(), "%dF 怪物 ID 應存在：%s" % [floor_num, eid])
			var ec_arr: Array = e.get("cell", [0, 0])
			var e_cell := Vector2i(int(ec_arr[0]), int(ec_arr[1]))
			var e_path: Array[Vector2i] = IsoGridRef.find_path(start_cell, e_cell, gsz, walkable_fn)
			_assert_true(not e_path.is_empty(), "%dF 起點至怪物 %s 應連通" % [floor_num, eid])
			if boss_floors.has(floor_num) and eid == str(boss_floors[floor_num]):
				found_boss = true
		if boss_floors.has(floor_num):
			_assert_true(found_boss, "%dF 應配置指定 Boss：%s" % [floor_num, str(boss_floors[floor_num])])

		for p_var: Variant in f.get("pickups", []):
			var p_item: Dictionary = p_var
			if str(p_item.get("type", "")) == "chest":
				var rewards: Dictionary = p_item.get("rewards", {})
				for r_key: Variant in rewards.keys():
					_assert_true(not data_db.get_item(str(r_key)).is_empty(), "%dF 寶箱獎勵 ID 應存在：%s" % [floor_num, str(r_key)])
			else:
				var pid: String = str(p_item.get("item_id", ""))
				_assert_true(not data_db.get_item(pid).is_empty(), "%dF 拾取物 ID 應存在：%s" % [floor_num, pid])
			var pc_arr: Array = p_item.get("cell", [0, 0])
			var p_cell := Vector2i(int(pc_arr[0]), int(pc_arr[1]))
			var p_path: Array[Vector2i] = IsoGridRef.find_path(start_cell, p_cell, gsz, walkable_fn)
			_assert_true(not p_path.is_empty(), "%dF 起點至拾取物 (%d,%d) 應連通" % [floor_num, p_cell.x, p_cell.y])

		for d_var: Variant in f.get("doors", []):
			var d: Dictionary = d_var
			_assert_true(not data_db.get_item(str(d.get("key_id", ""))).is_empty(), "%dF 門鑰匙 ID 應存在" % floor_num)

	# 2. 隨機秘境不得生成任何 is_boss == true 怪物
	var gen := RealmGeneratorRef.new(data_db.realm_rules, data_db.enemies_by_id)
	for seed_val in [101, 202, 303, 404, 505]:
		var floor_data: Dictionary = gen.generate_floor(seed_val, 3, {"wood": 20, "water": 20, "fire": 20, "earth": 20})
		for re_var: Variant in floor_data.get("enemies", []):
			var re: Dictionary = re_var
			var def: Dictionary = data_db.get_enemy(str(re.get("enemy_id", "")))
			_assert_true(not bool(def.get("is_boss", false)), "秘境不應生成 Boss（seed=%d, id=%s）" % [seed_val, str(re.get("enemy_id", ""))])

	# 3. 符文插槽上限（common=1, rare=2）、屬性彙總與免費拆卸
	game_state.reset_new_game()
	var base_hero: Dictionary = game_state.build_player_combat_unit()
	var base_atk: int = int(base_hero["atk"])
	var base_hp: int = int(base_hero["max_hp"])

	game_state.add_rune("rune_fire_ember", 2)
	game_state.add_rune("rune_iron_edge", 1)
	_assert_true(game_state.socket_rune_into_equipped("weapon", "rune_fire_ember"), "common 武器第 1 槽應可鑲嵌")
	_assert_true(not game_state.socket_rune_into_equipped("weapon", "rune_iron_edge"), "common 武器上限 1 槽應拒絕第 2 顆")
	var with_rune: Dictionary = game_state.build_player_combat_unit()
	_assert_eq(int(with_rune["atk"]), base_atk + 6, "烈焰符文應提供 +6 攻擊")
	_assert_eq(int(game_state.player["runes"].get("rune_fire_ember", 0)), 1, "鑲嵌後背包應扣除 1 顆烈焰符文")

	# 切換成 rare 武器測試 2 插槽
	game_state.player["equipment"]["weapon"] = {
		"item_id": "element_blade",
		"name_zh": "稀有元素刃",
		"rarity": "rare",
		"affixes": []
	}
	_assert_true(game_state.socket_rune_into_equipped("weapon", "rune_fire_ember"), "rare 武器第 1 槽應可鑲嵌")
	_assert_true(game_state.socket_rune_into_equipped("weapon", "rune_iron_edge"), "rare 武器第 2 槽應可鑲嵌")
	var rare_hero: Dictionary = game_state.build_player_combat_unit()
	_assert_true(int(rare_hero["atk"]) > base_atk + 10, "雙符文攻擊應完整疊加")
	_assert_eq(game_state.unsocket_runes_from_equipped("weapon"), 2, "拆卸 rare 武器應退回 2 顆符文")
	_assert_eq(int(game_state.player["runes"].get("rune_fire_ember", 0)), 1, "拆卸後烈焰符文應退回")
	_assert_eq(int(game_state.player["runes"].get("rune_iron_edge", 0)), 1, "拆卸後鋒銳符文應退回")

	# 4. Boss 遺物去重、數值彙總與 CombatEngine 開戰觸發 / 燃燒暴擊連動
	_assert_true(game_state.unlock_relic("relic_emerald_bark"), "首次解鎖翡翠樹心應回傳 true")
	_assert_true(not game_state.unlock_relic("relic_emerald_bark"), "重複解鎖翡翠樹心應去重並回傳 false")
	_assert_true(game_state.unlock_relic("relic_abyss_pearl"), "應可解鎖深泉明珠")
	_assert_true(game_state.unlock_relic("relic_ember_heart"), "應可解鎖餘燼之心")
	game_state.player["mp"] = 10
	var relic_hero: Dictionary = game_state.build_player_combat_unit()
	_assert_eq(int(relic_hero["first_turn_shield"]), 25, "翡翠樹心應提供 first_turn_shield=25")
	_assert_eq(int(relic_hero["start_mp_bonus"]), 15, "深泉明珠應提供 start_mp_bonus=15")
	_assert_true(is_equal_approx(float(relic_hero["crit_vs_burn_bonus"]), 0.25), "餘燼之心應提供 crit_vs_burn_bonus=0.25")
	_assert_eq(int(relic_hero["max_hp"]), base_hp, "無 HP 詞綴遺物不應誤改 max_hp")

	var fixed_rng := RandomNumberGenerator.new()
	fixed_rng.seed = 42
	var engine := CombatEngineRef.new(
		data_db.elements_raw,
		data_db.statuses_by_id,
		data_db.combat_balance,
		data_db.skills_by_id,
		data_db.items_by_id,
		fixed_rng
	)
	var start_res: Dictionary = engine.apply_battle_start_relics(relic_hero)
	_assert_eq(int(start_res["shield_added"]), 25, "apply_battle_start_relics 應加 25 護盾")
	_assert_eq(int(relic_hero["shield"]), 25, "英雄開戰護盾應為 25")
	_assert_eq(int(relic_hero["mp"]), 25, "英雄 MP 應由 10 回覆至 25")

	# 測試燃燒目標暴擊加成確實生效（設 crit_vs_burn_bonus = 1.0 必暴擊）
	relic_hero["crit_vs_burn_bonus"] = 1.0
	relic_hero["crit_chance_bonus"] = 0.0
	var burning_target := {
		"name_zh": "燃燒標靶",
		"hp": 500,
		"max_hp": 500,
		"atk": 1,
		"def": 0,
		"element": "wood",
		"resistances": {},
		"statuses": {"burn": {"stacks": 1, "duration": 2, "source_atk": 10.0}},
		"shield": 0,
		"is_guarding": false
	}
	var hit_burn: Dictionary = engine.execute_action(relic_hero, burning_target, {"type": "attack"}, "tower")
	_assert_true(bool(hit_burn.get("damage", {}).get("is_crit", false)), "目標處於燃燒且有 crit_vs_burn_bonus 時應觸發暴擊")

	# 5. 舊存檔向下相容：缺少 runes 與 relics 時讀檔不應遺失或報錯
	var legacy_save: Dictionary = game_state.to_save_dict()
	(legacy_save["player"] as Dictionary).erase("runes")
	(legacy_save["player"] as Dictionary).erase("relics")
	game_state.from_save_dict(legacy_save)
	_assert_true(typeof(game_state.player.get("runes")) == TYPE_DICTIONARY, "舊存檔讀入後應補齊 runes Dictionary")
	_assert_true(typeof(game_state.player.get("relics")) == TYPE_ARRAY, "舊存檔讀入後應補齊 relics Array")

	# 6. 確認 Boss 定義的遺物／符文參照都存在
	for eid: String in data_db.enemies_by_id.keys():
		var ed: Dictionary = data_db.enemies_by_id[eid]
		if bool(ed.get("is_boss", false)):
			var br: String = str(ed.get("boss_relic_id", ""))
			var brn: String = str(ed.get("boss_rune_id", ""))
			_assert_true(not data_db.get_relic(br).is_empty(), "Boss %s 的遺物 ID 應存在：%s" % [eid, br])
			_assert_true(not data_db.get_rune(brn).is_empty(), "Boss %s 的符文 ID 應存在：%s" % [eid, brn])

	# 7. SpriteLibrary 載入全部已匯入的 29 張正式去背 PNG 驗證
	var sl = load("res://scripts/world/sprite_library.gd")
	var expected_sprites: Array = [
		["tile", "homeland_grass"], ["tile", "homeland_path"], ["tile", "tower_stone"],
		["prop", "wall_stone"], ["prop", "door_gold"], ["prop", "chest_closed"], ["prop", "stairs_up"],
		["hero", ""],
		["enemy", "enemy_treant_wood"], ["enemy", "enemy_slime_water"], ["enemy", "enemy_imp_fire"], ["enemy", "enemy_golem_earth"],
		["bldg", "forge"], ["bldg", "alchemy_lab"], ["bldg", "shop_stall"], ["bldg", "talent_monument"],
		["bldg", "env_spirit_tree"], ["bldg", "env_water_spring"], ["bldg", "env_fire_crystal"], ["bldg", "env_earth_pillar"],
		["icon", "hp"], ["icon", "mp"], ["icon", "gold"], ["icon", "wood_log"], ["icon", "stone_chunk"],
		["icon", "wood_shard"], ["icon", "water_shard"], ["icon", "fire_shard"], ["icon", "earth_shard"]
	]
	for pair: Array in expected_sprites:
		var tex: Texture2D = null
		match str(pair[0]):
			"tile": tex = sl.get_tile(str(pair[1]))
			"prop": tex = sl.get_tower_prop(str(pair[1]))
			"hero": tex = sl.get_hero()
			"enemy": tex = sl.get_enemy(str(pair[1]))
			"bldg": tex = sl.get_building(str(pair[1]))
			"icon": tex = sl.get_icon(str(pair[1]))
		_assert_true(tex != null, "SpriteLibrary 應成功載入 %s:%s" % [str(pair[0]), str(pair[1])])

	# 8. 主要功能建築上限 1 座與預置 4 座功能建築驗證
	game_state.reset_new_game()
	game_state.ensure_starter_homeland_buildings()
	_assert_eq(game_state.count_homeland_building("forge"), 1, "預置後鐵匠鋪應為 1 座")
	_assert_eq(game_state.count_homeland_building("alchemy_lab"), 1, "預置後煉金屋應為 1 座")
	_assert_eq(game_state.count_homeland_building("shop_stall"), 1, "預置後商店應為 1 座")
	_assert_eq(game_state.count_homeland_building("talent_monument"), 1, "預置後天賦石碑應為 1 座")
	_assert_eq(game_state.get_homeland_place_block_reason("forge", Vector2i(0, 0)), "limit_reached", "鐵匠鋪達上限時應回傳 limit_reached")
	_assert_true(not game_state.can_place_homeland_object("forge", Vector2i(0, 0)), "鐵匠鋪上限 1 座時不得再蓋第 2 座")
	_assert_true(game_state.remove_homeland_object_at(Vector2i(4, 5)), "應可免費收回鐵匠鋪")
	_assert_true(game_state.can_place_homeland_object("forge", Vector2i(0, 0)), "收回後應允許重新放置鐵匠鋪")
	_assert_true(game_state.can_place_homeland_object("env_fire_crystal", Vector2i(0, 0)), "環境設施不受主要建築上限 1 座限制")

	# 9. 地表道路層（模擬市民鋪路／拆路，不佔建築格）
	_assert_true(game_state.set_road(Vector2i(1, 1), true), "應可於空地鋪設石板道路")
	_assert_true(game_state.has_road(Vector2i(1, 1)), "鋪設後 has_road 應為 true")
	_assert_true(game_state.can_place_homeland_object("env_fire_crystal", Vector2i(1, 1)), "道路層不得阻擋放置建築或環境設施")
	_assert_true(game_state.set_road(Vector2i(1, 1), false), "應可免費移除石板道路")
	_assert_true(not game_state.has_road(Vector2i(1, 1)), "移除後 has_road 應為 false")

	# 10. 市民房屋與居民系統（初始 3 位＋主塔闖關招募）
	_assert_eq(data_db.get_all_residents().size(), 8, "居民名冊應共 8 位（初始 3＋主塔招募 5）")
	_assert_eq((game_state.player["residents"] as Array).size(), 3, "開局初始居民應為 3 位")
	_assert_eq(game_state.count_homeland_building("citizen_house"), 1, "預置家園應含 1 座市民房屋")
	_assert_eq(game_state.get_housing_capacity(), 6, "基礎床位 3 + 1 座市民房屋 3 應為 6")
	var j3: Array[Dictionary] = game_state.check_and_unlock_residents(3)
	_assert_eq(j3.size(), 1, "到達 3F 應新招募 1 位居民（小艾）")
	_assert_eq((game_state.player["residents"] as Array).size(), 4, "招募後總居民應為 4 位")
	var j3_dup: Array[Dictionary] = game_state.check_and_unlock_residents(3)
	_assert_eq(j3_dup.size(), 0, "重複檢查 3F 不應重複招募")
	var j20: Array[Dictionary] = game_state.check_and_unlock_residents(20)
	_assert_eq(j20.size(), 4, "直達 20F 應招募剩餘 4 位（5/10/15/20F）")
	_assert_eq((game_state.player["residents"] as Array).size(), 8, "全部解鎖後應有 8 位居民")

	# 11. 鐵匠鋪卸下裝備（非戰鬥允許／戰鬥禁用）與原子換層防瞬移
	game_state.is_in_combat = true
	_assert_true(not game_state.unequip_to_inventory("weapon"), "戰鬥中應禁止換下裝備")
	game_state.is_in_combat = false
	var inv_before: int = (game_state.player["inventory_equipment"] as Array).size()
	_assert_true(game_state.unequip_to_inventory("weapon"), "非戰鬥狀態應可換下武器放回背包")
	_assert_true(game_state.player["equipment"]["weapon"] == null, "換下後武器槽應為空")
	_assert_eq((game_state.player["inventory_equipment"] as Array).size(), inv_before + 1, "換下後背包應多 1 件裝備")

	game_state.set_tower_floor(2, [1, 7])
	_assert_eq(int(game_state.tower["current_floor"]), 2, "原子換層後樓層應為 2")
	_assert_eq(game_state.tower["player_cell"], [1, 7], "原子換層後座標應同步更新為 [1, 7]")

	# 舊存檔向下相容：缺少 roads 與 residents
	var old_s: Dictionary = game_state.to_save_dict()
	(old_s["homeland"] as Dictionary).erase("roads")
	(old_s["player"] as Dictionary).erase("residents")
	game_state.from_save_dict(old_s)
	_assert_true(typeof(game_state.homeland.get("roads")) == TYPE_ARRAY, "舊存檔讀入後應補齊 roads Array")
	_assert_eq((game_state.player["residents"] as Array).size(), 3, "舊存檔讀入後應補齊初始 3 位居民")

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
		print("PASS: V1 expansion headless tests passed (%d checks)." % checks_passed)
		quit(0)
	else:
		for f: String in failures:
			printerr(f)
		printerr("FAILED: %d/%d checks failed." % [failures.size(), checks_passed + failures.size()])
		quit(1)
