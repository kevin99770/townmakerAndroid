extends Control
## 全螢幕家園介面：上方浮動資源列、等級與系統設定、點擊地圖建築進入功能、鋪路／拆路、市民房屋居民系統、縮放平移。
const HomelandCanvasRef = preload("res://scripts/world/homeland_canvas.gd")
const HomelandModalsRef = preload("res://scripts/ui/homeland_modals.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")
const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")
const EnvCalcRef = preload("res://scripts/core/environment_calc.gd")
const RealmMapDeviceRef = preload("res://scripts/core/realm_map_device.gd")
const TouchScrollContainerRef = preload("res://scripts/ui/touch_scroll_container.gd")

var canvas: HomelandCanvasRef
var modals: HomelandModalsRef
var top_margin: MarginContainer
var br_anchor: MarginContainer
var drawer_margin: MarginContainer
var icon_count_labels: Dictionary = {}
var env_badge: PanelContainer
var env_summary_label: Label
var zoom_label: Label
var rot_label: Label
var xray_btn: Button
var toast_panel: PanelContainer
var toast_label: Label
var toast_timer: Timer
var build_drawer: PanelContainer
var build_toggle_btn: Button
var sfx_btn: Button
var bgm_btn: Button
var gems_label: Label
var cosmetics_quick_btn: Button
var ach_btn: Button
var bounty_btn: Button
var realm_nav_btn: Button
var tool_buttons: Dictionary = {}
var tutorial_banner: PanelContainer
var tutorial_title_lbl: Label
var tutorial_desc_lbl: Label
var tutorial_action_btn: Button

var build_mode: bool = false
var selected_map_mods: Array[String] = []
var selected_realm_start_floor: int = 1
var selected_id: String = "env_fire_crystal"
var remove_mode: bool = false
var flip_mode: bool = false
var road_mode: String = "" # "", "paint", "erase"


