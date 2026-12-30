extends Control
## 隨機秘境可玩介面（D3 式多層推進）：地形轉變、藍光菁英／金色小黃王、傳送門深潛／撤離二選一、鏡頭跟隨縮放與等角虛擬方向鍵。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const CombatEngineRef = preload("res://scripts/core/combat_engine.gd")
const DropResolverRef = preload("res://scripts/core/drop_resolver.gd")
const LootGeneratorRef = preload("res://scripts/core/loot_generator.gd")
const RealmGeneratorRef = preload("res://scripts/core/realm_generator.gd")
const RealmCanvasRef = preload("res://scripts/world/realm_canvas.gd")
const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")
const CombatVFXRef = preload("res://scripts/ui/combat_vfx.gd")
const IsoDPadRef = preload("res://scripts/ui/iso_dpad.gd")
const EnemyScalerRef = preload("res://scripts/core/enemy_scaler.gd")
const EquipmentGridUIRef = preload("res://scripts/ui/equipment_grid_ui.gd")
const RealmMapDeviceRef = preload("res://scripts/core/realm_map_device.gd")
const TouchScrollContainerRef = preload("res://scripts/ui/touch_scroll_container.gd")
const CraftCardSystemRef = preload("res://scripts/core/craft_card_system.gd")
const LootDropBannerRef = preload("res://scripts/ui/loot_drop_banner.gd")
const RealmBoonSystemRef = preload("res://scripts/core/realm_boon_system.gd")
const RealmBoonModalRef = preload("res://scripts/ui/realm_boon_modal.gd")

const STEP_DURATION: float = 0.14
const ENEMY_STEP_DURATION: float = 0.12

var root_margin: MarginContainer
var title_label: Label
var zoom_label: Label
var canvas: RealmCanvasRef
var dpad: IsoDPadRef
var fx_layer: Control
var vfx_layer: CombatVFXRef
var info_label: Label
var status_label: Label
var hp_bar: ProgressBar
var mp_bar: ProgressBar
var exp_bar: ProgressBar
var engine: CombatEngineRef
var drop_resolver: DropResolverRef
var realm_gen: RealmGeneratorRef
var hero_unit: Dictionary = {}
var floor_state: Dictionary = {}
var rng := RandomNumberGenerator.new()
var is_animating: bool = false
var floor_turn_count: int = 0
var speed_btn: Button
var boon_pending_btn: Button


func _apply_floor_affix_to_hero(unit: Dictionary) -> void:
	var affix: Dictionary = floor_state.get("floor_affix", {})
	if not affix.is_empty():
		var mp_reg: int = int(affix.get("hero_mp_regen", 0))
		if mp_reg > 0:
			unit["mp_regen_per_turn"] = int(unit.get("mp_regen_per_turn", 0)) + mp_reg
		var dodge_b: float = float(affix.get("hero_dodge_bonus", 0.0))
		if dodge_b != 0.0:
			unit["dodge_chance"] = clampf(float(unit.get("dodge_chance", 0.0)) + dodge_b, 0.0, float(DataDB.combat_balance.get("damage", {}).get("max_dodge_chance", 0.60)))
		var cm_b: float = float(affix.get("global_crit_mult_bonus", 0.0))
		if cm_b != 0.0:
			unit["crit_multiplier_bonus"] = float(unit.get("crit_multiplier_bonus", 0.0)) + cm_b

	# 套用地圖裝置詞條勇者加成（例：極限破境暴傷+35%）
	var mod_eff: Dictionary = GameState.realm.get("map_device_effects", {})
	var mod_cm: float = float(mod_eff.get("hero_crit_mult_bonus", 0.0))
	if mod_cm != 0.0:
		unit["crit_multiplier_bonus"] = float(unit.get("crit_multiplier_bonus", 0.0)) + mod_cm

	# 套用秘境事件房單局增益（run_buffs，離場結算即清空）
	var rb: Dictionary = GameState.realm.get("run_buffs", {})
	if not rb.is_empty():
		var max_dodge: float = float(DataDB.combat_balance.get("damage", {}).get("max_dodge_chance", 0.60))
		for bk_v: Variant in rb.keys():
			var bk: String = str(bk_v)
			var bv: float = float(rb[bk_v])
			match bk:
				"def":
					unit["def"] = int(unit.get("def", 0)) + int(round(bv))
				"atk":
					unit["atk"] = int(unit.get("atk", 0)) + int(round(bv))
				"hp_regen_per_turn":
					unit["hp_regen_per_turn"] = int(unit.get("hp_regen_per_turn", 0)) + int(round(bv))
				"damage_bonus_ratio":
					unit["damage_bonus_ratio"] = float(unit.get("damage_bonus_ratio", 0.0)) + bv
				"crit_chance_bonus":
					unit["crit_chance_bonus"] = float(unit.get("crit_chance_bonus", 0.0)) + bv
					unit["total_crit_chance"] = minf(0.90, float(unit.get("total_crit_chance", 0.05)) + bv)
				"crit_multiplier_bonus":
					unit["crit_multiplier_bonus"] = float(unit.get("crit_multiplier_bonus", 0.0)) + bv
				"double_strike_bonus":
					unit["double_strike_bonus"] = float(unit.get("double_strike_bonus", 0.0)) + bv
				"dodge_chance":
					unit["dodge_chance"] = clampf(float(unit.get("dodge_chance", 0.0)) + bv, 0.0, max_dodge)

	# 套用秘境三選一局內聖印（active_boons，單局有效）
	var dmg_cfg: Dictionary = DataDB.combat_balance.get("damage", {})
	RealmBoonSystemRef.apply_boon_effects_to_hero(
		unit,
		GameState.get_realm_boon_effects(),
		float(dmg_cfg.get("max_dodge_chance", 0.60)),
		float(dmg_cfg.get("max_lifesteal", 0.50)),
		float(dmg_cfg.get("max_crit_chance", 0.85))
	)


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
	realm_gen = RealmGeneratorRef.new(DataDB.realm_rules, DataDB.enemies_by_id, DataDB.combat_balance)

	var is_fresh_floor: bool = _ensure_floor_loaded()
	hero_unit = GameState.build_player_combat_unit()
	_apply_floor_affix_to_hero(hero_unit)
	floor_turn_count = 0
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
	UIThemeHelperRef.apply_safe_margins(root_margin, 20, 14, 20, 14)
	var affix: Dictionary = floor_state.get("floor_affix", {})
	if not affix.is_empty():
		status_label.text = "本層詞綴【%s】：%s" % [str(affix.get("name_zh", "")), str(affix.get("desc", ""))]
	if not relic_notice.is_empty():
		status_label.text += relic_notice
	SceneRouter.transition_blocked.connect(_on_transition_blocked)
	_refresh()
	canvas.snap_camera_to_player()

	# 從 5F+ 檢查點起跳時自動贈送 1 次開局聖印三選一
	if int(GameState.realm.get("start_floor", 1)) >= 5 and (GameState.realm.get("active_boons", []) as Array).is_empty() and not bool(GameState.realm.get("checkpoint_boon_offered", false)):
		GameState.realm["checkpoint_boon_offered"] = true
		_trigger_boon_offer()


func _ensure_floor_loaded() -> bool:
	if GameState.realm.get("floor_state", {}).is_empty():
		floor_state = realm_gen.generate_floor(
			int(GameState.realm.get("seed", 1)),
			int(GameState.realm.get("floor_index", 1)),
			GameState.realm.get("env_snapshot", {}),
			GameState.realm.get("map_device_effects", {}),
			DataDB.get_all_realm_events(),
			DataDB.realm_events_raw.get("spawn_rules", {})
		)
		floor_state["relics_applied"] = false
		GameState.realm["floor_state"] = floor_state
		var sc: Array = floor_state.get("start_cell", [1, 5])
		GameState.realm["player_cell"] = [int(sc[0]), int(sc[1])]
		return true
	floor_state = GameState.realm["floor_state"]
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		for mname: String in ["RealmBoonModal", "TacticalGuideModal", "RealmStorageModal", "RealmEnemyInspectModal", "RealmRetreatConfirmModal", "RealmPortalModal", "RealmEventModal", "LootDropBanner"]:
			var modal: Node = get_node_or_null(mname)
			if modal != null:
				modal.queue_free()
				if mname == "RealmBoonModal":
					_refresh()
				return
		_open_retreat_confirm_modal()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.07, 0.12, 1.0)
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

	# 精簡頂部列
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	root.add_child(top_bar)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 25)
	title_label.modulate = Color(0.98, 0.86, 1.0)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_label)

	boon_pending_btn = Button.new()
	boon_pending_btn.text = "✦ 選擇聖印"
	boon_pending_btn.custom_minimum_size = Vector2(138, 44)
	boon_pending_btn.modulate = Color(1.0, 0.88, 0.42)
	boon_pending_btn.visible = false
	boon_pending_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_open_pending_boon_modal()
	)
	top_bar.add_child(boon_pending_btn)

	var guide_btn := Button.new()
	guide_btn.text = "ℹ 戰術手冊"
	guide_btn.custom_minimum_size = Vector2(124, 44)
	guide_btn.modulate = Color(0.82, 0.94, 1.0)
	guide_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		var guide_scr = preload("res://scripts/ui/tactical_guide_modal.gd")
		guide_scr.open(self, hero_unit, {}, "realm")
	)
	top_bar.add_child(guide_btn)

	speed_btn = Button.new()
	speed_btn.custom_minimum_size = Vector2(114, 44)
	speed_btn.pressed.connect(func() -> void:
		var nxt: int = GameState.toggle_combat_speed()
		AudioManager.play("tap")
		SaveManager.save_game()
		status_label.text = "⚡ 秘境戰鬥演出已切換為 %d× 倍速！" % nxt
		_refresh()
	)
	top_bar.add_child(speed_btn)

	var blocked_home_btn := Button.new()
	blocked_home_btn.text = "回家(鎖定)"
	blocked_home_btn.custom_minimum_size = Vector2(130, 44)
	blocked_home_btn.pressed.connect(func() -> void: SceneRouter.go_to_homeland())
	top_bar.add_child(blocked_home_btn)

	var retreat_btn := Button.new()
	retreat_btn.text = "主動撤退(70%)"
	retreat_btn.custom_minimum_size = Vector2(174, 44)
	retreat_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_open_retreat_confirm_modal()
	)
	top_bar.add_child(retreat_btn)

	# 中央主區（盡量放大地圖視野，右側欄精簡到 296px）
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
	frame.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.62, 0.45, 0.76, 0.78), 0.94, 2, 2))
	map_container.add_child(frame)

	canvas = RealmCanvasRef.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.tile_clicked.connect(_on_tile_clicked)
	canvas.zoom_changed.connect(func(z: float) -> void:
		if zoom_label != null:
			zoom_label.text = "%d%%" % int(round(z * 100.0))
	)
	frame.add_child(canvas)

	# 左下懸浮等角虛擬方向鍵（左手拇指零誤觸移動＋撞怪開打）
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

	# 右上懸浮縮放與回中控制條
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

	# 精簡右側資訊欄
	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(296, 0)
	side.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.76, 0.56, 0.86, 0.78), 0.88, 12, 10))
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

	# 底部技能與補給列
	var action_scroll: ScrollContainer = TouchScrollContainerRef.new()
	action_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	root.add_child(action_scroll)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	action_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_scroll.add_child(action_row)

	for skill_id: String in GameState.get_combat_skill_bar():
		var sid: String = skill_id
		var sk: Dictionary = DataDB.get_skill(sid)
		var is_eq: bool = str(sk.get("source_type", "base")) == "equipment"
		var sk_lv: int = GameState.get_skill_level(sid)
		var eff_mp: int = CombatEngineRef.get_actor_skill_mp_cost(sk, hero_unit, DataDB.combat_balance)
		var lv_tag: String = ("Lv.%d " % sk_lv) if sk_lv > 1 else ""
		var sk_rng: int = DataDB.get_skill_range(sid)
		var rng_tag: String = (" [射%d]" % sk_rng) if sk_rng > 1 else ""
		var btn := Button.new()
		btn.text = "%s%s%s%s (MP:%d)" % ["★" if is_eq else "", lv_tag, str(sk.get("name_zh", sid)), rng_tag, eff_mp]
		btn.custom_minimum_size = Vector2(166, 54)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if is_eq:
			btn.modulate = Color(1.0, 0.92, 0.58)
		btn.pressed.connect(func() -> void: _cast_quick_skill(sid))
		action_row.add_child(btn)

	var def_btn := Button.new()
	def_btn.text = "防禦(+8MP)"
	def_btn.custom_minimum_size = Vector2(132, 54)
	def_btn.pressed.connect(func() -> void: _perform_turn_action({"type": "defend"}, null))
	action_row.add_child(def_btn)

	var hp_btn := Button.new()
	hp_btn.text = "HP藥(1T)"
	hp_btn.custom_minimum_size = Vector2(118, 54)
	hp_btn.pressed.connect(func() -> void: _drink_potion("hp_potion_small"))
	action_row.add_child(hp_btn)

	var mp_btn := Button.new()
	mp_btn.text = "MP藥(1T)"
	mp_btn.custom_minimum_size = Vector2(118, 54)
	mp_btn.pressed.connect(func() -> void: _drink_potion("mp_potion_small"))
	action_row.add_child(mp_btn)

	var storage_btn := Button.new()
	storage_btn.text = "儲物空間"
	storage_btn.custom_minimum_size = Vector2(124, 54)
	storage_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_open_storage_modal()
	)
	action_row.add_child(storage_btn)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 18)
	status_label.modulate = Color(0.98, 0.84, 0.52)
	status_label.text = "可用左下方向鍵或點擊格子移動／打怪；抵達「傳送門」可選擇繼續深潛下一層或 100% 撤離！"
	root.add_child(status_label)

	vfx_layer = CombatVFXRef.new()
	add_child(vfx_layer)

	fx_layer = Control.new()
	fx_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.z_index = 45
	add_child(fx_layer)


