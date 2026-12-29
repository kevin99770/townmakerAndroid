extends Control
## 完整遊戲主標題畫面（Title Screen）：繼續冒險、建立新存檔、讀取／管理 3 組存檔槽與全域遊戲設定。
const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")
const TouchScrollContainerRef = preload("res://scripts/ui/touch_scroll_container.gd")

const TITLE_VERSION_TEXT := "v1.18.0-test"

var _bg_time: float = 0.0
var _stars: Array[Dictionary] = []
var _menu_margin: MarginContainer
var _continue_btn: Button
var _continue_sub_lbl: Label
var _status_lbl: Label
var _confirm_delete_slot: int = -1
var _confirm_overwrite_slot: int = -1


func _ready() -> void:
	SceneRouter.is_on_title_screen = true
	AudioManager.play_bgm("homeland")
	_init_stars()
	_build_ui()
	UIThemeHelperRef.apply_safe_margins(_menu_margin, 44, 34, 44, 34)
	_refresh_menu()
	if DisplayServer.get_name() == "headless":
		set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		for mname: String in ["TitleSlotsModal", "TitleSettingsModal"]:
			var m: Node = get_node_or_null(mname)
			if m != null:
				m.queue_free()
				_confirm_delete_slot = -1
				_confirm_overwrite_slot = -1
				return


func _process(delta: float) -> void:
	_bg_time += delta
	queue_redraw()


func _init_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	_stars.clear()
	for _i in range(46):
		_stars.append({
			"nx": rng.randf(),
			"ny": rng.randf_range(0.03, 0.72),
			"r": rng.randf_range(1.4, 3.6),
			"phase": rng.randf_range(0.0, TAU),
			"spd": rng.randf_range(0.8, 2.2)
		})


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 1.0 or h <= 1.0:
		return
	# 1. 晨光暮色交匯的奇幻天幕漸層（多條色帶平滑過渡）
	var bands: int = 18
	var top_col := Color(0.09, 0.11, 0.22, 1.0)
	var mid_col := Color(0.20, 0.16, 0.29, 1.0)
	var bot_col := Color(0.32, 0.24, 0.22, 1.0)
	for bi in range(bands):
		var t0: float = float(bi) / float(bands)
		var t1: float = float(bi + 1) / float(bands)
		var c: Color = top_col.lerp(mid_col, t0 * 2.0) if t0 < 0.5 else mid_col.lerp(bot_col, (t0 - 0.5) * 2.0)
		draw_rect(Rect2(0.0, h * t0, w, h * (t1 - t0) + 1.5), c)

	# 2. 柔光星辰與遠景魔塔剪影
	for st: Dictionary in _stars:
		var pulse: float = 0.45 + 0.55 * sin(_bg_time * float(st["spd"]) + float(st["phase"]))
		var pos := Vector2(float(st["nx"]) * w, float(st["ny"]) * h)
		draw_circle(pos, float(st["r"]), Color(1.0, 0.94, 0.74, 0.55 * pulse))

	# 遠方地平線柔和光暈
	draw_circle(Vector2(w * 0.26, h * 0.72), minf(w, h) * 0.34, Color(1.0, 0.78, 0.42, 0.09))
	draw_circle(Vector2(w * 0.76, h * 0.36), minf(w, h) * 0.28, Color(0.55, 0.72, 1.0, 0.08))

	# 遠山與魔塔剪影
	var hill_pts := PackedVector2Array([
		Vector2(0.0, h),
		Vector2(0.0, h * 0.78),
		Vector2(w * 0.14, h * 0.69),
		Vector2(w * 0.30, h * 0.75),
		Vector2(w * 0.48, h * 0.65),
		Vector2(w * 0.66, h * 0.74),
		Vector2(w * 0.82, h * 0.63),
		Vector2(w, h * 0.72),
		Vector2(w, h)
	])
	draw_colored_polygon(hill_pts, Color(0.10, 0.11, 0.18, 0.85))

	# 遠方高聳魔塔剪影
	var tx: float = w * 0.18
	var ty: float = h * 0.73
	var tower_poly := PackedVector2Array([
		Vector2(tx - 58.0, ty),
		Vector2(tx - 44.0, ty - 230.0),
		Vector2(tx - 56.0, ty - 246.0),
		Vector2(tx - 24.0, ty - 330.0),
		Vector2(tx, ty - 390.0),
		Vector2(tx + 24.0, ty - 330.0),
		Vector2(tx + 56.0, ty - 246.0),
		Vector2(tx + 44.0, ty - 230.0),
		Vector2(tx + 58.0, ty)
	])
	draw_colored_polygon(tower_poly, Color(0.07, 0.08, 0.14, 0.92))
	# 魔塔尖端微光
	var tip_pulse: float = 0.65 + 0.35 * sin(_bg_time * 2.2)
	draw_circle(Vector2(tx, ty - 396.0), 10.0 + 3.0 * tip_pulse, Color(0.58, 0.88, 1.0, 0.35 * tip_pulse))
	draw_circle(Vector2(tx, ty - 396.0), 4.5, Color(0.92, 0.98, 1.0, 0.92))


