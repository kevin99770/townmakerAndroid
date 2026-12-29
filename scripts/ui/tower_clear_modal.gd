class_name TowerClearModal
extends RefCounted
## 固定主塔 20F / 惡夢主塔 20F 通關榮耀與終局內容解鎖慶祝總覽彈窗。

const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")
const TouchScrollContainerRef = preload("res://scripts/ui/touch_scroll_container.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")

const MODAL_NAME := "TowerClearModal"


static func open(parent: Node, summary: Dictionary, on_enter_nightmare: Callable = Callable()) -> CanvasLayer:
	var old_m: Node = parent.get_node_or_null(MODAL_NAME)
	if old_m != null:
		old_m.queue_free()

	var is_nm: bool = bool(summary.get("is_nightmare", false))
	var first_clear: bool = bool(summary.get("first_normal_clear", false))
	var border_col: Color = Color(1.0, 0.44, 0.26, 0.96) if is_nm else Color(1.0, 0.84, 0.31, 0.96)

	var layer := CanvasLayer.new()
	layer.name = MODAL_NAME
	layer.layer = 28
	parent.add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.03, 0.02, 0.06, 0.84)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 150)
	margin.add_theme_constant_override("margin_right", 150)
	margin.add_theme_constant_override("margin_top", 56)
	margin.add_theme_constant_override("margin_bottom", 56)
	layer.add_child(margin)
	UIThemeHelperRef.apply_safe_margins(margin, 150, 56, 150, 56)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(border_col, 0.97, 30, 22))
	margin.add_child(frame)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 14)
	frame.add_child(root_vb)

	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.modulate = border_col.lightened(0.18)
	title.text = "🔥 恭喜制霸惡夢主塔 20F！" if is_nm else "🏆 恭喜征服固定主塔 20F！"
	root_vb.add_child(title)

	var subtitle := Label.new()
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 19)
	subtitle.modulate = Color(0.92, 0.94, 0.98)
	if is_nm:
		subtitle.text = "你已在強化與額外詞綴試煉中再次擊敗「穹岩古王」，展現巔峰戰力！"
	elif first_clear:
		subtitle.text = "首次擊敗終極頭目「穹岩古王」—— 兩大終局挑戰已正式開啟！"
	else:
		subtitle.text = "再次征服 20F「穹岩古王」！可隨時前往無盡隨機秘境或惡夢主塔繼續精進。"
	root_vb.add_child(subtitle)

	var scroll: ScrollContainer = TouchScrollContainerRef.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)

	# 1. 勇者通關檔案卡
	var hero_card := PanelContainer.new()
	hero_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.66, 0.78, 0.94, 0.65), 0.78, 18, 12))
	content.add_child(hero_card)

	var hero_row := HBoxContainer.new()
	hero_row.add_theme_constant_override("separation", 18)
	hero_card.add_child(hero_row)

	var htex: Texture2D = SpriteLibraryRef.get_hero()
	if htex != null:
		var himg := TextureRect.new()
		himg.texture = htex
		himg.custom_minimum_size = Vector2(96, 112)
		himg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		himg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hero_row.add_child(himg)

	var hero_stats_lbl := Label.new()
	hero_stats_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero_stats_lbl.add_theme_font_size_override("font_size", 18)
	hero_stats_lbl.modulate = Color(0.96, 0.96, 0.92)
	var keystones: Array = summary.get("active_keystones", [])
	var ks_txt: String = "、".join(PackedStringArray(keystones)) if not keystones.is_empty() else "尚未點亮大天賦"
	var sets: Array = summary.get("active_sets", [])
	var set_txt: String = "、".join(PackedStringArray(sets)) if not sets.is_empty() else "無"
	hero_stats_lbl.text = (
		"【通關勇者檔案】\n"
		+ "等級 Lv.%d｜攻 %d・防 %d・速 %d・HP上限 %d\n"
		+ "啟動大天賦：%s\n"
		+ "套裝共鳴：%s\n"
		+ "累計擊殺：%d 隻（掃蕩 %d 次）｜遺物 %d/4｜居民 %d/8｜圖鑑 %d/%d｜星鑽 %d"
	) % [
		int(summary.get("level", 1)),
		int(summary.get("atk", 0)),
		int(summary.get("def", 0)),
		int(summary.get("speed", 10)),
		int(summary.get("max_hp", 120)),
		ks_txt,
		set_txt,
		int(summary.get("total_kills", 0)),
		int(summary.get("quick_sweeps", 0)),
		int(summary.get("relic_count", 0)),
		int(summary.get("resident_count", 0)),
		int(summary.get("bestiary_discovered", 0)),
		int(summary.get("bestiary_total", 16)),
		int(summary.get("gems", 0))
	]
	hero_row.add_child(hero_stats_lbl)

	# 2. 終局內容解鎖卡
	var unlock_card := PanelContainer.new()
	unlock_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(border_col.lightened(0.05), 0.80, 18, 12))
	content.add_child(unlock_card)

	var unlock_lbl := Label.new()
	unlock_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	unlock_lbl.add_theme_font_size_override("font_size", 18)
	unlock_lbl.modulate = Color(1.0, 0.94, 0.72)
	if is_nm:
		unlock_lbl.text = (
			"【終局精通指引】\n"
			+ "• 你已征服惡夢主塔 20F！可隨時於主塔頂列點選「重置惡夢」再次刷取 iLv.%d 高裝等裝備、星鑽與功能卡。\n"
			+ "• 回到家園佈置逆向環境設施，推進無盡隨機秘境並解鎖更深層的 5 層起始檢查點（5F / 10F / 15F / 20F…）！"
		) % (20 + int(summary.get("nightmare_ilvl_bonus", 8)))
	else:
		unlock_lbl.text = (
			"【終局內容解鎖】\n"
			+ "① 無盡隨機秘境已開放\n"
			+ "   • 家園佈置木／水／火／土環境設施將強化秘境怪物，並觸發嚴格「逆向排除掉寶」。\n"
			+ "   • 支援每 5 層起始檢查點（5F / 10F / 15F / 20F…）、5 大程序地貌與 8 種地圖裝置詞條。\n"
			+ "② 惡夢主塔 NG+ 已開放\n"
			+ "   • 獨立於普通主塔之高難度進度（全怪強化＋額外詞綴），可隨時切換或重置重刷。\n"
			+ "   • 掉落 iLv = 樓層 + %d 高裝等裝備，頭目保底稀有以上並加碼星鑽與洗鍊功能卡！"
		) % int(summary.get("nightmare_ilvl_bonus", 8))
	unlock_card.add_child(unlock_lbl)

	# 3. 底部按鈕列
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	root_vb.add_child(btn_row)

	var home_btn := Button.new()
	home_btn.text = "🏡 返回家園開啟秘境"
	home_btn.custom_minimum_size = Vector2(240, 56)
	home_btn.modulate = Color(0.72, 1.0, 0.80)
	home_btn.pressed.connect(func() -> void:
		AudioManager.play("door")
		layer.queue_free()
		SceneRouter.go_to_homeland()
	)
	btn_row.add_child(home_btn)

	if not is_nm and on_enter_nightmare.is_valid():
		var nm_btn := Button.new()
		nm_btn.text = "🔥 立即挑戰惡夢主塔"
		nm_btn.custom_minimum_size = Vector2(240, 56)
		nm_btn.modulate = Color(1.0, 0.66, 0.56)
		nm_btn.pressed.connect(func() -> void:
			AudioManager.play("skill")
			layer.queue_free()
			on_enter_nightmare.call()
		)
		btn_row.add_child(nm_btn)

	var stay_btn := Button.new()
	stay_btn.text = "留在 20F"
	stay_btn.custom_minimum_size = Vector2(150, 56)
	stay_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	btn_row.add_child(stay_btn)

	return layer
