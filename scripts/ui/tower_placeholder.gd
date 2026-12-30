extends Control
## 固定主塔可玩介面：2.5D 等角移動、鏡頭跟隨縮放、等角虛擬方向鍵、鑰匙開門、寶箱、樓梯、主題傳送點與怪物檢視。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const TowerCanvasRef = preload("res://scripts/world/tower_canvas.gd")
const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")
const IsoDPadRef = preload("res://scripts/ui/iso_dpad.gd")
const EnemyScalerRef = preload("res://scripts/core/enemy_scaler.gd")
const EquipmentGridUIRef = preload("res://scripts/ui/equipment_grid_ui.gd")
const TouchScrollContainerRef = preload("res://scripts/ui/touch_scroll_container.gd")
const CombatEngineRef = preload("res://scripts/core/combat_engine.gd")
const TowerClearModalRef = preload("res://scripts/ui/tower_clear_modal.gd")
const LootDropBannerRef = preload("res://scripts/ui/loot_drop_banner.gd")

const STEP_DURATION: float = 0.15

var root_margin: MarginContainer
var canvas: TowerCanvasRef
var dpad: IsoDPadRef
var zoom_label: Label
var fx_layer: Control
var title_label: Label
var info_label: Label
var status_label: Label
var hp_bar: ProgressBar
var mp_bar: ProgressBar
var exp_bar: ProgressBar
var diff_btn: Button
var reset_nm_btn: Button
var sweep_floor_btn: Button
var storage_btn: Button
var checkpoint_buttons: Dictionary = {}
var floor_data: Dictionary = {}
var is_moving: bool = false
var _confirm_reset_nm: bool = false


func _ready() -> void:
	_build_ui()
	UIThemeHelperRef.apply_safe_margins(root_margin, 20, 14, 20, 14)
	GameState.state_changed.connect(_refresh)
	SceneRouter.transition_blocked.connect(_on_transition_blocked)
	_load_current_floor()
	canvas.snap_camera_to_player()
	if not SceneRouter.last_tower_notice.is_empty():
		status_label.text = SceneRouter.last_tower_notice
		SceneRouter.last_tower_notice = ""
	if not SceneRouter.pending_tower_clear_summary.is_empty():
		var clr_sum: Dictionary = SceneRouter.pending_tower_clear_summary.duplicate(true)
		SceneRouter.pending_tower_clear_summary = {}
		TowerClearModalRef.open(self, clr_sum, _on_enter_nightmare_from_clear)


func _on_enter_nightmare_from_clear() -> void:
	if GameState.set_tower_difficulty("nightmare"):
		SaveManager.save_game()
		AudioManager.play("door")
		_load_current_floor()
		canvas.snap_camera_to_player()
		status_label.text = "🔥 已切換至【惡夢主塔 NG+】！全怪物強化＋額外詞綴，擊殺掉落高裝等裝備、星鑽與加碼功能卡！"


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		for mname: String in ["TowerClearModal", "LootDropBanner", "TowerStorageModal", "EnemyInspectModal"]:
			var m_node: Node = get_node_or_null(mname)
			if m_node != null:
				m_node.queue_free()
				return
		SceneRouter.go_to_homeland()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.10, 0.13, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	root_margin = MarginContainer.new()
	root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 20)
	root_margin.add_theme_constant_override("margin_right", 20)
	root_margin.add_theme_constant_override("margin_top", 14)
	root_margin.add_theme_constant_override("margin_bottom", 14)
	add_child(root_margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	root_margin.add_child(root)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 8)
	root.add_child(top_bar)

	title_label = Label.new()
	title_label.text = "固定主塔"
	title_label.add_theme_font_size_override("font_size", 24)
	title_label.modulate = Color(1.0, 0.90, 0.60)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_label)

	diff_btn = Button.new()
	diff_btn.text = "🔥 惡夢主塔"
	diff_btn.custom_minimum_size = Vector2(138, 46)
	diff_btn.visible = false
	diff_btn.pressed.connect(_toggle_tower_difficulty)
	top_bar.add_child(diff_btn)

	reset_nm_btn = Button.new()
	reset_nm_btn.text = "重置惡夢"
	reset_nm_btn.custom_minimum_size = Vector2(118, 46)
	reset_nm_btn.visible = false
	reset_nm_btn.modulate = Color(1.0, 0.72, 0.68)
	reset_nm_btn.pressed.connect(_on_reset_nightmare_pressed)
	top_bar.add_child(reset_nm_btn)

	sweep_floor_btn = Button.new()
	sweep_floor_btn.text = "⚡ 掃蕩弱怪"
	sweep_floor_btn.custom_minimum_size = Vector2(158, 46)
	sweep_floor_btn.visible = false
	sweep_floor_btn.modulate = Color(0.68, 1.0, 0.72)
	sweep_floor_btn.pressed.connect(_on_floor_quick_sweep_pressed)
	top_bar.add_child(sweep_floor_btn)

	storage_btn = Button.new()
	storage_btn.text = "儲物空間"
	storage_btn.custom_minimum_size = Vector2(124, 46)
	storage_btn.modulate = Color(0.90, 0.96, 1.0)
	storage_btn.pressed.connect(func() -> void:
		if is_moving:
			return
		AudioManager.play("tap")
		_open_storage_modal()
	)
	top_bar.add_child(storage_btn)

	var hp_btn := Button.new()
	hp_btn.text = "小HP藥"
	hp_btn.custom_minimum_size = Vector2(102, 46)
	hp_btn.pressed.connect(func() -> void: _drink_potion("hp_potion_small"))
	top_bar.add_child(hp_btn)

	var hpl_btn := Button.new()
	hpl_btn.text = "大HP藥"
	hpl_btn.custom_minimum_size = Vector2(102, 46)
	hpl_btn.pressed.connect(func() -> void: _drink_potion("hp_potion_large"))
	top_bar.add_child(hpl_btn)

	var home_btn := Button.new()
	home_btn.text = "切換回家園"
	home_btn.custom_minimum_size = Vector2(136, 46)
	home_btn.pressed.connect(func() -> void:
		AudioManager.play("door")
		SceneRouter.go_to_homeland()
	)
	top_bar.add_child(home_btn)

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 12)
	root.add_child(middle)

	var map_container := Control.new()
	map_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_child(map_container)

	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.55, 0.62, 0.72, 0.72), 0.94, 2, 2))
	map_container.add_child(frame)

	canvas = TowerCanvasRef.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.tile_clicked.connect(_on_tile_clicked)
	canvas.zoom_changed.connect(func(z: float) -> void:
		if zoom_label != null:
			zoom_label.text = "%d%%" % int(round(z * 100.0))
	)
	frame.add_child(canvas)

	# 左下懸浮等角方向鍵
	dpad = IsoDPadRef.new()
	dpad.set_center_label("⚔")
	dpad.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	dpad.offset_left = 12
	dpad.offset_bottom = -12
	dpad.offset_top = -208
	dpad.offset_right = 228
	dpad.direction_pressed.connect(_on_dpad_dir)
	dpad.action_pressed.connect(_on_dpad_center_action)
	map_container.add_child(dpad)

	# 右上懸浮縮放條
	var zoom_panel := PanelContainer.new()
	zoom_panel.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.84, 14, 8, 5))
	zoom_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	zoom_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	zoom_panel.offset_right = -12
	zoom_panel.offset_top = 12
	map_container.add_child(zoom_panel)

	var z_row := HBoxContainer.new()
	z_row.add_theme_constant_override("separation", 4)
	zoom_panel.add_child(z_row)

	var zout := Button.new()
	zout.text = "－"
	zout.custom_minimum_size = Vector2(44, 40)
	zout.focus_mode = Control.FOCUS_NONE
	zout.pressed.connect(func() -> void:
		AudioManager.play("tap")
		canvas.zoom_by(0.86)
	)
	z_row.add_child(zout)

	zoom_label = Label.new()
	zoom_label.text = "%d%%" % int(round(canvas.zoom * 100.0))
	zoom_label.custom_minimum_size = Vector2(54, 0)
	zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zoom_label.add_theme_font_size_override("font_size", 16)
	z_row.add_child(zoom_label)

	var zin := Button.new()
	zin.text = "＋"
	zin.custom_minimum_size = Vector2(44, 40)
	zin.focus_mode = Control.FOCUS_NONE
	zin.pressed.connect(func() -> void:
		AudioManager.play("tap")
		canvas.zoom_by(1.16)
	)
	z_row.add_child(zin)

	var zreset := Button.new()
	zreset.text = "◎"
	zreset.custom_minimum_size = Vector2(44, 40)
	zreset.focus_mode = Control.FOCUS_NONE
	zreset.pressed.connect(func() -> void:
		AudioManager.play("tap")
		canvas.reset_camera()
	)
	z_row.add_child(zreset)

	# 精簡右側欄
	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(308, 0)
	side.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.76, 0.66, 0.44, 0.78), 0.88, 12, 10))
	middle.add_child(side)

	var side_vbox := VBoxContainer.new()
	side_vbox.add_theme_constant_override("separation", 8)
	side.add_child(side_vbox)

	hp_bar = _make_bar(UIThemeHelperRef.make_bar_style(Color(0.18, 0.08, 0.08, 0.9), Color(0.32, 0.82, 0.44, 1.0), 8), 22)
	side_vbox.add_child(hp_bar)
	mp_bar = _make_bar(UIThemeHelperRef.make_bar_style(Color(0.08, 0.12, 0.22, 0.9), Color(0.28, 0.64, 0.98, 1.0), 8), 20)
	side_vbox.add_child(mp_bar)
	exp_bar = _make_bar(UIThemeHelperRef.make_bar_style(Color(0.18, 0.15, 0.08, 0.9), Color(0.95, 0.78, 0.28, 1.0), 8), 18)
	side_vbox.add_child(exp_bar)

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 17)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_vbox.add_child(info_label)

	var cp_hdr := Label.new()
	cp_hdr.text = "【主題區傳送】"
	cp_hdr.add_theme_font_size_override("font_size", 17)
	cp_hdr.modulate = Color(1.0, 0.90, 0.56)
	side_vbox.add_child(cp_hdr)

	var cp_grid := GridContainer.new()
	cp_grid.columns = 2
	cp_grid.add_theme_constant_override("h_separation", 6)
	cp_grid.add_theme_constant_override("v_separation", 6)
	side_vbox.add_child(cp_grid)

	for cp_floor: int in [1, 6, 11, 16]:
		var f_num: int = cp_floor
		var theme_name: String = str(DataDB.get_theme_for_floor(f_num).get("name_zh", "%dF" % f_num))
		var cp_btn := Button.new()
		cp_btn.text = "%dF %s" % [f_num, theme_name.left(2)]
		cp_btn.custom_minimum_size = Vector2(0, 40)
		cp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cp_btn.pressed.connect(func() -> void: _teleport_to_checkpoint(f_num))
		cp_grid.add_child(cp_btn)
		checkpoint_buttons[f_num] = cp_btn

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 18)
	status_label.modulate = Color(0.96, 0.84, 0.46)
	status_label.text = "可用左下等角方向鍵或點擊地板移動；撞怪物直接開戰，點遠處怪可檢視弱點。"
	root.add_child(status_label)

	fx_layer = Control.new()
	fx_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fx_layer)