func _build_ui() -> void:
	_menu_margin = MarginContainer.new()
	_menu_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_margin.add_theme_constant_override("margin_left", 44)
	_menu_margin.add_theme_constant_override("margin_right", 44)
	_menu_margin.add_theme_constant_override("margin_top", 34)
	_menu_margin.add_theme_constant_override("margin_bottom", 34)
	add_child(_menu_margin)

	var main_hbox := HBoxContainer.new()
	main_hbox.add_theme_constant_override("separation", 42)
	main_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu_margin.add_child(main_hbox)

	# ── 左側：遊戲標題、視覺徽章與核心循環賣點 ──
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.alignment = BoxContainer.ALIGNMENT_CENTER
	left_col.add_theme_constant_override("separation", 18)
	main_hbox.add_child(left_col)

	var emblem_card := PanelContainer.new()
	emblem_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.84, 22, 30, 26))
	left_col.add_child(emblem_card)

	var emb_vbox := VBoxContainer.new()
	emb_vbox.add_theme_constant_override("separation", 12)
	emblem_card.add_child(emb_vbox)

	var badge_lbl := Label.new()
	badge_lbl.text = "✦ 2.5D 等角魔塔策略 × 逆向家園秘境 RPG ✦"
	badge_lbl.add_theme_font_size_override("font_size", 19)
	badge_lbl.modulate = Color(1.0, 0.88, 0.50)
	emb_vbox.add_child(badge_lbl)

	var title_lbl := Label.new()
	title_lbl.text = "星辰鎮：魔塔與逆向秘境"
	title_lbl.add_theme_font_size_override("font_size", 50)
	title_lbl.modulate = Color(1.0, 0.96, 0.84)
	emb_vbox.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "TOWNMAKER · ANDROID EDITION"
	sub_lbl.add_theme_font_size_override("font_size", 18)
	sub_lbl.modulate = Color(0.76, 0.86, 0.96)
	emb_vbox.add_child(sub_lbl)

	# 視覺裝飾圖示條（直接取現有美術資產）
	var art_row := HBoxContainer.new()
	art_row.add_theme_constant_override("separation", 16)
	emb_vbox.add_child(art_row)
	for tex: Texture2D in [
		SpriteLibraryRef.get_hero(),
		SpriteLibraryRef.get_building("forge"),
		SpriteLibraryRef.get_building("talent_monument"),
		SpriteLibraryRef.get_building("env_fire_crystal")
	]:
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.custom_minimum_size = Vector2(72, 72)
			art_row.add_child(tr)

	var desc_lbl := Label.new()
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 18)
	desc_lbl.modulate = Color(0.92, 0.91, 0.86)
	desc_lbl.text = (
		"• 固定主塔（1～20F）：老派策略回合戰鬥，隨時免費返家整裝，征服 20F 穹岩古王！\n"
		+ "• 逆向家園建造：自由佈置村莊與元素設施，強化秘境怪物並觸發「排除自身屬性」逆向掉寶！\n"
		+ "• 無盡隨機秘境：通關主塔 20F 後開啟，每 5 層解鎖起跳檢查點，搭配 53 節點星盤與洗鍊機能！"
	)
	emb_vbox.add_child(desc_lbl)

	var ver_lbl := Label.new()
	ver_lbl.text = "版本：%s　｜　純單機離線存檔（3 存檔槽＋自動滾動備份）" % TITLE_VERSION_TEXT
	ver_lbl.add_theme_font_size_override("font_size", 15)
	ver_lbl.modulate = Color(0.76, 0.80, 0.86)
	emb_vbox.add_child(ver_lbl)

	# ── 右側：主選單操作卡片 ──
	var right_card := PanelContainer.new()
	right_card.custom_minimum_size = Vector2(520, 520)
	right_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.95, 0.82, 0.45, 0.88), 0.92, 28, 26))
	main_hbox.add_child(right_card)

	var menu_vb := VBoxContainer.new()
	menu_vb.add_theme_constant_override("separation", 14)
	menu_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	right_card.add_child(menu_vb)

	var menu_hdr := Label.new()
	menu_hdr.text = "冒險啟程"
	menu_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_hdr.add_theme_font_size_override("font_size", 28)
	menu_hdr.modulate = Color(1.0, 0.90, 0.56)
	menu_vb.add_child(menu_hdr)

	_continue_btn = Button.new()
	_continue_btn.custom_minimum_size = Vector2(0, 74)
	_continue_btn.add_theme_font_size_override("font_size", 24)
	_continue_btn.modulate = Color(0.72, 1.0, 0.78)
	_continue_btn.pressed.connect(_on_continue_pressed)
	menu_vb.add_child(_continue_btn)

	_continue_sub_lbl = Label.new()
	_continue_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_continue_sub_lbl.add_theme_font_size_override("font_size", 15)
	_continue_sub_lbl.modulate = Color(0.84, 0.92, 0.86)
	menu_vb.add_child(_continue_sub_lbl)

	var new_btn := Button.new()
	new_btn.text = "✨ 建立新存檔"
	new_btn.custom_minimum_size = Vector2(0, 62)
	new_btn.add_theme_font_size_override("font_size", 22)
	new_btn.modulate = Color(1.0, 0.92, 0.56)
	new_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_open_slots_modal("new")
	)
	menu_vb.add_child(new_btn)

	var load_btn := Button.new()
	load_btn.text = "📂 讀取／管理存檔（3 槽位）"
	load_btn.custom_minimum_size = Vector2(0, 62)
	load_btn.add_theme_font_size_override("font_size", 22)
	load_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_open_slots_modal("load")
	)
	menu_vb.add_child(load_btn)

	var settings_btn := Button.new()
	settings_btn.text = "⚙ 遊戲設定（音效／音樂／倍速）"
	settings_btn.custom_minimum_size = Vector2(0, 58)
	settings_btn.add_theme_font_size_override("font_size", 20)
	settings_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_open_settings_modal()
	)
	menu_vb.add_child(settings_btn)

	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 15)
	_status_lbl.modulate = Color(0.95, 0.84, 0.62)
	menu_vb.add_child(_status_lbl)


