extends Control
## 隨機秘境可玩介面：11x11 2.5D 等角原格回合戰鬥、逆向掉落、怪物情資、經驗升級、撤退確認與儲物空間。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const CombatEngineRef = preload("res://scripts/core/combat_engine.gd")
const DropResolverRef = preload("res://scripts/core/drop_resolver.gd")
const LootGeneratorRef = preload("res://scripts/core/loot_generator.gd")
const RealmGeneratorRef = preload("res://scripts/core/realm_generator.gd")
const RealmCanvasRef = preload("res://scripts/world/realm_canvas.gd")
const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")
const CombatVFXRef = preload("res://scripts/ui/combat_vfx.gd")

const STEP_DURATION: float = 0.15
const ENEMY_STEP_DURATION: float = 0.13

var root_margin: MarginContainer
var canvas: RealmCanvasRef
var fx_layer: Control
var vfx_layer: CombatVFXRef
var info_label: Label
var status_label: Label
var hp_bar: ProgressBar
var mp_bar: ProgressBar
var exp_bar: ProgressBar
var engine: CombatEngineRef
var drop_resolver: DropResolverRef
var hero_unit: Dictionary = {}
var floor_state: Dictionary = {}
var rng := RandomNumberGenerator.new()
var is_animating: bool = false


func _ready() -> void:
	rng.seed = int(GameState.realm.get("seed", 1))
	engine = CombatEngineRef.new(
		DataDB.elements_raw,
		DataDB.statuses_by_id,
		DataDB.combat_balance,
		DataDB.skills_by_id,
		DataDB.items_by_id,
		rng
	)
	drop_resolver = DropResolverRef.new(DataDB.realm_rules)

	var is_fresh_floor: bool = false
	if GameState.realm.get("floor_state", {}).is_empty():
		var gen := RealmGeneratorRef.new(DataDB.realm_rules, DataDB.enemies_by_id)
		floor_state = gen.generate_floor(
			int(GameState.realm.get("seed", 1)),
			int(GameState.realm.get("floor_index", 1)),
			GameState.realm.get("env_snapshot", {})
		)
		floor_state["relics_applied"] = false
		GameState.realm["floor_state"] = floor_state
		var sc: Array = floor_state.get("start_cell", [1, 5])
		GameState.realm["player_cell"] = [int(sc[0]), int(sc[1])]
		is_fresh_floor = true
	else:
		floor_state = GameState.realm["floor_state"]

	hero_unit = GameState.build_player_combat_unit()
	var relic_notice := ""
	if not bool(floor_state.get("relics_applied", false)):
		var relic_start: Dictionary = engine.apply_battle_start_relics(hero_unit)
		floor_state["relics_applied"] = true
		floor_state["cached_start_shield"] = int(hero_unit.get("shield", 0))
		GameState.sync_player_after_combat(hero_unit)
		var r_parts: PackedStringArray = []
		if int(relic_start.get("shield_added", 0)) > 0:
			r_parts.append("護盾 +%d" % int(relic_start["shield_added"]))
		if int(relic_start.get("mp_recovered", 0)) > 0:
			r_parts.append("MP +%d" % int(relic_start["mp_recovered"]))
		if not r_parts.is_empty():
			relic_notice = "｜遺物觸發：%s" % "、".join(r_parts)
	elif int(floor_state.get("cached_start_shield", 0)) > 0:
		hero_unit["shield"] = int(floor_state["cached_start_shield"])
	if is_fresh_floor:
		SaveManager.save_game()

	_build_ui()
	UIThemeHelperRef.apply_safe_margins(root_margin, 28, 20, 28, 20)
	if not relic_notice.is_empty():
		status_label.text += relic_notice
	SceneRouter.transition_blocked.connect(_on_transition_blocked)
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		for mname: String in ["RealmStorageModal", "RealmEnemyInspectModal", "RealmRetreatConfirmModal"]:
			var modal: Node = get_node_or_null(mname)
			if modal != null:
				modal.queue_free()
				return
		_open_retreat_confirm_modal()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.08, 0.14, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	root_margin = MarginContainer.new()
	root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 28)
	root_margin.add_theme_constant_override("margin_right", 28)
	root_margin.add_theme_constant_override("margin_top", 20)
	root_margin.add_theme_constant_override("margin_bottom", 20)
	add_child(root_margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	root_margin.add_child(root)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "隨機秘境（原格回合制｜逆向掉落｜不可中途回家）"
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = Color(0.95, 0.78, 1.0)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title)

	var blocked_home_btn := Button.new()
	blocked_home_btn.text = "回家園（鎖定）"
	blocked_home_btn.custom_minimum_size = Vector2(160, 52)
	blocked_home_btn.pressed.connect(func() -> void: SceneRouter.go_to_homeland())
	top_bar.add_child(blocked_home_btn)

	var retreat_btn := Button.new()
	retreat_btn.text = "主動撤退 (70%材料+新裝)"
	retreat_btn.custom_minimum_size = Vector2(266, 52)
	retreat_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_open_retreat_confirm_modal()
	)
	top_bar.add_child(retreat_btn)

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 18)
	root.add_child(middle)

	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.62, 0.45, 0.76, 0.78), 0.92, 4, 4))
	middle.add_child(frame)

	canvas = RealmCanvasRef.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	canvas.tile_clicked.connect(_on_tile_clicked)
	frame.add_child(canvas)

	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(400, 0)
	side.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.76, 0.56, 0.86, 0.78), 0.88, 16, 14))
	middle.add_child(side)

	var side_vbox := VBoxContainer.new()
	side_vbox.add_theme_constant_override("separation", 10)
	side.add_child(side_vbox)

	hp_bar = _make_bar(UIThemeHelperRef.make_bar_style(Color(0.18, 0.08, 0.08, 0.9), Color(0.32, 0.82, 0.44, 1.0), 8), 24)
	side_vbox.add_child(hp_bar)
	mp_bar = _make_bar(UIThemeHelperRef.make_bar_style(Color(0.08, 0.12, 0.22, 0.9), Color(0.28, 0.64, 0.98, 1.0), 8), 22)
	side_vbox.add_child(mp_bar)
	exp_bar = _make_bar(UIThemeHelperRef.make_bar_style(Color(0.18, 0.15, 0.08, 0.9), Color(0.95, 0.78, 0.28, 1.0), 8), 20)
	side_vbox.add_child(exp_bar)

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 19)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_vbox.add_child(info_label)

	var action_scroll := ScrollContainer.new()
	action_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	root.add_child(action_scroll)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	action_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_scroll.add_child(action_row)

	for skill_id: String in GameState.get_combat_skill_bar():
		var sid: String = skill_id
		var sk: Dictionary = DataDB.get_skill(sid)
		var is_eq: bool = str(sk.get("source_type", "base")) == "equipment"
		var btn := Button.new()
		btn.text = "%s%s (MP:%d)" % ["★" if is_eq else "", str(sk.get("name_zh", sid)), int(sk.get("mp_cost", 0))]
		btn.custom_minimum_size = Vector2(174, 58)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if is_eq:
			btn.modulate = Color(1.0, 0.92, 0.58)
		btn.pressed.connect(func() -> void: _cast_quick_skill(sid))
		action_row.add_child(btn)

	var def_btn := Button.new()
	def_btn.text = "防禦 (+8MP)"
	def_btn.custom_minimum_size = Vector2(146, 58)
	def_btn.pressed.connect(func() -> void: _perform_turn_action({"type": "defend"}, null))
	action_row.add_child(def_btn)

	var hp_btn := Button.new()
	hp_btn.text = "HP藥(耗1T)"
	hp_btn.custom_minimum_size = Vector2(138, 58)
	hp_btn.pressed.connect(func() -> void: _drink_potion("hp_potion_small"))
	action_row.add_child(hp_btn)

	var mp_btn := Button.new()
	mp_btn.text = "MP藥(耗1T)"
	mp_btn.custom_minimum_size = Vector2(138, 58)
	mp_btn.pressed.connect(func() -> void: _drink_potion("mp_potion_small"))
	action_row.add_child(mp_btn)

	var storage_btn := Button.new()
	storage_btn.text = "儲物空間"
	storage_btn.custom_minimum_size = Vector2(132, 58)
	storage_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_open_storage_modal()
	)
	action_row.add_child(storage_btn)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.modulate = Color(0.98, 0.80, 0.50)
	status_label.text = "點擊地板移動；點遠處怪物檢視逆向掉落情資；相鄰點擊開打！抵達「出口」帶出 100% 戰利品。"
	root.add_child(status_label)

	vfx_layer = CombatVFXRef.new()
	add_child(vfx_layer)

	fx_layer = Control.new()
	fx_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.z_index = 45
	add_child(fx_layer)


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
	val_lbl.add_theme_font_size_override("font_size", 15)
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
		lbl.text = "%s %d / %d" % [prefix, max(0, cur), safe_max]