func _on_dpad_dir(delta: Vector2i) -> void:
	if is_moving or floor_data.is_empty():
		return
	var target: Vector2i = _get_player_cell() + delta
	var gs: Array = floor_data.get("grid_size", [9, 9])
	if not IsoGridRef.is_in_bounds(target, Vector2i(int(gs[0]), int(gs[1]))):
		AudioManager.play("error")
		status_label.text = "已達樓層邊界。"
		return
	_on_tile_clicked(target)


func _on_dpad_center_action() -> void:
	if is_moving or floor_data.is_empty():
		return
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	var delta: Dictionary = GameState.get_floor_delta(floor_num)
	var pc: Vector2i = _get_player_cell()
	for n: Vector2i in IsoGridRef.get_neighbors4(pc):
		var e: Dictionary = _find_enemy_at(n, delta)
		if not e.is_empty():
			_start_combat(floor_num, e)
			return
		var d: Dictionary = _find_door_at(n, delta)
		if not d.is_empty():
			_on_tile_clicked(n)
			return
	status_label.text = "周圍 1 格沒有可互動的怪物或鎖門。"


func _make_bar(styles: Dictionary, height: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, height)
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", styles["bg"])
	bar.add_theme_stylebox_override("fill", styles["fg"])
	var val_lbl := Label.new()
	val_lbl.name = "ValueLabel"
	val_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 14)
	val_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	val_lbl.add_theme_constant_override("outline_size", 3)
	bar.add_child(val_lbl)
	return bar


func _update_bar(bar: ProgressBar, cur: int, max_v: int, prefix: String) -> void:
	var safe_max: int = max(1, max_v)
	bar.max_value = safe_max
	bar.value = clampi(cur, 0, safe_max)
	var lbl: Label = bar.get_node_or_null("ValueLabel")
	if lbl != null:
		lbl.text = "%s %d/%d" % [prefix, max(0, cur), safe_max]


func _spawn_cell_popup(cell: Vector2i, text_val: String, col: Color) -> void:
	if canvas == null or fx_layer == null or not is_inside_tree():
		return
	var local_pos: Vector2 = canvas.cell_to_world_pos(Vector2(float(cell.x), float(cell.y)))
	var fx_pos: Vector2 = canvas.get_global_rect().position + local_pos - fx_layer.get_global_rect().position + Vector2(0, -34)
	UIThemeHelperRef.spawn_floating_text(fx_layer, fx_pos, text_val, col, 24, 52.0, 0.90)


func _teleport_to_checkpoint(target_floor: int) -> void:
	if is_moving:
		return
	var max_unlocked: int = GameState.get_tower_unlocked_max_floor()
	if target_floor > max_unlocked:
		AudioManager.play("error")
		status_label.text = "尚未解鎖 %dF！" % target_floor
		return
	var tdata: Dictionary = DataDB.get_tower_floor(target_floor)
	if tdata.is_empty():
		return
	var start_arr: Array = tdata.get("start_cell", [1, 7])
	GameState.set_tower_floor(target_floor, start_arr)
	SaveManager.save_game()
	AudioManager.play("door")
	_load_current_floor()
	canvas.set_state(floor_data, GameState.get_floor_delta(target_floor), _get_player_cell(), true)
	canvas.snap_camera_to_player()
	var mode_tag: String = "惡夢主塔" if GameState.is_tower_nightmare() else "主塔"
	status_label.text = "已傳送至%s %dF（%s）！" % [mode_tag, target_floor, str(DataDB.get_theme_for_floor(target_floor).get("name_zh", ""))]


