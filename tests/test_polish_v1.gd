extends SceneTree
## v0.5.0 體驗打磨驗證測試：等級成長、技能槽配置、裝備出售與稀有度、大藥水、滾動備份復原、音效與圖示。

var failures: Array[String] = []
var checks_passed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	var data_db: Node = root.get_node_or_null("DataDB")
	var game_state: Node = root.get_node_or_null("GameState")
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var audio_mgr: Node = root.get_node_or_null("AudioManager")

	_assert_true(data_db != null and data_db.is_loaded, "DataDB 應成功載入全部資料")
	_assert_true(game_state != null and save_mgr != null and audio_mgr != null, "核心 Autoload（含 AudioManager）應已註冊")

	# 1. 大型藥水與稀有度輔助函式
	var hp_l: Dictionary = data_db.get_item("hp_potion_large")
	var mp_l: Dictionary = data_db.get_item("mp_potion_large")
	_assert_true(not hp_l.is_empty() and int(hp_l.get("effects", {}).get("restore_hp", 0)) >= 120, "應存在大型生命藥水且回復 >= 120")
	_assert_true(not mp_l.is_empty() and int(mp_l.get("effects", {}).get("restore_mp", 0)) >= 60, "應存在大型魔力藥水且回復 >= 60")
	_assert_eq(str(data_db.get_rarity_display_name("rare")), "稀有", "rare 應對應中文『稀有』")
	_assert_eq(str(data_db.get_rarity_display_name("unique")), "傳說", "unique 應對應中文『傳說』")
	_assert_true(data_db.get_rarity_color("magic") != data_db.get_rarity_color("common"), "不同稀有度色彩應區隔")
	var sample_eq := {"item_id": "element_blade", "rarity": "rare", "affixes": [{"stat": "atk", "value": 4}, {"stat": "def", "value": 2}]}
	_assert_eq(int(data_db.get_equipment_sell_value(sample_eq)), 65 + 12, "稀有裝備（2 詞綴）售價應為 65 + 12 = 77")

	# 2. 角色經驗與多級升級成長
	game_state.reset_new_game()
	var lv1_hp: int = int(game_state.player["max_hp"])
	var lv1_mp: int = int(game_state.player["max_mp"])
	var lv1_atk: int = int(game_state.player["stats"]["atk"])
	var lv1_def: int = int(game_state.player["stats"]["def"])
	var lv1_spd: int = int(game_state.player["stats"]["speed"])
	_assert_eq(int(game_state.get_exp_to_next_level(1)), 40, "Lv.1 升 Lv.2 所需經驗應為 40")
	_assert_eq(int(game_state.get_exp_to_next_level(2)), 70, "Lv.2 升 Lv.3 所需經驗應為 70")
	# 扣血後給 120 EXP（應連升 2 級：40 + 70 = 110，剩 10，並滿血滿魔）
	game_state.player["hp"] = 10
	game_state.player["mp"] = 2
	var lv_res: Dictionary = game_state.add_exp(120)
	_assert_true(bool(lv_res.get("leveled_up", false)), "給予 120 EXP 應觸發升級")
	_assert_eq(int(lv_res.get("levels_gained", 0)), 2, "給予 120 EXP 應連升 2 級")
	_assert_eq(int(game_state.player["level"]), 3, "升級後應為 Lv.3")
	_assert_eq(int(game_state.player["exp"]), 10, "升級後剩餘 EXP 應為 10")
	_assert_eq(int(game_state.player["max_hp"]), lv1_hp + 32, "連升 2 級 max_hp 應 +32")
	_assert_eq(int(game_state.player["max_mp"]), lv1_mp + 12, "連升 2 級 max_mp 應 +12")
	_assert_eq(int(game_state.player["stats"]["atk"]), lv1_atk + 6, "連升 2 級 atk 應 +6")
	_assert_eq(int(game_state.player["stats"]["def"]), lv1_def + 4, "連升 2 級 def 應 +4")
	_assert_eq(int(game_state.player["stats"]["speed"]), lv1_spd + 1, "Lv.2 達偶數級應額外 +1 speed")
	var unit_after: Dictionary = game_state.build_player_combat_unit()
	_assert_eq(int(game_state.player["hp"]), int(unit_after["max_hp"]), "升級後 HP 應全回復至裝備後上限")
	_assert_eq(int(game_state.player["mp"]), int(unit_after["max_mp"]), "升級後 MP 應全回復至裝備後上限")

	# 3. 4 格戰鬥技能槽自由替換與對調（含 crushing_blow）
	game_state.reset_new_game()
	_assert_true(data_db.get_all_skills().size() >= 5, "技能庫應至少包含 5 個技能（含碎甲重擊）")
	_assert_true(game_state.set_active_skill_slot(0, "crushing_blow"), "應可將 crushing_blow 裝入槽位 1")
	_assert_eq(str(game_state.player["unlocked_skills"][0]), "crushing_blow", "槽位 1 應更新為 crushing_blow")
	var prev_slot1: String = str(game_state.player["unlocked_skills"][1])
	_assert_true(game_state.set_active_skill_slot(0, prev_slot1), "裝入已存在技能應與槽位 2 對調")
	_assert_eq(str(game_state.player["unlocked_skills"][0]), prev_slot1, "槽位 1 應對調為原槽位 2 技能")
	_assert_eq(str(game_state.player["unlocked_skills"][1]), "crushing_blow", "槽位 2 應對調為 crushing_blow")
	game_state.is_in_combat = true
	_assert_true(not game_state.set_active_skill_slot(0, "ember_slash"), "戰鬥中禁止切換技能槽")
	game_state.is_in_combat = false

	# 4. 出售背包裝備與戰鬥鎖定
	game_state.reset_new_game()
	var gold_before: int = int(game_state.player["materials"]["gold"])
	game_state.player["inventory_equipment"] = [sample_eq.duplicate(true)]
	game_state.is_in_combat = true
	_assert_eq(int(game_state.sell_inventory_equipment(0)), 0, "戰鬥中禁止出售裝備")
	game_state.is_in_combat = false
	var sold_gold: int = int(game_state.sell_inventory_equipment(0))
	_assert_eq(sold_gold, 77, "非戰鬥出售稀有 2 詞綴裝備應得 77 金幣")
	_assert_eq(int(game_state.player["materials"]["gold"]), gold_before + 77, "金幣應正確累加")
	_assert_eq((game_state.player["inventory_equipment"] as Array).size(), 0, "售出後背包應移除該裝備")

	# 5. SaveManager 滾動備份與主存檔損毀自動復原
	var tmp_save := "user://test_polish_backup.json"
	save_mgr.delete_save(tmp_save)
	game_state.reset_new_game()
	game_state.player["materials"]["gold"] = 321
	_assert_true(save_mgr.save_game(tmp_save), "第 1 次存檔應成功")
	game_state.player["materials"]["gold"] = 999
	_assert_true(save_mgr.save_game(tmp_save), "第 2 次存檔應建立 .bak 備份")
	_assert_true(save_mgr.has_backup(tmp_save), "第 2 次覆蓋後應存在 .bak 滾動備份檔")
	# 故意毀損主存檔
	var corrupt := FileAccess.open(tmp_save, FileAccess.WRITE)
	corrupt.store_string("{corrupted_json!!")
	corrupt.close()
	game_state.reset_new_game()
	_assert_true(save_mgr.load_game(tmp_save), "主存檔損毀時應自動從 .bak 備份還原")
	_assert_true(bool(save_mgr.used_backup_recovery), "used_backup_recovery 旗標應為 true")
	_assert_eq(int(game_state.player["materials"]["gold"]), 321, "備份檔應正確恢復第 1 次存檔的 321 金幣")
	save_mgr.delete_save(tmp_save)

	# 6. AudioManager 無頭安全播放與靜音切換
	var prev_sfx: bool = bool(audio_mgr.is_sfx_enabled())
	audio_mgr.set_sfx_enabled(false)
	_assert_true(not bool(audio_mgr.is_sfx_enabled()), "音效應可切換為靜音")
	audio_mgr.play("hit")
	audio_mgr.set_sfx_enabled(true)
	audio_mgr.play("level_up")
	audio_mgr.set_sfx_enabled(prev_sfx)
	checks_passed += 1

	# 7. UI 腳本與 App Icon 載入驗證（runtime load 避免無頭靜態依賴卡死）
	for script_path: String in [
		"res://scripts/ui/ui_theme_helper.gd",
		"res://scripts/ui/homeland_modals.gd",
		"res://scripts/ui/combat_screen.gd",
		"res://scripts/ui/tower_placeholder.gd",
		"res://scripts/ui/realm_placeholder.gd",
		"res://scripts/ui/homeland_placeholder.gd",
		"res://scripts/world/homeland_canvas.gd",
		"res://scripts/world/tower_canvas.gd",
		"res://scripts/world/realm_canvas.gd"
	]:
		var scr: Script = load(script_path)
		_assert_true(scr != null, "腳本應可正確載入解析：%s" % script_path)

	var icon_tex: Texture2D = load("res://assets/icons/app_icon.png")
	_assert_true(icon_tex != null, "自製應用程式圖示 app_icon.png 應可成功匯入與載入")

	# 8. v0.6.0 怪物／裝備／傳說／技能／圖示與裝備專屬技能驗證
	_assert_eq(data_db.enemies_by_id.size(), 16, "怪物總數應為 16 種")
	for eid_k: Variant in data_db.enemies_by_id.keys():
		var e_def: Dictionary = data_db.enemies_by_id[eid_k]
		var hint: String = str(e_def.get("sprite_hint", ""))
		var e_tex: Texture2D = load("res://assets/characters/%s.png" % hint)
		_assert_true(e_tex != null, "怪物 %s 的立繪 %s.png 應可載入" % [str(eid_k), hint])

	_assert_eq((data_db.affixes_data.get("equipment_bases", []) as Array).size(), 11, "裝備底材應為 11 件")
	_assert_eq((data_db.affixes_data.get("uniques", []) as Array).size(), 6, "傳說裝備應為 6 件")
	_assert_eq((data_db.affixes_data.get("affixes", []) as Array).size(), 14, "裝備詞綴池應為 14 種")
	_assert_eq(data_db.skills_by_id.size(), 9, "技能總數應為 9 招（5 基礎＋4 裝備專屬）")

	for eq_icon_name: String in [
		"icon_eq_flame_greatsword", "icon_eq_frost_spear", "icon_eq_sylvan_robe",
		"icon_eq_obsidian_plate", "icon_eq_emerald_pendant", "icon_eq_ruby_signet"
	]:
		var eq_tex: Texture2D = load("res://assets/icons/%s.png" % eq_icon_name)
		_assert_true(eq_tex != null, "裝備圖示 %s.png 應可載入" % eq_icon_name)

	# 裝備專屬技能解鎖與戰鬥技能列測試
	game_state.reset_new_game()
	_assert_true(not game_state.is_skill_unlocked("solar_burst"), "未穿戴熾焰大劍時不應解鎖烈陽爆裂")
	game_state.player["equipment"]["weapon"] = {"item_id": "flame_greatsword", "name_zh": "熾焰大劍", "rarity": "rare", "affixes": []}
	game_state.player["equipment"]["armor"] = {"item_id": "sylvan_robe", "name_zh": "森語法袍", "rarity": "rare", "affixes": []}
	_assert_true(game_state.is_skill_unlocked("solar_burst"), "穿戴熾焰大劍應解鎖烈陽爆裂")
	_assert_true(game_state.is_skill_unlocked("emerald_bloom"), "穿戴森語法袍應解鎖翡翠生機")
	var bar: Array[String] = game_state.get_combat_skill_bar()
	_assert_true(bar.has("solar_burst") and bar.has("emerald_bloom"), "戰鬥技能列應自動納入穿戴裝備賦予的專屬技能")

	# CombatEngine 狀態追擊增傷 (solar_burst) 與治療護盾技 (emerald_bloom) 測試
	var CombatEngineRef: GDScript = load("res://scripts/core/combat_engine.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var eng: RefCounted = CombatEngineRef.new(data_db.elements_raw, data_db.statuses_by_id, data_db.combat_balance, data_db.skills_by_id, data_db.items_by_id, rng)
	var hero_t: Dictionary = {"hp": 60, "max_hp": 120, "mp": 60, "max_mp": 60, "atk": 30, "def": 6, "speed": 12, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var bloom_res: Dictionary = eng.execute_action(hero_t, {}, {"type": "skill", "skill_id": "emerald_bloom"}, "tower")
	_assert_true(bool(bloom_res.get("ok", false)), "翡翠生機應可成功施放")
	_assert_eq(int(bloom_res.get("restored_hp", 0)), 48, "翡翠生機應回復 48 HP")
	_assert_eq(int(hero_t["shield"]), 18, "翡翠生機應賦予 18 護盾")

	var burning_enemy: Dictionary = {"hp": 200, "max_hp": 200, "atk": 10, "def": 5, "element": "wood", "resistances": {}, "statuses": {"burn": {"stacks": 1, "duration": 2, "tick_damage": 5}}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var solar_res: Dictionary = eng.execute_action(hero_t, burning_enemy, {"type": "skill", "skill_id": "solar_burst"}, "tower")
	_assert_true(bool(solar_res.get("ok", false)), "烈陽爆裂應可成功施放")
	_assert_eq(str(solar_res.get("bonus_vs_status_triggered", "")), "burn", "烈陽爆裂對燃燒敵人應觸發 burn 狀態追擊")

	var vfx_scr: Script = load("res://scripts/ui/combat_vfx.gd")
	_assert_true(vfx_scr != null, "CombatVFX 腳本應可正確載入")

	if failures.is_empty():
		print("POLISH_V1_TESTS_PASS: %d checks passed." % checks_passed)
		quit(0)
	else:
		for f: String in failures:
			printerr("FAIL: " + f)
		quit(1)


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		checks_passed += 1
	else:
		failures.append(msg)


func _assert_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual == expected:
		checks_passed += 1
	else:
		failures.append("%s (actual=%s, expected=%s)" % [msg, str(actual), str(expected)])
