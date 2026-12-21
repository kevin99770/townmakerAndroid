extends Control
## Milestone 1 家園可玩原型：16x16 2.5D 等角自由擺放／收回功能建築與元素環境設施。
const HomelandCanvasRef = preload("res://scripts/world/homeland_canvas.gd")
const HomelandModalsRef = preload("res://scripts/ui/homeland_modals.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")

var canvas: HomelandCanvasRef
var info_label: Label
var status_label: Label
var tool_buttons: Dictionary = {}
var icon_count_labels: Dictionary = {}
var selected_id: String = "env_fire_crystal"
var remove_mode: bool = false


func _ready() -> void:
	_build_ui()
	GameState.state_changed.connect(_refresh)
	SceneRouter.transition_blocked.connect(_on_transition_blocked)
	_refresh()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.24, 0.34, 0.25, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	margin.add_child(root)

	# 頂部工具列
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 16)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "家園村莊（點擊 2.5D 地塊擺放或收回）"
	title.add_theme_font_size_override("font_size", 32)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title)

	var tower_btn := Button.new()
	tower_btn.text = "前往固定主塔"
	tower_btn.custom_minimum_size = Vector2(210, 58)
	tower_btn.pressed.connect(func() -> void: SceneRouter.go_to_tower())
	top_bar.add_child(tower_btn)

	var realm_btn := Button.new()
	realm_btn.text = "開啟隨機秘境"
	realm_btn.custom_minimum_size = Vector2(210, 58)
	realm_btn.pressed.connect(func() -> void: SceneRouter.enter_new_realm())
	top_bar.add_child(realm_btn)

	var save_btn := Button.new()
	save_btn.text = "存檔"
	save_btn.custom_minimum_size = Vector2(110, 58)
	save_btn.pressed.connect(func() -> void:
		status_label.text = "已手動存檔。" if SaveManager.save_game() else "存檔失敗：%s" % SaveManager.last_error
	)
	top_bar.add_child(save_btn)

	var load_btn := Button.new()
	load_btn.text = "讀檔"
	load_btn.custom_minimum_size = Vector2(110, 58)
	load_btn.pressed.connect(func() -> void:
		status_label.text = "已讀取存檔。" if SaveManager.load_game() else "讀檔失敗：%s" % SaveManager.last_error
	)
	top_bar.add_child(load_btn)

	# 中央主區（左側畫布 + 右側資訊欄）
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 20)
	root.add_child(middle)

	var canvas_frame := PanelContainer.new()
	canvas_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_child(canvas_frame)

	canvas = HomelandCanvasRef.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.tile_clicked.connect(_on_tile_clicked)
	canvas_frame.add_child(canvas)

	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(400, 0)
	middle.add_child(side_panel)

	var side_vbox := VBoxContainer.new()
	side_vbox.add_theme_constant_override("separation", 12)
	side_panel.add_child(side_vbox)

	var icon_grid := GridContainer.new()
	icon_grid.columns = 4
	icon_grid.add_theme_constant_override("h_separation", 8)
	icon_grid.add_theme_constant_override("v_separation", 6)
	side_vbox.add_child(icon_grid)
	for ikey: String in ["gold", "wood_log", "stone_chunk", "hp", "wood_shard", "water_shard", "fire_shard", "earth_shard"]:
		var cell_box := HBoxContainer.new()
		cell_box.add_theme_constant_override("separation", 4)
		var itex: Texture2D = SpriteLibraryRef.get_icon(ikey)
		if itex != null:
			var irec := TextureRect.new()
			irec.texture = itex
			irec.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			irec.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			irec.custom_minimum_size = Vector2(28, 28)
			cell_box.add_child(irec)
		var cnt_lbl := Label.new()
		cnt_lbl.add_theme_font_size_override("font_size", 18)
		cnt_lbl.text = "0"
		cell_box.add_child(cnt_lbl)
		icon_count_labels[ikey] = cnt_lbl
		icon_grid.add_child(cell_box)

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 21)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_vbox.add_child(info_label)

	var modals := HomelandModalsRef.new()
	add_child(modals)
	modals.message_emitted.connect(func(msg: String) -> void: status_label.text = msg)

	var func_grid := GridContainer.new()
	func_grid.columns = 2
	func_grid.add_theme_constant_override("h_separation", 10)
	func_grid.add_theme_constant_override("v_separation", 10)
	side_vbox.add_child(func_grid)

	for pair: Array in [
		["forge", "鐵匠鋪／工坊"],
		["alchemy", "煉金屋／廚房"],
		["shop", "商店／交易站"],
		["talent_tree", "天賦樹／技能"]
	]:
		var tab_key: String = pair[0]
		var fbtn := Button.new()
		fbtn.text = pair[1]
		fbtn.custom_minimum_size = Vector2(180, 56)
		fbtn.pressed.connect(func() -> void: modals.open_tab(tab_key))
		func_grid.add_child(fbtn)

	# 底部建造選擇列
	var palette := HBoxContainer.new()
	palette.add_theme_constant_override("separation", 10)
	root.add_child(palette)

	for bid: String in [
		"env_spirit_tree", "env_water_spring", "env_fire_crystal", "env_earth_pillar",
		"forge", "alchemy_lab", "shop_stall", "talent_monument"
	]:
		var b_def: Dictionary = DataDB.get_building(bid)
		var btn := Button.new()
		btn.text = str(b_def.get("name_zh", bid)).left(5)
		btn.icon = SpriteLibraryRef.get_building(bid)
		btn.expand_icon = true
		btn.custom_minimum_size = Vector2(170, 64)
		btn.pressed.connect(func() -> void:
			remove_mode = false
			selected_id = bid
			canvas.remove_mode = false
			canvas.selected_building_id = bid
			status_label.text = "目前工具：放置【%s】（佔格 %s）" % [str(b_def.get("name_zh", bid)), str(b_def.get("footprint", [1, 1]))]
			_highlight_tools()
		)
		palette.add_child(btn)
		tool_buttons[bid] = btn

	var rm_btn := Button.new()
	rm_btn.text = "收回模式（免費）"
	rm_btn.custom_minimum_size = Vector2(200, 62)
	rm_btn.pressed.connect(func() -> void:
		remove_mode = true
		canvas.remove_mode = true
		status_label.text = "目前工具：收回模式（點擊已放置設施即可免費收回）"
		_highlight_tools()
	)
	palette.add_child(rm_btn)
	tool_buttons["__remove__"] = rm_btn

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 21)
	status_label.modulate = Color(0.98, 0.88, 0.52)
	if not SceneRouter.last_realm_summary.is_empty():
		var rs: Dictionary = SceneRouter.last_realm_summary
		status_label.text = "上次秘境結算（%s）：材料保留 %.0f%% %s｜新裝備保留 %d / 遺失 %d" % [
			str(rs.get("exit_type", "")),
			float(rs.get("material_ratio", 0.0)) * 100.0,
			DataDB.format_materials(rs.get("kept_materials", {})),
			int(rs.get("kept_equipment_count", 0)),
			int(rs.get("lost_equipment_count", 0))
		]
	else:
		status_label.text = "提示：放置環境設施只會強化「隨機秘境」怪物，並觸發逆向掉落！"
	root.add_child(status_label)
	_highlight_tools()