func _toggle_tower_difficulty() -> void:
	if is_moving or not GameState.is_tower_nightmare_unlocked():
		return
	_confirm_reset_nm = false
	var target_diff: String = "normal" if GameState.is_tower_nightmare() else "nightmare"
	if GameState.set_tower_difficulty(target_diff):
		SaveManager.save_game()
		AudioManager.play("door")
		_load_current_floor()
		canvas.snap_camera_to_player()
		if target_diff == "nightmare":
			status_label.text = "🔥 已切換至【惡夢主塔 NG+】！全怪物強化＋額外詞綴，擊殺掉落高裝等裝備、星鑽與加碼功能卡！"
		else:
			status_label.text = "🛡 已切回【普通主塔】，原有樓層進度已完整保留。"


func _on_reset_nightmare_pressed() -> void:
	if is_moving or not GameState.is_tower_nightmare():
		return
	if not _confirm_reset_nm:
		_confirm_reset_nm = true
		reset_nm_btn.text = "確定重置？"
		AudioManager.play("tap")
		status_label.text = "再次點擊「確定重置？」將重置惡夢 1～20F 怪物、寶箱與鎖門（傳送點解鎖與背包物品皆保留）。"
		return
	_confirm_reset_nm = false
	if GameState.reset_nightmare_tower_run():
		SaveManager.save_game()
		AudioManager.play("level_up")
		_load_current_floor()
		canvas.snap_camera_to_player()
		status_label.text = "🔥 惡夢主塔已重置！1～20F 怪物、頭目與寶箱全面重生，回到惡夢 1F！"


func _load_current_floor() -> void:
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	floor_data = DataDB.get_tower_floor(floor_num)
	if floor_data.is_empty():
		floor_num = 1
		GameState.set_tower_floor(1)
		floor_data = DataDB.get_tower_floor(1)

	var pc_arr: Array = GameState.tower.get("player_cell", [])
	if pc_arr.size() != 2 or _is_wall(Vector2i(int(pc_arr[0]), int(pc_arr[1]))):
		var start_arr: Array = floor_data.get("start_cell", [1, 7])
		GameState.tower["player_cell"] = [int(start_arr[0]), int(start_arr[1])]
	_refresh()


func _is_wall(cell: Vector2i) -> bool:
	for w_var: Variant in floor_data.get("walls", []):
		var w: Array = w_var
		if int(w[0]) == cell.x and int(w[1]) == cell.y:
			return true
	return false


func _get_player_cell() -> Vector2i:
	var arr: Array = GameState.tower.get("player_cell", [1, 7])
	return Vector2i(int(arr[0]), int(arr[1]))


