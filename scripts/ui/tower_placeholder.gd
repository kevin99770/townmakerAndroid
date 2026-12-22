extends Control
## 固定主塔可玩介面：2.5D 等角移動、鏡頭跟隨縮放、等角虛擬方向鍵、鑰匙開門、寶箱、樓梯、主題傳送點與怪物檢視。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const TowerCanvasRef = preload("res://scripts/world/tower_canvas.gd")
const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")
const IsoDPadRef = preload("res://scripts/ui/iso_dpad.gd")
const EnemyScalerRef = preload("res://scripts/core/enemy_scaler.gd")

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
var checkpoint_buttons: Dictionary = {}
var floor_data: Dictionary = {}
var is_moving: bool = false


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


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var modal: Node = get_node_or_null("EnemyInspectModal")
		if modal != null:
			modal.queue_free()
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
	top_bar.add_theme_constant_override("separation", 10)
	root.add_child(top_bar)

	title_label = Label.new()
	title_label.text = "固定主塔"
	title_label.add_theme_font_size_override("font_size", 25)
	title_label.modulate = Color(1.0, 0.90, 0.60)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_label)

	var hp_btn := Button.new()
	hp_btn.text = "小HP藥"
	hp_btn.custom_minimum_size = Vector2(114, 46)
	hp_btn.pressed.connect(func() -> void: _drink_potion("hp_potion_small"))
	top_bar.add_child(hp_btn)

	var hpl_btn := Button.new()
	hpl_btn.text = "大HP藥"
	hpl_btn.custom_minimum_size = Vector2(114, 46)
	hpl_btn.pressed.connect(func() -> void: _drink_potion("hp_potion_large"))
	top_bar.add_child(hpl_btn)

	var home_btn := Button.new()
	home_btn.text = "切換回家園"
	home_btn.custom_minimum_size = Vector2(148, 46)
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
	var max_unlocked: int = int(GameState.tower.get("unlocked_max_floor", 1))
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
	status_label.text = "已傳送至主塔 %dF（%s）！" % [target_floor, str(DataDB.get_theme_for_floor(target_floor).get("name_zh", ""))]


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


