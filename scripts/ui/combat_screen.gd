extends Control
## 固定主塔專用：獨立回合制戰鬥畫面（共用 CombatEngine，強制無撤退、禁換裝、用道具耗 1 回合）。
const CombatEngineRef = preload("res://scripts/core/combat_engine.gd")
const DropResolverRef = preload("res://scripts/core/drop_resolver.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")
const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")

var engine: CombatEngineRef
var drop_resolver: DropResolverRef
var hero_unit: Dictionary = {}
var enemy_unit: Dictionary = {}
var combat_ctx: Dictionary = {}
var turn_count: int = 1
var battle_over: bool = false
var _pending_result_is_win: bool = false
var _pending_result_notice: String = ""

var root_margin: MarginContainer
var header_label: Label
var hero_card: PanelContainer
var enemy_card: PanelContainer
var hero_img: TextureRect
var enemy_img: TextureRect
var hero_hp_bar: ProgressBar
var hero_mp_bar: ProgressBar
var hero_shield_label: Label
var hero_stats_label: Label
var enemy_hp_bar: ProgressBar
var enemy_shield_label: Label
var enemy_stats_label: Label
var log_label: RichTextLabel
var fx_layer: Control
var skill_buttons: Dictionary = {}
var potion_hp_btn: Button
var potion_mp_btn: Button
var basic_btn: Button
var defend_btn: Button


func _ready() -> void:
	engine = CombatEngineRef.new(
		DataDB.elements_raw,
		DataDB.statuses_by_id,
		DataDB.combat_balance,
		DataDB.skills_by_id,
		DataDB.items_by_id
	)
	drop_resolver = DropResolverRef.new(DataDB.realm_rules)
	combat_ctx = GameState.pending_combat.duplicate(true)
	hero_unit = GameState.build_player_combat_unit()
	enemy_unit = _build_enemy_unit(combat_ctx)
	_build_ui()
	UIThemeHelperRef.apply_safe_margins(root_margin, 48, 28, 48, 28)

	var elem_zh: String = DataDB.get_element_display_name(str(enemy_unit.get("element", "physical")))
	_append_log("[color=#FFD54F]遭遇【%s】（%s屬性）！[/color]主塔戰鬥無法撤退，且戰鬥中禁止切換裝備。" % [
		str(enemy_unit.get("name_zh", "怪物")),
		elem_zh
	])
	var relic_start: Dictionary = engine.apply_battle_start_relics(hero_unit)
	if int(relic_start.get("shield_added", 0)) > 0 or int(relic_start.get("mp_recovered", 0)) > 0:
		var r_parts: PackedStringArray = []
		if int(relic_start.get("shield_added", 0)) > 0:
			r_parts.append("護盾 +%d" % int(relic_start["shield_added"]))
		if int(relic_start.get("mp_recovered", 0)) > 0:
			r_parts.append("MP +%d" % int(relic_start["mp_recovered"]))
		_append_log("[color=#81D4FA]★ 遺物開戰觸發：%s[/color]" % "、".join(r_parts))
	_refresh_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var modal: Node = get_node_or_null("CombatStorageModal")
		if modal != null:
			modal.queue_free()
			return
		if battle_over:
			_confirm_leave_combat()
		else:
			_append_log("[color=#FFAB91]固定主塔戰鬥中無法撤退。[/color]")


func _build_enemy_unit(ctx: Dictionary) -> Dictionary:
	var eid: String = str(ctx.get("enemy_id", "wood_treant"))
	var def: Dictionary = DataDB.get_enemy(eid)
	if def.is_empty():
		def = DataDB.get_enemy("wood_treant")
	var base_stats: Dictionary = def.get("stats", {})
	var mults: Dictionary = ctx.get("stat_multiplier", {})
	var max_hp: int = int(round(float(base_stats.get("max_hp", 60)) * float(mults.get("max_hp", 1.0))))
	var atk: int = int(round(float(base_stats.get("atk", 12)) * float(mults.get("atk", 1.0))))
	var def_val: int = int(round(float(base_stats.get("def", 4)) * float(mults.get("def", 1.0))))
	var name_zh: String = str(ctx.get("name_override", def.get("name_zh", "怪物")))
	return {
		"enemy_id": eid,
		"name_zh": name_zh,
		"element": str(def.get("element", "physical")),
		"hp": max_hp,
		"max_hp": max_hp,
		"atk": atk,
		"def": def_val,
		"speed": int(base_stats.get("speed", 10)),
		"resistances": (def.get("resistances", {}) as Dictionary).duplicate(true),
		"on_hit_status": def.get("on_hit_status", null),
		"statuses": {},
		"cooldowns": {},
		"shield": 0,
		"is_guarding": false,
		"_def": def
	}


func _biome_bg_color(floor_num: int) -> Color:
	var theme_id: String = str(DataDB.get_theme_for_floor(floor_num).get("id", "forest"))
	match theme_id:
		"spring":
			return Color(0.08, 0.13, 0.19, 1.0)
		"magma":
			return Color(0.18, 0.09, 0.08, 1.0)
		"cavern":
			return Color(0.14, 0.12, 0.10, 1.0)
		_:
			return Color(0.09, 0.14, 0.11, 1.0)