func _open_storage_modal() -> void:
	var old_modal: Node = get_node_or_null("TowerStorageModal")
	if old_modal != null:
		old_modal.queue_free()

	var layer := CanvasLayer.new()
	layer.name = "TowerStorageModal"
	layer.layer = 20
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.04, 0.04, 0.07, 0.80)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 90)
	margin.add_theme_constant_override("margin_right", 90)
	margin.add_theme_constant_override("margin_top", 50)
	margin.add_theme_constant_override("margin_bottom", 50)
	layer.add_child(margin)
	UIThemeHelperRef.apply_safe_margins(margin, 90, 50, 90, 50)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.96, 16, 0, 0))
	margin.add_child(frame)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 24)
	pad.add_theme_constant_override("margin_right", 24)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 18)
	frame.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	pad.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title := Label.new()
	title.text = "主塔儲物空間（非戰鬥可即時換裝與補血／補魔）"
	title.add_theme_font_size_override("font_size", 26)
	title.modulate = Color(1.0, 0.90, 0.62)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "關閉"
	close_btn.custom_minimum_size = Vector2(120, 46)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	hdr.add_child(close_btn)

	var p_bar := HBoxContainer.new()
	p_bar.add_theme_constant_override("separation", 8)
	vbox.add_child(p_bar)

	var feedback_lbl := Label.new()
	feedback_lbl.add_theme_font_size_override("font_size", 17)
	feedback_lbl.modulate = Color(0.75, 0.96, 0.78)
	feedback_lbl.text = "點擊方格檢視裝備數值，非戰鬥狀態下可直接穿戴或卸下。"
	vbox.add_child(feedback_lbl)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	vbox.add_child(split)

	var left_scroll: ScrollContainer = TouchScrollContainerRef.new()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(left_scroll)
	var left_box := VBoxContainer.new()
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_box.add_theme_constant_override("separation", 10)
	left_scroll.add_child(left_box)

	var detail_card := PanelContainer.new()
	detail_card.custom_minimum_size = Vector2(440, 0)
	detail_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.86, 0.72, 0.44, 0.85), 0.90, 16, 14))
	split.add_child(detail_card)
	var detail_scroll: ScrollContainer = TouchScrollContainerRef.new()
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_card.add_child(detail_scroll)
	var detail_box := VBoxContainer.new()
	detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_box.add_theme_constant_override("separation", 10)
	detail_scroll.add_child(detail_box)

	var st_state := {"source": "equipped", "slot": "weapon", "inv_idx": -1, "filter": "all"}
	var render_ref := {"fn": Callable()}
	render_ref["fn"] = func() -> void:
		for ch_p: Node in p_bar.get_children():
			ch_p.queue_free()
		var cons_d: Dictionary = GameState.player.get("consumables", {})
		for cid: String in ["hp_potion_small", "hp_potion_large", "mp_potion_small", "mp_potion_large"]:
			var potion_id: String = cid
			var cnt: int = int(cons_d.get(potion_id, 0))
			var idef: Dictionary = DataDB.get_item(potion_id)
			var pbtn := Button.new()
			pbtn.text = "%s ×%d" % [str(idef.get("name_zh", potion_id)), cnt]
			pbtn.custom_minimum_size = Vector2(180, 44)
			pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pbtn.disabled = cnt <= 0
			pbtn.pressed.connect(func() -> void:
				_drink_potion(potion_id)
				feedback_lbl.text = status_label.text
				(render_ref["fn"] as Callable).call()
			)
			p_bar.add_child(pbtn)

		for ch: Node in left_box.get_children():
			ch.queue_free()
		var equip: Dictionary = GameState.player.get("equipment", {})
		var inv: Array = GameState.player.get("inventory_equipment", [])
		var slot_labels := {"weapon": "武器", "armor": "防具", "accessory_1": "飾品1", "accessory_2": "飾品2"}

		var eq_hdr := Label.new()
		eq_hdr.text = "【目前穿戴（點擊可檢視或卸下）】"
		eq_hdr.add_theme_font_size_override("font_size", 19)
		eq_hdr.modulate = Color(1.0, 0.90, 0.58)
		left_box.add_child(eq_hdr)

		var worn_row := HBoxContainer.new()
		worn_row.add_theme_constant_override("separation", 10)
		left_box.add_child(worn_row)
		for sk: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
			var slot_key: String = sk
			var is_sel: bool = (str(st_state["source"]) == "equipped" and str(st_state["slot"]) == slot_key)
			var tile: Button = EquipmentGridUIRef.make_item_grid_tile(equip.get(slot_key, null), is_sel, str(slot_labels[slot_key]), Vector2(96, 96), true)
			tile.pressed.connect(func() -> void:
				AudioManager.play("tap")
				st_state["source"] = "equipped"
				st_state["slot"] = slot_key
				(render_ref["fn"] as Callable).call()
			)
			worn_row.add_child(tile)

		var flt_row := HBoxContainer.new()
		flt_row.add_theme_constant_override("separation", 6)
		left_box.add_child(flt_row)
		var inv_hdr := Label.new()
		inv_hdr.text = "【背包（%d 件）】" % inv.size()
		inv_hdr.add_theme_font_size_override("font_size", 19)
		inv_hdr.modulate = Color(0.84, 0.92, 1.0)
		inv_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flt_row.add_child(inv_hdr)
		for fp: Array in [["all", "全部"], ["weapon", "武器"], ["armor", "防具"], ["accessory", "飾品"]]:
			var fid: String = str(fp[0])
			var fbtn := Button.new()
			fbtn.text = str(fp[1])
			fbtn.custom_minimum_size = Vector2(68, 36)
			fbtn.modulate = Color(1.0, 0.90, 0.44) if str(st_state["filter"]) == fid else Color(1, 1, 1)
			fbtn.pressed.connect(func() -> void:
				AudioManager.play("tap")
				st_state["filter"] = fid
				(render_ref["fn"] as Callable).call()
			)
			flt_row.add_child(fbtn)

		var grid := GridContainer.new()
		grid.columns = 5
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		left_box.add_child(grid)
		var shown_cnt: int = 0
		for i in range(inv.size()):
			var idx: int = i
			var eq_d: Dictionary = inv[idx]
			if not EquipmentGridUIRef.matches_filter(eq_d, str(st_state["filter"])):
				continue
			shown_cnt += 1
			var is_sel_b: bool = (str(st_state["source"]) == "inventory" and int(st_state["inv_idx"]) == idx)
			var btile: Button = EquipmentGridUIRef.make_item_grid_tile(eq_d, is_sel_b, "", Vector2(92, 92), false)
			btile.pressed.connect(func() -> void:
				AudioManager.play("tap")
				st_state["source"] = "inventory"
				st_state["inv_idx"] = idx
				(render_ref["fn"] as Callable).call()
			)
			grid.add_child(btile)
		if shown_cnt == 0:
			var empty_l := Label.new()
			empty_l.text = "此分類暫無背包裝備。"
			empty_l.add_theme_font_size_override("font_size", 17)
			empty_l.modulate = Color(0.76, 0.78, 0.84)
			left_box.add_child(empty_l)

		var mat_hdr := Label.new()
		mat_hdr.text = "【鑰匙・符文・功能卡・材料】"
		mat_hdr.add_theme_font_size_override("font_size", 19)
		mat_hdr.modulate = Color(0.92, 0.88, 0.72)
		left_box.add_child(mat_hdr)
		var key_cnt: int = int(GameState.player.get("keys", {}).get("key_gold", 0))
		var rune_cnt: int = 0
		for rk: Variant in (GameState.player.get("runes", {}) as Dictionary).values():
			rune_cnt += int(rk)
		var card_cnt: int = GameState.get_total_craft_cards()
		var mat_lbl := Label.new()
		mat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mat_lbl.add_theme_font_size_override("font_size", 16)
		mat_lbl.text = "金鑰匙 ×%d｜符文：%d｜功能卡：%d｜星鑽：%d\n材料：%s" % [
			key_cnt, rune_cnt, card_cnt, GameState.get_gems(),
			DataDB.format_materials(GameState.player.get("materials", {}))
		]
		left_box.add_child(mat_lbl)

		if str(st_state["source"]) == "inventory" and int(st_state["inv_idx"]) >= 0 and int(st_state["inv_idx"]) < inv.size():
			var sel_idx: int = int(st_state["inv_idx"])
			var sel_eq: Dictionary = inv[sel_idx]
			EquipmentGridUIRef.populate_readonly_detail(detail_box, sel_eq, "背包中", "", true)
			var block_reason: String = GameState.get_equip_block_reason(sel_eq)
			var eq_btn := Button.new()
			eq_btn.text = "穿戴此裝備" if block_reason.is_empty() else ("無法穿戴（%s）" % block_reason)
			eq_btn.custom_minimum_size = Vector2(0, 48)
			eq_btn.disabled = not block_reason.is_empty()
			eq_btn.modulate = Color(0.68, 1.0, 0.72) if block_reason.is_empty() else Color(0.80, 0.80, 0.84)
			eq_btn.pressed.connect(func() -> void:
				var eq_name: String = str(sel_eq.get("name_zh", "裝備"))
				if GameState.equip_from_inventory(sel_idx):
					SaveManager.save_game()
					AudioManager.play("coin")
					feedback_lbl.text = "已穿戴【%s】！" % eq_name
					status_label.text = "已更換裝備：【%s】！" % eq_name
					var new_inv: Array = GameState.player.get("inventory_equipment", [])
					if sel_idx >= new_inv.size():
						st_state["source"] = "equipped"
						st_state["inv_idx"] = -1
					(render_ref["fn"] as Callable).call()
			)
			detail_box.add_child(eq_btn)
		else:
			var sk_sel: String = str(st_state["slot"])
			var worn_var: Variant = equip.get(sk_sel, null)
			EquipmentGridUIRef.populate_readonly_detail(detail_box, worn_var, "穿戴於：" + str(slot_labels.get(sk_sel, "")), "", false)
			if typeof(worn_var) == TYPE_DICTIONARY:
				var un_btn := Button.new()
				un_btn.text = "卸下至背包"
				un_btn.custom_minimum_size = Vector2(0, 48)
				un_btn.modulate = Color(1.0, 0.84, 0.62)
				un_btn.pressed.connect(func() -> void:
					var w_name: String = str((worn_var as Dictionary).get("name_zh", "裝備"))
					if GameState.unequip_to_inventory(sk_sel):
						SaveManager.save_game()
						AudioManager.play("tap")
						feedback_lbl.text = "已將【%s】卸下至背包。" % w_name
						status_label.text = "已卸下【%s】。" % w_name
						(render_ref["fn"] as Callable).call()
				)
				detail_box.add_child(un_btn)

	(render_ref["fn"] as Callable).call()
	layer.tree_exited.connect(func() -> void:
		render_ref["fn"] = Callable()
		render_ref.clear()
	)