func _ready() -> void:
	GameState.ensure_starter_homeland_buildings()
	AudioManager.play_bgm("homeland")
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
		var rs: Dictionary = SceneRouter.last_realm_summary.duplicate(true)
		SceneRouter.last_realm_summary = {}
		_open_realm_run_summary_modal(rs)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		for mname: String in ["RealmRunSummaryModal", "RealmPreviewModal", "EnvPresetsModal"]:
			var m: Node = get_node_or_null(mname)
			if m != null:
				m.queue_free()
				return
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
	canvas.building_moved.connect(_on_building_moved)
	canvas.zoom_changed.connect(func(z: float) -> void:
		if zoom_label != null:
			zoom_label.text = "%d%%" % int(round(z * 100.0))
	)
	canvas.rotation_changed.connect(func(rot: int) -> void:
		if rot_label != null:
			rot_label.text = "%d°" % (rot * 90)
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

	var gem_box := HBoxContainer.new()
	gem_box.add_theme_constant_override("separation", 4)
	var gem_icon := Label.new()
	gem_icon.text = "💎"
	gem_icon.add_theme_font_size_override("font_size", 20)
	gem_box.add_child(gem_icon)
	gems_label = Label.new()
	gems_label.add_theme_font_size_override("font_size", 20)
	gems_label.modulate = Color(0.56, 0.94, 1.0)
	gems_label.text = "0"
	gem_box.add_child(gems_label)
	res_hbox.add_child(gem_box)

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
	tower_btn.custom_minimum_size = Vector2(84, 46)
	tower_btn.pressed.connect(func() -> void:
		AudioManager.play("door")
		SceneRouter.go_to_tower()
	)
	nav_row.add_child(tower_btn)

	realm_nav_btn = Button.new()
	realm_nav_btn.text = "秘境"
	realm_nav_btn.custom_minimum_size = Vector2(92, 46)
	realm_nav_btn.pressed.connect(func() -> void:
		if not GameState.is_realm_unlocked():
			AudioManager.play("error")
			var max_f: int = int(GameState.tower.get("unlocked_max_floor", 1))
			_show_toast("🔒 隨機秘境需先通關固定主塔 20F（擊敗穹岩古王）才解鎖！目前最高：%dF / 20F" % max_f, 4.2)
			return
		AudioManager.play("tap")
		_open_realm_preview_modal()
	)
	nav_row.add_child(realm_nav_btn)

	var overview_btn := Button.new()
	overview_btn.text = "🏘領地"
	overview_btn.custom_minimum_size = Vector2(90, 46)
	overview_btn.modulate = Color(0.88, 0.98, 0.84)
	overview_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		modals.open_tab("overview")
	)
	nav_row.add_child(overview_btn)

	var codex_btn := Button.new()
	codex_btn.text = "圖鑑"
	codex_btn.custom_minimum_size = Vector2(74, 46)
	codex_btn.pressed.connect(func() -> void:
		modals.open_tab("codex")
	)
	nav_row.add_child(codex_btn)

	ach_btn = Button.new()
	ach_btn.text = "🏆成就"
	ach_btn.custom_minimum_size = Vector2(96, 46)
	ach_btn.pressed.connect(func() -> void:
		modals.open_tab("achievements")
	)
	nav_row.add_child(ach_btn)

	bounty_btn = Button.new()
	bounty_btn.text = "📜懸賞"
	bounty_btn.custom_minimum_size = Vector2(96, 46)
	bounty_btn.pressed.connect(func() -> void:
		modals.open_tab("bounties")
	)
	nav_row.add_child(bounty_btn)

	sfx_btn = Button.new()
	sfx_btn.text = "🔊" if AudioManager.is_sfx_enabled() else "🔇"
	sfx_btn.custom_minimum_size = Vector2(48, 46)
	sfx_btn.pressed.connect(func() -> void:
		var now_on: bool = AudioManager.toggle_sfx()
		sfx_btn.text = "🔊" if now_on else "🔇"
		_show_toast("音效已%s。" % ("開啟" if now_on else "靜音"), 1.8)
	)
	nav_row.add_child(sfx_btn)

	bgm_btn = Button.new()
	bgm_btn.text = "♪" if AudioManager.is_bgm_enabled() else "♪̶"
	bgm_btn.custom_minimum_size = Vector2(48, 46)
	bgm_btn.pressed.connect(func() -> void:
		var now_on: bool = AudioManager.toggle_bgm()
		bgm_btn.text = "♪" if now_on else "♪̶"
		_show_toast("背景音樂已%s。" % ("開啟" if now_on else "靜音"), 1.8)
	)
	nav_row.add_child(bgm_btn)

	var stats_btn := Button.new()
	stats_btn.text = "屬性"
	stats_btn.custom_minimum_size = Vector2(76, 46)
	stats_btn.pressed.connect(func() -> void:
		modals.open_tab("stats")
	)
	nav_row.add_child(stats_btn)

	var settings_btn := Button.new()
	settings_btn.text = "設定"
	settings_btn.custom_minimum_size = Vector2(76, 46)
	settings_btn.pressed.connect(func() -> void:
		modals.open_tab("settings")
	)
	nav_row.add_child(settings_btn)

	# 左上資源列正下方的精簡狀態膠囊（等級/繁榮度/主塔進度/居民人數/秘境環境強度）
	env_badge = PanelContainer.new()
	env_badge.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.78, 14, 14, 7))
	env_badge.position = Vector2(24, 86)
	env_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(env_badge)

	env_summary_label = Label.new()
	env_summary_label.add_theme_font_size_override("font_size", 16)
	env_summary_label.modulate = Color(0.95, 0.94, 0.80)
	env_badge.add_child(env_summary_label)

	# 漸進式 8 階段「冒險引導條」（不遮擋建造抽屜，支援一鍵前往／領取獎勵／暫時隱藏）
	tutorial_banner = PanelContainer.new()
	tutorial_banner.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.98, 0.84, 0.42, 0.92), 0.90, 18, 10))
	tutorial_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tutorial_banner.offset_left = -430
	tutorial_banner.offset_right = 430
	tutorial_banner.offset_top = -124
	tutorial_banner.offset_bottom = -20
	add_child(tutorial_banner)

	var tut_row := HBoxContainer.new()
	tut_row.add_theme_constant_override("separation", 12)
	tutorial_banner.add_child(tut_row)

	var tut_txt_vb := VBoxContainer.new()
	tut_txt_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tut_txt_vb.add_theme_constant_override("separation", 3)
	tut_row.add_child(tut_txt_vb)

	tutorial_title_lbl = Label.new()
	tutorial_title_lbl.add_theme_font_size_override("font_size", 18)
	tutorial_title_lbl.modulate = Color(1.0, 0.92, 0.56)
	tut_txt_vb.add_child(tutorial_title_lbl)

	tutorial_desc_lbl = Label.new()
	tutorial_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tutorial_desc_lbl.add_theme_font_size_override("font_size", 15)
	tutorial_desc_lbl.modulate = Color(0.94, 0.95, 0.92)
	tut_txt_vb.add_child(tutorial_desc_lbl)

	tutorial_action_btn = Button.new()
	tutorial_action_btn.text = "前往 ▶"
	tutorial_action_btn.custom_minimum_size = Vector2(156, 52)
	tutorial_action_btn.pressed.connect(_on_tutorial_action_pressed)
	tut_row.add_child(tutorial_action_btn)

	var tut_hide := Button.new()
	tut_hide.text = "✕"
	tut_hide.custom_minimum_size = Vector2(44, 52)
	tut_hide.tooltip_text = "暫時隱藏冒險引導（可於「設定」重新開啟）"
	tut_hide.pressed.connect(func() -> void:
		AudioManager.play("tap")
		GameState.set_tutorial_hidden(true)
		SaveManager.save_game()
		_show_toast("已隱藏冒險引導條，隨時可於「設定」重新開啟。", 2.4)
	)
	tut_row.add_child(tut_hide)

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

	# 4. 右下角浮動控制群：視角旋轉＋透視＋縮放＋「外觀／拉霸／預設／建造模式」
	br_anchor = MarginContainer.new()
	br_anchor.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br_anchor.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	br_anchor.grow_vertical = Control.GROW_DIRECTION_BEGIN
	br_anchor.add_theme_constant_override("margin_right", 24)
	br_anchor.add_theme_constant_override("margin_bottom", 24)
	br_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(br_anchor)

	var br_vbox := VBoxContainer.new()
	br_vbox.add_theme_constant_override("separation", 8)
	br_vbox.alignment = BoxContainer.ALIGNMENT_END
	br_anchor.add_child(br_vbox)

	var view_panel := PanelContainer.new()
	view_panel.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.84, 16, 10, 7))
	br_vbox.add_child(view_panel)

	var view_row := HBoxContainer.new()
	view_row.add_theme_constant_override("separation", 6)
	view_panel.add_child(view_row)

	var rot_l_btn := Button.new()
	rot_l_btn.text = "⟲"
	rot_l_btn.custom_minimum_size = Vector2(52, 46)
	rot_l_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		var r: int = canvas.rotate_view(-1)
		_show_toast("家園視角已旋轉至 %d°" % (r * 90), 1.4)
	)
	view_row.add_child(rot_l_btn)

	rot_label = Label.new()
	rot_label.text = "0°"
	rot_label.custom_minimum_size = Vector2(52, 0)
	rot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rot_label.add_theme_font_size_override("font_size", 18)
	view_row.add_child(rot_label)

	var rot_r_btn := Button.new()
	rot_r_btn.text = "⟳"
	rot_r_btn.custom_minimum_size = Vector2(52, 46)
	rot_r_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		var r: int = canvas.rotate_view(1)
		_show_toast("家園視角已旋轉至 %d°" % (r * 90), 1.4)
	)
	view_row.add_child(rot_r_btn)

	xray_btn = Button.new()
	xray_btn.text = "透視"
	xray_btn.custom_minimum_size = Vector2(72, 46)
	xray_btn.pressed.connect(_toggle_xray_mode)
	view_row.add_child(xray_btn)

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

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	br_vbox.add_child(preset_row)

	cosmetics_quick_btn = Button.new()
	cosmetics_quick_btn.text = "外觀"
	cosmetics_quick_btn.custom_minimum_size = Vector2(84, 56)
	cosmetics_quick_btn.modulate = Color(0.62, 0.94, 1.0)
	cosmetics_quick_btn.pressed.connect(func() -> void:
		modals.open_tab("cosmetics")
	)
	preset_row.add_child(cosmetics_quick_btn)

	var slot_quick_btn := Button.new()
	slot_quick_btn.text = "拉霸"
	slot_quick_btn.custom_minimum_size = Vector2(78, 56)
	slot_quick_btn.modulate = Color(1.0, 0.88, 0.42)
	slot_quick_btn.pressed.connect(func() -> void:
		modals.open_tab("lucky_slot")
	)
	preset_row.add_child(slot_quick_btn)

	var preset_btn := Button.new()
	preset_btn.text = "預設"
	preset_btn.custom_minimum_size = Vector2(78, 56)
	preset_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		_open_presets_modal()
	)
	preset_row.add_child(preset_btn)

	build_toggle_btn = Button.new()
	build_toggle_btn.text = "建造模式"
	build_toggle_btn.custom_minimum_size = Vector2(142, 56)
	build_toggle_btn.pressed.connect(_toggle_build_mode)
	preset_row.add_child(build_toggle_btn)

	# 5. 底部可收合建造列（鋪路／拆路／翻轉建築／4 溫馨裝飾／市民房屋／拉霸攤／4 環境設施／4 主要建築／免費收回）
	drawer_margin = MarginContainer.new()
	drawer_margin.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	drawer_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	drawer_margin.add_theme_constant_override("margin_left", 24)
	drawer_margin.add_theme_constant_override("margin_right", 454)
	drawer_margin.add_theme_constant_override("margin_bottom", 24)
	drawer_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(drawer_margin)

	build_drawer = PanelContainer.new()
	build_drawer.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.92, 16, 14, 8))
	build_drawer.visible = false
	drawer_margin.add_child(build_drawer)

	var scroll: ScrollContainer = TouchScrollContainerRef.new()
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
		flip_mode = false
		road_mode = "paint"
		canvas.remove_mode = false
		canvas.flip_mode = false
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
		flip_mode = false
		road_mode = "erase"
		canvas.remove_mode = false
		canvas.flip_mode = false
		canvas.road_mode = "erase"
		_show_toast("拆路模式：點擊或滑動即可移除石板路（免費）")
		_highlight_tools()
	)
	palette.add_child(road_rm_btn)
	tool_buttons["__road_erase__"] = road_rm_btn

	var flip_btn := Button.new()
	flip_btn.text = "⇄ 翻轉\n建築朝向"
	flip_btn.custom_minimum_size = Vector2(124, 66)
	flip_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		remove_mode = false
		flip_mode = true
		road_mode = ""
		canvas.remove_mode = false
		canvas.flip_mode = true
		canvas.road_mode = ""
		_show_toast("翻轉模式：點擊已擺放的房屋或設施即可左右鏡像翻轉門面朝向（↙ ⇄ ↘）")
		_highlight_tools()
	)
	palette.add_child(flip_btn)
	tool_buttons["__flip__"] = flip_btn

	for bid: String in [
		"decor_flower_bed", "decor_lantern", "decor_fountain", "decor_bench",
		"citizen_house", "lucky_stall",
		"env_spirit_tree", "env_water_spring", "env_fire_crystal", "env_earth_pillar",
		"forge", "alchemy_lab", "shop_stall", "talent_monument"
	]:
		var b_def: Dictionary = DataDB.get_building(bid)
		var btn := Button.new()
		var b_tex: Texture2D = SpriteLibraryRef.get_building(bid)
		if b_tex != null:
			btn.icon = b_tex
			btn.expand_icon = true
		btn.custom_minimum_size = Vector2(146, 66)
		btn.pressed.connect(func() -> void:
			AudioManager.play("tap")
			remove_mode = false
			flip_mode = false
			road_mode = ""
			selected_id = bid
			canvas.remove_mode = false
			canvas.flip_mode = false
			canvas.road_mode = ""
			canvas.selected_building_id = bid
			var tag: String = "裝飾・繁榮+" + str(int(b_def.get("prosperity", 10))) if str(b_def.get("category", "")) == "decor" else str(b_def.get("name_zh", bid)).split("／")[0]
			_show_toast("選擇放置：【%s】（%s）" % [str(b_def.get("name_zh", bid)).split("／")[0], tag])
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
		flip_mode = false
		road_mode = ""
		canvas.remove_mode = true
		canvas.flip_mode = false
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


func _toggle_xray_mode() -> void:
	AudioManager.play("tap")
	var next_on: bool = not canvas.xray_mode
	canvas.set_xray_mode(next_on)
	if xray_btn != null:
		xray_btn.text = "透視開" if next_on else "透視"
		xray_btn.modulate = Color(0.55, 0.96, 1.0) if next_on else Color(1, 1, 1)
	_show_toast("透視模式已%s（%s）" % [
		"開啟" if next_on else "關閉",
		"建築與前排樹木半透明，方便看到後方格子" if next_on else "恢復正常建築顯示"
	], 2.2)


func _toggle_build_mode() -> void:
	AudioManager.play("tap")
	build_mode = not build_mode
	if not build_mode:
		road_mode = ""
		flip_mode = false
		canvas.road_mode = ""
		canvas.flip_mode = false
	build_drawer.visible = build_mode
	canvas.build_mode = build_mode
	canvas.remove_mode = remove_mode
	build_toggle_btn.text = "完成建造" if build_mode else "建造模式"
	build_toggle_btn.modulate = Color(1.0, 0.90, 0.52) if build_mode else Color(1, 1, 1)
	if build_mode:
		_show_toast("建造模式：點空地放置、直接拉動既有建築換位、點「翻轉建築」轉向，或用右下「⟲/⟳・透視」查看死角！")
	else:
		_show_toast("瀏覽模式：點擊功能建築進入面板，或點擊居民打招呼")
	_highlight_tools()
	_refresh_tutorial_banner()
	canvas.queue_redraw()


func _on_road_painted(cell: Vector2i) -> void:
	if not build_mode or road_mode.is_empty():
		return
	var enable: bool = (road_mode == "paint")
	if GameState.set_road(cell, enable):
		AudioManager.play("step")
		SaveManager.save_game()


func _on_building_moved(instance_id: String, new_cell: Vector2i) -> void:
	if not build_mode:
		return
	var reason: String = GameState.get_homeland_move_block_reason(instance_id, new_cell)
	if not reason.is_empty():
		AudioManager.play("error")
		match reason:
			"out_of_bounds":
				_show_toast("無法移到此處：超出中央可建造區邊界。")
			"occupied":
				_show_toast("無法移到此處：與其他建築或設施重疊。")
			_:
				_show_toast("無法移動此建築。")
		return
	if GameState.move_homeland_object(instance_id, new_cell):
		AudioManager.play("build")
		SaveManager.save_game()
		_show_toast("已移動建築位置！")
		_highlight_tools()


func _on_tile_clicked(cell: Vector2i) -> void:
	# 瀏覽模式：直接點擊功能建築（含市民房屋）進入對應面板，或點擊居民打招呼
	if not build_mode:
		var obj: Dictionary = GameState.get_homeland_object_at(cell)
		if obj.is_empty():
			var rid_near: String = canvas.find_resident_near_cell(cell)
			if not rid_near.is_empty():
				var r_def: Dictionary = DataDB.get_resident(rid_near)
				AudioManager.play("tap")
				_show_toast("【%s・%s】%s" % [str(r_def.get("name_zh", "")), str(r_def.get("role_zh", "")), str(r_def.get("greeting_zh", "你好呀！"))], 3.8)
			return
		var bid: String = str(obj.get("building_id", ""))
		var b_def: Dictionary = DataDB.get_building(bid)
		var feature: String = str(b_def.get("unlock_feature", ""))
		if not feature.is_empty():
			modals.open_tab(feature)
		elif str(b_def.get("category", "")) == "environment":
			AudioManager.play("tap")
			_show_toast("【%s】：秘境環境設施（可點「建造模式→收回建築」免費調整）" % str(b_def.get("name_zh", bid)))
		elif str(b_def.get("category", "")) == "decor":
			AudioManager.play("tap")
			_show_toast("【%s】：溫馨裝飾（繁榮度 +%d｜零秘境威脅）" % [str(b_def.get("name_zh", bid)), int(b_def.get("prosperity", 10))])
		return

	if not road_mode.is_empty():
		_on_road_painted(cell)
		return

	if flip_mode:
		var flip_res: Dictionary = GameState.toggle_homeland_object_flip_at(cell)
		if bool(flip_res.get("ok", false)):
			AudioManager.play("build")
			SaveManager.save_game()
			var fb_name: String = str(DataDB.get_building(str(flip_res.get("building_id", ""))).get("name_zh", "建築")).split("／")[0]
			var dir_tag: String = "↙ 左向" if bool(flip_res.get("flip_h", false)) else "↘ 右向"
			_show_toast("已翻轉【%s】朝向（%s）！" % [fb_name, dir_tag])
		else:
			AudioManager.play("error")
			_show_toast("該格沒有建築可翻轉。")
		return

	if remove_mode:
		if GameState.remove_homeland_object_at(cell):
			AudioManager.play("build")
			SaveManager.save_game()
			_show_toast("已免費收回，環境權重與繁榮度已重算。")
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


func _open_realm_preview_modal() -> void:
	var old_m: Node = get_node_or_null("RealmPreviewModal")
	if old_m != null:
		old_m.queue_free()

	GameState.recompute_env_weights()
	var weights: Dictionary = GameState.homeland.get("computed_env_weights", {})
	var env_calc := EnvCalcRef.new(DataDB.realm_rules)
	var rar_bonus: float = env_calc.get_rarity_bonus(weights) * 100.0
	var total_w: int = 0
	var dom_elem: String = "wood"
	var dom_w: int = -1
	for ek: String in ["wood", "water", "fire", "earth"]:
		var wv: int = int(weights.get(ek, 0))
		total_w += wv
		if wv > dom_w:
			dom_w = wv
			dom_elem = ek

	var prob_parts: PackedStringArray = []
	for ek2: String in ["wood", "water", "fire", "earth"]:
		var pct: int = int(round(float(weights.get(ek2, 0)) / float(total_w) * 100.0)) if total_w > 0 else 25
		prob_parts.append("%s %d%%" % [DataDB.get_element_display_name(ek2), pct])

	var dom_zh: String = DataDB.get_element_display_name(dom_elem)
	var weak_arr: Array = DataDB.get_element(dom_elem).get("weak_to", [])
	var counter_elem: String = str(weak_arr[0]) if not weak_arr.is_empty() else "physical"
	var counter_zh: String = DataDB.get_element_display_name(counter_elem)
	var elem_map: Dictionary = DataDB.realm_rules.get("reverse_drop", {}).get("element_material_map", {})
	var drop_names: PackedStringArray = []
	for ek3: String in ["wood", "water", "fire", "earth"]:
		if ek3 != dom_elem:
			drop_names.append(str(DataDB.get_item(str(elem_map.get(ek3, ""))).get("name_zh", ek3)))
	var excluded_zh: String = str(DataDB.get_item(str(elem_map.get(dom_elem, ""))).get("name_zh", dom_zh + "碎片"))

	var has_counter_skill: bool = false
	for sid: String in GameState.get_combat_skill_bar():
		if str(DataDB.get_skill(sid).get("element", "")) == counter_elem:
			has_counter_skill = true

	if not GameState.is_realm_unlocked():
		AudioManager.play("error")
		var max_f_lock: int = int(GameState.tower.get("unlocked_max_floor", 1))
		_show_toast("🔒 隨機秘境需先通關固定主塔 20F（擊敗穹岩古王）才解鎖！目前最高：%dF / 20F" % max_f_lock, 4.2)
		return

	var layer := CanvasLayer.new()
	layer.name = "RealmPreviewModal"
	layer.layer = 20
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.04, 0.03, 0.07, 0.78)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(margin)
	UIThemeHelperRef.apply_safe_margins(margin, 140, 46, 140, 46)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.96, 18, 26, 20))
	margin.add_child(card)

	var outer_vb := VBoxContainer.new()
	outer_vb.add_theme_constant_override("separation", 10)
	card.add_child(outer_vb)

	var t_lbl := Label.new()
	t_lbl.text = "隨機秘境 — 起始層檢查點、環境威脅與逆向掉落預覽"
	t_lbl.add_theme_font_size_override("font_size", 26)
	t_lbl.modulate = Color(1.0, 0.90, 0.52)
	outer_vb.add_child(t_lbl)

	var scroll := TouchScrollContainerRef.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vb.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)

	# ── 起始層數檢查點選擇列（1F / 5F / 10F / 15F / 20F… 依歷史最高層每 5 層解鎖） ──
	selected_realm_start_floor = GameState.sanitize_realm_start_floor(selected_realm_start_floor)
	var avail_starts: Array[int] = GameState.get_available_realm_start_floors()
	var next_cp: int = GameState.get_next_realm_checkpoint_floor()
	var best_r: int = GameState.get_best_realm_floor()
	var f_scale_cfg: Dictionary = DataDB.realm_rules.get("floor_scaling", {})
	var est_hp_m: float = float(f_scale_cfg.get("base_hp_mult", 1.40)) * (1.0 + float(selected_realm_start_floor - 1) * float(f_scale_cfg.get("enemy_hp_per_floor", 0.22)))
	var est_atk_m: float = float(f_scale_cfg.get("base_atk_mult", 1.32)) * (1.0 + float(selected_realm_start_floor - 1) * float(f_scale_cfg.get("enemy_atk_per_floor", 0.16)))

	var cp_card := PanelContainer.new()
	cp_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.56, 0.88, 1.0, 0.82), 0.84, 14, 10))
	vbox.add_child(cp_card)
	var cp_vb := VBoxContainer.new()
	cp_vb.add_theme_constant_override("separation", 8)
	cp_card.add_child(cp_vb)

	var cp_hdr := Label.new()
	cp_hdr.add_theme_font_size_override("font_size", 18)
	cp_hdr.modulate = Color(0.76, 0.94, 1.0)
	cp_hdr.text = "【起始層數檢查點】（歷史最高：%s｜目前起跳：%dF｜預估怪 HP×%.2f・攻×%.2f｜掉裝基礎 iLv.%d）" % [
		("%dF" % best_r) if best_r > 0 else "首次挑戰",
		selected_realm_start_floor, est_hp_m, est_atk_m, selected_realm_start_floor
	]
	cp_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cp_vb.add_child(cp_hdr)

	var cp_row := HFlowContainer.new()
	cp_row.add_theme_constant_override("h_separation", 8)
	cp_row.add_theme_constant_override("v_separation", 6)
	cp_vb.add_child(cp_row)
	for fl_opt: int in avail_starts:
		var target_fl: int = fl_opt
		var fb := Button.new()
		var is_sel_fl: bool = (target_fl == selected_realm_start_floor)
		fb.text = ("▶ %dF 起跳" % target_fl) if is_sel_fl else ("%dF" % target_fl)
		fb.custom_minimum_size = Vector2(108 if is_sel_fl else 78, 42)
		if is_sel_fl:
			fb.modulate = Color(1.0, 0.90, 0.45)
		fb.pressed.connect(func() -> void:
			selected_realm_start_floor = target_fl
			AudioManager.play("tap")
			layer.queue_free()
			_open_realm_preview_modal()
		)
		cp_row.add_child(fb)

	var next_cp_btn := Button.new()
	next_cp_btn.text = "🔒 %dF（曾達 %dF 解鎖）" % [next_cp, next_cp]
	next_cp_btn.custom_minimum_size = Vector2(210, 42)
	next_cp_btn.disabled = true
	cp_row.add_child(next_cp_btn)

	var active_cnt: int = 0
	for ek4: String in ["wood", "water", "fire", "earth"]:
		if int(weights.get(ek4, 0)) > 0:
			active_cnt += 1
	var dual_rules: Dictionary = DataDB.get_dual_element_rules()
	var dual_note: String = ""
	if active_cnt >= 2:
		dual_note = "\n【混搭雙屬性菁英】偵測到 %d 種環境權重 → 菁英 %d%%／小黃王 %d%% 雙屬性強化（排除 2 種碎片，掉落 ×%.2f、掉裝 +%d%%、稀有 +%d%%）！" % [
			active_cnt,
			int(round(float(dual_rules.get("elite_chance", 0.45)) * 100.0)),
			int(round(float(dual_rules.get("gold_boss_chance", 0.65)) * 100.0)),
			float(dual_rules.get("drop_bonus_mult", 1.35)),
			int(round(float(dual_rules.get("equip_drop_bonus", 0.10)) * 100.0)),
			int(round(float(dual_rules.get("rarity_bonus", 0.15)) * 100.0))
		]

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 17)
	body.text = (
		"當前家園權重：木 %d｜水 %d｜火 %d｜土 %d（稀有度加成 +%.0f%%）\n"
		+ "預估強化屬性分布：%s\n"
		+ "主要威脅：【%s】強化怪（建議攜帶【%s】屬性克制技能：%s）\n"
		+ "【逆向掉落】打強化【%s】怪 → ✖ 排除 %s　｜　✔ 平均掉落 %s%s"
	) % [
		int(weights.get("wood", 0)), int(weights.get("water", 0)), int(weights.get("fire", 0)), int(weights.get("earth", 0)),
		rar_bonus,
		"、".join(prob_parts),
		dom_zh, counter_zh,
		"已配備 ✓" if has_counter_skill else "尚未配備！建議去天賦石碑調整",
		dom_zh, excluded_zh, "、".join(drop_names),
		dual_note
	]
	vbox.add_child(body)

	# 一鍵套用已存環境預設
	var presets: Array = GameState.homeland.get("env_presets", [])
	var pr_row := HFlowContainer.new()
	pr_row.add_theme_constant_override("h_separation", 8)
	pr_row.add_theme_constant_override("v_separation", 6)
	vbox.add_child(pr_row)
	var pr_lbl := Label.new()
	pr_lbl.text = "快速切換預設："
	pr_lbl.add_theme_font_size_override("font_size", 17)
	pr_row.add_child(pr_lbl)
	var any_preset: bool = false
	for si in range(min(3, presets.size())):
		var p_idx: int = si
		var pd: Dictionary = presets[p_idx] if typeof(presets[p_idx]) == TYPE_DICTIONARY else {}
		if pd.is_empty():
			continue
		any_preset = true
		var pb := Button.new()
		pb.text = "預設%d：%s" % [p_idx + 1, str(pd.get("name", ""))]
		pb.custom_minimum_size = Vector2(156, 40)
		pb.pressed.connect(func() -> void:
			GameState.apply_env_preset(p_idx)
			SaveManager.save_game()
			AudioManager.play("build")
			layer.queue_free()
			_open_realm_preview_modal()
		)
		pr_row.add_child(pb)
	if not any_preset:
		var none_p := Label.new()
		none_p.text = "尚未儲存（可點家園右下「預設」儲存佈局）"
		none_p.modulate = Color(0.76, 0.78, 0.82)
		none_p.add_theme_font_size_override("font_size", 16)
		pr_row.add_child(none_p)

	# 地圖裝置詞條（最多選 2 項，可免費挑戰或投入材料拉高風險與獎勵）
	selected_map_mods = RealmMapDeviceRef.sanitize_selected_ids(DataDB.realm_rules, selected_map_mods)
	var max_mods: int = RealmMapDeviceRef.get_max_active(DataDB.realm_rules)
	var mod_hdr := Label.new()
	mod_hdr.text = "【地圖裝置詞條（已選 %d / %d）】" % [selected_map_mods.size(), max_mods]
	mod_hdr.add_theme_font_size_override("font_size", 18)
	mod_hdr.modulate = Color(0.78, 0.90, 1.0)
	vbox.add_child(mod_hdr)

	var mod_grid := GridContainer.new()
	mod_grid.columns = 2
	mod_grid.add_theme_constant_override("h_separation", 8)
	mod_grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(mod_grid)

	for m_def: Dictionary in RealmMapDeviceRef.get_modifiers(DataDB.realm_rules):
		var mid: String = str(m_def.get("id", ""))
		var is_on: bool = selected_map_mods.has(mid)
		var m_cost: Dictionary = m_def.get("cost", {})
		var cost_txt: String = "免費" if m_cost.is_empty() else DataDB.format_materials(m_cost)
		var m_col := Color(str(m_def.get("color_hex", "#FFD54F")))
		var mb := Button.new()
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(360, 56)
		mb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		mb.text = "%s %s（%s）\n%s" % ["☑" if is_on else "☐", str(m_def.get("name_zh", mid)), cost_txt, str(m_def.get("desc", ""))]
		mb.add_theme_font_size_override("font_size", 14)
		var m_style := StyleBoxFlat.new()
		m_style.bg_color = Color(m_col.r * 0.24 + 0.08, m_col.g * 0.22 + 0.07, m_col.b * 0.24 + 0.09, 0.94) if is_on else Color(0.11, 0.10, 0.16, 0.86)
		m_style.border_color = m_col if is_on else Color(0.45, 0.44, 0.50, 0.72)
		m_style.set_border_width_all(3 if is_on else 1)
		m_style.set_corner_radius_all(8)
		m_style.content_margin_left = 10
		m_style.content_margin_right = 10
		m_style.content_margin_top = 6
		m_style.content_margin_bottom = 6
		for sn: String in ["normal", "hover", "pressed", "focus"]:
			mb.add_theme_stylebox_override(sn, m_style)
		mb.pressed.connect(func() -> void:
			AudioManager.play("tap")
			if selected_map_mods.has(mid):
				selected_map_mods.erase(mid)
			else:
				if selected_map_mods.size() >= max_mods:
					selected_map_mods.pop_front()
				selected_map_mods.append(mid)
			layer.queue_free()
			_open_realm_preview_modal()
		)
		mod_grid.add_child(mb)

	var total_mod_cost: Dictionary = RealmMapDeviceRef.aggregate_cost(DataDB.realm_rules, selected_map_mods)
	var can_afford_mods: bool = total_mod_cost.is_empty() or GameState.has_materials(total_mod_cost)
	var mod_sum_lbl := Label.new()
	mod_sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mod_sum_lbl.add_theme_font_size_override("font_size", 16)
	var mod_names: String = RealmMapDeviceRef.format_mod_names(DataDB.realm_rules, selected_map_mods)
	var cost_note: String = "免費" if total_mod_cost.is_empty() else DataDB.format_materials(total_mod_cost)
	mod_sum_lbl.text = "已啟用：%s｜入場消耗：%s%s" % [mod_names, cost_note, "" if can_afford_mods else "（材料不足！）"]
	mod_sum_lbl.modulate = Color(1.0, 0.56, 0.52) if not can_afford_mods else Color(0.95, 0.88, 0.56)
	outer_vb.add_child(mod_sum_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 14)
	outer_vb.add_child(btn_row)

	var cancel_btn := Button.new()
	cancel_btn.text = "返回家園"
	cancel_btn.custom_minimum_size = Vector2(140, 50)
	cancel_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	btn_row.add_child(cancel_btn)

	var go_btn := Button.new()
	go_btn.text = ("從 %dF 踏入秘境！" % selected_realm_start_floor) if can_afford_mods else "材料不足"
	go_btn.custom_minimum_size = Vector2(210, 50)
	go_btn.disabled = not can_afford_mods
	go_btn.modulate = Color(1.0, 0.88, 0.45) if can_afford_mods else Color(1, 1, 1)
	go_btn.pressed.connect(func() -> void:
		var chosen_mods: Array[String] = RealmMapDeviceRef.sanitize_selected_ids(DataDB.realm_rules, selected_map_mods)
		var entry_cost: Dictionary = RealmMapDeviceRef.aggregate_cost(DataDB.realm_rules, chosen_mods)
		if not entry_cost.is_empty() and not GameState.spend_materials(entry_cost):
			AudioManager.play("error")
			return
		AudioManager.play("door")
		layer.queue_free()
		SceneRouter.enter_new_realm(0, chosen_mods, selected_realm_start_floor)
	)
	btn_row.add_child(go_btn)


