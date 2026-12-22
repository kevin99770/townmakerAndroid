extends Control
## 全螢幕家園介面：上方浮動資源列、等級與系統設定、點擊地圖建築進入功能、鋪路／拆路、市民房屋居民系統、縮放平移。
const HomelandCanvasRef = preload("res://scripts/world/homeland_canvas.gd")
const HomelandModalsRef = preload("res://scripts/ui/homeland_modals.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")
const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")

var canvas: HomelandCanvasRef
var modals: HomelandModalsRef
var top_margin: MarginContainer
var br_anchor: MarginContainer
var drawer_margin: MarginContainer
var icon_count_labels: Dictionary = {}
var env_badge: PanelContainer
var env_summary_label: Label
var zoom_label: Label
var toast_panel: PanelContainer
var toast_label: Label
var toast_timer: Timer
var build_drawer: PanelContainer
var build_toggle_btn: Button
var sfx_btn: Button
var tool_buttons: Dictionary = {}

var build_mode: bool = false
var selected_id: String = "env_fire_crystal"
var remove_mode: bool = false
var road_mode: String = "" # "", "paint", "erase"


func _ready() -> void:
	GameState.ensure_starter_homeland_buildings()
	_build_ui()
	UIThemeHelperRef.apply_safe_margins(top_margin, 24, 18, 24, 0)
	UIThemeHelperRef.apply_safe_margins(br_anchor, 0, 0, 24, 24)
	UIThemeHelperRef.apply_safe_margins(drawer_margin, 24, 0, 290, 24)
	var insets: Dictionary = UIThemeHelperRef.get_safe_insets(get_viewport())
	env_badge.position = Vector2(24 + int(insets["left"]), 86 + int(insets["top"]))

	GameState.state_changed.connect(_refresh)
	SceneRouter.transition_blocked.connect(_on_transition_blocked)
	_refresh()
	if not SceneRouter.last_realm_summary.is_empty():
		var rs: Dictionary = SceneRouter.last_realm_summary
		_show_toast("秘境結算（%s）：材料保留 %.0f%% %s｜裝備 +%d / 遺失 %d" % [
			str(rs.get("exit_type", "")),
			float(rs.get("material_ratio", 0.0)) * 100.0,
			DataDB.format_materials(rs.get("kept_materials", {})),
			int(rs.get("kept_equipment_count", 0)),
			int(rs.get("lost_equipment_count", 0))
		], 5.5)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if modals != null and modals.is_open():
			modals.close()
			return
		if build_mode:
			_toggle_build_mode()