func _open_enemy_inspect_modal(enemy_entry: Dictionary) -> void:
	var old_modal: Node = get_node_or_null("EnemyInspectModal")
	if old_modal != null:
		old_modal.queue_free()

	var eid: String = str(enemy_entry.get("enemy_id", "wood_treant"))
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	var is_nm: bool = GameState.is_tower_nightmare()
	var enemy_unit: Dictionary = GameState.build_tower_enemy_unit(enemy_entry, floor_num)
	var def: Dictionary = enemy_unit.get("_def", DataDB.get_enemy(eid))
	var max_hp: int = int(enemy_unit["max_hp"])
	var atk: int = int(enemy_unit["atk"])
	var def_v: int = int(enemy_unit["def"])
	var spd: int = int(enemy_unit["speed"])
	var hero_preview: Dictionary = GameState.build_player_combat_unit()
	var sim_eng := CombatEngineRef.new(
		DataDB.elements_raw,
		DataDB.statuses_by_id,
		DataDB.combat_balance,
		DataDB.skills_by_id,
		DataDB.items_by_id
	)
	var sweep_sim: Dictionary = sim_eng.simulate_quick_sweep(hero_preview, enemy_unit, "tower")
	var elem_id: String = str(def.get("element", "physical"))
	var elem_def: Dictionary = DataDB.get_element(elem_id)
	var weak_names: PackedStringArray = []
	for w: Variant in elem_def.get("weak_to", []):
		weak_names.append(DataDB.get_element_display_name(str(w)))
	var elem_col := Color(str(elem_def.get("color_hex", "#ECEFF1")))

	var layer := CanvasLayer.new()
	layer.name = "EnemyInspectModal"
	layer.layer = 20
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.03, 0.03, 0.06, 0.72)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(680, 360)
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.95, 0.36, 0.42) if is_nm else elem_col, 0.96, 26, 22))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "%s%s（%s屬性｜%dF）" % ["★ BOSS " if bool(def.get("is_boss", false)) else "", str(enemy_unit.get("name_zh", eid)), DataDB.get_element_display_name(elem_id), floor_num]
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = Color(1.0, 0.58, 0.56) if is_nm else elem_col.lightened(0.25)
	vbox.add_child(title)

	var on_hit: Variant = def.get("on_hit_status", null)
	var on_hit_str: String = "無"
	if typeof(on_hit) == TYPE_DICTIONARY:
		var oh_d: Dictionary = on_hit
		var st_def: Dictionary = DataDB.get_status(str(oh_d.get("id", oh_d.get("status_id", ""))))
		on_hit_str = "%s（機率 %.0f%%）" % [str(st_def.get("name_zh", "")), float(oh_d.get("chance", 0.0)) * 100.0]

	var elem_map: Dictionary = DataDB.realm_rules.get("reverse_drop", {}).get("element_material_map", {})
	var drop_mat_id: String = str(elem_map.get(elem_id, ""))
	var drop_mat_zh: String = str(DataDB.get_item(drop_mat_id).get("name_zh", "無")) if not drop_mat_id.is_empty() else "無"
	var af_str: String = EnemyScalerRef.format_enemy_affixes(enemy_unit)
	var base_c: float = float(enemy_unit.get("base_crit_chance", 0.05)) * 100.0
	var inc_c: float = float(enemy_unit.get("crit_chance_increased_ratio", 0.0)) * 100.0
	var tot_c: float = float(enemy_unit.get("total_crit_chance", 0.05)) * 100.0
	var crit_line: String = ("%.1f%%（基本 %.0f%% × (1+%.0f%%)）" % [tot_c, base_c, inc_c]) if inc_c > 0.1 else ("%.1f%%" % tot_c)
	var dmg_b: int = int(round(float(enemy_unit.get("damage_bonus_ratio", 0.0)) * 100.0))
	var dmg_tag: String = ("｜傷害 +%d%%" % dmg_b) if dmg_b > 0 else ""
	var nm_cfg: Dictionary = (DataDB.combat_balance.get("tower_rules", {}) as Dictionary).get("nightmare_mode", {})
	var exp_preview: int = max(1, int(round(float(int(def.get("base_exp", 15))) * (float(nm_cfg.get("exp_mult", 1.75)) if is_nm else 1.0))))
	var nm_loot_note: String = ("｜惡夢高裝等裝備(iLv.%d)與加碼獎勵" % (floor_num + int(nm_cfg.get("equip_ilvl_bonus", 8)))) if is_nm else ""
	var p2_line: String = ""
	if typeof(def.get("phase2", null)) == TYPE_DICTIONARY:
		var p2_d: Dictionary = def["phase2"]
		p2_line = "\n⚠ 半血二階【%s】：%s" % [str(p2_d.get("title_zh", "二階")), str(p2_d.get("desc_zh", ""))]
	if int(enemy_unit.get("barrier_max", 0)) > 0:
		var be_id: String = str(enemy_unit.get("barrier_element", enemy_unit.get("element", "wood")))
		var be_weak: PackedStringArray = []
		for bw_v: Variant in DataDB.get_element(be_id).get("weak_to", []):
			be_weak.append(DataDB.get_element_display_name(str(bw_v)))
		p2_line += "\n🛡 元素護盾：[%s] %d 格（弱 %s 削 2｜減傷 45%%｜破盾暈眩+易傷）" % [
			DataDB.get_element_display_name(be_id),
			int(enemy_unit.get("barrier_max", 0)),
			"/".join(be_weak) if not be_weak.is_empty() else "無"
		]
	var cs_d: Dictionary = enemy_unit.get("charge_skill", {})
	if not cs_d.is_empty():
		p2_line += "\n🔥 蓄力大招【%s】：每 %d 回合蓄力（%.1f×｜防禦可完美格擋反擊）" % [
			str(cs_d.get("name_zh", "重擊")),
			int(cs_d.get("every_turns", 3)),
			float(cs_d.get("damage_mult", 1.8))
		]
	var sweep_note: String = ""
	if bool(sweep_sim.get("eligible", false)):
		var pier_note: String = "（敵攻破防，已計入承傷）" if bool(sweep_sim.get("enemy_pierces_hero", false)) else "（防禦佔優）"
		sweep_note = "\n⚡ 可一鍵清掃！%d 回合破防擊殺（預估扣 -%d HP，勝後剩 %d HP）%s" % [
			int(sweep_sim.get("turns", 1)),
			int(sweep_sim.get("hp_cost", 0)),
			int(sweep_sim.get("remaining_hp", 1)),
			pier_note
		]
	elif str(sweep_sim.get("reason", "")) == "boss":
		sweep_note = "\n（頭目戰禁止清掃，請移動至相鄰格開啟正式戰鬥）"
	elif str(sweep_sim.get("reason", "")) == "cannot_pierce_def":
		sweep_note = "\n（無法清掃：我方攻擊 %d ≤ 敵方防禦 %d，尚未破防；請先提升攻擊或手動技能作戰）" % [
			int(sweep_sim.get("hero_atk", 0)),
			int(sweep_sim.get("enemy_def", 0))
		]
	elif str(sweep_sim.get("reason", "")) == "cannot_survive_damage":
		sweep_note = "\n（無法清掃：敵攻 %d > 我防 %d，目前血量不足承受傷害扣除；請先回血、提防或手動放技）" % [
			int(sweep_sim.get("enemy_atk", 0)),
			int(sweep_sim.get("hero_def", 0))
		]
	else:
		sweep_note = "\n（敵人實力較強，無法直接清掃；移動到相鄰格再點擊或按方向鍵開戰）"

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 20)
	body.text = "HP：%d　｜　攻：%d　｜　防：%d　｜　速：%d\n暴率：%s%s\n層數詞綴：%s\n弱點屬性：%s（克制 ×1.35）\n擊中異常：%s\n擊敗獎勵：EXP +%d、保底 %s%s%s%s" % [
		max_hp, atk, def_v, spd,
		crit_line, dmg_tag, af_str,
		"/".join(weak_names) if not weak_names.is_empty() else "無",
		on_hit_str,
		exp_preview,
		drop_mat_zh,
		nm_loot_note,
		p2_line,
		sweep_note
	]
	vbox.add_child(body)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	if bool(sweep_sim.get("eligible", false)):
		var sweep_btn := Button.new()
		var hp_cost_v: int = int(sweep_sim.get("hp_cost", 0))
		sweep_btn.text = "⚡ 一鍵掃蕩（%s）" % (("-%d HP" % hp_cost_v) if hp_cost_v > 0 else "無傷碾壓")
		sweep_btn.custom_minimum_size = Vector2(260, 52)
		sweep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sweep_btn.modulate = Color(0.68, 1.0, 0.72)
		sweep_btn.pressed.connect(func() -> void:
			var inst_id: String = str(enemy_entry.get("id", ""))
			if GameState.is_tower_flag_set(floor_num, "defeated_enemies", inst_id):
				layer.queue_free()
				return
			GameState.player["hp"] = max(1, int(sweep_sim.get("remaining_hp", int(GameState.player.get("hp", 1)))))
			GameState.player["mp"] = int(sweep_sim.get("remaining_mp", int(GameState.player.get("mp", 0))))
			var settle_res: Dictionary = GameState.settle_tower_enemy_victory(enemy_unit, floor_num, inst_id, null, true)
			var lv_res: Dictionary = settle_res.get("lv_res", {})
			AudioManager.play("level_up" if bool(lv_res.get("leveled_up", false)) else "victory")
			SaveManager.save_game()
			layer.queue_free()
			status_label.text = "⚡ 掃蕩成功！" + str(settle_res.get("notice", ""))
			if DisplayServer.get_name() != "headless" and fx_layer != null:
				var ec_arr: Array = enemy_entry.get("cell", [0, 0])
				var e_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(ec_arr[0]), float(ec_arr[1]))) - fx_layer.get_global_rect().position
				UIThemeHelperRef.spawn_floating_text(fx_layer, e_px + Vector2(0, -32), "⚡ 一鍵掃蕩！+%d EXP" % int(settle_res.get("exp_gain", 0)), Color(0.70, 1.0, 0.72), 26, 62.0, 1.15)
			_refresh()
			var dropped_eq: Dictionary = settle_res.get("dropped_equipment", {})
			if not dropped_eq.is_empty():
				LootDropBannerRef.show_drop(self, dropped_eq, true, "惡夢主塔戰利品", func() -> void: _open_storage_modal(), func() -> void: _refresh())
		)
		btn_row.add_child(sweep_btn)

	var close_btn := Button.new()
	close_btn.text = "關閉"
	close_btn.custom_minimum_size = Vector2(140, 52)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	btn_row.add_child(close_btn)