func _on_dpad_dir(delta: Vector2i) -> void:
	if is_animating:
		return
	var target: Vector2i = _get_player_cell() + delta
	var gs: Array = floor_state.get("grid_size", [11, 11])
	if not IsoGridRef.is_in_bounds(target, Vector2i(int(gs[0]), int(gs[1]))):
		AudioManager.play("error")
		status_label.text = "已達邊界。"
		return
	_on_tile_clicked(target)


func _on_dpad_center_action() -> void:
	if is_animating:
		return
	var w_rng: int = max(1, int(hero_unit.get("weapon_range", 1)))
	var target_idx: int = _find_nearest_enemy_in_range(_get_player_cell(), w_rng)
	if target_idx >= 0:
		_perform_turn_action({"type": "attack"}, floor_state["enemies"][target_idx])
	else:
		_perform_turn_action({"type": "defend"}, null)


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


func _spawn_cell_popup(cell: Vector2i, text_val: String, col: Color, font_size: int = 23) -> void:
	if canvas == null or fx_layer == null or not is_inside_tree():
		return
	var local_pos: Vector2 = canvas.cell_to_world_pos(Vector2(float(cell.x), float(cell.y)))
	var fx_pos: Vector2 = canvas.get_global_rect().position + local_pos - fx_layer.get_global_rect().position + Vector2(0, -34)
	UIThemeHelperRef.spawn_floating_text(fx_layer, fx_pos, text_val, col, font_size, 52.0, 0.90)


func _open_portal_decision_modal() -> void:
	var old_m: Node = get_node_or_null("RealmPortalModal")
	if old_m != null:
		old_m.queue_free()

	var cur_floor: int = int(GameState.realm.get("floor_index", 1))
	var next_floor: int = cur_floor + 1
	var next_biome: Dictionary = realm_gen.pick_biome(int(GameState.realm.get("seed", 1)), next_floor)
	var pending: Dictionary = GameState.realm.get("pending_loot", {"materials": {}, "equipment": [], "cards": {}})
	var p_mats: Dictionary = pending.get("materials", {})
	var p_eq_cnt: int = (pending.get("equipment", []) as Array).size()
	var p_cards_str: String = DataDB.format_craft_cards(pending.get("cards", {}))
	var alive_gold_boss: int = 0
	for e_var: Variant in floor_state.get("enemies", []):
		var e: Dictionary = e_var
		if bool(e.get("alive", true)) and str(e.get("rarity_tier", "")) == "gold_boss":
			alive_gold_boss += 1

	var layer := CanvasLayer.new()
	layer.name = "RealmPortalModal"
	layer.layer = 28
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.03, 0.03, 0.07, 0.80)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(720, 340)
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.46, 0.98, 0.80, 0.95), 0.96, 30, 24))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	card.add_child(vbox)

	var t := Label.new()
	t.text = "秘境傳送門 — 第 %d 層突破！" % cur_floor
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 32)
	t.modulate = Color(0.75, 1.0, 0.88)
	vbox.add_child(t)

	var warn_line: String = ("\n⚠ 注意：本層仍有 %d 隻小黃王未擊殺（必掉高階裝備）！" % alive_gold_boss) if alive_gold_boss > 0 else "\n★ 本層首領已清除，狀態已準備就緒！"
	var body := Label.new()
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 19)
	body.text = (
		"累積臨時材料：%s\n累積新裝備：%d 件｜功能卡：%s%s\n\n"
		+ "下一層預告：第 %d 層【%s】\n（怪物更強，且必出小黃王、掉率與稀有度再提升！）"
	) % [DataDB.format_materials(p_mats), p_eq_cnt, p_cards_str, warn_line, next_floor, str(next_biome.get("name_zh", "未知秘境"))]
	vbox.add_child(body)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 18)
	vbox.add_child(btn_row)

	var stay_btn := Button.new()
	stay_btn.text = "繼續探索本層"
	stay_btn.custom_minimum_size = Vector2(150, 56)
	stay_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	btn_row.add_child(stay_btn)

	var deep_btn := Button.new()
	deep_btn.text = "深潛 → 第 %d 層" % next_floor
	deep_btn.custom_minimum_size = Vector2(210, 56)
	deep_btn.modulate = Color(1.0, 0.90, 0.42)
	deep_btn.pressed.connect(func() -> void:
		layer.queue_free()
		_descend_to_next_floor()
	)
	btn_row.add_child(deep_btn)

	var clear_btn := Button.new()
	clear_btn.text = "安全撤離 (100%)"
	clear_btn.custom_minimum_size = Vector2(210, 56)
	clear_btn.modulate = Color(0.62, 1.0, 0.78)
	clear_btn.pressed.connect(func() -> void:
		AudioManager.play("victory")
		layer.queue_free()
		GameState.sync_player_after_combat(hero_unit)
		SceneRouter.exit_realm("clear")
	)
	btn_row.add_child(clear_btn)


func _descend_to_next_floor() -> void:
	is_animating = false
	canvas.input_locked = false
	GameState.sync_player_after_combat(hero_unit)
	var keep_shield: int = int(hero_unit.get("shield", 0))
	var next_floor: int = GameState.advance_realm_next_floor()
	_ensure_floor_loaded()
	hero_unit = GameState.build_player_combat_unit()
	_apply_floor_affix_to_hero(hero_unit)
	var boon_floor_sh: int = int(GameState.get_realm_boon_effects().get("on_floor_shield", 0))
	hero_unit["shield"] = keep_shield + boon_floor_sh
	floor_turn_count = 0
	floor_state["relics_applied"] = true
	floor_state["cached_start_shield"] = int(hero_unit["shield"])
	SaveManager.save_game()
	AudioManager.play("door")
	_refresh()
	canvas.snap_camera_to_player()
	var b_name: String = str(floor_state.get("biome", {}).get("name_zh", "秘境"))
	var af: Dictionary = floor_state.get("floor_affix", {})
	var af_note: String = ("｜詞綴【%s】" % str(af.get("name_zh", ""))) if not af.is_empty() else ""
	var sh_note: String = ("｜聖印護盾+%d" % boon_floor_sh) if boon_floor_sh > 0 else ""
	status_label.text = "已進入第 %d 層【%s】%s%s！黃王×%d｜藍菁英×%d" % [
		next_floor, b_name, af_note, sh_note,
		int(floor_state.get("gold_boss_count", 0)),
		int(floor_state.get("elite_count", 0))
	]
	_spawn_cell_popup(_get_player_cell(), "第 %d 層：%s" % [next_floor, b_name], Color(1.0, 0.90, 0.42), 26)
	_trigger_boon_offer()


func _rebuild_hero_preserve_vitals() -> void:
	var cur_hp_keep: int = int(hero_unit.get("hp", 1))
	var cur_mp_keep: int = int(hero_unit.get("mp", 0))
	var cur_sh_keep: int = int(hero_unit.get("shield", 0))
	hero_unit = GameState.build_player_combat_unit()
	_apply_floor_affix_to_hero(hero_unit)
	hero_unit["hp"] = clampi(cur_hp_keep, 1, int(hero_unit.get("max_hp", cur_hp_keep)))
	hero_unit["mp"] = clampi(cur_mp_keep, 0, int(hero_unit.get("max_mp", cur_mp_keep)))
	hero_unit["shield"] = cur_sh_keep
	floor_state["cached_start_shield"] = cur_sh_keep


