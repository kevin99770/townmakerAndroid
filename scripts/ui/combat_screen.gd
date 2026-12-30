extends Control
## 固定主塔專用：獨立回合制戰鬥畫面（共用 CombatEngine，強制無撤退、禁換裝、用道具耗 1 回合、屬性打擊特效與死亡演出）。
const CombatEngineRef = preload("res://scripts/core/combat_engine.gd")
const DropResolverRef = preload("res://scripts/core/drop_resolver.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")
const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")
const CombatVFXRef = preload("res://scripts/ui/combat_vfx.gd")
const EnemyScalerRef = preload("res://scripts/core/enemy_scaler.gd")
const EquipmentGridUIRef = preload("res://scripts/ui/equipment_grid_ui.gd")
const TouchScrollContainerRef = preload("res://scripts/ui/touch_scroll_container.gd")
const CraftCardSystemRef = preload("res://scripts/core/craft_card_system.gd")
const LootGeneratorRef = preload("res://scripts/core/loot_generator.gd")

var engine: CombatEngineRef
var drop_resolver: DropResolverRef
var hero_unit: Dictionary = {}
var enemy_unit: Dictionary = {}
var combat_ctx: Dictionary = {}
var turn_count: int = 1
var battle_over: bool = false
var is_animating_turn: bool = false
var last_player_action: Dictionary = {"type": "attack"}
var _pending_result_is_win: bool = false
var _pending_result_notice: String = ""

var root_margin: MarginContainer
var header_label: Label
var hero_card: PanelContainer
var enemy_card: PanelContainer
var enemy_title_label: Label
var hero_img: TextureRect
var enemy_img: TextureRect
var hero_hp_bar: ProgressBar
var hero_mp_bar: ProgressBar
var hero_shield_label: Label
var hero_stats_label: Label
var enemy_hp_bar: ProgressBar
var enemy_shield_label: Label
var enemy_intent_label: Label
var enemy_stats_label: Label
var log_label: RichTextLabel
var fx_layer: Control
var vfx_layer: CombatVFXRef
var skill_buttons: Dictionary = {}
var repeat_btn: Button
var potion_hp_btn: Button
var potion_mp_btn: Button
var basic_btn: Button
var defend_btn: Button
var speed_btn: Button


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
	var af_str: String = EnemyScalerRef.format_enemy_affixes(enemy_unit)
	_append_log("[color=#FFD54F]遭遇【%s】（%s屬性）！[/color]主塔戰鬥無法撤退，且戰鬥中禁止切換裝備。" % [
		str(enemy_unit.get("name_zh", "怪物")),
		elem_zh
	])
	if af_str != "無":
		_append_log("[color=#FFAB91]★ 樓層強化詞綴：%s（暴率 %.1f%%）[/color]" % [af_str, float(enemy_unit.get("total_crit_chance", 0.05)) * 100.0])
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
		for mname: String in ["TacticalGuideModal", "CombatStorageModal"]:
			var modal: Node = get_node_or_null(mname)
			if modal != null:
				modal.queue_free()
				return
		if battle_over and get_node_or_null("CombatResultOverlay") != null:
			_confirm_leave_combat()
		else:
			_append_log("[color=#FFAB91]固定主塔戰鬥中無法撤退。[/color]")


func _build_enemy_unit(ctx: Dictionary) -> Dictionary:
	var floor_num: int = int(ctx.get("floor", GameState.tower.get("current_floor", 1)))
	return GameState.build_tower_enemy_unit(ctx, floor_num)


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

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 12)
	root.add_child(hdr_row)

	header_label = Label.new()
	header_label.add_theme_font_size_override("font_size", 30)
	header_label.modulate = Color(0.98, 0.87, 0.52)
	header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(header_label)

	var guide_btn := Button.new()
	guide_btn.text = "ℹ 戰術手冊"
	guide_btn.custom_minimum_size = Vector2(138, 48)
	guide_btn.modulate = Color(0.82, 0.94, 1.0)
	guide_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		var guide_scr = preload("res://scripts/ui/tactical_guide_modal.gd")
		guide_scr.open(self, hero_unit, enemy_unit, "tower")
	)
	hdr_row.add_child(guide_btn)

	speed_btn = Button.new()
	speed_btn.custom_minimum_size = Vector2(150, 48)
	speed_btn.pressed.connect(func() -> void:
		var nxt: int = GameState.toggle_combat_speed()
		AudioManager.play("tap")
		SaveManager.save_game()
		_append_log("[color=#FFE082]⚡ 戰鬥演出倍速已切換為 %d×[/color]" % nxt)
		_refresh_ui()
	)
	hdr_row.add_child(speed_btn)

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
	enemy_title_label = Label.new()
	enemy_title_label.text = "%s%s" % ["★ " if is_boss else "", str(enemy_unit.get("name_zh", "怪物"))]
	enemy_title_label.add_theme_font_size_override("font_size", 24)
	enemy_title_label.modulate = Color(1.0, 0.90, 0.48) if is_boss else elem_col.lightened(0.28)
	enemy_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	enemy_vbox.add_child(enemy_title_label)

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

	var intent_pill := PanelContainer.new()
	intent_pill.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.95, 0.70, 0.36, 0.72), 0.78, 10, 6))
	enemy_vbox.add_child(intent_pill)

	enemy_intent_label = Label.new()
	enemy_intent_label.add_theme_font_size_override("font_size", 17)
	enemy_intent_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	enemy_intent_label.modulate = Color(1.0, 0.88, 0.56)
	intent_pill.add_child(enemy_intent_label)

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

	# ── 行動按鈕列（含已配置技能＋裝備自帶專屬技能） ──
	var action_scroll: ScrollContainer = TouchScrollContainerRef.new()
	action_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	root.add_child(action_scroll)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	action_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_scroll.add_child(action_row)

	basic_btn = Button.new()
	basic_btn.text = "普通攻擊\n[物理｜+4MP]"
	basic_btn.custom_minimum_size = Vector2(168, 82)
	basic_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	basic_btn.pressed.connect(func() -> void: _player_act({"type": "attack"}))
	action_row.add_child(basic_btn)

	for skill_id: String in GameState.get_combat_skill_bar():
		var sid: String = skill_id
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(174, 82)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void: _player_act({"type": "skill", "skill_id": sid}))
		action_row.add_child(btn)
		skill_buttons[sid] = btn

	defend_btn = Button.new()
	defend_btn.text = "防禦\n[減傷｜+8MP]"
	defend_btn.custom_minimum_size = Vector2(148, 82)
	defend_btn.pressed.connect(func() -> void: _player_act({"type": "defend"}))
	action_row.add_child(defend_btn)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 10)
	root.add_child(sub_row)

	repeat_btn = Button.new()
	repeat_btn.text = "↻ 重複：普攻"
	repeat_btn.custom_minimum_size = Vector2(215, 62)
	repeat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	repeat_btn.modulate = Color(0.84, 0.96, 1.0)
	repeat_btn.pressed.connect(_repeat_last_action)
	sub_row.add_child(repeat_btn)

	potion_hp_btn = Button.new()
	potion_hp_btn.custom_minimum_size = Vector2(190, 62)
	potion_hp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	potion_hp_btn.icon = SpriteLibraryRef.get_icon("hp")
	potion_hp_btn.expand_icon = true
	potion_hp_btn.pressed.connect(func() -> void: _use_potion("hp_potion_small"))
	sub_row.add_child(potion_hp_btn)

	potion_mp_btn = Button.new()
	potion_mp_btn.custom_minimum_size = Vector2(190, 62)
	potion_mp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	potion_mp_btn.icon = SpriteLibraryRef.get_icon("mp")
	potion_mp_btn.expand_icon = true
	potion_mp_btn.pressed.connect(func() -> void: _use_potion("mp_potion_small"))
	sub_row.add_child(potion_mp_btn)

	var storage_btn := Button.new()
	storage_btn.text = "儲物空間（大藥水／裝備）"
	storage_btn.custom_minimum_size = Vector2(235, 62)
	storage_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	storage_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_open_storage_modal()
	)
	sub_row.add_child(storage_btn)

	var disabled_swap := Button.new()
	disabled_swap.text = "切換裝備（禁用）"
	disabled_swap.disabled = true
	disabled_swap.custom_minimum_size = Vector2(168, 62)
	sub_row.add_child(disabled_swap)

	var disabled_retreat := Button.new()
	disabled_retreat.text = "撤退回家（禁用）"
	disabled_retreat.disabled = true
	disabled_retreat.custom_minimum_size = Vector2(168, 62)
	sub_row.add_child(disabled_retreat)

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


func _card_fx_center(img: TextureRect, fallback: Vector2) -> Vector2:
	if img != null and img.is_inside_tree():
		return img.get_global_rect().get_center() - fx_layer.get_global_rect().position
	return fallback