func _build_ui() -> void:
	# 1. 全螢幕家園畫布
	canvas = HomelandCanvasRef.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.tile_clicked.connect(_on_tile_clicked)
	canvas.road_painted.connect(_on_road_painted)
	canvas.zoom_changed.connect(func(z: float) -> void:
		if zoom_label != null:
			zoom_label.text = "%d%%" % int(round(z * 100.0))
	)
	add_child(canvas)

	# 2. 上方懸浮資源與快捷列
	top_margin = MarginContainer.new()
	top_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_margin.add_theme_constant_override("margin_left", 24)
	top_margin.add_theme_constant_override("margin_right", 24)
	top_margin.add_theme_constant_override("margin_top", 18)
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_margin)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_child(top_row)

	var res_panel := PanelContainer.new()
	res_panel.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.86, 16, 14, 8))
	top_row.add_child(res_panel)

	var res_hbox := HBoxContainer.new()
	res_hbox.add_theme_constant_override("separation", 14)
	res_panel.add_child(res_hbox)

	for ikey: String in ["gold", "wood_log", "stone_chunk", "wood_shard", "water_shard", "fire_shard", "earth_shard", "hp", "mp"]:
		var item_box := HBoxContainer.new()
		item_box.add_theme_constant_override("separation", 5)
		var itex: Texture2D = SpriteLibraryRef.get_icon(ikey)
		if itex != null:
			var irec := TextureRect.new()
			irec.texture = itex
			irec.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			irec.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			irec.custom_minimum_size = Vector2(28, 28)
			item_box.add_child(irec)
		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 20)
		lbl.modulate = Color(1.0, 0.96, 0.88)
		lbl.text = "0"
		item_box.add_child(lbl)
		icon_count_labels[ikey] = lbl
		res_hbox.add_child(item_box)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(spacer)

	var nav_panel := PanelContainer.new()
	nav_panel.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.86, 16, 12, 8))
	top_row.add_child(nav_panel)

	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 8)
	nav_panel.add_child(nav_row)

	var tower_btn := Button.new()
	tower_btn.text = "主塔"
	tower_btn.custom_minimum_size = Vector2(96, 46)
	tower_btn.pressed.connect(func() -> void:
		AudioManager.play("door")
		SceneRouter.go_to_tower()
	)
	nav_row.add_child(tower_btn)

	var realm_btn := Button.new()
	realm_btn.text = "秘境"
	realm_btn.custom_minimum_size = Vector2(96, 46)
	realm_btn.pressed.connect(func() -> void:
		AudioManager.play("door")
		SceneRouter.enter_new_realm()
	)
	nav_row.add_child(realm_btn)

	sfx_btn = Button.new()
	sfx_btn.text = "🔊" if AudioManager.is_sfx_enabled() else "🔇"
	sfx_btn.custom_minimum_size = Vector2(54, 46)
	sfx_btn.pressed.connect(func() -> void:
		var now_on: bool = AudioManager.toggle_sfx()
		sfx_btn.text = "🔊" if now_on else "🔇"
		_show_toast("音效已%s。" % ("開啟" if now_on else "靜音"), 1.8)
	)
	nav_row.add_child(sfx_btn)

	var stats_btn := Button.new()
	stats_btn.text = "屬性"
	stats_btn.custom_minimum_size = Vector2(82, 46)
	stats_btn.pressed.connect(func() -> void:
		modals.open_tab("stats")
	)
	nav_row.add_child(stats_btn)

	var settings_btn := Button.new()
	settings_btn.text = "設定"
	settings_btn.custom_minimum_size = Vector2(82, 46)
	settings_btn.pressed.connect(func() -> void:
		modals.open_tab("settings")
	)
	nav_row.add_child(settings_btn)

	# 左上資源列正下方的精簡狀態膠囊（等級/EXP、主塔進度、居民人數、秘境環境強度）
	env_badge = PanelContainer.new()
	env_badge.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.78, 14, 14, 7))
	env_badge.position = Vector2(24, 86)
	env_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(env_badge)

	env_summary_label = Label.new()
	env_summary_label.add_theme_font_size_override("font_size", 17)
	env_summary_label.modulate = Color(0.95, 0.94, 0.80)
	env_badge.add_child(env_summary_label)

	# 3. 浮動提示條 Toast
	toast_panel = PanelContainer.new()
	toast_panel.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.92, 16, 18, 10))
	toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_panel.offset_top = 86
	toast_panel.offset_left = -380
	toast_panel.offset_right = 380
	toast_panel.visible = false
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_panel)

	toast_label = Label.new()
	toast_label.add_theme_font_size_override("font_size", 19)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.modulate = Color(1.0, 0.92, 0.56)
	toast_panel.add_child(toast_label)

	toast_timer = Timer.new()
	toast_timer.one_shot = true
	toast_timer.timeout.connect(func() -> void: toast_panel.visible = false)
	add_child(toast_timer)

	# 4. 右下角浮動控制群：縮放＋「建造模式」
	br_anchor = MarginContainer.new()
	br_anchor.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br_anchor.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	br_anchor.grow_vertical = Control.GROW_DIRECTION_BEGIN
	br_anchor.add_theme_constant_override("margin_right", 24)
	br_anchor.add_theme_constant_override("margin_bottom", 24)
	br_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(br_anchor)

	var br_vbox := VBoxContainer.new()
	br_vbox.add_theme_constant_override("separation", 10)
	br_vbox.alignment = BoxContainer.ALIGNMENT_END
	br_anchor.add_child(br_vbox)

	var zoom_panel := PanelContainer.new()
	zoom_panel.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.84, 16, 12, 8))
	br_vbox.add_child(zoom_panel)

	var zoom_row := HBoxContainer.new()
	zoom_row.add_theme_constant_override("separation", 6)
	zoom_panel.add_child(zoom_row)

	var zout_btn := Button.new()
	zout_btn.text = "－"
	zout_btn.custom_minimum_size = Vector2(54, 48)
	zout_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		canvas.zoom_by(0.82)
	)
	zoom_row.add_child(zout_btn)

	zoom_label = Label.new()
	zoom_label.text = "%d%%" % int(round(canvas.zoom * 100.0))
	zoom_label.custom_minimum_size = Vector2(62, 0)
	zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zoom_label.add_theme_font_size_override("font_size", 18)
	zoom_row.add_child(zoom_label)

	var zin_btn := Button.new()
	zin_btn.text = "＋"
	zin_btn.custom_minimum_size = Vector2(54, 48)
	zin_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		canvas.zoom_by(1.22)
	)
	zoom_row.add_child(zin_btn)

	var zreset_btn := Button.new()
	zreset_btn.text = "◎"
	zreset_btn.custom_minimum_size = Vector2(54, 48)
	zreset_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		canvas.reset_view()
	)
	zoom_row.add_child(zreset_btn)

	build_toggle_btn = Button.new()
	build_toggle_btn.text = "建造模式"
	build_toggle_btn.custom_minimum_size = Vector2(246, 58)
	build_toggle_btn.pressed.connect(_toggle_build_mode)
	br_vbox.add_child(build_toggle_btn)

	# 5. 底部可收合建造列（含：鋪路／拆路／市民房屋／4 環境設施／4 主要建築／免費收回）
	drawer_margin = MarginContainer.new()
	drawer_margin.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	drawer_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	drawer_margin.add_theme_constant_override("margin_left", 24)
	drawer_margin.add_theme_constant_override("margin_right", 290)
	drawer_margin.add_theme_constant_override("margin_bottom", 24)
	drawer_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(drawer_margin)

	build_drawer = PanelContainer.new()
	build_drawer.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.92, 16, 14, 8))
	build_drawer.visible = false
	drawer_margin.add_child(build_drawer)

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	build_drawer.add_child(scroll)

	var palette := HBoxContainer.new()
	palette.add_theme_constant_override("separation", 10)
	scroll.add_child(palette)

	# 道路工具（模擬市民風格：支援單指滑動連續鋪／拆）
	var road_add_btn := Button.new()
	road_add_btn.text = "鋪設\n道路"
	road_add_btn.icon = SpriteLibraryRef.get_tile("homeland_path")
	road_add_btn.expand_icon = true
	road_add_btn.custom_minimum_size = Vector2(138, 66)
	road_add_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		remove_mode = false
		road_mode = "paint"
		canvas.remove_mode = false
		canvas.road_mode = "paint"
		_show_toast("鋪路模式：點擊或滑動地塊即可連續鋪設石板路（免費）")
		_highlight_tools()
	)
	palette.add_child(road_add_btn)
	tool_buttons["__road_paint__"] = road_add_btn

	var road_rm_btn := Button.new()
	road_rm_btn.text = "移除\n道路"
	road_rm_btn.custom_minimum_size = Vector2(110, 66)
	road_rm_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		remove_mode = false
		road_mode = "erase"
		canvas.remove_mode = false
		canvas.road_mode = "erase"
		_show_toast("拆路模式：點擊或滑動即可移除石板路（免費）")
		_highlight_tools()
	)
	palette.add_child(road_rm_btn)
	tool_buttons["__road_erase__"] = road_rm_btn

	for bid: String in [
		"citizen_house",
		"env_spirit_tree", "env_water_spring", "env_fire_crystal", "env_earth_pillar",
		"forge", "alchemy_lab", "shop_stall", "talent_monument"
	]:
		var b_def: Dictionary = DataDB.get_building(bid)
		var btn := Button.new()
		btn.icon = SpriteLibraryRef.get_building(bid)
		btn.expand_icon = true
		btn.custom_minimum_size = Vector2(154, 66)
		btn.pressed.connect(func() -> void:
			AudioManager.play("tap")
			remove_mode = false
			road_mode = ""
			selected_id = bid
			canvas.remove_mode = false
			canvas.road_mode = ""
			canvas.selected_building_id = bid
			_show_toast("選擇放置：【%s】" % str(b_def.get("name_zh", bid)).split("／")[0])
			_highlight_tools()
		)
		palette.add_child(btn)
		tool_buttons[bid] = btn

	var rm_btn := Button.new()
	rm_btn.text = "收回建築\n(免費)"
	rm_btn.custom_minimum_size = Vector2(126, 66)
	rm_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		remove_mode = true
		road_mode = ""
		canvas.remove_mode = true
		canvas.road_mode = ""
		_show_toast("收回模式：點擊已放置建築或設施即可免費收回")
		_highlight_tools()
	)
	palette.add_child(rm_btn)
	tool_buttons["__remove__"] = rm_btn

	modals = HomelandModalsRef.new()
	add_child(modals)
	modals.message_emitted.connect(func(msg: String) -> void: _show_toast(msg))
	_highlight_tools()


