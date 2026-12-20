class_name RealmCanvas
extends Control
## 2.5D 等角（2:1）隨機秘境畫布（支援原格回合戰鬥、強化屬性徽章與出口／寶箱顯示）。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")

signal tile_clicked(cell: Vector2i)

const TILE_W: float = 108.0
const TILE_H: float = 54.0

var floor_state: Dictionary = {}
var player_cell := Vector2i(1, 5)
var hover_cell := Vector2i(-1, -1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_state(p_floor_state: Dictionary, p_player_cell: Vector2i) -> void:
	floor_state = p_floor_state
	player_cell = p_player_cell
	queue_redraw()


func _get_origin() -> Vector2:
	return Vector2(size.x * 0.5, 110.0)


func _gui_input(event: InputEvent) -> void:
	if floor_state.is_empty():
		return
	var gs: Array = floor_state.get("grid_size", [11, 11])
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
	if floor_state.is_empty():
		return
	var gs: Array = floor_state.get("grid_size", [11, 11])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var tiles: Dictionary = floor_state.get("tiles", {})
	var origin: Vector2 = _get_origin()
	var font: Font = get_theme_default_font()

	var exit_arr: Array = floor_state.get("exit_cell", [-1, -1])
	var exit_cell := Vector2i(int(exit_arr[0]), int(exit_arr[1]))

	var enemies_by_cell: Dictionary = {}
	for e_var: Variant in floor_state.get("enemies", []):
		var e: Dictionary = e_var
		if bool(e.get("alive", true)):
			var ec: Array = e.get("cell", [0, 0])
			enemies_by_cell[Vector2i(int(ec[0]), int(ec[1]))] = e

	var chests_by_cell: Dictionary = {}
	for ch_var: Variant in floor_state.get("chests", []):
		var ch: Dictionary = ch_var
		if not bool(ch.get("opened", false)):
			var chc: Array = ch.get("cell", [0, 0])
			chests_by_cell[Vector2i(int(chc[0]), int(chc[1]))] = ch

	for s in range(grid_size.x + grid_size.y):
		for x in range(grid_size.x):
			var y: int = s - x
			if y < 0 or y >= grid_size.y:
				continue
			var c := Vector2i(x, y)
			var pos: Vector2 = IsoGridRef.cell_to_world(c, origin, TILE_W, TILE_H)
			var is_wall: bool = str(tiles.get("%d,%d" % [x, y], "wall")) == "wall"
			var floor_col: Color = Color(0.32, 0.26, 0.30) if ((x + y) % 2 == 0) else Color(0.27, 0.22, 0.26)
			if c == exit_cell:
				floor_col = Color(0.34, 0.80, 0.62)
			elif c == hover_cell:
				floor_col = Color(0.55, 0.45, 0.52)
			IsoGridRef.draw_diamond(self, pos, floor_col, Color(0.14, 0.10, 0.14, 0.65), TILE_W, TILE_H)

			if is_wall:
				IsoGridRef.draw_iso_box(self, pos, TILE_W * 0.96, TILE_H * 0.96, 36.0, Color(0.46, 0.38, 0.42), Color(0.34, 0.27, 0.31), Color(0.25, 0.20, 0.24))
			elif chests_by_cell.has(c):
				IsoGridRef.draw_iso_box(self, pos, 44.0, 22.0, 24.0, Color(0.95, 0.78, 0.25), Color(0.75, 0.58, 0.16), Color(0.58, 0.42, 0.10))
				if font != null:
					draw_string(font, pos + Vector2(-16, -30), "寶箱", HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color(1, 1, 1))
			elif enemies_by_cell.has(c):
				var e: Dictionary = enemies_by_cell[c]
				var emp_elem: String = str(e.get("empowered_element", e.get("element", "physical")))
				var elem_col := Color(DataDB.get_element(emp_elem).get("color_hex", "#CCCCCC"))
				IsoGridRef.draw_iso_box(self, pos, 54.0, 27.0, 38.0, elem_col, elem_col.darkened(0.22), elem_col.darkened(0.38))
				if font != null:
					var el_zh: String = DataDB.get_element_display_name(emp_elem)
					draw_string(font, pos + Vector2(-28, -44), "[%s]%d" % [el_zh, int(e.get("hp", 0))], HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color(1, 1, 1))
			elif c == exit_cell and font != null:
				draw_string(font, pos + Vector2(-18, 6), "出口", HORIZONTAL_ALIGNMENT_CENTER, -1, 17, Color(0.08, 0.16, 0.12))

			if c == player_cell:
				IsoGridRef.draw_iso_box(self, pos, 46.0, 23.0, 44.0, Color(0.38, 0.72, 1.0), Color(0.22, 0.52, 0.85), Color(0.16, 0.38, 0.68))
				if font != null:
					draw_string(font, pos + Vector2(-18, -50), "勇者", HORIZONTAL_ALIGNMENT_CENTER, -1, 16, Color(0.92, 0.98, 1.0))