func _trigger_boon_offer() -> void:
	var choices: Array[Dictionary] = GameState.roll_realm_boon_choices(rng)
	if choices.is_empty():
		return
	SaveManager.save_game()
	_open_pending_boon_modal()


func _open_pending_boon_modal() -> void:
	var pending: Array = GameState.realm.get("pending_boon_choices", [])
	if pending.is_empty():
		_refresh()
		return
	var rerolls_left: int = int(GameState.realm.get("boon_rerolls_left", 0))
	RealmBoonModalRef.open(
		self,
		pending,
		rerolls_left,
		func(boon_id: String) -> void:
			var pr: Dictionary = GameState.pick_realm_boon(boon_id, hero_unit)
			if not bool(pr.get("ok", false)):
				AudioManager.play("error")
				status_label.text = str(pr.get("error", "無法選擇聖印"))
				return
			_rebuild_hero_preserve_vitals()
			GameState.sync_player_after_combat(hero_unit)
			SaveManager.save_game()
			AudioManager.play("level_up")
			var bname: String = str((pr.get("boon", {}) as Dictionary).get("name_zh", boon_id))
			var extras: PackedStringArray = []
			if int(pr.get("instant_shield", 0)) > 0:
				extras.append("護盾 +%d" % int(pr["instant_shield"]))
			if int(pr.get("instant_hp", 0)) > 0:
				extras.append("HP +%d" % int(pr["instant_hp"]))
			if int(pr.get("instant_mp", 0)) > 0:
				extras.append("MP +%d" % int(pr["instant_mp"]))
			status_label.text = "✦ 獲得局內聖印【%s】%s！" % [bname, ("（" + "、".join(extras) + "）") if not extras.is_empty() else ""]
			_spawn_cell_popup(_get_player_cell(), "✦%s!" % bname, Color(1.0, 0.88, 0.36), 25)
			_refresh(),
		func() -> void:
			var rr: Dictionary = GameState.reroll_realm_boon_choices(rng)
			if bool(rr.get("ok", false)):
				AudioManager.play("skill")
				SaveManager.save_game()
				_open_pending_boon_modal()
			else:
				AudioManager.play("error")
				status_label.text = str(rr.get("error", "重抽次數已用盡"))
				_refresh(),
		func() -> void:
			var sr: Dictionary = GameState.skip_realm_boon_for_heal(hero_unit)
			GameState.sync_player_after_combat(hero_unit)
			SaveManager.save_game()
			AudioManager.play("heal")
			var healed_v: int = int(sr.get("healed_hp", 0))
			status_label.text = "已略過聖印選擇，回復 HP +%d。" % healed_v
			_spawn_cell_popup(_get_player_cell(), "+%d HP" % healed_v, Color(0.45, 0.98, 0.65), 23)
			_refresh()
	)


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
	card.custom_minimum_size = Vector2(560, 270)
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

	var pending: Dictionary = GameState.realm.get("pending_loot", {"materials": {}, "equipment": [], "cards": {}})
	var p_mats: Dictionary = pending.get("materials", {})
	var p_eq_cnt: int = (pending.get("equipment", []) as Array).size()
	var p_cards_str: String = DataDB.format_craft_cards(pending.get("cards", {}))
	var body := Label.new()
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 20)
	body.text = "主動撤退可保留 70% 材料、全部新裝備（%d 件）與功能卡（%s），\n但會損失 30% 待結算材料。\n目前臨時材料：%s" % [p_eq_cnt, p_cards_str, DataDB.format_materials(p_mats)]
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

	var emp_list: Array = enemy.get("empowered_elements", [str(enemy.get("empowered_element", enemy.get("element", "wood")))])
	if emp_list.is_empty():
		emp_list = [str(enemy.get("empowered_element", enemy.get("element", "wood")))]
	var emp_elem: String = str(emp_list[0])
	var is_dual: bool = bool(enemy.get("is_dual_element", false)) and emp_list.size() >= 2
	var emp_names: PackedStringArray = []
	var emp_set: Dictionary = {}
	var weak_set: Dictionary = {}
	var weak_names: PackedStringArray = []
	for e_id_v: Variant in emp_list:
		var eid: String = str(e_id_v)
		emp_set[eid] = true
		emp_names.append(DataDB.get_element_display_name(eid))
		var e_def_i: Dictionary = DataDB.get_element(eid)
		for w: Variant in e_def_i.get("weak_to", []):
			var wid: String = str(w)
			if not weak_set.has(wid):
				weak_set[wid] = true
				weak_names.append(DataDB.get_element_display_name(wid))

	var r_tier: String = str(enemy.get("rarity_tier", "normal"))
	var elem_def: Dictionary = DataDB.get_element(emp_elem)
	var border_col: Color = Color(1.0, 0.85, 0.22) if r_tier == "gold_boss" else (Color(0.38, 0.78, 1.0) if r_tier == "elite" else Color(str(elem_def.get("color_hex", "#ECEFF1"))))

	var elem_map: Dictionary = DataDB.realm_rules.get("reverse_drop", {}).get("element_material_map", {})
	var drop_names: PackedStringArray = []
	var excluded_mats: PackedStringArray = []
	for e_id_v2: Variant in emp_list:
		var ex_id: String = str(e_id_v2)
		excluded_mats.append(str(DataDB.get_item(str(elem_map.get(ex_id, ""))).get("name_zh", DataDB.get_element_display_name(ex_id) + "碎片")))
	for e_key: Variant in elem_map.keys():
		if emp_set.has(str(e_key)):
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
	card.custom_minimum_size = Vector2(580, 320)
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(border_col, 0.96, 26, 22))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "[%s] %s" % ["/".join(emp_names), str(enemy.get("name_zh", "秘境怪"))]
	title.add_theme_font_size_override("font_size", 26)
	title.modulate = border_col.lightened(0.25)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(title)

	var equip_pct: int = int(round(float(enemy.get("equip_chance", 0.35)) * 100.0))
	var min_rar: String = str(enemy.get("min_rarity", ""))
	var min_rar_note: String = ("（保底%s以上）" % DataDB.get_rarity_display_name(min_rar)) if not min_rar.is_empty() else ""
	var dual_note: String = ("｜雙屬稀有 +%d%%" % int(round(float(enemy.get("bonus_rarity", 0.0)) * 100.0))) if is_dual else ""
	var af_str: String = EnemyScalerRef.format_enemy_affixes(enemy)
	var e_base_c: float = float(enemy.get("base_crit_chance", 0.05)) * 100.0
	var e_inc_c: float = float(enemy.get("crit_chance_increased_ratio", 0.0)) * 100.0
	var e_tot_c: float = float(enemy.get("total_crit_chance", 0.05)) * 100.0
	var crit_line: String = ("%.1f%%（基本 %.0f%% × (1+%.0f%%)）" % [e_tot_c, e_base_c, e_inc_c]) if e_inc_c > 0.1 else ("%.1f%%" % e_tot_c)
	var e_dmg_b: int = int(round(float(enemy.get("damage_bonus_ratio", 0.0)) * 100.0))
	var dmg_line: String = ("｜傷害 +%d%%" % e_dmg_b) if e_dmg_b > 0 else ""
	var bar_max_e: int = max(0, int(enemy.get("barrier_max", 0)))
	var bar_pts_e: int = max(0, int(enemy.get("barrier_points", 0)))
	var bar_elem_e: String = str(enemy.get("barrier_element", emp_elem))
	var tactic_lines: PackedStringArray = []
	if bar_max_e > 0:
		var b_weaks: PackedStringArray = []
		for bw_v: Variant in DataDB.get_element(bar_elem_e).get("weak_to", []):
			b_weaks.append(DataDB.get_element_display_name(str(bw_v)))
		tactic_lines.append("元素護盾：%s %d/%d（弱點%s削 2 格｜破盾暈眩 1T＋易傷 35%%）" % [
			DataDB.get_element_display_name(bar_elem_e), bar_pts_e, bar_max_e, "/".join(b_weaks) if not b_weaks.is_empty() else "他屬"
		])
	var cs_raw: Variant = enemy.get("charge_skill", null)
	if typeof(cs_raw) == TYPE_DICTIONARY and not (cs_raw as Dictionary).is_empty():
		var cs_d: Dictionary = cs_raw
		tactic_lines.append("蓄力重擊：【%s】×%.2f（每 %d 回合｜防禦可完美反擊，冰凍/破盾斷招）" % [
			str(cs_d.get("name_zh", "蓄力重擊")), float(cs_d.get("damage_mult", 1.85)), int(cs_d.get("every_turns", 3))
		])
	var tactic_block: String = ("\n" + "\n".join(tactic_lines)) if not tactic_lines.is_empty() else ""
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 19)
	body.text = "HP：%d / %d　｜　攻：%d　｜　防：%d　｜　速：%d\n暴率：%s%s\n層數詞綴：%s\n弱點屬性：%s（克制 ×1.35）%s\n掉落倍率：×%.2f｜掉裝率：%d%%%s%s\n\n【逆向掉落提示】\n✖ 排除掉落：%s\n✔ 可能掉落：%s" % [
		int(enemy.get("hp", 0)), int(enemy.get("max_hp", 1)),
		int(enemy.get("atk", 10)), int(enemy.get("def", 4)), int(enemy.get("speed", 10)),
		crit_line, dmg_line, af_str,
		"/".join(weak_names) if not weak_names.is_empty() else "無",
		tactic_block,
		float(enemy.get("drop_mult", 1.0)), equip_pct, min_rar_note, dual_note,
		"、".join(excluded_mats),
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
	dimmer.color = Color(0.04, 0.04, 0.07, 0.80)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 96)
	margin.add_theme_constant_override("margin_right", 96)
	margin.add_theme_constant_override("margin_top", 54)
	margin.add_theme_constant_override("margin_bottom", 54)
	layer.add_child(margin)
	UIThemeHelperRef.apply_safe_margins(margin, 96, 54, 96, 54)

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
	title.text = "秘境儲物空間（點擊方格檢視數值｜探索中禁換裝）"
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

	# 頂部藥水快捷列
	var p_bar := HBoxContainer.new()
	p_bar.add_theme_constant_override("separation", 8)
	vbox.add_child(p_bar)
	var cons: Dictionary = GameState.player.get("consumables", {})
	for cid: String in ["hp_potion_small", "hp_potion_large", "mp_potion_small", "mp_potion_large"]:
		var potion_id: String = cid
		var cnt: int = int(cons.get(potion_id, 0))
		var idef: Dictionary = DataDB.get_item(potion_id)
		var pbtn := Button.new()
		pbtn.text = "%s ×%d (1T)" % [str(idef.get("name_zh", potion_id)), cnt]
		pbtn.custom_minimum_size = Vector2(180, 46)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.disabled = is_animating or cnt <= 0
		pbtn.pressed.connect(func() -> void:
			layer.queue_free()
			_drink_potion(potion_id)
		)
		p_bar.add_child(pbtn)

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
	detail_card.custom_minimum_size = Vector2(430, 0)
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

	var st_state := {"source": "equipped", "slot": "weapon", "idx": -1, "filter": "all"}
	var render_ref := {"fn": Callable()}
	render_ref["fn"] = func() -> void:
		for ch: Node in left_box.get_children():
			ch.queue_free()
		var equip: Dictionary = GameState.player.get("equipment", {})
		var inv: Array = GameState.player.get("inventory_equipment", [])
		var pending: Dictionary = GameState.realm.get("pending_loot", {"materials": {}, "equipment": []})
		var p_mats: Dictionary = pending.get("materials", {})
		var p_eqs: Array = pending.get("equipment", [])
		var slot_labels := {"weapon": "武器", "armor": "防具", "accessory_1": "飾品1", "accessory_2": "飾品2"}

		var eq_hdr := Label.new()
		eq_hdr.text = "【目前穿戴（鎖定保護，死亡不遺失）】"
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

		var pend_hdr := Label.new()
		pend_hdr.text = "【本次秘境待結算戰利品（通關100% / 撤退70%+新裝 / 死20%失新裝）】"
		pend_hdr.add_theme_font_size_override("font_size", 18)
		pend_hdr.modulate = Color(0.68, 1.0, 0.84)
		left_box.add_child(pend_hdr)

		var pend_mat_lbl := Label.new()
		pend_mat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pend_mat_lbl.add_theme_font_size_override("font_size", 16)
		pend_mat_lbl.text = "待結算材料：%s" % DataDB.format_materials(p_mats)
		left_box.add_child(pend_mat_lbl)

		var flt_row := HBoxContainer.new()
		flt_row.add_theme_constant_override("separation", 6)
		left_box.add_child(flt_row)
		var flt_lbl := Label.new()
		flt_lbl.text = "裝備篩選："
		flt_lbl.add_theme_font_size_override("font_size", 17)
		flt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flt_row.add_child(flt_lbl)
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

		var pend_grid := GridContainer.new()
		pend_grid.columns = 5
		pend_grid.add_theme_constant_override("h_separation", 10)
		pend_grid.add_theme_constant_override("v_separation", 10)
		left_box.add_child(pend_grid)
		var p_shown: int = 0
		for pi in range(p_eqs.size()):
			var pidx: int = pi
			var pe: Dictionary = p_eqs[pidx]
			if not EquipmentGridUIRef.matches_filter(pe, str(st_state["filter"])):
				continue
			p_shown += 1
			var is_sel_p: bool = (str(st_state["source"]) == "pending" and int(st_state["idx"]) == pidx)
			var ptile: Button = EquipmentGridUIRef.make_item_grid_tile(pe, is_sel_p, "", Vector2(92, 92), false, "新", Color(0.55, 1.0, 0.78))
			ptile.pressed.connect(func() -> void:
				AudioManager.play("tap")
				st_state["source"] = "pending"
				st_state["idx"] = pidx
				(render_ref["fn"] as Callable).call()
			)
			pend_grid.add_child(ptile)
		if p_shown == 0:
			var none_p := Label.new()
			none_p.text = "尚無待結算新裝備（符合篩選條件）。"
			none_p.add_theme_font_size_override("font_size", 16)
			none_p.modulate = Color(0.76, 0.78, 0.84)
			left_box.add_child(none_p)

		var inv_hdr := Label.new()
		inv_hdr.text = "【家園背包裝備（%d 件）】" % inv.size()
		inv_hdr.add_theme_font_size_override("font_size", 18)
		inv_hdr.modulate = Color(0.84, 0.92, 1.0)
		left_box.add_child(inv_hdr)

		var inv_grid := GridContainer.new()
		inv_grid.columns = 5
		inv_grid.add_theme_constant_override("h_separation", 10)
		inv_grid.add_theme_constant_override("v_separation", 10)
		left_box.add_child(inv_grid)
		var i_shown: int = 0
		for ii in range(inv.size()):
			var iidx: int = ii
			var eq_d: Dictionary = inv[iidx]
			if not EquipmentGridUIRef.matches_filter(eq_d, str(st_state["filter"])):
				continue
			i_shown += 1
			var is_sel_i: bool = (str(st_state["source"]) == "inventory" and int(st_state["idx"]) == iidx)
			var itile: Button = EquipmentGridUIRef.make_item_grid_tile(eq_d, is_sel_i, "", Vector2(92, 92), false)
			itile.pressed.connect(func() -> void:
				AudioManager.play("tap")
				st_state["source"] = "inventory"
				st_state["idx"] = iidx
				(render_ref["fn"] as Callable).call()
			)
			inv_grid.add_child(itile)
		if i_shown == 0:
			var none_i := Label.new()
			none_i.text = "此分類暫無家園背包裝備。"
			none_i.add_theme_font_size_override("font_size", 16)
			none_i.modulate = Color(0.76, 0.78, 0.84)
			left_box.add_child(none_i)

		if str(st_state["source"]) == "pending" and int(st_state["idx"]) >= 0 and int(st_state["idx"]) < p_eqs.size():
			EquipmentGridUIRef.populate_readonly_detail(detail_box, p_eqs[int(st_state["idx"])], "本次秘境待結算", "※ 通關或主動撤退可帶回；若陣亡將遺失本次新裝備", true)
		elif str(st_state["source"]) == "inventory" and int(st_state["idx"]) >= 0 and int(st_state["idx"]) < inv.size():
			EquipmentGridUIRef.populate_readonly_detail(detail_box, inv[int(st_state["idx"])], "家園背包中", "※ 秘境探索中僅供檢視（返家園鐵匠鋪可穿戴／分解／洗鍊）", true)
		else:
			var sk_sel: String = str(st_state["slot"])
			EquipmentGridUIRef.populate_readonly_detail(detail_box, equip.get(sk_sel, null), "穿戴於：" + str(slot_labels.get(sk_sel, "")), "※ 穿戴裝備受保護，陣亡不遺失", false)

	(render_ref["fn"] as Callable).call()
	layer.tree_exited.connect(func() -> void:
		render_ref["fn"] = Callable()
		render_ref.clear()
	)


