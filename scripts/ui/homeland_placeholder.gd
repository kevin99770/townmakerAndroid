extends Control
## Milestone 0 家園佔位畫面：驗證環境權重、存檔／讀檔與切換主塔／隨機秘境。

var status_label: Label
var info_label: Label


func _ready() -> void:
	_build_ui()
	GameState.state_changed.connect(_refresh)
	SceneRouter.transition_blocked.connect(_on_transition_blocked)
	_refresh()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.16, 0.22, 0.19, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 64)
	margin.add_theme_constant_override("margin_right", 64)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 48)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 20)
	margin.add_child(root)

	var title := Label.new()
	title.text = "家園村莊（Homeland — Milestone 0 驗證頁）"
	title.add_theme_font_size_override("font_size", 42)
	root.add_child(title)

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 24)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(info_label)

	var env_row := HBoxContainer.new()
	env_row.add_theme_constant_override("separation", 16)
	root.add_child(env_row)

	for pair: Array in [
		["env_spirit_tree", "靈樹（木）"],
		["env_water_spring", "冰泉（水）"],
		["env_fire_crystal", "火水晶（火）"],
		["env_earth_pillar", "土晶簇（土）"]
	]:
		var bid: String = pair[0]
		var label_text: String = pair[1]
		var add_btn := Button.new()
		add_btn.text = "+ 放置 %s" % label_text
		add_btn.custom_minimum_size = Vector2(220, 64)
		add_btn.pressed.connect(func() -> void:
			GameState.place_homeland_object(bid, Vector2i(0, 0))
			status_label.text = "已放置 %s（權重已重新計算）" % label_text
		)
		env_row.add_child(add_btn)

		var rem_btn := Button.new()
		rem_btn.text = "- 收回"
		rem_btn.custom_minimum_size = Vector2(100, 64)
		rem_btn.pressed.connect(func() -> void:
			if GameState.remove_last_building_of_type(bid):
				status_label.text = "已免費收回 %s" % label_text
			else:
				status_label.text = "目前沒有可收回的 %s" % label_text
		)
		env_row.add_child(rem_btn)

	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 24)
	root.add_child(nav_row)

	var tower_btn := Button.new()
	tower_btn.text = "前往固定主塔（保留進度）"
	tower_btn.custom_minimum_size = Vector2(360, 76)
	tower_btn.pressed.connect(func() -> void: SceneRouter.go_to_tower())
	nav_row.add_child(tower_btn)

	var realm_btn := Button.new()
	realm_btn.text = "開啟新的隨機秘境（鎖定環境快照）"
	realm_btn.custom_minimum_size = Vector2(420, 76)
	realm_btn.pressed.connect(func() -> void: SceneRouter.enter_new_realm())
	nav_row.add_child(realm_btn)

	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 20)
	root.add_child(save_row)

	var save_btn := Button.new()
	save_btn.text = "手動存檔"
	save_btn.custom_minimum_size = Vector2(200, 60)
	save_btn.pressed.connect(func() -> void:
		status_label.text = "存檔成功！" if SaveManager.save_game() else "存檔失敗：%s" % SaveManager.last_error
	)
	save_row.add_child(save_btn)

	var load_btn := Button.new()
	load_btn.text = "讀取存檔"
	load_btn.custom_minimum_size = Vector2(200, 60)
	load_btn.pressed.connect(func() -> void:
		status_label.text = "讀檔成功！" if SaveManager.load_game() else "讀檔失敗：%s" % SaveManager.last_error
		_refresh()
	)
	save_row.add_child(load_btn)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 24)
	status_label.modulate = Color(0.95, 0.85, 0.45)
	if not SceneRouter.last_realm_summary.is_empty():
		status_label.text = "上次秘境結算：%s" % JSON.stringify(SceneRouter.last_realm_summary)
	root.add_child(status_label)


func _refresh() -> void:
	var mats: Dictionary = GameState.player.get("materials", {})
	var weights: Dictionary = GameState.homeland.get("computed_env_weights", {})
	var equip_count: int = (GameState.player.get("inventory_equipment", []) as Array).size()
	var lines: PackedStringArray = [
		"DataDB 載入：%s（元素 %d / 狀態 %d / 怪物 %d / 道具 %d / 建築 %d）" % [
			"正常" if DataDB.is_loaded else "失敗",
			DataDB.elements_by_id.size(),
			DataDB.statuses_by_id.size(),
			DataDB.enemies_by_id.size(),
			DataDB.items_by_id.size(),
			DataDB.buildings_by_id.size()
		],
		"材料：%s" % JSON.stringify(mats),
		"背包裝備數：%d" % equip_count,
		"家園環境屬性權重（僅強化秘境怪物）：%s" % JSON.stringify(weights),
		"主塔進度：目前第 %d 層（主題首層 %dF / 最高解鎖 %dF）" % [
			int(GameState.tower.get("current_floor", 1)),
			int(GameState.tower.get("theme_start_floor", 1)),
			int(GameState.tower.get("unlocked_max_floor", 1))
		]
	]
	info_label.text = "\n".join(lines)


func _on_transition_blocked(reason: String) -> void:
	status_label.text = "切換被阻擋：%s" % reason