func _open_enemy_inspect_modal(enemy_entry: Dictionary) -> void:
	var old_modal: Node = get_node_or_null("EnemyInspectModal")
	if old_modal != null:
		old_modal.queue_free()

	var eid: String = str(enemy_entry.get("enemy_id", "wood_treant"))
	var def: Dictionary = DataDB.get_enemy(eid)
	var base_stats: Dictionary = def.get("stats", {})
	var mults: Dictionary = enemy_entry.get("stat_multiplier", {})
	var max_hp: int = int(round(float(base_stats.get("max_hp", 60)) * float(mults.get("max_hp", 1.0))))
	var atk: int = int(round(float(base_stats.get("atk", 12)) * float(mults.get("atk", 1.0))))
	var def_v: int = int(round(float(base_stats.get("def", 4)) * float(mults.get("def", 1.0))))
	var spd: int = int(base_stats.get("speed", 10))
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	var tier_tag: String = "boss" if bool(def.get("is_boss", false)) else "normal"
	var det_seed: int = floor_num * 997 + str(enemy_entry.get("id", eid)).hash()
	var scaled_preview := {
		"max_hp": max_hp,
		"hp": max_hp,
		"atk": atk,
		"def": def_v,
		"speed": spd
	}
	EnemyScalerRef.new(DataDB.combat_balance).apply_floor_scaling_and_affixes(scaled_preview, floor_num, "tower", tier_tag, det_seed)
	max_hp = int(scaled_preview["max_hp"])
	atk = int(scaled_preview["atk"])
	def_v = int(scaled_preview["def"])
	spd = int(scaled_preview["speed"])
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
	card.custom_minimum_size = Vector2(620, 310)
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(elem_col, 0.96, 26, 22))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var name_zh: String = str(enemy_entry.get("name_override", def.get("name_zh", eid)))
	var title := Label.new()
	title.text = "%s%s（%s屬性｜%dF）" % ["★ BOSS " if bool(def.get("is_boss", false)) else "", name_zh, DataDB.get_element_display_name(elem_id), floor_num]
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = elem_col.lightened(0.25)
	vbox.add_child(title)

	var on_hit: Variant = def.get("on_hit_status", null)
	var on_hit_str: String = "無"
	if typeof(on_hit) == TYPE_DICTIONARY:
		var st_def: Dictionary = DataDB.get_status(str((on_hit as Dictionary).get("status_id", "")))
		on_hit_str = "%s（機率 %.0f%%）" % [str(st_def.get("name_zh", "")), float((on_hit as Dictionary).get("chance", 0.0)) * 100.0]

	var elem_map: Dictionary = DataDB.realm_rules.get("reverse_drop", {}).get("element_material_map", {})
	var drop_mat_id: String = str(elem_map.get(elem_id, ""))
	var drop_mat_zh: String = str(DataDB.get_item(drop_mat_id).get("name_zh", "無")) if not drop_mat_id.is_empty() else "無"
	var af_str: String = EnemyScalerRef.format_enemy_affixes(scaled_preview)
	var base_c: float = float(scaled_preview.get("base_crit_chance", 0.05)) * 100.0
	var inc_c: float = float(scaled_preview.get("crit_chance_increased_ratio", 0.0)) * 100.0
	var tot_c: float = float(scaled_preview.get("total_crit_chance", 0.05)) * 100.0
	var crit_line: String = ("%.1f%%（基本 %.0f%% × (1+%.0f%%)）" % [tot_c, base_c, inc_c]) if inc_c > 0.1 else ("%.1f%%" % tot_c)
	var dmg_b: int = int(round(float(scaled_preview.get("damage_bonus_ratio", 0.0)) * 100.0))
	var dmg_tag: String = ("｜傷害 +%d%%" % dmg_b) if dmg_b > 0 else ""

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 20)
	body.text = "HP：%d　｜　攻：%d　｜　防：%d　｜　速：%d\n暴率：%s%s\n層數詞綴：%s\n弱點屬性：%s（克制 ×1.35）\n擊中異常：%s\n擊敗獎勵：EXP +%d、保底 %s×1\n（移動到怪物相鄰格再點擊或按方向鍵即可開戰！）" % [
		max_hp, atk, def_v, spd,
		crit_line, dmg_tag, af_str,
		"/".join(weak_names) if not weak_names.is_empty() else "無",
		on_hit_str,
		int(def.get("base_exp", 15)),
		drop_mat_zh
	]
	vbox.add_child(body)

	var close_btn := Button.new()
	close_btn.text = "關閉"
	close_btn.custom_minimum_size = Vector2(140, 48)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	vbox.add_child(close_btn)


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
	var heal_amt: int = int(eff.get("restore_hp", 60))
	GameState.player["hp"] = min(int(hero_unit["max_hp"]), int(GameState.player.get("hp", 120)) + heal_amt)
	SaveManager.save_game()
	AudioManager.play("heal")
	_spawn_cell_popup(_get_player_cell(), "+%d HP" % heal_amt, Color(0.45, 0.98, 0.65))
	status_label.text = "非戰鬥飲用藥水，HP 回復至 %d！" % int(GameState.player["hp"])
	_refresh()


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
	title_label.text = "%s — %s" % [str(floor_data.get("name_zh", "主塔 %dF" % floor_num)), str(theme.get("name_zh", ""))]
	_update_bar(hp_bar, int(GameState.player.get("hp", 120)), int(unit["max_hp"]), "HP")
	_update_bar(mp_bar, int(GameState.player.get("mp", 50)), int(unit["max_mp"]), "MP")
	_update_bar(exp_bar, cur_exp, next_exp, "Lv.%d EXP" % lv)

	var cons: Dictionary = GameState.player.get("consumables", {})
	var max_unlocked: int = int(GameState.tower.get("unlocked_max_floor", 1))
	for f_num: int in checkpoint_buttons.keys():
		var btn: Button = checkpoint_buttons[f_num]
		btn.disabled = f_num > max_unlocked

	info_label.text = (
		"攻 %d｜防 %d｜速 %d\n"
		+ "金鑰匙：%d　最高：%dF\n"
		+ "HP藥：%d/%d｜MP藥：%d/%d\n\n"
		+ "• 非戰鬥可隨時回家\n"
		+ "• 戰鬥中禁換裝\n"
		+ "• 戰敗退回 %dF"
	) % [
		int(unit["atk"]), int(unit["def"]), int(unit["speed"]),
		int(GameState.player.get("keys", {}).get("key_gold", 0)),
		max_unlocked,
		int(cons.get("hp_potion_small", 0)), int(cons.get("hp_potion_large", 0)),
		int(cons.get("mp_potion_small", 0)), int(cons.get("mp_potion_large", 0)),
		int(theme.get("start_floor", 1))
	]


func _on_transition_blocked(reason: String) -> void:
	AudioManager.play("error")
	status_label.text = "操作被阻擋：%s" % reason