func _spawn_cell_popup(cell: Vector2i, text_val: String, col: Color, font_size: int = 23) -> void:
	if canvas == null or fx_layer == null or not is_inside_tree():
		return
	var local_pos: Vector2 = canvas.cell_to_world_pos(Vector2(float(cell.x), float(cell.y)))
	var fx_pos: Vector2 = canvas.get_global_rect().position + local_pos - fx_layer.get_global_rect().position + Vector2(0, -34)
	UIThemeHelperRef.spawn_floating_text(fx_layer, fx_pos, text_val, col, font_size, 52.0, 0.90)


func _open_retreat_confirm_modal() -> void:
	var old_m: Node = get_node_or_null("RealmRetreatConfirmModal")
	if old_m != null:
		old_m.queue_free()

	var layer := CanvasLayer.new()
	layer.name = "RealmRetreatConfirmModal"
	layer.layer = 25
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.03, 0.03, 0.06, 0.78)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 260)
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.96, 0.76, 0.36, 0.95), 0.96, 28, 22))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	card.add_child(vbox)

	var t := Label.new()
	t.text = "確定要主動撤退嗎？"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 30)
	t.modulate = Color(1.0, 0.88, 0.45)
	vbox.add_child(t)

	var pending: Dictionary = GameState.realm.get("pending_loot", {"materials": {}, "equipment": []})
	var p_mats: Dictionary = pending.get("materials", {})
	var p_eq_cnt: int = (pending.get("equipment", []) as Array).size()
	var body := Label.new()
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 20)
	body.text = "主動撤退可保留 70% 材料與全部新裝備（%d 件），\n但會損失 30% 待結算材料。\n目前臨時材料：%s" % [p_eq_cnt, DataDB.format_materials(p_mats)]
	vbox.add_child(body)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	vbox.add_child(row)

	var cancel_btn := Button.new()
	cancel_btn.text = "繼續探索"
	cancel_btn.custom_minimum_size = Vector2(180, 54)
	cancel_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	row.add_child(cancel_btn)

	var ok_btn := Button.new()
	ok_btn.text = "確定撤退"
	ok_btn.custom_minimum_size = Vector2(180, 54)
	ok_btn.modulate = Color(1.0, 0.78, 0.50)
	ok_btn.pressed.connect(func() -> void:
		AudioManager.play("door")
		layer.queue_free()
		GameState.sync_player_after_combat(hero_unit)
		SceneRouter.exit_realm("retreat")
	)
	row.add_child(ok_btn)


