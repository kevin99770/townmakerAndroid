class_name HomelandCanvas
extends Control
## 2.5D 等角（2:1）家園網格畫布（3+4 溫和賽璐璐奇幻色調佔位表現）。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")

signal tile_clicked(cell: Vector2i)

const TILE_W: float = 88.0
const TILE_H: float = 44.0

var grid_size := Vector2i(16, 16)
var hover_cell := Vector2i(-1, -1)
var selected_building_id: String = "env_fire_crystal"
var remove_mode: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	GameState.state_changed.connect(queue_redraw)


func _get_origin() -> Vector2:
	return Vector2(size.x * 0.5, 92.0)


func _gui_input(event: InputEvent) -> void:
	var origin: Vector2 = _get_origin()
	if event is InputEventMouseMotion:
		var cell: Vector2i = IsoGridRef.world_to_cell(event.position, origin, TILE_W, TILE_H)
		if IsoGridRef.is_in_bounds(cell, grid_size):
			hover_cell = cell
		else:
			hover_cell = Vector2i(-1, -1)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var cell: Vector2i = IsoGridRef.world_to_cell(event.position, origin, TILE_W, TILE_H)
		if IsoGridRef.is_in_bounds(cell, grid_size):
			tile_clicked.emit(cell)
	elif event is InputEventScreenTouch and event.pressed:
		var cell: Vector2i = IsoGridRef.world_to_cell(event.position, origin, TILE_W, TILE_H)
		if IsoGridRef.is_in_bounds(cell, grid_size):
			tile_clicked.emit(cell)


func _draw() -> void:
	var gs: Array = GameState.homeland.get("grid_size", [16, 16])
	grid_size = Vector2i(int(gs[0]), int(gs[1]))
	var origin: Vector2 = _get_origin()
	var font: Font = get_theme_default_font()
	var grass_tex: Texture2D = SpriteLibraryRef.get_tile("homeland_grass")
	var path_tex: Texture2D = SpriteLibraryRef.get_tile("homeland_path")

	# 1. 畫草地與石板路等角地板（建築底下自動鋪石板路；缺圖時退回色塊）
	for y in range(grid_size.y):
		for x in range(grid_size.x):
			var c := Vector2i(x, y)
			var pos: Vector2 = IsoGridRef.cell_to_world(c, origin, TILE_W, TILE_H)
			var even: bool = ((x + y) % 2) == 0
			var use_path: bool = (path_tex != null and not GameState.get_homeland_object_at(c).is_empty())
			var active_tex: Texture2D = path_tex if use_path else grass_tex
			if active_tex != null:
				var tile_tint: Color = Color(1.0, 1.0, 1.0) if even else Color(0.95, 0.97, 0.93)
				if c == hover_cell:
					tile_tint = Color(1.0, 0.86, 0.56) if remove_mode else Color(1.08, 1.12, 0.86)
				SpriteLibraryRef.draw_diamond_tile(self, active_tex, pos, TILE_W, TILE_H, tile_tint)
				if c == hover_cell:
					IsoGridRef.draw_diamond(self, pos, Color(0.98, 0.86, 0.35, 0.25) if not remove_mode else Color(0.98, 0.42, 0.32, 0.30), Color(1, 0.95, 0.65, 0.85), TILE_W, TILE_H)
			else:
				var fill: Color = Color(0.56, 0.74, 0.44) if even else Color(0.51, 0.69, 0.40)
				if c == hover_cell:
					fill = Color(0.95, 0.85, 0.45) if remove_mode else Color(0.84, 0.94, 0.56)
				IsoGridRef.draw_diamond(self, pos, fill, Color(0.32, 0.45, 0.25, 0.45), TILE_W, TILE_H)

	# 2. 依等角深度排序繪製建築與環境設施
	var placed: Array = (GameState.homeland.get("placed_objects", []) as Array).duplicate()
	placed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ac: Array = a.get("cell", [0, 0])
		var bc: Array = b.get("cell", [0, 0])
		return (int(ac[0]) + int(ac[1])) < (int(bc[0]) + int(bc[1]))
	)

	for obj_var: Variant in placed:
		var obj: Dictionary = obj_var
		var bid: String = str(obj.get("building_id", ""))
		var b_def: Dictionary = DataDB.get_building(bid)
		var c_arr: Array = obj.get("cell", [0, 0])
		var fp: Array = b_def.get("footprint", [1, 1])
		var fw: float = float(fp[0])
		var fh: float = float(fp[1])
		var center_cell := Vector2(float(c_arr[0]) + (fw - 1.0) * 0.5, float(c_arr[1]) + (fh - 1.0) * 0.5)
		var center_pos := Vector2(
			origin.x + (center_cell.x - center_cell.y) * (TILE_W * 0.5),
			origin.y + (center_cell.x + center_cell.y) * (TILE_H * 0.5)
		)
		var b_tex: Texture2D = SpriteLibraryRef.get_building(bid)
		var short_label: String = str(b_def.get("name_zh", bid)).left(4)
		if b_tex != null:
			var footprint_span: float = maxf(fw, fh)
			var anchor_pos: Vector2 = center_pos + Vector2(0.0, TILE_H * 0.5 * footprint_span)
			var target_w: float = TILE_W * (1.02 if footprint_span <= 1.0 else footprint_span * 1.02)
			SpriteLibraryRef.draw_bottom_aligned(self, b_tex, anchor_pos, target_w, Color(1, 1, 1, 1), 0.04)
			if font != null:
				draw_string(font, center_pos + Vector2(-26.0, -TILE_H * 0.9 * footprint_span - 8.0), short_label, HORIZONTAL_ALIGNMENT_CENTER, -1, 16, Color(0.18, 0.12, 0.08))
		else:
			var colors: Dictionary = _building_palette(bid, b_def)
			var box_w: float = TILE_W * (0.9 * maxf(fw, fh))
			var box_h: float = TILE_H * (0.9 * maxf(fw, fh))
			var height: float = 54.0 if str(b_def.get("category", "")) == "functional" else 40.0
			IsoGridRef.draw_iso_box(self, center_pos, box_w, box_h, height, colors["top"], colors["left"], colors["right"], Color(0.28, 0.20, 0.14, 0.9))
			if font != null:
				var text_pos: Vector2 = center_pos + Vector2(-28.0, -height - 6.0)
				draw_string(font, text_pos, short_label, HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color(0.16, 0.11, 0.08))


