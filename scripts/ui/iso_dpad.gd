class_name IsoDPad
extends Control
## 2.5D 等角虛擬十字方向鍵（↖↗↙↘ 對應等角網格真實視覺方向＋中央動作鍵），改善手機觸控防誤觸與連跳。

signal direction_pressed(delta: Vector2i)
signal action_pressed

@export var center_label: String = "⚔"


func _ready() -> void:
	custom_minimum_size = Vector2(216, 196)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_buttons()


func _make_pad_style(bg_col: Color, border_col: Color) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg_col
	st.border_color = border_col
	st.set_border_width_all(2)
	st.set_corner_radius_all(18)
	return st


func _build_buttons() -> void:
	# 等角座標映射（IsoGrid.cell_to_world）：
	# x-1 = ↖, y-1 = ↗, y+1 = ↙, x+1 = ↘
	var defs: Array = [
		{"label": "↖", "dir": Vector2i(-1, 0), "pos": Vector2(6, 6), "sz": Vector2(72, 66)},
		{"label": "↗", "dir": Vector2i(0, -1), "pos": Vector2(138, 6), "sz": Vector2(72, 66)},
		{"label": "↙", "dir": Vector2i(0, 1), "pos": Vector2(6, 122), "sz": Vector2(72, 66)},
		{"label": "↘", "dir": Vector2i(1, 0), "pos": Vector2(138, 122), "sz": Vector2(72, 66)}
	]
	var normal_st: StyleBoxFlat = _make_pad_style(Color(0.14, 0.12, 0.18, 0.72), Color(0.92, 0.80, 0.52, 0.80))
	var press_st: StyleBoxFlat = _make_pad_style(Color(0.42, 0.34, 0.20, 0.90), Color(1.0, 0.92, 0.62, 1.0))

	for d: Dictionary in defs:
		var delta: Vector2i = d["dir"]
		var btn := Button.new()
		btn.text = str(d["label"])
		btn.position = d["pos"]
		btn.size = d["sz"]
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 30)
		btn.add_theme_stylebox_override("normal", normal_st)
		btn.add_theme_stylebox_override("hover", normal_st)
		btn.add_theme_stylebox_override("pressed", press_st)
		btn.pressed.connect(func() -> void: direction_pressed.emit(delta))
		add_child(btn)

	var mid_btn := Button.new()
	mid_btn.name = "CenterBtn"
	mid_btn.text = center_label
	mid_btn.position = Vector2(74, 66)
	mid_btn.size = Vector2(68, 62)
	mid_btn.focus_mode = Control.FOCUS_NONE
	mid_btn.add_theme_font_size_override("font_size", 26)
	mid_btn.add_theme_stylebox_override("normal", _make_pad_style(Color(0.32, 0.20, 0.14, 0.82), Color(1.0, 0.82, 0.42, 0.92)))
	mid_btn.add_theme_stylebox_override("hover", _make_pad_style(Color(0.38, 0.24, 0.16, 0.88), Color(1.0, 0.88, 0.50, 0.96)))
	mid_btn.add_theme_stylebox_override("pressed", press_st)
	mid_btn.pressed.connect(func() -> void: action_pressed.emit())
	add_child(mid_btn)


func set_center_label(text_val: String) -> void:
	center_label = text_val
	var b: Button = get_node_or_null("CenterBtn")
	if b != null:
		b.text = text_val