func _open_enemy_inspect_modal(enemy: Dictionary) -> void:
	var old_m: Node = get_node_or_null("RealmEnemyInspectModal")
	if old_m != null:
		old_m.queue_free()

	var emp_elem: String = str(enemy.get("empowered_element", enemy.get("element", "wood")))
	var elem_def: Dictionary = DataDB.get_element(emp_elem)
	var elem_col := Color(str(elem_def.get("color_hex", "#ECEFF1")))
	var weak_names: PackedStringArray = []
	for w: Variant in elem_def.get("weak_to", []):
		weak_names.append(DataDB.get_element_display_name(str(w)))

	var elem_map: Dictionary = DataDB.realm_rules.get("reverse_drop", {}).get("element_material_map", {})
	var drop_names: PackedStringArray = []
	var excluded_mat: String = str(DataDB.get_item(str(elem_map.get(emp_elem, ""))).get("name_zh", DataDB.get_element_display_name(emp_elem) + "碎片"))
	for e_key: Variant in elem_map.keys():
		if str(e_key) == emp_elem:
			continue
		drop_names.append(str(DataDB.get_item(str(elem_map[e_key])).get("name_zh", str(elem_map[e_key]))))

	var layer := CanvasLayer.new()
	layer.name = "RealmEnemyInspectModal"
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
	card.custom_minimum_size = Vector2(580, 280)
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(elem_col, 0.96, 26, 22))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "[%s強化] %s" % [DataDB.get_element_display_name(emp_elem), str(enemy.get("name_zh", "秘境怪"))]
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = elem_col.lightened(0.28)
	vbox.add_child(title)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 20)
	body.text = "HP：%d / %d　｜　攻：%d　｜　防：%d\n弱點屬性：%s（克制 ×1.35）\n\n【逆向掉落提示】\n✖ 排除掉落：%s\n✔ 可能掉落：%s\n（走至相鄰格後點擊即可攻擊！）" % [
		int(enemy.get("hp", 0)), int(enemy.get("max_hp", 1)),
		int(enemy.get("atk", 10)), int(enemy.get("def", 4)),
		"/".join(weak_names) if not weak_names.is_empty() else "無",
		excluded_mat,
		"、".join(drop_names)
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


func _open_storage_modal() -> void:
	var old_modal: Node = get_node_or_null("RealmStorageModal")
	if old_modal != null:
		old_modal.queue_free()

	var layer := CanvasLayer.new()
	layer.name = "RealmStorageModal"
	layer.layer = 20
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.04, 0.04, 0.07, 0.78)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 160)
	margin.add_theme_constant_override("margin_right", 160)
	margin.add_theme_constant_override("margin_top", 80)
	margin.add_theme_constant_override("margin_bottom", 80)
	layer.add_child(margin)
	UIThemeHelperRef.apply_safe_margins(margin, 160, 80, 160, 80)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.95, 16, 0, 0))
	margin.add_child(frame)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 26)
	pad.add_theme_constant_override("margin_right", 26)
	pad.add_theme_constant_override("margin_top", 20)
	pad.add_theme_constant_override("margin_bottom", 20)
	frame.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	pad.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title := Label.new()
	title.text = "秘境儲物空間（藥水／臨時戰利品／已穿戴裝備）"
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = Color(1.0, 0.90, 0.62)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "關閉"
	close_btn.custom_minimum_size = Vector2(120, 48)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	hdr.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	var p_hdr := Label.new()
	p_hdr.text = "【藥水與消耗品】"
	p_hdr.add_theme_font_size_override("font_size", 23)
	body.add_child(p_hdr)
	var cons: Dictionary = GameState.player.get("consumables", {})
	for cid: String in ["hp_potion_small", "hp_potion_large", "mp_potion_small", "mp_potion_large"]:
		var potion_id: String = cid
		var cnt: int = int(cons.get(potion_id, 0))
		var idef: Dictionary = DataDB.get_item(potion_id)
		var crow := HBoxContainer.new()
		body.add_child(crow)
		var clbl := Label.new()
		clbl.text = "%s ×%d" % [str(idef.get("name_zh", potion_id)), cnt]
		clbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clbl.add_theme_font_size_override("font_size", 20)
		crow.add_child(clbl)
		var use_btn := Button.new()
		use_btn.text = "使用（耗1回合）"
		use_btn.custom_minimum_size = Vector2(190, 46)
		use_btn.disabled = is_animating or cnt <= 0
		use_btn.pressed.connect(func() -> void:
			layer.queue_free()
			_drink_potion(potion_id)
		)
		crow.add_child(use_btn)

	var pending: Dictionary = GameState.realm.get("pending_loot", {"materials": {}, "equipment": []})
	var p_mats: Dictionary = pending.get("materials", {})
	var p_eqs: Array = pending.get("equipment", [])
	var pend_hdr := Label.new()
	pend_hdr.text = "\n【本次秘境臨時背包（出口100% / 撤退70%+新裝 / 死20%失新裝）】"
	pend_hdr.add_theme_font_size_override("font_size", 22)
	pend_hdr.modulate = Color(1.0, 0.88, 0.48)
	body.add_child(pend_hdr)
	var pend_mat_lbl := Label.new()
	pend_mat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pend_mat_lbl.add_theme_font_size_override("font_size", 19)
	pend_mat_lbl.text = "待結算材料：%s" % DataDB.format_materials(p_mats)
	body.add_child(pend_mat_lbl)
	if p_eqs.is_empty():
		var none_p := Label.new()
		none_p.text = "待結算新裝備：尚無"
		none_p.add_theme_font_size_override("font_size", 19)
		body.add_child(none_p)
	else:
		for pe_var: Variant in p_eqs:
			var pe: Dictionary = pe_var
			var p_rid: String = str(pe.get("rarity", "common"))
			var pel := Label.new()
			pel.add_theme_font_size_override("font_size", 19)
			pel.modulate = DataDB.get_rarity_color(p_rid).lightened(0.15)
			pel.text = "• [新][%s] %s（詞綴 %d）" % [DataDB.get_rarity_display_name(p_rid), str(pe.get("name_zh", "")), (pe.get("affixes", []) as Array).size()]
			body.add_child(pel)

	var eq_hdr := Label.new()
	eq_hdr.text = "\n【目前穿戴裝備（秘境中鎖定）】"
	eq_hdr.add_theme_font_size_override("font_size", 22)
	body.add_child(eq_hdr)
	var equip: Dictionary = GameState.player.get("equipment", {})
	var slot_labels := {"weapon": "武器", "armor": "防具", "accessory_1": "飾品1", "accessory_2": "飾品2"}
	for sk: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
		var ev: Variant = equip.get(sk, null)
		var elbl := Label.new()
		elbl.add_theme_font_size_override("font_size", 19)
		if typeof(ev) == TYPE_DICTIONARY:
			var ed: Dictionary = ev
			var e_rid: String = str(ed.get("rarity", "common"))
			elbl.modulate = DataDB.get_rarity_color(e_rid).lightened(0.15)
			elbl.text = "• %s：[%s] %s（符文 %d）" % [slot_labels[sk], DataDB.get_rarity_display_name(e_rid), str(ed.get("name_zh", "")), (ed.get("socketed_runes", []) as Array).size()]
		else:
			elbl.text = "• %s：（空）" % slot_labels[sk]
		body.add_child(elbl)

	var inv: Array = GameState.player.get("inventory_equipment", [])
	var inv_hdr := Label.new()
	inv_hdr.text = "\n【既有背包裝備（受保護，共 %d 件）】" % inv.size()
	inv_hdr.add_theme_font_size_override("font_size", 22)
	body.add_child(inv_hdr)
	if inv.is_empty():
		var ei := Label.new()
		ei.text = "目前背包尚未存放額外裝備。"
		ei.add_theme_font_size_override("font_size", 19)
		body.add_child(ei)
	else:
		for eq_var: Variant in inv:
			var eq: Dictionary = eq_var
			var q_rid: String = str(eq.get("rarity", "common"))
			var ql := Label.new()
			ql.add_theme_font_size_override("font_size", 19)
			ql.modulate = DataDB.get_rarity_color(q_rid).lightened(0.15)
			ql.text = "• [%s] %s（詞綴 %d）" % [DataDB.get_rarity_display_name(q_rid), str(eq.get("name_zh", "")), (eq.get("affixes", []) as Array).size()]
			body.add_child(ql)