func _refresh_menu() -> void:
	var recent_slot: int = SaveManager.get_most_recent_slot()
	if recent_slot >= 0:
		var sum: Dictionary = SaveManager.get_slot_summary(recent_slot)
		_continue_btn.disabled = false
		_continue_btn.text = "▶ 繼續冒險（存檔槽 %d）" % (recent_slot + 1)
		var r_txt: String = ("秘境最高 %dF" % int(sum["best_realm_floor"])) if int(sum["best_realm_floor"]) > 0 else ("秘境已解鎖" if bool(sum["nightmare_unlocked"]) else "秘境待通關 20F 解鎖")
		_continue_sub_lbl.text = "Lv.%d｜主塔 %dF（最高 %dF）｜%s｜%s" % [
			int(sum["level"]), int(sum["tower_floor"]), int(sum["tower_max_floor"]),
			r_txt, str(sum["saved_at_text"])
		]
	else:
		_continue_btn.disabled = true
		_continue_btn.text = "▶ 繼續冒險（尚無存檔）"
		_continue_sub_lbl.text = "首次遊玩請點擊下方「建立新存檔」展開旅程！"


func _on_continue_pressed() -> void:
	var recent_slot: int = SaveManager.get_most_recent_slot()
	if recent_slot < 0:
		AudioManager.play("error")
		return
	AudioManager.play("door")
	if not SceneRouter.load_game_from_slot(recent_slot):
		_status_lbl.text = "讀取失敗：%s" % SaveManager.last_error


