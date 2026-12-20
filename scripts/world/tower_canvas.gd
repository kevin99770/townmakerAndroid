class_name TowerCanvas
extends Control
## 2.5D 等角（2:1）固定主塔地城畫布（沉穩奇幻但不暗黑壓抑）。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")

signal tile_clicked(cell: Vector2i)

const TILE_W: float = 128.0
const TILE_H: float = 64.0

var floor_data: Dictionary = {}
var floor_delta: Dictionary = {}
var player_cell := Vector2i(1, 7)
var hover_cell := Vector2i(-1, -1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_state(p_floor_data: Dictionary, p_delta: Dictionary, p_player_cell: Vector2i) -> void:
	floor_data = p_floor_data
	floor_delta = p_delta
	player_cell = p_player_cell
	queue_redraw()


func _get_origin() -> Vector2:
	return Vector2(size.x * 0.5, 130.0)


func _gui_input(event: InputEvent) -> void:
	if floor_data.is_empty():
		return
	var gs: Array = floor_data.get("grid_size", [9, 9])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var origin: Vector2 = _get_origin()
	if event is InputEventMouseMotion:
		var c: Vector2i = IsoGridRef.world_to_cell(event.position, origin, TILE_W, TILE_H)
		hover_cell = c if IsoGridRef.is_in_bounds(c, grid_size) else Vector2i(-1, -1)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var c: Vector2i = IsoGridRef.world_to_cell(event.position, origin, TILE_W, TILE_H)
		if IsoGridRef.is_in_bounds(c, grid_size):
			tile_clicked.emit(c)
	elif event is InputEventScreenTouch and event.pressed:
		var c: Vector2i = IsoGridRef.world_to_cell(event.position, origin, TILE_W, TILE_H)
		if IsoGridRef.is_in_bounds(c, grid_size):
			tile_clicked.emit(c)


func _draw() -> void:
	if floor_data.is_empty():
		return
	var gs: Array = floor_data.get("grid_size", [9, 9])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var origin: Vector2 = _get_origin()
	var font: Font = get_theme_default_font()

	var wall_set: Dictionary = {}
	for w_var: Variant in floor_data.get("walls", []):
		var w: Array = w_var
		wall_set[Vector2i(int(w[0]), int(w[1]))] = true

	var opened_doors: Array = floor_delta.get("opened_doors", [])
	var collected: Array = floor_delta.get("collected_pickups", [])
	var defeated: Array = floor_delta.get("defeated_enemies", [])

	var doors_by_cell: Dictionary = {}
	for d_var: Variant in floor_data.get("doors", []):
		var d: Dictionary = d_var
		if not opened_doors.has(str(d.get("id", ""))):
			var dc: Array = d.get("cell", [0, 0])
			doors_by_cell[Vector2i(int(dc[0]), int(dc[1]))] = d

	var pickups_by_cell: Dictionary = {}
	for p_var: Variant in floor_data.get("pickups", []):
		var p: Dictionary = p_var
		if not collected.has(str(p.get("id", ""))):
			var pc: Array = p.get("cell", [0, 0])
			pickups_by_cell[Vector2i(int(pc[0]), int(pc[1]))] = p

	var enemies_by_cell: Dictionary = {}
	for e_var: Variant in floor_data.get("enemies", []):
		var e: Dictionary = e_var
		if not defeated.has(str(e.get("id", ""))):
			var ec: Array = e.get("cell", [0, 0])
			enemies_by_cell[Vector2i(int(ec[0]), int(ec[1]))] = e

	var stairs_up: Variant = floor_data.get("stairs_up", null)
	var stairs_down: Variant = floor_data.get("stairs_down", null)
	var up_cell: Vector2i = Vector2i(int(stairs_up[0]), int(stairs_up[1])) if stairs_up != null else Vector2i(-1, -1)
	var down_cell: Vector2i = Vector2i(int(stairs_down[0]), int(stairs_down[1])) if stairs_down != null else Vector2i(-1, -1)

	for s in range(grid_size.x + grid_size.y):
		for x in range(grid_size.x):
			var y: int = s - x
			if y < 0 or y >= grid_size.y:
				continue
			var c := Vector2i(x, y)
			var pos: Vector2 = IsoGridRef.cell_to_world(c, origin, TILE_W, TILE_H)
			var floor_col: Color = Color(0.28, 0.29, 0.34) if ((x + y) % 2 == 0) else Color(0.24, 0.25, 0.30)
			if c == up_cell:
				floor_col = Color(0.84, 0.72, 0.28)
			elif c == down_cell:
				floor_col = Color(0.36, 0.56, 0.74)
			elif c == hover_cell:
				floor_col = Color(0.45, 0.52, 0.62)
			IsoGridRef.draw_diamond(self, pos, floor_col, Color(0.14, 0.14, 0.18, 0.7), TILE_W, TILE_H)

			if wall_set.has(c):
				IsoGridRef.draw_iso_box(self, pos, TILE_W * 0.96, TILE_H * 0.96, 44.0, Color(0.42, 0.43, 0.49), Color(0.31, 0.32, 0.38), Color(0.23, 0.24, 0.29))
			elif doors_by_cell.has(c):
				IsoGridRef.draw_iso_box(self, pos, TILE_W * 0.78, TILE_H * 0.78, 46.0, Color(0.92, 0.74, 0.26), Color(0.75, 0.55, 0.16), Color(0.58, 0.40, 0.10))
				if font != null:
					draw_string(font, pos + Vector2(-18, -52), "鎖門", HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color(1, 0.95, 0.7))
			elif pickups_by_cell.has(c):
				var p_info: Dictionary = pickups_by_cell[c]
				var ptype: String = str(p_info.get("type", ""))
				var col: Color = Color(0.95, 0.78, 0.25) if ptype in ["key", "chest"] else Color(0.42, 0.85, 0.58)
				if ptype == "consumable":
					col = Color(0.95, 0.42, 0.48)
				IsoGridRef.draw_iso_box(self, pos, 44.0, 22.0, 24.0, col, col.darkened(0.2), col.darkened(0.35))
				if font != null:
					var lbl: String = "鑰匙" if ptype == "key" else ("寶箱" if ptype == "chest" else ("藥水" if ptype == "consumable" else "材料"))
					draw_string(font, pos + Vector2(-18, -32), lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 16, Color(1, 1, 1))
			elif enemies_by_cell.has(c):
				var e_info: Dictionary = enemies_by_cell[c]
				var e_def: Dictionary = DataDB.get_enemy(str(e_info.get("enemy_id", "")))
				var elem_col := Color(DataDB.get_element(str(e_def.get("element", "physical"))).get("color_hex", "#CCCCCC"))
				IsoGridRef.draw_iso_box(self, pos, 58.0, 29.0, 40.0, elem_col, elem_col.darkened(0.22), elem_col.darkened(0.38))
				if font != null:
					var e_name: String = str(e_info.get("name_override", e_def.get("name_zh", "怪"))).left(4)
					draw_string(font, pos + Vector2(-24, -46), e_name, HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color(1, 1, 1))
			elif c == up_cell and font != null:
				draw_string(font, pos + Vector2(-20, 6), "上樓", HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color(0.12, 0.1, 0.04))
			elif c == down_cell and font != null:
				draw_string(font, pos + Vector2(-20, 6), "下樓", HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color(0.95, 0.98, 1.0))

			if c == player_cell:
				IsoGridRef.draw_iso_box(self, pos, 50.0, 25.0, 48.0, Color(0.38, 0.72, 1.0), Color(0.22, 0.52, 0.85), Color(0.16, 0.38, 0.68))
				if font != null:
					draw_string(font, pos + Vector2(-18, -56), "勇者", HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color(0.9, 0.98, 1.0))
