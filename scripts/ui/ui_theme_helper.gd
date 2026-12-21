class_name UIThemeHelper
extends RefCounted
## 共用 UI 樣式與 Android Safe Area 瀏海邊距計算輔助器。


## 取得目前螢幕的安全區域內縮邊距（換算回 viewport 邏輯座標），桌機與無頭環境安全回傳 0。
static func get_safe_insets(viewport: Viewport) -> Dictionary:
	var zero := {"left": 0, "top": 0, "right": 0, "bottom": 0}
	if viewport == null or DisplayServer.get_name() == "headless":
		return zero
	if not OS.has_feature("mobile") and not OS.has_feature("android"):
		return zero
	var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0 or safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
		return zero
	var vp_size: Vector2 = viewport.get_visible_rect().size
	var scale_x: float = vp_size.x / float(win_size.x)
	var scale_y: float = vp_size.y / float(win_size.y)
	return {
		"left": clampi(int(round(float(max(0, safe_rect.position.x)) * scale_x)), 0, 120),
		"top": clampi(int(round(float(max(0, safe_rect.position.y)) * scale_y)), 0, 80),
		"right": clampi(int(round(float(max(0, win_size.x - safe_rect.end.x)) * scale_x)), 0, 120),
		"bottom": clampi(int(round(float(max(0, win_size.y - safe_rect.end.y)) * scale_y)), 0, 80)
	}


static func apply_safe_margins(margin: MarginContainer, base_l: int, base_t: int, base_r: int, base_b: int) -> void:
	if margin == null or not margin.is_inside_tree():
		return
	var insets: Dictionary = get_safe_insets(margin.get_viewport())
	margin.add_theme_constant_override("margin_left", base_l + int(insets["left"]))
	margin.add_theme_constant_override("margin_top", base_t + int(insets["top"]))
	margin.add_theme_constant_override("margin_right", base_r + int(insets["right"]))
	margin.add_theme_constant_override("margin_bottom", base_b + int(insets["bottom"]))


static func make_wood_panel(alpha: float = 0.88, corner_radius: int = 16, pad_h: int = 14, pad_v: int = 10) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.20, 0.14, 0.10, alpha)
	st.border_color = Color(0.86, 0.72, 0.46, 0.90)
	st.set_border_width_all(2)
	st.set_corner_radius_all(corner_radius)
	st.content_margin_left = pad_h
	st.content_margin_right = pad_h
	st.content_margin_top = pad_v
	st.content_margin_bottom = pad_v
	return st


static func make_slate_panel(border_color: Color = Color(0.55, 0.62, 0.72, 0.85), alpha: float = 0.88, pad_h: int = 16, pad_v: int = 12) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.11, 0.12, 0.17, alpha)
	st.border_color = border_color
	st.set_border_width_all(2)
	st.set_corner_radius_all(14)
	st.content_margin_left = pad_h
	st.content_margin_right = pad_h
	st.content_margin_top = pad_v
	st.content_margin_bottom = pad_v
	return st


static func make_bar_style(bg_col: Color, fg_col: Color, radius: int = 8) -> Dictionary:
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_col
	bg.set_corner_radius_all(radius)
	bg.set_border_width_all(1)
	bg.border_color = Color(1, 1, 1, 0.18)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fg_col
	fg.set_corner_radius_all(radius)
	return {"bg": bg, "fg": fg}


static func spawn_floating_text(parent: Node, world_pos: Vector2, text_val: String, col: Color, font_size: int = 24, rise: float = 52.0, duration: float = 0.85) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var lbl := Label.new()
	lbl.text = text_val
	lbl.modulate = col
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08, 0.95))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.z_index = 50
	lbl.position = world_pos - Vector2(60.0, 20.0)
	lbl.custom_minimum_size = Vector2(120.0, 32.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(lbl)

	var tw := parent.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - rise, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, duration).set_delay(duration * 0.28)
	tw.chain().tween_callback(lbl.queue_free)