func _open_event_modal(ev_entry: Dictionary) -> void:
	var old_m: Node = get_node_or_null("RealmEventModal")
	if old_m != null:
		old_m.queue_free()
	var ev_def: Dictionary = DataDB.get_realm_event(str(ev_entry.get("event_id", "")))
	if ev_def.is_empty() or bool(ev_entry.get("resolved", false)):
		return

	var ev_col := Color(str(ev_def.get("color_hex", "#C48CFF")))
	var layer := CanvasLayer.new()
	layer.name = "RealmEventModal"
	layer.layer = 26
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.03, 0.03, 0.07, 0.80)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(700, 320)
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(ev_col, 0.96, 28, 22))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	card.add_child(vbox)

	var t_lbl := Label.new()
	t_lbl.text = "✦ 秘境奇遇：%s" % str(ev_def.get("name_zh", "未知事件"))
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.add_theme_font_size_override("font_size", 30)
	t_lbl.modulate = ev_col.lightened(0.28)
	vbox.add_child(t_lbl)

	var desc := Label.new()
	desc.text = str(ev_def.get("desc", ""))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 19)
	vbox.add_child(desc)

	for ch_v: Variant in ev_def.get("choices", []):
		if typeof(ch_v) != TYPE_DICTIONARY:
			continue
		var ch: Dictionary = ch_v
		var ch_id: String = str(ch.get("id", ""))
		var m_cost: Dictionary = ch.get("cost", {})
		var can_pay: bool = m_cost.is_empty() or GameState.has_materials(m_cost)
		var cb := Button.new()
		cb.custom_minimum_size = Vector2(0, 56)
		cb.text = str(ch.get("label", ch_id)) + ("" if can_pay else "（材料不足）")
		cb.disabled = not can_pay
		cb.modulate = ev_col.lightened(0.32) if can_pay else Color(0.85, 0.85, 0.85)
		cb.pressed.connect(func() -> void:
			var rres: Dictionary = GameState.resolve_realm_event_choice(ev_entry, ch_id, hero_unit, rng)
			if not bool(rres.get("ok", false)):
				AudioManager.play("error")
				status_label.text = "無法選擇該選項：%s" % str(rres.get("error", ""))
				return
			layer.queue_free()
			# 重建 hero_unit 讓新 run_buffs 立即生效並保留當前 HP/MP/護盾
			var cur_hp_keep: int = int(hero_unit.get("hp", 1))
			var cur_mp_keep: int = int(hero_unit.get("mp", 0))
			var cur_sh_keep: int = int(hero_unit.get("shield", 0))
			hero_unit = GameState.build_player_combat_unit()
			_apply_floor_affix_to_hero(hero_unit)
			hero_unit["hp"] = clampi(cur_hp_keep, 1, int(hero_unit.get("max_hp", cur_hp_keep)))
			hero_unit["mp"] = clampi(cur_mp_keep, 0, int(hero_unit.get("max_mp", cur_mp_keep)))
			hero_unit["shield"] = cur_sh_keep
			floor_state["cached_start_shield"] = cur_sh_keep
			SaveManager.save_game()
			AudioManager.play("chest" if str(rres.get("effect_kind", "")) != "none" else "tap")
			var msg_ev: String = "【%s】%s" % [str(rres.get("event_name", "奇遇")), str(rres.get("message", ""))]
			status_label.text = msg_ev
			_spawn_cell_popup(_get_player_cell(), "✦奇遇完成", ev_col.lightened(0.32), 24)
			_refresh()
			var ev_eq: Dictionary = rres.get("dropped_equipment", {})
			if not ev_eq.is_empty():
				LootDropBannerRef.show_drop(self, ev_eq, false, "秘境奇遇戰利品（待結算）", func() -> void: _open_storage_modal())
		)
		vbox.add_child(cb)

	var later_btn := Button.new()
	later_btn.text = "稍後再決定（關閉視窗）"
	later_btn.custom_minimum_size = Vector2(0, 44)
	later_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	vbox.add_child(later_btn)


func _get_player_cell() -> Vector2i:
	var arr: Array = GameState.realm.get("player_cell", [1, 5])
	return Vector2i(int(arr[0]), int(arr[1]))