func _open_presets_modal() -> void:
	var old_m: Node = get_node_or_null("EnvPresetsModal")
	if old_m != null:
		old_m.queue_free()

	var layer := CanvasLayer.new()
	layer.name = "EnvPresetsModal"
	layer.layer = 20
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.04, 0.03, 0.07, 0.74)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(680, 360)
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.96, 18, 24, 20))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title := Label.new()
	title.text = "家園環境配置預設（僅切換木水火土環境設施）"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 24)
	title.modulate = Color(1.0, 0.90, 0.56)
	hdr.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "關閉"
	close_btn.custom_minimum_size = Vector2(100, 44)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	hdr.add_child(close_btn)

	var cur_w: Dictionary = GameState.homeland.get("computed_env_weights", {})
	var info := Label.new()
	info.text = "目前場上權重：木%d 水%d 火%d 土%d（切換預設不會動到功能建築、市民房屋、裝飾與道路）" % [
		int(cur_w.get("wood", 0)), int(cur_w.get("water", 0)), int(cur_w.get("fire", 0)), int(cur_w.get("earth", 0))
	]
	info.add_theme_font_size_override("font_size", 17)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(info)

	var presets: Array = GameState.homeland.get("env_presets", [])
	for si in range(3):
		var slot_i: int = si
		var pd: Dictionary = presets[slot_i] if (slot_i < presets.size() and typeof(presets[slot_i]) == TYPE_DICTIONARY) else {}
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		vbox.add_child(row)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 19)
		if pd.is_empty():
			lbl.text = "槽位 %d：（空）" % (slot_i + 1)
		else:
			lbl.text = "槽位 %d：%s（%d 件設施）" % [slot_i + 1, str(pd.get("name", "")), (pd.get("objects", []) as Array).size()]
		row.add_child(lbl)

		var save_b := Button.new()
		save_b.text = "儲存當前"
		save_b.custom_minimum_size = Vector2(118, 44)
		save_b.pressed.connect(func() -> void:
			GameState.save_env_preset(slot_i)
			SaveManager.save_game()
			AudioManager.play("coin")
			_show_toast("已儲存至環境預設槽 %d！" % (slot_i + 1))
			layer.queue_free()
			_open_presets_modal()
		)
		row.add_child(save_b)

		var apply_b := Button.new()
		apply_b.text = "套用"
		apply_b.custom_minimum_size = Vector2(92, 44)
		apply_b.disabled = pd.is_empty()
		apply_b.pressed.connect(func() -> void:
			var res: Dictionary = GameState.apply_env_preset(slot_i)
			SaveManager.save_game()
			AudioManager.play("build")
			_show_toast("已套用預設槽 %d（擺放 %d 件，略過衝突 %d 件）" % [slot_i + 1, int(res["placed"]), int(res["skipped"])])
			layer.queue_free()
		)
		row.add_child(apply_b)

		var clr_b := Button.new()
		clr_b.text = "清除"
		clr_b.custom_minimum_size = Vector2(78, 44)
		clr_b.disabled = pd.is_empty()
		clr_b.pressed.connect(func() -> void:
			GameState.clear_env_preset(slot_i)
			SaveManager.save_game()
			AudioManager.play("tap")
			layer.queue_free()
			_open_presets_modal()
		)
		row.add_child(clr_b)


