extends SceneTree
## Milestone 1 無頭核心引擎測試：驗證屬性克制、異常狀態、技能冷卻、Q3/Q6 戰鬥規則、環境強化與逆向掉落。

var failures: Array[String] = []
var checks_passed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	var data_db: Node = root.get_node_or_null("DataDB")
	_assert_true(data_db != null and data_db.is_loaded, "DataDB 應成功載入全部 8 份 JSON（含 skills.json）")
	_assert_true(data_db.skills_by_id.size() >= 5, "技能範本數量應至少為 5（目前 %d）" % data_db.skills_by_id.size())

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261220

	var engine := CombatEngine.new(
		data_db.elements_raw,
		data_db.statuses_by_id,
		data_db.combat_balance,
		data_db.skills_by_id,
		data_db.items_by_id,
		rng
	)
	var env_calc := EnvironmentCalc.new(data_db.realm_rules)
	var drop_resolver := DropResolver.new(data_db.realm_rules)

	# 1. 元素四角循環（木→土→水→火→木）與物理中立
	_assert_eq(engine.get_element_multiplier("wood", "earth"), 1.35, "木克土倍率應為 1.35")
	_assert_eq(engine.get_element_multiplier("earth", "water"), 1.35, "土克水倍率應為 1.35")
	_assert_eq(engine.get_element_multiplier("water", "fire"), 1.35, "水克火倍率應為 1.35")
	_assert_eq(engine.get_element_multiplier("fire", "wood"), 1.35, "火克木倍率應為 1.35")
	_assert_eq(engine.get_element_multiplier("wood", "fire"), 0.75, "木打火倍率應為 0.75")
	_assert_eq(engine.get_element_multiplier("fire", "fire"), 0.85, "同屬性倍率應為 0.85")
	_assert_eq(engine.get_element_multiplier("physical", "fire"), 1.0, "物理無屬性倍率應為 1.0")

	# 2. 保底 1 傷與抗性上限 75%
	var weak_attacker := {"atk": 2, "element": "physical", "resistances": {}, "statuses": {}}
	var tank := {"def": 99, "element": "earth", "resistances": {"fire": 0.99}, "statuses": {}}
	var min_dmg_res: Dictionary = engine.calculate_damage(weak_attacker, tank, "physical", 1.0, false, false)
	_assert_eq(int(min_dmg_res["final_damage"]), 1, "攻擊低於防禦時仍應保底 1 傷")
	var cap_res: Dictionary = engine.calculate_damage({"atk": 100, "statuses": {}}, tank, "fire", 1.0, false, false)
	_assert_eq(float(cap_res["resistance_multiplier"]), 0.25, "抗性上限應鎖在 75%（倍率最低 0.25）")

	# 3. 異常狀態：燃燒疊層、護盾吸收、潮濕→冰凍跳過回合
	var hero := {
		"hp": 100, "max_hp": 120, "mp": 50, "max_mp": 50,
		"atk": 20, "def": 6, "speed": 10, "element": "physical",
		"resistances": {}, "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false
	}
	var enemy := {
		"hp": 120, "max_hp": 120, "atk": 12, "def": 4, "speed": 8,
		"element": "wood", "resistances": {}, "statuses": {}, "cooldowns": {}, "shield": 0, "is_guarding": false
	}

	var swap_res: Dictionary = engine.execute_action(hero, enemy, {"type": "equip_swap"}, "tower")
	_assert_true(not bool(swap_res["ok"]) and not bool(swap_res["consumes_turn"]), "戰鬥中切換裝備應被禁止且不耗回合")

	var retreat_res: Dictionary = engine.execute_action(hero, enemy, {"type": "retreat"}, "tower")
	_assert_true(not bool(retreat_res["ok"]) and not bool(retreat_res["consumes_turn"]), "主塔戰鬥中撤退應被禁止且不耗回合")

	# 施放火技能（對木克制＋上燃燒）
	var skill_res: Dictionary = engine.execute_action(hero, enemy, {"type": "skill", "skill_id": "ember_slash"}, "tower")
	_assert_true(bool(skill_res["ok"]), "施放餘燼斬應成功")
	_assert_eq(int(hero["mp"]), 40, "施放餘燼斬應消耗 10 MP")
	_assert_eq(int(hero["cooldowns"].get("ember_slash", 0)), 2, "餘燼斬應進入 2 回合冷卻")
	_assert_true(engine.status_system.has_status(enemy, "burn"), "目標應掛上燃燒狀態")

	# 使用道具應消耗 1 回合並冷卻其他技能
	var item_res: Dictionary = engine.execute_action(hero, enemy, {"type": "item", "item_id": "hp_potion_small"}, "tower")
	_assert_true(bool(item_res["ok"]) and bool(item_res["consumes_turn"]), "使用道具應成功並消耗 1 回合")
	_assert_eq(int(hero["hp"]), 120, "使用小型生命藥水應回復至上限 120 HP")
	_assert_eq(int(hero["cooldowns"].get("ember_slash", 0)), 1, "使用道具推進回合後餘燼斬 CD 應降為 1")

	# 施放岩壁護盾，之後再施放其他技能時餘燼斬 CD 仍應遞減
	var shield_res: Dictionary = engine.execute_action(hero, enemy, {"type": "skill", "skill_id": "stone_guard"}, "tower")
	_assert_true(bool(shield_res["ok"]), "施放岩壁護盾應成功")
	_assert_eq(int(hero["shield"]), 35, "應獲得 35 護盾")
	_assert_eq(int(hero["cooldowns"].get("ember_slash", 0)), 0, "施放另一技能時餘燼斬 CD 應已歸零")
	var absorbed: Dictionary = engine.status_system.apply_damage_with_shield(hero, 20)
	_assert_eq(int(absorbed["absorbed"]), 20, "護盾應優先吸收 20 傷害")
	_assert_eq(int(absorbed["hp_damage"]), 0, "未破盾時不應扣真實 HP")

	# 潮濕 → 再受水系 wet 升級為冰凍並跳過回合
	engine.status_system.apply_status(enemy, "wet")
	_assert_true(engine.status_system.has_status(enemy, "wet"), "目標應處於潮濕狀態")
	var upgrade_res: Dictionary = engine.status_system.apply_status(enemy, "wet")
	_assert_true(bool(upgrade_res["upgraded_to_freeze"]), "潮濕目標再受 wet 應升級為冰凍")
	var frozen_act: Dictionary = engine.execute_action(enemy, hero, {"type": "attack"}, "realm")
	_assert_true(bool(frozen_act.get("skipped_by_freeze", false)), "冰凍狀態下應跳過回合")

	# 燃燒回合末持續傷害
	var enemy_hp_before_dot: int = int(enemy["hp"])
	var dot_res: Dictionary = engine.status_system.tick_turn_end(enemy)
	_assert_true(int(dot_res["total_dot_damage"]) > 0 and int(enemy["hp"]) < enemy_hp_before_dot, "燃燒應在回合末造成持續傷害")

	# 4. 環境權重強化秘境怪物（絕不改主角）
	var base_enemy_def: Dictionary = data_db.get_enemy("wood_treant")
	var empowered: Dictionary = env_calc.empower_enemy(base_enemy_def, {"fire": 30, "water": 0, "wood": 0, "earth": 0}, rng)
	_assert_eq(str(empowered["empowered_element"]), "fire", "僅有火權重時秘境怪物應受火屬性強化")
	_assert_true(int(empowered["max_hp"]) > int(base_enemy_def["stats"]["max_hp"]), "強化後怪物 HP 應高於基礎值")
	_assert_true(int(empowered["atk"]) > int(base_enemy_def["stats"]["atk"]), "強化後怪物 ATK 應高於基礎值")
	_assert_true(float(empowered["resistances"]["fire"]) > float(base_enemy_def["resistances"]["fire"]), "強化後怪物對應屬性抗性應提升")
	_assert_true(env_calc.get_rarity_bonus({"fire": 30}) > 0.0, "環境權重越高稀有度加成應越高")

	# 5. 逆向掉落驗證（Q4：火怪絕不掉火碎片，其餘 3 元素平均隨機，中立材料正常掉落）
	var saw_non_fire_shard: Dictionary = {"wood_shard": 0, "water_shard": 0, "earth_shard": 0}
	var saw_fire_shard: int = 0
	var saw_gold: bool = false
	for i in range(120):
		var drops: Dictionary = drop_resolver.resolve_realm_enemy_drops(base_enemy_def, "fire", rng)
		if drops.has("gold"):
			saw_gold = true
		if drops.has("fire_shard"):
			saw_fire_shard += int(drops["fire_shard"])
		for k: String in saw_non_fire_shard.keys():
			if drops.has(k):
				saw_non_fire_shard[k] = int(saw_non_fire_shard[k]) + int(drops[k])
	_assert_eq(saw_fire_shard, 0, "火強化怪絕不可掉落火靈碎片（嚴格排除自身屬性）")
	_assert_true(saw_gold, "中立基礎材料／金幣應正常保底掉落")
	_assert_true(int(saw_non_fire_shard["wood_shard"]) > 0 and int(saw_non_fire_shard["water_shard"]) > 0 and int(saw_non_fire_shard["earth_shard"]) > 0, "剩餘 3 種元素碎片（木／水／土）皆應能掉落")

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
		print("PASS: Milestone 1 core headless tests passed (%d checks)." % checks_passed)
		quit(0)
	else:
		for f: String in failures:
			printerr(f)
		printerr("FAILED: %d/%d checks failed." % [failures.size(), checks_passed + failures.size()])
		quit(1)