func _get_player_cell() -> Vector2i:
	var arr: Array = GameState.realm.get("player_cell", [1, 5])
	return Vector2i(int(arr[0]), int(arr[1]))


func _on_tile_clicked(cell: Vector2i) -> void:
	if is_animating:
		return
	var player_cell: Vector2i = _get_player_cell()
	var enemy_idx: int = _find_alive_enemy_index(cell)
	if enemy_idx >= 0:
		if IsoGridRef.manhattan(player_cell, cell) == 1:
			_perform_turn_action({"type": "attack"}, floor_state["enemies"][enemy_idx])
		else:
			AudioManager.play("tap")
			_open_enemy_inspect_modal(floor_state["enemies"][enemy_idx])
			status_label.text = "已開啟秘境怪物情資：請留意逆向掉落排除屬性！"
		return

	if str(floor_state.get("tiles", {}).get("%d,%d" % [cell.x, cell.y], "wall")) == "wall":
		return

	if IsoGridRef.manhattan(player_cell, cell) == 1:
		_step_player_to(cell)
		return

	var gs: Array = floor_state.get("grid_size", [11, 11])
	var path: Array[Vector2i] = IsoGridRef.find_path(
		player_cell,
		cell,
		Vector2i(int(gs[0]), int(gs[1])),
		func(p: Vector2i) -> bool: return _is_realm_cell_walkable(p)
	)
	if not path.is_empty():
		_step_player_to(path[0])