func _building_palette(bid: String, b_def: Dictionary) -> Dictionary:
	match bid:
		"env_spirit_tree":
			return {"top": Color(0.38, 0.78, 0.42), "left": Color(0.26, 0.60, 0.30), "right": Color(0.20, 0.48, 0.24)}
		"env_water_spring":
			return {"top": Color(0.45, 0.82, 0.98), "left": Color(0.24, 0.62, 0.86), "right": Color(0.18, 0.48, 0.72)}
		"env_fire_crystal":
			return {"top": Color(1.0, 0.58, 0.32), "left": Color(0.92, 0.36, 0.22), "right": Color(0.72, 0.24, 0.16)}
		"env_earth_pillar":
			return {"top": Color(0.90, 0.74, 0.45), "left": Color(0.72, 0.56, 0.32), "right": Color(0.56, 0.42, 0.24)}
		"forge":
			return {"top": Color(0.68, 0.46, 0.38), "left": Color(0.54, 0.34, 0.28), "right": Color(0.42, 0.25, 0.20)}
		"alchemy_lab":
			return {"top": Color(0.66, 0.54, 0.82), "left": Color(0.52, 0.40, 0.68), "right": Color(0.38, 0.28, 0.54)}
		"shop_stall":
			return {"top": Color(0.92, 0.76, 0.44), "left": Color(0.78, 0.58, 0.30), "right": Color(0.62, 0.45, 0.22)}
		"talent_monument":
			return {"top": Color(0.76, 0.82, 0.88), "left": Color(0.58, 0.66, 0.74), "right": Color(0.44, 0.52, 0.60)}
		_:
			if str(b_def.get("category", "")) == "environment":
				return {"top": Color(0.5, 0.8, 0.6), "left": Color(0.35, 0.65, 0.45), "right": Color(0.25, 0.5, 0.35)}
			return {"top": Color(0.8, 0.75, 0.65), "left": Color(0.65, 0.6, 0.5), "right": Color(0.5, 0.45, 0.38)}
