extends SceneTree
## Milestone 0 無頭驗證腳本：驗證 DataDB、GameState、SaveManager、SceneRouter 與所有場景載入。

const TEST_SAVE_PATH := "user://test_milestone0_slot.json"

var failures: Array[String] = []
var checks_passed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	var data_db: Node = root.get_node_or_null("DataDB")
	var game_state: Node = root.get_node_or_null("GameState")
	var save_manager: Node = root.get_node_or_null("SaveManager")
	var scene_router: Node = root.get_node_or_null("SceneRouter")

	_assert_true(data_db != null, "Autoload DataDB 應已註冊")
	_assert_true(game_state != null, "Autoload GameState 應已註冊")
	_assert_true(save_manager != null, "Autoload SaveManager 應已註冊")
	_assert_true(scene_router != null, "Autoload SceneRouter 應已註冊")
	if not failures.is_empty():
		_finish()
		return

	# 1. DataDB JSON 載入驗證
	_assert_true(data_db.is_loaded, "DataDB 應成功載入全部 7 份 JSON")
	_assert_eq(data_db.elements_by_id.size(), 5, "元素數量應為 5（木水火土＋物理）")
	_assert_eq(data_db.statuses_by_id.size(), 7, "異常狀態數量應為 7")
	_assert_true(data_db.items_by_id.size() >= 12, "道具數量應至少為 12（目前 %d）" % data_db.items_by_id.size())
	_assert_true(data_db.enemies_by_id.size() >= 4, "怪物數量應至少為 4（目前 %d）" % data_db.enemies_by_id.size())
	_assert_true(data_db.buildings_by_id.size() >= 8, "建築數量應至少為 8（目前 %d）" % data_db.buildings_by_id.size())

	# 2. 家園環境權重計算驗證
	game_state.reset_new_game()
	game_state.place_homeland_object("env_fire_crystal", Vector2i(2, 3))
	game_state.place_homeland_object("env_fire_crystal", Vector2i(3, 3))
	game_state.place_homeland_object("env_water_spring", Vector2i(4, 3))
	var weights: Dictionary = game_state.homeland["computed_env_weights"]
	_assert_eq(int(weights.get("fire", -1)), 20, "放置 2 個火水晶後火權重應為 20")
	_assert_eq(int(weights.get("water", -1)), 10, "放置 1 個冰泉後水權重應為 10")
	_assert_eq(int(weights.get("wood", -1)), 0, "未放置木設施時木權重應為 0")
	_assert_true(game_state.remove_last_building_of_type("env_fire_crystal"), "應能免費收回火水晶")
	_assert_eq(int(game_state.homeland["computed_env_weights"].get("fire", -1)), 10, "收回後火權重應降為 10")

	# 3. 主塔切換規則與死亡退回主題首層驗證
	game_state.active_scene = "tower"
	game_state.is_in_combat = false
	game_state.set_tower_floor(8)
	_assert_eq(int(game_state.tower["theme_start_floor"]), 6, "8F 主題首層應為 6F（地泉之層）")
	_assert_true(game_state.can_switch_to_home(), "主塔非戰鬥狀態應允許回家園")
	game_state.is_in_combat = true
	_assert_true(not game_state.can_switch_to_home(), "主塔戰鬥中應禁止回家園（無撤退）")
	var respawn_floor: int = game_state.handle_tower_death()
	_assert_eq(respawn_floor, 6, "8F 死亡應退回 6F")
	_assert_eq(int(game_state.tower["current_floor"]), 6, "死亡後目前樓層應為 6F")
	_assert_true(not game_state.is_in_combat, "死亡後應解除戰鬥狀態")

	# 4. 隨機秘境禁止中途回家與 100% / 70% / 20% 結算驗證
	game_state.active_scene = "realm"
	game_state.start_realm_run(12345)
	_assert_true(not game_state.can_switch_to_home(), "秘境進行中應禁止中途暫存回家園")
	_assert_eq(int(game_state.realm["env_snapshot"].get("fire", -1)), 10, "秘境應鎖定進入時的家園火權重快照")
	game_state.place_homeland_object("env_fire_crystal", Vector2i(9, 9))
	_assert_eq(int(game_state.realm["env_snapshot"].get("fire", -1)), 10, "既有秘境環境快照不應被後續修改影響")

	# 4a. 通關 100% / 100%
	var base_fire: int = int(game_state.player["materials"]["fire_shard"])
	var base_equip: int = (game_state.player["inventory_equipment"] as Array).size()
	game_state.add_realm_pending_material("fire_shard", 10)
	game_state.add_realm_pending_equipment({"item_id": "starter_sword", "name_zh": "測試劍", "rarity": "magic", "affixes": []})
	var clear_res: Dictionary = game_state.settle_realm_exit("clear")
	_assert_eq(int(game_state.player["materials"]["fire_shard"]), base_fire + 10, "通關應保留 100% 材料")
	_assert_eq((game_state.player["inventory_equipment"] as Array).size(), base_equip + 1, "通關應保留 100% 新裝備")
	_assert_eq(int(clear_res["lost_equipment_count"]), 0, "通關不應遺失裝備")

	# 4b. 主動撤退 70% / 100%
	game_state.start_realm_run(12346)
	base_fire = int(game_state.player["materials"]["fire_shard"])
	base_equip = (game_state.player["inventory_equipment"] as Array).size()
	game_state.add_realm_pending_material("fire_shard", 10)
	game_state.add_realm_pending_equipment({"item_id": "starter_sword", "name_zh": "撤退劍", "rarity": "rare", "affixes": []})
	game_state.settle_realm_exit("retreat")
	_assert_eq(int(game_state.player["materials"]["fire_shard"]), base_fire + 7, "主動撤退應保留 70% 材料")
	_assert_eq((game_state.player["inventory_equipment"] as Array).size(), base_equip + 1, "主動撤退應保留 100% 新裝備")

	# 4c. 死亡 20% / 0%（既有穿進場裝備保留）
	game_state.start_realm_run(12347)
	base_fire = int(game_state.player["materials"]["fire_shard"])
	base_equip = (game_state.player["inventory_equipment"] as Array).size()
	game_state.add_realm_pending_material("fire_shard", 10)
	game_state.add_realm_pending_equipment({"item_id": "starter_sword", "name_zh": "遺失劍", "rarity": "rare", "affixes": []})
	var death_res: Dictionary = game_state.settle_realm_exit("death")
	_assert_eq(int(game_state.player["materials"]["fire_shard"]), base_fire + 2, "秘境死亡應僅保留 20% 材料")
	_assert_eq((game_state.player["inventory_equipment"] as Array).size(), base_equip, "秘境死亡應失去本次新裝備")
	_assert_eq(int(death_res["lost_equipment_count"]), 1, "秘境死亡應回報遺失 1 件新裝備")
	_assert_true(game_state.player["equipment"]["weapon"] != null, "既有穿進場的武器應受保護保留")

	# 5. SaveManager 原子存檔／讀檔驗證
	game_state.set_tower_floor(12)
	game_state.active_scene = "tower"
	_assert_true(save_manager.save_game(TEST_SAVE_PATH), "原子存檔應成功")
	game_state.reset_new_game()
	_assert_eq(int(game_state.tower["current_floor"]), 1, "重置後樓層應回到 1F")
	_assert_true(save_manager.load_game(TEST_SAVE_PATH), "讀檔應成功")
	_assert_eq(int(game_state.tower["current_floor"]), 12, "讀檔後樓層應恢復為 12F")
	_assert_eq(game_state.active_scene, "tower", "讀檔後場景應恢復為 tower")
	save_manager.delete_save(TEST_SAVE_PATH)

	# 6. 所有 Milestone 0 場景載入驗證
	for scene_path: String in [
		"res://scenes/main/main.tscn",
		"res://scenes/homeland/homeland.tscn",
		"res://scenes/tower/tower.tscn",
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
		print("PASS: Milestone 0 headless tests passed (%d checks)." % checks_passed)
		quit(0)
	else:
		for f: String in failures:
			printerr(f)
		printerr("FAILED: %d/%d checks failed." % [failures.size(), checks_passed + failures.size()])
		quit(1)