func _is_realm_cell_walkable(p: Vector2i) -> bool:
	if str(floor_state.get("tiles", {}).get("%d,%d" % [p.x, p.y], "wall")) == "wall":
		return false
	return _find_alive_enemy_index(p) < 0


func _step_player_to(cell: Vector2i) -> void:
	is_animating = true
	canvas.input_locked = true
	var actual_cell: Vector2i = _get_player_cell()
	var start_vec: Vector2 = canvas.visual_player_cell
	if start_vec.distance_to(Vector2(float(actual_cell.x), float(actual_cell.y))) > 1.5:
		start_vec = Vector2(float(actual_cell.x), float(actual_cell.y))
		canvas.visual_player_cell = start_vec
	var end_vec := Vector2(float(cell.x), float(cell.y))
	AudioManager.play("step")
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(t: float) -> void:
		canvas.visual_player_cell = start_vec.lerp(end_vec, t)
		canvas.player_hop_height = sin(t * PI) * 14.0
		canvas.queue_redraw()
	, 0.0, 1.0, STEP_DURATION)
	await tw.finished
	if not is_inside_tree():
		return

	GameState.realm["player_cell"] = [cell.x, cell.y]
	canvas.set_state(floor_state, cell, true)

	# 開啟寶箱
	for ch_var: Variant in floor_state.get("chests", []):
		var ch: Dictionary = ch_var
		if bool(ch.get("opened", false)):
			continue
		var chc: Array = ch.get("cell", [-1, -1])
		if int(chc[0]) == cell.x and int(chc[1]) == cell.y:
			ch["opened"] = true
			var mats: Dictionary = ch.get("materials", {})
			for mid: String in mats.keys():
				GameState.add_realm_pending_material(mid, int(mats[mid]))
			AudioManager.play("chest")
			_spawn_cell_popup(cell, "秘境寶箱!", Color(1.0, 0.85, 0.30))
			status_label.text = "開啟秘境寶箱（暫存臨時背包）：%s" % DataDB.format_materials(mats)

	var exit_arr: Array = floor_state.get("exit_cell", [-1, -1])
	if int(exit_arr[0]) == cell.x and int(exit_arr[1]) == cell.y:
		is_animating = false
		canvas.input_locked = false
		AudioManager.play("victory")
		GameState.sync_player_after_combat(hero_unit)
		SceneRouter.exit_realm("clear")
		return

	await get_tree().create_timer(0.05).timeout
	if not is_inside_tree():
		return
	await _advance_enemies_turn_animated()
	is_animating = false
	canvas.input_locked = false
	_refresh()


func _cast_quick_skill(skill_id: String) -> void:
	var sk: Dictionary = DataDB.get_skill(skill_id)
	if str(sk.get("target", "enemy")) == "self":
		_perform_turn_action({"type": "skill", "skill_id": skill_id}, null)
		return
	var adj_idx: int = _find_adjacent_enemy_index(_get_player_cell())
	if adj_idx < 0:
		AudioManager.play("error")
		status_label.text = "周圍 1 格內沒有怪物！"
		return
	_perform_turn_action({"type": "skill", "skill_id": skill_id}, floor_state["enemies"][adj_idx])