func _build_ui() -> void:
	var floor_num: int = int(combat_ctx.get("floor", GameState.tower.get("current_floor", 1)))
	var bg := ColorRect.new()
	bg.color = _biome_bg_color(floor_num)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# 微妙頂部暈光增強景深
	var glow := ColorRect.new()
	glow.color = bg.color.lightened(0.14)
	glow.modulate = Color(1, 1, 1, 0.35)
	glow.set_anchors_preset(Control.PRESET_TOP_WIDE)
	glow.offset_bottom = 260.0
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)

	root_margin = MarginContainer.new()
	root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 48)
	root_margin.add_theme_constant_override("margin_right", 48)
	root_margin.add_theme_constant_override("margin_top", 28)
	root_margin.add_theme_constant_override("margin_bottom", 28)
	add_child(root_margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 18)
	root_margin.add_child(root)

	header_label = Label.new()
	header_label.add_theme_font_size_override("font_size", 32)
	header_label.modulate = Color(0.98, 0.87, 0.52)
	root.add_child(header_label)

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 24)
	root.add_child(middle)

	# ── 勇者卡 ──
	hero_card = PanelContainer.new()
	hero_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.45, 0.72, 0.96, 0.85), 0.84, 18, 14))
	middle.add_child(hero_card)

	var hero_vbox := VBoxContainer.new()
	hero_vbox.add_theme_constant_override("separation", 8)
	hero_card.add_child(hero_vbox)

	var hero_title := Label.new()
	hero_title.text = "勇者（Lv.%d）" % int(GameState.player.get("level", 1))
	hero_title.add_theme_font_size_override("font_size", 24)
	hero_title.modulate = Color(0.84, 0.95, 1.0)
	hero_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hero_vbox.add_child(hero_title)

	var hero_tex: Texture2D = SpriteLibraryRef.get_hero()
	if hero_tex != null:
		hero_img = TextureRect.new()
		hero_img.texture = hero_tex
		hero_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hero_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hero_img.custom_minimum_size = Vector2(0, 230)
		hero_img.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hero_vbox.add_child(hero_img)

	var hp_style: Dictionary = UIThemeHelperRef.make_bar_style(Color(0.18, 0.08, 0.08, 0.9), Color(0.32, 0.82, 0.44, 1.0), 8)
	hero_hp_bar = _make_bar(hp_style, 26)
	hero_vbox.add_child(hero_hp_bar)

	var mp_style: Dictionary = UIThemeHelperRef.make_bar_style(Color(0.08, 0.12, 0.22, 0.9), Color(0.28, 0.64, 0.98, 1.0), 8)
	hero_mp_bar = _make_bar(mp_style, 22)
	hero_vbox.add_child(hero_mp_bar)

	hero_shield_label = Label.new()
	hero_shield_label.add_theme_font_size_override("font_size", 19)
	hero_shield_label.modulate = Color(0.75, 0.92, 1.0)
	hero_vbox.add_child(hero_shield_label)

	hero_stats_label = Label.new()
	hero_stats_label.add_theme_font_size_override("font_size", 19)
	hero_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero_vbox.add_child(hero_stats_label)

	# ── 敵人卡 ──
	var elem_id: String = str(enemy_unit.get("element", "physical"))
	var elem_col := Color(str(DataDB.get_element(elem_id).get("color_hex", "#B0BEC5")))
	enemy_card = PanelContainer.new()
	enemy_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	enemy_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(elem_col.r, elem_col.g, elem_col.b, 0.88), 0.84, 18, 14))
	middle.add_child(enemy_card)

	var enemy_vbox := VBoxContainer.new()
	enemy_vbox.add_theme_constant_override("separation", 8)
	enemy_card.add_child(enemy_vbox)

	var e_def: Dictionary = enemy_unit.get("_def", {})
	var is_boss: bool = bool(e_def.get("is_boss", false))
	var e_title := Label.new()
	e_title.text = "%s%s" % ["★ " if is_boss else "", str(enemy_unit.get("name_zh", "怪物"))]
	e_title.add_theme_font_size_override("font_size", 24)
	e_title.modulate = Color(1.0, 0.90, 0.48) if is_boss else elem_col.lightened(0.28)
	e_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	enemy_vbox.add_child(e_title)

	var e_tex: Texture2D = SpriteLibraryRef.get_enemy(str(e_def.get("sprite_hint", "")))
	if e_tex != null:
		enemy_img = TextureRect.new()
		enemy_img.texture = e_tex
		enemy_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		enemy_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		enemy_img.custom_minimum_size = Vector2(0, 230)
		enemy_img.size_flags_vertical = Control.SIZE_EXPAND_FILL
		enemy_vbox.add_child(enemy_img)

	var e_hp_style: Dictionary = UIThemeHelperRef.make_bar_style(Color(0.18, 0.08, 0.08, 0.9), Color(0.92, 0.34, 0.30, 1.0), 8)
	enemy_hp_bar = _make_bar(e_hp_style, 26)
	enemy_vbox.add_child(enemy_hp_bar)

	enemy_shield_label = Label.new()
	enemy_shield_label.add_theme_font_size_override("font_size", 19)
	enemy_shield_label.modulate = elem_col.lightened(0.25)
	enemy_vbox.add_child(enemy_shield_label)

	enemy_stats_label = Label.new()
	enemy_stats_label.add_theme_font_size_override("font_size", 19)
	enemy_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	enemy_vbox.add_child(enemy_stats_label)

	# ── 戰報紀錄 ──
	var log_card := PanelContainer.new()
	log_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_card.custom_minimum_size = Vector2(520, 0)
	log_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.62, 0.56, 0.42, 0.78), 0.88, 14, 12))
	middle.add_child(log_card)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.add_theme_font_size_override("normal_font_size", 20)
	log_card.add_child(log_label)

	# ── 行動按鈕列 ──
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 12)
	root.add_child(action_row)

	basic_btn = Button.new()
	basic_btn.text = "普通攻擊\n[物理｜+4MP]"
	basic_btn.custom_minimum_size = Vector2(180, 82)
	basic_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	basic_btn.pressed.connect(func() -> void: _player_act({"type": "attack"}))
	action_row.add_child(basic_btn)

	for skill_id_var: Variant in GameState.player.get("unlocked_skills", []):
		var skill_id: String = str(skill_id_var)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(180, 82)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void: _player_act({"type": "skill", "skill_id": skill_id}))
		action_row.add_child(btn)
		skill_buttons[skill_id] = btn

	defend_btn = Button.new()
	defend_btn.text = "防禦\n[減傷｜+8MP]"
	defend_btn.custom_minimum_size = Vector2(160, 82)
	defend_btn.pressed.connect(func() -> void: _player_act({"type": "defend"}))
	action_row.add_child(defend_btn)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	root.add_child(sub_row)

	potion_hp_btn = Button.new()
	potion_hp_btn.custom_minimum_size = Vector2(220, 62)
	potion_hp_btn.icon = SpriteLibraryRef.get_icon("hp")
	potion_hp_btn.expand_icon = true
	potion_hp_btn.pressed.connect(func() -> void: _use_potion("hp_potion_small"))
	sub_row.add_child(potion_hp_btn)

	potion_mp_btn = Button.new()
	potion_mp_btn.custom_minimum_size = Vector2(220, 62)
	potion_mp_btn.icon = SpriteLibraryRef.get_icon("mp")
	potion_mp_btn.expand_icon = true
	potion_mp_btn.pressed.connect(func() -> void: _use_potion("mp_potion_small"))
	sub_row.add_child(potion_mp_btn)

	var storage_btn := Button.new()
	storage_btn.text = "儲物空間（大藥水／裝備）"
	storage_btn.custom_minimum_size = Vector2(260, 62)
	storage_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_open_storage_modal()
	)
	sub_row.add_child(storage_btn)

	var disabled_swap := Button.new()
	disabled_swap.text = "切換裝備（戰鬥中禁用）"
	disabled_swap.disabled = true
	disabled_swap.custom_minimum_size = Vector2(220, 62)
	sub_row.add_child(disabled_swap)

	var disabled_retreat := Button.new()
	disabled_retreat.text = "撤退／回家（主塔禁用）"
	disabled_retreat.disabled = true
	disabled_retreat.custom_minimum_size = Vector2(220, 62)
	sub_row.add_child(disabled_retreat)

	fx_layer = Control.new()
	fx_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	val_lbl.add_theme_font_size_override("font_size", 16)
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