func _toggle_build_mode() -> void:
	AudioManager.play("tap")
	build_mode = not build_mode
	if not build_mode:
		road_mode = ""
		canvas.road_mode = ""
	build_drawer.visible = build_mode
	canvas.build_mode = build_mode
	canvas.remove_mode = remove_mode
	build_toggle_btn.text = "完成建造" if build_mode else "建造模式"
	build_toggle_btn.modulate = Color(1.0, 0.90, 0.52) if build_mode else Color(1, 1, 1)
	if build_mode:
		_show_toast("建造模式：可鋪設道路、蓋市民房屋或擺放設施；再按一次完成")
	else:
		_show_toast("瀏覽模式：點擊鐵匠鋪／煉金屋／商店／天賦碑／市民房屋進入功能")
	_highlight_tools()
	canvas.queue_redraw()


func _on_road_painted(cell: Vector2i) -> void:
	if not build_mode or road_mode.is_empty():
		return
	var enable: bool = (road_mode == "paint")
	if GameState.set_road(cell, enable):
		AudioManager.play("step")
		SaveManager.save_game()


func _on_tile_clicked(cell: Vector2i) -> void:
	# 瀏覽模式：直接點擊功能建築（含市民房屋）進入對應面板
	if not build_mode:
		var obj: Dictionary = GameState.get_homeland_object_at(cell)
		if obj.is_empty():
			return
		var bid: String = str(obj.get("building_id", ""))
		var b_def: Dictionary = DataDB.get_building(bid)
		var feature: String = str(b_def.get("unlock_feature", ""))
		if not feature.is_empty():
			modals.open_tab(feature)
		elif str(b_def.get("category", "")) == "environment":
			AudioManager.play("tap")
			_show_toast("【%s】：秘境環境設施（可點「建造模式→收回建築」免費調整）" % str(b_def.get("name_zh", bid)))
		return

	if not road_mode.is_empty():
		_on_road_painted(cell)
		return

	if remove_mode:
		if GameState.remove_homeland_object_at(cell):
			AudioManager.play("build")
			SaveManager.save_game()
			_show_toast("已免費收回，環境權重已重算。")
		else:
			AudioManager.play("error")
			_show_toast("該格沒有設施。")
		return

	var block_reason: String = GameState.get_homeland_place_block_reason(selected_id, cell)
	if not block_reason.is_empty():
		AudioManager.play("error")
		var b_name: String = str(DataDB.get_building(selected_id).get("name_zh", selected_id)).split("／")[0]
		match block_reason:
			"limit_reached":
				_show_toast("【%s】最多只能建造 1 座（請先使用「收回建築」再換位置）" % b_name, 4.0)
			"out_of_bounds":
				_show_toast("無法放置：超出中央可建造區邊界。")
			"occupied":
				_show_toast("無法放置：該位置已有其他建築或設施。")
			_:
				_show_toast("無法放置此建築。")
		return

	GameState.place_homeland_object(selected_id, cell)
	AudioManager.play("build")
	SaveManager.save_game()
	var placed_name: String = str(DataDB.get_building(selected_id).get("name_zh", selected_id)).split("／")[0]
	_show_toast("已放置【%s】！" % placed_name)
	_highlight_tools()