func _drink_potion(item_id: String) -> void:
	if not GameState.spend_consumable(item_id, 1):
		AudioManager.play("error")
		status_label.text = "道具不足！"
		return
	_perform_turn_action({"type": "item", "item_id": item_id}, null)


func _compute_env_total() -> int:
	var snap: Dictionary = GameState.realm.get("env_snapshot", {})
	var total: int = 0
	for k: Variant in snap.keys():
		total += int(snap[k])
	return total


func _perform_turn_action(action: Dictionary, target_enemy: Variant) -> void:
	if is_animating:
		return
	var dummy_target: Dictionary = target_enemy if typeof(target_enemy) == TYPE_DICTIONARY else {"hp": 1, "max_hp": 1, "def": 0, "element": "physical", "statuses": {}}
	var res: Dictionary = engine.execute_action(hero_unit, dummy_target, action, "realm")
	if not bool(res.get("ok", false)):
		AudioManager.play("error")
		status_label.text = "無法執行：%s" % str(res.get("error", ""))
		return

	is_animating = true
	canvas.input_locked = true
	if typeof(target_enemy) == TYPE_DICTIONARY:
		var target_ec: Array = (target_enemy as Dictionary).get("cell", [0, 0])
		var from_px: Vector2 = canvas.cell_to_world_pos(Vector2(float(_get_player_cell().x), float(_get_player_cell().y)))
		var to_px: Vector2 = canvas.cell_to_world_pos(Vector2(float(target_ec[0]), float(target_ec[1])))
		var lunge_dir: Vector2 = (to_px - from_px).normalized() * 18.0
		var lunge_tw := create_tween()
		lunge_tw.tween_method(func(t: float) -> void:
			canvas.player_lunge_offset = lunge_dir * sin(t * PI)
			canvas.queue_redraw()
		, 0.0, 1.0, 0.16)
		await lunge_tw.finished
		if not is_inside_tree():
			return
		canvas.player_lunge_offset = Vector2.ZERO

	var msg := ""
	if typeof(target_enemy) == TYPE_DICTIONARY:
		var e: Dictionary = target_enemy
		var ec_arr: Array = e.get("cell", [0, 0])
		var ec := Vector2i(int(ec_arr[0]), int(ec_arr[1]))
		var dmg_info: Dictionary = res.get("damage", {})
		var dmg_amt: int = int(dmg_info.get("final_damage", 0))
		var is_crit: bool = bool(dmg_info.get("is_crit", false))
		var fx_elem: String = str(res.get("skill_element", "physical")) if str(action.get("type", "")) == "skill" else "physical"
		AudioManager.play("crit" if is_crit else ("skill" if str(action.get("type", "")) == "skill" else "hit"))
		if DisplayServer.get_name() != "headless" and vfx_layer != null:
			var e_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(ec.x), float(ec.y))) - vfx_layer.get_global_rect().position + Vector2(0, -18)
			vfx_layer.spawn_hit_effect(e_px, fx_elem, is_crit, 0.92 if is_crit else 0.72)
		var bonus_tag: String = " 追擊!" if res.has("bonus_vs_status_triggered") else ""
		_spawn_cell_popup(ec, ("暴擊 -%d!%s" % [dmg_amt, bonus_tag]) if is_crit else ("-%d%s" % [dmg_amt, bonus_tag]), Color(1.0, 0.88, 0.30) if is_crit else Color(1.0, 0.95, 0.82), 27 if is_crit else 23)
		msg = "對[%s]%s%s 造成 %d 傷害！" % [DataDB.get_element_display_name(str(e.get("empowered_element", "physical"))), str(e.get("name_zh", "")), bonus_tag, dmg_amt]
		if int(e.get("hp", 0)) <= 0:
			if DisplayServer.get_name() != "headless":
				if vfx_layer != null:
					var ko_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(ec.x), float(ec.y))) - vfx_layer.get_global_rect().position + Vector2(0, -18)
					vfx_layer.spawn_hit_effect(ko_px, str(e.get("empowered_element", "fire")), true, 1.05)
				await get_tree().create_timer(0.32).timeout
				if not is_inside_tree():
					return
			e["alive"] = false
			var e_def: Dictionary = DataDB.get_enemy(str(e.get("enemy_id", "")))
			var emp_elem: String = str(e.get("empowered_element", e.get("element", "wood")))
			var drops: Dictionary = drop_resolver.resolve_realm_enemy_drops(e_def, emp_elem, rng)
			for mid: String in drops.keys():
				GameState.add_realm_pending_material(mid, int(drops[mid]))
			var loot_note := ""
			if rng.randf() < 0.35:
				var loot_gen := LootGeneratorRef.new(DataDB.affixes_data)
				var rolled_eq: Dictionary = loot_gen.generate_equipment("", float(floor_state.get("rarity_bonus", 0.0)), rng)
				GameState.add_realm_pending_equipment(rolled_eq)
				loot_note = "＋[%s]%s" % [DataDB.get_rarity_display_name(str(rolled_eq.get("rarity", "common"))), str(rolled_eq.get("name_zh", ""))]
			var exp_gain: int = int(e_def.get("base_exp", 18)) + _compute_env_total() * 2
			GameState.sync_player_after_combat(hero_unit)
			var lv_res: Dictionary = GameState.add_exp(exp_gain)
			var lv_note := ""
			if bool(lv_res.get("leveled_up", false)):
				var keep_shield: int = int(hero_unit.get("shield", 0))
				hero_unit = GameState.build_player_combat_unit()
				hero_unit["shield"] = keep_shield
				AudioManager.play("level_up")
				_spawn_cell_popup(_get_player_cell(), "升級 Lv.%d!" % int(lv_res["new_level"]), Color(1.0, 0.90, 0.32), 28)
				lv_note = " ★升級 Lv.%d(全回復!)" % int(lv_res["new_level"])
			msg += " 擊殺！EXP+%d、逆向掉落 %s %s%s" % [exp_gain, DataDB.format_materials(drops), loot_note, lv_note]
	elif int(res.get("restored_hp", 0)) > 0 or res.has("shield_added"):
		var hp_s: int = int(res.get("restored_hp", 0))
		var sh_s: int = int(res.get("shield_added", 0))
		AudioManager.play("heal" if hp_s > 0 else "skill")
		if DisplayServer.get_name() != "headless" and vfx_layer != null:
			var h_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(_get_player_cell().x), float(_get_player_cell().y))) - vfx_layer.get_global_rect().position + Vector2(0, -18)
			vfx_layer.spawn_hit_effect(h_px, "heal" if hp_s > 0 else "shield", false, 0.85)
		if hp_s > 0:
			_spawn_cell_popup(_get_player_cell(), "+%d HP" % hp_s, Color(0.45, 0.98, 0.65))
		if sh_s > 0:
			_spawn_cell_popup(_get_player_cell(), "護盾 +%d" % sh_s, Color(0.55, 0.88, 1.0))
		msg = "施放技能：%s%s" % [("HP +%d " % hp_s) if hp_s > 0 else "", ("護盾 +%d" % sh_s) if sh_s > 0 else ""]
	elif str(action.get("type", "")) == "item":
		AudioManager.play("heal")
		var hp_r: int = int(res.get("restored_hp", 0))
		var mp_r: int = int(res.get("restored_mp", 0))
		if DisplayServer.get_name() != "headless" and vfx_layer != null:
			var p_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(_get_player_cell().x), float(_get_player_cell().y))) - vfx_layer.get_global_rect().position + Vector2(0, -18)
			vfx_layer.spawn_hit_effect(p_px, "heal" if hp_r > 0 else "water", false, 0.72)
		_spawn_cell_popup(_get_player_cell(), ("+%d HP" % hp_r) if hp_r > 0 else ("+%d MP" % mp_r), Color(0.45, 0.98, 0.65) if hp_r > 0 else Color(0.45, 0.80, 1.0))
		msg = "使用道具（耗1回合）HP +%d / MP +%d" % [hp_r, mp_r]
	else:
		AudioManager.play("tap")
		_spawn_cell_popup(_get_player_cell(), "防禦 +%dMP" % int(res.get("mp_recovered", 0)), Color(0.75, 0.88, 1.0), 21)
		msg = "進入防禦架勢（MP +%d）" % int(res.get("mp_recovered", 0))

	status_label.text = msg
	await get_tree().create_timer(0.18 if DisplayServer.get_name() != "headless" else 0.01).timeout
	if not is_inside_tree():
		return
	await _advance_enemies_turn_animated()
	is_animating = false
	canvas.input_locked = false
	_refresh()