func _highlight_tools() -> void:
	for k: String in tool_buttons.keys():
		var btn: Button = tool_buttons[k]
		if k == "__remove__":
			btn.modulate = Color(1.0, 0.72, 0.62) if (remove_mode and not flip_mode and road_mode.is_empty()) else Color(1, 1, 1)
			continue
		if k == "__flip__":
			btn.modulate = Color(0.55, 0.96, 1.0) if (flip_mode and road_mode.is_empty()) else Color(1, 1, 1)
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
		var active: bool = (not remove_mode and not flip_mode and road_mode.is_empty() and k == selected_id)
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

	if gems_label != null:
		gems_label.text = str(GameState.get_gems())
	if cosmetics_quick_btn != null:
		var claimable_cnt: int = GameState.get_claimable_prosperity_milestones().size()
		cosmetics_quick_btn.text = ("外觀★%d" % claimable_cnt) if claimable_cnt > 0 else "外觀"
		cosmetics_quick_btn.modulate = Color(1.0, 0.92, 0.44) if claimable_cnt > 0 else Color(0.62, 0.94, 1.0)
	if ach_btn != null:
		var ach_claim_cnt: int = GameState.get_claimable_achievement_count()
		ach_btn.text = ("🏆成就(%d)" % ach_claim_cnt) if ach_claim_cnt > 0 else "🏆成就"
		ach_btn.modulate = Color(1.0, 0.90, 0.42) if ach_claim_cnt > 0 else Color(1, 1, 1)
	if bounty_btn != null:
		var bty_claim_cnt: int = GameState.get_claimable_bounty_count()
		bounty_btn.text = ("📜懸賞(%d)" % bty_claim_cnt) if bty_claim_cnt > 0 else "📜懸賞"
		bounty_btn.modulate = Color(0.58, 0.98, 0.78) if bty_claim_cnt > 0 else Color(1, 1, 1)
	if realm_nav_btn != null:
		var r_open: bool = GameState.is_realm_unlocked()
		realm_nav_btn.text = "秘境" if r_open else "🔒秘境"
		realm_nav_btn.modulate = Color(0.84, 0.96, 1.0) if r_open else Color(0.72, 0.72, 0.80)

	if sfx_btn != null:
		sfx_btn.text = "🔊" if AudioManager.is_sfx_enabled() else "🔇"
	if bgm_btn != null:
		bgm_btn.text = "♪" if AudioManager.is_bgm_enabled() else "♪̶"

	if env_summary_label != null:
		var lv: int = int(GameState.player.get("level", 1))
		var res_count: int = (GameState.player.get("residents", []) as Array).size()
		var res_cap: int = GameState.get_housing_capacity()
		var pros: Dictionary = GameState.compute_homeland_prosperity()
		var exp_d: Dictionary = GameState.homeland.get("expedition", {})
		var exp_note: String = ""
		if not exp_d.is_empty():
			exp_note = " ｜ 委託 %d/%d" % [int(exp_d.get("progress", 0)), int(exp_d.get("required", 1))]
		var realm_tag: String = ("秘境 木%d 水%d 火%d 土%d" % [
			int(weights.get("wood", 0)), int(weights.get("water", 0)),
			int(weights.get("fire", 0)), int(weights.get("earth", 0))
		]) if GameState.is_realm_unlocked() else "秘境待通關20F解鎖"
		env_summary_label.text = "Lv.%d｜繁榮 %d（%s）｜居民 %d/%d%s｜主塔 %dF｜%s" % [
			lv,
			int(pros["score"]), str(pros["rank_zh"]),
			res_count, res_cap, exp_note,
			int(GameState.tower.get("current_floor", 1)),
			realm_tag
		]
	_refresh_tutorial_banner()
	_highlight_tools()
	canvas.queue_redraw()