func _highlight_tools() -> void:
	for k: String in tool_buttons.keys():
		var btn: Button = tool_buttons[k]
		if k == "__remove__":
			btn.modulate = Color(1.0, 0.72, 0.62) if (remove_mode and road_mode.is_empty()) else Color(1, 1, 1)
			continue
		if k == "__road_paint__":
			btn.modulate = Color(1.0, 0.92, 0.55) if road_mode == "paint" else Color(1, 1, 1)
			continue
		if k == "__road_erase__":
			btn.modulate = Color(1.0, 0.72, 0.62) if road_mode == "erase" else Color(1, 1, 1)
			continue
		var b_def: Dictionary = DataDB.get_building(k)
		var short_name: String = str(b_def.get("name_zh", k)).split("／")[0].left(4)
		var max_cnt: int = int(b_def.get("max_count", 0))
		if max_cnt > 0:
			var cur_cnt: int = GameState.count_homeland_building(k)
			btn.text = "%s\n%d/%d" % [short_name, cur_cnt, max_cnt]
		else:
			btn.text = "%s\n已放%d" % [short_name, GameState.count_homeland_building(k)]
		var active: bool = (not remove_mode and road_mode.is_empty() and k == selected_id)
		btn.modulate = Color(1.0, 0.92, 0.55) if active else Color(1, 1, 1)


