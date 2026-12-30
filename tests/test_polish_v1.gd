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
	_assert_eq(int(game_state.get_exp_to_next_level(1)), 45, "Lv.1 升 Lv.2 所需經驗應為 45")
	_assert_eq(int(game_state.get_exp_to_next_level(2)), 80, "Lv.2 升 Lv.3 所需經驗應為 80")
	# 扣血後給 135 EXP（應連升 2 級：45 + 80 = 125，剩 10，並滿血滿魔）
	game_state.player["hp"] = 10
	game_state.player["mp"] = 2
	var lv_res: Dictionary = game_state.add_exp(135)
	_assert_true(bool(lv_res.get("leveled_up", false)), "給予 135 EXP 應觸發升級")
	_assert_eq(int(lv_res.get("levels_gained", 0)), 2, "給予 135 EXP 應連升 2 級")
	_assert_eq(int(game_state.player["level"]), 3, "升級後應為 Lv.3")
	_assert_eq(int(game_state.player["exp"]), 10, "升級後剩餘 EXP 應為 10")
	_assert_eq(int(game_state.player["max_hp"]), lv1_hp + 22, "連升 2 級 max_hp 應 +22")
	_assert_eq(int(game_state.player["max_mp"]), lv1_mp + 8, "連升 2 級 max_mp 應 +8")
	_assert_eq(int(game_state.player["stats"]["atk"]), lv1_atk + 4, "連升 2 級 atk 應 +4")
	_assert_eq(int(game_state.player["stats"]["def"]), lv1_def + 2, "連升 2 級 def 應 +2")
	_assert_eq(int(game_state.player["stats"]["speed"]), lv1_spd + 1, "Lv.3 達 3 倍數級應額外 +1 speed")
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

	_assert_eq((data_db.affixes_data.get("equipment_bases", []) as Array).size(), 16, "裝備底材應為 16 件（含 5 種自由元素武器）")
	_assert_eq((data_db.affixes_data.get("uniques", []) as Array).size(), 10, "傳說裝備應為 10 件")
	_assert_eq((data_db.affixes_data.get("affixes", []) as Array).size(), 24, "裝備詞綴池應為 24 種（含跨界連擊／荊棘／暴擊護盾／狀態增傷／防禦護盾）")
	_assert_eq(data_db.skills_by_id.size(), 14, "技能總數應為 14 招（5 基礎＋9 裝備專屬）")

	for eq_icon_name: String in [
		"icon_eq_flame_greatsword", "icon_eq_frost_spear", "icon_eq_sylvan_robe",
		"icon_eq_obsidian_plate", "icon_eq_emerald_pendant", "icon_eq_ruby_signet"
	]:
		var eq_tex: Texture2D = load("res://assets/icons/%s.png" % eq_icon_name)
		_assert_true(eq_tex != null, "裝備圖示 %s.png 應可載入" % eq_icon_name)

	# 裝備專屬技能解鎖與嚴格 4 主動技能槽測試（v0.8.0）
	game_state.reset_new_game()
	_assert_true(not game_state.is_skill_unlocked("solar_burst"), "未穿戴熾焰大劍時不應解鎖烈陽爆裂")
	game_state.player["equipment"]["weapon"] = {"item_id": "flame_greatsword", "name_zh": "熾焰大劍", "rarity": "rare", "affixes": []}
	game_state.player["equipment"]["armor"] = {"item_id": "sylvan_robe", "name_zh": "森語法袍", "rarity": "rare", "affixes": []}
	_assert_true(game_state.is_skill_unlocked("solar_burst"), "穿戴熾焰大劍應解鎖烈陽爆裂")
	_assert_true(game_state.is_skill_unlocked("emerald_bloom"), "穿戴森語法袍應解鎖翡翠生機")
	var bar_default: Array[String] = game_state.get_combat_skill_bar()
	_assert_eq(bar_default.size(), 4, "戰鬥主動技能列必須嚴格上限 4 招")
	_assert_true(game_state.set_active_skill_slot(0, "solar_burst"), "穿戴熾焰大劍後應可手動將烈陽爆裂排入槽 1")
	_assert_true(game_state.set_active_skill_slot(1, "emerald_bloom"), "穿戴森語法袍後應可手動將翡翠生機排入槽 2")
	var bar_custom: Array[String] = game_state.get_combat_skill_bar()
	_assert_eq(bar_custom.size(), 4, "選入裝備技能後戰鬥技能列仍須嚴格上限 4 招")
	_assert_true(bar_custom.has("solar_burst") and bar_custom.has("emerald_bloom"), "手動配置後的技能列應包含烈陽爆裂與翡翠生機")
	_assert_true(game_state.unequip_to_inventory("weapon"), "非戰鬥應可卸下武器")
	_assert_true(not game_state.get_combat_skill_bar().has("solar_burst"), "卸下熾焰大劍後應自動清出已失效的烈陽爆裂")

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

	# 9. v0.7.0 / v0.8.0 多層秘境、地形主題輪替、藍光菁英／小黃王、掉落倍率與 IsoDPad
	var dpad_scr: Script = load("res://scripts/ui/iso_dpad.gd")
	_assert_true(dpad_scr != null, "IsoDPad 虛擬方向鍵腳本應可正確載入")
	_assert_true(int(data_db.realm_rules.get("schema_version", 0)) >= 3, "realm_rules.json schema_version 應 >= 3")
	_assert_eq((data_db.realm_rules.get("biomes", []) as Array).size(), 5, "應定義 5 個秘境地形主題")
	_assert_eq((data_db.realm_rules.get("floor_affixes", []) as Array).size(), 5, "應定義 5 個秘境環境詞綴")

	var RealmGenRef: GDScript = load("res://scripts/core/realm_generator.gd")
	var IsoGridRef: GDScript = load("res://scripts/world/iso_grid.gd")
	var DropResRef: GDScript = load("res://scripts/core/drop_resolver.gd")
	var rgen: RefCounted = RealmGenRef.new(data_db.realm_rules, data_db.enemies_by_id, data_db.combat_balance)
	var env_snap := {"wood": 2, "water": 1, "fire": 3, "earth": 0}
	var prev_biome_id: String = ""
	var f1_avg_hp: float = 0.0
	var f5_avg_hp: float = 0.0
	for fl in range(1, 6):
		var fst: Dictionary = rgen.generate_floor(20261221, fl, env_snap)
		var biome_d: Dictionary = fst.get("biome", {})
		var bid: String = str(biome_d.get("id", ""))
		_assert_true(not bid.is_empty(), "第 %d 層應有合法地形主題 ID" % fl)
		_assert_true(fst.has("layout_style") and fst.has("floor_affix"), "第 %d 層應回傳 layout_style 與 floor_affix" % fl)
		if fl > 1:
			_assert_true(bid != prev_biome_id, "第 %d 層地形主題 (%s) 不應與前一層重複 (%s)" % [fl, bid, prev_biome_id])
		prev_biome_id = bid
		_assert_true(fst.has("elite_count") and fst.has("gold_boss_count"), "第 %d 層應回傳 elite_count 與 gold_boss_count" % fl)
		if fl >= 2:
			_assert_true(int(fst.get("gold_boss_count", 0)) >= 1, "第 %d 層（2F+）應必出至少 1 隻金色小黃王" % fl)
			_assert_true(not (fst.get("floor_affix", {}) as Dictionary).is_empty(), "第 %d 層（2F+）應必有環境詞綴" % fl)
		var gs_arr: Array = fst.get("grid_size", [11, 11])
		var st_arr: Array = fst.get("start_cell", [1, 5])
		var ex_arr: Array = fst.get("exit_cell", [9, 5])
		var tiles_d: Dictionary = fst.get("tiles", {})
		var path_check: Array[Vector2i] = IsoGridRef.find_path(
			Vector2i(int(st_arr[0]), int(st_arr[1])),
			Vector2i(int(ex_arr[0]), int(ex_arr[1])),
			Vector2i(int(gs_arr[0]), int(gs_arr[1])),
			func(p: Vector2i) -> bool: return str(tiles_d.get("%d,%d" % [p.x, p.y], "wall")) == "floor"
		)
		_assert_true(not path_check.is_empty(), "第 %d 層起點到傳送門必須連通（僅限 floor 通行）" % fl)
		var e_list: Array = fst.get("enemies", [])
		var hp_sum: float = 0.0
		for e_v: Variant in e_list:
			var ed: Dictionary = e_v
			var ec_arr: Array = ed.get("cell", [0, 0])
			_assert_eq(str(tiles_d.get("%d,%d" % [int(ec_arr[0]), int(ec_arr[1])], "wall")), "floor", "第 %d 層怪物必須生成在可通行 floor 上" % fl)
			hp_sum += float(ed.get("max_hp", 0))
			if str(ed.get("rarity_tier", "")) == "gold_boss":
				_assert_eq(float(ed.get("equip_chance", 0.0)), 1.0, "小黃王應 100%% 必掉裝備")
				_assert_eq(str(ed.get("min_rarity", "")), "rare", "小黃王應保底 rare 稀有以上")
		if fl == 1 and not e_list.is_empty():
			f1_avg_hp = hp_sum / float(e_list.size())
		elif fl == 5 and not e_list.is_empty():
			f5_avg_hp = hp_sum / float(e_list.size())
	_assert_true(f5_avg_hp > f1_avg_hp, "秘境 5F 平均怪物 HP (%.1f) 應高於 1F (%.1f)" % [f5_avg_hp, f1_avg_hp])

	# DropResolver 倍率縮放且嚴格遵守 Q4 逆向排除自身屬性（火怪絕不掉火碎片）
	var dr: RefCounted = DropResRef.new(data_db.realm_rules)
	var sample_edef: Dictionary = data_db.enemies_by_id[data_db.enemies_by_id.keys()[0]]
	var dr_rng := RandomNumberGenerator.new()
	dr_rng.seed = 999
	var fire_shard_seen: bool = false
	var scaled_total_drops: int = 0
	for _k in range(40):
		var d_out: Dictionary = dr.resolve_realm_enemy_drops(sample_edef, "fire", dr_rng, 2.5)
		if d_out.has("fire_shard"):
			fire_shard_seen = true
		for dk: Variant in d_out.keys():
			scaled_total_drops += int(d_out[dk])
	_assert_true(not fire_shard_seen, "掉落倍率 2.5× 下火屬性強化怪仍絕不可掉落 fire_shard")
	_assert_true(scaled_total_drops > 0, "掉落倍率 2.5× 應產出正數掉落物")

	# GameState.advance_realm_next_floor() 保留累積戰利品並更新 best_realm_floor
	game_state.reset_new_game()
	game_state.start_realm_run(777)
	game_state.realm["floor_state"] = {"dummy": true}
	game_state.add_realm_pending_material("gold", 55)
	game_state.add_realm_pending_equipment({"item_id": "element_blade", "name_zh": "元素劍", "rarity": "rare", "affixes": []})
	var next_fl: int = game_state.advance_realm_next_floor()
	_assert_eq(next_fl, 2, "advance_realm_next_floor() 應遞增至第 2 層")
	_assert_eq(int(game_state.realm.get("floor_index", 0)), 2, "realm.floor_index 應為 2")
	_assert_eq(int(game_state.player.get("best_realm_floor", 0)), 2, "best_realm_floor 應同步更新為 2")
	_assert_true((game_state.realm.get("floor_state", {}) as Dictionary).is_empty(), "進入下一層時舊 floor_state 應清空")
	_assert_eq(int(game_state.realm.get("pending_loot", {}).get("materials", {}).get("gold", 0)), 55, "進入下一層應保留累積金幣")
	_assert_eq((game_state.realm.get("pending_loot", {}).get("equipment", []) as Array).size(), 1, "進入下一層應保留累積新裝備")

	# 10. v0.8.0 細節屬性（閃避／回血／物吸／元吸）、武器基礎暴率、裝備等級化與 req_level 限制
	var LootGenRef: GDScript = load("res://scripts/core/loot_generator.gd")
	var lg_v8: RefCounted = LootGenRef.new(data_db.affixes_data)
	var lg_rng := RandomNumberGenerator.new()
	lg_rng.seed = 2026
	var w_lv1: Dictionary = lg_v8.generate_equipment("element_blade", 0.0, lg_rng, "common", 1)
	var w_lv10: Dictionary = lg_v8.generate_equipment("element_blade", 0.0, lg_rng, "common", 10)
	_assert_eq(int(w_lv1.get("item_level", 0)), 1, "Lv.1 裝備 item_level 應為 1")
	_assert_eq(int(w_lv10.get("req_level", 0)), 10, "Lv.10 裝備 req_level 應為 10")
	_assert_true(int(w_lv10["base_stats"]["atk"]) > int(w_lv1["base_stats"]["atk"]), "Lv.10 裝備基礎攻擊應高於 Lv.1")
	_assert_eq(float(w_lv1["base_stats"]["base_crit_chance"]), 0.09, "符文長劍基礎暴率應為 9%")

	game_state.reset_new_game()
	game_state.player["equipment"]["weapon"] = null
	var unarmed_u: Dictionary = game_state.build_player_combat_unit()
	_assert_eq(float(unarmed_u["base_crit_chance"]), 0.03, "徒手基礎暴率應為 3%")
	game_state.player["equipment"]["weapon"] = {"item_id": "frost_spear", "name_zh": "霜潮長槍", "rarity": "common", "item_level": 1, "req_level": 1, "affixes": []}
	var spear_u: Dictionary = game_state.build_player_combat_unit()
	_assert_eq(float(spear_u["base_crit_chance"]), 0.12, "霜潮長槍基礎暴率應為 12%")

	# 等級使用限制檢查
	game_state.player["inventory_equipment"] = [w_lv10]
	_assert_true(not game_state.can_equip_item(w_lv10), "Lv.1 角色不可裝備需求 Lv.10 裝備")
	_assert_true(not game_state.equip_from_inventory(0), "Lv.1 角色呼叫 equip_from_inventory 應拒絕裝備高等武器")
	game_state.player["level"] = 10
	_assert_true(game_state.can_equip_item(w_lv10), "Lv.10 角色應可裝備需求 Lv.10 裝備")
	_assert_true(game_state.equip_from_inventory(0), "Lv.10 角色應可成功裝備 Lv.10 武器")

	# CombatEngine 閃避、物吸 vs 元吸、回合回血測試
	var rng_ls := RandomNumberGenerator.new()
	rng_ls.seed = 7
	var eng_ls: RefCounted = CombatEngineRef.new(data_db.elements_raw, data_db.statuses_by_id, data_db.combat_balance, data_db.skills_by_id, data_db.items_by_id, rng_ls)
	var ls_hero := {"hp": 50, "max_hp": 120, "mp": 60, "max_mp": 60, "atk": 40, "def": 5, "speed": 10, "base_crit_chance": 0.0, "physical_lifesteal": 0.25, "elemental_lifesteal": 0.50, "hp_regen_per_turn": 7, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var dummy_e := {"hp": 300, "max_hp": 300, "atk": 10, "def": 0, "element": "physical", "resistances": {}, "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var phys_res: Dictionary = eng_ls.execute_action(ls_hero, dummy_e, {"type": "attack"}, "tower")
	_assert_eq(str(phys_res.get("lifesteal_type", "")), "physical", "物理普攻應觸發物理吸血")
	_assert_eq(int(phys_res.get("lifesteal_healed", 0)), 10, "40 傷害 × 25% 物吸應回 10 HP")
	_assert_eq(int(phys_res.get("regen_hp", 0)), 7, "回合結束應回復 7 HP")

	ls_hero["hp"] = 50
	var elem_res: Dictionary = eng_ls.execute_action(ls_hero, dummy_e, {"type": "skill", "skill_id": "ember_slash"}, "tower")
	_assert_eq(str(elem_res.get("lifesteal_type", "")), "elemental", "火屬性技能應觸發元素吸血")
	_assert_true(int(elem_res.get("lifesteal_healed", 0)) >= 20, "元素技能 50% 元吸應大幅回血")

	var dodge_target := {"hp": 100, "max_hp": 100, "def": 0, "dodge_chance": 1.0, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	# 注意引擎內部對閃避上限 60%，測試 100 次應能觀察到閃避發生
	var saw_dodge: bool = false
	for _di in range(40):
		var dr_res: Dictionary = eng_ls.execute_action(ls_hero, dodge_target, {"type": "attack"}, "tower")
		if bool(dr_res.get("dodged", false)):
			saw_dodge = true
			_assert_eq(int(dr_res["damage"]["final_damage"]), 0, "閃避成功時傷害應為 0")
			break
	_assert_true(saw_dodge, "閃避率上限 60% 下 40 次攻擊內應至少閃避一次")

	# 11. v0.9.0 四大基礎屬性、29 節點四分支天賦樹、相對暴擊率公式與怪物層數強化詞綴
	game_state.reset_new_game()
	var init_attrs: Dictionary = game_state.player.get("attributes", {})
	for ak: String in ["str", "agi", "int", "vit"]:
		_assert_eq(int(init_attrs.get(ak, 0)), 10, "Lv.1 基礎屬性 %s 應為 10" % ak)
	_assert_eq(int(game_state.player.get("unspent_stat_points", -1)), 0, "Lv.1 初始剩餘屬性點應為 0")

	var lv_up_v9: Dictionary = game_state.add_exp(135)
	_assert_eq(int(lv_up_v9.get("new_level", 0)), 3, "add_exp(135) 應從 Lv.1 升至 Lv.3")
	_assert_eq(int(lv_up_v9.get("stat_points_gained", 0)), 10, "升 2 級應獲得 10 屬性點（每級 +5）")
	_assert_eq(int(lv_up_v9.get("talent_points_gained", 0)), 2, "升 2 級應獲得 2 天賦點（每級 +1）")
	_assert_eq(int(game_state.player.get("unspent_stat_points", 0)), 10, "player.unspent_stat_points 應為 10")

	game_state.player["equipment"]["weapon"] = {"item_id": "frost_spear", "name_zh": "霜潮長槍", "rarity": "common", "item_level": 1, "req_level": 1, "affixes": []}
	var before_agi_u: Dictionary = game_state.build_player_combat_unit()
	_assert_true(game_state.allocate_attribute("agi", 5), "應可成功分配 5 點敏捷")
	_assert_eq(int(game_state.player.get("unspent_stat_points", -1)), 5, "分配 5 點後剩餘屬性點應為 5")
	_assert_true(not game_state.allocate_attribute("invalid_attr", 1), "非法屬性鍵應拒絕分配")
	var after_agi_u: Dictionary = game_state.build_player_combat_unit()
	_assert_true(float(after_agi_u["dodge_chance"]) > float(before_agi_u["dodge_chance"]), "敏捷 +5 應提升閃避率")
	_assert_true(int(after_agi_u["speed"]) > int(before_agi_u["speed"]), "敏捷 +5 應提升速度")
	_assert_true(absf(float(after_agi_u["crit_chance_increased_ratio"]) - 0.125) < 0.0001, "敏捷 +5 應提供 +12.5% 暴率相對增加（收斂後每點 2.5%）")
	_assert_true(absf(float(after_agi_u["total_crit_chance"]) - 0.135) < 0.0001, "霜潮長槍 12% × (1+12.5%) 應為 13.5%")

	game_state.reset_attributes()
	_assert_eq(int(game_state.player.get("unspent_stat_points", 0)), 10, "免費重置屬性後應退還全部 10 點")
	for ak: String in ["str", "agi", "int", "vit"]:
		_assert_eq(int(game_state.player.get("attributes", {}).get(ak, 0)), 10, "重置後屬性 %s 應歸回 10" % ak)

	# 53 節點四分支跨界交聯三階天賦樹與血債血償（disable_hp_regen）驗證
	_assert_true(int(data_db.talent_tree_data.get("schema_version", 0)) >= 4, "talent_tree.json schema_version 應 >= 4")
	var t_nodes: Array = data_db.talent_tree_data.get("nodes", [])
	_assert_eq(t_nodes.size(), 53, "talent_tree.json v4 應有 53 個節點")
	var keystone_cnt: int = 0
	var branch_set: Dictionary = {}
	for n_var: Variant in t_nodes:
		var nd: Dictionary = n_var
		branch_set[str(nd.get("branch", ""))] = true
		if str(nd.get("type", "")) == "keystone":
			keystone_cnt += 1
	_assert_eq(keystone_cnt, 9, "天賦樹應有 9 個核心大點 (Keystone)")
	for br: String in ["core", "berserk", "bastion", "shadow", "arcane", "hybrid"]:
		_assert_true(branch_set.has(br), "天賦樹應包含分支 %s" % br)

	game_state.reset_new_game()
	game_state.player["level"] = 5
	_assert_true(game_state.allocate_talent("atk_1"), "應可點亮 atk_1")
	_assert_true(game_state.allocate_talent("str_1"), "應可點亮 str_1")
	_assert_true(game_state.allocate_talent("phys_leech_1"), "應可點亮 phys_leech_1")
	_assert_true(game_state.allocate_talent("keystone_bloodpact"), "應可點亮 keystone_bloodpact")
	game_state.player["unspent_stat_points"] = 6
	_assert_true(game_state.allocate_attribute("vit", 6), "應可分配 6 點體質")
	var bp_u: Dictionary = game_state.build_player_combat_unit()
	_assert_true(bool(bp_u.get("disable_hp_regen", false)), "點亮血債血償應設 disable_hp_regen=true")
	_assert_eq(int(bp_u.get("hp_regen_per_turn", 99)), 0, "點亮血債血償後即使有體質也應將回合回血歸零")

	var bp_eng_hero := {"hp": 50, "max_hp": 120, "mp": 50, "max_mp": 50, "atk": 30, "def": 5, "hp_regen_per_turn": 12, "disable_hp_regen": true, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var bp_eng_res: Dictionary = eng_ls.execute_action(bp_eng_hero, dummy_e, {"type": "defend"}, "tower")
	_assert_eq(int(bp_eng_res.get("regen_hp", 0)), 0, "CombatEngine 應尊重 disable_hp_regen 不執行自然回血")

	# EnemyScaler 相對暴擊公式與確定性詞綴驗證
	var EnemyScalerRef: GDScript = load("res://scripts/core/enemy_scaler.gd")
	var rel_crit: float = EnemyScalerRef.compute_effective_crit({"base_crit_chance": 0.05, "crit_chance_increased_ratio": 0.36, "crit_chance_bonus": 0.0}, 0.85, 0.05)
	_assert_true(absf(rel_crit - 0.068) < 0.0001, "基本 5% + 基本 5% × 36% 應等於 6.8%")

	var scaler: RefCounted = EnemyScalerRef.new(data_db.combat_balance)
	var t_seed: int = 8 * 997 + "f8_e1".hash()
	var u_inspect := {"max_hp": 100, "hp": 100, "atk": 20, "def": 6, "speed": 10}
	var u_combat := {"max_hp": 100, "hp": 100, "atk": 20, "def": 6, "speed": 10}
	scaler.apply_floor_scaling_and_affixes(u_inspect, 8, "tower", "normal", t_seed)
	scaler.apply_floor_scaling_and_affixes(u_combat, 8, "tower", "normal", t_seed)
	_assert_eq(int(u_inspect["max_hp"]), int(u_combat["max_hp"]), "確定性種子下主塔檢視與實戰怪物 HP 應一致")
	_assert_eq(EnemyScalerRef.format_enemy_affixes(u_inspect), EnemyScalerRef.format_enemy_affixes(u_combat), "確定性種子下主塔檢視與實戰詞綴應一致")
	_assert_true((u_combat.get("floor_affixes", []) as Array).size() >= 1, "主塔 8F 怪物應至少獲得 1 條層數強化詞綴")
	_assert_true(int(u_combat["max_hp"]) > 100, "主塔 8F 怪物 HP 應高於基礎 100")

	var u_f1 := {"max_hp": 100, "hp": 100, "atk": 20, "def": 6, "speed": 10}
	scaler.apply_floor_scaling_and_affixes(u_f1, 1, "tower", "normal", 997)
	_assert_eq((u_f1.get("floor_affixes", []) as Array).size(), 0, "主塔 1F 普通怪應無強化詞綴")

	# RealmGenerator 帶 combat_balance 應在 2F+ 產出 floor_affixes 且小黃王詞綴多於一般怪
	var r_f3: Dictionary = rgen.generate_floor(20261222, 3, env_snap)
	var min_normal_af: int = 99
	var min_gold_af: int = 99
	var saw_realm_normal: bool = false
	var saw_realm_gold: bool = false
	for re_v: Variant in r_f3.get("enemies", []):
		var red: Dictionary = re_v
		var raf_cnt: int = (red.get("floor_affixes", []) as Array).size()
		if str(red.get("rarity_tier", "")) == "normal":
			saw_realm_normal = true
			min_normal_af = min(min_normal_af, raf_cnt)
			_assert_true(raf_cnt >= 1, "秘境 3F 普通怪應至少有 1 條層數強化詞綴")
		elif str(red.get("rarity_tier", "")) == "gold_boss":
			saw_realm_gold = true
			min_gold_af = min(min_gold_af, raf_cnt)
	if saw_realm_gold and saw_realm_normal:
		_assert_true(min_gold_af > min_normal_af, "秘境 3F 小黃王層數強化詞綴數應多於一般怪")

	# 12. v1.0.0 裝備套裝共鳴、技能 Lv.1~5 升級、裝飾繁榮度、居民職能、委託派遣、環境預設與 BGM
	_assert_eq(data_db.get_all_sets().size(), 7, "sets.json 應定義 7 套雙件裝備共鳴")
	_assert_eq(data_db.get_all_expeditions().size(), 3, "expeditions.json 應定義 3 條村莊委託路線")
	_assert_eq(data_db.buildings_by_id.size(), 14, "buildings.json 應有 14 種物件（6 功能＋4 環境＋4 裝飾）")

	# 套裝共鳴測試：同時穿戴熾焰大劍＋紅玉徽戒啟動熾焰之心
	game_state.reset_new_game()
	var base_u_noset: Dictionary = game_state.build_player_combat_unit()
	game_state.player["equipment"]["weapon"] = {"item_id": "flame_greatsword", "name_zh": "熾焰大劍", "rarity": "rare", "item_level": 1, "req_level": 1, "affixes": []}
	game_state.player["equipment"]["accessory_1"] = {"item_id": "ruby_signet", "name_zh": "紅玉徽戒", "rarity": "rare", "item_level": 1, "req_level": 1, "affixes": []}
	var set_u: Dictionary = game_state.build_player_combat_unit()
	_assert_true((set_u.get("active_sets", []) as Array).has("flame_set"), "穿戴熾焰大劍＋紅玉徽戒應啟動 flame_set 套裝")
	_assert_true(float(set_u["damage_bonus_ratio"]) >= 0.12 - 0.0001, "flame_set 應提供 +12% 總傷害加成")
	_assert_true(float(set_u["crit_vs_burn_bonus"]) >= 0.12 - 0.0001, "flame_set 應提供 +12% 對燃燒暴率")
	_assert_true(int(set_u["atk"]) > int(base_u_noset["atk"]) + 20, "flame_set 應額外提供 +12 攻擊")

	# 雙套裝混搭：森語法袍＋翡翠護符＋熾焰大劍＋紅玉徽戒
	game_state.player["equipment"]["armor"] = {"item_id": "sylvan_robe", "name_zh": "森語法袍", "rarity": "rare", "item_level": 1, "req_level": 1, "affixes": []}
	game_state.player["equipment"]["accessory_2"] = {"item_id": "emerald_pendant", "name_zh": "翡翠護符", "rarity": "rare", "item_level": 1, "req_level": 1, "affixes": []}
	var dual_u: Dictionary = game_state.build_player_combat_unit()
	_assert_true((dual_u.get("active_sets", []) as Array).has("flame_set") and (dual_u.get("active_sets", []) as Array).has("sylvan_set"), "混搭 4 件應可同時觸發雙套裝共鳴")
	_assert_true(int(dual_u["hp_regen_per_turn"]) >= 6, "sylvan_set 應提供至少 +6 回合回血")

	# 主動技能升級（Lv.1 -> Lv.3）與 CombatEngine MP 減免／倍率提升
	game_state.reset_new_game()
	game_state.player["materials"]["gold"] = 500
	game_state.player["materials"]["fire_shard"] = 20
	_assert_eq(game_state.get_skill_level("ember_slash"), 1, "餘燼斬初始等級應為 Lv.1")
	_assert_true(game_state.upgrade_skill("ember_slash"), "應可升級餘燼斬至 Lv.2")
	_assert_true(game_state.upgrade_skill("ember_slash"), "應可升級餘燼斬至 Lv.3")
	_assert_eq(game_state.get_skill_level("ember_slash"), 3, "連續升級 2 次後應為 Lv.3")
	var eff_es: Dictionary = CombatEngineRef.get_effective_skill_stats(data_db.get_skill("ember_slash"), 3, data_db.combat_balance)
	_assert_eq(int(eff_es["mp_cost"]), 9, "餘燼斬 Lv.3 MP 消耗應從 10 降至 9")
	_assert_true(absf(float(eff_es["damage_multiplier"]) - 1.55) < 0.001, "餘燼斬 Lv.3 倍率應為 1.35 + 0.20 = 1.55")
	var sk_up_hero: Dictionary = game_state.build_player_combat_unit()
	sk_up_hero["mp"] = 50
	var sk_up_res: Dictionary = eng_ls.execute_action(sk_up_hero, dummy_e, {"type": "skill", "skill_id": "ember_slash"}, "tower")
	_assert_eq(int(sk_up_res.get("skill_level", 0)), 3, "CombatEngine 應套用 skill_levels=3")
	_assert_eq(int(sk_up_hero["mp"]), 41, "餘燼斬 Lv.3 施放後應只扣 9 MP（50 -> 41）")

	# 零威脅裝飾與繁榮度（含阿明 +15% 繁榮加成）
	game_state.reset_new_game()
	var pros_before: Dictionary = game_state.compute_homeland_prosperity()
	_assert_true(game_state.place_homeland_object("decor_fountain", Vector2i(3, 3)), "應可擺放村莊小噴泉")
	_assert_eq(int(game_state.homeland["computed_env_weights"].get("water", 99)), 0, "裝飾噴泉不可增加秘境水屬性威脅")
	var pros_after: Dictionary = game_state.compute_homeland_prosperity()
	_assert_true(int(pros_after["score"]) > int(pros_before["score"]), "擺放噴泉後村莊繁榮度應上升")
	_assert_eq(int(pros_after["decor_count"]), 1, "裝飾數量應為 1")

	# 居民職能折扣與村莊委託派遣／領取
	game_state.check_and_unlock_residents(20)
	_assert_true(game_state.get_resident_perk_value("forge_discount") > 0.14, "解鎖阿火後應有 15% 鍛造折扣")
	_assert_true(game_state.get_resident_perk_value("shop_sell_bonus") > 0.19, "解鎖石叔後應有 20% 出售價格加成")
	var base_sell: int = int(data_db.get_equipment_sell_value({"rarity": "rare", "affixes": [{}, {}]}))
	_assert_true(game_state.get_equipment_sell_value_with_perks({"rarity": "rare", "affixes": [{}, {}]}) > base_sell, "石叔加成應提高實際裝備售價")
	_assert_true(game_state.start_expedition("exp_timber"), "應可派遣林地伐木委託")
	_assert_true(not game_state.start_expedition("exp_quarry"), "已有進行中委託時不可重複派遣")
	game_state.advance_expedition_battle(1)
	var exp_rng := RandomNumberGenerator.new()
	exp_rng.seed = 123
	var claim_res: Dictionary = game_state.claim_expedition(false, exp_rng)
	_assert_true(bool(claim_res.get("ok", false)), "完成 1 場戰鬥後應可領取林地伐木報酬")
	_assert_true(int((claim_res.get("rewards", {}) as Dictionary).get("wood_log", 0)) > 6, "居民滿編＋陳伯小艾加成應提升伐木收益")

	# 環境預設儲存／套用（不影響功能建築與裝飾）
	game_state.reset_new_game()
	game_state.place_homeland_object("forge", Vector2i(4, 5))
	game_state.place_homeland_object("decor_lantern", Vector2i(2, 2))
	game_state.place_homeland_object("env_fire_crystal", Vector2i(1, 1))
	game_state.place_homeland_object("env_fire_crystal", Vector2i(1, 2))
	_assert_true(game_state.save_env_preset(0, "純火測試"), "應可儲存環境預設槽 0")
	_assert_eq(int(game_state.homeland["computed_env_weights"]["fire"]), 20, "預設槽儲存時火權重應為 20")
	game_state.remove_homeland_object_at(Vector2i(1, 1))
	game_state.place_homeland_object("env_water_spring", Vector2i(1, 1))
	_assert_eq(int(game_state.homeland["computed_env_weights"]["water"]), 10, "改放冰泉後水權重應為 10")
	var apply_p: Dictionary = game_state.apply_env_preset(0)
	_assert_true(bool(apply_p.get("ok", false)), "應可套用環境預設槽 0")
	_assert_eq(int(game_state.homeland["computed_env_weights"]["fire"]), 20, "套用後火權重應恢復為 20")
	_assert_eq(int(game_state.homeland["computed_env_weights"]["water"]), 0, "套用後原本水設施應被移除")
	_assert_eq(game_state.count_homeland_building("forge"), 1, "套用環境預設不可移除鐵匠鋪")
	_assert_eq(game_state.count_homeland_building("decor_lantern"), 1, "套用環境預設不可移除石燈籠")

	# AudioManager BGM 獨立開關與音量無頭安全測試
	var prev_bgm_on: bool = audio_mgr.is_bgm_enabled()
	audio_mgr.set_bgm_volume(0.6)
	audio_mgr.play_bgm("homeland")
	audio_mgr.toggle_bgm()
	_assert_eq(audio_mgr.is_bgm_enabled(), not prev_bgm_on, "toggle_bgm() 應切換 BGM 開關狀態")
	audio_mgr.set_bgm_enabled(prev_bgm_on)

	# 13. v1.1.0 幸運拉霸攤：資料表、雙重保底、5 連抽折扣、異常阻擋與舊存檔遷移
	_assert_eq(int(data_db.gacha_data.get("spin_cost_gold", 0)), 40, "gacha.json 單抽價格應為 40G")
	_assert_eq(int(data_db.gacha_data.get("five_spin_cost_gold", 0)), 180, "gacha.json 5 連抽折扣價應為 180G")
	_assert_eq((data_db.gacha_data.get("symbols", []) as Array).size(), 5, "gacha.json 應有 5 種拉霸符號")

	var slot_script := load("res://scripts/core/slot_machine.gd") as GDScript
	var slot_m = slot_script.new(data_db.gacha_data)
	var loot_script := load("res://scripts/core/loot_generator.gd") as GDScript
	var loot_g_slot = loot_script.new(data_db.affixes_data)
	var slot_rng := RandomNumberGenerator.new()
	slot_rng.seed = 20261222

	# 稀有保底（第 5 抽強制三晶鑽＋稀有黃裝）
	var rare_pity_res: Dictionary = slot_m.evaluate_spin({"spins_since_rare": 4, "spins_since_legendary": 4}, 3, 0.08, slot_rng, loot_g_slot)
	_assert_eq(str(rare_pity_res.get("pity_triggered", "")), "rare", "第 5 抽未出稀有以上應觸發稀有保底")
	_assert_eq(rare_pity_res.get("reels", []), ["gem", "gem", "gem"], "稀有保底轉輪應顯示三晶鑽")
	_assert_eq(str((rare_pity_res.get("equipment", {}) as Dictionary).get("rarity", "")), "rare", "稀有保底應必出 rare 黃裝")
	_assert_eq(int(rare_pity_res.get("next_spins_since_rare", -1)), 0, "稀有保底後 spins_since_rare 應歸零")

	# 傳說保底（第 15 抽強制三金冠＋傳說橘裝＋彩金 120G）
	var leg_pity_res: Dictionary = slot_m.evaluate_spin({"spins_since_rare": 4, "spins_since_legendary": 14}, 5, 0.08, slot_rng, loot_g_slot)
	_assert_eq(str(leg_pity_res.get("pity_triggered", "")), "legendary", "第 15 抽未出傳說應優先觸發傳說保底")
	_assert_eq(leg_pity_res.get("reels", []), ["crown", "crown", "crown"], "傳說保底轉輪應顯示三金冠")
	_assert_eq(str((leg_pity_res.get("equipment", {}) as Dictionary).get("rarity", "")), "unique", "傳說保底應必出 unique 傳說橘裝")
	_assert_eq(int((leg_pity_res.get("materials", {}) as Dictionary).get("gold", 0)), 120, "傳說頭獎應附帶彩金 120G")
	_assert_eq(int(leg_pity_res.get("next_spins_since_legendary", -1)), 0, "傳說保底後 spins_since_legendary 應歸零")
	_assert_eq(int(leg_pity_res.get("next_spins_since_rare", -1)), 0, "傳說保底同時應重置 spins_since_rare")

	# GameState 5 連抽流程、餘額不足／戰鬥中阻擋、預設建築放置與舊存檔遷移
	game_state.reset_new_game()
	game_state.ensure_starter_homeland_buildings()
	_assert_eq(game_state.count_homeland_building("lucky_stall"), 1, "初始家園應預置 1 座幸運拉霸攤")
	game_state.player["materials"]["gold"] = 180
	game_state.is_in_combat = true
	var blocked_combat: Dictionary = game_state.spin_lucky_slot(1, slot_rng)
	_assert_true(not bool(blocked_combat.get("ok", true)) and str(blocked_combat.get("error", "")) == "in_combat", "戰鬥中應禁止使用拉霸機")
	game_state.is_in_combat = false

	var spin5_res: Dictionary = game_state.spin_lucky_slot(5, slot_rng)
	_assert_true(bool(spin5_res.get("ok", false)), "持有 180G 時應可進行 5 連抽")
	_assert_eq(int(spin5_res.get("cost_gold", 0)), 180, "5 連抽扣費應為 180G（9 折）")
	_assert_eq((spin5_res.get("results", []) as Array).size(), 5, "5 連抽應回傳 5 筆結果")
	_assert_eq(int((game_state.player.get("gacha", {}) as Dictionary).get("total_spins", 0)), 5, "5 連抽後累計抽數應為 5")
	_assert_true(((game_state.player.get("gacha", {}) as Dictionary).get("last_results", []) as Array).size() == 5, "歷史紀錄應寫入 5 筆")

	game_state.player["materials"]["gold"] = 10
	var blocked_gold: Dictionary = game_state.spin_lucky_slot(1, slot_rng)
	_assert_true(not bool(blocked_gold.get("ok", true)) and str(blocked_gold.get("error", "")) == "insufficient_gold", "金幣不足 40G 時應阻擋單抽")

	# 舊存檔缺失 gacha 欄位時應自動遷移
	var legacy_save: Dictionary = game_state.to_save_dict()
	(legacy_save["player"] as Dictionary).erase("gacha")
	game_state.from_save_dict(legacy_save)
	_assert_true(game_state.player.has("gacha") and typeof(game_state.player["gacha"]) == TYPE_DICTIONARY, "舊存檔遷移後應補齊 gacha 結構")
	_assert_eq(int((game_state.player["gacha"] as Dictionary).get("total_spins", -1)), 0, "遷移後 total_spins 預設應為 0")

	# 14. v1.2.0 免費可肝星鑽與純視覺外觀工坊（零 Pay-to-Win、4 分類、里程碑與舊存檔遷移）
	_assert_eq(data_db.get_cosmetic_categories().size(), 4, "cosmetics.json 應有 4 大外觀分類")
	_assert_eq(data_db.cosmetics_by_id.size(), 15, "cosmetics.json 應有 15 件外觀項目（含 4 免費預設）")
	_assert_eq(int(leg_pity_res.get("bonus_gems", 0)), 10, "拉霸三金冠頭獎應附贈 10 星鑽")

	game_state.reset_new_game()
	game_state.ensure_starter_homeland_buildings()
	_assert_eq(game_state.get_gems(), 0, "新遊戲初始星鑽應為 0")
	_assert_eq(game_state.get_equipped_cosmetic("homeland_theme"), "theme_morning", "預設家園主題應為 theme_morning")
	_assert_true(not bool(game_state.buy_cosmetic("aura_solar").get("ok", true)), "星鑽不足時應禁止兌換烈陽金環")
	_assert_true(not game_state.equip_cosmetic("aura_solar"), "未擁有外觀不可穿戴")

	# 繁榮度里程碑（初始村莊繁榮度已 >= 180，應可領取首階 +15 星鑽且不可重複領）
	var claim_ms1: Dictionary = game_state.claim_prosperity_gem_milestone(180)
	_assert_true(bool(claim_ms1.get("ok", false)) and int(claim_ms1.get("gems", 0)) == 15, "繁榮度達 180 應可領取 15 星鑽")
	_assert_true(not bool(game_state.claim_prosperity_gem_milestone(180).get("ok", true)), "已領取之繁榮里程碑不可重複領取")

	# 主塔 Boss 首殺 vs 重複擊殺、秘境小黃王深層加成
	var b1: Dictionary = game_state.award_tower_boss_gems("boss_forest_king")
	_assert_true(bool(b1.get("is_first_kill", false)) and int(b1.get("gems", 0)) == 25, "主塔 Boss 首殺應得 25 星鑽")
	var b2: Dictionary = game_state.award_tower_boss_gems("boss_forest_king")
	_assert_true((not bool(b2.get("is_first_kill", true))) and int(b2.get("gems", 0)) == 6, "主塔 Boss 重刷應得 6 星鑽")
	_assert_eq(game_state.award_realm_gold_boss_gems(1), 12, "秘境 1F 小黃王應得 12 星鑽")
	_assert_eq(game_state.award_realm_gold_boss_gems(6), 15, "秘境 6F 小黃王應得 15 星鑽（+3 深層加成）")

	# 兌換與零戰力數值驗證
	var unit_before_cos: Dictionary = game_state.build_player_combat_unit()
	var buy_solar: Dictionary = game_state.buy_cosmetic("aura_solar")
	_assert_true(bool(buy_solar.get("ok", false)), "持有足夠星鑽時應可兌換烈陽金環")
	_assert_eq(game_state.get_equipped_cosmetic("hero_aura"), "aura_solar", "兌換成功後應自動套用烈陽金環")
	_assert_true(not bool(game_state.buy_cosmetic("aura_solar").get("ok", true)), "已擁有外觀不可重複購買")
	_assert_true(game_state.buy_cosmetic("trail_gold").get("ok", false), "應可兌換金芒星屑拖尾")
	var unit_after_cos: Dictionary = game_state.build_player_combat_unit()
	_assert_eq(int(unit_after_cos["atk"]), int(unit_before_cos["atk"]), "外觀特效絕不可改變攻擊力")
	_assert_eq(int(unit_after_cos["def"]), int(unit_before_cos["def"]), "外觀特效絕不可改變防禦力")
	_assert_eq(int(unit_after_cos["max_hp"]), int(unit_before_cos["max_hp"]), "外觀特效絕不可改變生命上限")
	_assert_eq(int(unit_after_cos["speed"]), int(unit_before_cos["speed"]), "外觀特效絕不可改變速度")
	_assert_eq(game_state.equip_cosmetic("aura_none"), true, "應可切回免費預設光環")

	# 舊存檔遷移：缺失 gems 與 cosmetics
	var legacy_gem_save: Dictionary = game_state.to_save_dict()
	(legacy_gem_save["player"] as Dictionary).erase("gems")
	(legacy_gem_save["player"] as Dictionary).erase("cosmetics")
	game_state.from_save_dict(legacy_gem_save)
	_assert_eq(game_state.get_gems(), 0, "舊存檔遷移後星鑽預設應為 0")
	_assert_true(game_state.is_cosmetic_owned("theme_morning") and game_state.is_cosmetic_owned("slot_carnival"), "舊存檔遷移後應保有 4 件免費預設外觀")

	# 15. v1.2.1 Android OpenSL 音訊防閃退回歸測試（#126555：禁開 LOOP_FORWARD、loop_end 歸零、尾端靜音保護）
	var bgm_sample: AudioStreamWAV = audio_mgr._synth_loop([261.63, 329.63], [130.81, 130.81], 0.1, 0.15)
	_assert_eq(bgm_sample.loop_mode, AudioStreamWAV.LOOP_DISABLED, "BGM WAV 應停用 LOOP_FORWARD 以避開 Godot 4.8 Android 越界閃退")
	_assert_eq(bgm_sample.loop_begin, 0, "BGM WAV loop_begin 應為 0")
	_assert_eq(bgm_sample.loop_end, 0, "BGM WAV loop_end 應為 0")
	_assert_true(bgm_sample.data.size() > 64 and (bgm_sample.data.size() % 2) == 0, "BGM WAV 資料應為偶數長度並含 64B 靜音保護尾段")
	var sfx_sample: AudioStreamWAV = audio_mgr._synth_tone(440.0, 220.0, 0.05, 0.15, "sine")
	_assert_eq(sfx_sample.loop_mode, AudioStreamWAV.LOOP_DISABLED, "SFX WAV 應為 LOOP_DISABLED")
	_assert_eq(sfx_sample.loop_end, 0, "SFX WAV loop_end 應為 0")
	_assert_true(sfx_sample.data.size() > 64 and (sfx_sample.data.size() % 2) == 0, "SFX WAV 資料應含偶數長度與靜音保護尾段")

	# 16. v1.3.0 鐵匠鋪升級：recipes.json 分解／鎖洗鍊設定、鎖定詞綴保留不重複、單件分解與批次分解安全保護
	var forge_cfg_t: Dictionary = data_db.recipes_data.get("forge", {})
	_assert_true(forge_cfg_t.has("locked_reroll_cost"), "recipes.json forge 應包含 locked_reroll_cost")
	_assert_true(forge_cfg_t.has("salvage_rewards"), "recipes.json forge 應包含 salvage_rewards")

	# 鎖定第 1 條（index=1）詞綴洗鍊 5 次，確認該詞綴完全保留且無重複 ID
	var rr_rng := RandomNumberGenerator.new()
	rr_rng.seed = 20261227
	var sample_rare: Dictionary = loot_g_slot.generate_equipment("element_blade", 0.0, rr_rng, "rare", 4)
	var old_afs: Array = sample_rare.get("affixes", [])
	_assert_true(old_afs.size() >= 3, "測試稀有武器應至少有 3 條詞綴")
	var kept_af: Dictionary = (old_afs[1] as Dictionary).duplicate(true)
	var cur_rr: Dictionary = sample_rare
	for _k in range(5):
		cur_rr = loot_g_slot.reroll_equipment(cur_rr, rr_rng, 1)
		var new_afs: Array = cur_rr.get("affixes", [])
		_assert_true(new_afs.size() >= 2 and new_afs.size() > 1, "鎖詞綴洗鍊後應保留至少 2 條詞綴")
		var at1: Dictionary = new_afs[1]
		_assert_eq(str(at1.get("id", "")), str(kept_af.get("id", "")), "鎖定洗鍊後原索引 1 詞綴 ID 應保持不變")
		_assert_eq(str(at1.get("value", "")), str(kept_af.get("value", "")), "鎖定洗鍊後原索引 1 詞綴數值應保持不變")
		var seen_ids := {}
		for af_v: Variant in new_afs:
			var aid: String = str((af_v as Dictionary).get("id", ""))
			_assert_true(not seen_ids.has(aid), "鎖定洗鍊結果不可出現重複詞綴 ID: " + aid)
			seen_ids[aid] = true

	# 單件與批次分解（確保絕不觸及 rare / unique / 戰鬥中阻擋）
	game_state.reset_new_game()
	var prev_gold: int = int(game_state.player["materials"]["gold"])
	var prev_stone: int = int(game_state.player["materials"]["stone_chunk"])
	game_state.player["inventory_equipment"] = [
		{"item_id": "starter_sword", "name_zh": "白劍", "slot": "weapon", "rarity": "common", "item_level": 1, "req_level": 1, "affixes": []},
		{"item_id": "element_blade", "name_zh": "藍劍", "slot": "weapon", "rarity": "magic", "item_level": 3, "req_level": 3, "affixes": [{"id": "atk_flat", "name_zh": "鋒利", "stat": "atk", "value": 4, "is_ratio": false}]},
		{"item_id": "ward_mail", "name_zh": "黃甲", "slot": "armor", "rarity": "rare", "item_level": 3, "req_level": 3, "affixes": []},
		{"item_id": "flame_greatsword", "name_zh": "橘劍", "slot": "weapon", "rarity": "unique", "item_level": 5, "req_level": 5, "affixes": []}
	]
	_assert_eq(game_state.count_salvageable_by_max_rarity("common"), 1, "普通裝備可分解數應為 1")
	_assert_eq(game_state.count_salvageable_by_max_rarity("magic"), 2, "藍白裝備可分解數應為 2")
	_assert_eq(game_state.count_salvageable_by_max_rarity("rare"), 0, "批次分解白名單不應接受 rare")

	game_state.is_in_combat = true
	_assert_true(not bool(game_state.salvage_inventory_equipment(0, rr_rng).get("ok", true)), "戰鬥中應禁止分解裝備")
	game_state.is_in_combat = false

	var batch_bad: Dictionary = game_state.salvage_inventory_by_max_rarity("rare", rr_rng)
	_assert_true(not bool(batch_bad.get("ok", true)), "批次分解應拒絕 rare 等高階稀有度")
	var batch_ok: Dictionary = game_state.salvage_inventory_by_max_rarity("magic", rr_rng)
	_assert_true(bool(batch_ok.get("ok", false)) and int(batch_ok.get("count", 0)) == 2, "批次分解藍白應回收 2 件")
	_assert_eq((game_state.player["inventory_equipment"] as Array).size(), 2, "批次分解後應完整保留黃裝與橘裝共 2 件")
	_assert_true(int(game_state.player["materials"]["gold"]) > prev_gold, "分解後金幣應增加")
	_assert_true(int(game_state.player["materials"]["stone_chunk"]) > prev_stone, "分解後石材應增加")

	var single_sv: Dictionary = game_state.salvage_inventory_equipment(0, rr_rng)
	_assert_true(bool(single_sv.get("ok", false)), "單件分解應可回收剩餘黃甲")
	_assert_eq(int((single_sv["rewards"] as Dictionary).get("stone_chunk", 0)), 5, "分解 rare 應獲得 5 石材")
	_assert_eq((game_state.player["inventory_equipment"] as Array).size(), 1, "單件分解後應只剩 1 件橘劍")

	# 17. v1.4.0 戰鬥儲物共用格狀工具、地圖裝置詞條、秘境事件房生成與結算、舊存檔遷移
	_assert_true(int(data_db.realm_rules.get("schema_version", 0)) >= 4, "realm_rules.json schema_version 應至少為 4")
	_assert_eq((data_db.get_all_realm_events() as Array).size(), 8, "realm_events.json 應定義 8 種奇遇事件房")
	var eq_ui_scr := load("res://scripts/ui/equipment_grid_ui.gd") as GDScript
	_assert_true(eq_ui_scr != null, "EquipmentGridUI 共用腳本應可載入")

	var map_dev := load("res://scripts/core/realm_map_device.gd") as GDScript
	_assert_eq((map_dev.get_modifiers(data_db.realm_rules) as Array).size(), 8, "應定義 8 種地圖裝置詞條")
	var sanitized_mods: Array[String] = map_dev.sanitize_selected_ids(data_db.realm_rules, ["blood_bounty", "blood_bounty", "bogus_id", "golden_hunt", "event_convergence"])
	_assert_eq(sanitized_mods.size(), 2, "地圖裝置詞條最多應限制為 2 項且去除重複與無效 ID")
	_assert_eq(sanitized_mods[0], "blood_bounty", "sanitized 第 1 項應保留 blood_bounty")
	_assert_eq(sanitized_mods[1], "golden_hunt", "sanitized 第 2 項應保留 golden_hunt")
	var agg_cost: Dictionary = map_dev.aggregate_cost(data_db.realm_rules, sanitized_mods)
	_assert_eq(int(agg_cost.get("gold", 0)), 50, "golden_hunt + blood_bounty 金幣消耗應為 50")
	_assert_eq(int(agg_cost.get("fire_shard", 0)), 1, "golden_hunt 火碎消耗應為 1")
	var agg_eff: Dictionary = map_dev.aggregate_effects(data_db.realm_rules, ["golden_hunt", "event_convergence"])
	_assert_true(bool(agg_eff.get("force_gold_boss", false)), "golden_hunt 應啟用 force_gold_boss")
	_assert_eq(int(agg_eff.get("extra_events", 0)), 1, "event_convergence 應增加 +1 事件房")
	_assert_eq(int(agg_eff.get("gold_boss_gem_bonus", 0)), 4, "golden_hunt 應給予黃王額外 +4 星鑽")

	# 驗證 RealmGenerator 套用地圖裝置詞條與事件房（不重疊起點／傳送門／怪物／寶箱）
	var rg_v14: Variant = (load("res://scripts/core/realm_generator.gd") as GDScript).new(data_db.realm_rules, data_db.enemies_by_id, data_db.combat_balance)
	var fl_base: Dictionary = rg_v14.generate_floor(7777, 1, {"wood": 10, "water": 10, "fire": 10, "earth": 10}, {}, data_db.get_all_realm_events(), data_db.realm_events_raw.get("spawn_rules", {}))
	var fl_mod: Dictionary = rg_v14.generate_floor(7777, 1, {"wood": 10, "water": 10, "fire": 10, "earth": 10}, agg_eff, data_db.get_all_realm_events(), data_db.realm_events_raw.get("spawn_rules", {}))
	_assert_true((fl_base.get("events", []) as Array).size() >= 1, "基礎秘境 1F 應生成至少 1 間事件房")
	_assert_true((fl_mod.get("events", []) as Array).size() >= 2, "啟用 event_convergence 應生成至少 2 間事件房")
	_assert_true(int(fl_mod.get("gold_boss_count", 0)) >= 1, "啟用 golden_hunt 後 1F 應必出至少 1 隻小黃王")
	_assert_true(float(fl_mod.get("rarity_bonus", 0.0)) > float(fl_base.get("rarity_bonus", 0.0)) + 0.40, "地圖裝置詞條應顯著提升稀有度加成")
	var used_ev_cells := {}
	var st_c: Array = fl_mod["start_cell"]
	var ex_c: Array = fl_mod["exit_cell"]
	used_ev_cells["%d,%d" % [int(st_c[0]), int(st_c[1])]] = true
	used_ev_cells["%d,%d" % [int(ex_c[0]), int(ex_c[1])]] = true
	for e_v14: Variant in fl_mod["enemies"]:
		var ec_v14: Array = (e_v14 as Dictionary)["cell"]
		used_ev_cells["%d,%d" % [int(ec_v14[0]), int(ec_v14[1])]] = true
	for ch_v14: Variant in fl_mod["chests"]:
		var chc_v14: Array = (ch_v14 as Dictionary)["cell"]
		used_ev_cells["%d,%d" % [int(chc_v14[0]), int(chc_v14[1])]] = true
	for ev_v14: Variant in fl_mod["events"]:
		var evc_v14: Array = (ev_v14 as Dictionary)["cell"]
		var evk_v14 := "%d,%d" % [int(evc_v14[0]), int(evc_v14[1])]
		_assert_true(not used_ev_cells.has(evk_v14), "事件房不可覆蓋起點、出口、怪物或寶箱: " + evk_v14)
		used_ev_cells[evk_v14] = true

	# 驗證事件房結算（單局增益、扣血保護不死、禁重複觸發、離開秘境即清空 run_buffs）
	game_state.reset_new_game()
	game_state.start_realm_run(999, ["blood_bounty", "golden_hunt"])
	_assert_eq((game_state.realm.get("map_device_mods", []) as Array).size(), 2, "start_realm_run 應寫入 2 項地圖裝置詞條")
	var ev_hero: Dictionary = game_state.build_player_combat_unit()
	var ev_shrine := {"id": "ev_test_0", "event_id": "ancient_shrine", "resolved": false}
	var ev_res1: Dictionary = game_state.resolve_realm_event_choice(ev_shrine, "bless", ev_hero, rr_rng)
	_assert_true(bool(ev_res1.get("ok", false)) and bool(ev_shrine["resolved"]), "聖泉戰紋選擇後應成功並標記 resolved")
	_assert_true(float((game_state.realm.get("run_buffs", {}) as Dictionary).get("damage_bonus_ratio", 0.0)) > 0.11, "run_buffs 應寫入總傷害 +12%")
	var ev_res_dup: Dictionary = game_state.resolve_realm_event_choice(ev_shrine, "heal", ev_hero, rr_rng)
	_assert_true(not bool(ev_res_dup.get("ok", true)), "已解決事件房不可重複觸發")

	var ev_altar := {"id": "ev_test_1", "event_id": "cursed_altar", "resolved": false}
	ev_hero["hp"] = 5
	var ev_res_alt: Dictionary = game_state.resolve_realm_event_choice(ev_altar, "blood_gear", ev_hero, rr_rng)
	_assert_true(bool(ev_res_alt.get("ok", false)), "血契祭壇低血量應仍可選擇並保底 1 HP")
	_assert_true(int(ev_hero["hp"]) >= 1, "獻祭 HP 絕不可使勇者死亡")
	_assert_eq(((game_state.realm["pending_loot"] as Dictionary)["equipment"] as Array).size(), 1, "血契祭壇應給予 1 件待結算稀有以上裝備")

	var ev_conduit := {"id": "ev_test_2", "event_id": "element_conduit", "resolved": false}
	var prev_sh: int = int(ev_hero.get("shield", 0))
	var ev_res_cd: Dictionary = game_state.resolve_realm_event_choice(ev_conduit, "absorb_defense", ev_hero, rr_rng)
	_assert_true(bool(ev_res_cd.get("ok", false)) and int(ev_hero.get("shield", 0)) >= prev_sh + 25, "元素導脈壁壘應立即給予護盾 +25")

	game_state.settle_realm_exit("clear")
	_assert_true((game_state.realm.get("run_buffs", {}) as Dictionary).is_empty(), "結算離開秘境後 run_buffs 應清空")
	_assert_true((game_state.realm.get("map_device_mods", []) as Array).is_empty(), "結算離開秘境後 map_device_mods 應清空")

	# 黃王星鑽加碼與舊存檔遷移
	var g_base: int = game_state.award_realm_gold_boss_gems(1, 0)
	var g_plus: int = game_state.award_realm_gold_boss_gems(1, 4)
	_assert_eq(g_plus - g_base, 4, "golden_hunt 應額外給予小黃王 +4 星鑽")
	game_state.from_save_dict({"schema_version": 1, "active_scene": "homeland", "player": {}, "homeland": {}, "tower": {}, "realm": {"active": false}})
	_assert_true(game_state.realm.has("map_device_mods") and game_state.realm.has("run_buffs"), "舊存檔遷移後應補齊 realm.map_device_mods 與 run_buffs")

	# 18. v1.5.0 PoE 式 T1～T5 詞綴階級區間與高層解鎖驗證
	_assert_true(int(data_db.affixes_data.get("schema_version", 0)) >= 3, "affixes.json schema_version 應為 3 以上（含 T1～T5 與套裝稀有度）")
	_assert_eq((data_db.affixes_data.get("affix_tiers", []) as Array).size(), 5, "affix_tiers 應定義 T1～T5 共 5 個階級")
	var t_rng := RandomNumberGenerator.new()
	t_rng.seed = 20261228
	var lg_t: Variant = (load("res://scripts/core/loot_generator.gd") as GDScript).new(data_db.affixes_data)
	var seen_low_tiers := {}
	var seen_high_tiers := {}
	for _i in range(40):
		var eq_lo: Dictionary = lg_t.generate_equipment("element_blade", 0.0, t_rng, "rare", 1)
		for af_lv: Variant in eq_lo["affixes"]:
			var af_ld: Dictionary = af_lv
			var tr_lo: int = int(af_ld.get("tier", 0))
			seen_low_tiers[tr_lo] = true
			_assert_true(tr_lo in [4, 5], "Lv.1 裝備僅應骰出 T4 或 T5 詞綴 (actual=%d)" % tr_lo)
			if bool(af_ld.get("is_ratio", false)):
				_assert_true(float(af_ld["value"]) >= float(af_ld["tier_min"]) - 0.001 and float(af_ld["value"]) <= float(af_ld["tier_max"]) + 0.001, "比率詞綴應落在 [tier_min, tier_max] 範圍內")
			else:
				_assert_true(int(af_ld["value"]) >= int(af_ld["tier_min"]) and int(af_ld["value"]) <= int(af_ld["tier_max"]), "數值詞綴應落在 [tier_min, tier_max] 範圍內")
		var eq_hi: Dictionary = lg_t.generate_equipment("element_blade", 0.0, t_rng, "rare", 14)
		for af_hv: Variant in eq_hi["affixes"]:
			var af_hd: Dictionary = af_hv
			var tr_hi: int = int(af_hd.get("tier", 0))
			seen_high_tiers[tr_hi] = true
			_assert_true(tr_hi >= 1 and tr_hi <= 5, "Lv.14 裝備詞綴階級應介於 T1～T5")
	_assert_true(seen_high_tiers.has(1) or seen_high_tiers.has(2), "Lv.14 裝備應能解鎖並骰出高階 T1/T2 詞綴")
	_assert_true(not seen_low_tiers.has(1) and not seen_low_tiers.has(2) and not seen_low_tiers.has(3), "Lv.1 裝備絕不可骰出 T1～T3")

	# 驗證鎖詞綴洗鍊保留原階級與範圍，且傳說裝備帶對應階級
	var sample_hi: Dictionary = lg_t.generate_equipment("element_blade", 0.0, t_rng, "rare", 12)
	var kept_t_af: Dictionary = (sample_hi["affixes"][0] as Dictionary).duplicate(true)
	var rerolled_hi: Dictionary = lg_t.reroll_equipment(sample_hi, t_rng, 0)
	_assert_eq(int(rerolled_hi["affixes"][0].get("tier", 0)), int(kept_t_af.get("tier", -1)), "鎖定洗鍊應保留原詞綴 T 階級")
	_assert_eq(str(rerolled_hi["affixes"][0].get("tier_label", "")), str(kept_t_af.get("tier_label", "")), "鎖定洗鍊應保留原詞綴階級標籤")
	var u_hi: Dictionary = lg_t.generate_equipment("", 0.0, t_rng, "unique", 12)
	_assert_eq(int((u_hi["affixes"][0] as Dictionary).get("tier", 0)), 1, "Lv.12 傳說裝備固定詞綴應標記為 T1")
	var eq_ui_v15 := load("res://scripts/ui/equipment_grid_ui.gd") as GDScript
	_assert_true(eq_ui_v15.format_affix_entry({"name_zh": "鋒利", "value": 15, "is_ratio": false, "tier": 1, "tier_label": "T1", "tier_min": 13, "tier_max": 17}).contains("[T1]"), "詳情格式化應包含 [T1] 徽章")
	_assert_true(eq_ui_v15.format_affix_entry({"name_zh": "鋒利", "value": 15, "is_ratio": false, "tier": 1, "tier_label": "T1", "tier_min": 13, "tier_max": 17}).contains("13～17"), "詳情格式化應顯示數值範圍 13～17")
	_assert_eq(eq_ui_v15.format_affix_entry({"name_zh": "鋒利", "value": 4, "is_ratio": false}), "鋒利 +4", "舊存檔無 tier 欄位詞綴應向下相容顯示")

	# 19. v1.6.0 武器擴充（5 把自由元素武器、長弓改為高傷／高暴／閃避）、多元素碎片風險注入與元素傷害計算
	for new_wid: String in ["arcane_staff", "hunter_longbow", "twin_daggers", "berserker_axe", "bastion_hammer"]:
		var w_def: Dictionary = data_db.get_item(new_wid)
		_assert_true(not w_def.is_empty() and str(w_def.get("slot", "")) == "weapon", "items.json 應包含新武器: " + new_wid)
	var bow_bs: Dictionary = data_db.get_item("hunter_longbow").get("base_stats", {})
	_assert_true(not bow_bs.has("speed") and bow_bs.has("dodge_chance") and bow_bs.has("base_crit_chance"), "獵影長弓應改為高傷／高暴／閃避而非速度")

	var inf_mod := load("res://scripts/core/element_infusion.gd") as GDScript
	var inf_rules_t: Dictionary = (data_db.recipes_data.get("forge", {}) as Dictionary).get("infusion_rules", {})
	_assert_true(inf_mod.get_fail_chance(inf_rules_t, 0) == 0.0, "0 種碎片失敗率應為 0%")
	_assert_true(inf_mod.get_fail_chance(inf_rules_t, 1) < inf_mod.get_fail_chance(inf_rules_t, 2), "注入 2 種失敗率應高於 1 種")
	_assert_true(inf_mod.get_fail_chance(inf_rules_t, 2) < inf_mod.get_fail_chance(inf_rules_t, 3), "注入 3 種失敗率應高於 2 種")
	_assert_true(inf_mod.get_fail_chance(inf_rules_t, 3) < inf_mod.get_fail_chance(inf_rules_t, 4), "注入 4 種失敗率應高於 3 種")

	var tot_c2: Dictionary = inf_mod.build_total_cost({"stone_chunk": 6, "gold": 50}, inf_rules_t, ["wood", "fire", "fire", "bogus"])
	_assert_eq(int(tot_c2.get("wood_shard", 0)), 2, "注入木碎應額外消耗 2 顆")
	_assert_eq(int(tot_c2.get("fire_shard", 0)), 2, "注入重複火碎應去重僅消耗 2 顆")
	_assert_true(not tot_c2.has("bogus_shard"), "無效元素不應計入消耗")

	var inf_rng := RandomNumberGenerator.new()
	inf_rng.seed = 202606
	var seen_ok: bool = false
	var seen_fail: bool = false
	var infused_staff := {}
	for _k in range(60):
		var raw_s: Dictionary = lg_t.generate_equipment("arcane_staff", 0.0, inf_rng, "magic", 4)
		var r_s: Dictionary = inf_mod.resolve_craft_attempt(raw_s, "weapon", inf_rules_t, ["wood", "fire", "water"], {"stone_chunk": 4, "wood_log": 6, "gold": 50}, inf_rng)
		if bool(r_s.get("success", false)):
			seen_ok = true
			if infused_staff.is_empty():
				infused_staff = r_s["equipment"]
		else:
			seen_fail = true
			_assert_true(int((r_s.get("refund", {}) as Dictionary).get("stone_chunk", 0)) >= 1, "鍛造失敗應退回部分石材")
	_assert_true(seen_ok and seen_fail, "3 種碎片風險鍛造在 60 次內應同時出現成功與失敗")
	var inf_armor_afs: Array = inf_mod.build_infused_affixes("armor", inf_rules_t, ["water", "earth"])
	_assert_eq(inf_armor_afs.size(), 2, "防具雙元素注入應產生 2 條抗性詞綴")
	_assert_eq(str((inf_armor_afs[0] as Dictionary).get("stat", "")), "res_water", "防具水碎注入應給水抗性")
	var inf_acc_afs: Array = inf_mod.build_infused_affixes("accessory", inf_rules_t, ["wood", "fire"])
	_assert_eq(inf_acc_afs.size(), 2, "飾品雙元素注入應產生 2 條功能詞綴")

	# 驗證注入元素傷詞綴實際影響 CombatEngine 傷害計算
	game_state.reset_new_game()
	var base_u: Dictionary = game_state.build_player_combat_unit()
	game_state.player["equipment"]["weapon"] = infused_staff
	var inf_u: Dictionary = game_state.build_player_combat_unit()
	_assert_true(float((inf_u.get("element_damage_bonus", {}) as Dictionary).get("fire", 0.0)) >= 0.14, "3 元素法杖應賦予火傷加成 +15%")
	var dummy_def := {"def": 4, "element": "physical", "resistances": {}, "statuses": {}, "damage_reduction_ratio": 0.0}
	var ce_v16: Variant = CombatEngineRef.new(data_db.elements_raw, data_db.statuses_by_id, data_db.combat_balance, data_db.skills_by_id, data_db.items_by_id, inf_rng)
	var u_plain := {"atk": 30, "damage_bonus_ratio": 0.0, "element_damage_bonus": {}}
	var u_fire := {"atk": 30, "damage_bonus_ratio": 0.0, "element_damage_bonus": {"fire": 0.25}}
	var d_fire_base: int = int(ce_v16.calculate_damage(u_plain, dummy_def, "fire", 1.0, false, false)["final_damage"])
	var d_fire_boost: int = int(ce_v16.calculate_damage(u_fire, dummy_def, "fire", 1.0, false, false)["final_damage"])
	var d_water_same: int = int(ce_v16.calculate_damage(u_fire, dummy_def, "water", 1.0, false, false)["final_damage"])
	_assert_true(d_fire_boost > d_fire_base, "火傷加成應提高火屬性攻擊傷害")
	_assert_eq(d_water_same, d_fire_base, "火傷加成不應影響水屬性攻擊傷害")

	# ─── 繁榮度與稱號資料驅動對齊驗證（lucky_stall=28 & 500 奇蹟領地） ───
	game_state.reset_new_game()
	game_state.player["residents"] = []
	var pros_empty: Dictionary = game_state.compute_homeland_prosperity()
	_assert_eq(int(pros_empty["score"]), 0, "空家園且無居民繁榮度應為 0")
	_assert_eq(str(pros_empty["rank_zh"]), "拓荒營地", "繁榮度 0 稱號應為拓荒營地")
	_assert_true(game_state.place_homeland_object("forge", Vector2i(2, 2)), "應可放置鐵匠鋪")
	_assert_eq(int(game_state.compute_homeland_prosperity()["score"]), 20, "一般功能建築未指定 prosperity 時應計 20")
	_assert_true(game_state.place_homeland_object("lucky_stall", Vector2i(5, 2)), "應可放置幸運拉霸攤")
	_assert_eq(int(game_state.compute_homeland_prosperity()["score"]), 48, "幸運拉霸攤應讀取 buildings.json 之 prosperity=28（20+28=48）")
	# 驗證 500 分稱號來自 cosmetics.json（奇蹟領地）
	for dx in range(16):
		for dy in range(16):
			if game_state.can_place_homeland_object("decor_fountain", Vector2i(dx, dy)) and int(game_state.compute_homeland_prosperity()["score"]) < 500:
				game_state.place_homeland_object("decor_fountain", Vector2i(dx, dy))
	var pros_max: Dictionary = game_state.compute_homeland_prosperity()
	_assert_true(int(pros_max["score"]) >= 500, "擺放足夠噴泉後繁榮度應可達 500 以上")
	_assert_eq(str(pros_max["rank_zh"]), "奇蹟領地", "繁榮度達 500 稱號應對齊 cosmetics.json 為奇蹟領地")

	# ─── v1.7.0 家園線性係數、雙屬性混搭菁英、逆向雙排除與秘境遠程射程驗證 ───
	_assert_true(int(data_db.realm_rules.get("schema_version", 0)) >= 5, "realm_rules.json schema_version 應為 5 以上")
	var env_sc: Dictionary = data_db.realm_rules.get("environment_scaling", {})
	_assert_true(absf(float(env_sc.get("enemy_hp_per_weight", 0.0)) - 0.018) < 0.0001, "環境 HP 線性係數應微調為 0.018")
	_assert_true(absf(float(env_sc.get("enemy_atk_per_weight", 0.0)) - 0.012) < 0.0001, "環境 ATK 線性係數應微調為 0.012")
	_assert_true(data_db.get_dual_element_rules().has("gold_boss_chance"), "realm_rules 應含 dual_element_rules")
	_assert_true(data_db.get_ranged_combat_rules().has("counter_bolt_damage_mult"), "realm_rules 應含 ranged_combat_rules")

	var EnvCalcRefV17: Variant = preload("res://scripts/core/environment_calc.gd")
	var DropResRefV17: Variant = preload("res://scripts/core/drop_resolver.gd")
	var RealmGenRefV17: Variant = preload("res://scripts/core/realm_generator.gd")
	var IsoGridRefV17: Variant = preload("res://scripts/world/iso_grid.gd")

	var env_c17: Variant = EnvCalcRefV17.new(data_db.realm_rules)
	var dr_17: Variant = DropResRefV17.new(data_db.realm_rules)
	var rng_17 := RandomNumberGenerator.new()
	rng_17.seed = 17001
	var sample_e17: Dictionary = data_db.get_enemy("fire_imp")
	var single_inst: Dictionary = env_c17.empower_enemy(sample_e17, {"fire": 20}, rng_17)
	_assert_true(not bool(env_c17.apply_secondary_element(single_inst, {"fire": 20}, rng_17)), "單一元素權重時不可賦予第二屬性")
	var mixed_w := {"fire": 20, "water": 20}
	var dual_inst: Dictionary = env_c17.empower_enemy(sample_e17, mixed_w, rng_17)
	var hp_before_dual: int = int(dual_inst["max_hp"])
	var atk_before_dual: int = int(dual_inst["atk"])
	var got_sec: bool = bool(env_c17.apply_secondary_element(dual_inst, mixed_w, rng_17))
	_assert_true(got_sec, "雙元素權重混搭時應成功賦予第二強化屬性")
	_assert_true(bool(dual_inst.get("is_dual_element", false)), "is_dual_element 應為 true")
	_assert_eq((dual_inst.get("empowered_elements", []) as Array).size(), 2, "雙屬怪 empowered_elements 應有 2 個元素")
	_assert_true(str(dual_inst["empowered_elements"][0]) != str(dual_inst["empowered_elements"][1]), "雙屬怪兩屬性必須不重複")
	_assert_true(int(dual_inst["max_hp"]) > hp_before_dual and int(dual_inst["atk"]) > atk_before_dual, "雙屬加成應提高 HP 與 ATK")

	var allowed_dual: Array[String] = dr_17.get_allowed_drop_elements_multi(["fire", "water"])
	_assert_eq(allowed_dual.size(), 2, "排除火／水後應僅剩 2 種可掉落元素")
	var saw_wood := false
	var saw_earth := false
	var saw_excluded := false
	for _r in range(200):
		var d17: Dictionary = dr_17.resolve_realm_enemy_drops_multi(sample_e17, ["fire", "water"], rng_17, 1.35)
		if d17.has("fire_shard") or d17.has("water_shard"):
			saw_excluded = true
		if d17.has("wood_shard"):
			saw_wood = true
		if d17.has("earth_shard"):
			saw_earth = true
	_assert_true(not saw_excluded, "雙屬火／水逆向掉落 200 次不可出現任何火／水靈碎片")
	_assert_true(saw_wood and saw_earth, "雙屬火／水逆向掉落應可掉木靈與土靈碎片")

	var rg_17: Variant = RealmGenRefV17.new(data_db.realm_rules, data_db.enemies_by_id, data_db.combat_balance)
	var found_dual_floor := false
	var checked_dual_bonus := false
	for sd in range(10, 26):
		var fl17: Dictionary = rg_17.generate_floor(sd * 97, 3, mixed_w)
		if int(fl17.get("dual_element_count", 0)) > 0:
			found_dual_floor = true
			for e_d17_v: Variant in fl17.get("enemies", []):
				var e_d17: Dictionary = e_d17_v
				if bool(e_d17.get("is_dual_element", false)):
					if float(e_d17.get("bonus_rarity", 0.0)) >= 0.14 and str(e_d17.get("name_zh", "")).contains("雙屬"):
						checked_dual_bonus = true
					break
			if checked_dual_bonus:
				break
	_assert_true(found_dual_floor and checked_dual_bonus, "混搭家園生成秘境 3F 時應出現帶雙屬標籤與 bonus_rarity 的菁英／小黃王")

	# 視線阻擋（LoS）與武器／技能射程驗證
	var los_tiles := {"1,1": "floor", "2,1": "chasm", "3,1": "floor", "2,2": "wall", "3,2": "floor"}
	_assert_true(bool(IsoGridRefV17.has_line_of_sight(Vector2i(1, 1), Vector2i(3, 1), func(c: Vector2i) -> bool: return str(los_tiles.get("%d,%d" % [c.x, c.y], "wall")) == "wall")), "深淵 chasm 不可阻擋遠程視線")
	_assert_true(not bool(IsoGridRefV17.has_line_of_sight(Vector2i(1, 2), Vector2i(3, 2), func(c: Vector2i) -> bool: return str(los_tiles.get("%d,%d" % [c.x, c.y], "wall")) == "wall")), "牆壁 wall 應阻擋遠程視線")
	_assert_eq(data_db.get_item_range("hunter_longbow"), 3, "獵影長弓射程應為 3")
	_assert_eq(data_db.get_item_range("arcane_staff"), 2, "奧術法杖射程應為 2")
	_assert_eq(data_db.get_item_range("starter_sword"), 1, "鐵製短劍射程應為 1")
	_assert_eq(data_db.get_skill_range("frost_wave"), 2, "寒潮湧動射程應為 2")
	_assert_eq(data_db.get_skill_range("thorn_dart"), 3, "毒藤刺射程應為 3")
	_assert_eq(data_db.get_skill_range("solar_burst"), 2, "烈陽爆裂射程應為 2")
	_assert_eq(data_db.get_skill_range("glacier_lance"), 3, "冰晶貫刺射程應為 3")
	_assert_eq(data_db.get_skill_range("ember_slash"), 1, "餘燼斬射程應為 1")
	_assert_eq(data_db.get_skill_range("emerald_bloom"), 0, "自身治療技射程應為 0")
	game_state.reset_new_game()
	game_state.player["equipment"]["weapon"] = {"item_id": "hunter_longbow", "rarity": "common", "item_level": 1, "affixes": []}
	_assert_eq(int(game_state.build_player_combat_unit().get("weapon_range", 0)), 3, "裝備獵影長弓後戰鬥單位 weapon_range 應為 3")

	# ─── v1.8.0 天賦連線鍵、家園建築拖曳換位與 TouchScrollContainer 驗證 ───
	var TTCRefV18: Variant = load("res://scripts/world/talent_tree_canvas.gd")
	_assert_true(TTCRefV18 != null, "TalentTreeCanvas 腳本應可載入")
	_assert_eq(str(TTCRefV18.make_edge_key("origin_core", "atk_1")), str(TTCRefV18.make_edge_key("atk_1", "origin_core")), "make_edge_key 應對字串排序具對稱性")
	_assert_eq(str(TTCRefV18.make_edge_key("z_node", "a_node")), "a_node|z_node", "make_edge_key 應以字典序合併避免 String min/max 型別錯誤")

	var TSCRefV18: Variant = load("res://scripts/ui/touch_scroll_container.gd")
	_assert_true(TSCRefV18 != null, "TouchScrollContainer 腳本應可載入")
	var tsc_inst: Node = TSCRefV18.new()
	_assert_true(tsc_inst is ScrollContainer, "TouchScrollContainer 應繼承 ScrollContainer")
	tsc_inst.free()

	game_state.reset_new_game()
	_assert_true(game_state.place_homeland_object("forge", Vector2i(2, 2)), "換位測試應可先放置 2×2 鐵匠鋪於 (2,2)")
	_assert_true(game_state.place_homeland_object("decor_fountain", Vector2i(6, 2)), "換位測試應可先放置噴泉於 (6,2)")
	var forge_obj: Dictionary = game_state.get_homeland_object_at(Vector2i(2, 2))
	var forge_id: String = str(forge_obj.get("instance_id", ""))
	_assert_true(not forge_id.is_empty(), "已放置鐵匠鋪應有 instance_id")
	_assert_true(game_state.can_move_homeland_object(forge_id, Vector2i(3, 2)), "2×2 鐵匠鋪右移 1 格與自身舊佔格重疊應允許移動")
	_assert_eq(game_state.get_homeland_move_block_reason(forge_id, Vector2i(5, 2)), "occupied", "移到其他建築佔格應回傳 occupied")
	_assert_eq(game_state.get_homeland_move_block_reason(forge_id, Vector2i(15, 15)), "out_of_bounds", "移出家園邊界應回傳 out_of_bounds")
	_assert_eq(game_state.get_homeland_move_block_reason("missing_id", Vector2i(1, 1)), "not_found", "不存在的 instance_id 應回傳 not_found")
	_assert_true(not game_state.move_homeland_object(forge_id, Vector2i(5, 2)), "碰撞其他建築時 move_homeland_object 應失敗")
	_assert_true(game_state.move_homeland_object(forge_id, Vector2i(3, 2)), "鐵匠鋪應可成功移動至 (3,2)")
	_assert_true(game_state.get_homeland_object_at(Vector2i(2, 2)).is_empty(), "移動後舊格 (2,2) 應已清空")
	_assert_eq(str(game_state.get_homeland_object_at(Vector2i(4, 3)).get("instance_id", "")), forge_id, "移動後新佔格 (4,3) 應指向同一座鐵匠鋪")
	_assert_true(game_state.place_homeland_object("env_fire_crystal", Vector2i(1, 1)), "應可放置火水晶於 (1,1)")
	var crystal_id: String = str(game_state.get_homeland_object_at(Vector2i(1, 1)).get("instance_id", ""))
	_assert_true(game_state.move_homeland_object(crystal_id, Vector2i(1, 3)), "火水晶應可移動至 (1,3)")
	var cw_v18: Dictionary = game_state.homeland.get("computed_env_weights", {})
	_assert_eq(int(cw_v18.get("fire", 0)), 10, "移動火水晶後環境權重仍應正確重算（無重複累加）")

	# ─── v1.9.0 裝備調整功能卡、多條鎖定洗鍊、神聖重骰、昇華升階與 T1/T2 方格角標驗證 ───
	_assert_eq(int(data_db.craft_cards_raw.get("schema_version", 0)), 1, "craft_cards.json schema_version 應為 1")
	_assert_eq((data_db.get_all_craft_cards() as Array).size(), 3, "craft_cards.json 應定義 3 種裝備調整功能卡")
	var CCRefV19 := load("res://scripts/core/craft_card_system.gd") as GDScript
	_assert_true(CCRefV19 != null, "CraftCardSystem 腳本應可載入")
	var c19_rng := RandomNumberGenerator.new()
	c19_rng.seed = 19001
	var boss_drop_c: String = str(CCRefV19.roll_card_drop(data_db.craft_cards_raw, "tower_boss", c19_rng))
	_assert_true(not data_db.get_craft_card(boss_drop_c).is_empty(), "主塔 Boss 必掉 1 張有效功能卡")

	# 無鎖定卡時只能全洗，禁止鎖定詞綴；有鎖定卡時可一次鎖多條＋消耗對應材料與卡數
	game_state.reset_new_game()
	game_state.player["materials"]["gold"] = 999
	game_state.player["materials"]["stone_chunk"] = 99
	var rare4_eq: Dictionary = {
		"uid": "eq_v19_rare4",
		"item_id": "element_blade",
		"name_zh": "測試四詞稀有劍",
		"slot": "weapon",
		"rarity": "rare",
		"item_level": 10,
		"req_level": 10,
		"base_stats": {"atk": 20},
		"affixes": [
			{"id": "atk_flat", "name_zh": "鋒利", "stat": "atk", "value": 14, "is_ratio": false, "tier": 1, "tier_label": "T1", "tier_min": 13, "tier_max": 17},
			{"id": "hp_flat", "name_zh": "活力", "stat": "max_hp", "value": 12, "is_ratio": false, "tier": 4, "tier_label": "T4", "tier_min": 10, "tier_max": 18},
			{"id": "crit_chance_inc", "name_zh": "銳眼", "stat": "crit_chance_bonus", "value": 0.08, "is_ratio": true, "tier": 2, "tier_label": "T2", "tier_min": 0.07, "tier_max": 0.10},
			{"id": "def_flat", "name_zh": "堅盾", "stat": "def", "value": 4, "is_ratio": false, "tier": 4, "tier_label": "T4", "tier_min": 3, "tier_max": 6}
		]
	}
	game_state.player["inventory_equipment"] = [rare4_eq.duplicate(true)]
	var eq_ui_v19 := load("res://scripts/ui/equipment_grid_ui.gd") as GDScript
	_assert_eq(int(eq_ui_v19.get_best_affix_tier(rare4_eq)), 1, "含 T1 詞綴裝備最高階應為 1")
	_assert_eq(str((eq_ui_v19.get_best_tier_badge(rare4_eq) as Dictionary).get("text", "")), "★T1", "T1 裝備角標應為 ★T1")
	_assert_eq(str((eq_ui_v19.get_best_tier_badge({"affixes": [{"tier": 2}]}) as Dictionary).get("text", "")), "◆T2", "T2 裝備角標應為 ◆T2")
	_assert_eq(str((eq_ui_v19.get_best_tier_badge({"affixes": [{"tier": 4}]}) as Dictionary).get("text", "")), "", "T4 裝備不應顯示高階角標")

	# 無鎖定卡嘗試鎖 1 條 → 必須被拒
	var no_card_lock: Dictionary = game_state.apply_equipment_reroll("inventory", 0, [0], c19_rng)
	_assert_true(not bool(no_card_lock.get("ok", true)), "無鎖定洗鍊卡時禁止鎖定詞綴洗鍊")
	# 無鎖定卡全部重洗 → 成功
	var no_card_all: Dictionary = game_state.apply_equipment_reroll("inventory", 0, [], c19_rng)
	_assert_true(bool(no_card_all.get("ok", false)) and int(no_card_all.get("locked_count", -1)) == 0, "無鎖定洗鍊卡時應可消耗材料全部重洗")

	# 還原 4 詞綴裝，發給 2 張鎖定卡，鎖定第 0 與第 2 條
	game_state.player["inventory_equipment"] = [rare4_eq.duplicate(true)]
	game_state.add_craft_card("card_lock_reroll", 2)
	var all_lock_bad: Dictionary = game_state.apply_equipment_reroll("inventory", 0, [0, 1, 2, 3], c19_rng)
	_assert_true(not bool(all_lock_bad.get("ok", true)), "鎖定卡不足或鎖滿全部詞綴時應被拒")
	var two_lock_ok: Dictionary = game_state.apply_equipment_reroll("inventory", 0, [0, 2], c19_rng)
	_assert_true(bool(two_lock_ok.get("ok", false)), "持有 2 張鎖定卡應可同時鎖定 2 條詞綴洗鍊")
	_assert_eq(game_state.get_craft_card_count("card_lock_reroll"), 0, "鎖定 2 條洗鍊後應消耗 2 張鎖定卡")
	var eq_after_2lock: Dictionary = game_state.player["inventory_equipment"][0]
	var af_after_2lock: Array = eq_after_2lock.get("affixes", [])
	_assert_true(af_after_2lock.size() >= 3, "鎖定 2 條洗鍊後應至少有 3 條詞綴")
	_assert_eq(str((af_after_2lock[0] as Dictionary).get("id", "")), "atk_flat", "多條鎖定應原位保留第 0 條詞綴")
	_assert_eq(int((af_after_2lock[0] as Dictionary).get("value", 0)), 14, "多條鎖定應原位保留第 0 條數值")
	_assert_eq(str((af_after_2lock[2] as Dictionary).get("id", "")), "crit_chance_inc", "多條鎖定應原位保留第 2 條詞綴")
	var seen_2lock_ids := {}
	for af_2l: Variant in af_after_2lock:
		var aid_2l: String = str((af_2l as Dictionary).get("id", ""))
		_assert_true(not seen_2lock_ids.has(aid_2l), "多條鎖定洗鍊後不可有重複詞綴 ID: " + aid_2l)
		seen_2lock_ids[aid_2l] = true

	# 神聖重骰卡：不換詞綴與階級，數值保持於 [tier_min, tier_max]
	game_state.player["inventory_equipment"] = [rare4_eq.duplicate(true)]
	game_state.add_craft_card("card_divine_roll", 1)
	var div_res: Dictionary = game_state.apply_equipment_divine_card("inventory", 0, c19_rng)
	_assert_true(bool(div_res.get("ok", false)), "持有神聖重骰卡與材料應可成功重骰數值")
	_assert_eq(game_state.get_craft_card_count("card_divine_roll"), 0, "使用後應消耗 1 張神聖卡")
	var eq_div: Dictionary = game_state.player["inventory_equipment"][0]
	var af_div: Array = eq_div.get("affixes", [])
	_assert_eq(af_div.size(), 4, "神聖重骰不可改變詞綴數量")
	_assert_eq(str((af_div[0] as Dictionary).get("id", "")), "atk_flat", "神聖重骰不可改變詞綴種類")
	_assert_eq(int((af_div[0] as Dictionary).get("tier", 0)), 1, "神聖重骰不可改變詞綴階級")
	_assert_true(int((af_div[0] as Dictionary).get("value", 0)) >= 13 and int((af_div[0] as Dictionary).get("value", 0)) <= 17, "神聖重骰後數值應落在 T1 區間 13～17")

	# 昇華升階卡：1) 未滿詞綴藍裝 → add_affix；2) 滿詞綴含 T4 → upgrade_tier；3) 全 T1 滿詞綴 → 拒絕不扣卡
	var magic1_eq: Dictionary = {
		"uid": "eq_v19_m1", "item_id": "element_blade", "name_zh": "測試單詞藍劍", "slot": "weapon",
		"rarity": "magic", "item_level": 6, "req_level": 6, "base_stats": {"atk": 15},
		"affixes": [{"id": "atk_flat", "name_zh": "鋒利", "stat": "atk", "value": 6, "is_ratio": false, "tier": 4, "tier_label": "T4", "tier_min": 5, "tier_max": 7}]
	}
	game_state.player["inventory_equipment"] = [magic1_eq.duplicate(true)]
	game_state.add_craft_card("card_exalt_tier", 3)
	var ex_add: Dictionary = game_state.apply_equipment_exalt_card("inventory", 0, c19_rng)
	_assert_true(bool(ex_add.get("ok", false)) and str(ex_add.get("mode", "")) == "add_affix", "未滿詞綴藍裝使用昇華卡應觸發 add_affix")
	_assert_eq((game_state.player["inventory_equipment"][0]["affixes"] as Array).size(), 2, "昇華增詞後藍裝應達 2 條詞綴")
	var ex_up: Dictionary = game_state.apply_equipment_exalt_card("inventory", 0, c19_rng)
	_assert_true(bool(ex_up.get("ok", false)) and str(ex_up.get("mode", "")) == "upgrade_tier", "已滿詞綴且含未達 T1 詞綴應觸發 upgrade_tier")
	_assert_eq(int(ex_up.get("new_tier", 0)), int(ex_up.get("old_tier", 0)) - 1, "昇華升階應將階級數字減 1（升 1 階）")

	var all_t1_magic: Dictionary = {
		"uid": "eq_v19_t1max", "item_id": "element_blade", "name_zh": "雙T1藍劍", "slot": "weapon",
		"rarity": "magic", "item_level": 12, "req_level": 12, "base_stats": {"atk": 20},
		"affixes": [
			{"id": "atk_flat", "name_zh": "鋒利", "stat": "atk", "value": 16, "is_ratio": false, "tier": 1, "tier_label": "T1", "tier_min": 13, "tier_max": 17},
			{"id": "hp_flat", "name_zh": "活力", "stat": "max_hp", "value": 36, "is_ratio": false, "tier": 1, "tier_label": "T1", "tier_min": 32, "tier_max": 42}
		]
	}
	game_state.player["inventory_equipment"] = [all_t1_magic]
	var prev_ex_cnt: int = game_state.get_craft_card_count("card_exalt_tier")
	var ex_max_bad: Dictionary = game_state.apply_equipment_exalt_card("inventory", 0, c19_rng)
	_assert_true(not bool(ex_max_bad.get("ok", true)), "詞綴已滿且全部 T1 時應拒絕昇華")
	_assert_eq(game_state.get_craft_card_count("card_exalt_tier"), prev_ex_cnt, "拒絕昇華時不可扣除昇華卡")

	# 秘境功能卡撤退保留與死亡遺失＋舊存檔遷移
	game_state.reset_new_game()
	game_state.start_realm_run(19002)
	game_state.add_realm_pending_card("card_lock_reroll", 2)
	var ret_c: Dictionary = game_state.settle_realm_exit("retreat")
	_assert_eq(int((ret_c.get("kept_cards", {}) as Dictionary).get("card_lock_reroll", 0)), 2, "秘境主動撤退應 100% 帶回待結算功能卡")
	_assert_eq(game_state.get_craft_card_count("card_lock_reroll"), 2, "撤退結算後玩家背包應獲得 2 張鎖定卡")
	game_state.start_realm_run(19003)
	game_state.add_realm_pending_card("card_divine_roll", 1)
	var die_c: Dictionary = game_state.settle_realm_exit("death")
	_assert_eq(int(die_c.get("lost_cards_count", 0)), 1, "秘境陣亡應遺失本次未帶出功能卡")
	_assert_eq(game_state.get_craft_card_count("card_divine_roll"), 0, "秘境陣亡後神聖卡不應入庫")
	game_state.from_save_dict({"schema_version": 1, "active_scene": "homeland", "player": {}, "homeland": {}, "tower": {}, "realm": {"active": false}})
	_assert_true(game_state.player.has("craft_cards") and (game_state.realm.get("pending_loot", {}) as Dictionary).has("cards"), "舊存檔遷移後應補齊 craft_cards 與 pending_loot.cards")

	# ── 23. v1.10.0 速度「疾速連擊」無頭規則、四頭目半血二階狂暴與惡夢主塔 NG+ ──
	_assert_true(int(data_db.combat_balance.get("schema_version", 0)) >= 5, "combat_balance.json schema_version 應 >= 5")
	_assert_true(int(data_db.enemies_raw.get("schema_version", 0)) >= 3, "enemies.json schema_version 應 >= 3")

	var v110_rng := RandomNumberGenerator.new()
	v110_rng.seed = 20261228
	var eng_v110 := CombatEngine.new(
		data_db.elements_raw,
		data_db.statuses_by_id,
		data_db.combat_balance,
		data_db.skills_by_id,
		data_db.items_by_id,
		v110_rng
	)
	_assert_true(absf(CombatEngine.compute_double_strike_chance(10, 10, data_db.combat_balance)) < 0.0001, "雙防速皆為 10 時疾速連擊率應為 0%")
	_assert_true(absf(CombatEngine.compute_double_strike_chance(24, 12, data_db.combat_balance) - 0.264) < 0.001, "速度 24 對 12 時疾速連擊率應為 26.4%")
	_assert_true(absf(CombatEngine.compute_double_strike_chance(99, 10, data_db.combat_balance) - 0.42) < 0.001, "超高速度時疾速連擊率應鎖定上限 42%")

	var ds_triggers: int = 0
	var ds_ls_healed: int = 0
	for _ds_i in range(40):
		var fast_hero := {"hp": 100, "max_hp": 200, "mp": 50, "max_mp": 50, "atk": 40, "def": 5, "speed": 45, "physical_lifesteal": 0.25, "statuses": {}, "cooldowns": {}, "shield": 0}
		var slow_target := {"hp": 500, "max_hp": 500, "atk": 10, "def": 5, "speed": 10, "element": "wood", "statuses": {}, "cooldowns": {}, "shield": 0}
		var ds_res: Dictionary = eng_v110.execute_action(fast_hero, slow_target, {"type": "attack"}, "tower")
		if ds_res.has("double_strike"):
			ds_triggers += 1
			var ds_d: Dictionary = ds_res["double_strike"]
			_assert_true(int((ds_d.get("damage", {}) as Dictionary).get("final_damage", 0)) >= 1, "疾速連擊追加傷害應 >= 1")
			ds_ls_healed += int(ds_d.get("lifesteal_healed", 0))
	_assert_true(ds_triggers >= 5 and ds_triggers <= 35, "45 速打 10 速 40 次普攻應穩定觸發疾速連擊 (actual=%d)" % ds_triggers)
	_assert_true(ds_ls_healed > 0, "疾速連擊應可正常觸發物理吸血")

	# 四位主塔頭目皆須具備資料驅動 phase2 定義，且半血僅觸發一次
	for boss_id: String in ["boss_forest_guardian", "boss_spring_leviathan", "boss_magma_colossus", "boss_cavern_monarch"]:
		var b_def: Dictionary = data_db.get_enemy(boss_id)
		_assert_true(typeof(b_def.get("phase2", null)) == TYPE_DICTIONARY and not (b_def["phase2"] as Dictionary).is_empty(), "頭目 %s 必須具備 phase2 設定" % boss_id)

	var b5_def: Dictionary = data_db.get_enemy("boss_forest_guardian")
	var b5_unit := {"hp": 120, "max_hp": 200, "atk": 20, "def": 8, "speed": 10, "element": "wood", "shield": 0, "statuses": {}, "_def": b5_def}
	var p2_hero := {"hp": 150, "max_hp": 150, "atk": 30, "def": 10, "speed": 10, "statuses": {}, "shield": 0}
	var b5_above: Dictionary = eng_v110.check_and_trigger_boss_phase2(b5_unit, p2_hero)
	_assert_true(not bool(b5_above.get("triggered", true)), "頭目 HP > 50% 時不可觸發二階")
	b5_unit["hp"] = 90
	var b5_p2: Dictionary = eng_v110.check_and_trigger_boss_phase2(b5_unit, p2_hero)
	_assert_true(bool(b5_p2.get("triggered", false)), "5F 翡翠樹衛 HP <= 50% 應觸發古木覺醒")
	_assert_eq(int(b5_unit["shield"]), 35, "5F 頭目二階應獲得 35 護盾")
	_assert_true(int(b5_unit["hp"]) > 90 and int(b5_unit["atk"]) > 20, "5F 頭目二階應回血並提升攻擊力")
	_assert_true((p2_hero["statuses"] as Dictionary).has("poison"), "5F 頭目二階應對勇者附加劇毒")
	var b5_repeat: Dictionary = eng_v110.check_and_trigger_boss_phase2(b5_unit, p2_hero)
	_assert_true(not bool(b5_repeat.get("triggered", true)), "同一場戰鬥頭目二階不可重複觸發")

	var b20_def: Dictionary = data_db.get_enemy("boss_cavern_monarch")
	var b20_unit := {"hp": 180, "max_hp": 400, "atk": 40, "def": 20, "speed": 12, "element": "earth", "resistances": {"wood": -0.15, "water": 0.15, "fire": 0.15, "earth": 0.45}, "shield": 0, "statuses": {}, "_def": b20_def}
	var p2_hero20 := {"hp": 200, "max_hp": 200, "atk": 35, "def": 12, "speed": 10, "statuses": {}, "shield": 0}
	var b20_p2: Dictionary = eng_v110.check_and_trigger_boss_phase2(b20_unit, p2_hero20)
	_assert_true(bool(b20_p2.get("triggered", false)) and bool(b20_p2.get("element_shifted", false)), "20F 穹岩古王二階應觸發並轉換屬性")
	_assert_eq(str(b20_unit["element"]), "fire", "20F 頭目二階應由土屬性轉換為火屬性")
	_assert_eq(int(b20_unit["shield"]), 85, "20F 頭目二階應獲得 85 護盾")
	_assert_true(int(b20_unit["def"]) > 20 and (p2_hero20["statuses"] as Dictionary).has("armor_break"), "20F 頭目二階應提升防禦並附加破甲")

	# EnemyScaler 惡夢縮放驗證（數值提升 + 額外不重複詞綴）
	var nm_scaler := EnemyScaler.new(data_db.combat_balance)
	var nm_u := {"max_hp": 100, "hp": 100, "atk": 20, "def": 10, "speed": 10}
	nm_scaler.apply_floor_scaling_and_affixes(nm_u, 10, "tower", "normal", 10101)
	var base_hp_before: int = int(nm_u["max_hp"])
	var base_af_cnt: int = (nm_u.get("floor_affixes", []) as Array).size()
	nm_scaler.apply_nightmare_scaling(nm_u, 10, 10101)
	_assert_true(bool(nm_u.get("is_nightmare", false)), "套用惡夢縮放後應標記 is_nightmare=true")
	_assert_true(int(nm_u["max_hp"]) > int(round(float(base_hp_before) * 1.5)), "惡夢縮放後最大生命應顯著高於普通模式")
	var nm_affixes: Array = nm_u.get("floor_affixes", [])
	_assert_eq(nm_affixes.size(), base_af_cnt + 1, "惡夢主塔怪物應多 1 條不重複詞綴")
	var seen_af_ids: Dictionary = {}
	for af_v: Variant in nm_affixes:
		var aid: String = str((af_v as Dictionary).get("id", ""))
		_assert_true(not seen_af_ids.has(aid), "惡夢額外詞綴不可與原有詞綴重複: %s" % aid)
		seen_af_ids[aid] = true

	# 惡夢主塔 NG+ 狀態、獨立樓層紀錄、重置與舊存檔遷移
	game_state.reset_new_game()
	_assert_true(not game_state.is_tower_nightmare_unlocked(), "新遊戲尚未通關 20F 前不可解鎖惡夢主塔")
	_assert_true(not game_state.set_tower_difficulty("nightmare"), "未解鎖前不可切換至惡夢主塔")
	game_state.set_tower_floor(5)
	game_state.mark_tower_flag(1, "defeated_enemies", "f1_e1")
	_assert_true(game_state.unlock_tower_nightmare(), "首次通關 20F 應成功解鎖惡夢主塔")
	_assert_true(not game_state.unlock_tower_nightmare(), "重複呼叫解鎖惡夢應回傳 false")
	_assert_true(game_state.set_tower_difficulty("nightmare"), "解鎖後應可切換至惡夢主塔")
	_assert_true(game_state.is_tower_nightmare(), "切換後 is_tower_nightmare() 應為 true")
	_assert_eq(game_state.get_tower_unlocked_max_floor(), 1, "惡夢模式初始最高解鎖層應獨立由 1F 起算")
	_assert_true(not (game_state.get_floor_delta(1).get("defeated_enemies", []) as Array).has("f1_e1"), "惡夢樓層進度應與普通主塔完全隔離")
	game_state.set_tower_floor(6)
	game_state.mark_tower_flag(1, "defeated_enemies", "nm_e1")
	_assert_eq(game_state.get_tower_unlocked_max_floor(), 6, "惡夢模式爬層應更新 nightmare_unlocked_max_floor")
	_assert_true(game_state.set_tower_difficulty("normal"), "應可隨時切回普通主塔")
	_assert_eq(game_state.get_tower_unlocked_max_floor(), 5, "切回普通主塔後應保有原本 5F 解鎖進度")
	_assert_true((game_state.get_floor_delta(1).get("defeated_enemies", []) as Array).has("f1_e1"), "切回普通主塔後應保留普通擊殺進度")
	_assert_true(game_state.reset_nightmare_tower_run(), "應可重置惡夢主塔樓層進度")
	_assert_true(game_state.is_tower_nightmare(), "重置惡夢後應維持於惡夢模式")
	_assert_true(not (game_state.get_floor_delta(1).get("defeated_enemies", []) as Array).has("nm_e1"), "重置惡夢後 1F 惡夢怪物應全面重生")
	_assert_eq(game_state.get_tower_unlocked_max_floor(), 6, "重置惡夢應保留已解鎖的惡夢傳送點層數")

	game_state.from_save_dict({"schema_version": 1, "active_scene": "homeland", "player": {}, "homeland": {}, "tower": {"current_floor": 3, "unlocked_max_floor": 5, "difficulty": "nightmare"}, "realm": {"active": false}})
	_assert_true(not game_state.is_tower_nightmare(), "舊存檔未解鎖惡夢時即使 difficulty 異常也應安全降回 normal")
	_assert_true(game_state.tower.has("nightmare_floor_deltas") and game_state.tower.has("nightmare_unlocked_max_floor"), "舊存檔遷移後應補齊惡夢主塔欄位")

	# ── 24. v1.11.0 家園 90° 四向視角旋轉座標可逆性與建築水平鏡像翻轉持久化 ──
	var gs16 := Vector2i(16, 16)
	for rot_i in range(4):
		for sample_c: Vector2i in [Vector2i(0, 0), Vector2i(15, 0), Vector2i(0, 15), Vector2i(15, 15), Vector2i(3, 11), Vector2i(-1, 5), Vector2i(16, 8)]:
			var vc: Vector2i = IsoGrid.rotate_grid_cell(sample_c, gs16, rot_i)
			var back_c: Vector2i = IsoGrid.unrotate_grid_cell(vc, gs16, rot_i)
			_assert_eq(back_c, sample_c, "家園旋轉 %d° 座標往返轉換應嚴格可逆" % (rot_i * 90))
	_assert_eq(IsoGrid.rotate_grid_cell(Vector2i(0, 0), gs16, 1), Vector2i(15, 0), "90° 旋轉後 (0,0) 應轉至 (15,0)")
	_assert_eq(IsoGrid.rotate_grid_cell(Vector2i(0, 0), gs16, 2), Vector2i(15, 15), "180° 旋轉後 (0,0) 應轉至 (15,15)")
	_assert_eq(IsoGrid.rotate_grid_cell(Vector2i(0, 0), gs16, 3), Vector2i(0, 15), "270° 旋轉後 (0,0) 應轉至 (0,15)")

	game_state.reset_new_game()
	_assert_true(game_state.place_homeland_object("forge", Vector2i(4, 4), false), "應可放置鐵匠鋪並初始化 flip_h=false")
	var flip1: Dictionary = game_state.toggle_homeland_object_flip_at(Vector2i(5, 5))
	_assert_true(bool(flip1.get("ok", false)) and bool(flip1.get("flip_h", false)), "點擊 2×2 建築任意佔格應可翻轉朝向為 true")
	var saved_flip: Dictionary = game_state.to_save_dict()
	game_state.reset_new_game()
	game_state.from_save_dict(saved_flip)
	var loaded_forge: Dictionary = game_state.get_homeland_object_at(Vector2i(4, 4))
	_assert_true(bool(loaded_forge.get("flip_h", false)), "建築 flip_h 朝向應正確寫入並還原自存檔")
	var flip2: Dictionary = game_state.toggle_homeland_object_flip_at(Vector2i(4, 4))
	_assert_true(bool(flip2.get("ok", false)) and not bool(flip2.get("flip_h", true)), "再次翻轉建築應切回 flip_h=false")
	var flip_empty: Dictionary = game_state.toggle_homeland_object_flip_at(Vector2i(14, 14))
	_assert_true(not bool(flip_empty.get("ok", true)), "空地呼叫翻轉應回傳 ok=false")

	# ── 25. v1.12.0 53 節點四樹交聯天賦拓撲、退點尋路、8 項新戰鬥機制與流派構築預設 ──
	var tc12 := TalentCalc.new(data_db.talent_tree_data)
	var asym_edges: int = 0
	for n_v: Variant in data_db.talent_tree_data.get("nodes", []):
		var nd: Dictionary = n_v
		var nid: String = str(nd.get("id", ""))
		for nb_v: Variant in nd.get("connections", []):
			var nb_def: Dictionary = tc12.get_node_def(str(nb_v))
			if nb_def.is_empty() or not (nb_def.get("connections", []) as Array).has(nid):
				asym_edges += 1
	_assert_eq(asym_edges, 0, "53 節點天賦樹所有連線必須嚴格雙向對稱")

	# 移除 origin_core 後，其餘 52 節點仍須透過 4 條跨界橋樑互連成單一閉環
	var ring_seen: Dictionary = {"atk_1": true}
	var ring_q: Array[String] = ["atk_1"]
	while not ring_q.is_empty():
		var cur_n: String = ring_q.pop_front()
		for nb_v2: Variant in tc12.get_node_def(cur_n).get("connections", []):
			var nb2: String = str(nb_v2)
			if nb2 != "origin_core" and not ring_seen.has(nb2):
				ring_seen[nb2] = true
				ring_q.append(nb2)
	_assert_eq(ring_seen.size(), 52, "移除起點核心後四象限仍應透過跨界橋樑全部連通 (52 節點)")
	_assert_true(tc12.is_cross_branch_edge("crit_1", "bridge_bb_1"), "狂戰到北橋應判定為跨界交聯邊")
	_assert_true(not tc12.is_cross_branch_edge("atk_1", "atk_2"), "同象限連線不應誤判為跨界邊")

	# 跨象限尋路與沿路一鍵點亮：從狂戰跨北橋抵達磐石 shield_1，完全不經過 def_1
	game_state.reset_new_game()
	game_state.player["level"] = 12
	_assert_true(game_state.allocate_talent("atk_1"), "應可點亮 atk_1")
	_assert_true(game_state.allocate_talent("crit_1"), "應可點亮 crit_1")
	var bridge_path: Array[String] = tc12.find_shortest_path("shield_1", game_state.player["allocated_talents"])
	_assert_eq(bridge_path.size(), 2, "已點 crit_1 後跨北橋至 shield_1 最短路徑應為 2 步 (bridge_bb_1 -> shield_1)")
	var path_alloc: Dictionary = game_state.allocate_talent_path("shield_1")
	_assert_true(bool(path_alloc.get("ok", false)) and int(path_alloc.get("spent", 0)) == 2, "應可透過 allocate_talent_path 沿跨界橋一鍵點亮 2 點")
	_assert_true(game_state.player["allocated_talents"].has("bridge_bb_1") and game_state.player["allocated_talents"].has("shield_1"), "沿路點亮應包含跨界橋節點與目標節點")

	# 安全單點退點：支撐點不可退，葉節點可免費退還
	_assert_true(not tc12.can_deallocate("bridge_bb_1", game_state.player["allocated_talents"]), "支撐 shield_1 的橋樑節點不應允許單點退還")
	_assert_true(tc12.can_deallocate("shield_1", game_state.player["allocated_talents"]), "末端葉節點 shield_1 應允許安全退點")
	_assert_true(game_state.deallocate_talent("shield_1"), "deallocate_talent 應成功退還 shield_1")
	_assert_true(not game_state.player["allocated_talents"].has("shield_1"), "退點後 allocated_talents 應移除 shield_1")

	# 8 項新無頭戰鬥機制驗證（雙模式共用 CombatEngine）
	var rng12 := RandomNumberGenerator.new()
	rng12.seed = 20261228
	var eng12 := CombatEngine.new(data_db.elements_raw, data_db.statuses_by_id, data_db.combat_balance, data_db.skills_by_id, data_db.items_by_id, rng12)

	# (1) double_strike_bonus 疊加疾速連擊率
	var ds_plain: float = eng12.get_double_strike_chance({"speed": 10, "double_strike_bonus": 0.0}, {"speed": 10})
	var ds_boost: float = eng12.get_double_strike_chance({"speed": 10, "double_strike_bonus": 0.22}, {"speed": 10})
	_assert_true(is_equal_approx(ds_plain, 0.0) and absf(ds_boost - 0.22) < 0.0001, "double_strike_bonus 應疊加於疾速連擊機率")

	# (2) 必中 cannot_be_dodged + 禁暴 disable_crit（不屈戰神核心）
	var jugg_actor := {"hp": 200, "max_hp": 200, "mp": 50, "max_mp": 50, "atk": 40, "def": 10, "speed": 10, "base_crit_chance": 0.85, "crit_chance_bonus": 0.50, "cannot_be_dodged": true, "disable_crit": true, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var max_dodge_dummy := {"hp": 500, "max_hp": 500, "mp": 0, "max_mp": 0, "atk": 10, "def": 0, "speed": 10, "dodge_chance": 0.60, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var jugg_dodged: int = 0
	var jugg_crit: int = 0
	for _ji in range(20):
		var jr: Dictionary = eng12.execute_action(jugg_actor, max_dodge_dummy, {"type": "attack"}, "tower")
		if bool(jr.get("dodged", false)):
			jugg_dodged += 1
		if bool((jr.get("damage", {}) as Dictionary).get("is_crit", false)):
			jugg_crit += 1
	_assert_eq(jugg_dodged, 0, "cannot_be_dodged=true 時攻擊高閃避敵人應 100% 必中")
	_assert_eq(jugg_crit, 0, "disable_crit=true 時即使高暴率也不應暴擊")

	# (3) 暴擊獲盾 crit_shield_gain 與 (4) 荊棘反傷 thorns_reflect_ratio
	var crit_hero := {"hp": 200, "max_hp": 200, "mp": 50, "max_mp": 50, "atk": 40, "def": 5, "speed": 10, "base_crit_chance": 0.85, "crit_chance_bonus": 0.50, "crit_shield_gain": 14, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var thorn_enemy := {"hp": 300, "max_hp": 300, "mp": 0, "max_mp": 0, "atk": 10, "def": 0, "speed": 10, "thorns_reflect_ratio": 0.30, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var ct_res: Dictionary = eng12.execute_action(crit_hero, thorn_enemy, {"type": "attack"}, "tower")
	_assert_true(int(ct_res.get("crit_shield_added", 0)) >= 14, "暴擊命中應觸發 crit_shield_gain 並回傳 crit_shield_added")
	_assert_true(int(ct_res.get("thorns_damage", 0)) > 0, "命中帶荊棘反傷目標應回傳 thorns_damage 並對攻擊方造成反傷")

	# (5) 防禦額外獲盾 shield_on_defend
	var def_hero := {"hp": 200, "max_hp": 200, "mp": 20, "max_mp": 50, "atk": 20, "def": 10, "speed": 10, "shield_on_defend": 22, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var def_res: Dictionary = eng12.execute_action(def_hero, thorn_enemy, {"type": "defend"}, "tower")
	_assert_eq(int(def_res.get("defend_shield_added", 0)), 22, "防禦時應觸發 shield_on_defend +22 護盾")
	_assert_eq(int(def_hero.get("shield", 0)), 22, "防禦後角色護盾值應增加至 22")

	# (6) 技能法力節流 skill_mp_discount
	var ember_def: Dictionary = data_db.get_skill("ember_slash")
	var mp_full: int = CombatEngine.get_actor_skill_mp_cost(ember_def, {"skill_levels": {}, "skill_mp_discount": 0}, data_db.combat_balance)
	var mp_disc: int = CombatEngine.get_actor_skill_mp_cost(ember_def, {"skill_levels": {}, "skill_mp_discount": 2}, data_db.combat_balance)
	var mp_floor: int = CombatEngine.get_actor_skill_mp_cost(ember_def, {"skill_levels": {}, "skill_mp_discount": 99}, data_db.combat_balance)
	_assert_eq(mp_disc, mp_full - 2, "skill_mp_discount=2 應使餘燼斬耗魔減少 2 MP")
	_assert_eq(mp_floor, 1, "技能耗魔減免後最低仍應維持 1 MP")

	# (7) 異常目標增傷 status_damage_bonus（僅對負面異常生效，對純護盾不生效）
	var hex_actor := {"atk": 40, "status_damage_bonus": 0.35, "element": "physical", "statuses": {}}
	var clean_target := {"def": 0, "element": "physical", "resistances": {}, "statuses": {"shield": {"stacks": 1, "duration": 2}}}
	var burn_target := {"def": 0, "element": "physical", "resistances": {}, "statuses": {"burn": {"stacks": 1, "duration": 2}}}
	var d_clean: int = int(eng12.calculate_damage(hex_actor, clean_target, "physical", 1.0, false, false)["final_damage"])
	var d_burn: int = int(eng12.calculate_damage(hex_actor, burn_target, "physical", 1.0, false, false)["final_damage"])
	_assert_true(d_burn > d_clean, "status_damage_bonus 應對燃燒等異常目標顯著增傷且不對純護盾誤觸發")

	# (8) 閃避反擊 dodge_counter_ratio（跨界核心：血影反擊）
	var riposte_def := {"hp": 200, "max_hp": 200, "mp": 50, "max_mp": 50, "atk": 40, "def": 5, "speed": 12, "dodge_chance": 0.60, "dodge_counter_ratio": 0.75, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var rip_attacker := {"hp": 400, "max_hp": 400, "mp": 0, "max_mp": 0, "atk": 20, "def": 0, "speed": 10, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var dc_triggered: int = 0
	for _ri in range(25):
		var rr: Dictionary = eng12.execute_action(rip_attacker, riposte_def, {"type": "attack"}, "realm")
		if rr.has("dodge_counter"):
			dc_triggered += 1
	_assert_true(dc_triggered > 0 and int(rip_attacker["hp"]) < 400, "閃避成功且具備 dodge_counter_ratio 時應立即反擊並扣除攻擊者血量")

	# (9) all_elem_dmg 與 3 組流派構築預設存檔遷移驗證
	var prism_b: Dictionary = tc12.compute_bonuses(["arcane_prism", "keystone_plague_weaver"])
	_assert_true(absf(float(prism_b["elem_dmg_fire"]) - 0.18) < 0.0001 and absf(float(prism_b["elem_dmg_water"]) - 0.18) < 0.0001, "all_elem_dmg 應同時累加四元素傷害加成（0.08 + 0.10 = 0.18）")

	game_state.reset_new_game()
	game_state.player["level"] = 10
	game_state.player["unspent_stat_points"] = 15
	game_state.allocate_attribute("str", 10)
	game_state.allocate_attribute("agi", 5)
	_assert_true(bool(game_state.allocate_talent_path("notable_warlord_aegis").get("ok", false)), "應可點亮跨界顯著戰神壁壘")
	var saved_p: Dictionary = game_state.save_build_preset(0, "戰盾測試")
	_assert_true(bool(saved_p.get("ok", false)), "應可儲存流派預設至槽位 0")
	var saved_t_cnt: int = (game_state.player["allocated_talents"] as Array).size()
	game_state.reset_talents()
	game_state.reset_attributes()
	_assert_eq((game_state.player["allocated_talents"] as Array).size(), 0, "重置後天賦應為 0")
	game_state.is_in_combat = true
	_assert_true(not bool(game_state.apply_build_preset(0).get("ok", true)), "戰鬥中應禁止套用流派預設")
	game_state.is_in_combat = false
	var applied_p: Dictionary = game_state.apply_build_preset(0)
	_assert_true(bool(applied_p.get("ok", false)), "非戰鬥狀態應可一鍵套用流派預設")
	_assert_eq((game_state.player["allocated_talents"] as Array).size(), saved_t_cnt, "套用流派預設應還原全部天賦點")
	_assert_eq(int(game_state.player["attributes"]["str"]), 20, "套用流派預設應還原力量配點")
	var save_dict_p: Dictionary = game_state.to_save_dict()
	game_state.reset_new_game()
	game_state.from_save_dict(save_dict_p)
	_assert_eq(str((game_state.get_build_presets()[0] as Dictionary).get("name", "")), "戰盾測試", "build_presets 應正確寫入並還原自存檔")
	game_state.from_save_dict({"schema_version": 1, "active_scene": "homeland", "player": {}, "homeland": {}, "tower": {}, "realm": {"active": false}})
	_assert_eq(game_state.get_build_presets().size(), 3, "舊存檔遷移後 get_build_presets 仍應穩定回傳 3 槽陣列")

	# ── 26. v1.13.0 5 招新武器專屬技能、翠綠『套裝』獨立稀有度、24 詞綴與 7 套裝共鳴 ──
	_assert_eq(data_db.get_all_skills().size(), 14, "skills.json v3 應包含 14 招主動技能")
	_assert_eq(data_db.get_all_sets().size(), 7, "sets.json v2 應包含 7 套裝備套裝")
	_assert_eq((data_db.affixes_data.get("affixes", []) as Array).size(), 24, "affixes.json v4 應包含 24 條詞綴")
	_assert_eq((data_db.affixes_data.get("set_items", []) as Array).size(), 8, "affixes.json v4 應包含 8 件翠綠套裝範本")
	_assert_eq(data_db.get_rarity_display_name("set"), "套裝", "set 稀有度應對應中文『套裝』")

	var lg13 := LootGenerator.new(data_db.affixes_data)
	var rng13 := RandomNumberGenerator.new()
	rng13.seed = 20261229
	var green_eq: Dictionary = lg13.generate_equipment("", 0.0, rng13, "set", 10)
	_assert_eq(str(green_eq.get("rarity", "")), "set", "指定 force_rarity=set 應產出翠綠套裝裝備")
	_assert_true(not str(green_eq.get("set_id", "")).is_empty(), "翠綠套裝裝備應帶有 set_id")
	_assert_eq((green_eq.get("affixes", []) as Array).size(), 3, "翠綠套裝應具備 2 固定詞綴＋1 隨機詞綴共 3 條")
	var set_salv_preview: Dictionary = game_state.get_salvage_preview(green_eq)
	_assert_true(int(set_salv_preview.get("gold", 0)) >= 60, "翠綠套裝分解金幣應至少為基礎 60G")

	# 批次分解保護：翠綠套裝絕不可被「分解藍白」誤刪
	game_state.reset_new_game()
	game_state.player["inventory_equipment"] = [
		{"item_id": "starter_sword", "name_zh": "白劍", "slot": "weapon", "rarity": "common", "item_level": 1, "req_level": 1, "affixes": []},
		green_eq
	]
	var salv13: Dictionary = game_state.salvage_inventory_by_max_rarity("magic")
	_assert_eq(int(salv13.get("count", 0)), 1, "批次分解藍白應只分解白劍，保留翠綠套裝")
	_assert_eq((game_state.player["inventory_equipment"] as Array).size(), 1, "翠綠套裝應安全留存於背包")

	# 測試 3 套新跨界套裝共鳴（影舞絕殺：雙影匕首＋守護鎖甲）
	game_state.reset_new_game()
	game_state.player["equipment"]["weapon"] = lg13.generate_equipment("twin_daggers", 0.0, rng13, "set", 8)
	game_state.player["equipment"]["armor"] = lg13.generate_equipment("ward_mail", 0.0, rng13, "set", 8)
	var unit_sd: Dictionary = game_state.build_player_combat_unit()
	_assert_true((unit_sd.get("active_sets", []) as Array).has("shadow_dancer_set"), "穿戴雙影匕首＋守護鎖甲應啟動『影舞絕殺』套裝")
	_assert_true(float(unit_sd.get("dodge_counter_ratio", 0.0)) >= 0.35, "影舞絕殺套裝應提供閃避反擊 +35%")
	_assert_true(game_state.get_granted_equipment_skills().has("phantom_flurry"), "裝備雙影匕首應解鎖『幻影雙連斬』專屬技能")

	# 測試 5 招新武器專屬技能的無頭戰鬥引擎機制
	var eng13 := CombatEngine.new(data_db.elements_raw, data_db.statuses_by_id, data_db.combat_balance, data_db.skills_by_id, data_db.items_by_id, rng13)
	var sk_actor := {"hp": 120, "max_hp": 220, "mp": 100, "max_mp": 100, "atk": 45, "def": 10, "speed": 12, "base_crit_chance": 0.15, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false, "skill_levels": {}}
	var sk_dummy := {"hp": 500, "max_hp": 500, "mp": 0, "max_mp": 0, "atk": 10, "def": 5, "speed": 10, "dodge_chance": 0.60, "element": "physical", "resistances": {}, "statuses": {"poison": {"stacks": 1, "duration": 2}}, "cooldowns": {}, "shield": 0, "is_guarding": false}

	# (1) 幻影雙連斬：2 段打擊
	var fl_res: Dictionary = eng13.execute_action(sk_actor, {"hp": 500, "max_hp": 500, "def": 0, "dodge_chance": 0.0, "element": "physical", "resistances": {}, "statuses": {}, "shield": 0, "is_guarding": false}, {"type": "skill", "skill_id": "phantom_flurry"}, "tower")
	_assert_eq(int(fl_res.get("hits_landed", 0)), 2, "幻影雙連斬應造成 2 段打擊")
	_assert_eq((fl_res.get("per_hit_damages", []) as Array).size(), 2, "幻影雙連斬應記錄 2 筆分段傷害")

	# (2) 穿心連矢：必中不可被閃避
	var pv_dodges: int = 0
	for _pi in range(15):
		sk_actor["cooldowns"] = {}
		sk_actor["mp"] = 100
		var pv_r: Dictionary = eng13.execute_action(sk_actor, sk_dummy, {"type": "skill", "skill_id": "piercing_volley"}, "realm")
		if bool(pv_r.get("dodged", false)):
			pv_dodges += 1
	_assert_eq(pv_dodges, 0, "穿心連矢面對 60% 閃避目標應 100% 必中")

	# (3) 奧術風暴：目標帶任意負面異常即觸發 bonus_vs_any_debuff
	sk_actor["cooldowns"] = {}
	sk_actor["mp"] = 100
	var at_target := {"hp": 500, "max_hp": 500, "def": 0, "dodge_chance": 0.0, "element": "physical", "resistances": {}, "statuses": {"poison": {"stacks": 1, "duration": 2}}, "shield": 0, "is_guarding": false}
	var at_res: Dictionary = eng13.execute_action(sk_actor, at_target, {"type": "skill", "skill_id": "arcane_tempest"}, "tower")
	_assert_eq(str(at_res.get("bonus_vs_status_triggered", "")), "any_debuff", "奧術風暴命中中毒目標應觸發 any_debuff 倍率追擊")

	# (4) 血怒狂劈：自帶額外 20% 吸血
	sk_actor["cooldowns"] = {}
	sk_actor["mp"] = 100
	sk_actor["hp"] = 100
	var cc_res: Dictionary = eng13.execute_action(sk_actor, {"hp": 500, "max_hp": 500, "def": 0, "dodge_chance": 0.0, "element": "physical", "resistances": {}, "statuses": {"armor_break": {"stacks": 1, "duration": 2}}, "shield": 0, "is_guarding": false}, {"type": "skill", "skill_id": "crimson_cleave"}, "tower")
	_assert_true(int(cc_res.get("lifesteal_healed", 0)) > 0 and str(cc_res.get("bonus_vs_status_triggered", "")) == "armor_break", "血怒狂劈應觸發自帶吸血並對破甲目標追擊")

	# (5) 壁壘盾擊：命中敵人同時獲得護盾
	sk_actor["cooldowns"] = {}
	sk_actor["mp"] = 100
	sk_actor["shield"] = 0
	var ab_res: Dictionary = eng13.execute_action(sk_actor, {"hp": 500, "max_hp": 500, "def": 0, "dodge_chance": 0.0, "element": "physical", "resistances": {}, "statuses": {}, "shield": 0, "is_guarding": false}, {"type": "skill", "skill_id": "aegis_bash"}, "tower")
	_assert_eq(int(ab_res.get("skill_shield_added", 0)), 28, "壁壘盾擊 Lv.1 命中應額外獲得 28 點護盾")
	_assert_eq(int(sk_actor.get("shield", 0)), 28, "壁壘盾擊施放後勇者護盾應增加至 28")

	# ── 27. v1.14.0 戰鬥倍速 1×/2×、固定主塔弱怪一鍵掃蕩、即時傷害預覽與 3 新奇遇／2 新詞條 ──
	game_state.reset_new_game()
	_assert_eq(game_state.get_combat_speed(), 1, "新遊戲預設戰鬥倍速應為 1×")
	_assert_eq(game_state.get_combat_speed_scale(), 1.0, "1× 戰鬥倍速係數應為 1.0")
	_assert_eq(game_state.toggle_combat_speed(), 2, "切換一次後應變為 2× 疾速")
	_assert_eq(game_state.get_combat_speed_scale(), 0.5, "2× 戰鬥倍速係數應為 0.5")
	var spd_save: Dictionary = game_state.to_save_dict()
	game_state.reset_new_game()
	game_state.from_save_dict(spd_save)
	_assert_eq(game_state.get_combat_speed(), 2, "2× 倍速設定應完整持久化與還原")
	var legacy_no_set: Dictionary = game_state.to_save_dict()
	(legacy_no_set["player"] as Dictionary).erase("settings")
	game_state.from_save_dict(legacy_no_set)
	_assert_eq(game_state.get_combat_speed(), 1, "舊存檔缺少 settings 時應安全遷移回 1×")

	# 無頭傷害預覽 preview_action_damage 測試
	var prev_atk: Dictionary = eng13.preview_action_damage(sk_actor, at_target, {"type": "attack"})
	_assert_eq(str(prev_atk.get("kind", "")), "damage", "普攻預覽類型應為 damage")
	_assert_true(int(prev_atk.get("total", 0)) >= 40, "ATK 45 對 DEF 0 目標普攻預覽應 >= 40")
	var prev_flurry: Dictionary = eng13.preview_action_damage(sk_actor, at_target, {"type": "skill", "skill_id": "phantom_flurry"})
	_assert_eq(int(prev_flurry.get("hits", 0)), 2, "幻影雙連斬預覽應回傳 2 段打擊")
	_assert_eq(int(prev_flurry.get("total", 0)), int(prev_flurry.get("per_hit", 0)) * 2, "雙段技能預覽總傷應為單段 ×2")
	var prev_tempest: Dictionary = eng13.preview_action_damage(sk_actor, at_target, {"type": "skill", "skill_id": "arcane_tempest"})
	_assert_true(bool(prev_tempest.get("bonus_triggered", false)), "奧術風暴預覽對中毒目標應顯示狀態追擊觸發")
	var prev_bash: Dictionary = eng13.preview_action_damage(sk_actor, at_target, {"type": "skill", "skill_id": "aegis_bash"})
	_assert_eq(int(prev_bash.get("shield_on_hit", 0)), 28, "壁壘盾擊預覽應回報命中護盾 +28")
	var prev_guard: Dictionary = eng13.preview_action_damage(sk_actor, at_target, {"type": "skill", "skill_id": "stone_guard"})
	_assert_eq(str(prev_guard.get("kind", "")), "support", "石膚守護預覽類型應為 support")
	_assert_true(int(prev_guard.get("shield_amount", 0)) > 0, "石膚守護預覽應回報護盾量")

	# 固定主塔弱怪一鍵掃蕩 simulate_quick_sweep 與共用勝利結算測試
	var sweep_hero := {"hp": 300, "max_hp": 300, "mp": 60, "max_mp": 60, "atk": 65, "def": 25, "speed": 14, "base_crit_chance": 0.1, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false}
	var weak_enemy := {"enemy_id": "wood_treant", "name_zh": "弱小樹妖", "is_boss": false, "hp": 50, "max_hp": 50, "atk": 12, "def": 4, "speed": 8, "element": "wood", "resistances": {}, "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false, "_def": data_db.get_enemy("wood_treant")}
	var boss_enemy := weak_enemy.duplicate(true)
	boss_enemy["is_boss"] = true
	var tough_enemy := weak_enemy.duplicate(true)
	tough_enemy["hp"] = 800
	tough_enemy["max_hp"] = 800
	tough_enemy["atk"] = 95
	var sim_ok: Dictionary = eng13.simulate_quick_sweep(sweep_hero, weak_enemy, "tower")
	_assert_true(bool(sim_ok.get("eligible", false)), "高戰力打弱小非頭目怪應符合一鍵掃蕩資格")
	_assert_true(float(sim_ok.get("hp_ratio", 0.0)) >= 0.65, "合格掃蕩勝後剩餘血量比例應 >= 65%")
	var sim_boss: Dictionary = eng13.simulate_quick_sweep(sweep_hero, boss_enemy, "tower")
	_assert_true(not bool(sim_boss.get("eligible", false)) and str(sim_boss.get("reason", "")) == "boss", "頭目怪絕對禁止一鍵掃蕩")
	var sim_tough: Dictionary = eng13.simulate_quick_sweep(sweep_hero, tough_enemy, "tower")
	_assert_true(not bool(sim_tough.get("eligible", false)), "高威脅強怪不應符合一鍵掃蕩資格")

	game_state.reset_new_game()
	var t_unit14: Dictionary = game_state.build_tower_enemy_unit({"id": "f1_e1", "enemy_id": "wood_treant"}, 1)
	var exp_before14: int = int(game_state.player.get("exp", 0))
	var settle14: Dictionary = game_state.settle_tower_enemy_victory(t_unit14, 1, "f1_e1", rng13)
	_assert_true(game_state.is_tower_flag_set(1, "defeated_enemies", "f1_e1"), "共用主塔結算應標記怪物已擊敗")
	_assert_true(int(settle14.get("exp_gain", 0)) > 0 and (int(game_state.player.get("exp", 0)) > exp_before14 or int(game_state.player.get("level", 1)) > 1), "共用主塔結算應正確發放經驗值")

	# 3 種新秘境事件房（古鍛造鐵砧、暗影試煉之鏡、鍍金秘藏祭壇）與 2 種新地圖詞條（套裝獵手、秘寶卡匣）
	var mod14_eff: Dictionary = map_dev.aggregate_effects(data_db.realm_rules, ["set_hunter", "card_vault"])
	_assert_true(float(mod14_eff.get("set_drop_bonus", 0.0)) >= 0.20, "套裝獵手刻印應聚合 set_drop_bonus >= 0.20")
	_assert_true(float(mod14_eff.get("extra_card_drop_bonus", 0.0)) >= 0.15, "秘寶卡匣刻印應聚合 extra_card_drop_bonus >= 0.15")
	_assert_eq(int(mod14_eff.get("extra_chests", 0)), 1, "秘寶卡匣刻印應額外增加 1 個寶箱")

	game_state.reset_new_game()
	game_state.start_realm_run(141414, ["set_hunter", "card_vault"])
	var ev_hero14: Dictionary = game_state.build_player_combat_unit()
	var ev_mirror := {"event_id": "shadow_mirror", "resolved": false}
	var r_mirror: Dictionary = game_state.resolve_realm_event_choice(ev_mirror, "face_shadow", ev_hero14, rng13)
	_assert_true(bool(r_mirror.get("ok", false)), "暗影試煉之鏡『直面倒影』應可成功結算")
	_assert_true(float((game_state.realm.get("run_buffs", {}) as Dictionary).get("double_strike_bonus", 0.0)) >= 0.18, "直面倒影應賦予本局疾速連擊 +18%")
	var ev_gilded := {"event_id": "gilded_shrine", "resolved": false}
	var r_gilded: Dictionary = game_state.resolve_realm_event_choice(ev_gilded, "pray_card", ev_hero14, rng13)
	_assert_true(bool(r_gilded.get("ok", false)), "鍍金秘藏祭壇『虔誠祈卡』應可成功結算")
	var pend_cards14: Dictionary = (game_state.realm.get("pending_loot", {}) as Dictionary).get("cards", {})
	var card_total14: int = 0
	for ck_v: Variant in pend_cards14.values():
		card_total14 += int(ck_v)
	_assert_true(card_total14 >= 1, "虔誠祈卡應保底產出至少 1 張臨時功能卡")
	var ev_anvil := {"event_id": "forge_anvil", "resolved": false}
	var r_anvil: Dictionary = game_state.resolve_realm_event_choice(ev_anvil, "dismantle_core", ev_hero14, rng13)
	_assert_true(bool(r_anvil.get("ok", false)), "古鍛造鐵砧『拆解爐心』應可成功結算")

	# ── 28. v1.15.0 16 項里程碑成就系統與鐵匠鋪裝備淬鍊升等（iLv +1） ──
	var ach_scr := load("res://scripts/core/achievement_system.gd") as GDScript
	_assert_true(ach_scr != null, "AchievementSystem 腳本應可載入")
	_assert_eq(data_db.get_all_achievements().size(), 16, "achievements.json 應定義 16 項里程碑成就")
	_assert_eq((ach_scr.get_categories(data_db.achievements_raw) as Array).size(), 4, "成就系統應有 4 大分類")

	game_state.reset_new_game()
	_assert_eq(game_state.get_claimable_achievement_count(), 0, "全新開局時應尚無可領取成就")
	# 模擬擊敗 1 隻怪＋啟動套裝＋累計掃蕩 5 次＋解鎖惡夢主塔
	game_state.record_stat("total_kills", 1)
	game_state.record_stat("quick_sweeps", 5)
	game_state.tower["unlocked_max_floor"] = 16
	game_state.tower["nightmare_unlocked"] = true
	_assert_true(game_state.get_claimable_achievement_count() >= 4, "達成多項里程碑後應至少有 4 項可領取成就")
	var gems_pre15: int = game_state.get_gems()
	var card_ex_pre15: int = game_state.get_craft_card_count("card_exalt_tier")
	var claim_one15: Dictionary = game_state.claim_achievement("ach_nightmare_unlock")
	_assert_true(bool(claim_one15.get("ok", false)), "達成惡夢解鎖後應可領取『惡夢覺醒』成就")
	_assert_eq(game_state.get_gems(), gems_pre15 + 35, "領取『惡夢覺醒』應發放 35 星鑽")
	_assert_eq(game_state.get_craft_card_count("card_exalt_tier"), card_ex_pre15 + 1, "領取『惡夢覺醒』應發放 1 張昇華升階卡")
	var claim_dup15: Dictionary = game_state.claim_achievement("ach_nightmare_unlock")
	_assert_true(not bool(claim_dup15.get("ok", false)), "同一成就不可重複領取")
	var claim_all15: Dictionary = game_state.claim_all_achievements()
	_assert_true(bool(claim_all15.get("ok", false)) and int(claim_all15.get("count", 0)) >= 3, "一鍵全領應一次領取其餘達成成就")
	_assert_eq(game_state.get_claimable_achievement_count(), 0, "一鍵全領後可領取數應歸零")

	# 舊存檔遷移：缺少 stats_log / claimed_achievements 時應自動補齊
	var legacy15: Dictionary = game_state.to_save_dict()
	(legacy15["player"] as Dictionary).erase("stats_log")
	(legacy15["player"] as Dictionary).erase("claimed_achievements")
	game_state.from_save_dict(legacy15)
	_assert_true(game_state.player.has("stats_log") and game_state.player.has("claimed_achievements"), "舊存檔遷移應補齊 stats_log 與 claimed_achievements")

	# 鐵匠鋪裝備淬鍊升等（iLv +1）：重算底材、保留詞綴／套裝／符文、受勇者等級上限保護
	game_state.reset_new_game()
	game_state.player["level"] = 5
	game_state.add_material("gold", 500)
	game_state.add_material("stone_chunk", 50)
	game_state.add_material("wood_log", 50)
	var eq_t15: Dictionary = lg13.generate_equipment("flame_greatsword", 0.0, rng13, "set", 2)
	eq_t15["socketed_rune"] = "rune_ember"
	var old_atk15: int = int((eq_t15.get("base_stats", {}) as Dictionary).get("atk", 0))
	var old_afs15: Array = (eq_t15.get("affixes", []) as Array).duplicate(true)
	game_state.player["inventory_equipment"] = [eq_t15]
	var t_res15: Dictionary = game_state.upgrade_equipment_level("inventory", 0)
	_assert_true(bool(t_res15.get("ok", false)), "iLv.2 裝備在勇者 Lv.5 時應可淬鍊升等")
	var up_eq15: Dictionary = t_res15["equipment"]
	_assert_eq(int(up_eq15.get("item_level", 0)), 3, "淬鍊一次後裝等應由 2 升至 3")
	_assert_true(int((up_eq15.get("base_stats", {}) as Dictionary).get("atk", 0)) > old_atk15, "淬鍊升等後底材攻擊應顯著提高")
	_assert_eq(str(up_eq15.get("rarity", "")), "set", "淬鍊升等應保留翠綠套裝稀有度")
	_assert_eq(str(up_eq15.get("socketed_rune", "")), "rune_ember", "淬鍊升等應保留鑲嵌符文")
	_assert_eq((up_eq15.get("affixes", []) as Array).size(), old_afs15.size(), "淬鍊升等應保留全部既有詞綴")
	_assert_true(int((game_state.player.get("stats_log", {}) as Dictionary).get("forge_actions", 0)) >= 1, "淬鍊升等應計入 forge_actions 成就指標")
	# 達勇者等級上限時阻擋繼續淬鍊
	game_state.upgrade_equipment_level("inventory", 0)
	game_state.upgrade_equipment_level("inventory", 0)
	var t_cap15: Dictionary = game_state.upgrade_equipment_level("inventory", 0)
	_assert_true(not bool(t_cap15.get("ok", false)), "裝備達目前勇者等級上限（Lv.5）時不可越級淬鍊")

	# ── 29. v1.16.0 敵方意圖預告、本層弱怪批次掃蕩、裝備收藏鎖定、一鍵最強配裝與圖鑑狩獵統計 ──
	var eng16 := CombatEngine.new(
		data_db.elements_raw,
		data_db.statuses_by_id,
		data_db.combat_balance,
		data_db.skills_by_id,
		data_db.items_by_id,
		rng13
	)
	var hero16 := {"hp": 220, "max_hp": 220, "mp": 60, "max_mp": 60, "atk": 65, "def": 18, "speed": 18, "shield": 0, "statuses": {}, "cooldowns": {}, "total_crit_chance": 0.15, "total_crit_multiplier": 1.6}
	var boss5_def16: Dictionary = data_db.get_enemy("boss_forest_guardian")
	var boss5_u16 := {"hp": 200, "max_hp": 200, "atk": 32, "def": 10, "speed": 10, "element": "wood", "attack_element": "wood", "shield": 0, "statuses": {}, "is_boss": true, "_def": boss5_def16, "total_crit_chance": 0.10}
	var intent_norm: Dictionary = eng16.preview_enemy_intent(boss5_u16, hero16)
	_assert_true(not bool(intent_norm.get("frozen", true)), "未冰凍頭目意圖不應為 frozen")
	_assert_true(int(intent_norm.get("expected_damage", 0)) >= 1, "敵方意圖普攻預估傷害應 >= 1")
	_assert_true(int(intent_norm.get("guard_damage", 999)) <= int(intent_norm.get("expected_damage", 0)), "防禦預估傷害應小於等於普通來傷")
	_assert_true(int(intent_norm.get("crit_damage", 0)) >= int(intent_norm.get("expected_damage", 0)), "暴擊預估傷害應大於等於普通來傷")
	_assert_true(bool(intent_norm.get("phase2_pending", false)) and int(intent_norm.get("phase2_hp_threshold", 0)) > 0, "未覺醒頭目應顯示二階血線預告")
	boss5_u16["phase2_triggered"] = true
	var intent_after_p2: Dictionary = eng16.preview_enemy_intent(boss5_u16, hero16)
	_assert_true(not bool(intent_after_p2.get("phase2_pending", true)), "已觸發二階頭目不應再顯示未覺醒預告")
	boss5_u16["statuses"] = {"freeze": {"stacks": 1, "duration": 1}}
	var intent_frz: Dictionary = eng16.preview_enemy_intent(boss5_u16, hero16)
	_assert_true(bool(intent_frz.get("frozen", false)) and int(intent_frz.get("expected_damage", -1)) == 0, "冰凍中敵人意圖應回報 frozen=true 且傷害 0")

	# 本層弱怪批次掃蕩模擬（跳過頭目與強敵，嚴守勝後剩血 >= 65%）
	var weak_e1 := {"hp": 45, "max_hp": 45, "atk": 12, "def": 3, "speed": 8, "element": "wood", "shield": 0, "statuses": {}, "is_boss": false, "_def": data_db.get_enemy("wood_treant")}
	var weak_e2 := {"hp": 55, "max_hp": 55, "atk": 14, "def": 4, "speed": 9, "element": "water", "shield": 0, "statuses": {}, "is_boss": false, "_def": data_db.get_enemy("water_slime")}
	var boss_skip := {"hp": 40, "max_hp": 40, "atk": 10, "def": 2, "speed": 8, "element": "wood", "shield": 0, "statuses": {}, "is_boss": true, "_def": boss5_def16}
	var titan_skip := {"hp": 9999, "max_hp": 9999, "atk": 999, "def": 100, "speed": 30, "element": "fire", "shield": 0, "statuses": {}, "is_boss": false, "_def": data_db.get_enemy("fire_imp")}
	var sweep_plan16: Dictionary = eng16.simulate_floor_quick_sweep(hero16, [
		{"id": "e_titan", "enemy_unit": titan_skip, "enemy_entry": {}},
		{"id": "e_boss", "enemy_unit": boss_skip, "enemy_entry": {}},
		{"id": "e_w2", "enemy_unit": weak_e2, "enemy_entry": {}},
		{"id": "e_w1", "enemy_unit": weak_e1, "enemy_entry": {}}
	], 0.65)
	_assert_eq(int(sweep_plan16.get("eligible_count", -1)), 2, "整層掃蕩應僅納入 2 隻弱怪並跳過頭目與強敵")
	_assert_true(int(sweep_plan16.get("remaining_hp", 0)) >= int(floor(220.0 * 0.65)), "整層掃蕩後剩餘 HP 應 >= 65% 安全線")
	var swept_ids16: Array = []
	for sw_v: Variant in sweep_plan16.get("swept_list", []):
		swept_ids16.append(str((sw_v as Dictionary).get("id", "")))
	_assert_true(swept_ids16.has("e_w1") and swept_ids16.has("e_w2") and not swept_ids16.has("e_boss") and not swept_ids16.has("e_titan"), "掃蕩清單應精確包含 2 隻弱怪")

	# 裝備綜合戰力評分、⭐收藏鎖定防誤賣／誤分解、一鍵最強配裝
	game_state.reset_new_game()
	game_state.player["level"] = 5
	var starter_w: Dictionary = game_state.player["equipment"]["weapon"]
	var strong_w5: Dictionary = lg13.generate_equipment("flame_greatsword", 0.0, rng13, "rare", 5)
	var over_lvl_w20: Dictionary = lg13.generate_equipment("flame_greatsword", 0.0, rng13, "unique", 20)
	var strong_a5: Dictionary = lg13.generate_equipment("sylvan_robe", 0.0, rng13, "rare", 5)
	var acc_low: Dictionary = lg13.generate_equipment("copper_ring", 0.0, rng13, "common", 1)
	var acc_mid: Dictionary = lg13.generate_equipment("emerald_pendant", 0.0, rng13, "magic", 4)
	var acc_hi: Dictionary = lg13.generate_equipment("ruby_signet", 0.0, rng13, "rare", 5)
	_assert_true(game_state.get_equipment_power_score(strong_w5) > game_state.get_equipment_power_score(starter_w), "Lv.5 稀有武器裝評應高於新手短劍")

	var fav_common: Dictionary = lg13.generate_equipment("twin_daggers", 0.0, rng13, "common", 1)
	var free_common: Dictionary = lg13.generate_equipment("twin_daggers", 0.0, rng13, "common", 1)
	game_state.player["inventory_equipment"] = [fav_common, free_common]
	var fav_on: Dictionary = game_state.toggle_equipment_favorite("inventory", 0)
	_assert_true(bool(fav_on.get("ok", false)) and bool(fav_on.get("is_favorite", false)), "toggle_equipment_favorite 應成功鎖定裝備")
	_assert_eq(game_state.sell_inventory_equipment(0), 0, "已收藏鎖定裝備不可出售")
	var fav_sv_fail: Dictionary = game_state.salvage_inventory_equipment(0, rng13)
	_assert_true(not bool(fav_sv_fail.get("ok", true)) and str(fav_sv_fail.get("error", "")) == "favorite_locked", "已收藏鎖定裝備單件分解應回傳 favorite_locked")
	_assert_eq(game_state.count_salvageable_by_max_rarity("common"), 1, "批次可分解計數應排除已收藏鎖定裝備")
	var batch_sv16: Dictionary = game_state.salvage_inventory_by_max_rarity("magic", rng13)
	_assert_true(bool(batch_sv16.get("ok", false)) and int(batch_sv16.get("count", 0)) == 1, "一鍵批次分解應僅分解未鎖定的 1 件")
	_assert_eq((game_state.player["inventory_equipment"] as Array).size(), 1, "批次分解後已收藏鎖定裝備仍應留存於背包")
	var fav_off: Dictionary = game_state.toggle_equipment_favorite("inventory", 0)
	_assert_true(bool(fav_off.get("ok", false)) and not bool(fav_off.get("is_favorite", true)), "再次呼叫 toggle_equipment_favorite 應解除鎖定")
	_assert_true(game_state.sell_inventory_equipment(0) > 0, "解除鎖定後應可正常出售")

	# 一鍵最強配裝：不裝備超等 Lv.20 裝、不遺失裝備、重複呼叫冪等、戰鬥中阻擋
	game_state.player["inventory_equipment"] = [strong_w5, over_lvl_w20, strong_a5, acc_low, acc_mid, acc_hi]
	var total_items_before: int = 2 + (game_state.player["inventory_equipment"] as Array).size()
	var auto_res1: Dictionary = game_state.auto_equip_best_gear()
	_assert_true(bool(auto_res1.get("ok", false)) and int(auto_res1.get("changed_count", 0)) == 4, "一鍵最強配裝應替換 4 個部位")
	var worn16: Dictionary = game_state.player["equipment"]
	_assert_eq(int((worn16["weapon"] as Dictionary).get("req_level", 0)), 5, "一鍵配裝應穿戴 Lv.5 稀有武器而非超等 Lv.20 武器")
	_assert_eq(str((worn16["armor"] as Dictionary).get("item_id", "")), "sylvan_robe", "一鍵配裝應穿戴最強防具")
	_assert_true(worn16["accessory_1"] != null and worn16["accessory_2"] != null, "一鍵配裝應填滿 2 格飾品")
	var worn_cnt16: int = 0
	for sk16: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
		if typeof(worn16.get(sk16, null)) == TYPE_DICTIONARY:
			worn_cnt16 += 1
	_assert_eq(worn_cnt16 + (game_state.player["inventory_equipment"] as Array).size(), total_items_before, "一鍵配裝前後裝備總件數必須完全一致")
	var auto_res2: Dictionary = game_state.auto_equip_best_gear()
	_assert_true(bool(auto_res2.get("ok", false)) and int(auto_res2.get("changed_count", -1)) == 0, "已是最佳配裝時再次一鍵配裝應回報 0 變更")
	game_state.is_in_combat = true
	var auto_blocked: Dictionary = game_state.auto_equip_best_gear()
	_assert_true(not bool(auto_blocked.get("ok", true)), "戰鬥中應阻擋一鍵最強配裝")
	game_state.is_in_combat = false

	# 圖鑑怪物狩獵統計與舊存檔遷移
	game_state.reset_new_game()
	var bsum0: Dictionary = game_state.get_bestiary_summary()
	_assert_eq(int(bsum0.get("discovered", -1)), 0, "全新開局圖鑑解鎖應為 0")
	_assert_eq(int(bsum0.get("mastered", -1)), 0, "全新開局圖鑑精通應為 0")
	var tr_u16: Dictionary = game_state.build_tower_enemy_unit({"id": "t_f1_1", "enemy_id": "wood_treant"}, 1)
	game_state.settle_tower_enemy_victory(tr_u16, 1, "t_f1_1", rng13, false)
	_assert_eq(game_state.get_enemy_kill_count("wood_treant"), 1, "主塔擊殺應累計怪物圖鑑擊殺數 +1")
	_assert_eq(int(game_state.get_bestiary_summary().get("discovered", 0)), 1, "擊殺 1 種怪物後圖鑑解鎖數應為 1")
	game_state.record_enemy_kill("wood_treant", 9)
	_assert_eq(game_state.get_enemy_kill_count("wood_treant"), 10, "累計擊殺 10 次應達精通門檻")
	_assert_eq(int(game_state.get_bestiary_summary().get("mastered", 0)), 1, "達 10 殺應計入 1 種圖鑑精通")
	var legacy16: Dictionary = game_state.to_save_dict()
	(legacy16["player"] as Dictionary).erase("bestiary_kills")
	game_state.from_save_dict(legacy16)
	_assert_true(game_state.player.has("bestiary_kills") and typeof(game_state.player["bestiary_kills"]) == TYPE_DICTIONARY, "舊存檔遷移應自動補齊 bestiary_kills 字典")

	# ── 30. v1.17.0 全套流派預設含裝備切換、裝備詞綴品質評等與秘境單局戰報／歷史戰績 ──
	game_state.reset_new_game()
	game_state.player["level"] = 10
	var bow17: Dictionary = lg13.generate_equipment("hunter_longbow", 0.0, rng13, "rare", 5)
	var mail17: Dictionary = lg13.generate_equipment("ward_mail", 0.0, rng13, "rare", 5)
	var ham17: Dictionary = lg13.generate_equipment("bastion_hammer", 0.0, rng13, "rare", 5)
	var robe17: Dictionary = lg13.generate_equipment("sylvan_robe", 0.0, rng13, "rare", 5)
	game_state.player["equipment"]["weapon"] = bow17
	game_state.player["equipment"]["armor"] = mail17
	game_state.player["inventory_equipment"] = [ham17, robe17]
	game_state.player["unlocked_skills"] = ["piercing_volley", "ember_slash", "frost_wave", "stone_guard"]
	var total_eq17: int = 2 + (game_state.player["inventory_equipment"] as Array).size()
	var save_p0: Dictionary = game_state.save_build_preset(0, "獵弓秘境")
	_assert_true(bool(save_p0.get("ok", false)), "應可儲存含裝備之流派預設 0")
	_assert_true(not str((save_p0["preset"] as Dictionary).get("gear_summary", "")).is_empty(), "流派預設應產生 gear_summary")

	# 切換成戰鎚＋法袍並存為預設 1
	_assert_true(game_state.equip_from_inventory(0), "應可穿戴堡壘戰鎚")
	_assert_true(game_state.equip_from_inventory(0), "應可穿戴森語法袍")
	game_state.player["unlocked_skills"] = ["aegis_bash", "ember_slash", "frost_wave", "stone_guard"]
	var save_p1: Dictionary = game_state.save_build_preset(1, "戰鎚主塔")
	_assert_true(bool(save_p1.get("ok", false)), "應可儲存含裝備之流派預設 1")

	# 套用預設 0：應自動換回獵弓＋鎖甲、保留總件數、並自動恢復穿心連矢！
	var app_p0: Dictionary = game_state.apply_build_preset(0)
	_assert_true(bool(app_p0.get("ok", false)), "套用預設 0 應成功")
	_assert_eq(int(app_p0.get("gear_swapped", 0)), 2, "套用預設 0 應替換武器與防具共 2 部位")
	_assert_eq((app_p0.get("gear_missing", []) as Array).size(), 0, "所有裝備皆在背包時不應有缺件")
	_assert_eq(str((game_state.player["equipment"]["weapon"] as Dictionary).get("item_id", "")), "hunter_longbow", "套用預設 0 後武器應切回獵影長弓")
	_assert_eq(str((game_state.player["equipment"]["armor"] as Dictionary).get("item_id", "")), "ward_mail", "套用預設 0 後防具應切回守護鎖甲")
	_assert_true((game_state.player["unlocked_skills"] as Array).has("piercing_volley"), "還原獵影長弓後應同步還原武器專屬技『穿心連矢』")
	_assert_eq(2 + (game_state.player["inventory_equipment"] as Array).size(), total_eq17, "流派換裝前後裝備總件數必須完全守恆")

	# 套用預設 1 → 切回戰鎚＋壁壘盾擊
	var app_p1: Dictionary = game_state.apply_build_preset(1)
	_assert_true(bool(app_p1.get("ok", false)) and str((game_state.player["equipment"]["weapon"] as Dictionary).get("item_id", "")) == "bastion_hammer", "套用預設 1 應切回堡壘戰鎚")
	_assert_true((game_state.player["unlocked_skills"] as Array).has("aegis_bash"), "套用預設 1 應還原武器專屬技『壁壘盾擊』")

	# 若背包中預設裝備被賣掉，套用預設應優雅通報缺件且保留現裝不裸奔
	var inv_keep17: Array = []
	for iv17: Variant in game_state.player["inventory_equipment"]:
		if str((iv17 as Dictionary).get("item_id", "")) != "hunter_longbow":
			inv_keep17.append(iv17)
	game_state.player["inventory_equipment"] = inv_keep17
	var app_miss: Dictionary = game_state.apply_build_preset(0)
	_assert_true(bool(app_miss.get("ok", false)) and (app_miss.get("gear_missing", []) as Array).size() == 1, "缺件時套用流派仍應成功並回報 1 件缺失")
	_assert_eq(str((game_state.player["equipment"]["weapon"] as Dictionary).get("item_id", "")), "bastion_hammer", "目標武器缺失時應保留原武器避免裸裝")

	# 裝備詞綴 Roll 百分比與品質評等（S+ / C / MAX!）
	_assert_true(absf(LootGenerator.compute_affix_roll_ratio({"value": 13, "tier_min": 13, "tier_max": 17}) - 0.0) < 0.001, "區間下限 Roll 比率應為 0.0")
	_assert_true(absf(LootGenerator.compute_affix_roll_ratio({"value": 15, "tier_min": 13, "tier_max": 17}) - 0.5) < 0.001, "區間中點 Roll 比率應為 0.5")
	_assert_true(absf(LootGenerator.compute_affix_roll_ratio({"value": 17, "tier_min": 13, "tier_max": 17}) - 1.0) < 0.001, "區間頂值 Roll 比率應為 1.0")
	_assert_true(LootGenerator.compute_affix_roll_ratio({"value": 10}) < 0.0, "無區間詞綴應回傳 -1.0")
	var rq_empty: Dictionary = LootGenerator.evaluate_equipment_roll_quality({"affixes": []})
	_assert_true(not bool(rq_empty.get("has_quality", true)) and str(rq_empty.get("grade", "")) == "-", "無詞綴白裝評等應為 '-'")
	var rq_god: Dictionary = LootGenerator.evaluate_equipment_roll_quality({
		"affixes": [
			{"id": "atk_flat", "name_zh": "鋒利", "stat": "atk", "value": 17, "is_ratio": false, "tier": 1, "tier_label": "T1", "tier_min": 13, "tier_max": 17},
			{"id": "hp_flat", "name_zh": "活力", "stat": "max_hp", "value": 42, "is_ratio": false, "tier": 1, "tier_label": "T1", "tier_min": 32, "tier_max": 42}
		]
	})
	_assert_eq(str(rq_god.get("grade", "")), "S+", "雙頂值 T1 詞綴裝備評等應為 S+")
	_assert_eq(int(rq_god.get("max_roll_count", 0)), 2, "雙頂值裝備應計為 2 條 MAX!")
	_assert_true(str(rq_god.get("divine_hint", "")).contains("近頂值"), "近頂值裝備提示應標註近頂值")
	var rq_low: Dictionary = LootGenerator.evaluate_equipment_roll_quality({
		"affixes": [
			{"id": "atk_flat", "name_zh": "鋒利", "stat": "atk", "value": 2, "is_ratio": false, "tier": 5, "tier_label": "T5", "tier_min": 2, "tier_max": 5},
			{"id": "def_flat", "name_zh": "堅盾", "stat": "def", "value": 2, "is_ratio": false, "tier": 5, "tier_label": "T5", "tier_min": 2, "tier_max": 4}
		]
	})
	_assert_eq(str(rq_low.get("grade", "")), "C", "雙底值 T5 詞綴裝備評等應為 C")
	_assert_true(str(rq_low.get("divine_hint", "")).contains("適合神聖重骰"), "低區間均值裝備應提示適合神聖重骰")
	var eq_ui17 := load("res://scripts/ui/equipment_grid_ui.gd") as GDScript
	_assert_true(str(eq_ui17.format_affix_entry({"name_zh": "鋒利", "value": 17, "is_ratio": false, "tier_label": "T1", "tier_min": 13, "tier_max": 17}, true, true)).contains("｜MAX!"), "頂值詞綴開啟 show_roll_pct 應顯示 ｜MAX!")
	_assert_true(not str(eq_ui17.format_affix_entry({"name_zh": "鋒利", "value": 17, "is_ratio": false, "tier_label": "T1", "tier_min": 13, "tier_max": 17}, true)).contains("｜MAX!"), "預設 show_roll_pct=false 應維持原格式向下相容")

	# 秘境單局戰報統計、新紀錄判定、最近 5 場歷史戰績與舊存檔遷移
	game_state.reset_new_game()
	game_state.start_realm_run(17001, ["blood_bounty"])
	game_state.record_realm_run_stat("kills", 5)
	game_state.record_realm_run_stat("elites_slain", 2)
	game_state.record_realm_run_stat("gold_bosses_slain", 1)
	game_state.record_realm_run_stat("events_resolved", 2)
	game_state.record_realm_run_stat("chests_opened", 3)
	game_state.record_realm_run_stat("turns_taken", 24)
	game_state.record_realm_run_stat("exp_earned", 180)
	game_state.record_realm_run_stat("gems_earned", 15)
	game_state.advance_realm_next_floor()
	game_state.advance_realm_next_floor()
	game_state.add_realm_pending_equipment(lg13.generate_equipment("flame_greatsword", 0.0, rng13, "set", 4))
	var sum17: Dictionary = game_state.settle_realm_exit("clear")
	_assert_true(bool(sum17.get("is_new_floor_record", false)), "首次通關 3F 應標記 is_new_floor_record=true")
	var rs17: Dictionary = sum17.get("run_stats", {})
	_assert_eq(int(rs17.get("max_floor_reached", 0)), 3, "戰報最深層數應為 3")
	_assert_eq(int(rs17.get("kills", 0)), 5, "戰報擊殺數應為 5")
	_assert_eq(int(rs17.get("gold_bosses_slain", 0)), 1, "戰報小黃王擊殺數應為 1")
	_assert_eq((sum17.get("kept_equipment_preview", []) as Array).size(), 1, "戰報應包含帶回裝備預覽列表")
	var rec17: Dictionary = game_state.player.get("realm_records", {})
	_assert_eq(int(rec17.get("total_runs", 0)), 1, "歷史戰績總場次應為 1")
	_assert_eq(int(rec17.get("clears", 0)), 1, "歷史通關次數應為 1")
	_assert_eq(int(rec17.get("best_floor", 0)), 3, "歷史最高層應為 3")
	_assert_eq(int(rec17.get("most_kills_in_run", 0)), 5, "單場最多擊殺應為 5")
	for r_i in range(6):
		game_state.start_realm_run(17010 + r_i)
		game_state.settle_realm_exit("retreat" if (r_i % 2 == 0) else "death")
	var rec17_after: Dictionary = game_state.player.get("realm_records", {})
	_assert_eq(int(rec17_after.get("total_runs", 0)), 7, "連續 7 場後總場次應為 7")
	_assert_eq((rec17_after.get("recent_runs", []) as Array).size(), 5, "歷史戰績列表應自動截斷保留最新 5 場")
	var legacy17: Dictionary = game_state.to_save_dict()
	(legacy17["player"] as Dictionary).erase("realm_records")
	(legacy17["realm"] as Dictionary).erase("run_stats")
	game_state.from_save_dict(legacy17)
	_assert_true(game_state.player.has("realm_records") and game_state.realm.has("run_stats"), "舊存檔遷移應自動補齊 realm_records 與 realm.run_stats")

	# ── 31. v1.18.0 主標題多存檔槽、秘境 20F 解鎖、每 5 層檢查點、破防承傷清掃、三階天賦、重平衡與 8 階段新手引導 ──
	# (1) SaveManager 3 存檔槽獨立讀寫、摘要與清理
	var prev_slot18: int = save_mgr.active_slot
	for s_clr in range(int(save_mgr.SLOT_COUNT)):
		save_mgr.delete_slot(s_clr)
	_assert_true(not save_mgr.has_any_save(), "清空三槽後 has_any_save 應為 false")
	game_state.reset_new_game()
	game_state.player["level"] = 4
	game_state.tower["unlocked_max_floor"] = 7
	_assert_true(save_mgr.save_slot(0), "應可寫入存檔槽 1")
	game_state.reset_new_game()
	game_state.player["level"] = 12
	game_state.tower["nightmare_unlocked"] = true
	game_state.player["best_realm_floor"] = 16
	_assert_true(save_mgr.save_slot(2), "應可寫入存檔槽 3")
	_assert_true(save_mgr.has_any_save(), "寫入槽位後 has_any_save 應為 true")
	_assert_eq(save_mgr.find_first_empty_slot(), 1, "槽 1 與槽 3 有檔時首個空槽應為索引 1（槽 2）")
	var sum_s0: Dictionary = save_mgr.get_slot_summary(0)
	var sum_s1: Dictionary = save_mgr.get_slot_summary(1)
	var sum_s2: Dictionary = save_mgr.get_slot_summary(2)
	_assert_true(bool(sum_s0.get("exists", false)) and int(sum_s0.get("level", 0)) == 4 and int(sum_s0.get("tower_max_floor", 0)) == 7, "槽 1 摘要應精確反映 Lv.4 與 7F")
	_assert_true(not bool(sum_s1.get("exists", true)), "槽 2 摘要應為空")
	_assert_true(bool(sum_s2.get("exists", false)) and int(sum_s2.get("level", 0)) == 12 and bool(sum_s2.get("nightmare_unlocked", false)) and int(sum_s2.get("best_realm_floor", 0)) == 16, "槽 3 摘要應精確反映通關 20F 與秘境 16F")
	_assert_true(save_mgr.load_slot(0) and int(game_state.player.get("level", 0)) == 4, "讀取槽 1 應還原 Lv.4")
	_assert_true(save_mgr.load_slot(2) and int(game_state.player.get("level", 0)) == 12, "讀取槽 3 應還原 Lv.12")
	for s_clr2 in range(int(save_mgr.SLOT_COUNT)):
		save_mgr.delete_slot(s_clr2)
	save_mgr.set_active_slot(prev_slot18)

	# (2) 隨機秘境 20F 通關解鎖門檻
	game_state.reset_new_game()
	_assert_true(not game_state.is_realm_unlocked(), "新開局尚未通關主塔 20F 時隨機秘境應為鎖定狀態")
	var router18: Node = root.get_node_or_null("SceneRouter")
	_assert_true(router18 != null, "SceneRouter Autoload 應存在")
	_assert_true(not bool(router18.enter_new_realm(18001)), "未通關 20F 時 SceneRouter.enter_new_realm 應阻擋進入並回傳 false")
	game_state.unlock_tower_nightmare()
	_assert_true(game_state.is_realm_unlocked(), "擊敗主塔 20F（unlock_tower_nightmare）後隨機秘境應正式解鎖")

	# (3) 秘境每 5 層起跳檢查點（1F / 5F / 10F / 15F / 20F…）
	game_state.reset_new_game()
	game_state.unlock_tower_nightmare()
	_assert_eq(game_state.get_available_realm_start_floors(), [1] as Array[int], "未曾進秘境時僅可選 1F 起跳")
	_assert_eq(game_state.get_next_realm_checkpoint_floor(), 5, "下一個秘境檢查點應為 5F")
	game_state.player["best_realm_floor"] = 12
	_assert_eq(game_state.get_available_realm_start_floors(), [1, 5, 10] as Array[int], "歷史最高 12F 時應解鎖 1F/5F/10F 起跳")
	_assert_eq(game_state.get_next_realm_checkpoint_floor(), 15, "最高 12F 時下一個檢查點應為 15F")
	_assert_eq(game_state.sanitize_realm_start_floor(15), 10, "請求未解鎖的 15F 應安全退回最高已解鎖檢查點 10F")
	game_state.player["best_realm_floor"] = 20
	_assert_eq(game_state.get_available_realm_start_floors(), [1, 5, 10, 15, 20] as Array[int], "歷史最高 20F 時應解鎖 1/5/10/15/20F 起跳")
	game_state.start_realm_run(18010, [], 15)
	_assert_eq(int(game_state.realm.get("floor_index", 0)), 15, "選擇 15F 起跳時 realm.floor_index 應直接為 15")
	_assert_eq(int(game_state.realm.get("start_floor", 0)), 15, "選擇 15F 起跳時 realm.start_floor 應為 15")
	var rg18 := RealmGenerator.new(data_db.realm_rules, data_db.enemies_by_id, data_db.combat_balance)
	var f1_gen18: Dictionary = rg18.generate_floor(18010, 1, {"fire": 10})
	var f15_gen18: Dictionary = rg18.generate_floor(18010, 15, {"fire": 10})
	var avg_hp1: int = int(((f1_gen18["enemies"] as Array)[0] as Dictionary).get("max_hp", 1))
	var avg_hp15: int = int(((f15_gen18["enemies"] as Array)[0] as Dictionary).get("max_hp", 1))
	_assert_true(avg_hp15 > avg_hp1 * 2, "15F 起跳生成的怪物強度應遠高於 1F")

	# (4) 破防＋可承受傷害扣除清掃規則（simulate_quick_sweep & simulate_floor_quick_sweep）
	var eng18 := CombatEngine.new(
		data_db.elements_raw,
		data_db.statuses_by_id,
		data_db.combat_balance,
		data_db.skills_by_id,
		data_db.items_by_id,
		rng13
	)
	# Case A: 攻擊 <= 敵防（未破防），即便血量超高也不可清掃
	var no_pierce_hero := {"hp": 500, "max_hp": 500, "mp": 50, "max_mp": 50, "atk": 15, "def": 30, "speed": 10, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0}
	var high_def_e := {"hp": 20, "max_hp": 20, "atk": 5, "def": 15, "speed": 8, "element": "earth", "is_boss": false, "statuses": {}, "cooldowns": {}, "shield": 0, "_def": data_db.get_enemy("earth_golem")}
	var sim_np: Dictionary = eng18.simulate_quick_sweep(no_pierce_hero, high_def_e, "tower")
	_assert_true(not bool(sim_np.get("eligible", true)) and str(sim_np.get("reason", "")) == "cannot_pierce_def", "攻擊 <= 敵防未破防時應回傳 cannot_pierce_def 禁止清掃")
	# Case B: 攻擊 > 敵防，且防禦 < 敵攻，但血量足夠承受扣除並存活 → 應可清掃且回報精確 hp_cost
	var pierce_survive_hero := {"hp": 120, "max_hp": 200, "mp": 50, "max_mp": 50, "atk": 35, "def": 10, "speed": 10, "element": "physical", "statuses": {}, "cooldowns": {}, "shield": 0}
	var mid_atk_e := {"hp": 90, "max_hp": 90, "atk": 30, "def": 10, "speed": 8, "element": "wood", "is_boss": false, "statuses": {}, "cooldowns": {}, "shield": 0, "_def": data_db.get_enemy("wood_treant")}
	var sim_surv: Dictionary = eng18.simulate_quick_sweep(pierce_survive_hero, mid_atk_e, "tower")
	_assert_true(bool(sim_surv.get("eligible", false)) and bool(sim_surv.get("enemy_pierces_hero", false)) and int(sim_surv.get("hp_cost", 0)) > 0 and int(sim_surv.get("remaining_hp", 0)) >= 1, "破防且防低於敵攻但血量足夠承受扣血時應允許清掃")
	# Case C: 攻擊 > 敵防，但防禦 < 敵攻且當前血量不足承受傷害扣除 → 應禁止清掃（cannot_survive_damage）
	var low_hp_hero := pierce_survive_hero.duplicate(true)
	low_hp_hero["hp"] = 25
	var sim_die: Dictionary = eng18.simulate_quick_sweep(low_hp_hero, mid_atk_e, "tower")
	_assert_true(not bool(sim_die.get("eligible", true)) and str(sim_die.get("reason", "")) == "cannot_survive_damage", "防低於敵攻且血量不足承受扣血時應回傳 cannot_survive_damage 禁止清掃")
	# Case D: 整層連續清掃不會掃死玩家（血量精準介於 1 隻扣血與 2 隻扣血之間 → 必只納入 1 隻並確保剩血 >= 1）
	var single_cost18: int = int(sim_surv.get("hp_cost", 60))
	var batch_hero18 := pierce_survive_hero.duplicate(true)
	batch_hero18["hp"] = single_cost18 + max(1, int(single_cost18 / 2))
	batch_hero18["max_hp"] = max(200, int(batch_hero18["hp"]))
	var unpierce_e := high_def_e.duplicate(true)
	unpierce_e["def"] = 40
	var batch_plan18: Dictionary = eng18.simulate_floor_quick_sweep(batch_hero18, [
		{"id": "m1", "enemy_unit": mid_atk_e.duplicate(true), "enemy_entry": {}},
		{"id": "m2", "enemy_unit": mid_atk_e.duplicate(true), "enemy_entry": {}},
		{"id": "m_np", "enemy_unit": unpierce_e, "enemy_entry": {}}
	])
	_assert_true(int(batch_plan18.get("eligible_count", 0)) == 1 and int(batch_plan18.get("remaining_hp", 0)) >= 1, "整層連續清掃應依剩餘血量承傷上限只納入 1 隻並確保剩血 >= 1")

	# (5) 三階天賦樹（小天賦／中天賦／大天賦）與重平衡開局 1F 可通關檢驗
	var tc18 := TalentCalc.new(data_db.talent_tree_data)
	_assert_eq(tc18.get_tier_display_name("minor"), "小天賦", "minor 階級名稱應為小天賦")
	_assert_eq(tc18.get_tier_display_name("notable"), "中天賦", "notable 階級名稱應為中天賦")
	_assert_eq(tc18.get_tier_display_name("keystone"), "大天賦", "keystone 階級名稱應為大天賦")
	var t_counts18: Dictionary = tc18.get_tier_counts()
	_assert_true(int(t_counts18.get("minor", 0)) >= 20 and int(t_counts18.get("notable", 0)) >= 15 and int(t_counts18.get("keystone", 0)) == 9, "天賦星盤應明確劃分為小／中／大三階節點")
	var atk2_eff18: Dictionary = tc18.get_node_def("atk_2").get("effects", {})
	var agi1_eff18: Dictionary = tc18.get_node_def("agi_1").get("effects", {})
	_assert_true(absf(float(atk2_eff18.get("damage_bonus_ratio", 0.0)) - 0.02) < 0.0001, "小天賦 atk_2 應收斂為總傷 +2%")
	_assert_true(absf(float(agi1_eff18.get("crit_chance_increased_ratio", 0.0)) - 0.10) < 0.0001, "中天賦 agi_1 應提供暴擊率相對 +10%")
	# 開局 Lv.1 勇者對 1F 樹妖應仍可穩過不卡死
	game_state.reset_new_game()
	var lv1_hero18: Dictionary = game_state.build_player_combat_unit()
	var f1_treant18: Dictionary = game_state.build_tower_enemy_unit({"id": "f1_chk", "enemy_id": "wood_treant"}, 1)
	var f1_sim18: Dictionary = eng18.simulate_quick_sweep(lv1_hero18, f1_treant18, "tower")
	_assert_true(bool(f1_sim18.get("can_win", false)) and int(f1_sim18.get("remaining_hp", 0)) >= 50, "重平衡後 Lv.1 初始勇者打 1F 樹妖仍應可穩過且剩餘健康血量")

	# (6) 資料驅動 8 階段新手冒險引導系統（TutorialGuide）與舊存檔遷移
	_assert_eq((data_db.tutorial_quests_raw.get("steps", []) as Array).size(), 8, "tutorial_quests.json 應定義 8 階段冒險引導")
	game_state.reset_new_game()
	var tut_init: Dictionary = game_state.get_tutorial_status()
	_assert_eq(str((tut_init.get("current_step", {}) as Dictionary).get("id", "")), "tut_visit_forge", "新局首個引導步驟應為 tut_visit_forge")
	_assert_true(not bool((tut_init.get("current_step", {}) as Dictionary).get("claimable", true)), "未開啟鐵匠鋪前不可領取第一步獎勵")
	game_state.mark_tutorial_flag("visited_forge", true)
	var tut_ready: Dictionary = game_state.get_tutorial_status()
	_assert_true(bool((tut_ready.get("current_step", {}) as Dictionary).get("claimable", false)), "開啟鐵匠鋪後第一步應變為可領取")
	var gold_pre_tut: int = int(game_state.player["materials"]["gold"])
	var tut_claim_res: Dictionary = game_state.claim_tutorial_step("tut_visit_forge")
	_assert_true(bool(tut_claim_res.get("ok", false)), "應可成功領取第一步冒險引導獎勵")
	_assert_eq(int(game_state.player["materials"]["gold"]), gold_pre_tut + 35, "第一步引導應發放 35 金幣")
	_assert_true(not bool(game_state.claim_tutorial_step("tut_visit_forge").get("ok", true)), "同一引導步驟不可重複領取")
	var tut_step2: Dictionary = game_state.get_tutorial_status()
	_assert_eq(str((tut_step2.get("current_step", {}) as Dictionary).get("id", "")), "tut_first_tower_kill", "領取第 1 步後應推進至第 2 步 tut_first_tower_kill")
	game_state.set_tutorial_hidden(true)
	_assert_true(bool(game_state.get_tutorial_status().get("hidden", false)), "隱藏冒險引導後 hidden 應為 true")
	var legacy18: Dictionary = game_state.to_save_dict()
	(legacy18["player"] as Dictionary).erase("tutorial_progress")
	game_state.from_save_dict(legacy18)
	_assert_true(game_state.player.has("tutorial_progress"), "舊存檔遷移應自動補齊 tutorial_progress")

	# 32. v1.19.0：裝備即時比對、背包智慧排序、批次分解精準預覽、主塔 20F 通關榮耀總覽與秘境奇遇裝備回傳
	var lg19 := LootGenerator.new(data_db.affixes_data)
	var rng19 := RandomNumberGenerator.new()
	rng19.seed = 11900
	game_state.reset_new_game()
	game_state.player["level"] = 10

	# (1) compare_equipment_against_equipped：武器升級／降級、等級不足鎖定、飾品自動比對空槽／較弱槽
	var worn_sword19: Dictionary = lg19.generate_equipment("starter_sword", 0.0, rng19, "common", 1)
	var strong_gs19: Dictionary = lg19.generate_equipment("flame_greatsword", 0.5, rng19, "rare", 8)
	var over_lvl_gs19: Dictionary = lg19.generate_equipment("flame_greatsword", 0.5, rng19, "rare", 15)
	var weak_ring19: Dictionary = lg19.generate_equipment("copper_ring", 0.0, rng19, "common", 1)
	var strong_ring19: Dictionary = lg19.generate_equipment("ruby_signet", 0.4, rng19, "rare", 6)
	var eq_map19 := {"weapon": strong_gs19, "armor": null, "accessory_1": null, "accessory_2": null}
	var cmp_down: Dictionary = LootGenerator.compare_equipment_against_equipped(worn_sword19, eq_map19, data_db.items_by_id, 10)
	_assert_true(bool(cmp_down.get("valid", false)) and not bool(cmp_down.get("is_upgrade", true)) and float(cmp_down.get("score_delta", 0.0)) < 0.0, "低裝評武器比對高裝評武器時應判定為降級 (score_delta < 0)")
	var eq_map19b := {"weapon": worn_sword19, "armor": null, "accessory_1": null, "accessory_2": null}
	var cmp_up: Dictionary = LootGenerator.compare_equipment_against_equipped(strong_gs19, eq_map19b, data_db.items_by_id, 10)
	_assert_true(bool(cmp_up.get("is_upgrade", false)) and float(cmp_up.get("score_delta", 0.0)) > 0.0 and bool(cmp_up.get("can_equip_now", false)), "高裝評可穿戴武器比對初始短劍時應判定為升級且可穿戴")
	var cmp_lock: Dictionary = LootGenerator.compare_equipment_against_equipped(over_lvl_gs19, eq_map19b, data_db.items_by_id, 10)
	_assert_true(not bool(cmp_lock.get("can_equip_now", true)) and int(cmp_lock.get("req_level", 1)) == 15, "需求等級高於角色等級時 can_equip_now 應為 false")
	var cmp_acc_empty: Dictionary = LootGenerator.compare_equipment_against_equipped(weak_ring19, eq_map19b, data_db.items_by_id, 10)
	_assert_true(str(cmp_acc_empty.get("target_slot", "")) == "accessory_1" and bool(cmp_acc_empty.get("is_upgrade", false)), "飾品1為空時應自動比對空槽 accessory_1 並標記升級")
	var eq_map19c := {"weapon": worn_sword19, "armor": null, "accessory_1": strong_ring19, "accessory_2": weak_ring19}
	var cmp_acc_weak: Dictionary = LootGenerator.compare_equipment_against_equipped(strong_ring19, eq_map19c, data_db.items_by_id, 10)
	_assert_eq(str(cmp_acc_weak.get("target_slot", "")), "accessory_2", "雙飾品皆已穿戴時應自動比對裝評較弱的 accessory_2")

	# (2) sort_equipment_indices：5 種排序模式皆回傳正確排列且絕不更動原陣列
	var sort_inv19: Array = [
		lg19.generate_equipment("starter_sword", 0.0, rng19, "common", 2),
		lg19.generate_equipment("flame_greatsword", 0.6, rng19, "unique", 10),
		lg19.generate_equipment("copper_ring", 0.2, rng19, "magic", 14),
		lg19.generate_equipment("ward_mail", 0.4, rng19, "rare", 6),
		lg19.generate_equipment("sylvan_robe", 0.5, rng19, "set", 8)
	]
	var orig_first_uid: String = str((sort_inv19[0] as Dictionary).get("uid", ""))
	var idx_def: Array[int] = LootGenerator.sort_equipment_indices(sort_inv19, data_db.items_by_id, "default")
	_assert_eq(idx_def, [0, 1, 2, 3, 4] as Array[int], "default 排序應維持原始順序 0..4")
	for smode: String in ["power_desc", "quality_desc", "ilvl_desc", "rarity_desc"]:
		var s_idxs: Array[int] = LootGenerator.sort_equipment_indices(sort_inv19, data_db.items_by_id, smode)
		_assert_eq(s_idxs.size(), 5, "排序模式 %s 應保留全部 5 個索引" % smode)
		var uniq_check := {}
		for xi: int in s_idxs:
			uniq_check[xi] = true
		_assert_eq(uniq_check.size(), 5, "排序模式 %s 索引不可重複" % smode)
		for k in range(s_idxs.size() - 1):
			var ea: Dictionary = sort_inv19[s_idxs[k]]
			var eb: Dictionary = sort_inv19[s_idxs[k + 1]]
			if smode == "power_desc":
				_assert_true(LootGenerator.compute_equipment_power_score(ea, data_db.get_item(str(ea["item_id"]))) >= LootGenerator.compute_equipment_power_score(eb, data_db.get_item(str(eb["item_id"]))), "power_desc 應嚴格遞減")
			elif smode == "ilvl_desc":
				_assert_true(int(ea["item_level"]) >= int(eb["item_level"]), "ilvl_desc 應嚴格遞減")
			elif smode == "quality_desc":
				_assert_true(float(LootGenerator.evaluate_equipment_roll_quality(ea)["score_pct"]) >= float(LootGenerator.evaluate_equipment_roll_quality(eb)["score_pct"]), "quality_desc 應嚴格遞減")
			elif smode == "rarity_desc":
				var rmap := {"unique": 5, "set": 4, "rare": 3, "magic": 2, "common": 1}
				_assert_true(int(rmap[str(ea["rarity"])]) >= int(rmap[str(eb["rarity"])]), "rarity_desc 應嚴格遞減")
	_assert_eq(str((sort_inv19[0] as Dictionary).get("uid", "")), orig_first_uid, "sort_equipment_indices 不可異動原背包陣列順序")

	# (3) preview_salvage_batch 與實際 salvage_inventory_by_max_rarity 完全吻合且保護收藏／高階裝
	var fav_common19: Dictionary = lg19.generate_equipment("starter_sword", 0.0, rng19, "common", 1)
	fav_common19["is_favorite"] = true
	game_state.player["inventory_equipment"] = [
		lg19.generate_equipment("starter_sword", 0.0, rng19, "common", 3),
		fav_common19,
		lg19.generate_equipment("copper_ring", 0.1, rng19, "magic", 5),
		lg19.generate_equipment("flame_greatsword", 0.4, rng19, "rare", 6),
		lg19.generate_equipment("sylvan_robe", 0.5, rng19, "set", 6),
		lg19.generate_equipment("element_blade", 0.6, rng19, "unique", 6)
	]
	var prev_m19: Dictionary = game_state.preview_salvage_batch("magic")
	_assert_eq(int(prev_m19.get("count", 0)), 2, "preview_salvage_batch(magic) 應只納入 2 件未上鎖藍白裝")
	_assert_eq(int(prev_m19.get("skipped_favorites", 0)), 1, "應統計略過 1 件收藏鎖定裝")
	_assert_eq(int(prev_m19.get("skipped_protected", 0)), 3, "應統計保護 3 件黃／綠／橘高階裝")
	var gold_pre19: int = int(game_state.player["materials"]["gold"])
	var stone_pre19: int = int(game_state.player["materials"]["stone_chunk"])
	var actual_sv19: Dictionary = game_state.salvage_inventory_by_max_rarity("magic", rng19)
	_assert_eq(int(actual_sv19.get("count", 0)), int(prev_m19.get("count", 0)), "預覽分解件數應與實際分解完全一致")
	_assert_eq(int(game_state.player["materials"]["gold"]) - gold_pre19, int(prev_m19.get("gold", 0)), "預覽金幣收益應與實際入帳完全一致")
	_assert_eq(int(game_state.player["materials"]["stone_chunk"]) - stone_pre19, int(prev_m19.get("stone_chunk", 0)), "預覽石材收益應與實際入帳完全一致")

	# (4) 主塔 20F 首通／重複通關旗標、惡夢裝備掉落回傳與 build_tower_clear_summary
	game_state.reset_new_game()
	var monarch20_u: Dictionary = game_state.build_tower_enemy_unit({"id": "t20_boss", "enemy_id": "boss_cavern_monarch"}, 20)
	var clr_res1: Dictionary = game_state.settle_tower_enemy_victory(monarch20_u, 20, "t20_boss_1", rng19, false)
	_assert_true(bool(clr_res1.get("cleared_tower_20f", false)) and bool(clr_res1.get("first_tower_20f_clear", false)), "首通 20F 穹岩古王應回傳 cleared_tower_20f=true 且 first_tower_20f_clear=true")
	var clr_res2: Dictionary = game_state.settle_tower_enemy_victory(monarch20_u, 20, "t20_boss_2", rng19, false)
	_assert_true(bool(clr_res2.get("cleared_tower_20f", false)) and not bool(clr_res2.get("first_tower_20f_clear", true)), "重複通關普通 20F 時 first_tower_20f_clear 應為 false")
	var clr_sum19: Dictionary = game_state.build_tower_clear_summary(false, true)
	_assert_true(bool(clr_sum19.get("realm_unlocked", false)) and int(clr_sum19.get("relic_count", 0)) >= 1 and clr_sum19.has("active_keystones") and clr_sum19.has("bestiary_discovered"), "build_tower_clear_summary 應包含完整通關榮耀與終局解鎖資訊")
	game_state.set_tower_difficulty("nightmare")
	var nm_boss20_u: Dictionary = game_state.build_tower_enemy_unit({"id": "nm20_boss", "enemy_id": "boss_cavern_monarch"}, 20)
	var nm_clr_res: Dictionary = game_state.settle_tower_enemy_victory(nm_boss20_u, 20, "nm20_boss_1", rng19, false)
	_assert_true(not (nm_clr_res.get("dropped_equipment", {}) as Dictionary).is_empty(), "惡夢 20F 頭目必掉裝備並回傳非空 dropped_equipment")

	# (5) 秘境奇遇事件裝備回傳 dropped_equipment
	game_state.start_realm_run(11901, [], 1)
	var ev_entry19 := {"event_id": "cursed_altar", "resolved": false, "cell": [2, 2]}
	var ev_hero19: Dictionary = game_state.build_player_combat_unit()
	var ev_res19: Dictionary = game_state.resolve_realm_event_choice(ev_entry19, "blood_gear", ev_hero19, rng19)
	_assert_true(bool(ev_res19.get("ok", false)) and not (ev_res19.get("dropped_equipment", {}) as Dictionary).is_empty(), "秘境奇遇獲得裝備時應於回傳字典帶出 dropped_equipment")

	# 33. v1.20.0：跨屬性元素反應、元素護盾破盾、蓄力預告／斷招／完美格擋、秘境局內聖印與家園懸賞板
	var rng20 := RandomNumberGenerator.new()
	rng20.seed = 20261230
	var eng20 := CombatEngine.new(data_db.elements_raw, data_db.statuses_by_id, data_db.combat_balance, data_db.skills_by_id, data_db.items_by_id, rng20)

	# (1) 4 大跨屬性元素反應 + preview_elemental_reaction + 反應回魔／減CD
	var hero20 := {"name_zh": "勇者", "hp": 180, "max_hp": 220, "mp": 40, "max_mp": 100, "atk": 40, "def": 16, "speed": 14, "element": "physical", "attack_element": "physical", "dodge_chance": 0.0, "disable_crit": true, "statuses": {}, "cooldowns": {"solar_burst": 3}, "reaction_damage_bonus": 0.45, "reaction_refund_mp": 8, "reaction_cd_reduce": 1}
	var tgt_wf := {"name_zh": "毒靶", "hp": 500, "max_hp": 500, "atk": 10, "def": 8, "speed": 8, "element": "wood", "dodge_chance": 0.0, "statuses": {"poison": {"stacks": 2, "duration": 3, "source_atk": 10}}}
	var prev_wf: Dictionary = eng20.preview_elemental_reaction("fire", tgt_wf, "burn")
	_assert_eq(str(prev_wf.get("id", "")), "wildfire", "火攻帶毒目標應預覽爆燃（wildfire）")
	var act_wf: Dictionary = eng20.execute_action(hero20, tgt_wf, {"type": "skill", "skill_id": "ember_slash"}, "tower")
	_assert_true(act_wf.has("elemental_reaction"), "ember_slash 攻擊中毒目標應觸發爆燃反應")
	var rxn_wf: Dictionary = act_wf.get("elemental_reaction", {})
	_assert_eq(str(rxn_wf.get("id", "")), "wildfire", "觸發的反應 id 應為 wildfire")
	_assert_true(int(rxn_wf.get("bonus_damage", 0)) >= 20, "爆燃應造成額外真實爆傷且受 reaction_damage_bonus 強化")
	_assert_true(int(rxn_wf.get("refund_mp", 0)) == 8 and bool(rxn_wf.get("cd_reduced", false)), "奧術迴響聖印應使反應回魔 8 並縮減冷卻")
	_assert_eq(int(hero20["cooldowns"].get("solar_burst", 9)), 1, "reaction_cd_reduce(-1) 與回合末冷卻遞減(-1) 應使 solar_burst CD 由 3 降至 1")
	_assert_true((tgt_wf["statuses"] as Dictionary).has("burn") and not (tgt_wf["statuses"] as Dictionary).has("poison"), "爆燃應消耗毒層並殘留燃燒")

	var hero20_vap := hero20.duplicate(true)
	hero20_vap["mp"] = 80
	var tgt_vap := {"name_zh": "燃靶", "hp": 500, "max_hp": 500, "atk": 10, "def": 8, "speed": 8, "element": "fire", "dodge_chance": 0.0, "statuses": {"burn": {"stacks": 2, "duration": 2, "source_atk": 10}}}
	var act_vap: Dictionary = eng20.execute_action(hero20_vap, tgt_vap, {"type": "skill", "skill_id": "frost_wave"}, "tower")
	_assert_eq(str((act_vap.get("elemental_reaction", {}) as Dictionary).get("id", "")), "vaporize", "水技打燃燒目標應觸發蒸發（vaporize）")
	_assert_true((tgt_vap["statuses"] as Dictionary).has("armor_break"), "蒸發反應應附加破甲（armor_break）")

	# 蔓生：保留 freeze + disable_hp_regen 時轉為護盾
	var hero20_bl := hero20.duplicate(true)
	hero20_bl["mp"] = 80
	hero20_bl["hp"] = 100
	hero20_bl["shield"] = 0
	hero20_bl["disable_hp_regen"] = true
	var tgt_bl := {"name_zh": "凍靶", "hp": 500, "max_hp": 500, "atk": 10, "def": 8, "speed": 8, "element": "water", "dodge_chance": 0.0, "statuses": {"freeze": {"stacks": 1, "duration": 1, "source_atk": 10}}}
	var act_bl: Dictionary = eng20.execute_action(hero20_bl, tgt_bl, {"type": "skill", "skill_id": "thorn_dart"}, "tower")
	var rxn_bl: Dictionary = act_bl.get("elemental_reaction", {})
	_assert_eq(str(rxn_bl.get("id", "")), "bloom", "木技打冰凍目標應觸發蔓生（bloom）")
	_assert_true((tgt_bl["statuses"] as Dictionary).has("freeze"), "蔓生必須保留冰凍狀態不消耗")
	_assert_true(int(rxn_bl.get("healed_hp", 0)) == 0 and int(rxn_bl.get("shield_added", 0)) > 0, "禁回血時蔓生治療應轉為護盾")
	_assert_true((tgt_bl["statuses"] as Dictionary).has("weaken"), "蔓生應附加虛弱（weaken）")

	# 結晶：土技打冰凍目標獲得結晶護盾且保留 freeze，並額外削盾 +2
	var hero20_cr := hero20.duplicate(true)
	hero20_cr["mp"] = 80
	hero20_cr["shield"] = 0
	var tgt_cr := {"name_zh": "盾靶", "hp": 500, "max_hp": 500, "atk": 10, "def": 8, "speed": 8, "element": "water", "barrier_element": "water", "barrier_max": 4, "barrier_points": 4, "dodge_chance": 0.0, "statuses": {"freeze": {"stacks": 1, "duration": 1, "source_atk": 10}}}
	var act_cr: Dictionary = eng20.execute_action(hero20_cr, tgt_cr, {"type": "skill", "skill_id": "quake_slam"}, "tower")
	var rxn_cr: Dictionary = act_cr.get("elemental_reaction", {})
	_assert_eq(str(rxn_cr.get("id", "")), "crystallize", "土技打冰凍目標應觸發結晶（crystallize）")
	_assert_true(int(rxn_cr.get("shield_added", 0)) >= 16 and (tgt_cr["statuses"] as Dictionary).has("freeze"), "結晶應賦予護盾並保留冰凍")
	_assert_true(int((act_cr.get("barrier_break", {}) as Dictionary).get("shred", 0)) >= 3, "結晶觸發應對元素護盾造成額外削韌")

	# (2) 敵方元素護盾：0.55x 減傷、弱點削 2 / 同屬 0 / 中性 1、破盾暈眩 1T＋易傷 35% 2T
	var h_bar := {"hp": 250, "max_hp": 250, "mp": 100, "max_mp": 100, "atk": 45, "def": 14, "speed": 12, "element": "physical", "attack_element": "physical", "dodge_chance": 0.0, "disable_crit": true, "statuses": {}, "cooldowns": {}}
	var e_bar_on := {"hp": 300, "max_hp": 300, "atk": 18, "def": 8, "speed": 10, "element": "wood", "barrier_element": "wood", "barrier_max": 3, "barrier_points": 3, "broken_vuln_turns": 0, "dodge_chance": 0.0, "statuses": {}}
	var e_bar_off := e_bar_on.duplicate(true)
	e_bar_off["barrier_points"] = 0
	var dmg_on: int = int(eng20.calculate_damage(h_bar, e_bar_on, "physical", 1.0, false, false)["final_damage"])
	var dmg_off: int = int(eng20.calculate_damage(h_bar, e_bar_off, "physical", 1.0, false, false)["final_damage"])
	_assert_true(dmg_on < dmg_off, "敵方元素護盾存在時應大幅減傷（0.55x）")
	# 同屬木攻打木盾 -> 0 削盾
	var same_res: Dictionary = eng20.execute_action(h_bar, e_bar_on, {"type": "skill", "skill_id": "thorn_dart"}, "tower")
	_assert_eq(int((same_res.get("barrier_break", {}) as Dictionary).get("shred", -1)), 0, "同屬性攻擊應無法削弱元素護盾")
	# 物理中性攻打木盾 -> 1 削盾 (3 -> 2)
	var mid_res: Dictionary = eng20.execute_action(h_bar, e_bar_on, {"type": "attack"}, "tower")
	_assert_eq(int((mid_res.get("barrier_break", {}) as Dictionary).get("shred", 0)), 1, "中性屬性攻擊應削弱 1 格護盾")
	_assert_eq(int(e_bar_on["barrier_points"]), 2, "木盾應從 3 格降至 2 格")
	# 弱點火攻打木盾 -> 2 削盾 (2 -> 0 破盾暈眩+易傷)
	var brk_res: Dictionary = eng20.execute_action(h_bar, e_bar_on, {"type": "skill", "skill_id": "ember_slash"}, "tower")
	var bb20: Dictionary = brk_res.get("barrier_break", {})
	_assert_true(bool(bb20.get("broken", false)) and int(bb20.get("bonus_damage", 0)) >= 15, "火技破木盾應觸發破盾崩解與額外 HP 傷")
	_assert_eq(int(e_bar_on.get("stunned_turns", 0)), 1, "破盾應施加 1 回合暈眩")
	_assert_eq(int(e_bar_on.get("broken_vuln_turns", 0)), 2, "破盾應施加 2 回合易傷")
	var dmg_vuln: int = int(eng20.calculate_damage(h_bar, e_bar_on, "physical", 1.0, false, false)["final_damage"])
	_assert_true(dmg_vuln > dmg_off, "易傷狀態應提升傷害（1.35x）")
	var stun_act: Dictionary = eng20.execute_action(e_bar_on, h_bar, {"type": "attack"}, "tower")
	_assert_true(bool(stun_act.get("skipped_by_stun", false)), "破盾暈眩回合敵方應跳過行動")
	_assert_eq(int(e_bar_on.get("broken_vuln_turns", 0)), 1, "敵方暈眩跳過後易傷應遞減 1 回合")

	# (3) 蓄力預告／釋放、斷招反噬、完美格擋反擊 (+10MP)
	var boss_chg := {"name_zh": "蓄力王", "hp": 400, "max_hp": 400, "atk": 32, "def": 10, "speed": 10, "element": "fire", "barrier_element": "fire", "barrier_max": 2, "barrier_points": 2, "charge_skill": {"every_turns": 2, "name_zh": "熔岩爆裂", "damage_mult": 1.8, "element": "fire"}, "charge_counter": 1, "charge_state": "", "statuses": {}, "dodge_chance": 0.0}
	var dec_prep: Dictionary = eng20.decide_enemy_action(boss_chg, "tower")
	_assert_eq(str(dec_prep.get("type", "")), "charge_prepare", "蓄力計數達門檻時應預告 charge_prepare")
	var prev_prep: Dictionary = eng20.preview_enemy_intent(boss_chg, h_bar)
	_assert_eq(str(prev_prep.get("intent_type", "")), "charge_prepare", "意圖預覽應回傳 charge_prepare")
	eng20.execute_action(boss_chg, h_bar, dec_prep, "tower")
	_assert_eq(str(boss_chg.get("charge_state", "")), "charging", "執行 charge_prepare 後應進入 charging")
	var dec_rel: Dictionary = eng20.decide_enemy_action(boss_chg, "tower")
	_assert_eq(str(dec_rel.get("type", "")), "charge_release", "charging 狀態下回合應回傳 charge_release")
	# 完美格擋反擊
	var h_pg := h_bar.duplicate(true)
	h_pg["hp"] = 300
	h_pg["mp"] = 20
	h_pg["is_guarding"] = true
	var pg_res: Dictionary = eng20.execute_action(boss_chg, h_pg, {"type": "charge_release"}, "tower")
	_assert_true(pg_res.has("perfect_guard_counter"), "防禦架勢接下蓄力大招應觸發 perfect_guard_counter")
	_assert_eq(int((pg_res.get("perfect_guard_counter", {}) as Dictionary).get("mp_recovered", 0)), 10, "完美格擋反擊應回復 +10 MP")
	# 破盾斷招
	boss_chg["charge_state"] = "charging"
	boss_chg["barrier_points"] = 2
	var int_res: Dictionary = eng20.execute_action(h_bar, boss_chg, {"type": "skill", "skill_id": "frost_wave"}, "tower")
	_assert_true(bool((int_res.get("charge_interrupted", {}) as Dictionary).get("interrupted", false)), "蓄力中遭到破盾應觸發斷招反噬")
	_assert_eq(str(boss_chg.get("charge_state", "")), "", "斷招後應解除 charging 狀態")

	# (4) 20F 穹岩古王二階轉火＋補盾 4 格
	game_state.reset_new_game()
	var m20_p2: Dictionary = game_state.build_tower_enemy_unit({"id": "m20_p2", "enemy_id": "boss_cavern_monarch"}, 20)
	_assert_eq(int(m20_p2.get("barrier_max", 0)), 5, "20F 穹岩古王初始應有 5 格土屬性元素護盾")
	_assert_true(typeof(m20_p2.get("charge_skill", null)) == TYPE_DICTIONARY, "20F 穹岩古王應有蓄力大招")
	m20_p2["barrier_points"] = 0
	m20_p2["hp"] = int(floor(float(m20_p2["max_hp"]) * 0.40))
	var p2_out: Dictionary = eng20.check_and_trigger_boss_phase2(m20_p2, h_bar)
	_assert_true(bool(p2_out.get("triggered", false)), "穹岩古王 HP<=50% 應觸發二階狂暴")
	_assert_eq(str(m20_p2.get("barrier_element", "")), "fire", "二階狂暴應切換護盾屬性為火")
	_assert_eq(int(m20_p2.get("barrier_points", 0)), 4, "二階狂暴應補充 4 格元素護盾")

	# (5) 秘境菁英（2 格盾＋蓄力）與小黃王（4 格盾＋蓄力）初始化
	var rg20 := RealmGenerator.new(data_db.realm_rules, data_db.enemies_by_id, data_db.combat_balance)
	var fl20: Dictionary = rg20.generate_floor(202612, 3, {"fire": 3, "wood": 2}, {}, data_db.get_all_realm_events(), data_db.realm_events_raw.get("spawn_rules", {}))
	var found_elite20 := false
	var found_gold20 := false
	for ev20_v: Variant in fl20.get("enemies", []):
		var ev20: Dictionary = ev20_v
		var r20: String = str(ev20.get("rarity_tier", "normal"))
		if r20 == "elite":
			found_elite20 = true
			_assert_eq(int(ev20.get("barrier_max", 0)), 2, "秘境藍菁英應初始化 2 格元素護盾")
			_assert_true(typeof(ev20.get("charge_skill", null)) == TYPE_DICTIONARY, "秘境藍菁英應初始化蓄力技能")
		elif r20 == "gold_boss":
			found_gold20 = true
			_assert_eq(int(ev20.get("barrier_max", 0)), 4, "秘境小黃王應初始化 4 格元素護盾")
			_assert_true(typeof(ev20.get("charge_skill", null)) == TYPE_DICTIONARY, "秘境小黃王應初始化蓄力技能")
	_assert_true(found_elite20 and found_gold20, "秘境第 3 層應同時生成藍菁英與金色小黃王")

	# (6) RealmBoonSystem：18 聖印、三選一不重複、重抽耗盡、略過回血、即時效果、結算清空、舊存檔遷移
	_assert_eq(RealmBoonSystem.get_all_boons(data_db.realm_boons_raw).size(), 18, "realm_boons.json 應包含 18 種局內聖印")
	var w_f1: Dictionary = RealmBoonSystem.get_rarity_weights(data_db.realm_boons_raw, 1)
	var w_f10: Dictionary = RealmBoonSystem.get_rarity_weights(data_db.realm_boons_raw, 10)
	_assert_true(int(w_f10["epic"]) > int(w_f1["epic"]), "秘境高層史詩聖印權重應高於第 1 層")
	game_state.reset_new_game()
	game_state.start_realm_run(99887, [], 5)
	var bc1: Array[Dictionary] = game_state.roll_realm_boon_choices(rng20)
	_assert_eq(bc1.size(), 3, "每次應提供 3 張聖印選擇")
	var b_uniq := {}
	for bc_d: Dictionary in bc1:
		b_uniq[str(bc_d.get("id", ""))] = true
	_assert_eq(b_uniq.size(), 3, "3 張候選聖印不可重複")
	var rr1: Dictionary = game_state.reroll_realm_boon_choices(rng20)
	_assert_true(bool(rr1.get("ok", false)) and int(rr1.get("rerolls_left", -1)) == 0, "每局首次重抽聖印應成功且剩餘 0 次")
	var rr2: Dictionary = game_state.reroll_realm_boon_choices(rng20)
	_assert_true(not bool(rr2.get("ok", true)), "重抽次數耗盡後應拒絕再次重抽")
	var pick_id: String = str(((rr1.get("choices", []) as Array)[0] as Dictionary).get("id", ""))
	var hero_boon_t: Dictionary = game_state.build_player_combat_unit()
	var pick_res: Dictionary = game_state.pick_realm_boon(pick_id, hero_boon_t)
	_assert_true(bool(pick_res.get("ok", false)), "選擇候選內的聖印應成功")
	_assert_eq((game_state.realm.get("active_boons", []) as Array).size(), 1, "active_boons 應增加為 1")
	game_state.roll_realm_boon_choices(rng20)
	hero_boon_t["hp"] = 30
	hero_boon_t["max_hp"] = 200
	var skip_res: Dictionary = game_state.skip_realm_boon_for_heal(hero_boon_t)
	_assert_true(bool(skip_res.get("ok", false)) and int(skip_res.get("healed_hp", 0)) == 40, "略過聖印應回復 20% 最大生命（40 HP）")
	var exit_b: Dictionary = game_state.settle_realm_exit("clear")
	_assert_eq(int((exit_b.get("run_stats", {}) as Dictionary).get("boons_picked", 0)), 1, "離場戰報 run_stats 應記錄 boons_picked=1")
	_assert_true((game_state.realm.get("active_boons", []) as Array).is_empty(), "離場結算後 active_boons 必須清空")
	var mig_b_save: Dictionary = game_state.to_save_dict()
	(mig_b_save["realm"] as Dictionary).erase("active_boons")
	(mig_b_save["player"] as Dictionary).erase("bounties")
	game_state.from_save_dict(mig_b_save)
	_assert_true(game_state.realm.has("active_boons") and game_state.player.has("bounties"), "舊存檔載入應自動補齊 active_boons 與 bounties")

	# (7) BountySystem：16 張契約、未解鎖秘境排除、進度推進、領獎連單大獎與刷新
	_assert_eq(BountySystem.get_all_bounties(data_db.bounties_raw).size(), 16, "bounties.json 應包含 16 張契約")
	var locked_board: Array[Dictionary] = BountySystem.roll_board(data_db.bounties_raw, false, [], rng20, 3)
	_assert_eq(locked_board.size(), 3, "未解鎖秘境懸賞板仍應掛出 3 張契約")
	for lb: Dictionary in locked_board:
		var lb_def: Dictionary = data_db.get_bounty(str(lb.get("id", "")))
		_assert_true(not bool(lb_def.get("requires_realm", false)), "未解鎖秘境前不得派發 requires_realm=true 的懸賞")

	game_state.reset_new_game()
	game_state.player["materials"]["gold"] = 200
	game_state.player["bounties"] = {
		"active": [
			{"id": "bty_react_2", "progress": 0, "target": 2, "claimed": false},
			{"id": "bty_forge_2", "progress": 0, "target": 2, "claimed": false},
			{"id": "bty_kill_6", "progress": 0, "target": 6, "claimed": false}
		],
		"completed_total": 0,
		"streak_progress": 0
	}
	game_state.record_stat("reactions_triggered", 2)
	game_state.record_stat("forge_actions", 2)
	game_state.record_bounty_event("enemy_kill", 6)
	_assert_eq(game_state.get_claimable_bounty_count(), 3, "3 張懸賞達標後可領取數應為 3")
	var gems_pre_b: int = game_state.get_gems()
	var cb1: Dictionary = game_state.claim_bounty(0, rng20)
	var cb2: Dictionary = game_state.claim_bounty(1, rng20)
	var cb3: Dictionary = game_state.claim_bounty(2, rng20)
	_assert_true(bool(cb1.get("ok", false)) and bool(cb2.get("ok", false)) and bool(cb3.get("ok", false)), "連續領取 3 張懸賞皆應成功")
	_assert_true(bool(cb3.get("streak_triggered", false)) and int(cb3.get("streak_gems", 0)) == 15, "第 3 張應觸發連單大獎贈 15 星鑽")
	_assert_true(not str(cb3.get("streak_card_id", "")).is_empty(), "連單大獎應贈送 1 張功能卡")
	_assert_true(bool(cb3.get("board_rotated", false)), "領滿 3 張應自動輪替新 3 張契約")
	_assert_true(game_state.get_gems() >= gems_pre_b + 15, "星鑽餘額應確實入帳連單大獎")
	# 35G 刷新懸賞板
	var gold_pre_rf: int = int(game_state.player["materials"]["gold"])
	var rf_res: Dictionary = game_state.refresh_bounty_board(true, rng20)
	_assert_true(bool(rf_res.get("ok", false)) and int(rf_res.get("gold_spent", 0)) == 35, "付費刷新懸賞應消耗 35 金幣")
	_assert_eq(int(game_state.player["materials"]["gold"]), gold_pre_rf - 35, "金幣餘額應正確扣除 35G")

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