func _advance_enemies_turn_animated() -> void:
	var player_cell: Vector2i = _get_player_cell()
	var gs: Array = floor_state.get("grid_size", [11, 11])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var move_anims: Array[Dictionary] = []

	for e_var: Variant in floor_state.get("enemies", []):
		var e: Dictionary = e_var
		if not bool(e.get("alive", true)):
			continue
		var ec_arr: Array = e.get("cell", [0, 0])
		var e_cell := Vector2i(int(ec_arr[0]), int(ec_arr[1]))
		var dist: int = IsoGridRef.manhattan(e_cell, player_cell)
		if dist == 1:
			var eres: Dictionary = engine.execute_action(e, hero_unit, {"type": "attack"}, "realm")
			if int(hero_unit.get("hp", 0)) <= 0:
				is_animating = false
				AudioManager.play("defeat")
				SceneRouter.exit_realm("death")
				return
			if not bool(eres.get("skipped_by_freeze", false)):
				var dmg_taken: int = int(eres.get("hit", {}).get("hp_damage", 0))
				AudioManager.play("hit")
				_spawn_cell_popup(player_cell, "-%d" % dmg_taken, Color(1.0, 0.45, 0.42))
				status_label.text += " ｜受反擊 -%d HP" % dmg_taken
		elif dist <= 4:
			for n: Vector2i in IsoGridRef.get_neighbors4(e_cell):
				if not IsoGridRef.is_in_bounds(n, grid_size):
					continue
				if str(floor_state.get("tiles", {}).get("%d,%d" % [n.x, n.y], "wall")) == "wall":
					continue
				if n == player_cell or _find_alive_enemy_index(n) >= 0:
					continue
				if IsoGridRef.manhattan(n, player_cell) < dist:
					move_anims.append({
						"id": str(e.get("instance_id", "")),
						"from": Vector2(float(e_cell.x), float(e_cell.y)),
						"to": Vector2(float(n.x), float(n.y))
					})
					e["cell"] = [n.x, n.y]
					break

	if not move_anims.is_empty():
		var e_tw := create_tween()
		e_tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		e_tw.tween_method(func(t: float) -> void:
			canvas.enemy_hop_height = sin(t * PI) * 10.0
			for m: Dictionary in move_anims:
				canvas.enemy_visual_cells[str(m["id"])] = (m["from"] as Vector2).lerp(m["to"] as Vector2, t)
			canvas.queue_redraw()
		, 0.0, 1.0, ENEMY_STEP_DURATION)
		await e_tw.finished
		if not is_inside_tree():
			return
		canvas.enemy_hop_height = 0.0
		canvas.sync_enemy_visuals()

	floor_state["cached_start_shield"] = int(hero_unit.get("shield", 0))
	GameState.sync_player_after_combat(hero_unit)
	SaveManager.save_game()