func _get_matchup_info(skill_elem: String, target_elem: String) -> Dictionary:
	var mults: Dictionary = DataDB.elements_raw.get("multipliers", {"strong": 1.35, "weak": 0.75, "same": 0.85, "neutral": 1.0})
	if skill_elem == "physical" or target_elem == "physical":
		return {"tag": "", "mult": float(mults.get("neutral", 1.0)), "color": Color(1, 1, 1)}
	if skill_elem == target_elem:
		return {"tag": "同×%.2f" % float(mults.get("same", 0.85)), "mult": float(mults.get("same", 0.85)), "color": Color(0.84, 0.84, 0.88)}
	var s_def: Dictionary = DataDB.get_element(skill_elem)
	if (s_def.get("beats", []) as Array).has(target_elem):
		return {"tag": "克×%.2f" % float(mults.get("strong", 1.35)), "mult": float(mults.get("strong", 1.35)), "color": Color(0.68, 1.0, 0.62)}
	if (s_def.get("weak_to", []) as Array).has(target_elem):
		return {"tag": "弱×%.2f" % float(mults.get("weak", 0.75)), "mult": float(mults.get("weak", 0.75)), "color": Color(1.0, 0.68, 0.62)}
	return {"tag": "", "mult": 1.0, "color": Color(1, 1, 1)}


