class_name LootDropBanner
extends RefCounted
## 非阻塞掉落裝備即時比對浮卡（主塔／秘境共用）：顯示裝評升降、屬性差值、品質評等與主塔快捷穿戴按鈕。

const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")
const EquipmentGridUIRef = preload("res://scripts/ui/equipment_grid_ui.gd")

const BANNER_NAME := "LootDropBanner"


static func show_drop(
	parent: Node,
	eq: Dictionary,
	allow_quick_equip: bool = false,
	source_label: String = "獲得新裝備",
	on_inspect_storage: Callable = Callable(),
	on_equipped: Callable = Callable()
) -> CanvasLayer:
	if eq.is_empty() or parent == null:
		return null
	var old_b: Node = parent.get_node_or_null(BANNER_NAME)
	if old_b != null:
		old_b.queue_free()

	var cmp: Dictionary = GameState.compare_equipment_to_worn(eq)
	var rid: String = str(eq.get("rarity", "common"))
	var r_col: Color = DataDB.get_rarity_color(rid)
	var r_zh: String = DataDB.get_rarity_display_name(rid)
	var item_def: Dictionary = DataDB.get_item(str(eq.get("item_id", "")))
	var is_upg: bool = bool(cmp.get("is_upgrade", false))
	var can_eq_now: bool = bool(cmp.get("can_equip_now", false))
	var has_curr: bool = bool(cmp.get("has_equipped", false))
	var cand_s: float = float(cmp.get("cand_score", 0.0))
	var curr_s: float = float(cmp.get("curr_score", 0.0))
	var delta_s: float = float(cmp.get("score_delta", 0.0))
	var qual: Dictionary = cmp.get("quality", {})
	var tier_badge: Dictionary = EquipmentGridUIRef.get_best_tier_badge(eq)

	var layer := CanvasLayer.new()
	layer.name = BANNER_NAME
	layer.layer = 22
	parent.add_child(layer)

	var insets: Dictionary = UIThemeHelperRef.get_safe_insets(parent.get_viewport())
	var border_col: Color = Color(0.42, 0.96, 0.60, 0.96) if (is_upg and can_eq_now) else Color(r_col.r, r_col.g, r_col.b, 0.92)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 0)
	card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.offset_right = -(24 + int(insets["right"]))
	card.offset_bottom = -(24 + int(insets["bottom"]))
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(border_col, 0.96, 16, 12))
	layer.add_child(card)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	card.add_child(hbox)

	var icon_tex: Texture2D = SpriteLibraryRef.get_item_icon(item_def)
	if icon_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.custom_minimum_size = Vector2(56, 56)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hbox.add_child(icon_rect)

	var info_vb := VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 3)
	hbox.add_child(info_vb)

	var title_parts: PackedStringArray = [
		"[Lv.%d %s]%s" % [max(1, int(eq.get("item_level", 1))), r_zh, str(eq.get("name_zh", "裝備"))]
	]
	if not str(tier_badge.get("text", "")).is_empty():
		title_parts.append(str(tier_badge["text"]))
	if bool(qual.get("has_quality", false)):
		title_parts.append("評等【%s %s】" % [str(qual.get("grade", "")), str(qual.get("grade_zh", ""))])
	var title_lbl := Label.new()
	title_lbl.text = " ".join(title_parts)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.modulate = r_col.lightened(0.22)
	info_vb.add_child(title_lbl)

	var cmp_lbl := Label.new()
	cmp_lbl.add_theme_font_size_override("font_size", 16)
	var cmp_text: String = ""
	var cmp_col := Color(0.84, 0.90, 0.96)
	if not has_curr:
		cmp_text = "⬆ 空槽可裝備（裝評 %.1f）" % cand_s
		cmp_col = Color(0.50, 1.0, 0.66)
	elif is_upg:
		cmp_text = "⬆ 戰力升級 +%.1f（%.1f vs %.1f）" % [delta_s, cand_s, curr_s]
		cmp_col = Color(0.50, 1.0, 0.66)
	elif absf(delta_s) <= 0.05:
		cmp_text = "＝ 戰力持平（%.1f）" % cand_s
		cmp_col = Color(0.58, 0.90, 1.0)
	else:
		cmp_text = "⬇ 戰力 %.1f（%.1f vs %.1f）" % [delta_s, cand_s, curr_s]
		cmp_col = Color(1.0, 0.62, 0.56)
	if not can_eq_now:
		cmp_text += "  🔒 需求 Lv.%d" % int(cmp.get("req_level", 1))
	cmp_lbl.text = cmp_text
	cmp_lbl.modulate = cmp_col
	info_vb.add_child(cmp_lbl)

	var detail_lbl := Label.new()
	detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_lbl.add_theme_font_size_override("font_size", 14)
	detail_lbl.modulate = Color(0.84, 0.88, 0.92)
	detail_lbl.text = "%s｜%s" % [EquipmentGridUIRef.format_equip_delta(eq), source_label]
	info_vb.add_child(detail_lbl)

	var btn_vb := VBoxContainer.new()
	btn_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_vb.add_theme_constant_override("separation", 6)
	hbox.add_child(btn_vb)

	var target_uid: String = str(eq.get("uid", ""))
	var target_iid: String = str(eq.get("item_id", ""))
	var target_name: String = str(eq.get("name_zh", ""))

	if allow_quick_equip and can_eq_now:
		var eq_btn := Button.new()
		eq_btn.text = "⚡ 立即穿戴"
		eq_btn.custom_minimum_size = Vector2(126, 40)
		eq_btn.modulate = Color(0.62, 1.0, 0.74)
		eq_btn.pressed.connect(func() -> void:
			var inv: Array = GameState.player.get("inventory_equipment", [])
			var found_idx: int = -1
			for i in range(inv.size()):
				var entry: Variant = inv[i]
				if typeof(entry) != TYPE_DICTIONARY:
					continue
				var d: Dictionary = entry
				if not target_uid.is_empty() and str(d.get("uid", "")) == target_uid:
					found_idx = i
					break
				if found_idx < 0 and str(d.get("item_id", "")) == target_iid and str(d.get("name_zh", "")) == target_name:
					found_idx = i
			if found_idx >= 0 and GameState.equip_from_inventory(found_idx):
				SaveManager.save_game()
				AudioManager.play("coin")
				layer.queue_free()
				if on_equipped.is_valid():
					on_equipped.call()
			else:
				AudioManager.play("error")
				layer.queue_free()
		)
		btn_vb.add_child(eq_btn)
	elif on_inspect_storage.is_valid():
		var st_btn := Button.new()
		st_btn.text = "查看儲物"
		st_btn.custom_minimum_size = Vector2(114, 38)
		st_btn.pressed.connect(func() -> void:
			AudioManager.play("tap")
			layer.queue_free()
			on_inspect_storage.call()
		)
		btn_vb.add_child(st_btn)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(44, 34)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	btn_vb.add_child(close_btn)

	var timer := Timer.new()
	timer.wait_time = 7.5
	timer.one_shot = true
	timer.timeout.connect(func() -> void:
		if is_instance_valid(layer):
			layer.queue_free()
	)
	layer.add_child(timer)
	if DisplayServer.get_name() != "headless":
		timer.start()

	return layer
