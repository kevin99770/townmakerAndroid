extends SceneTree
## Milestone 2 無頭驗證測試：驗證 LootGenerator、TalentCalc、換裝限制（Q6）、詞綴／天賦加成與面板實例化。

var failures: Array[String] = []
var checks_passed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	var data_db: Node = root.get_node_or_null("DataDB")
	var game_state: Node = root.get_node_or_null("GameState")

	_assert_true(data_db != null and data_db.is_loaded, "DataDB 應成功載入全部 JSON（含 affixes／recipes／talent_tree）")
	_assert_true(not data_db.affixes_data.is_empty(), "affixes_data 不應為空")
	_assert_true(not data_db.recipes_data.is_empty(), "recipes_data 不應為空")
	_assert_true(not data_db.talent_tree_data.is_empty(), "talent_tree_data 不應為空")

	var rng := RandomNumberGenerator.new()
	rng.seed = 424242

	# 1. LootGenerator：稀有度詞綴數量與無重複詞綴
	var lg := LootGenerator.new(data_db.affixes_data)
	var eq_common: Dictionary = lg.generate_equipment("element_blade", 0.0, rng, "common")
	_assert_eq((eq_common["affixes"] as Array).size(), 0, "普通裝備詞綴數應為 0")

	var eq_magic: Dictionary = lg.generate_equipment("element_blade", 0.0, rng, "magic")
	var m_cnt: int = (eq_magic["affixes"] as Array).size()
	_assert_true(m_cnt >= 1 and m_cnt <= 2, "魔法裝備詞綴數應介於 1～2")

	var eq_rare: Dictionary = lg.generate_equipment("ward_mail", 0.0, rng, "rare")
	var r_cnt: int = (eq_rare["affixes"] as Array).size()
	_assert_true(r_cnt >= 3 and r_cnt <= 4, "稀有裝備詞綴數應介於 3～4")
	var seen_ids: Dictionary = {}
	var dup_found: bool = false
	for af_var: Variant in eq_rare["affixes"]:
		var af_id: String = str((af_var as Dictionary)["id"])
		if seen_ids.has(af_id):
			dup_found = true
		seen_ids[af_id] = true
	_assert_true(not dup_found, "同一件裝備不應出現重複詞綴 ID")

	var eq_unique: Dictionary = lg.generate_equipment("", 0.0, rng, "unique")
	_assert_eq(str(eq_unique["rarity"]), "unique", "傳說裝備 rarity 應為 unique")
	_assert_true((eq_unique["affixes"] as Array).size() >= 3, "傳說裝備應帶有固定詞綴")

	# 洗鍊測試：普通裝備洗鍊後應升級為魔法並產生詞綴
	var rerolled: Dictionary = lg.reroll_equipment(eq_common, rng)
	_assert_eq(str(rerolled["rarity"]), "magic", "普通裝備洗鍊後應升為魔法")
	_assert_true((rerolled["affixes"] as Array).size() >= 1, "洗鍊後應有詞綴")

	# 環境稀有度加成驗證：高 bonus 應提升高階出現比例
	var high_tier_low: int = 0
	var high_tier_high: int = 0
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 999
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 999
	for i in range(300):
		if str(lg.roll_rarity(0.0, rng_a)["id"]) in ["rare", "unique"]:
			high_tier_low += 1
		if str(lg.roll_rarity(1.5, rng_b)["id"]) in ["rare", "unique"]:
			high_tier_high += 1
	_assert_true(high_tier_high > high_tier_low, "較高環境稀有度加成應產出更多稀有／傳說裝備")

	# 2. TalentCalc：連線可達性、點數限制與加成彙總
	var tc := TalentCalc.new(data_db.talent_tree_data)
	_assert_true(tc.can_allocate("atk_1", [], 1), "atk_1 相鄰起點應可配置")
	_assert_true(not tc.can_allocate("keystone_glass", [], 1), "keystone_glass 未連通起點時應不可配置")
	_assert_true(tc.can_allocate("atk_2", ["atk_1"], 1), "已點 atk_1 後應可點 atk_2")
	_assert_true(tc.can_allocate("keystone_glass", ["atk_1", "atk_2"], 1), "已連通時應可點孤注一擲大點")
	var t_bonus: Dictionary = tc.compute_bonuses(["atk_1", "atk_2", "keystone_glass", "def_1", "def_2"])
	_assert_eq(int(t_bonus["atk"]), 2, "小天賦 atk_1 應提供 +2 攻擊")
	_assert_true(is_equal_approx(float(t_bonus["damage_bonus_ratio"]), 0.20), "小天賦 atk_2 (0.02) + 大天賦 keystone_glass (0.18) 應為 +0.20 增傷")
	_assert_true(is_equal_approx(float(t_bonus["damage_reduction_ratio"]), -0.10), "keystone_glass 應帶 -0.10 減傷代價")
	_assert_true(is_equal_approx(float(t_bonus["res_fire"]), 0.02), "小天賦 def_2 應提供四元素抗性 +0.02")

	# 3. GameState 換裝、材料扣除與戰鬥單位彙總
	game_state.reset_new_game()
	var base_unit: Dictionary = game_state.build_player_combat_unit()
	var base_atk: int = int(base_unit["atk"])
	var inv_eq := {
		"uid": "test_blade_1",
		"item_id": "element_blade",
		"name_zh": "鋒利的符文長劍",
		"slot": "weapon",
		"rarity": "magic",
		"affixes": [{"id": "atk_flat", "name_zh": "鋒利", "stat": "atk", "value": 6, "is_ratio": false}]
	}
	game_state.player["inventory_equipment"].append(inv_eq)

	game_state.is_in_combat = true
	_assert_true(not game_state.equip_from_inventory(0), "戰鬥中應禁止從背包切換裝備")
	game_state.is_in_combat = false
	_assert_true(game_state.equip_from_inventory(0), "非戰鬥狀態應允許切換裝備")
	_assert_eq(str(game_state.player["equipment"]["weapon"]["uid"]), "test_blade_1", "新武器應已裝備")
	_assert_eq((game_state.player["inventory_equipment"] as Array).size(), 1, "原本的鐵製短劍應退回背包")

	_assert_true(game_state.allocate_talent("atk_1"), "應能配置 atk_1 天賦點")
	var boosted_unit: Dictionary = game_state.build_player_combat_unit()
	# starter_sword(10) -> element_blade(14) + affix(6) + 小天賦 atk_1(2) = +12 atk
	_assert_eq(int(boosted_unit["atk"]), base_atk + 12, "戰鬥單位攻擊應正確彙總新武器＋詞綴＋天賦加成")

	game_state.reset_talents()
	_assert_eq((game_state.player["allocated_talents"] as Array).size(), 0, "免費重置後天賦應清空")

	_assert_true(not game_state.spend_materials({"gold": 99999}), "材料不足時扣除應回傳 false")
	var before_gold: int = int(game_state.player["materials"]["gold"])
	_assert_true(game_state.spend_materials({"gold": 20}), "足夠金幣應扣除成功")
	_assert_eq(int(game_state.player["materials"]["gold"]), before_gold - 20, "金幣餘額應減少 20")

	# 4. UI 腳本與場景載入檢查（runtime load，避開 --script 編譯期 Autoload 順序限制）
	var modal_script: Resource = load("res://scripts/ui/homeland_modals.gd")
	_assert_true(modal_script is GDScript, "homeland_modals.gd 應可正常載入")
	var t_canvas_script: Resource = load("res://scripts/world/talent_tree_canvas.gd")
	_assert_true(t_canvas_script is GDScript, "talent_tree_canvas.gd 應可正常載入")
	var home_scene: Resource = load("res://scenes/homeland/homeland.tscn")
	_assert_true(home_scene is PackedScene, "homeland.tscn（含 HomelandModals 按鈕）應可正常載入")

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
		print("PASS: Milestone 2 headless tests passed (%d checks)." % checks_passed)
		quit(0)
	else:
		for f: String in failures:
			printerr(f)
		printerr("FAILED: %d/%d checks failed." % [failures.size(), checks_passed + failures.size()])
		quit(1)