func _on_tile_clicked(cell: Vector2i) -> void:
	if floor_data.is_empty() or is_moving:
		return
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	var delta: Dictionary = GameState.get_floor_delta(floor_num)
	var player_cell: Vector2i = _get_player_cell()

	var enemy_at: Dictionary = _find_enemy_at(cell, delta)
	if not enemy_at.is_empty():
		if IsoGridRef.manhattan(player_cell, cell) == 1:
			canvas.add_tap_ripple(cell, Color(1.0, 0.56, 0.25))
			AudioManager.play("tap")
			_start_combat(floor_num, enemy_at)
			return
		canvas.add_tap_ripple(cell, Color(0.62, 0.85, 1.0))
		AudioManager.play("tap")
		_open_enemy_inspect_modal(enemy_at)
		status_label.text = "已開啟怪物情資：移動至相鄰格後點擊或按方向鍵即可開戰。"
		return

	var door_at: Dictionary = _find_door_at(cell, delta)
	if not door_at.is_empty():
		if IsoGridRef.manhattan(player_cell, cell) == 1:
			var key_id: String = str(door_at.get("key_id", "key_gold"))
			if GameState.spend_key(key_id, 1):
				GameState.mark_tower_flag(floor_num, "opened_doors", str(door_at.get("id", "")))
				SaveManager.save_game()
				AudioManager.play("door")
				canvas.add_tap_ripple(cell, Color(1.0, 0.88, 0.42))
				_spawn_cell_popup(cell, "鎖門開啟!", Color(1.0, 0.88, 0.42))
				status_label.text = "使用金鑰匙開啟了鎖門！"
			else:
				AudioManager.play("error")
				canvas.add_tap_ripple(cell, Color(1.0, 0.36, 0.32))
				_spawn_cell_popup(cell, "需要金鑰匙", Color(1.0, 0.55, 0.45))
				status_label.text = "金鑰匙不足，無法開門！"
			return
		status_label.text = "請先走到鎖門旁邊。"
		return

	if _is_wall(cell):
		canvas.add_tap_ripple(cell, Color(1.0, 0.36, 0.32))
		AudioManager.play("error")
		status_label.text = "這是牆壁，無法通行。"
		return

	var gs: Array = floor_data.get("grid_size", [9, 9])
	var path: Array[Vector2i] = IsoGridRef.find_path(
		player_cell,
		cell,
		Vector2i(int(gs[0]), int(gs[1])),
		func(p: Vector2i) -> bool: return _is_cell_walkable(p, delta)
	)
	if path.is_empty():
		canvas.add_tap_ripple(cell, Color(1.0, 0.36, 0.32))
		AudioManager.play("error")
		status_label.text = "無法直達該位置（可能被牆壁、門或怪物阻擋）。"
		return

	canvas.add_tap_ripple(cell, Color(1.0, 0.90, 0.45))
	_walk_path_animated(floor_num, path)


func _is_cell_walkable(p: Vector2i, delta: Dictionary) -> bool:
	if _is_wall(p):
		return false
	if not _find_door_at(p, delta).is_empty():
		return false
	if not _find_enemy_at(p, delta).is_empty():
		return false
	return true


func _walk_path_animated(floor_num: int, path: Array[Vector2i]) -> void:
	is_moving = true
	canvas.input_locked = true
	canvas.follow_camera = true
	for step: Vector2i in path:
		var actual_cell: Vector2i = _get_player_cell()
		var start_vec: Vector2 = canvas.visual_player_cell
		if start_vec.distance_to(Vector2(float(actual_cell.x), float(actual_cell.y))) > 1.5:
			start_vec = Vector2(float(actual_cell.x), float(actual_cell.y))
			canvas.set_visual_player(start_vec, 0.0)
		var end_vec := Vector2(float(step.x), float(step.y))
		AudioManager.play("step")
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw.tween_method(func(t: float) -> void:
			var pos: Vector2 = start_vec.lerp(end_vec, t)
			var hop: float = sin(t * PI) * 16.0
			canvas.set_visual_player(pos, hop)
		, 0.0, 1.0, STEP_DURATION)
		await tw.finished
		if not is_inside_tree():
			return

		if int(GameState.tower.get("current_floor", 1)) != floor_num:
			is_moving = false
			canvas.input_locked = false
			return

		GameState.tower["player_cell"] = [step.x, step.y]
		var delta: Dictionary = GameState.get_floor_delta(floor_num)
		canvas.set_state(floor_data, delta, step, true)
		_collect_pickup_at(floor_num, step, delta)
		if _check_stairs(step):
			return
		await get_tree().create_timer(0.03).timeout
		if not is_inside_tree():
			return

	is_moving = false
	canvas.input_locked = false
	SaveManager.save_game()
	_refresh()


func _collect_pickup_at(floor_num: int, cell: Vector2i, delta: Dictionary) -> void:
	var collected: Array = delta.get("collected_pickups", [])
	for p_var: Variant in floor_data.get("pickups", []):
		var p: Dictionary = p_var
		var pid: String = str(p.get("id", ""))
		if collected.has(pid):
			continue
		var pc: Array = p.get("cell", [-1, -1])
		if int(pc[0]) == cell.x and int(pc[1]) == cell.y:
			GameState.mark_tower_flag(floor_num, "collected_pickups", pid)
			var ptype: String = str(p.get("type", ""))
			match ptype:
				"key":
					var k_amt: int = int(p.get("amount", 1))
					GameState.add_key(str(p.get("item_id", "key_gold")), k_amt)
					AudioManager.play("coin")
					_spawn_cell_popup(cell, "金鑰匙 +%d" % k_amt, Color(1.0, 0.90, 0.35))
					status_label.text = "獲得金鑰匙 +%d！" % k_amt
				"consumable":
					var c_id: String = str(p.get("item_id", "hp_potion_small"))
					var c_amt: int = int(p.get("amount", 1))
					GameState.add_consumable(c_id, c_amt)
					AudioManager.play("coin")
					var c_name: String = str(DataDB.get_item(c_id).get("name_zh", c_id))
					_spawn_cell_popup(cell, "%s +%d" % [c_name.left(4), c_amt], Color(0.55, 0.98, 0.72))
					status_label.text = "獲得道具：%s ×%d" % [c_name, c_amt]
				"material":
					var m_id: String = str(p.get("item_id", "wood_log"))
					var m_amt: int = int(p.get("amount", 1))
					GameState.add_material(m_id, m_amt)
					AudioManager.play("coin")
					var m_name: String = str(DataDB.get_item(m_id).get("name_zh", m_id))
					_spawn_cell_popup(cell, "%s +%d" % [m_name.left(4), m_amt], Color(0.95, 0.88, 0.55))
					status_label.text = "獲得材料：%s ×%d" % [m_name, m_amt]
				"chest":
					var rewards: Dictionary = p.get("rewards", {})
					for rid: String in rewards.keys():
						GameState.add_material(rid, int(rewards[rid]))
					AudioManager.play("chest")
					_spawn_cell_popup(cell, "寶箱開啟!", Color(1.0, 0.85, 0.25))
					status_label.text = "開啟寶箱！獲得：%s" % DataDB.format_materials(rewards)