func _open_slots_modal(mode: String) -> void:
	var old_m: Node = get_node_or_null("TitleSlotsModal")
	if old_m != null:
		old_m.queue_free()

	var layer := CanvasLayer.new()
	layer.name = "TitleSlotsModal"
	layer.layer = 20
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.03, 0.03, 0.07, 0.80)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(margin)
	UIThemeHelperRef.apply_safe_margins(margin, 150, 70, 150, 70)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.95, 0.84, 0.48, 0.94), 0.96, 26, 22))
	margin.add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	frame.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = Color(1.0, 0.90, 0.56)
	title.text = "✨ 選擇要建立新存檔的槽位" if mode == "new" else "📂 讀取與管理存檔槽（共 3 槽）"
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "返回"
	close_btn.custom_minimum_size = Vector2(110, 48)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_confirm_delete_slot = -1
		_confirm_overwrite_slot = -1
		layer.queue_free()
	)
	hdr.add_child(close_btn)

	var sub_tip := Label.new()
	sub_tip.add_theme_font_size_override("font_size", 17)
	sub_tip.modulate = Color(0.84, 0.88, 0.94)
	sub_tip.text = "每個存檔槽皆擁有獨立的 .bak 滾動備份，最多可同時保存 3 組不同流派進度。" if mode == "load" else "點選空白槽位立即展開全新冒險；若點選既有槽位需再次點擊確認覆蓋。"
	vbox.add_child(sub_tip)

	var scroll := TouchScrollContainerRef.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 12)
	scroll.add_child(list_vb)

	for s_idx in range(SaveManager.SLOT_COUNT):
		var slot_i: int = s_idx
		var sum: Dictionary = SaveManager.get_slot_summary(slot_i)
		var exists: bool = bool(sum.get("exists", false))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(
			Color(0.56, 0.86, 0.98, 0.80) if exists else Color(0.50, 0.54, 0.62, 0.60),
			0.86, 18, 14
		))
		list_vb.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var info_vb := VBoxContainer.new()
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vb.add_theme_constant_override("separation", 4)
		row.add_child(info_vb)

		var name_l := Label.new()
		name_l.add_theme_font_size_override("font_size", 22)
		if exists:
			var bak_tag: String = "（備份復原可用）" if bool(sum.get("using_backup", false)) else ""
			name_l.text = "存檔槽 %d — 勇者 Lv.%d%s" % [slot_i + 1, int(sum["level"]), bak_tag]
			name_l.modulate = Color(1.0, 0.94, 0.72)
		else:
			name_l.text = "存檔槽 %d — （空白槽位）" % (slot_i + 1)
			name_l.modulate = Color(0.75, 0.78, 0.84)
		info_vb.add_child(name_l)

		var det_l := Label.new()
		det_l.add_theme_font_size_override("font_size", 16)
		det_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if exists:
			var clear_tag: String = "｜🔥 秘境 & 惡夢已解鎖" if bool(sum["nightmare_unlocked"]) else "｜主塔進度 %d/20F" % int(sum["tower_max_floor"])
			var realm_tag: String = ("｜秘境最高 %dF" % int(sum["best_realm_floor"])) if int(sum["best_realm_floor"]) > 0 else ""
			det_l.text = "當前主塔 %dF%s%s\n金幣 %d｜星鑽 %d｜家園建築 %d 座｜最後存檔：%s" % [
				int(sum["tower_floor"]), clear_tag, realm_tag,
				int(sum["gold"]), int(sum["gems"]), int(sum["buildings_count"]),
				str(sum["saved_at_text"])
			]
			det_l.modulate = Color(0.88, 0.92, 0.96)
		else:
			det_l.text = "尚無冒險紀錄，可於此建立全新旅程。"
			det_l.modulate = Color(0.66, 0.70, 0.76)
		info_vb.add_child(det_l)

		var act_hb := HBoxContainer.new()
		act_hb.add_theme_constant_override("separation", 10)
		act_hb.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(act_hb)

		if mode == "new":
			var start_b := Button.new()
			start_b.custom_minimum_size = Vector2(180, 54)
			if exists:
				if _confirm_overwrite_slot == slot_i:
					start_b.text = "再次點擊覆蓋！"
					start_b.modulate = Color(1.0, 0.45, 0.42)
				else:
					start_b.text = "覆蓋建立新檔"
					start_b.modulate = Color(1.0, 0.80, 0.56)
			else:
				start_b.text = "✨ 於此開新檔"
				start_b.modulate = Color(0.70, 1.0, 0.78)
			start_b.pressed.connect(func() -> void:
				if exists and _confirm_overwrite_slot != slot_i:
					_confirm_overwrite_slot = slot_i
					_confirm_delete_slot = -1
					AudioManager.play("error")
					_open_slots_modal(mode)
					return
				_confirm_overwrite_slot = -1
				AudioManager.play("level_up")
				layer.queue_free()
				SceneRouter.start_new_game_in_slot(slot_i)
			)
			act_hb.add_child(start_b)
		else:
			if exists:
				var load_b := Button.new()
				load_b.text = "▶ 讀取進入"
				load_b.custom_minimum_size = Vector2(148, 54)
				load_b.modulate = Color(0.70, 1.0, 0.78)
				load_b.pressed.connect(func() -> void:
					AudioManager.play("door")
					layer.queue_free()
					SceneRouter.load_game_from_slot(slot_i)
				)
				act_hb.add_child(load_b)

				var del_b := Button.new()
				del_b.custom_minimum_size = Vector2(130, 54)
				if _confirm_delete_slot == slot_i:
					del_b.text = "確認刪除！"
					del_b.modulate = Color(1.0, 0.42, 0.40)
				else:
					del_b.text = "刪除存檔"
				del_b.pressed.connect(func() -> void:
					if _confirm_delete_slot != slot_i:
						_confirm_delete_slot = slot_i
						_confirm_overwrite_slot = -1
						AudioManager.play("error")
						_open_slots_modal(mode)
						return
					_confirm_delete_slot = -1
					SaveManager.delete_slot(slot_i)
					AudioManager.play("tap")
					_refresh_menu()
					_open_slots_modal(mode)
				)
				act_hb.add_child(del_b)
			else:
				var create_b := Button.new()
				create_b.text = "✨ 建立新檔"
				create_b.custom_minimum_size = Vector2(148, 54)
				create_b.modulate = Color(1.0, 0.92, 0.56)
				create_b.pressed.connect(func() -> void:
					AudioManager.play("level_up")
					layer.queue_free()
					SceneRouter.start_new_game_in_slot(slot_i)
				)
				act_hb.add_child(create_b)