func _refresh_tutorial_banner() -> void:
	if tutorial_banner == null or tutorial_title_lbl == null or tutorial_desc_lbl == null or tutorial_action_btn == null:
		return
	var st: Dictionary = GameState.get_tutorial_status()
	var cur: Dictionary = st.get("current_step", {})
	if build_mode or bool(st.get("hidden", false)) or bool(st.get("all_completed", false)) or cur.is_empty():
		tutorial_banner.visible = false
		return
	tutorial_banner.visible = true
	var st_def: Dictionary = cur.get("def", {})
	var order_i: int = int(cur.get("order", 1))
	var total_n: int = int(st.get("total_steps", 8))
	var is_claimable: bool = bool(cur.get("claimable", false))
	var prog_txt: String = "%d/%d" % [int(cur.get("current", 0)), int(cur.get("target", 1))]
	tutorial_title_lbl.text = "🧭 冒險引導 %d/%d：%s（%s）%s" % [
		order_i, total_n,
		str(st_def.get("title_zh", "")),
		"已達成！" if is_claimable else prog_txt,
		"  ✨ 可領獎" if is_claimable else ""
	]
	tutorial_title_lbl.modulate = Color(0.66, 1.0, 0.72) if is_claimable else Color(1.0, 0.92, 0.56)
	tutorial_desc_lbl.text = "%s\n💡 %s" % [str(st_def.get("desc_zh", "")), str(st_def.get("tip_zh", ""))]
	if is_claimable:
		tutorial_action_btn.text = "🎁 領取獎勵"
		tutorial_action_btn.modulate = Color(0.66, 1.0, 0.72)
	else:
		tutorial_action_btn.text = str(st_def.get("action_label_zh", "前往")) + " ▶"
		tutorial_action_btn.modulate = Color(1.0, 0.92, 0.56)