func _play_hit_fx(target_img: TextureRect, attacker_img: TextureRect, popup_text: String, popup_col: Color, is_crit: bool = false) -> void:
	if not is_inside_tree():
		return
	if attacker_img != null:
		var dir: float = 1.0 if attacker_img == hero_img else -1.0
		var orig_x: float = attacker_img.position.x
		var lt := create_tween()
		lt.tween_property(attacker_img, "position:x", orig_x + 22.0 * dir, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		lt.tween_property(attacker_img, "position:x", orig_x, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if target_img != null:
		var orig_tx: float = target_img.position.x
		var ht := create_tween()
		ht.tween_property(target_img, "modulate", Color(1.6, 0.45, 0.45), 0.06)
		ht.parallel().tween_property(target_img, "position:x", orig_tx + (14.0 if is_crit else 8.0), 0.05)
		ht.tween_property(target_img, "position:x", orig_tx - (12.0 if is_crit else 6.0), 0.06)
		ht.tween_property(target_img, "position:x", orig_tx, 0.06)
		ht.parallel().tween_property(target_img, "modulate", Color(1, 1, 1), 0.14)
		var pos: Vector2 = target_img.get_global_rect().get_center() - fx_layer.get_global_rect().position + Vector2(0, -40)
		UIThemeHelperRef.spawn_floating_text(fx_layer, pos, popup_text, popup_col, 32 if is_crit else 26, 62.0, 0.90)


func _open_storage_modal() -> void:
	var old_modal: Node = get_node_or_null("CombatStorageModal")
	if old_modal != null:
		old_modal.queue_free()

	var layer := CanvasLayer.new()
	layer.name = "CombatStorageModal"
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
	title.text = "人物儲物空間（戰鬥中禁換裝｜使用藥水耗 1 回合）"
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

	# 1. 藥水與消耗品（支援小／大生命與魔力藥水）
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
		use_btn.disabled = battle_over or cnt <= 0
		use_btn.pressed.connect(func() -> void:
			layer.queue_free()
			_use_potion(potion_id)
		)
		crow.add_child(use_btn)

	# 2. 目前穿戴裝備
	var eq_hdr := Label.new()
	eq_hdr.text = "\n【目前穿戴裝備（戰鬥中鎖定）】"
	eq_hdr.add_theme_font_size_override("font_size", 23)
	body.add_child(eq_hdr)
	var equip: Dictionary = GameState.player.get("equipment", {})
	var slot_labels := {"weapon": "武器", "armor": "防具", "accessory_1": "飾品1", "accessory_2": "飾品2"}
	for sk: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
		var ev: Variant = equip.get(sk, null)
		var elbl := Label.new()
		elbl.add_theme_font_size_override("font_size", 20)
		if typeof(ev) == TYPE_DICTIONARY:
			var ed: Dictionary = ev
			var rid: String = str(ed.get("rarity", "common"))
			elbl.modulate = DataDB.get_rarity_color(rid).lightened(0.15)
			elbl.text = "• %s：[%s] %s（詞綴 %d／符文 %d）" % [
				slot_labels[sk], DataDB.get_rarity_display_name(rid), str(ed.get("name_zh", "")),
				(ed.get("affixes", []) as Array).size(), (ed.get("socketed_runes", []) as Array).size()
			]
		else:
			elbl.text = "• %s：（空）" % slot_labels[sk]
		body.add_child(elbl)

	# 3. 背包已收集裝備
	var inv: Array = GameState.player.get("inventory_equipment", [])
	var inv_hdr := Label.new()
	inv_hdr.text = "\n【背包收集裝備（共 %d 件｜戰鬥中不可更換）】" % inv.size()
	inv_hdr.add_theme_font_size_override("font_size", 23)
	body.add_child(inv_hdr)
	if inv.is_empty():
		var empty_l := Label.new()
		empty_l.text = "目前背包尚未存放額外裝備。"
		empty_l.add_theme_font_size_override("font_size", 19)
		body.add_child(empty_l)
	else:
		for eq_var: Variant in inv:
			var eq: Dictionary = eq_var
			var q_rid: String = str(eq.get("rarity", "common"))
			var ql := Label.new()
			ql.add_theme_font_size_override("font_size", 19)
			ql.modulate = DataDB.get_rarity_color(q_rid).lightened(0.15)
			ql.text = "• [%s] %s（詞綴 %d｜符文 %d）" % [
				DataDB.get_rarity_display_name(q_rid), str(eq.get("name_zh", "")),
				(eq.get("affixes", []) as Array).size(), (eq.get("socketed_runes", []) as Array).size()
			]
			body.add_child(ql)

	# 4. 鑰匙、符文與材料
	var mat_hdr := Label.new()
	mat_hdr.text = "\n【鑰匙・符文・材料】"
	mat_hdr.add_theme_font_size_override("font_size", 23)
	body.add_child(mat_hdr)
	var key_cnt: int = int(GameState.player.get("keys", {}).get("key_gold", 0))
	var mat_lbl := Label.new()
	mat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mat_lbl.add_theme_font_size_override("font_size", 19)
	mat_lbl.text = "金鑰匙 ×%d\n材料：%s\n符文總數：%d" % [
		key_cnt,
		DataDB.format_materials(GameState.player.get("materials", {})),
		_count_total_runes()
	]
	body.add_child(mat_lbl)


func _count_total_runes() -> int:
	var total: int = 0
	var rd: Dictionary = GameState.player.get("runes", {})
	for k: Variant in rd.keys():
		total += int(rd[k])
	return total


func _use_potion(item_id: String) -> void:
	if battle_over:
		return
	if not GameState.spend_consumable(item_id, 1):
		AudioManager.play("error")
		_append_log("[color=#FFAB91]道具不足！[/color]")
		return
	_player_act({"type": "item", "item_id": item_id})


func _player_act(action: Dictionary) -> void:
	if battle_over:
		return
	var res: Dictionary = engine.execute_action(hero_unit, enemy_unit, action, "tower")
	if not bool(res.get("ok", false)):
		AudioManager.play("error")
		_append_log("[color=#FFAB91]無法執行：%s[/color]" % str(res.get("error", "")))
		return

	_play_action_feedback(true, action, res)
	_log_action_result("勇者", action, res, true)

	if int(enemy_unit.get("hp", 0)) <= 0:
		_refresh_ui()
		_handle_victory()
		return
	if int(hero_unit.get("hp", 0)) <= 0:
		_refresh_ui()
		_handle_defeat()
		return

	# 敵人回合
	var e_res: Dictionary = engine.execute_action(enemy_unit, hero_unit, {"type": "attack"}, "tower")
	_play_action_feedback(false, {"type": "attack"}, e_res)
	_log_action_result(str(enemy_unit.get("name_zh", "敵人")), {"type": "attack"}, e_res, false)

	if int(enemy_unit.get("hp", 0)) <= 0:
		_refresh_ui()
		_handle_victory()
		return
	if int(hero_unit.get("hp", 0)) <= 0:
		_refresh_ui()
		_handle_defeat()
		return

	turn_count += 1
	GameState.sync_player_after_combat(hero_unit)
	_refresh_ui()


func _play_action_feedback(is_hero: bool, action: Dictionary, res: Dictionary) -> void:
	if bool(res.get("skipped_by_freeze", false)):
		AudioManager.play("error")
		return
	var atype: String = str(action.get("type", ""))
	if atype == "attack":
		var dmg_info: Dictionary = res.get("damage", {})
		var dmg: int = int(dmg_info.get("final_damage", 0))
		var is_crit: bool = bool(dmg_info.get("is_crit", false))
		AudioManager.play("crit" if is_crit else "hit")
		var label_txt: String = ("暴擊 -%d!" % dmg) if is_crit else ("-%d" % dmg)
		var col: Color = Color(1.0, 0.88, 0.30) if is_crit else (Color(1.0, 0.96, 0.85) if is_hero else Color(1.0, 0.45, 0.42))
		_play_hit_fx(enemy_img if is_hero else hero_img, hero_img if is_hero else enemy_img, label_txt, col, is_crit)
	elif atype == "skill":
		if res.has("shield_added"):
			AudioManager.play("skill")
			var pos: Vector2 = hero_img.get_global_rect().get_center() - fx_layer.get_global_rect().position + Vector2(0, -36) if hero_img != null else Vector2(400, 300)
			UIThemeHelperRef.spawn_floating_text(fx_layer, pos, "護盾 +%d" % int(res["shield_added"]), Color(0.55, 0.88, 1.0), 26)
		else:
			var sd: Dictionary = res.get("damage", {})
			var sdmg: int = int(sd.get("final_damage", 0))
			var s_crit: bool = bool(sd.get("is_crit", false))
			AudioManager.play("crit" if s_crit else "skill")
			var mult: float = float(sd.get("matchup_multiplier", 1.0))
			var txt: String = ("暴擊 -%d!" % sdmg) if s_crit else (("克制 -%d" % sdmg) if mult > 1.05 else ("-%d" % sdmg))
			_play_hit_fx(enemy_img, hero_img, txt, Color(1.0, 0.88, 0.30) if s_crit else Color(0.68, 1.0, 0.62) if mult > 1.05 else Color(1.0, 0.82, 0.48), s_crit)
	elif atype == "defend":
		AudioManager.play("tap")
		if hero_img != null:
			var dpos: Vector2 = hero_img.get_global_rect().get_center() - fx_layer.get_global_rect().position + Vector2(0, -32)
			UIThemeHelperRef.spawn_floating_text(fx_layer, dpos, "防禦 +%dMP" % int(res.get("mp_recovered", 0)), Color(0.75, 0.88, 1.0), 22)
	elif atype == "item":
		AudioManager.play("heal")
		if hero_img != null:
			var hpos: Vector2 = hero_img.get_global_rect().get_center() - fx_layer.get_global_rect().position + Vector2(0, -36)
			var hp_r: int = int(res.get("restored_hp", 0))
			var mp_r: int = int(res.get("restored_mp", 0))
			var htxt: String = ("+%d HP" % hp_r) if hp_r > 0 else ("+%d MP" % mp_r)
			UIThemeHelperRef.spawn_floating_text(fx_layer, hpos, htxt, Color(0.45, 0.98, 0.65) if hp_r > 0 else Color(0.45, 0.80, 1.0), 26)


func _handle_victory() -> void:
	battle_over = true
	GameState.sync_player_after_combat(hero_unit)
	var floor_num: int = int(combat_ctx.get("floor", GameState.tower.get("current_floor", 1)))
	var inst_id: String = str(combat_ctx.get("instance_id", ""))
	if not inst_id.is_empty():
		GameState.mark_tower_flag(floor_num, "defeated_enemies", inst_id)

	var enemy_def: Dictionary = enemy_unit.get("_def", {})
	var base_drops: Dictionary = {}
	for drop_var: Variant in enemy_def.get("neutral_drops", []):
		var d: Dictionary = drop_var
		var amt: int = int(d.get("min", 1))
		var iid: String = str(d.get("item_id", ""))
		if not iid.is_empty():
			GameState.add_material(iid, amt)
			base_drops[iid] = amt

	# 主塔給予對應元素 1 個保底碎片，避免初期卡關
	var elem_map: Dictionary = DataDB.realm_rules.get("reverse_drop", {}).get("element_material_map", {})
	var elem_mat: String = str(elem_map.get(str(enemy_unit.get("element", "")), ""))
	if not elem_mat.is_empty():
		GameState.add_material(elem_mat, 1)
		base_drops[elem_mat] = int(base_drops.get(elem_mat, 0)) + 1

	var exp_gain: int = int(enemy_def.get("base_exp", 15))
	var lv_res: Dictionary = GameState.add_exp(exp_gain)

	var bonus_notes: PackedStringArray = []
	if bool(lv_res.get("leveled_up", false)):
		bonus_notes.append("★ 升級 Lv.%d（HP／MP 全回復！）" % int(lv_res["new_level"]))
	var boss_relic_id: String = str(enemy_def.get("boss_relic_id", ""))
	if not boss_relic_id.is_empty():
		if GameState.unlock_relic(boss_relic_id):
			var r_def: Dictionary = DataDB.get_relic(boss_relic_id)
			bonus_notes.append("遺物【%s】" % str(r_def.get("name_zh", boss_relic_id)))
	var boss_rune_id: String = str(enemy_def.get("boss_rune_id", ""))
	if not boss_rune_id.is_empty():
		GameState.add_rune(boss_rune_id, 1)
		var rn_def: Dictionary = DataDB.get_rune(boss_rune_id)
		bonus_notes.append("符文【%s】×1" % str(rn_def.get("name_zh", boss_rune_id)))
	if str(enemy_def.get("id", "")) == "boss_cavern_monarch":
		var joined_20: Array[Dictionary] = GameState.check_and_unlock_residents(floor_num)
		for rd: Dictionary in joined_20:
			bonus_notes.append("新居民【%s】" % str(rd.get("name_zh", "")))
		bonus_notes.append("★ 恭喜通關固定主塔 20F！")
	elif bool(enemy_def.get("is_boss", false)):
		var joined_b: Array[Dictionary] = GameState.check_and_unlock_residents(floor_num)
		for rd: Dictionary in joined_b:
			bonus_notes.append("新居民【%s】" % str(rd.get("name_zh", "")))

	var extra_text: String = ("｜" + "、".join(bonus_notes)) if not bonus_notes.is_empty() else ""
	_pending_result_is_win = true
	_pending_result_notice = "擊敗【%s】！EXP +%d、戰利品 %s%s" % [
		str(enemy_unit.get("name_zh", "")),
		exp_gain,
		DataDB.format_materials(base_drops),
		extra_text
	]
	_append_log("[color=#FFD54F]勝利！%s[/color]" % _pending_result_notice)
	AudioManager.play("level_up" if bool(lv_res.get("leveled_up", false)) else "victory")
	SaveManager.save_game()
	_show_result_overlay(true, exp_gain, lv_res, base_drops, bonus_notes)


func _handle_defeat() -> void:
	battle_over = true
	_pending_result_is_win = false
	_pending_result_notice = ""
	_append_log("[color=#EF5350]勇者力竭戰敗……將退回當前主題區首層重整旗鼓。[/color]")
	AudioManager.play("defeat")
	_show_result_overlay(false, 0, {}, {}, PackedStringArray())


func _show_result_overlay(is_win: bool, exp_gain: int, lv_res: Dictionary, drops: Dictionary, bonus_notes: PackedStringArray) -> void:
	var old_res: Node = get_node_or_null("CombatResultOverlay")
	if old_res != null:
		old_res.queue_free()

	var layer := CanvasLayer.new()
	layer.name = "CombatResultOverlay"
	layer.layer = 30
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.03, 0.03, 0.06, 0.76)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(700, 340)
	var border_col: Color = Color(0.98, 0.84, 0.42, 0.95) if is_win else Color(0.92, 0.36, 0.34, 0.95)
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(border_col, 0.96, 36, 28))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	card.add_child(vbox)

	var t_lbl := Label.new()
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.add_theme_font_size_override("font_size", 40)
	t_lbl.modulate = Color(1.0, 0.88, 0.40) if is_win else Color(1.0, 0.48, 0.46)
	t_lbl.text = "戰鬥勝利！" if is_win else "勇者戰敗"
	vbox.add_child(t_lbl)

	var body_lbl := Label.new()
	body_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.add_theme_font_size_override("font_size", 22)
	if is_win:
		var lines: PackedStringArray = [
			"擊敗：【%s】" % str(enemy_unit.get("name_zh", "")),
			"獲得經驗值：EXP +%d（目前 Lv.%d｜%d/%d）" % [
				exp_gain,
				int(GameState.player.get("level", 1)),
				int(GameState.player.get("exp", 0)),
				GameState.get_exp_to_next_level()
			],
			"戰利品材料：%s" % DataDB.format_materials(drops)
		]
		if bool(lv_res.get("leveled_up", false)):
			lines.append("✨ 提升 %d 級！HP／MP 已完全回復，並獲得新天賦點！" % int(lv_res.get("levels_gained", 1)))
		for note: String in bonus_notes:
			if not note.begins_with("★ 升級"):
				lines.append("★ " + note)
		body_lbl.text = "\n".join(lines)
	else:
		var floor_num: int = int(combat_ctx.get("floor", GameState.tower.get("current_floor", 1)))
		var respawn_f: int = int(DataDB.get_theme_for_floor(floor_num).get("start_floor", 1))
		body_lbl.text = "在【%s】手中力竭倒下。\n將退回當前主題區首層（%dF）並恢復基礎生命值，\n可隨時切換回家園整裝再戰。" % [
			str(enemy_unit.get("name_zh", "")),
			respawn_f
		]
	vbox.add_child(body_lbl)

	var btn_box := HBoxContainer.new()
	btn_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(btn_box)

	var ok_btn := Button.new()
	ok_btn.text = "返回主塔" if is_win else "退回主題首層"
	ok_btn.custom_minimum_size = Vector2(280, 66)
	ok_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_confirm_leave_combat()
	)
	btn_box.add_child(ok_btn)