func _show_toast(msg: String, duration: float = 3.2) -> void:
	if toast_label == null or toast_panel == null:
		return
	toast_label.text = msg
	toast_panel.visible = true
	toast_timer.start(duration)


func _refresh() -> void:
	var mats: Dictionary = GameState.player.get("materials", {})
	var weights: Dictionary = GameState.homeland.get("computed_env_weights", {})
	var values := {
		"gold": int(mats.get("gold", 0)),
		"wood_log": int(mats.get("wood_log", 0)),
		"stone_chunk": int(mats.get("stone_chunk", 0)),
		"wood_shard": int(mats.get("wood_shard", 0)),
		"water_shard": int(mats.get("water_shard", 0)),
		"fire_shard": int(mats.get("fire_shard", 0)),
		"earth_shard": int(mats.get("earth_shard", 0)),
		"hp": int(GameState.player.get("hp", 120)),
		"mp": int(GameState.player.get("mp", 50))
	}
	for ikey: String in icon_count_labels.keys():
		(icon_count_labels[ikey] as Label).text = str(int(values.get(ikey, 0)))

	if sfx_btn != null:
		sfx_btn.text = "🔊" if AudioManager.is_sfx_enabled() else "🔇"

	if env_summary_label != null:
		var lv: int = int(GameState.player.get("level", 1))
		var res_count: int = (GameState.player.get("residents", []) as Array).size()
		var res_cap: int = GameState.get_housing_capacity()
		env_summary_label.text = "Lv.%d（EXP %d/%d）｜ 主塔 %dF ｜ 居民 %d/%d ｜ 秘境強度 木%d 水%d 火%d 土%d" % [
			lv,
			int(GameState.player.get("exp", 0)),
			GameState.get_exp_to_next_level(lv),
			int(GameState.tower.get("current_floor", 1)),
			res_count, res_cap,
			int(weights.get("wood", 0)), int(weights.get("water", 0)),
			int(weights.get("fire", 0)), int(weights.get("earth", 0))
		]
	_highlight_tools()
	canvas.queue_redraw()


func _on_transition_blocked(reason: String) -> void:
	AudioManager.play("error")
	_show_toast("切換被阻擋：%s" % reason)