func _on_tile_clicked(cell: Vector2i) -> void:
	if is_animating:
		return
	var player_cell: Vector2i = _get_player_cell()
	var enemy_idx: int = _find_alive_enemy_index(cell)
	if enemy_idx >= 0:
		var dist_e: int = IsoGridRef.manhattan(player_cell, cell)
		var w_rng: int = max(1, int(hero_unit.get("weapon_range", 1)))
		if dist_e == 1 or (dist_e <= w_rng and _has_realm_los(player_cell, cell)):
			canvas.add_tap_ripple(cell, Color(1.0, 0.82, 0.28) if dist_e > 1 else Color(1.0, 0.56, 0.25))
			_perform_turn_action({"type": "attack"}, floor_state["enemies"][enemy_idx])
		else:
			canvas.add_tap_ripple(cell, Color(0.62, 0.85, 1.0))
			AudioManager.play("tap")
			_open_enemy_inspect_modal(floor_state["enemies"][enemy_idx])
			if dist_e <= w_rng:
				status_label.text = "視線被牆壁阻擋！請調整站位或靠近後攻擊。"
			else:
				status_label.text = "已開啟怪物情資（距離 %d 格｜武器射程 %d 格）。" % [dist_e, w_rng]
		return

	var clicked_tile: String = str(floor_state.get("tiles", {}).get("%d,%d" % [cell.x, cell.y], "wall"))
	if clicked_tile == "chasm":
		canvas.add_tap_ripple(cell, Color(1.0, 0.48, 0.24))
		AudioManager.play("error")
		var haz_name: String = str(floor_state.get("biome", {}).get("hazard_name", "深淵"))
		status_label.text = "此格為%s，無法通行。" % haz_name
		return
	if clicked_tile == "wall":
		canvas.add_tap_ripple(cell, Color(1.0, 0.36, 0.32))
		AudioManager.play("error")
		status_label.text = "此格為障礙物，無法通行。"
		return

	if IsoGridRef.manhattan(player_cell, cell) == 1:
		canvas.add_tap_ripple(cell, Color(1.0, 0.90, 0.45))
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
		canvas.add_tap_ripple(path[0], Color(1.0, 0.90, 0.45))
		_step_player_to(path[0])
	else:
		canvas.add_tap_ripple(cell, Color(1.0, 0.40, 0.36))
		AudioManager.play("error")
		status_label.text = "無法到達該格（可能被怪物、障礙或深淵阻擋）。"


func _is_realm_cell_walkable(p: Vector2i) -> bool:
	if str(floor_state.get("tiles", {}).get("%d,%d" % [p.x, p.y], "wall")) != "floor":
		return false
	return _find_alive_enemy_index(p) < 0


func _step_player_to(cell: Vector2i) -> void:
	is_animating = true
	canvas.input_locked = true
	canvas.follow_camera = true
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

	for ch_var: Variant in floor_state.get("chests", []):
		var ch: Dictionary = ch_var
		if bool(ch.get("opened", false)):
			continue
		var chc: Array = ch.get("cell", [-1, -1])
		if int(chc[0]) == cell.x and int(chc[1]) == cell.y:
			ch["opened"] = true
			GameState.record_realm_run_stat("chests_opened", 1)
			var mats: Dictionary = ch.get("materials", {})
			var m_bonus: float = 1.0 + GameState.get_resident_perk_value("realm_material_bonus")
			var final_mats: Dictionary = {}
			for mid: String in mats.keys():
				var amt: int = max(1, int(round(float(mats[mid]) * m_bonus)))
				final_mats[mid] = amt
				GameState.add_realm_pending_material(mid, amt)
			var ch_card_id: String = CraftCardSystemRef.roll_card_drop(DataDB.craft_cards_raw, "realm_chest", rng)
			var ch_card_note := ""
			if not ch_card_id.is_empty():
				GameState.add_realm_pending_card(ch_card_id, 1)
				var cdef: Dictionary = DataDB.get_craft_card(ch_card_id)
				ch_card_note = " ＋ 功能卡【%s】×1" % str(cdef.get("name_zh", ch_card_id))
				_spawn_cell_popup(cell, "★%s!" % str(cdef.get("short_zh", "功能卡")), Color(str(cdef.get("color_hex", "#FFD54F"))), 24)
			else:
				_spawn_cell_popup(cell, "秘境寶箱!", Color(1.0, 0.85, 0.30))
			AudioManager.play("chest")
			status_label.text = "開啟秘境寶箱（暫存臨時背包）：%s%s" % [DataDB.format_materials(final_mats), ch_card_note]

	for ev_var: Variant in floor_state.get("events", []):
		var ev_d: Dictionary = ev_var
		if bool(ev_d.get("resolved", false)):
			continue
		var evc: Array = ev_d.get("cell", [-1, -1])
		if int(evc[0]) == cell.x and int(evc[1]) == cell.y:
			is_animating = false
			canvas.input_locked = false
			AudioManager.play("skill")
			_refresh()
			_open_event_modal(ev_d)
			return

	var exit_arr: Array = floor_state.get("exit_cell", [-1, -1])
	if int(exit_arr[0]) == cell.x and int(exit_arr[1]) == cell.y:
		is_animating = false
		canvas.input_locked = false
		AudioManager.play("victory")
		_refresh()
		_open_portal_decision_modal()
		return

	await get_tree().create_timer(0.04).timeout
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
	var sk_rng: int = DataDB.get_skill_range(skill_id)
	var target_idx: int = _find_nearest_enemy_in_range(_get_player_cell(), sk_rng)
	if target_idx < 0:
		AudioManager.play("error")
		status_label.text = "射程 %d 格內沒有可視怪物！" % sk_rng
		return
	_perform_turn_action({"type": "skill", "skill_id": skill_id}, floor_state["enemies"][target_idx])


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