func _find_alive_enemy_index(cell: Vector2i) -> int:
	var enemies: Array = floor_state.get("enemies", [])
	for i in range(enemies.size()):
		var e: Dictionary = enemies[i]
		if not bool(e.get("alive", true)):
			continue
		var ec: Array = e.get("cell", [-1, -1])
		if int(ec[0]) == cell.x and int(ec[1]) == cell.y:
			return i
	return -1


func _find_adjacent_enemy_index(cell: Vector2i) -> int:
	for n: Vector2i in IsoGridRef.get_neighbors4(cell):
		var idx: int = _find_alive_enemy_index(n)
		if idx >= 0:
			return idx
	return -1


func _refresh() -> void:
	canvas.walkability_checker = func(p: Vector2i) -> bool: return _is_realm_cell_walkable(p)
	canvas.set_state(floor_state, _get_player_cell(), not is_animating)
	var pending: Dictionary = GameState.realm.get("pending_loot", {"materials": {}, "equipment": []})
	var snap: Dictionary = GameState.realm.get("env_snapshot", {})
	var alive_count: int = 0
	for e_var: Variant in floor_state.get("enemies", []):
		if bool((e_var as Dictionary).get("alive", true)):
			alive_count += 1
	var lv: int = int(GameState.player.get("level", 1))
	var cons: Dictionary = GameState.player.get("consumables", {})
	_update_bar(hp_bar, int(hero_unit.get("hp", 0)), int(hero_unit.get("max_hp", 120)), "HP")
	_update_bar(mp_bar, int(hero_unit.get("mp", 0)), int(hero_unit.get("max_mp", 50)), "MP")
	_update_bar(exp_bar, int(GameState.player.get("exp", 0)), GameState.get_exp_to_next_level(lv), "Lv.%d EXP" % lv)

	info_label.text = (
		"護盾：%d　｜　Seed：%d\n"
		+ "剩餘怪物：%d　｜　稀有加成：+%.0f%%\n"
		+ "環境：木%d 水%d 火%d 土%d\n"
		+ "HP藥：小×%d/大×%d｜MP藥：小×%d/大×%d\n\n"
		+ "【待結算臨時背包】\n"
		+ "材料：%s\n"
		+ "新裝備：%d 件\n\n"
		+ "• 出口：100%% 材料＋新裝\n"
		+ "• 撤退：70%% 材料＋新裝\n"
		+ "• 死亡：20%% 材料、失新裝"
	) % [
		int(hero_unit.get("shield", 0)),
		int(GameState.realm.get("seed", 0)),
		alive_count,
		float(floor_state.get("rarity_bonus", 0.0)) * 100.0,
		int(snap.get("wood", 0)), int(snap.get("water", 0)),
		int(snap.get("fire", 0)), int(snap.get("earth", 0)),
		int(cons.get("hp_potion_small", 0)), int(cons.get("hp_potion_large", 0)),
		int(cons.get("mp_potion_small", 0)), int(cons.get("mp_potion_large", 0)),
		DataDB.format_materials(pending.get("materials", {})),
		(pending.get("equipment", []) as Array).size()
	]


func _on_transition_blocked(reason: String) -> void:
	AudioManager.play("error")
	status_label.text = "操作被阻擋：%s" % reason