func _confirm_leave_combat() -> void:
	if _pending_result_is_win:
		SceneRouter.finish_tower_combat(true, _pending_result_notice)
	else:
		SceneRouter.finish_tower_combat(false)


func _log_action_result(actor_name: String, action: Dictionary, res: Dictionary, is_hero: bool) -> void:
	if bool(res.get("skipped_by_freeze", false)):
		_append_log("[color=#81D4FA]%s 處於【冰凍】跳過本回合！[/color]" % actor_name)
		return
	var atype: String = str(action.get("type", ""))
	match atype:
		"attack":
			var dmg_info: Dictionary = res.get("damage", {})
			var hit_info: Dictionary = res.get("hit", {})
			var col_hex: String = "#FFE082" if bool(dmg_info.get("is_crit", false)) else ("#ECEFF1" if is_hero else "#FF8A80")
			var crit_txt: String = "【暴擊】" if bool(dmg_info.get("is_crit", false)) else ""
			_append_log("[color=%s]%s 普攻%s造成 %d 傷（護盾吸收 %d）[/color]" % [
				col_hex, actor_name, crit_txt, int(dmg_info.get("final_damage", 0)), int(hit_info.get("absorbed", 0))
			])
		"skill":
			var sk: Dictionary = DataDB.get_skill(str(action.get("skill_id", "")))
			if res.has("shield_added"):
				_append_log("[color=#80DEEA]%s 施放【%s】，獲得護盾 +%d[/color]" % [actor_name, str(sk.get("name_zh", "")), int(res["shield_added"])])
			else:
				var sd: Dictionary = res.get("damage", {})
				var mult: float = float(sd.get("matchup_multiplier", 1.0))
				var s_hex: String = "#FFD54F" if bool(sd.get("is_crit", false)) else ("#A5D6A7" if mult > 1.05 else "#FFCC80")
				_append_log("[color=%s]%s 施放【%s】造成 %d 傷（克制 ×%.2f）[/color]" % [
					s_hex, actor_name, str(sk.get("name_zh", "")), int(sd.get("final_damage", 0)), mult
				])
		"defend":
			_append_log("[color=#B0BEC5]%s 進入防禦架勢（本回合減傷、MP +%d）[/color]" % [actor_name, int(res.get("mp_recovered", 0))])
		"item":
			_append_log("[color=#80CBC4]%s 使用道具（消耗 1 回合）HP +%d / MP +%d[/color]" % [
				actor_name, int(res.get("restored_hp", 0)), int(res.get("restored_mp", 0))
			])

	if res.has("status_applied"):
		var st_res: Dictionary = res["status_applied"]
		var st_def: Dictionary = DataDB.get_status(str(st_res.get("status_id", "")))
		_append_log("[color=#CE93D8]  → 附加狀態：【%s】[/color]" % str(st_def.get("name_zh", st_res.get("status_id", ""))))
	var end_tick: Dictionary = res.get("end_tick", {})
	if int(end_tick.get("total_dot_damage", 0)) > 0:
		_append_log("[color=#FFAB91]  → %s 受到異常持續傷害 %d[/color]" % [actor_name, int(end_tick["total_dot_damage"])])