func _on_tutorial_action_pressed() -> void:
	var st: Dictionary = GameState.get_tutorial_status()
	var cur: Dictionary = st.get("current_step", {})
	if cur.is_empty():
		_refresh_tutorial_banner()
		return
	var sid: String = str(cur.get("id", ""))
	if bool(cur.get("claimable", false)):
		var res: Dictionary = GameState.claim_tutorial_step(sid)
		if bool(res.get("ok", false)):
			SaveManager.save_game()
			AudioManager.play("level_up")
			var post_st: Dictionary = GameState.get_tutorial_status()
			if bool(post_st.get("all_completed", false)):
				_show_toast("🎓 恭喜完成全部 8 階段冒險引導！獲得：%s" % str(res.get("reward_text", "")), 4.5)
			else:
				_show_toast("🎁 完成引導【%s】！獲得：%s" % [str(res.get("title_zh", "")), str(res.get("reward_text", ""))], 3.8)
			_refresh()
		else:
			AudioManager.play("error")
		return

	var st_def: Dictionary = cur.get("def", {})
	var act_type: String = str(st_def.get("action_type", ""))
	var act_target: String = str(st_def.get("action_target", ""))
	match act_type:
		"open_tab":
			modals.open_tab(act_target)
		"go_tower":
			AudioManager.play("door")
			SceneRouter.go_to_tower()
		"toggle_build":
			if not build_mode:
				_toggle_build_mode()
		"open_realm":
			if GameState.is_realm_unlocked():
				AudioManager.play("tap")
				_open_realm_preview_modal()
			else:
				AudioManager.play("error")
				_show_toast("🔒 請先征服固定主塔 20F（擊敗穹岩古王）後再進入隨機秘境！", 3.8)
		_:
			AudioManager.play("tap")