func _open_settings_modal() -> void:
	var old_m: Node = get_node_or_null("TitleSettingsModal")
	if old_m != null:
		old_m.queue_free()

	var layer := CanvasLayer.new()
	layer.name = "TitleSettingsModal"
	layer.layer = 20
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.03, 0.03, 0.07, 0.80)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(760, 420)
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.86, 0.78, 0.52, 0.94), 0.96, 26, 24))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	card.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title := Label.new()
	title.text = "⚙ 全域遊戲設定"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = Color(1.0, 0.90, 0.56)
	hdr.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "關閉"
	close_btn.custom_minimum_size = Vector2(110, 48)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	hdr.add_child(close_btn)

	# 音效列
	var sfx_row := HBoxContainer.new()
	sfx_row.add_theme_constant_override("separation", 10)
	vbox.add_child(sfx_row)
	var sfx_l := Label.new()
	sfx_l.text = "程序合成音效（音量 %d%%）" % int(round(AudioManager.get_sfx_volume() * 100.0))
	sfx_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_l.add_theme_font_size_override("font_size", 20)
	sfx_row.add_child(sfx_l)
	for delta_v: float in [-0.15, 0.15]:
		var dv: float = delta_v
		var vb := Button.new()
		vb.text = "－" if dv < 0.0 else "＋"
		vb.custom_minimum_size = Vector2(56, 48)
		vb.pressed.connect(func() -> void:
			AudioManager.set_sfx_volume(AudioManager.get_sfx_volume() + dv)
			AudioManager.play("tap")
			_open_settings_modal()
		)
		sfx_row.add_child(vb)
	var sfx_t := Button.new()
	sfx_t.text = "音效：開啟" if AudioManager.is_sfx_enabled() else "音效：靜音"
	sfx_t.custom_minimum_size = Vector2(150, 48)
	sfx_t.pressed.connect(func() -> void:
		AudioManager.toggle_sfx()
		_open_settings_modal()
	)
	sfx_row.add_child(sfx_t)

	# BGM 列
	var bgm_row := HBoxContainer.new()
	bgm_row.add_theme_constant_override("separation", 10)
	vbox.add_child(bgm_row)
	var bgm_l := Label.new()
	bgm_l.text = "背景音樂 BGM（音量 %d%%）" % int(round(AudioManager.get_bgm_volume() * 100.0))
	bgm_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bgm_l.add_theme_font_size_override("font_size", 20)
	bgm_row.add_child(bgm_l)
	for delta_b: float in [-0.15, 0.15]:
		var db: float = delta_b
		var bb := Button.new()
		bb.text = "－" if db < 0.0 else "＋"
		bb.custom_minimum_size = Vector2(56, 48)
		bb.pressed.connect(func() -> void:
			AudioManager.set_bgm_volume(AudioManager.get_bgm_volume() + db)
			_open_settings_modal()
		)
		bgm_row.add_child(bb)
	var bgm_t := Button.new()
	bgm_t.text = "BGM：開啟" if AudioManager.is_bgm_enabled() else "BGM：靜音"
	bgm_t.custom_minimum_size = Vector2(150, 48)
	bgm_t.pressed.connect(func() -> void:
		AudioManager.toggle_bgm()
		_open_settings_modal()
	)
	bgm_row.add_child(bgm_t)

	# 預設戰鬥演出倍速
	var spd_row := HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 10)
	vbox.add_child(spd_row)
	var cur_spd: int = AudioManager.get_default_combat_speed()
	var spd_l := Label.new()
	spd_l.text = "預設戰鬥演出倍速（新存檔與戰鬥共用）"
	spd_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_l.add_theme_font_size_override("font_size", 20)
	spd_row.add_child(spd_l)
	var spd_b := Button.new()
	spd_b.text = "⚡ 2× 疾速" if cur_spd >= 2 else "⚡ 1× 標準"
	spd_b.custom_minimum_size = Vector2(170, 48)
	spd_b.modulate = Color(1.0, 0.88, 0.45) if cur_spd >= 2 else Color(1, 1, 1)
	spd_b.pressed.connect(func() -> void:
		AudioManager.set_default_combat_speed(1 if cur_spd >= 2 else 2)
		AudioManager.play("tap")
		_open_settings_modal()
	)
	spd_row.add_child(spd_b)

	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 16)
	note.modulate = Color(0.76, 0.82, 0.88)
	note.text = "提示：所有設定會即時寫入本機設定檔（user://settings.json），於三個存檔槽之間共享。"
	vbox.add_child(note)