func _shake_screen(strength: float = 10.0, duration: float = 0.22) -> void:
	if DisplayServer.get_name() == "headless" or root_margin == null or not is_inside_tree():
		return
	var tw := create_tween()
	var steps: int = 5
	var step_d: float = duration / float(steps)
	for i in range(steps):
		var decay: float = 1.0 - float(i) / float(steps)
		var ox: float = (strength if (i % 2 == 0) else -strength) * decay
		var oy: float = (strength * 0.4 if (i % 3 == 0) else -strength * 0.3) * decay
		tw.tween_property(root_margin, "position", Vector2(ox, oy), step_d)
	tw.tween_property(root_margin, "position", Vector2.ZERO, 0.04)


func _play_hit_fx(target_img: TextureRect, attacker_img: TextureRect, elem_id: String, popup_text: String, popup_col: Color, is_crit: bool = false) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	if attacker_img != null:
		var dir: float = 1.0 if attacker_img == hero_img else -1.0
		var orig_x: float = attacker_img.position.x
		var lt := create_tween()
		lt.tween_property(attacker_img, "position:x", orig_x + 32.0 * dir, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		lt.tween_property(attacker_img, "position:x", orig_x, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if target_img != null:
		var fx_pos: Vector2 = _card_fx_center(target_img, Vector2(640, 320))
		if vfx_layer != null:
			vfx_layer.spawn_hit_effect(fx_pos, elem_id, is_crit, 1.18 if is_crit else 1.0)
		var orig_tx: float = target_img.position.x
		var ht := create_tween()
		# 先亮白閃打擊幀（Hit Flash）再轉紅震動
		ht.tween_property(target_img, "modulate", Color(2.4, 2.3, 2.0), 0.05)
		ht.parallel().tween_property(target_img, "position:x", orig_tx + (18.0 if is_crit else 11.0), 0.05)
		ht.tween_property(target_img, "modulate", Color(1.75, 0.40, 0.36), 0.06)
		ht.parallel().tween_property(target_img, "position:x", orig_tx - (15.0 if is_crit else 9.0), 0.06)
		ht.tween_property(target_img, "position:x", orig_tx + 5.0, 0.05)
		ht.tween_property(target_img, "position:x", orig_tx, 0.06)
		ht.parallel().tween_property(target_img, "modulate", Color(1, 1, 1), 0.16)
		UIThemeHelperRef.spawn_floating_text(fx_layer, fx_pos + Vector2(0, -48), popup_text, popup_col, 34 if is_crit else 27, 68.0, 0.96)
	_shake_screen(14.0 if is_crit else 7.5, 0.24 if is_crit else 0.16)


func _play_defeat_animation(target_img: TextureRect) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless" or target_img == null:
		return
	var fx_pos: Vector2 = _card_fx_center(target_img, Vector2(640, 320))
	var elem_id: String = str(enemy_unit.get("element", "physical")) if target_img == enemy_img else "fire"
	if vfx_layer != null:
		vfx_layer.spawn_hit_effect(fx_pos, elem_id, true, 1.38)
	var orig_pos: Vector2 = target_img.position
	target_img.pivot_offset = target_img.size * 0.5
	var dt := create_tween()
	for i in range(4):
		var side: float = 16.0 if (i % 2 == 0) else -16.0
		dt.tween_property(target_img, "modulate", Color(2.5, 2.5, 2.2), 0.06)
		dt.parallel().tween_property(target_img, "position:x", orig_pos.x + side, 0.06)
		dt.tween_property(target_img, "modulate", Color(1.5, 0.35, 0.30), 0.06)
		dt.parallel().tween_property(target_img, "position:x", orig_pos.x - side * 0.7, 0.06)
	dt.tween_property(target_img, "position:y", orig_pos.y + 42.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	dt.parallel().tween_property(target_img, "scale", Vector2(0.84, 0.84), 0.30)
	dt.parallel().tween_property(target_img, "modulate:a", 0.0, 0.30)
	await dt.finished


func _open_storage_modal() -> void:
	var old_modal: Node = get_node_or_null("CombatStorageModal")
	if old_modal != null:
		old_modal.queue_free()

	var layer := CanvasLayer.new()
	layer.name = "CombatStorageModal"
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
	title.text = "人物儲物空間（點擊方格檢視數值｜戰鬥中禁換裝）"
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

	# 頂部藥水快捷列（使用消耗 1 回合）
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
		pbtn.disabled = battle_over or is_animating_turn or cnt <= 0
		pbtn.pressed.connect(func() -> void:
			layer.queue_free()
			_use_potion(potion_id)
		)
		p_bar.add_child(pbtn)

	# 雙欄主內容（左：穿戴 4 格＋篩選＋5 欄背包格；右：點擊後顯示詳情卡）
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

	var st_state := {"source": "equipped", "slot": "weapon", "inv_idx": -1, "filter": "all"}
	var render_ref := {"fn": Callable()}
	render_ref["fn"] = func() -> void:
		for ch: Node in left_box.get_children():
			ch.queue_free()
		var equip: Dictionary = GameState.player.get("equipment", {})
		var inv: Array = GameState.player.get("inventory_equipment", [])
		var slot_labels := {"weapon": "武器", "armor": "防具", "accessory_1": "飾品1", "accessory_2": "飾品2"}

		var eq_hdr := Label.new()
		eq_hdr.text = "【目前穿戴（戰鬥中鎖定）】"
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

		if str(st_state["source"]) == "inventory" and int(st_state["inv_idx"]) >= 0 and int(st_state["inv_idx"]) < inv.size():
			EquipmentGridUIRef.populate_readonly_detail(detail_box, inv[int(st_state["inv_idx"])], "背包中", "※ 戰鬥中不可更換裝備（返家園鐵匠鋪可穿戴／分解／洗鍊）", true)
		else:
			var sk_sel: String = str(st_state["slot"])
			EquipmentGridUIRef.populate_readonly_detail(detail_box, equip.get(sk_sel, null), "穿戴於：" + str(slot_labels.get(sk_sel, "")), "※ 戰鬥中已鎖定穿戴裝備", false)

	(render_ref["fn"] as Callable).call()
	layer.tree_exited.connect(func() -> void:
		render_ref["fn"] = Callable()
		render_ref.clear()
	)

	var mat_hdr := Label.new()
	mat_hdr.text = "【鑰匙・符文・材料】"
	mat_hdr.add_theme_font_size_override("font_size", 19)
	mat_hdr.modulate = Color(0.92, 0.88, 0.72)
	left_box.add_child(mat_hdr)
	var key_cnt: int = int(GameState.player.get("keys", {}).get("key_gold", 0))
	var mat_lbl := Label.new()
	mat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mat_lbl.add_theme_font_size_override("font_size", 16)
	mat_lbl.text = "金鑰匙 ×%d｜符文總數：%d\n材料：%s" % [
		key_cnt,
		_count_total_runes(),
		DataDB.format_materials(GameState.player.get("materials", {}))
	]
	left_box.add_child(mat_lbl)


func _count_total_runes() -> int:
	var total: int = 0
	var rd: Dictionary = GameState.player.get("runes", {})
	for k: Variant in rd.keys():
		total += int(rd[k])
	return total


func _use_potion(item_id: String) -> void:
	if battle_over or is_animating_turn:
		return
	if not GameState.spend_consumable(item_id, 1):
		AudioManager.play("error")
		_append_log("[color=#FFAB91]道具不足！[/color]")
		return
	_player_act({"type": "item", "item_id": item_id})


func _repeat_last_action() -> void:
	if battle_over or is_animating_turn:
		return
	var act: Dictionary = last_player_action.duplicate(true)
	if str(act.get("type", "attack")) == "skill":
		var sid: String = str(act.get("skill_id", ""))
		var sk: Dictionary = DataDB.get_skill(sid)
		var cds: Dictionary = hero_unit.get("cooldowns", {})
		var eff_mp: int = CombatEngineRef.get_actor_skill_mp_cost(sk, hero_unit, DataDB.combat_balance)
		if sk.is_empty() or int(cds.get(sid, 0)) > 0 or int(hero_unit.get("mp", 0)) < eff_mp:
			_append_log("[color=#B0BEC5]↻ 上次技能暫不可用（冷卻中或魔力不足），自動改用普通攻擊！[/color]")
			act = {"type": "attack"}
	_player_act(act)


func _trigger_boss_phase2_if_ready() -> bool:
	var p2: Dictionary = engine.check_and_trigger_boss_phase2(enemy_unit, hero_unit)
	if not bool(p2.get("triggered", false)):
		return false
	AudioManager.play("crit")
	var title_zh: String = str(p2.get("title_zh", "第二階段"))
	var desc_zh: String = str(p2.get("desc_zh", ""))
	if enemy_title_label != null:
		enemy_title_label.text = "★ [二階] %s" % str(enemy_unit.get("name_zh", "頭目"))
		enemy_title_label.modulate = Color(1.0, 0.42, 0.36)
	if bool(p2.get("element_shifted", false)) and enemy_card != null:
		var new_el: String = str(p2.get("element_after", "fire"))
		var new_col := Color(str(DataDB.get_element(new_el).get("color_hex", "#FF7043")))
		enemy_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(new_col.r, new_col.g, new_col.b, 0.96), 0.86, 18, 14))
		enemy_shield_label.modulate = new_col.lightened(0.28)
	_append_log("[color=#FF5252]═══ ★ 頭目狂暴二階：【%s】！ ═══[/color]" % title_zh)
	if not desc_zh.is_empty():
		_append_log("[color=#FFAB91]  → %s[/color]" % desc_zh)
	if int(p2.get("barrier_restored", 0)) > 0:
		_append_log("[color=#80DEEA]  → 🛡 重鑄【%s】元素護盾 %d 格！[/color]" % [DataDB.get_element_display_name(str(enemy_unit.get("barrier_element", "fire"))), int(p2["barrier_restored"])])
	if DisplayServer.get_name() != "headless" and enemy_img != null:
		var e_pos: Vector2 = _card_fx_center(enemy_img, Vector2(640, 300))
		if vfx_layer != null:
			vfx_layer.spawn_hit_effect(e_pos, str(p2.get("vfx_element", "fire")), true, 1.48)
		UIThemeHelperRef.spawn_floating_text(fx_layer, e_pos + Vector2(0, -68), "★二階狂暴：%s!" % title_zh, Color(1.0, 0.44, 0.32), 34, 72.0, 1.25)
		if int(p2.get("shield_added", 0)) > 0:
			UIThemeHelperRef.spawn_floating_text(fx_layer, e_pos + Vector2(36, -16), "護盾 +%d" % int(p2["shield_added"]), Color(0.55, 0.88, 1.0), 25, 52.0, 1.0)
		if int(p2.get("healed_hp", 0)) > 0:
			UIThemeHelperRef.spawn_floating_text(fx_layer, e_pos + Vector2(-46, -16), "+%d HP" % int(p2["healed_hp"]), Color(0.45, 0.98, 0.65), 25, 52.0, 1.0)
		_shake_screen(15.0, 0.34)
	_refresh_ui()
	return true


func _player_act(action: Dictionary) -> void:
	if battle_over or is_animating_turn:
		return
	var res: Dictionary = engine.execute_action(hero_unit, enemy_unit, action, "tower")
	if not bool(res.get("ok", false)):
		AudioManager.play("error")
		_append_log("[color=#FFAB91]無法執行：%s[/color]" % str(res.get("error", "")))
		return

	if str(action.get("type", "")) in ["attack", "skill", "defend"]:
		last_player_action = action.duplicate(true)

	is_animating_turn = true
	_refresh_ui()

	if str(action.get("type", "")) == "defend":
		GameState.record_bounty_event("tactical_guard", 1)
	_record_tactical_events(res)
	_play_action_feedback(true, action, res)
	_log_action_result("勇者", action, res, true)
	_refresh_ui()

	var spd_scale: float = GameState.get_combat_speed_scale()
	var is_crit_hit: bool = bool(res.get("damage", {}).get("is_crit", false))
	var wait_hero_fx: float = (0.48 if is_crit_hit else 0.36) * spd_scale
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(wait_hero_fx).timeout
		if not is_inside_tree():
			return

	if int(enemy_unit.get("hp", 0)) <= 0:
		battle_over = true
		_refresh_ui()
		if DisplayServer.get_name() != "headless":
			await _play_defeat_animation(enemy_img)
			if not is_inside_tree():
				return
			await get_tree().create_timer(0.18 * spd_scale).timeout
			if not is_inside_tree():
				return
		is_animating_turn = false
		_handle_victory()
		return
	if int(hero_unit.get("hp", 0)) <= 0:
		battle_over = true
		_refresh_ui()
		if DisplayServer.get_name() != "headless":
			await _play_defeat_animation(hero_img)
			if not is_inside_tree():
				return
		is_animating_turn = false
		_handle_defeat()
		return

	# 頭目半血第二階段觸發檢查（於敵人反擊前先覺醒）
	if _trigger_boss_phase2_if_ready():
		if DisplayServer.get_name() != "headless":
			await get_tree().create_timer(0.55 * spd_scale).timeout
			if not is_inside_tree():
				return

	# 短暫喘息後進入怪物行動回合（統一走 decide_enemy_action 支援蓄力／暈眩／冰凍）
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(0.24 * spd_scale).timeout
		if not is_inside_tree():
			return

	var e_act: Dictionary = engine.decide_enemy_action(enemy_unit, "tower")
	var e_res: Dictionary = engine.execute_action(enemy_unit, hero_unit, e_act, "tower")
	if e_res.has("perfect_guard_counter"):
		GameState.record_stat("charges_interrupted", 1)
	_play_action_feedback(false, e_act, e_res)
	_log_action_result(str(enemy_unit.get("name_zh", "敵人")), e_act, e_res, false)
	_refresh_ui()

	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(0.36 * spd_scale).timeout
		if not is_inside_tree():
			return

	if int(enemy_unit.get("hp", 0)) <= 0:
		battle_over = true
		_refresh_ui()
		if DisplayServer.get_name() != "headless":
			await _play_defeat_animation(enemy_img)
			if not is_inside_tree():
				return
		is_animating_turn = false
		_handle_victory()
		return
	if int(hero_unit.get("hp", 0)) <= 0:
		battle_over = true
		_refresh_ui()
		if DisplayServer.get_name() != "headless":
			await _play_defeat_animation(hero_img)
			if not is_inside_tree():
				return
		is_animating_turn = false
		_handle_defeat()
		return

	# 若敵方受燃燒／劇毒持續傷掉至半血以下，也於回合末觸發頭目二階
	if _trigger_boss_phase2_if_ready():
		if DisplayServer.get_name() != "headless":
			await get_tree().create_timer(0.45 * spd_scale).timeout
			if not is_inside_tree():
				return

	turn_count += 1
	is_animating_turn = false
	GameState.sync_player_after_combat(hero_unit)
	_refresh_ui()


func _record_tactical_events(res: Dictionary) -> void:
	if res.has("elemental_reaction"):
		GameState.record_stat("reactions_triggered", 1)
		var rxn: Dictionary = res["elemental_reaction"]
		if str(rxn.get("id", "")) == "crystallize":
			GameState.record_bounty_event("tactical_guard", 1)
	if res.has("barrier_break") and bool((res["barrier_break"] as Dictionary).get("broken", false)):
		GameState.record_stat("barriers_broken", 1)
	if res.has("charge_interrupted") and bool((res["charge_interrupted"] as Dictionary).get("interrupted", false)):
		GameState.record_stat("charges_interrupted", 1)


func _play_action_feedback(is_hero: bool, action: Dictionary, res: Dictionary) -> void:
	if bool(res.get("skipped_by_stun", false)):
		AudioManager.play("shield_break")
		var stun_target: TextureRect = hero_img if is_hero else enemy_img
		if DisplayServer.get_name() != "headless" and stun_target != null:
			var spos: Vector2 = _card_fx_center(stun_target, Vector2(500, 300))
			if vfx_layer != null:
				vfx_layer.spawn_hit_effect(spos, "shield_break", false, 0.95)
			UIThemeHelperRef.spawn_floating_text(fx_layer, spos + Vector2(0, -40), "💫破盾暈眩跳過!", Color(0.75, 0.94, 1.0), 26)
		return
	if bool(res.get("skipped_by_freeze", false)):
		AudioManager.play("error")
		var frozen_target: TextureRect = hero_img if is_hero else enemy_img
		if DisplayServer.get_name() != "headless" and frozen_target != null:
			var fpos: Vector2 = _card_fx_center(frozen_target, Vector2(500, 300))
			if vfx_layer != null:
				vfx_layer.spawn_hit_effect(fpos, "water", false, 0.9)
			UIThemeHelperRef.spawn_floating_text(fx_layer, fpos + Vector2(0, -40), "冰凍跳過!", Color(0.60, 0.90, 1.0), 25)
		return
	var atype: String = str(action.get("type", ""))
	if atype == "charge_prepare":
		AudioManager.play("charge_warn")
		var c_img: TextureRect = hero_img if is_hero else enemy_img
		if DisplayServer.get_name() != "headless" and c_img != null:
			var cpos: Vector2 = _card_fx_center(c_img, Vector2(640, 300))
			if vfx_layer != null:
				vfx_layer.spawn_hit_effect(cpos, "charge", true, 1.15)
			UIThemeHelperRef.spawn_floating_text(fx_layer, cpos + Vector2(0, -56), "🔥 蓄力：%s!" % str(res.get("charge_name", "大招")), Color(1.0, 0.42, 0.30), 30, 62.0, 1.15)
			_shake_screen(10.0, 0.24)
		return
	elif atype == "charge_release":
		if bool(res.get("dodged", false)):
			AudioManager.play("step")
			var dc_t: TextureRect = enemy_img if is_hero else hero_img
			if DisplayServer.get_name() != "headless" and dc_t != null:
				UIThemeHelperRef.spawn_floating_text(fx_layer, _card_fx_center(dc_t, Vector2(500, 300)) + Vector2(0, -48), "閃避大招!", Color(0.75, 0.96, 1.0), 30)
		else:
			var cd_info: Dictionary = res.get("damage", {})
			var cd_dmg: int = int(cd_info.get("final_damage", 0))
			var cd_crit: bool = bool(cd_info.get("is_crit", false))
			AudioManager.play("crit")
			_play_hit_fx(enemy_img if is_hero else hero_img, hero_img if is_hero else enemy_img, str(res.get("charge_element", "fire")), "⚡大招 -%d!" % cd_dmg, Color(1.0, 0.38, 0.28), true)
			if cd_crit:
				_shake_screen(16.0, 0.32)
		if res.has("perfect_guard_counter"):
			AudioManager.play("crit")
			var pg: Dictionary = res["perfect_guard_counter"]
			var pg_dmg: int = int((pg.get("damage", {}) as Dictionary).get("final_damage", 0))
			var pg_mp: int = int(pg.get("mp_recovered", 0))
			if DisplayServer.get_name() != "headless" and enemy_img != null:
				var epos: Vector2 = _card_fx_center(enemy_img, Vector2(640, 300))
				if vfx_layer != null:
					vfx_layer.spawn_hit_effect(epos, "shield_break", true, 1.15)
				UIThemeHelperRef.spawn_floating_text(fx_layer, epos + Vector2(0, -82), "🛡完美格擋反擊 -%d (+%dMP)!" % [pg_dmg, pg_mp], Color(0.62, 0.96, 1.0), 28, 72.0, 1.15)
		return
	if atype == "attack":
		if bool(res.get("dodged", false)):
			AudioManager.play("step")
			var d_target: TextureRect = enemy_img if is_hero else hero_img
			if DisplayServer.get_name() != "headless" and d_target != null:
				UIThemeHelperRef.spawn_floating_text(fx_layer, _card_fx_center(d_target, Vector2(500, 300)) + Vector2(0, -48), "閃避!", Color(0.75, 0.96, 1.0), 30)
		else:
			var dmg_info: Dictionary = res.get("damage", {})
			var dmg: int = int(dmg_info.get("final_damage", 0))
			var is_crit: bool = bool(dmg_info.get("is_crit", false))
			var atk_elem: String = "physical" if is_hero else str(enemy_unit.get("element", "physical"))
			AudioManager.play("crit" if is_crit else "hit")
			var label_txt: String = ("暴擊 -%d!" % dmg) if is_crit else ("-%d" % dmg)
			var col: Color = Color(1.0, 0.88, 0.30) if is_crit else (Color(1.0, 0.96, 0.85) if is_hero else Color(1.0, 0.45, 0.42))
			_play_hit_fx(enemy_img if is_hero else hero_img, hero_img if is_hero else enemy_img, atk_elem, label_txt, col, is_crit)
			if res.has("double_strike") and DisplayServer.get_name() != "headless":
				var ds: Dictionary = res["double_strike"]
				var ds_dmg_info: Dictionary = ds.get("damage", {})
				var ds_dmg: int = int(ds_dmg_info.get("final_damage", 0))
				var ds_crit: bool = bool(ds_dmg_info.get("is_crit", false))
				var ds_target: TextureRect = enemy_img if is_hero else hero_img
				if ds_target != null:
					var ds_pos: Vector2 = _card_fx_center(ds_target, Vector2(560, 290)) + Vector2(36, -86)
					UIThemeHelperRef.spawn_floating_text(fx_layer, ds_pos, "⚡連擊 -%d%s" % [ds_dmg, "!" if ds_crit else ""], Color(1.0, 0.90, 0.38) if ds_crit else Color(0.55, 0.96, 1.0), 28 if ds_crit else 25, 64.0, 1.05)
	elif atype == "skill":
		var sk_elem: String = str(res.get("skill_element", DataDB.get_skill(str(action.get("skill_id", ""))).get("element", "physical")))
		var restored_hp: int = int(res.get("restored_hp", 0))
		if restored_hp > 0 or res.has("shield_added"):
			AudioManager.play("heal" if restored_hp > 0 else "skill")
			if DisplayServer.get_name() != "headless":
				var pos: Vector2 = _card_fx_center(hero_img, Vector2(400, 300))
				if vfx_layer != null:
					vfx_layer.spawn_hit_effect(pos, "heal" if restored_hp > 0 else "shield", false, 1.05)
				if restored_hp > 0:
					UIThemeHelperRef.spawn_floating_text(fx_layer, pos + Vector2(0, -48), "+%d HP" % restored_hp, Color(0.45, 0.98, 0.65), 28)
				if int(res.get("shield_added", 0)) > 0:
					UIThemeHelperRef.spawn_floating_text(fx_layer, pos + Vector2(0, -14 if restored_hp > 0 else -42), "護盾 +%d" % int(res["shield_added"]), Color(0.55, 0.88, 1.0), 25)
		elif bool(res.get("dodged", false)):
			AudioManager.play("step")
			if DisplayServer.get_name() != "headless" and enemy_img != null:
				UIThemeHelperRef.spawn_floating_text(fx_layer, _card_fx_center(enemy_img, Vector2(500, 300)) + Vector2(0, -48), "閃避!", Color(0.75, 0.96, 1.0), 30)
		else:
			var sd: Dictionary = res.get("damage", {})
			var sdmg: int = int(sd.get("final_damage", 0))
			var s_crit: bool = bool(sd.get("is_crit", false))
			AudioManager.play("crit" if s_crit else "skill")
			var mult: float = float(sd.get("matchup_multiplier", 1.0))
			var bonus_tag: String = " 追擊!" if res.has("bonus_vs_status_triggered") else ""
			var hits_n: int = int(res.get("hits_landed", 1))
			var hit_tag: String = (" ×%d連擊" % hits_n) if hits_n > 1 else ""
			var txt: String = ("暴擊 -%d!%s%s" % [sdmg, hit_tag, bonus_tag]) if s_crit else (("克制 -%d%s%s" % [sdmg, hit_tag, bonus_tag]) if mult > 1.05 else ("-%d%s%s" % [sdmg, hit_tag, bonus_tag]))
			var pcol: Color = Color(1.0, 0.88, 0.30) if s_crit else (Color(0.68, 1.0, 0.62) if mult > 1.05 else Color(1.0, 0.82, 0.48))
			_play_hit_fx(enemy_img, hero_img, sk_elem, txt, pcol, s_crit)
			if int(res.get("skill_shield_added", 0)) > 0 and DisplayServer.get_name() != "headless" and hero_img != null:
				UIThemeHelperRef.spawn_floating_text(fx_layer, _card_fx_center(hero_img, Vector2(400, 300)) + Vector2(0, -52), "🛡護盾 +%d" % int(res["skill_shield_added"]), Color(0.55, 0.90, 1.0), 23)
	elif atype == "defend":
		AudioManager.play("tap")
		if DisplayServer.get_name() != "headless" and hero_img != null:
			var dpos: Vector2 = _card_fx_center(hero_img, Vector2(400, 300))
			if vfx_layer != null:
				vfx_layer.spawn_hit_effect(dpos, "shield", false, 0.72)
			var def_sh_add: int = int(res.get("defend_shield_added", 0))
			var def_txt: String = "防禦 +%dMP 盾+%d" % [int(res.get("mp_recovered", 0)), def_sh_add] if def_sh_add > 0 else ("防禦 +%dMP" % int(res.get("mp_recovered", 0)))
			UIThemeHelperRef.spawn_floating_text(fx_layer, dpos + Vector2(0, -32), def_txt, Color(0.75, 0.92, 1.0), 23)
	elif atype == "item":
		AudioManager.play("heal")
		if DisplayServer.get_name() != "headless" and hero_img != null:
			var hpos: Vector2 = _card_fx_center(hero_img, Vector2(400, 300))
			var hp_r: int = int(res.get("restored_hp", 0))
			var mp_r: int = int(res.get("restored_mp", 0))
			if vfx_layer != null:
				vfx_layer.spawn_hit_effect(hpos, "heal" if hp_r > 0 else "water", false, 0.90)
			var htxt: String = ("+%d HP" % hp_r) if hp_r > 0 else ("+%d MP" % mp_r)
			UIThemeHelperRef.spawn_floating_text(fx_layer, hpos + Vector2(0, -42), htxt, Color(0.45, 0.98, 0.65) if hp_r > 0 else Color(0.45, 0.80, 1.0), 27)

	# 吸血、回合回血、暴擊護盾、荊棘反傷與閃避反擊飄字提示
	if DisplayServer.get_name() != "headless":
		var actor_img: TextureRect = hero_img if is_hero else enemy_img
		var target_img: TextureRect = enemy_img if is_hero else hero_img
		if actor_img != null:
			var ls_hp: int = int(res.get("lifesteal_healed", 0))
			if res.has("double_strike"):
				ls_hp += int((res["double_strike"] as Dictionary).get("lifesteal_healed", 0))
			var rg_hp: int = int(res.get("regen_hp", 0))
			if ls_hp > 0:
				var ls_tag: String = "物吸" if str(res.get("lifesteal_type", "physical")) == "physical" else "元吸"
				UIThemeHelperRef.spawn_floating_text(fx_layer, _card_fx_center(actor_img, Vector2(400, 300)) + Vector2(40, -18), "%s +%d" % [ls_tag, ls_hp], Color(0.98, 0.48, 0.62), 22)
			if rg_hp > 0:
				UIThemeHelperRef.spawn_floating_text(fx_layer, _card_fx_center(actor_img, Vector2(400, 300)) + Vector2(-40, -14), "回血 +%d" % rg_hp, Color(0.45, 0.98, 0.65), 21)
			var cs_add: int = int(res.get("crit_shield_added", 0))
			if cs_add > 0:
				UIThemeHelperRef.spawn_floating_text(fx_layer, _card_fx_center(actor_img, Vector2(400, 300)) + Vector2(0, -68), "🛡暴盾 +%d" % cs_add, Color(0.62, 0.90, 1.0), 22)
			var th_dmg: int = int(res.get("thorns_damage", 0))
			if th_dmg > 0:
				UIThemeHelperRef.spawn_floating_text(fx_layer, _card_fx_center(actor_img, Vector2(400, 300)) + Vector2(0, -82), "🌵反傷 -%d" % th_dmg, Color(0.66, 0.98, 0.56), 24)
			if res.has("dodge_counter"):
				var dc: Dictionary = res["dodge_counter"]
				var dc_dmg: int = int((dc.get("damage", {}) as Dictionary).get("final_damage", 0))
				var dc_crit: bool = bool((dc.get("damage", {}) as Dictionary).get("is_crit", false))
				AudioManager.play("crit" if dc_crit else "hit")
				UIThemeHelperRef.spawn_floating_text(fx_layer, _card_fx_center(actor_img, Vector2(400, 300)) + Vector2(18, -76), "⚡閃避反擊 -%d%s" % [dc_dmg, "!" if dc_crit else ""], Color(0.45, 0.96, 1.0), 27 if dc_crit else 24)
				if int(dc.get("crit_shield_added", 0)) > 0 and target_img != null:
					UIThemeHelperRef.spawn_floating_text(fx_layer, _card_fx_center(target_img, Vector2(400, 300)) + Vector2(0, -68), "🛡暴盾 +%d" % int(dc["crit_shield_added"]), Color(0.62, 0.90, 1.0), 22)
		if res.has("elemental_reaction") and target_img != null:
			AudioManager.play("reaction")
			var rxn: Dictionary = res["elemental_reaction"]
			var r_pos: Vector2 = _card_fx_center(target_img, Vector2(640, 300))
			if vfx_layer != null:
				vfx_layer.spawn_hit_effect(r_pos, "reaction", true, 1.32)
			var r_col := Color(str(rxn.get("color_hex", "#FFD54F")))
			var r_lbl: String = str(rxn.get("short_zh", rxn.get("name_zh", "反應")))
			if int(rxn.get("bonus_damage", 0)) > 0:
				r_lbl += " -%d!" % int(rxn["bonus_damage"])
			elif int(rxn.get("healed_hp", 0)) > 0:
				r_lbl += " +%dHP!" % int(rxn["healed_hp"])
			elif int(rxn.get("shield_added", 0)) > 0:
				r_lbl += " 盾+%d!" % int(rxn["shield_added"])
			UIThemeHelperRef.spawn_floating_text(fx_layer, r_pos + Vector2(0, -96), r_lbl, r_col, 32, 74.0, 1.18)
		if res.has("barrier_break") and target_img != null:
			var bb: Dictionary = res["barrier_break"]
			var b_pos: Vector2 = _card_fx_center(target_img, Vector2(640, 300))
			if bool(bb.get("broken", false)):
				AudioManager.play("shield_break")
				if vfx_layer != null:
					vfx_layer.spawn_hit_effect(b_pos, "shield_break", true, 1.42)
				UIThemeHelperRef.spawn_floating_text(fx_layer, b_pos + Vector2(0, -124), "💥破盾崩解 -%d (暈眩+易傷)!" % int(bb.get("bonus_damage", 0)), Color(0.55, 0.96, 1.0), 31, 78.0, 1.25)
				_shake_screen(14.0, 0.28)
			elif int(bb.get("shred", 0)) > 0:
				UIThemeHelperRef.spawn_floating_text(fx_layer, b_pos + Vector2(48, -42), "🛡削盾 -%d" % int(bb["shred"]), Color(0.58, 0.88, 1.0), 22)
		if res.has("charge_interrupted") and bool((res["charge_interrupted"] as Dictionary).get("interrupted", false)) and target_img != null:
			AudioManager.play("shield_break")
			var ci_pos: Vector2 = _card_fx_center(target_img, Vector2(640, 300))
			UIThemeHelperRef.spawn_floating_text(fx_layer, ci_pos + Vector2(0, -148), "⚡斷招反噬 -%d!" % int((res["charge_interrupted"] as Dictionary).get("damage", 0)), Color(1.0, 0.88, 0.34), 30, 82.0, 1.25)


func _handle_victory() -> void:
	battle_over = true
	GameState.sync_player_after_combat(hero_unit)
	var floor_num: int = int(combat_ctx.get("floor", GameState.tower.get("current_floor", 1)))
	var inst_id: String = str(combat_ctx.get("instance_id", ""))
	var res: Dictionary = GameState.settle_tower_enemy_victory(enemy_unit, floor_num, inst_id)
	var exp_gain: int = int(res.get("exp_gain", 0))
	var lv_res: Dictionary = res.get("lv_res", {})
	var base_drops: Dictionary = res.get("drops", {})
	var bonus_notes: PackedStringArray = res.get("bonus_notes", PackedStringArray())
	var dropped_eq: Dictionary = res.get("dropped_equipment", {})

	if bool(res.get("cleared_tower_20f", false)):
		SceneRouter.pending_tower_clear_summary = GameState.build_tower_clear_summary(
			GameState.is_tower_nightmare(),
			bool(res.get("first_tower_20f_clear", false))
		)

	_pending_result_is_win = true
	_pending_result_notice = str(res.get("notice", ""))
	_append_log("[color=#FFD54F]勝利！%s[/color]" % _pending_result_notice)
	AudioManager.play("level_up" if bool(lv_res.get("leveled_up", false)) else "victory")
	SaveManager.save_game()
	_show_result_overlay(true, exp_gain, lv_res, base_drops, bonus_notes, dropped_eq)


func _handle_defeat() -> void:
	battle_over = true
	_pending_result_is_win = false
	_pending_result_notice = ""
	_append_log("[color=#EF5350]勇者力竭戰敗……將退回當前主題區首層重整旗鼓。[/color]")
	AudioManager.play("defeat")
	_show_result_overlay(false, 0, {}, {}, PackedStringArray())


func _show_result_overlay(is_win: bool, exp_gain: int, lv_res: Dictionary, drops: Dictionary, bonus_notes: PackedStringArray, dropped_eq: Dictionary = {}) -> void:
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
			var sp_gain: int = int(lv_res.get("stat_points_gained", int(lv_res.get("levels_gained", 1)) * 5))
			var tp_gain: int = int(lv_res.get("talent_points_gained", int(lv_res.get("levels_gained", 1))))
			lines.append("✨ 提升 %d 級！HP／MP 全回復，屬性點 +%d、天賦點 +%d！" % [int(lv_res.get("levels_gained", 1)), sp_gain, tp_gain])
		for note: String in bonus_notes:
			if not note.begins_with("★ 升級"):
				lines.append("★ " + note)
		if not dropped_eq.is_empty():
			var cmp: Dictionary = GameState.compare_equipment_to_worn(dropped_eq)
			var delta_s: float = float(cmp.get("score_delta", 0.0))
			var upg_tag: String = ("⬆ 戰力升級 +%.1f" % delta_s) if bool(cmp.get("is_upgrade", false)) else ("＝ 持平" if absf(delta_s) <= 0.05 else ("⬇ %.1f" % delta_s))
			var lv_tag: String = "" if bool(cmp.get("can_equip_now", true)) else (" 🔒需求Lv.%d" % int(cmp.get("req_level", 1)))
			lines.append("🎁 裝備評比：%s（%s）%s" % [upg_tag, EquipmentGridUIRef.format_equip_delta(dropped_eq), lv_tag])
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
	if is_win and not SceneRouter.pending_tower_clear_summary.is_empty():
		ok_btn.text = "🏆 查看主塔通關榮耀"
	else:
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
	if bool(res.get("skipped_by_stun", false)):
		_append_log("[color=#80DEEA]💫 %s 處於【破盾暈眩】跳過本回合！[/color]" % actor_name)
		return
	if bool(res.get("skipped_by_freeze", false)):
		_append_log("[color=#81D4FA]%s 處於【冰凍】跳過本回合！[/color]" % actor_name)
		return
	var atype: String = str(action.get("type", ""))
	match atype:
		"charge_prepare":
			_append_log("[color=#FF8A65]🔥 %s 正在蓄力大招【%s】！（下回發動重擊；防禦可完美格擋反擊，冰凍或破盾可斷招！）[/color]" % [actor_name, str(res.get("charge_name", "重擊"))])
		"charge_release":
			if bool(res.get("dodged", false)):
				_append_log("[color=#B3E5FC]%s 施放【%s】，但被閃避！[/color]" % [actor_name, str(res.get("charge_name", "大招"))])
			else:
				var cd_info: Dictionary = res.get("damage", {})
				var ch_hit: Dictionary = res.get("hit", {})
				_append_log("[color=#FF5252]⚡ %s 釋放蓄力大招【%s】造成 %d 傷（護盾吸收 %d）[/color]" % [
					actor_name, str(res.get("charge_name", "大招")), int(cd_info.get("final_damage", 0)), int(ch_hit.get("absorbed", 0))
				])
			if res.has("perfect_guard_counter"):
				var pg: Dictionary = res["perfect_guard_counter"]
				_append_log("[color=#4DD0E1]  → 🛡 完美格擋反擊！對敵造成 %d 傷並回復 +%d MP[/color]" % [
					int((pg.get("damage", {}) as Dictionary).get("final_damage", 0)), int(pg.get("mp_recovered", 0))
				])
		"attack":
			if bool(res.get("dodged", false)):
				_append_log("[color=#B3E5FC]%s 普攻被閃避！[/color]" % actor_name)
			else:
				var dmg_info: Dictionary = res.get("damage", {})
				var hit_info: Dictionary = res.get("hit", {})
				var col_hex: String = "#FFE082" if bool(dmg_info.get("is_crit", false)) else ("#ECEFF1" if is_hero else "#FF8A80")
				var crit_txt: String = "【暴擊】" if bool(dmg_info.get("is_crit", false)) else ""
				_append_log("[color=%s]%s 普攻%s造成 %d 傷（護盾吸收 %d）[/color]" % [
					col_hex, actor_name, crit_txt, int(dmg_info.get("final_damage", 0)), int(hit_info.get("absorbed", 0))
				])
				if res.has("double_strike"):
					var ds: Dictionary = res["double_strike"]
					var ds_dmg: Dictionary = ds.get("damage", {})
					var ds_crit_txt: String = "【暴擊】" if bool(ds_dmg.get("is_crit", false)) else ""
					_append_log("[color=#80DEEA]  ⚡ %s 疾速連擊%s！追加造成 %d 傷（觸發率 %.0f%%）[/color]" % [
						actor_name, ds_crit_txt, int(ds_dmg.get("final_damage", 0)), float(ds.get("chance", 0.0)) * 100.0
					])
					if int(ds.get("lifesteal_healed", 0)) > 0:
						_append_log("[color=#F48FB1]    → 連擊吸血回復 %d HP[/color]" % int(ds["lifesteal_healed"]))
		"skill":
			var sk: Dictionary = DataDB.get_skill(str(action.get("skill_id", "")))
			var restored_hp: int = int(res.get("restored_hp", 0))
			if restored_hp > 0 or res.has("shield_added"):
				var parts: PackedStringArray = []
				if restored_hp > 0:
					parts.append("回復 %d HP" % restored_hp)
				if int(res.get("shield_added", 0)) > 0:
					parts.append("獲得護盾 +%d" % int(res["shield_added"]))
				_append_log("[color=#80DEEA]%s 施放【%s】，%s[/color]" % [actor_name, str(sk.get("name_zh", "")), "並".join(parts)])
			elif bool(res.get("dodged", false)):
				_append_log("[color=#B3E5FC]%s 施放【%s】，但被閃避！[/color]" % [actor_name, str(sk.get("name_zh", ""))])
			else:
				var sd: Dictionary = res.get("damage", {})
				var mult: float = float(sd.get("matchup_multiplier", 1.0))
				var s_hex: String = "#FFD54F" if bool(sd.get("is_crit", false)) else ("#A5D6A7" if mult > 1.05 else "#FFCC80")
				var bonus_txt: String = "（狀態追擊!）" if res.has("bonus_vs_status_triggered") else ""
				var hits_n: int = int(res.get("hits_landed", 1))
				var hits_txt: String = ("（%d連擊）" % hits_n) if hits_n > 1 else ""
				_append_log("[color=%s]%s 施放【%s】%s%s造成 %d 傷（克制 ×%.2f）[/color]" % [
					s_hex, actor_name, str(sk.get("name_zh", "")), hits_txt, bonus_txt, int(sd.get("final_damage", 0)), mult
				])
				if int(res.get("skill_shield_added", 0)) > 0:
					_append_log("[color=#81D4FA]  → 🛡 技能護盾 +%d[/color]" % int(res["skill_shield_added"]))
		"defend":
			var d_sh_log: String = ("、護盾 +%d" % int(res["defend_shield_added"])) if int(res.get("defend_shield_added", 0)) > 0 else ""
			_append_log("[color=#B0BEC5]%s 進入防禦架勢（本回合減傷、MP +%d%s）[/color]" % [actor_name, int(res.get("mp_recovered", 0)), d_sh_log])
		"item":
			_append_log("[color=#80CBC4]%s 使用道具（消耗 1 回合）HP +%d / MP +%d[/color]" % [
				actor_name, int(res.get("restored_hp", 0)), int(res.get("restored_mp", 0))
			])

	if int(res.get("crit_shield_added", 0)) > 0:
		_append_log("[color=#81D4FA]  → 🛡 暴擊護盾 +%d[/color]" % int(res["crit_shield_added"]))
	if int(res.get("thorns_damage", 0)) > 0:
		_append_log("[color=#AED581]  → 🌵 荊棘反傷對 %s 造成 %d 傷害[/color]" % [actor_name, int(res["thorns_damage"])])
	if res.has("dodge_counter"):
		var dc: Dictionary = res["dodge_counter"]
		var dc_d: Dictionary = dc.get("damage", {})
		var dc_crit_t: String = "【暴擊】" if bool(dc_d.get("is_crit", false)) else ""
		_append_log("[color=#4DD0E1]  → ⚡ 閃避反擊%s！對 %s 造成 %d 傷害[/color]" % [dc_crit_t, actor_name, int(dc_d.get("final_damage", 0))])
	if int(res.get("lifesteal_healed", 0)) > 0:
		var ls_lbl: String = "物理吸血" if str(res.get("lifesteal_type", "physical")) == "physical" else "元素吸血"
		_append_log("[color=#F48FB1]  → %s 回復 %d HP[/color]" % [ls_lbl, int(res["lifesteal_healed"])])
	if int(res.get("regen_hp", 0)) > 0 or int(res.get("regen_mp", 0)) > 0:
		_append_log("[color=#A5D6A7]  → 回合再生：HP +%d / MP +%d[/color]" % [int(res.get("regen_hp", 0)), int(res.get("regen_mp", 0))])

	if res.has("elemental_reaction"):
		var rxn: Dictionary = res["elemental_reaction"]
		var r_parts: PackedStringArray = []
		if int(rxn.get("bonus_damage", 0)) > 0:
			r_parts.append("爆傷 %d" % int(rxn["bonus_damage"]))
		if int(rxn.get("healed_hp", 0)) > 0:
			r_parts.append("回血 +%d" % int(rxn["healed_hp"]))
		if int(rxn.get("shield_added", 0)) > 0:
			r_parts.append("護盾 +%d" % int(rxn["shield_added"]))
		if int(rxn.get("refund_mp", 0)) > 0:
			r_parts.append("回魔 +%d" % int(rxn["refund_mp"]))
		if bool(rxn.get("cd_reduced", false)):
			r_parts.append("全技CD-1")
		_append_log("[color=%s]  → ✦ 元素反應【%s】：%s[/color]" % [str(rxn.get("color_hex", "#FFD54F")), str(rxn.get("short_zh", rxn.get("name_zh", ""))), "、".join(r_parts)])
	if res.has("barrier_break"):
		var bb: Dictionary = res["barrier_break"]
		if bool(bb.get("broken", false)):
			_append_log("[color=#4DD0E1]  → 💥 破盾崩解！額外造成 %d 傷，目標暈眩 1T＋易傷 35%% 2T！[/color]" % int(bb.get("bonus_damage", 0)))
		elif bool(bb.get("immune", false)):
			_append_log("[color=#B0BEC5]  → 🛡 同屬性攻擊無法削弱元素護盾[/color]")
		elif int(bb.get("shred", 0)) > 0:
			_append_log("[color=#80DEEA]  → 🛡 元素護盾 -%d（剩餘 %d 格）[/color]" % [int(bb["shred"]), int(bb.get("remaining", 0))])
	if res.has("charge_interrupted") and bool((res["charge_interrupted"] as Dictionary).get("interrupted", false)):
		_append_log("[color=#FFD54F]  → ⚡ 成功斷招！反噬造成 %d 傷害並瓦解蓄力！[/color]" % int((res["charge_interrupted"] as Dictionary).get("damage", 0)))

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
	var is_nm: bool = GameState.is_tower_nightmare()
	header_label.text = "%s %dF（%s）— 第 %d 回合｜無撤退・禁換裝" % [
		"🔥 惡夢主塔" if is_nm else "固定主塔",
		floor_num, theme_name, turn_count
	]
	header_label.modulate = Color(1.0, 0.56, 0.52) if is_nm else Color(0.98, 0.87, 0.52)

	_update_bar(hero_hp_bar, int(hero_unit["hp"]), int(hero_unit["max_hp"]), "HP")
	_update_bar(hero_mp_bar, int(hero_unit["mp"]), int(hero_unit["max_mp"]), "MP")
	hero_shield_label.text = "護盾：%d" % int(hero_unit.get("shield", 0))
	var h_inc_pct: float = float(hero_unit.get("crit_chance_increased_ratio", 0.0)) * 100.0
	var h_regen_txt: String = "禁回" if bool(hero_unit.get("disable_hp_regen", false)) else ("+%d" % int(hero_unit.get("hp_regen_per_turn", 0)))
	var h_crit_tag: String = ("(相對+%0.f%%)" % h_inc_pct) if h_inc_pct > 0.01 else ""
	var h_ds_pct: float = engine.get_double_strike_chance(hero_unit, enemy_unit) * 100.0
	hero_stats_label.text = "攻 %d｜防 %d｜速 %d(連%.0f%%)\n暴率 %.1f%%%s（暴傷 %.0f%%）｜閃避 %.0f%%\n回血 %s｜物吸 %.0f%%｜元吸 %.0f%%\n狀態：%s" % [
		int(hero_unit["atk"]), int(hero_unit["def"]), int(hero_unit["speed"]), h_ds_pct,
		float(hero_unit.get("total_crit_chance", 0.05)) * 100.0,
		h_crit_tag,
		float(hero_unit.get("total_crit_multiplier", 1.5)) * 100.0,
		float(hero_unit.get("dodge_chance", 0.0)) * 100.0,
		h_regen_txt,
		float(hero_unit.get("physical_lifesteal", 0.0)) * 100.0,
		float(hero_unit.get("elemental_lifesteal", 0.0)) * 100.0,
		_format_statuses(hero_unit)
	]

	var elem_id: String = str(enemy_unit.get("element", "physical"))
	var elem_def: Dictionary = DataDB.get_element(elem_id)
	var weak_names: PackedStringArray = []
	for w: Variant in elem_def.get("weak_to", []):
		weak_names.append(DataDB.get_element_display_name(str(w)))
	_update_bar(enemy_hp_bar, int(enemy_unit["hp"]), int(enemy_unit["max_hp"]), "HP")
	var e_def_cur: Dictionary = enemy_unit.get("_def", {})
	var p2_badge: String = ""
	if bool(enemy_unit.get("phase2_triggered", false)):
		p2_badge = "｜🔥二階狂暴"
	elif typeof(e_def_cur.get("phase2", null)) == TYPE_DICTIONARY:
		p2_badge = "｜半血二階"
	var bar_max: int = max(0, int(enemy_unit.get("barrier_max", 0)))
	var bar_pts: int = max(0, int(enemy_unit.get("barrier_points", 0)))
	var bar_elem: String = str(enemy_unit.get("barrier_element", elem_id))
	var bar_txt: String = ""
	if bar_max > 0 and bar_pts > 0:
		var bar_weak_names: PackedStringArray = []
		for bw: Variant in DataDB.get_element(bar_elem).get("weak_to", []):
			bar_weak_names.append(DataDB.get_element_display_name(str(bw)))
		var pips: String = "■".repeat(bar_pts) + "□".repeat(max(0, bar_max - bar_pts))
		bar_txt = "｜🛡[%s]%s(弱%s)" % [DataDB.get_element_display_name(bar_elem), pips, "/".join(bar_weak_names) if not bar_weak_names.is_empty() else "他屬"]
	var vuln_t: int = max(0, int(enemy_unit.get("broken_vuln_turns", 0)))
	var vuln_txt: String = ("｜💥易傷(%dT)" % vuln_t) if vuln_t > 0 else ""
	enemy_shield_label.text = "屬性：%s（弱點：%s）｜護盾 %d%s%s%s" % [
		DataDB.get_element_display_name(elem_id),
		"/".join(weak_names) if not weak_names.is_empty() else "無",
		int(enemy_unit.get("shield", 0)),
		bar_txt,
		vuln_txt,
		p2_badge
	]
	var e_affix_str: String = EnemyScalerRef.format_enemy_affixes(enemy_unit)
	var e_crit_pct: float = float(enemy_unit.get("total_crit_chance", 0.05)) * 100.0
	var e_dmg_inc: float = float(enemy_unit.get("damage_bonus_ratio", 0.0)) * 100.0
	var e_dmg_tag: String = ("｜傷+%d%%" % int(round(e_dmg_inc))) if e_dmg_inc > 0.5 else ""
	enemy_stats_label.text = "攻 %d｜防 %d｜速 %d｜暴 %.1f%%%s\n詞綴：%s\n狀態：%s" % [
		int(enemy_unit["atk"]), int(enemy_unit["def"]), int(enemy_unit["speed"]),
		e_crit_pct, e_dmg_tag,
		e_affix_str,
		_format_statuses(enemy_unit)
	]

	var intent: Dictionary = engine.preview_enemy_intent(enemy_unit, hero_unit)
	var intent_type: String = str(intent.get("intent_type", "attack"))
	if enemy_intent_label != null:
		if intent_type == "stunned":
			enemy_intent_label.text = "💫 下回意圖：破盾暈眩跳過（0 傷｜易傷 +35%%，絕佳爆發！）"
			enemy_intent_label.modulate = Color(0.55, 0.96, 1.0)
		elif intent_type == "frozen" or bool(intent.get("frozen", false)):
			enemy_intent_label.text = "❄ 下回意圖：冰凍跳過（0 傷，絕佳輸出時機！）"
			enemy_intent_label.modulate = Color(0.55, 0.92, 1.0)
		elif intent_type == "charge_release":
			var chg_d: int = int(intent.get("expected_damage", 0))
			var chg_g: int = int(intent.get("guard_damage", 0))
			var chg_name: String = str(intent.get("charge_name", "蓄力重擊"))
			enemy_intent_label.text = "🚨 蓄力爆發【%s】約 %d 傷！防禦→%d（完美反擊+10MP）｜冰凍/破盾可斷招" % [
				chg_name, chg_d, chg_g
			]
			enemy_intent_label.modulate = Color(1.0, 0.36, 0.32)
		elif intent_type == "charge_prepare":
			var p_chg_name: String = str(intent.get("charge_name", "蓄力重擊"))
			enemy_intent_label.text = "🔥 下回意圖：蓄力準備【%s】（下回 0 傷，再下回爆發重擊！）" % p_chg_name
			enemy_intent_label.modulate = Color(1.0, 0.68, 0.30)
		else:
			var exp_d: int = int(intent.get("expected_damage", 0))
			var grd_d: int = int(intent.get("guard_damage", 0))
			var crt_d: int = int(intent.get("crit_damage", 0))
			var st_id: String = str(intent.get("status_id", ""))
			var st_ch: float = float(intent.get("status_chance", 0.0))
			var st_txt: String = ""
			if not st_id.is_empty() and st_ch > 0.001:
				st_txt = "｜☠ %s %.0f%%" % [str(DataDB.get_status(st_id).get("name_zh", st_id)), st_ch * 100.0]
			var p2_txt: String = ""
			if bool(intent.get("phase2_pending", false)):
				p2_txt = "\n🔥 ≤%d HP 將覺醒【%s】" % [
					int(intent.get("phase2_hp_threshold", 0)),
					str(intent.get("phase2_title", "二階狂暴"))
				]
			var hero_eff_hp: int = int(hero_unit.get("hp", 1)) + int(hero_unit.get("shield", 0))
			var lethal: bool = exp_d >= hero_eff_hp
			var warn_pfx: String = "⚠ 致命威脅：" if lethal else "⚔ 下回意圖："
			enemy_intent_label.text = "%s普攻約 %d 傷（防禦→%d｜暴擊 %d）%s%s" % [
				warn_pfx, exp_d, grd_d, crt_d, st_txt, p2_txt
			]
			enemy_intent_label.modulate = Color(1.0, 0.44, 0.38) if lethal else Color(1.0, 0.88, 0.56)
	if defend_btn != null:
		if intent_type == "stunned":
			defend_btn.text = "防禦\n[敵暈眩｜+8MP]"
			defend_btn.modulate = Color(1, 1, 1)
		elif intent_type == "frozen" or bool(intent.get("frozen", false)):
			defend_btn.text = "防禦\n[敵冰凍｜+8MP]"
			defend_btn.modulate = Color(1, 1, 1)
		elif intent_type == "charge_release":
			defend_btn.text = "防禦(完美反擊!)\n[降→%d｜反擊+10MP]" % int(intent.get("guard_damage", 0))
			defend_btn.modulate = Color(0.55, 0.96, 1.0)
		elif intent_type == "charge_prepare":
			defend_btn.text = "防禦\n[敵蓄力中｜+8MP]"
			defend_btn.modulate = Color(1, 1, 1)
		else:
			defend_btn.text = "防禦\n[降傷→%d｜+8MP]" % int(intent.get("guard_damage", 0))
			defend_btn.modulate = Color(1, 1, 1)

	if speed_btn != null:
		var spd_now: int = GameState.get_combat_speed()
		speed_btn.text = "⚡ 2× 疾速" if spd_now >= 2 else "⚡ 1× 標準"
		speed_btn.modulate = Color(1.0, 0.88, 0.45) if spd_now >= 2 else Color(1, 1, 1)

	var atk_prev: Dictionary = engine.preview_action_damage(hero_unit, enemy_unit, {"type": "attack"})
	var atk_rxn: Dictionary = atk_prev.get("reaction", {})
	var atk_rxn_tag: String = (" " + str(atk_rxn.get("short_zh", ""))) if not atk_rxn.is_empty() else ""
	var atk_shred: int = int(atk_prev.get("barrier_shred", 0))
	var atk_shred_tag: String = (" 破盾×%d" % atk_shred) if atk_shred > 0 else ""
	basic_btn.text = "普通攻擊\n[預估 %d傷｜+4MP%s%s]" % [int(atk_prev.get("total", 1)), atk_rxn_tag, atk_shred_tag]

	var cds: Dictionary = hero_unit.get("cooldowns", {})
	var locked: bool = battle_over or is_animating_turn
	for skill_id: String in skill_buttons.keys():
		var sk: Dictionary = DataDB.get_skill(skill_id)
		var btn: Button = skill_buttons[skill_id]
		var cd_left: int = int(cds.get(skill_id, 0))
		var sk_lv: int = GameState.get_skill_level(skill_id)
		var mp_cost: int = CombatEngineRef.get_actor_skill_mp_cost(sk, hero_unit, DataDB.combat_balance)
		var lv_tag: String = ("Lv.%d " % sk_lv) if sk_lv > 1 else ""
		var sk_elem: String = str(sk.get("element", "physical"))
		var el_name: String = DataDB.get_element_display_name(sk_elem)
		var is_eq_sk: bool = str(sk.get("source_type", "base")) == "equipment"
		var prefix: String = "★" if is_eq_sk else ""
		var is_self: bool = str(sk.get("target", "enemy")) == "self"
		var matchup: Dictionary = {"tag": "", "color": Color(1.0, 0.90, 0.55) if is_eq_sk else Color(1, 1, 1)} if is_self else _get_matchup_info(sk_elem, elem_id)
		var tag_str: String = (" " + str(matchup["tag"])) if not str(matchup["tag"]).is_empty() else ""
		var prev: Dictionary = engine.preview_action_damage(hero_unit, enemy_unit, {"type": "skill", "skill_id": skill_id})
		var prev_str: String = ""
		if str(prev.get("kind", "")) == "support":
			var sp_parts: PackedStringArray = []
			if int(prev.get("heal_hp", 0)) > 0:
				sp_parts.append("回%d" % int(prev["heal_hp"]))
			if int(prev.get("shield_amount", 0)) > 0:
				sp_parts.append("盾+%d" % int(prev["shield_amount"]))
			if not sp_parts.is_empty():
				prev_str = "｜" + "/".join(sp_parts)
		elif str(prev.get("kind", "")) == "damage":
			var p_hits: int = int(prev.get("hits", 1))
			var p_num: String = ("%d×%d" % [p_hits, int(prev.get("per_hit", 1))]) if p_hits > 1 else ("%d" % int(prev.get("total", 1)))
			var p_bonus: String = "⚡" if bool(prev.get("bonus_triggered", false)) else ""
			var p_sh: String = (" 盾+%d" % int(prev["shield_on_hit"])) if int(prev.get("shield_on_hit", 0)) > 0 else ""
			var p_rxn: Dictionary = prev.get("reaction", {})
			var p_rxn_tag: String = (" " + str(p_rxn.get("short_zh", ""))) if not p_rxn.is_empty() else ""
			var p_shred: int = int(prev.get("barrier_shred", 0))
			var p_shred_tag: String = (" 破盾×%d" % p_shred) if p_shred > 0 else ""
			prev_str = "｜估%s%s%s%s%s" % [p_num, p_bonus, p_sh, p_rxn_tag, p_shred_tag]
		if cd_left > 0:
			btn.text = "%s%s%s\n[%s｜CD:%d]" % [prefix, lv_tag, str(sk.get("name_zh", "")), el_name, cd_left]
			btn.disabled = true
			btn.modulate = Color(0.76, 0.76, 0.80)
		else:
			btn.text = "%s%s%s\n[%s｜MP:%d%s]%s" % [prefix, lv_tag, str(sk.get("name_zh", "")), el_name, mp_cost, prev_str, tag_str]
			btn.disabled = locked or int(hero_unit["mp"]) < mp_cost
			btn.modulate = (matchup["color"] if not is_eq_sk or str(matchup["tag"]).contains("克") else Color(1.0, 0.92, 0.58)) if not btn.disabled else Color(0.76, 0.76, 0.80)

	if repeat_btn != null:
		var r_type: String = str(last_player_action.get("type", "attack"))
		var r_label: String = "普攻"
		if r_type == "defend":
			r_label = "防禦"
		elif r_type == "skill":
			var r_sid: String = str(last_player_action.get("skill_id", ""))
			var r_sk: Dictionary = DataDB.get_skill(r_sid)
			var r_mp: int = CombatEngineRef.get_actor_skill_mp_cost(r_sk, hero_unit, DataDB.combat_balance)
			var r_unavail: bool = r_sk.is_empty() or int(cds.get(r_sid, 0)) > 0 or int(hero_unit.get("mp", 0)) < r_mp
			r_label = ("%s→普攻" % str(r_sk.get("name_zh", "技")).left(3)) if r_unavail else str(r_sk.get("name_zh", "技能")).left(5)
		repeat_btn.text = "↻ 重複：%s" % r_label
		repeat_btn.disabled = locked

	var cons: Dictionary = GameState.player.get("consumables", {})
	var hp_cnt: int = int(cons.get("hp_potion_small", 0))
	var mp_cnt: int = int(cons.get("mp_potion_small", 0))
	var hp_l_cnt: int = int(cons.get("hp_potion_large", 0))
	var mp_l_cnt: int = int(cons.get("mp_potion_large", 0))
	potion_hp_btn.text = "生命藥水(%d)%s" % [hp_cnt, (" 大×%d" % hp_l_cnt) if hp_l_cnt > 0 else ""]
	potion_hp_btn.disabled = locked or hp_cnt <= 0
	potion_mp_btn.text = "魔力藥水(%d)%s" % [mp_cnt, (" 大×%d" % mp_l_cnt) if mp_l_cnt > 0 else ""]
	potion_mp_btn.disabled = locked or mp_cnt <= 0
	basic_btn.disabled = locked
	defend_btn.disabled = locked