func _roll_equipment_rarity_with_floor(min_rarity: String, extra_rarity_bonus: float = 0.0) -> String:
	var rarity_bonus: float = float(floor_state.get("rarity_bonus", 0.0)) + extra_rarity_bonus
	var loot_gen := LootGeneratorRef.new(DataDB.affixes_data)
	var rolled_id: String = str(loot_gen.roll_rarity(rarity_bonus, rng).get("id", "common"))
	var mod_eff: Dictionary = GameState.realm.get("map_device_effects", {})
	var set_bonus: float = float(mod_eff.get("set_drop_bonus", 0.0))
	if set_bonus > 0.0 and rolled_id != "unique" and rolled_id != "set" and rng.randf() < set_bonus:
		rolled_id = "set"
	var order := ["common", "magic", "rare", "set", "unique"]
	if not min_rarity.is_empty():
		var min_i: int = order.find(min_rarity)
		var cur_i: int = order.find(rolled_id)
		if min_i >= 0 and cur_i < min_i:
			return min_rarity
	return rolled_id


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
	canvas.follow_camera = true
	var spd_scale: float = GameState.get_combat_speed_scale()
	if typeof(target_enemy) == TYPE_DICTIONARY:
		var target_ec: Array = (target_enemy as Dictionary).get("cell", [0, 0])
		var from_px: Vector2 = canvas.cell_to_world_pos(Vector2(float(_get_player_cell().x), float(_get_player_cell().y)))
		var to_px: Vector2 = canvas.cell_to_world_pos(Vector2(float(target_ec[0]), float(target_ec[1])))
		var lunge_dir: Vector2 = (to_px - from_px).normalized() * 18.0
		var lunge_tw := create_tween()
		lunge_tw.tween_method(func(t: float) -> void:
			canvas.player_lunge_offset = lunge_dir * sin(t * PI)
			canvas.queue_redraw()
		, 0.0, 1.0, 0.14 * spd_scale)
		await lunge_tw.finished
		if not is_inside_tree():
			return
		canvas.player_lunge_offset = Vector2.ZERO

	var msg := ""
	if typeof(target_enemy) == TYPE_DICTIONARY:
		var e: Dictionary = target_enemy
		var ec_arr: Array = e.get("cell", [0, 0])
		var ec := Vector2i(int(ec_arr[0]), int(ec_arr[1]))
		var hit_dist: int = IsoGridRef.manhattan(_get_player_cell(), ec)
		if hit_dist >= 2:
			e["alerted"] = true
		var emp_list: Array = e.get("empowered_elements", [str(e.get("empowered_element", e.get("element", "physical")))])
		var emp_tag_parts: PackedStringArray = []
		for el_v: Variant in emp_list:
			emp_tag_parts.append(DataDB.get_element_display_name(str(el_v)))
		var emp_tag: String = "/".join(emp_tag_parts)
		if bool(res.get("dodged", false)):
			AudioManager.play("step")
			_spawn_cell_popup(ec, "閃避!", Color(0.75, 0.96, 1.0), 25)
			msg = "[%s]%s 閃避了你的攻擊！" % [emp_tag, str(e.get("name_zh", ""))]
		else:
			var dmg_info: Dictionary = res.get("damage", {})
			var dmg_amt: int = int(dmg_info.get("final_damage", 0))
			var is_crit: bool = bool(dmg_info.get("is_crit", false))
			var fx_elem: String = str(res.get("skill_element", "physical")) if str(action.get("type", "")) == "skill" else "physical"
			AudioManager.play("crit" if is_crit else ("skill" if str(action.get("type", "")) == "skill" else "hit"))
			if DisplayServer.get_name() != "headless" and vfx_layer != null:
				var e_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(ec.x), float(ec.y))) - vfx_layer.get_global_rect().position + Vector2(0, -18)
				vfx_layer.spawn_hit_effect(e_px, fx_elem, is_crit, 0.96 if is_crit else 0.74)
			var bonus_tag: String = " 追擊!" if res.has("bonus_vs_status_triggered") else ""
			var hits_n: int = int(res.get("hits_landed", 1))
			var hit_tag: String = (" ×%d" % hits_n) if hits_n > 1 else ""
			var ranged_tag: String = " 遠射" if hit_dist >= 2 else ""
			_spawn_cell_popup(ec, ("暴擊 -%d!%s%s" % [dmg_amt, hit_tag, bonus_tag]) if is_crit else ("-%d%s%s" % [dmg_amt, hit_tag, bonus_tag]), Color(1.0, 0.88, 0.30) if is_crit else Color(1.0, 0.95, 0.82), 27 if is_crit else 23)
			msg = "%s對[%s]%s%s%s 造成 %d 傷害！" % [ranged_tag, emp_tag, str(e.get("name_zh", "")), hit_tag, bonus_tag, dmg_amt]
			if int(res.get("skill_shield_added", 0)) > 0:
				_spawn_cell_popup(_get_player_cell(), "🛡護盾 +%d" % int(res["skill_shield_added"]), Color(0.55, 0.90, 1.0), 21)
				msg += " 🛡護盾+%d" % int(res["skill_shield_added"])
			if int(res.get("lifesteal_healed", 0)) > 0:
				var ls_tag: String = "物吸" if str(res.get("lifesteal_type", "physical")) == "physical" else "元吸"
				_spawn_cell_popup(_get_player_cell(), "%s +%d" % [ls_tag, int(res["lifesteal_healed"])], Color(0.98, 0.48, 0.62), 20)
				msg += " %s+%d" % [ls_tag, int(res["lifesteal_healed"])]
			if int(res.get("crit_shield_added", 0)) > 0:
				_spawn_cell_popup(_get_player_cell(), "🛡暴盾 +%d" % int(res["crit_shield_added"]), Color(0.62, 0.90, 1.0), 20)
				msg += " 🛡暴盾+%d" % int(res["crit_shield_added"])
			if res.has("double_strike"):
				var ds: Dictionary = res["double_strike"]
				var ds_dmg: int = int((ds.get("damage", {}) as Dictionary).get("final_damage", 0))
				var ds_crit: bool = bool((ds.get("damage", {}) as Dictionary).get("is_crit", false))
				AudioManager.play("crit" if ds_crit else "hit")
				_spawn_cell_popup(ec, "⚡連擊 -%d%s" % [ds_dmg, "!" if ds_crit else ""], Color(0.55, 0.96, 1.0), 25 if ds_crit else 22)
				msg += " ⚡連擊-%d" % ds_dmg
				if int(ds.get("lifesteal_healed", 0)) > 0:
					_spawn_cell_popup(_get_player_cell(), "吸血 +%d" % int(ds["lifesteal_healed"]), Color(0.98, 0.48, 0.62), 19)
			if res.has("elemental_reaction"):
				var rxn: Dictionary = res["elemental_reaction"]
				GameState.record_stat("reactions_triggered", 1)
				if str(rxn.get("id", "")) == "crystallize":
					GameState.record_bounty_event("tactical_guard", 1)
				AudioManager.play("reaction")
				var r_col := Color(str(rxn.get("color_hex", "#FFD54F")))
				if DisplayServer.get_name() != "headless" and vfx_layer != null:
					var r_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(ec.x), float(ec.y))) - vfx_layer.get_global_rect().position + Vector2(0, -18)
					vfx_layer.spawn_hit_effect(r_px, "reaction", true, 1.15)
				_spawn_cell_popup(ec, "✦%s!" % str(rxn.get("short_zh", "元素反應")), r_col, 26)
				msg += " ✦%s" % str(rxn.get("short_zh", "反應"))
				if int(rxn.get("bonus_damage", 0)) > 0:
					msg += "+%d傷" % int(rxn["bonus_damage"])
				if int(rxn.get("healed_hp", 0)) > 0:
					_spawn_cell_popup(_get_player_cell(), "回血 +%d" % int(rxn["healed_hp"]), Color(0.45, 0.98, 0.65), 20)
				if int(rxn.get("shield_added", 0)) > 0:
					_spawn_cell_popup(_get_player_cell(), "結晶盾 +%d" % int(rxn["shield_added"]), Color(0.98, 0.85, 0.42), 20)
			if res.has("barrier_break"):
				var bb: Dictionary = res["barrier_break"]
				if bool(bb.get("broken", false)):
					GameState.record_stat("barriers_broken", 1)
					AudioManager.play("shield_break")
					if DisplayServer.get_name() != "headless" and vfx_layer != null:
						var bb_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(ec.x), float(ec.y))) - vfx_layer.get_global_rect().position + Vector2(0, -18)
						vfx_layer.spawn_hit_effect(bb_px, "shield_break", true, 1.28)
					_spawn_cell_popup(ec, "💥破盾-%d 暈眩!" % int(bb.get("bonus_damage", 0)), Color(0.55, 0.96, 1.0), 27)
					msg += " 💥破盾崩解(-%d)" % int(bb.get("bonus_damage", 0))
				elif int(bb.get("shred", 0)) > 0:
					_spawn_cell_popup(ec, "削盾 -%d" % int(bb["shred"]), Color(0.58, 0.90, 1.0), 20)
			if res.has("charge_interrupted") and bool((res["charge_interrupted"] as Dictionary).get("interrupted", false)):
				GameState.record_stat("charges_interrupted", 1)
				AudioManager.play("shield_break")
				_spawn_cell_popup(ec, "⚡斷招 -%d!" % int((res["charge_interrupted"] as Dictionary).get("damage", 0)), Color(1.0, 0.88, 0.34), 26)
				msg += " ⚡斷招!"
		if int(e.get("hp", 0)) <= 0:
			var is_gold_boss: bool = (str(e.get("rarity_tier", "")) == "gold_boss")
			if DisplayServer.get_name() != "headless":
				if vfx_layer != null:
					var ko_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(ec.x), float(ec.y))) - vfx_layer.get_global_rect().position + Vector2(0, -18)
					vfx_layer.spawn_hit_effect(ko_px, "fire" if is_gold_boss else str(e.get("empowered_element", "fire")), true, 1.32 if is_gold_boss else 1.05)
				await get_tree().create_timer((0.42 if is_gold_boss else 0.30) * spd_scale).timeout
				if not is_inside_tree():
					return
			msg += _resolve_realm_enemy_kill(e, ec, emp_list)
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
		GameState.record_bounty_event("tactical_guard", 1)
		AudioManager.play("tap")
		var d_sh: int = int(res.get("defend_shield_added", 0))
		var d_pop: String = ("防禦 +%dMP 盾+%d" % [int(res.get("mp_recovered", 0)), d_sh]) if d_sh > 0 else ("防禦 +%dMP" % int(res.get("mp_recovered", 0)))
		_spawn_cell_popup(_get_player_cell(), d_pop, Color(0.75, 0.92, 1.0), 21)
		msg = "進入防禦架勢（MP +%d%s）" % [int(res.get("mp_recovered", 0)), ("、護盾 +%d" % d_sh) if d_sh > 0 else ""]

	if int(res.get("regen_hp", 0)) > 0:
		_spawn_cell_popup(_get_player_cell(), "回血 +%d" % int(res["regen_hp"]), Color(0.45, 0.98, 0.65), 19)

	status_label.text = msg
	await get_tree().create_timer((0.16 * spd_scale) if DisplayServer.get_name() != "headless" else 0.01).timeout
	if not is_inside_tree():
		return
	await _advance_enemies_turn_animated()
	is_animating = false
	canvas.input_locked = false
	_refresh()


func _resolve_realm_enemy_kill(e: Dictionary, ec: Vector2i, emp_list: Array) -> String:
	var is_gold_boss: bool = (str(e.get("rarity_tier", "")) == "gold_boss")
	var r_tier_pre: String = str(e.get("rarity_tier", "normal"))
	var boon_eff: Dictionary = GameState.get_realm_boon_effects()
	e["alive"] = false
	GameState.record_stat("total_kills", 1)
	GameState.record_enemy_kill(str(e.get("enemy_id", "")))
	GameState.record_bounty_event("enemy_kill", 1)
	GameState.record_realm_run_stat("kills", 1)
	if r_tier_pre == "elite":
		GameState.record_realm_run_stat("elites_slain", 1)
		GameState.record_bounty_event("realm_elite_kill", 1)
	elif is_gold_boss:
		GameState.record_realm_run_stat("gold_bosses_slain", 1)
		GameState.record_bounty_event("realm_gold_boss_kill", 1)
	if bool(e.get("is_dual_element", false)):
		GameState.record_bounty_event("realm_dual_kill", 1)

	# 局內聖印擊殺回復（如連斬之勢：回血 % + 回魔）
	var kill_heal_note := ""
	var k_hp_pct: float = float(boon_eff.get("on_kill_heal_pct", 0.0))
	var k_mp: int = int(round(float(boon_eff.get("on_kill_mp", 0.0))))
	if k_hp_pct > 0.0 and not bool(hero_unit.get("disable_hp_regen", false)):
		var kh: int = max(1, int(round(float(hero_unit.get("max_hp", 120)) * k_hp_pct)))
		hero_unit["hp"] = min(int(hero_unit.get("max_hp", 120)), int(hero_unit.get("hp", 1)) + kh)
		kill_heal_note += " 回HP+%d" % kh
	if k_mp > 0:
		hero_unit["mp"] = min(int(hero_unit.get("max_mp", 50)), int(hero_unit.get("mp", 0)) + k_mp)
		kill_heal_note += " 回MP+%d" % k_mp

	var e_def: Dictionary = DataDB.get_enemy(str(e.get("enemy_id", "")))
	var drop_mult: float = float(e.get("drop_mult", 1.0)) + float(boon_eff.get("boon_drop_mult_bonus", 0.0))
	var drops: Dictionary = drop_resolver.resolve_realm_enemy_drops_multi(e_def, emp_list, rng, drop_mult)
	for mid: String in drops.keys():
		GameState.add_realm_pending_material(mid, int(drops[mid]))
	var loot_note := ""
	var eq_chance: float = clampf(float(e.get("equip_chance", 0.35)) + float(boon_eff.get("boon_equip_chance_bonus", 0.0)), 0.0, 1.0)
	if rng.randf() < eq_chance:
		var loot_gen := LootGeneratorRef.new(DataDB.affixes_data)
		var extra_rar: float = float(e.get("bonus_rarity", 0.0))
		var force_rar: String = _roll_equipment_rarity_with_floor(str(e.get("min_rarity", "")), extra_rar)
		var drop_ilvl: int = max(1, int(GameState.realm.get("floor_index", 1)) + (1 if is_gold_boss else 0))
		var rolled_eq: Dictionary = loot_gen.generate_equipment("", float(floor_state.get("rarity_bonus", 0.0)) + extra_rar, rng, force_rar, drop_ilvl)
		GameState.add_realm_pending_equipment(rolled_eq)
		var r_zh: String = DataDB.get_rarity_display_name(str(rolled_eq.get("rarity", "common")))
		loot_note = "＋[Lv.%d %s]%s" % [int(rolled_eq.get("item_level", drop_ilvl)), r_zh, str(rolled_eq.get("name_zh", ""))]
		_spawn_cell_popup(ec, "★Lv.%d[%s]%s" % [int(rolled_eq.get("item_level", drop_ilvl)), r_zh, str(rolled_eq.get("name_zh", "")).left(4)], DataDB.get_rarity_color(str(rolled_eq.get("rarity", "common"))), 21)
		LootDropBannerRef.show_drop(self, rolled_eq, false, "秘境待結算戰利品（探索中禁換裝）", func() -> void: _open_storage_modal())
	var r_tier: String = str(e.get("rarity_tier", "normal"))
	var card_src: String = "realm_gold_boss" if is_gold_boss else ("realm_elite" if r_tier == "elite" else "realm_normal")
	var card_extra: float = float((GameState.realm.get("map_device_effects", {}) as Dictionary).get("extra_card_drop_bonus", 0.0)) + float(boon_eff.get("boon_card_drop_bonus", 0.0))
	if bool(e.get("is_dual_element", false)):
		var dr_cfg: Dictionary = DataDB.craft_cards_raw.get("drop_rates", {})
		card_extra += float(dr_cfg.get("dual_element_gold_boss_bonus", 0.10)) if is_gold_boss else (float(dr_cfg.get("dual_element_elite_bonus", 0.04)) if r_tier == "elite" else 0.0)
	var drop_card_id: String = CraftCardSystemRef.roll_card_drop(DataDB.craft_cards_raw, card_src, rng, card_extra)
	if not drop_card_id.is_empty():
		GameState.add_realm_pending_card(drop_card_id, 1)
		var dc_def: Dictionary = DataDB.get_craft_card(drop_card_id)
		loot_note += "＋功能卡【%s】" % str(dc_def.get("short_zh", drop_card_id))
		_spawn_cell_popup(ec, "★%s!" % str(dc_def.get("short_zh", "功能卡")), Color(str(dc_def.get("color_hex", "#FFD54F"))), 24)
	var exp_mult: float = float(e.get("exp_mult", 1.0))
	var exp_gain: int = max(1, int(round(float(int(e_def.get("base_exp", 18)) + _compute_env_total() * 2) * exp_mult)))
	GameState.record_realm_run_stat("exp_earned", exp_gain)
	GameState.sync_player_after_combat(hero_unit)
	var lv_res: Dictionary = GameState.add_exp(exp_gain)
	GameState.advance_expedition_battle(1)
	var lv_note := ""
	if bool(lv_res.get("leveled_up", false)):
		var keep_shield: int = int(hero_unit.get("shield", 0))
		hero_unit = GameState.build_player_combat_unit()
		_apply_floor_affix_to_hero(hero_unit)
		hero_unit["shield"] = keep_shield
		AudioManager.play("level_up")
		_spawn_cell_popup(_get_player_cell(), "升級 Lv.%d!" % int(lv_res["new_level"]), Color(1.0, 0.90, 0.32), 28)
		lv_note = " ★升級 Lv.%d(屬性+%d 天賦+%d)" % [int(lv_res["new_level"]), int(lv_res.get("stat_points_gained", 5)), int(lv_res.get("talent_points_gained", 1))]
	elif is_gold_boss:
		AudioManager.play("chest")
	var gem_note := ""
	if is_gold_boss:
		var mod_gem_b: int = int((GameState.realm.get("map_device_effects", {}) as Dictionary).get("gold_boss_gem_bonus", 0)) + int(round(float(boon_eff.get("boon_gold_boss_gems", 0.0))))
		var g_gain: int = GameState.award_realm_gold_boss_gems(int(GameState.realm.get("floor_index", 1)), mod_gem_b)
		if g_gain > 0:
			gem_note = "、星鑽 +%d" % g_gain
			_spawn_cell_popup(ec, "星鑽 +%d!" % g_gain, Color(0.44, 0.92, 1.0), 25)
	return " 擊殺！EXP+%d%s、掉落 %s %s%s%s" % [exp_gain, kill_heal_note, DataDB.format_materials(drops), loot_note, gem_note, lv_note]