func _on_tile_clicked(cell: Vector2i) -> void:
	if remove_mode:
		if GameState.remove_homeland_object_at(cell):
			SaveManager.save_game()
			status_label.text = "已免費收回 (%d,%d) 的設施，環境權重已重算。" % [cell.x, cell.y]
		else:
			status_label.text = "該格 (%d,%d) 沒有設施。" % [cell.x, cell.y]
		return

	if not GameState.can_place_homeland_object(selected_id, cell):
		status_label.text = "無法放置於 (%d,%d)：超出邊界或與既有建築重疊。" % [cell.x, cell.y]
		return

	GameState.place_homeland_object(selected_id, cell)
	SaveManager.save_game()
	var b_def: Dictionary = DataDB.get_building(selected_id)
	status_label.text = "已放置【%s】於 (%d,%d)！新開啟的秘境將依此強化怪物。" % [str(b_def.get("name_zh", selected_id)), cell.x, cell.y]


func _highlight_tools() -> void:
	for k: String in tool_buttons.keys():
		var btn: Button = tool_buttons[k]
		var active: bool = (remove_mode and k == "__remove__") or (not remove_mode and k == selected_id)
		btn.modulate = Color(1.0, 0.92, 0.55) if active else Color(1, 1, 1)


func _refresh() -> void:
	var mats: Dictionary = GameState.player.get("materials", {})
	var cons: Dictionary = GameState.player.get("consumables", {})
	var weights: Dictionary = GameState.homeland.get("computed_env_weights", {})
	var equip_count: int = (GameState.player.get("inventory_equipment", []) as Array).size()
	var p_hp: int = int(GameState.player.get("hp", 120))
	var p_max_hp: int = int(GameState.player.get("max_hp", 120))
	var p_mp: int = int(GameState.player.get("mp", 50))
	var p_max_mp: int = int(GameState.player.get("max_mp", 50))
	var relic_ids: Array = GameState.player.get("relics", [])
	var relic_names: PackedStringArray = []
	for rid_var: Variant in relic_ids:
		var r_def: Dictionary = DataDB.get_relic(str(rid_var))
		relic_names.append(str(r_def.get("name_zh", str(rid_var))))
	var rune_total: int = 0
	var runes_dict: Dictionary = GameState.player.get("runes", {})
	for rn_key: Variant in runes_dict.keys():
		rune_total += int(runes_dict[rn_key])
	var icon_values := {
		"gold": int(mats.get("gold", 0)),
		"wood_log": int(mats.get("wood_log", 0)),
		"stone_chunk": int(mats.get("stone_chunk", 0)),
		"hp": int(cons.get("hp_potion_small", 0)),
		"wood_shard": int(mats.get("wood_shard", 0)),
		"water_shard": int(mats.get("water_shard", 0)),
		"fire_shard": int(mats.get("fire_shard", 0)),
		"earth_shard": int(mats.get("earth_shard", 0))
	}
	for ikey: String in icon_count_labels.keys():
		(icon_count_labels[ikey] as Label).text = str(int(icon_values.get(ikey, 0)))

	info_label.text = (
		"【勇者狀態】\n"
		+ "HP：%d / %d ｜ MP：%d / %d\n"
		+ "金鑰匙：%d ｜ 裝備：%d 件 ｜ 符文：%d\n"
		+ "藥水：HP×%d / MP×%d\n\n"
		+ "【秘境環境權重（不加成主角）】\n"
		+ "木：%d｜水：%d｜火：%d｜土：%d\n"
		+ "（逆向掉落：排除怪物強化屬性）\n\n"
		+ "【主塔進度】\n"
		+ "目前 %dF（最高 %dF）\n"
		+ "【遺物】%s"
	) % [
		p_hp, p_max_hp, p_mp, p_max_mp,
		int(GameState.player.get("keys", {}).get("key_gold", 0)), equip_count, rune_total,
		int(cons.get("hp_potion_small", 0)), int(cons.get("mp_potion_small", 0)),
		int(weights.get("wood", 0)), int(weights.get("water", 0)),
		int(weights.get("fire", 0)), int(weights.get("earth", 0)),
		int(GameState.tower.get("current_floor", 1)),
		int(GameState.tower.get("unlocked_max_floor", 1)),
		"、".join(relic_names) if not relic_names.is_empty() else "尚未取得"
	]
	canvas.queue_redraw()


func _on_transition_blocked(reason: String) -> void:
	status_label.text = "切換被阻擋：%s" % reason