func _append_log(line: String) -> void:
	log_label.append_text(line + "\n")


func _format_statuses(unit: Dictionary) -> String:
	var st_dict: Dictionary = unit.get("statuses", {})
	if st_dict.is_empty():
		return "無"
	var parts: PackedStringArray = []
	for sid: String in st_dict.keys():
		var info: Dictionary = st_dict[sid]
		var def: Dictionary = DataDB.get_status(sid)
		parts.append("%s×%d(%dT)" % [str(def.get("name_zh", sid)), int(info.get("stacks", 1)), int(info.get("duration", 1))])
	return "、".join(parts)


func _refresh_ui() -> void:
	var floor_num: int = int(combat_ctx.get("floor", GameState.tower.get("current_floor", 1)))
	var theme_name: String = str(DataDB.get_theme_for_floor(floor_num).get("name_zh", ""))
	header_label.text = "固定主塔 %dF（%s）— 第 %d 回合｜無撤退・禁換裝" % [floor_num, theme_name, turn_count]

	_update_bar(hero_hp_bar, int(hero_unit["hp"]), int(hero_unit["max_hp"]), "HP")
	_update_bar(hero_mp_bar, int(hero_unit["mp"]), int(hero_unit["max_mp"]), "MP")
	hero_shield_label.text = "護盾：%d" % int(hero_unit.get("shield", 0))
	hero_stats_label.text = "攻 %d｜防 %d｜速 %d\n狀態：%s" % [
		int(hero_unit["atk"]), int(hero_unit["def"]), int(hero_unit["speed"]),
		_format_statuses(hero_unit)
	]

	var elem_id: String = str(enemy_unit.get("element", "physical"))
	var elem_def: Dictionary = DataDB.get_element(elem_id)
	var weak_names: PackedStringArray = []
	for w: Variant in elem_def.get("weak_to", []):
		weak_names.append(DataDB.get_element_display_name(str(w)))
	_update_bar(enemy_hp_bar, int(enemy_unit["hp"]), int(enemy_unit["max_hp"]), "HP")
	enemy_shield_label.text = "屬性：%s（弱點：%s）｜護盾 %d" % [
		DataDB.get_element_display_name(elem_id),
		"/".join(weak_names) if not weak_names.is_empty() else "無",
		int(enemy_unit.get("shield", 0))
	]
	enemy_stats_label.text = "攻 %d｜防 %d｜速 %d\n狀態：%s" % [
		int(enemy_unit["atk"]), int(enemy_unit["def"]), int(enemy_unit["speed"]),
		_format_statuses(enemy_unit)
	]

	var cds: Dictionary = hero_unit.get("cooldowns", {})
	for skill_id: String in skill_buttons.keys():
		var sk: Dictionary = DataDB.get_skill(skill_id)
		var btn: Button = skill_buttons[skill_id]
		var cd_left: int = int(cds.get(skill_id, 0))
		var mp_cost: int = int(sk.get("mp_cost", 0))
		var sk_elem: String = str(sk.get("element", "physical"))
		var el_name: String = DataDB.get_element_display_name(sk_elem)
		var is_self: bool = str(sk.get("target", "enemy")) == "self"
		var matchup: Dictionary = {"tag": "", "color": Color(1, 1, 1)} if is_self else _get_matchup_info(sk_elem, elem_id)
		var tag_str: String = (" " + str(matchup["tag"])) if not str(matchup["tag"]).is_empty() else ""
		if cd_left > 0:
			btn.text = "%s\n[%s｜CD:%d]" % [str(sk.get("name_zh", "")), el_name, cd_left]
			btn.disabled = true
			btn.modulate = Color(0.76, 0.76, 0.80)
		else:
			btn.text = "%s\n[%s｜MP:%d]%s" % [str(sk.get("name_zh", "")), el_name, mp_cost, tag_str]
			btn.disabled = battle_over or int(hero_unit["mp"]) < mp_cost
			btn.modulate = matchup["color"] if not btn.disabled else Color(0.76, 0.76, 0.80)

	var cons: Dictionary = GameState.player.get("consumables", {})
	var hp_cnt: int = int(cons.get("hp_potion_small", 0))
	var mp_cnt: int = int(cons.get("mp_potion_small", 0))
	var hp_l_cnt: int = int(cons.get("hp_potion_large", 0))
	var mp_l_cnt: int = int(cons.get("mp_potion_large", 0))
	potion_hp_btn.text = "生命藥水(%d)%s" % [hp_cnt, (" 大×%d" % hp_l_cnt) if hp_l_cnt > 0 else ""]
	potion_hp_btn.disabled = battle_over or hp_cnt <= 0
	potion_mp_btn.text = "魔力藥水(%d)%s" % [mp_cnt, (" 大×%d" % mp_l_cnt) if mp_l_cnt > 0 else ""]
	potion_mp_btn.disabled = battle_over or mp_cnt <= 0
	basic_btn.disabled = battle_over
	defend_btn.disabled = battle_over