func _advance_enemies_turn_animated() -> void:
	var player_cell: Vector2i = _get_player_cell()
	var gs: Array = floor_state.get("grid_size", [11, 11])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var move_anims: Array[Dictionary] = []
	var ranged_cfg: Dictionary = DataDB.get_ranged_combat_rules()
	var alert_steps: int = max(1, int(ranged_cfg.get("alert_pursue_steps", 2)))
	var elite_steps: int = max(1, int(ranged_cfg.get("elite_pursue_steps", 2)))
	var bolt_range: int = max(2, int(ranged_cfg.get("counter_bolt_range", 3)))
	var bolt_mult: float = float(ranged_cfg.get("counter_bolt_damage_mult", 0.75))

	for e_var: Variant in floor_state.get("enemies", []):
		var e: Dictionary = e_var
		if not bool(e.get("alive", true)):
			continue
		var ec_arr: Array = e.get("cell", [0, 0])
		var e_cell := Vector2i(int(ec_arr[0]), int(ec_arr[1]))
		var dist: int = IsoGridRef.manhattan(e_cell, player_cell)
		var r_tier: String = str(e.get("rarity_tier", "normal"))
		var is_alerted: bool = bool(e.get("alerted", false))
		if dist == 1:
			var e_act: Dictionary = engine.decide_enemy_action(e, "realm")
			var e_atype: String = str(e_act.get("type", "attack"))
			var eres: Dictionary = engine.execute_action(e, hero_unit, e_act, "realm")
			if bool(eres.get("skipped_by_stun", false)):
				AudioManager.play("shield_break")
				_spawn_cell_popup(e_cell, "💫暈眩跳過", Color(0.55, 0.96, 1.0), 21)
				status_label.text += " ｜%s 暈眩跳過" % str(e.get("name_zh", "敵方"))
			elif e_atype == "charge_prepare":
				AudioManager.play("charge_warn")
				if DisplayServer.get_name() != "headless" and vfx_layer != null:
					var cw_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(e_cell.x), float(e_cell.y))) - vfx_layer.get_global_rect().position + Vector2(0, -18)
					vfx_layer.spawn_hit_effect(cw_px, "charge", true, 1.08)
				_spawn_cell_popup(e_cell, "🔥蓄力:%s!" % str(eres.get("charge_name", "重擊")), Color(1.0, 0.56, 0.25), 24)
				status_label.text += " ｜🔥%s蓄力【%s】！(防禦可完美反擊)" % [str(e.get("name_zh", "")), str(eres.get("charge_name", "重擊"))]
			elif bool(eres.get("dodged", false)):
				AudioManager.play("step")
				_spawn_cell_popup(player_cell, "閃避!", Color(0.75, 0.96, 1.0), 23)
				if eres.has("dodge_counter"):
					var dc: Dictionary = eres["dodge_counter"]
					var dc_dmg: int = int((dc.get("damage", {}) as Dictionary).get("final_damage", 0))
					AudioManager.play("hit")
					_spawn_cell_popup(e_cell, "⚡反擊 -%d" % dc_dmg, Color(0.45, 0.96, 1.0), 23)
					status_label.text += " ｜⚡閃避反擊-%d!" % dc_dmg
				else:
					status_label.text += " ｜閃避!"
			elif int(hero_unit.get("hp", 0)) <= 0:
				is_animating = false
				AudioManager.play("defeat")
				SceneRouter.exit_realm("death")
				return
			elif not bool(eres.get("skipped_by_freeze", false)):
				var dmg_taken: int = int(eres.get("hit", {}).get("hp_damage", 0))
				AudioManager.play("hit")
				var is_chg_rel: bool = (e_atype == "charge_release")
				_spawn_cell_popup(player_cell, ("⚡重擊 -%d" % dmg_taken) if is_chg_rel else ("-%d" % dmg_taken), Color(1.0, 0.30, 0.26) if is_chg_rel else Color(1.0, 0.45, 0.42), 26 if is_chg_rel else 23)
				status_label.text += (" ｜⚡蓄力爆發 -%d HP" % dmg_taken) if is_chg_rel else (" ｜受反擊 -%d HP" % dmg_taken)
				if eres.has("perfect_guard_counter"):
					var pg: Dictionary = eres["perfect_guard_counter"]
					var pg_dmg: int = int((pg.get("damage", {}) as Dictionary).get("final_damage", 0))
					GameState.record_stat("charges_interrupted", 1)
					AudioManager.play("shield_break")
					_spawn_cell_popup(e_cell, "🛡完美反擊 -%d!" % pg_dmg, Color(0.55, 0.96, 1.0), 26)
					status_label.text += " 🛡完美格擋反擊-%d(+%dMP)" % [pg_dmg, int(pg.get("mp_recovered", 0))]
				if eres.has("double_strike"):
					var e_ds: Dictionary = eres["double_strike"]
					var e_ds_dmg: int = int((e_ds.get("hit", {}) as Dictionary).get("hp_damage", 0))
					_spawn_cell_popup(player_cell, "⚡連擊 -%d" % e_ds_dmg, Color(1.0, 0.62, 0.36), 21)
					status_label.text += " ⚡連擊-%d" % e_ds_dmg
				if int(eres.get("thorns_damage", 0)) > 0:
					_spawn_cell_popup(e_cell, "🌵反傷 -%d" % int(eres["thorns_damage"]), Color(0.66, 0.98, 0.56), 22)
					status_label.text += " 🌵反傷-%d" % int(eres["thorns_damage"])
			if int(e.get("hp", 0)) <= 0:
				var e_emp_list: Array = e.get("empowered_elements", [str(e.get("empowered_element", "wood"))])
				status_label.text += _resolve_realm_enemy_kill(e, e_cell, e_emp_list)
		elif dist <= 6:
			# 反風箏：被遠射警戒、菁英或小黃王在射程內且視線無阻時，有機會以元素反擊彈回擊
			var can_bolt: bool = (dist <= bolt_range) and _has_realm_los(e_cell, player_cell) and (is_alerted or r_tier == "elite" or r_tier == "gold_boss")
			var bolt_chance: float = 0.0
			if can_bolt:
				bolt_chance = float(ranged_cfg.get("counter_bolt_chance_gold_boss", 0.80)) if r_tier == "gold_boss" else (float(ranged_cfg.get("counter_bolt_chance_elite", 0.60)) if r_tier == "elite" else float(ranged_cfg.get("counter_bolt_chance_normal_alerted", 0.35)))
			if can_bolt and rng.randf() < bolt_chance:
				if rng.randf() < float(hero_unit.get("dodge_chance", 0.0)):
					AudioManager.play("step")
					_spawn_cell_popup(player_cell, "閃避!", Color(0.75, 0.96, 1.0), 22)
					status_label.text += " ｜閃避遠距反擊!"
				else:
					var bolt_elem: String = str(e.get("empowered_element", e.get("element", "fire")))
					var b_calc: Dictionary = engine.calculate_damage(e, hero_unit, bolt_elem, bolt_mult, false, bool(hero_unit.get("is_guarding", false)))
					var raw_dmg: int = max(1, int(b_calc.get("final_damage", 1)))
					var cur_shield: int = int(hero_unit.get("shield", 0))
					var absorbed: int = min(cur_shield, raw_dmg)
					hero_unit["shield"] = cur_shield - absorbed
					var hp_dmg: int = raw_dmg - absorbed
					hero_unit["hp"] = max(0, int(hero_unit.get("hp", 0)) - hp_dmg)
					AudioManager.play("hit")
					if DisplayServer.get_name() != "headless" and vfx_layer != null:
						var h_px: Vector2 = canvas.get_global_rect().position + canvas.cell_to_world_pos(Vector2(float(player_cell.x), float(player_cell.y))) - vfx_layer.get_global_rect().position + Vector2(0, -18)
						vfx_layer.spawn_hit_effect(h_px, bolt_elem, false, 0.72)
					_spawn_cell_popup(player_cell, "反擊 -%d" % hp_dmg, Color(1.0, 0.56, 0.32), 21)
					status_label.text += " ｜遭[%s]遠距反擊 -%d" % [DataDB.get_element_display_name(bolt_elem), hp_dmg]
					if int(hero_unit.get("hp", 0)) <= 0:
						is_animating = false
						AudioManager.play("defeat")
						SceneRouter.exit_realm("death")
						return
			else:
				# 追擊步數：警戒中／菁英／小黃王可急行 2 格追擊（停於相鄰 1 格），一般未警戒怪維持 1 格
				var max_steps: int = elite_steps if (r_tier == "elite" or r_tier == "gold_boss") else (alert_steps if is_alerted else 1)
				var from_vec := Vector2(float(e_cell.x), float(e_cell.y))
				var cur_cell: Vector2i = e_cell
				var cur_dist: int = dist
				var moved_any: bool = false
				for _st in range(max_steps):
					if cur_dist <= 1:
						break
					var stepped: bool = false
					for n: Vector2i in IsoGridRef.get_neighbors4(cur_cell):
						if not IsoGridRef.is_in_bounds(n, grid_size):
							continue
						if str(floor_state.get("tiles", {}).get("%d,%d" % [n.x, n.y], "wall")) != "floor":
							continue
						if n == player_cell or _find_alive_enemy_index(n) >= 0:
							continue
						var nd: int = IsoGridRef.manhattan(n, player_cell)
						if nd < cur_dist:
							e["cell"] = [n.x, n.y]
							cur_cell = n
							cur_dist = nd
							stepped = true
							moved_any = true
							break
					if not stepped:
						break
				if moved_any:
					move_anims.append({
						"id": str(e.get("instance_id", "")),
						"from": from_vec,
						"to": Vector2(float(cur_cell.x), float(cur_cell.y))
					})

	# 環境詞綴週期效果（例：灼熱地熱 scorching_ground 每 3 回合場上全員微幅灼傷）
	floor_turn_count += 1
	GameState.record_realm_run_stat("turns_taken", 1)
	var af: Dictionary = floor_state.get("floor_affix", {})
	var tick_every: int = int(af.get("tick_every_turns", 0))
	var tick_dmg: int = int(af.get("tick_damage", 0))
	if tick_every > 0 and tick_dmg > 0 and (floor_turn_count % tick_every) == 0:
		hero_unit["hp"] = max(1, int(hero_unit.get("hp", 1)) - tick_dmg)
		_spawn_cell_popup(player_cell, "地熱 -%d" % tick_dmg, Color(1.0, 0.56, 0.25), 20)
		for e_var2: Variant in floor_state.get("enemies", []):
			var ed2: Dictionary = e_var2
			if bool(ed2.get("alive", true)):
				ed2["hp"] = max(1, int(ed2.get("hp", 1)) - tick_dmg)
		status_label.text += " ｜地熱灼傷 -%d" % tick_dmg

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