func _check_stairs(cell: Vector2i) -> bool:
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	var up_var: Variant = floor_data.get("stairs_up", null)
	if up_var != null and int(up_var[0]) == cell.x and int(up_var[1]) == cell.y:
		var next_floor: int = floor_num + 1
		var next_data: Dictionary = DataDB.get_tower_floor(next_floor)
		if not next_data.is_empty():
			var next_start: Array = next_data.get("start_cell", [1, 7])
			is_moving = false
			canvas.input_locked = false
			GameState.set_tower_floor(next_floor, next_start)
			var newly_joined: Array[Dictionary] = GameState.check_and_unlock_residents(next_floor)
			SaveManager.save_game()
			AudioManager.play("door")
			_load_current_floor()
			canvas.set_state(floor_data, GameState.get_floor_delta(next_floor), _get_player_cell(), true)
			canvas.snap_camera_to_player()
			var msg: String = "登上主塔 %dF！" % next_floor
			if not newly_joined.is_empty():
				var r_names: PackedStringArray = []
				for rd: Dictionary in newly_joined:
					r_names.append(str(rd.get("name_zh", "")))
				msg += " 新居民加入家園：%s！" % "、".join(r_names)
				AudioManager.play("level_up")
			status_label.text = msg
			return true
	var down_var: Variant = floor_data.get("stairs_down", null)
	if down_var != null and int(down_var[0]) == cell.x and int(down_var[1]) == cell.y:
		var prev_floor: int = floor_num - 1
		var prev_data: Dictionary = DataDB.get_tower_floor(prev_floor)
		if prev_floor >= 1 and not prev_data.is_empty():
			var prev_up: Variant = prev_data.get("stairs_up", [1, 1])
			var target_cell: Array = prev_up if typeof(prev_up) == TYPE_ARRAY else [1, 1]
			is_moving = false
			canvas.input_locked = false
			GameState.set_tower_floor(prev_floor, target_cell)
			SaveManager.save_game()
			AudioManager.play("door")
			_load_current_floor()
			canvas.set_state(floor_data, GameState.get_floor_delta(prev_floor), _get_player_cell(), true)
			canvas.snap_camera_to_player()
			status_label.text = "回到主塔 %dF。" % prev_floor
			return true
	return false


func _find_enemy_at(cell: Vector2i, delta: Dictionary) -> Dictionary:
	var defeated: Array = delta.get("defeated_enemies", [])
	for e_var: Variant in floor_data.get("enemies", []):
		var e: Dictionary = e_var
		if defeated.has(str(e.get("id", ""))):
			continue
		var ec: Array = e.get("cell", [-1, -1])
		if int(ec[0]) == cell.x and int(ec[1]) == cell.y:
			return e
	return {}


func _find_door_at(cell: Vector2i, delta: Dictionary) -> Dictionary:
	var opened: Array = delta.get("opened_doors", [])
	for d_var: Variant in floor_data.get("doors", []):
		var d: Dictionary = d_var
		if opened.has(str(d.get("id", ""))):
			continue
		var dc: Array = d.get("cell", [-1, -1])
		if int(dc[0]) == cell.x and int(dc[1]) == cell.y:
			return d
	return {}


func _start_combat(floor_num: int, enemy_entry: Dictionary) -> void:
	SceneRouter.enter_tower_combat({
		"floor": floor_num,
		"instance_id": str(enemy_entry.get("id", "")),
		"enemy_id": str(enemy_entry.get("enemy_id", "wood_treant")),
		"name_override": str(enemy_entry.get("name_override", "")),
		"stat_multiplier": enemy_entry.get("stat_multiplier", {})
	})


func _drink_potion(item_id: String) -> void:
	if not GameState.spend_consumable(item_id, 1):
		AudioManager.play("error")
		status_label.text = "藥水不足！"
		return
	var eff: Dictionary = DataDB.get_item(item_id).get("effects", {})
	var hero_unit: Dictionary = GameState.build_player_combat_unit()
	var heal_hp: int = int(eff.get("restore_hp", 0))
	var heal_mp: int = int(eff.get("restore_mp", 0))
	var parts: PackedStringArray = []
	if heal_hp > 0:
		GameState.player["hp"] = min(int(hero_unit["max_hp"]), int(GameState.player.get("hp", 120)) + heal_hp)
		_spawn_cell_popup(_get_player_cell(), "+%d HP" % heal_hp, Color(0.45, 0.98, 0.65))
		parts.append("HP 回復至 %d" % int(GameState.player["hp"]))
	if heal_mp > 0:
		GameState.player["mp"] = min(int(hero_unit["max_mp"]), int(GameState.player.get("mp", 50)) + heal_mp)
		_spawn_cell_popup(_get_player_cell(), "+%d MP" % heal_mp, Color(0.45, 0.80, 1.0))
		parts.append("MP 回復至 %d" % int(GameState.player["mp"]))
	SaveManager.save_game()
	AudioManager.play("heal")
	status_label.text = "非戰鬥飲用藥水，%s！" % "、".join(parts)
	_refresh()


func _compute_floor_sweep_plan(floor_num: int, delta: Dictionary) -> Dictionary:
	if floor_data.is_empty():
		return {"eligible_count": 0, "total_hp_cost": 0, "swept_list": []}
	var defeated: Array = delta.get("defeated_enemies", [])
	var candidates: Array = []
	for e_var: Variant in floor_data.get("enemies", []):
		if typeof(e_var) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = e_var
		var inst_id: String = str(e.get("id", ""))
		if defeated.has(inst_id):
			continue
		var e_unit: Dictionary = GameState.build_tower_enemy_unit(e, floor_num)
		candidates.append({
			"id": inst_id,
			"enemy_entry": e,
			"enemy_unit": e_unit
		})
	if candidates.is_empty():
		return {"eligible_count": 0, "total_hp_cost": 0, "swept_list": []}
	var eng := CombatEngineRef.new(
		DataDB.elements_raw,
		DataDB.statuses_by_id,
		DataDB.combat_balance,
		DataDB.skills_by_id,
		DataDB.items_by_id
	)
	return eng.simulate_floor_quick_sweep(GameState.build_player_combat_unit(), candidates, 0.0)