func _on_transition_blocked(reason: String) -> void:
	AudioManager.play("error")
	_show_toast("切換被阻擋：%s" % reason)


func _open_realm_run_summary_modal(rs: Dictionary) -> void:
	var old_m: Node = get_node_or_null("RealmRunSummaryModal")
	if old_m != null:
		old_m.queue_free()

	var exit_type: String = str(rs.get("exit_type", "retreat"))
	var is_clear: bool = (exit_type == "clear")
	var is_death: bool = (exit_type == "death")
	var run_stats: Dictionary = rs.get("run_stats", {})
	var is_new_rec: bool = bool(rs.get("is_new_floor_record", false))

	var layer := CanvasLayer.new()
	layer.name = "RealmRunSummaryModal"
	layer.layer = 26
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.03, 0.03, 0.07, 0.80)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 190)
	margin.add_theme_constant_override("margin_right", 190)
	margin.add_theme_constant_override("margin_top", 70)
	margin.add_theme_constant_override("margin_bottom", 70)
	layer.add_child(margin)
	UIThemeHelperRef.apply_safe_margins(margin, 190, 70, 190, 70)

	var border_col: Color = Color(1.0, 0.86, 0.36, 0.96) if is_clear else (Color(0.96, 0.40, 0.36, 0.96) if is_death else Color(0.56, 0.86, 1.0, 0.94))
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(border_col, 0.96, 26, 20))
	margin.add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	frame.add_child(vbox)

	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.modulate = border_col.lightened(0.15)
	var outcome_zh: String = "🏆 秘境凱旋通關！" if is_clear else ("💀 秘境力竭陣亡" if is_death else "🏃 秘境戰術撤退")
	title.text = "%s%s" % [outcome_zh, "  ✨ 新紀錄！" if is_new_rec else ""]
	vbox.add_child(title)

	var sub := Label.new()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	sub.modulate = Color(0.86, 0.90, 0.96)
	var ret_pct: int = int(round(float(rs.get("material_ratio", 0.0)) * 100.0))
	var eq_rule_zh: String = "裝備與功能卡 100% 帶回" if not is_death else "本次未帶出之新裝備與功能卡已遺失"
	sub.text = "結算規則：材料保留 %d%%｜%s" % [ret_pct, eq_rule_zh]
	vbox.add_child(sub)

	var scroll: ScrollContainer = TouchScrollContainerRef.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)

	# 單局數據卡
	var stat_card := PanelContainer.new()
	stat_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.62, 0.72, 0.88, 0.65), 0.76, 16, 10))
	content.add_child(stat_card)
	var stat_lbl := Label.new()
	stat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stat_lbl.add_theme_font_size_override("font_size", 18)
	stat_lbl.modulate = Color(0.95, 0.96, 0.90)
	var mods_arr: Array = run_stats.get("map_mod_names", [])
	var mods_str: String = "、".join(PackedStringArray(mods_arr)) if not mods_arr.is_empty() else "無（標準秘境）"
	var boons_arr: Array = run_stats.get("boon_names", [])
	var boons_n: int = int(run_stats.get("boons_picked", boons_arr.size()))
	var boons_line: String = ("\n本局聖印（%d 張）：%s" % [boons_n, "、".join(PackedStringArray(boons_arr)) if not boons_arr.is_empty() else ("已選 %d 張" % boons_n)]) if boons_n > 0 else ""
	stat_lbl.text = (
		"【本次秘境戰績】\n"
		+ "抵達最深層：%dF（通關層數 %d）｜總回合：%d\n"
		+ "擊殺怪物：%d 隻（藍菁英 %d｜小黃王 %d）\n"
		+ "奇遇事件：%d 次｜開啟寶箱：%d 個\n"
		+ "累計獲得：EXP +%d｜星鑽 +%d｜詞條：%s%s"
	) % [
		int(run_stats.get("max_floor_reached", 1)),
		int(run_stats.get("floors_cleared", 0)),
		int(run_stats.get("turns_taken", 0)),
		int(run_stats.get("kills", 0)),
		int(run_stats.get("elites_slain", 0)),
		int(run_stats.get("gold_bosses_slain", 0)),
		int(run_stats.get("events_resolved", 0)),
		int(run_stats.get("chests_opened", 0)),
		int(run_stats.get("exp_earned", 0)),
		int(run_stats.get("gems_earned", 0)),
		mods_str,
		boons_line
	]
	stat_card.add_child(stat_lbl)

	# 帶回戰利品摘要卡
	var loot_card := PanelContainer.new()
	loot_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.95, 0.80, 0.42, 0.70), 0.76, 16, 10))
	content.add_child(loot_card)
	var loot_vb := VBoxContainer.new()
	loot_vb.add_theme_constant_override("separation", 6)
	loot_card.add_child(loot_vb)

	var kept_mats: Dictionary = rs.get("kept_materials", {})
	var kept_cards_d: Dictionary = rs.get("kept_cards", {})
	var lost_cards_n: int = int(rs.get("lost_cards_count", 0))
	var kept_eq_n: int = int(rs.get("kept_equipment_count", 0))
	var lost_eq_n: int = int(rs.get("lost_equipment_count", 0))

	var loot_hdr := Label.new()
	loot_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	loot_hdr.add_theme_font_size_override("font_size", 18)
	loot_hdr.modulate = Color(1.0, 0.92, 0.62)
	var card_line: String = "功能卡：無"
	if not kept_cards_d.is_empty():
		card_line = "帶回功能卡：%s" % DataDB.format_craft_cards(kept_cards_d)
	elif lost_cards_n > 0:
		card_line = "遺失功能卡：%d 張" % lost_cards_n
	loot_hdr.text = "【戰利品結算】\n帶回材料：%s\n裝備：帶回 %d 件%s｜%s" % [
		DataDB.format_materials(kept_mats) if not kept_mats.is_empty() else "無",
		kept_eq_n,
		("（遺失 %d 件）" % lost_eq_n) if lost_eq_n > 0 else "",
		card_line
	]
	loot_vb.add_child(loot_hdr)

	var eq_prev: Array = rs.get("kept_equipment_preview", [])
	if not eq_prev.is_empty():
		var eq_parts: PackedStringArray = []
		for ep_v: Variant in eq_prev:
			if typeof(ep_v) == TYPE_DICTIONARY:
				var ep: Dictionary = ep_v
				eq_parts.append("[Lv.%d %s]%s" % [
					int(ep.get("item_level", 1)),
					DataDB.get_rarity_display_name(str(ep.get("rarity", "common"))),
					str(ep.get("name_zh", "裝備"))
				])
		var extra_more: String = (" 等共 %d 件" % kept_eq_n) if kept_eq_n > eq_prev.size() else ""
		var eq_list_lbl := Label.new()
		eq_list_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		eq_list_lbl.add_theme_font_size_override("font_size", 16)
		eq_list_lbl.modulate = Color(0.84, 0.96, 0.88)
		eq_list_lbl.text = "入庫裝備：%s%s" % ["、".join(eq_parts), extra_more]
		loot_vb.add_child(eq_list_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)

	if kept_eq_n > 0:
		var go_forge_btn := Button.new()
		go_forge_btn.text = "前往鐵匠鋪整裝"
		go_forge_btn.custom_minimum_size = Vector2(210, 52)
		go_forge_btn.modulate = Color(0.76, 0.98, 0.82)
		go_forge_btn.pressed.connect(func() -> void:
			AudioManager.play("tap")
			layer.queue_free()
			modals.open_tab("forge")
		)
		btn_row.add_child(go_forge_btn)

	var ok_btn := Button.new()
	ok_btn.text = "收下戰報"
	ok_btn.custom_minimum_size = Vector2(180, 52)
	ok_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	btn_row.add_child(ok_btn)