func _has_realm_los(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	var tiles_d: Dictionary = floor_state.get("tiles", {})
	return IsoGridRef.has_line_of_sight(from_cell, to_cell, func(c: Vector2i) -> bool:
		return str(tiles_d.get("%d,%d" % [c.x, c.y], "wall")) == "wall"
	)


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


func _find_nearest_enemy_in_range(cell: Vector2i, max_range: int) -> int:
	var safe_range: int = max(1, max_range)
	var enemies: Array = floor_state.get("enemies", [])
	var best_idx: int = -1
	var best_dist: int = 999
	for i in range(enemies.size()):
		var e: Dictionary = enemies[i]
		if not bool(e.get("alive", true)):
			continue
		var ec_arr: Array = e.get("cell", [-1, -1])
		var ec := Vector2i(int(ec_arr[0]), int(ec_arr[1]))
		var d: int = IsoGridRef.manhattan(cell, ec)
		if d > safe_range or d >= best_dist:
			continue
		if d == 1 or _has_realm_los(cell, ec):
			best_dist = d
			best_idx = i
	return best_idx


func _refresh() -> void:
	canvas.player_weapon_range = max(1, int(hero_unit.get("weapon_range", 1)))
	canvas.walkability_checker = func(p: Vector2i) -> bool: return _is_realm_cell_walkable(p)
	canvas.set_state(floor_state, _get_player_cell(), not is_animating)

	var cur_floor: int = int(GameState.realm.get("floor_index", 1))
	var best_floor: int = max(cur_floor, int(GameState.player.get("best_realm_floor", 1)))
	var biome: Dictionary = floor_state.get("biome", {})
	var layout_labels := {"bridges": "斷橋裂谷", "arena": "祭壇競技", "cavern": "有機洞窟", "labyrinth": "迴旋長廊", "cross": "十字深穴", "pillars": "遺跡柱陣"}
	var layout_zh: String = str(layout_labels.get(str(floor_state.get("layout_style", "")), "未知地形"))
	var af: Dictionary = floor_state.get("floor_affix", {})
	var af_title: String = ("｜詞綴：%s" % str(af.get("name_zh", ""))) if not af.is_empty() else ""
	title_label.text = "隨機秘境 %dF — %s・%s%s（最高 %dF）" % [cur_floor, str(biome.get("name_zh", "秘境")), layout_zh, af_title, best_floor]

	var pending: Dictionary = GameState.realm.get("pending_loot", {"materials": {}, "equipment": [], "cards": {}})
	var pending_cards_str: String = DataDB.format_craft_cards(pending.get("cards", {}))
	var snap: Dictionary = GameState.realm.get("env_snapshot", {})
	var alive_count: int = 0
	var alive_elite: int = 0
	var alive_gold: int = 0
	var alive_dual: int = 0
	for e_var: Variant in floor_state.get("enemies", []):
		var ed: Dictionary = e_var
		if bool(ed.get("alive", true)):
			alive_count += 1
			if bool(ed.get("is_dual_element", false)):
				alive_dual += 1
			var rt: String = str(ed.get("rarity_tier", "normal"))
			if rt == "gold_boss":
				alive_gold += 1
			elif rt == "elite":
				alive_elite += 1
	var lv: int = int(GameState.player.get("level", 1))
	var cons: Dictionary = GameState.player.get("consumables", {})
	_update_bar(hp_bar, int(hero_unit.get("hp", 0)), int(hero_unit.get("max_hp", 120)), "HP")
	_update_bar(mp_bar, int(hero_unit.get("mp", 0)), int(hero_unit.get("max_mp", 50)), "MP")
	_update_bar(exp_bar, int(GameState.player.get("exp", 0)), GameState.get_exp_to_next_level(lv), "Lv.%d EXP" % lv)
	if speed_btn != null:
		var spd_now: int = GameState.get_combat_speed()
		speed_btn.text = "⚡ 2× 疾速" if spd_now >= 2 else "⚡ 1× 標準"
		speed_btn.modulate = Color(1.0, 0.88, 0.45) if spd_now >= 2 else Color(1, 1, 1)
	var pending_boons: Array = GameState.realm.get("pending_boon_choices", [])
	if boon_pending_btn != null:
		boon_pending_btn.visible = not pending_boons.is_empty()

	var w_rng_cur: int = max(1, int(hero_unit.get("weapon_range", 1)))
	if dpad != null:
		var has_adj: bool = _find_adjacent_enemy_index(_get_player_cell()) >= 0
		var has_rng: bool = (not has_adj) and w_rng_cur > 1 and _find_nearest_enemy_in_range(_get_player_cell(), w_rng_cur) >= 0
		dpad.set_center_label("⚔" if has_adj else ("◎射" if has_rng else "盾"))

	var active_mod_names: String = RealmMapDeviceRef.format_mod_names(DataDB.realm_rules, GameState.realm.get("map_device_mods", []))
	var ev_left: int = 0
	for ev_v: Variant in floor_state.get("events", []):
		if not bool((ev_v as Dictionary).get("resolved", false)):
			ev_left += 1
	var rb_cnt: int = (GameState.realm.get("run_buffs", {}) as Dictionary).size()
	var rb_note: String = ("｜奇遇增益×%d" % rb_cnt) if rb_cnt > 0 else ""
	var boon_cnt: int = (GameState.realm.get("active_boons", []) as Array).size()
	var boon_note: String = ("｜聖印×%d" % boon_cnt) if boon_cnt > 0 else ""
	var dual_tag: String = ("/雙%d" % alive_dual) if alive_dual > 0 else ""
	var af_line: String = ("詞綴：%s\n" % str(af.get("desc", ""))) if not af.is_empty() else "詞綴：無特殊環境效果\n"
	info_label.text = (
		"護盾：%d｜暴 %.0f%%｜閃 %.0f%%｜射 %d格\n"
		+ "回血 +%d｜物吸 %.0f%%｜元吸 %.0f%%\n"
		+ "%s"
		+ "裝置：%s%s%s\n"
		+ "稀有 +%.0f%%｜怪 %d (★%d/◆%d%s)｜奇遇 %d\n"
		+ "環境：木%d 水%d 火%d 土%d\n"
		+ "藥水：HP %d/%d｜MP %d/%d\n\n"
		+ "【累積臨時背包】\n"
		+ "材料：%s\n"
		+ "新裝：%d 件｜卡：%s\n\n"
		+ "• 傳送門：深潛或 100%% 撤離\n"
		+ "• 主動撤退：70%% 材料＋新裝／卡"
	) % [
		int(hero_unit.get("shield", 0)),
		float(hero_unit.get("total_crit_chance", 0.05)) * 100.0,
		float(hero_unit.get("dodge_chance", 0.0)) * 100.0,
		w_rng_cur,
		int(hero_unit.get("hp_regen_per_turn", 0)),
		float(hero_unit.get("physical_lifesteal", 0.0)) * 100.0,
		float(hero_unit.get("elemental_lifesteal", 0.0)) * 100.0,
		af_line,
		active_mod_names, rb_note, boon_note,
		float(floor_state.get("rarity_bonus", 0.0)) * 100.0,
		alive_count, alive_gold, alive_elite, dual_tag, ev_left,
		int(snap.get("wood", 0)), int(snap.get("water", 0)),
		int(snap.get("fire", 0)), int(snap.get("earth", 0)),
		int(cons.get("hp_potion_small", 0)), int(cons.get("hp_potion_large", 0)),
		int(cons.get("mp_potion_small", 0)), int(cons.get("mp_potion_large", 0)),
		DataDB.format_materials(pending.get("materials", {})),
		(pending.get("equipment", []) as Array).size(),
		pending_cards_str
	]


func _on_transition_blocked(reason: String) -> void:
	AudioManager.play("error")
	status_label.text = "操作被阻擋：%s" % reason