func _on_floor_quick_sweep_pressed() -> void:
	if is_moving or floor_data.is_empty():
		return
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	var delta: Dictionary = GameState.get_floor_delta(floor_num)
	var plan: Dictionary = _compute_floor_sweep_plan(floor_num, delta)
	var elig: int = int(plan.get("eligible_count", 0))
	if elig <= 0:
		AudioManager.play("error")
		status_label.text = "本層目前沒有可清掃的怪物（需攻擊 > 敵防且血量可承受傷害扣除，頭目不納入清掃）。"
		_refresh()
		return
	var hp_cost_est: int = int(plan.get("total_hp_cost", 0))
	GameState.player["hp"] = max(1, int(plan.get("remaining_hp", int(GameState.player.get("hp", 1)))))
	GameState.player["mp"] = int(plan.get("remaining_mp", int(GameState.player.get("mp", 0))))
	var total_exp: int = 0
	var swept_cnt: int = 0
	var any_level_up: bool = false
	var total_drops: Dictionary = {}
	var bonus_notes: PackedStringArray = []
	var best_drop: Dictionary = {}
	var best_drop_score: float = -1.0
	for item_v: Variant in plan.get("swept_list", []):
		if typeof(item_v) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = item_v
		var inst_id: String = str(item.get("id", ""))
		if GameState.is_tower_flag_set(floor_num, "defeated_enemies", inst_id):
			continue
		var e_unit: Dictionary = item.get("enemy_unit", {})
		var settle_res: Dictionary = GameState.settle_tower_enemy_victory(e_unit, floor_num, inst_id, null, true)
		var d_eq: Dictionary = settle_res.get("dropped_equipment", {})
		if not d_eq.is_empty():
			var d_score: float = GameState.get_equipment_power_score(d_eq)
			if d_score > best_drop_score:
				best_drop_score = d_score
				best_drop = d_eq
		swept_cnt += 1
		var exp_g: int = int(settle_res.get("exp_gain", 0))
		total_exp += exp_g
		var lv_r: Dictionary = settle_res.get("lv_res", {})
		if bool(lv_r.get("leveled_up", false)):
			any_level_up = true
		var drops_d: Dictionary = settle_res.get("drops", {})
		for dk: Variant in drops_d.keys():
			var dks: String = str(dk)
			total_drops[dks] = int(total_drops.get(dks, 0)) + int(drops_d[dk])
		for bn: String in settle_res.get("bonus_notes", PackedStringArray()):
			bonus_notes.append(bn)
		if DisplayServer.get_name() != "headless" and fx_layer != null:
			var e_entry: Dictionary = item.get("enemy_entry", {})
			var ec_arr: Array = e_entry.get("cell", [0, 0])
			var e_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(ec_arr[0]), float(ec_arr[1]))) - fx_layer.get_global_rect().position
			UIThemeHelperRef.spawn_floating_text(fx_layer, e_px + Vector2(0, -32), "⚡清掃 +%dEXP" % exp_g, Color(0.70, 1.0, 0.72), 23, 56.0, 1.05)
	AudioManager.play("level_up" if any_level_up else "victory")
	SaveManager.save_game()
	var cost_txt: String = ("耗 %d HP" % hp_cost_est) if hp_cost_est > 0 else "無傷碾壓"
	var bn_txt: String = ("｜" + "、".join(bonus_notes)) if not bonus_notes.is_empty() else ""
	status_label.text = "⚡ 整層清掃完成！清剿 %d 隻可破防怪物（%s）：EXP +%d、戰利品 %s%s" % [
		swept_cnt, cost_txt, total_exp, DataDB.format_materials(total_drops), bn_txt
	]
	_refresh()
	if not best_drop.is_empty():
		LootDropBannerRef.show_drop(self, best_drop, true, "惡夢整層清掃最佳掉落", func() -> void: _open_storage_modal(), func() -> void: _refresh())


func _refresh() -> void:
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	floor_data = DataDB.get_tower_floor(floor_num)
	var delta: Dictionary = GameState.get_floor_delta(floor_num)
	canvas.walkability_checker = func(p: Vector2i) -> bool: return _is_cell_walkable(p, delta)
	canvas.set_state(floor_data, delta, _get_player_cell(), not is_moving)
	var theme: Dictionary = DataDB.get_theme_for_floor(floor_num)
	var unit: Dictionary = GameState.build_player_combat_unit()
	var lv: int = int(GameState.player.get("level", 1))
	var cur_exp: int = int(GameState.player.get("exp", 0))
	var next_exp: int = GameState.get_exp_to_next_level(lv)
	var is_nm: bool = GameState.is_tower_nightmare()
	var nm_unlocked: bool = GameState.is_tower_nightmare_unlocked()

	title_label.text = "%s%s — %s" % [
		"🔥 [惡夢] " if is_nm else "",
		str(floor_data.get("name_zh", "主塔 %dF" % floor_num)),
		str(theme.get("name_zh", ""))
	]
	title_label.modulate = Color(1.0, 0.54, 0.50) if is_nm else Color(1.0, 0.90, 0.60)
	if diff_btn != null:
		diff_btn.visible = nm_unlocked
		diff_btn.text = "🛡 切回普通" if is_nm else "🔥 惡夢主塔"
		diff_btn.modulate = Color(0.82, 0.94, 1.0) if is_nm else Color(1.0, 0.62, 0.56)
	if reset_nm_btn != null:
		reset_nm_btn.visible = is_nm
		if not _confirm_reset_nm:
			reset_nm_btn.text = "重置惡夢"
	if sweep_floor_btn != null:
		var sweep_plan: Dictionary = _compute_floor_sweep_plan(floor_num, delta)
		var sweep_cnt: int = int(sweep_plan.get("eligible_count", 0))
		sweep_floor_btn.visible = sweep_cnt > 0
		if sweep_cnt > 0:
			var hp_c: int = int(sweep_plan.get("total_hp_cost", 0))
			var rem_h: int = int(sweep_plan.get("remaining_hp", 1))
			sweep_floor_btn.text = "⚡ 清掃(%d｜-%dHP)" % [sweep_cnt, hp_c] if hp_c > 0 else "⚡ 無傷清掃(%d)" % sweep_cnt
			sweep_floor_btn.tooltip_text = "一鍵連續清掃本層 %d 隻可破防且可承傷之怪物（預估扣 %d HP、剩 %d HP，跳過頭目）" % [sweep_cnt, hp_c, rem_h]

	_update_bar(hp_bar, int(GameState.player.get("hp", 120)), int(unit["max_hp"]), "HP")
	_update_bar(mp_bar, int(GameState.player.get("mp", 50)), int(unit["max_mp"]), "MP")
	_update_bar(exp_bar, cur_exp, next_exp, "Lv.%d EXP" % lv)

	var cons: Dictionary = GameState.player.get("consumables", {})
	var max_unlocked: int = GameState.get_tower_unlocked_max_floor()
	for f_num: int in checkpoint_buttons.keys():
		var btn: Button = checkpoint_buttons[f_num]
		btn.disabled = f_num > max_unlocked

	var spd_v: int = int(unit["speed"])
	var ds_pct: float = CombatEngineRef.compute_double_strike_chance(spd_v, spd_v, DataDB.combat_balance) * 100.0
	var mode_note: String = "• 惡夢模式：高裝等＋額外詞綴" if is_nm else "• 非戰鬥可隨時回家／儲物換裝"
	info_label.text = (
		"攻 %d｜防 %d｜速 %d(連%.0f%%)\n"
		+ "金鑰匙：%d　最高：%dF\n"
		+ "HP藥：%d/%d｜MP藥：%d/%d\n\n"
		+ "%s\n"
		+ "• 戰鬥中禁換裝\n"
		+ "• 戰敗退回 %dF"
	) % [
		int(unit["atk"]), int(unit["def"]), spd_v, ds_pct,
		int(GameState.player.get("keys", {}).get("key_gold", 0)),
		max_unlocked,
		int(cons.get("hp_potion_small", 0)), int(cons.get("hp_potion_large", 0)),
		int(cons.get("mp_potion_small", 0)), int(cons.get("mp_potion_large", 0)),
		mode_note,
		int(theme.get("start_floor", 1))
	]


func _on_transition_blocked(reason: String) -> void:
	AudioManager.play("error")
	status_label.text = "操作被阻擋：%s" % reason
