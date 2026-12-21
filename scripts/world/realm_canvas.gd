class_name RealmCanvas
extends Control
## 2.5D 等角（2:1）隨機秘境畫布（含路徑預覽、角色／敵人平滑跳躍與攻擊前傾）。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")

signal tile_clicked(cell: Vector2i)

const TILE_W: float = 108.0
const TILE_H: float = 54.0

var floor_state: Dictionary = {}
var player_cell := Vector2i(1, 5)
var visual_player_cell := Vector2(1.0, 5.0)
var player_hop_height: float = 0.0
var player_lunge_offset := Vector2.ZERO
var enemy_visual_cells: Dictionary = {}
var enemy_hop_height: float = 0.0
var hover_cell := Vector2i(-1, -1)
var hover_path: Array[Vector2i] = []
var walkability_checker: Callable


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_state(p_floor_state: Dictionary, p_player_cell: Vector2i, snap_visual: bool = true) -> void:
	floor_state = p_floor_state
	player_cell = p_player_cell
	if snap_visual:
		visual_player_cell = Vector2(float(p_player_cell.x), float(p_player_cell.y))
		player_hop_height = 0.0
		player_lunge_offset = Vector2.ZERO
		enemy_hop_height = 0.0
		sync_enemy_visuals()
	queue_redraw()


func sync_enemy_visuals() -> void:
	enemy_visual_cells.clear()
	for e_var: Variant in floor_state.get("enemies", []):
		var e: Dictionary = e_var
		if bool(e.get("alive", true)):
			var eid: String = str(e.get("instance_id", ""))
			var ec: Array = e.get("cell", [0, 0])
			enemy_visual_cells[eid] = Vector2(float(ec[0]), float(ec[1]))


func _get_origin() -> Vector2:
	return Vector2(size.x * 0.5, 110.0)


func cell_to_world_pos(cell: Vector2) -> Vector2:
	var origin: Vector2 = _get_origin()
	return Vector2(
		origin.x + (cell.x - cell.y) * (TILE_W * 0.5),
		origin.y + (cell.x + cell.y) * (TILE_H * 0.5)
	)


func _update_hover_path() -> void:
	hover_path.clear()
	if floor_state.is_empty() or hover_cell == Vector2i(-1, -1) or hover_cell == player_cell:
		return
	if not walkability_checker.is_valid():
		return
	var gs: Array = floor_state.get("grid_size", [11, 11])
	hover_path = IsoGridRef.find_path(player_cell, hover_cell, Vector2i(int(gs[0]), int(gs[1])), walkability_checker)


var _touch_down_pos := Vector2.ZERO
var _touch_moved: bool = false
var _touch_ignored: bool = false
var _mouse_down: bool = false
var _mouse_down_pos := Vector2.ZERO
var _mouse_dragged: bool = false
var input_locked: bool = false


func _gui_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if floor_state.is_empty():
		return
	var gs: Array = floor_state.get("grid_size", [11, 11])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var origin: Vector2 = _get_origin()
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down_pos = event.position
			_touch_moved = false
			_touch_ignored = input_locked
		else:
			if not _touch_moved and not _touch_ignored and not input_locked:
				var c: Vector2i = IsoGridRef.world_to_cell(event.position, origin, TILE_W, TILE_H)
				if IsoGridRef.is_in_bounds(c, grid_size):
					hover_path.clear()
					tile_clicked.emit(c)
			_touch_ignored = false
		accept_event()
		return
	if event is InputEventScreenDrag:
		if event.position.distance_to(_touch_down_pos) > 14.0:
			_touch_moved = true
		accept_event()
		return

	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventMouseMotion:
		if _mouse_down and event.position.distance_to(_mouse_down_pos) > 8.0:
			_mouse_dragged = true
		var c: Vector2i = IsoGridRef.world_to_cell(event.position, origin, TILE_W, TILE_H)
		var next_hover: Vector2i = c if IsoGridRef.is_in_bounds(c, grid_size) else Vector2i(-1, -1)
		if next_hover != hover_cell:
			hover_cell = next_hover
			_update_hover_path()
			queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_mouse_down = true
			_mouse_down_pos = event.position
			_mouse_dragged = false
		else:
			var was_tap: bool = _mouse_down and not _mouse_dragged
			_mouse_down = false
			if was_tap:
				var c: Vector2i = IsoGridRef.world_to_cell(event.position, origin, TILE_W, TILE_H)
				if IsoGridRef.is_in_bounds(c, grid_size):
					hover_path.clear()
					tile_clicked.emit(c)


func _draw_rift_backdrop() -> void:
	var top_col := Color(0.14, 0.09, 0.19)
	var bot_col := Color(0.06, 0.04, 0.09)
	var strips: int = 16
	for i in range(strips):
		var t: float = float(i) / float(strips)
		draw_rect(Rect2(0.0, size.y * t, size.x, (size.y / float(strips)) + 1.5), top_col.lerp(bot_col, t))
	draw_circle(Vector2(size.x * 0.5, size.y * 0.44), minf(size.x, size.y) * 0.48, Color(0.58, 0.30, 0.72, 0.14))


func _draw() -> void:
	if floor_state.is_empty():
		return
	_draw_rift_backdrop()
	var gs: Array = floor_state.get("grid_size", [11, 11])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var tiles: Dictionary = floor_state.get("tiles", {})
	var origin: Vector2 = _get_origin()
	var font: Font = get_theme_default_font()

	var exit_arr: Array = floor_state.get("exit_cell", [-1, -1])
	var exit_cell := Vector2i(int(exit_arr[0]), int(exit_arr[1]))

	var chests_by_cell: Dictionary = {}
	for ch_var: Variant in floor_state.get("chests", []):
		var ch: Dictionary = ch_var
		if not bool(ch.get("opened", false)):
			var chc: Array = ch.get("cell", [0, 0])
			chests_by_cell[Vector2i(int(chc[0]), int(chc[1]))] = ch

	var path_set: Dictionary = {}
	for p_cell: Vector2i in hover_path:
		path_set[p_cell] = true

	var floor_tex: Texture2D = SpriteLibraryRef.get_tile("tower_stone")
	var wall_tex: Texture2D = SpriteLibraryRef.get_tower_prop("wall_stone")
	var chest_tex: Texture2D = SpriteLibraryRef.get_tower_prop("chest_closed")
	var stairs_tex: Texture2D = SpriteLibraryRef.get_tower_prop("stairs_up")

	# 1. 地板與路徑預覽
	for s in range(grid_size.x + grid_size.y):
		for x in range(grid_size.x):
			var y: int = s - x
			if y < 0 or y >= grid_size.y:
				continue
			var c := Vector2i(x, y)
			var pos: Vector2 = IsoGridRef.cell_to_world(c, origin, TILE_W, TILE_H)
			if floor_tex != null:
				var f_tint: Color = Color(0.84, 0.72, 0.80) if ((x + y) % 2 == 0) else Color(0.76, 0.65, 0.72)
				if c == exit_cell:
					f_tint = Color(0.60, 1.05, 0.85)
				elif c == hover_cell:
					f_tint = f_tint.lightened(0.24)
				SpriteLibraryRef.draw_diamond_tile(self, floor_tex, pos, TILE_W, TILE_H, f_tint)
			else:
				var floor_col: Color = Color(0.32, 0.26, 0.30) if ((x + y) % 2 == 0) else Color(0.27, 0.22, 0.26)
				if c == exit_cell:
					floor_col = Color(0.34, 0.80, 0.62)
				elif c == hover_cell:
					floor_col = Color(0.55, 0.45, 0.52)
				IsoGridRef.draw_diamond(self, pos, floor_col, Color(0.14, 0.10, 0.14, 0.65), TILE_W, TILE_H)
			if path_set.has(c):
				var is_next_step: bool = (not hover_path.is_empty() and c == hover_path[0])
				IsoGridRef.draw_diamond(self, pos, Color(0.95, 0.85, 0.42, 0.45 if is_next_step else 0.22), Color(1, 0.92, 0.55, 0.55), TILE_W, TILE_H, 0.55)
			elif c == exit_cell and stairs_tex == null and font != null:
				draw_string(font, pos + Vector2(-18, 6), "出口", HORIZONTAL_ALIGNMENT_CENTER, -1, 17, Color(0.08, 0.16, 0.12))

	# 2. 靜態牆壁／寶箱／出口與動態實體（怪物／勇者）依深度統一排序
	var actors: Array[Dictionary] = []
	for e_var: Variant in floor_state.get("enemies", []):
		var e: Dictionary = e_var
		if not bool(e.get("alive", true)):
			continue
		var eid: String = str(e.get("instance_id", ""))
		var ec: Array = e.get("cell", [0, 0])
		var vpos: Vector2 = enemy_visual_cells.get(eid, Vector2(float(ec[0]), float(ec[1])))
		actors.append({"kind": "enemy", "depth": vpos.x + vpos.y, "vpos": vpos, "data": e})
	actors.append({"kind": "hero", "depth": visual_player_cell.x + visual_player_cell.y, "vpos": visual_player_cell, "data": {}})
	actors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["depth"]) < float(b["depth"]))

	var actor_idx: int = 0
	for s in range(grid_size.x + grid_size.y):
		for x in range(grid_size.x):
			var y: int = s - x
			if y < 0 or y >= grid_size.y:
				continue
			var c := Vector2i(x, y)
			var pos: Vector2 = IsoGridRef.cell_to_world(c, origin, TILE_W, TILE_H)
			var is_wall: bool = str(tiles.get("%d,%d" % [x, y], "wall")) == "wall"
			if is_wall:
				if wall_tex != null:
					SpriteLibraryRef.draw_bottom_aligned(self, wall_tex, pos + Vector2(0, TILE_H * 0.48), TILE_W * 0.88, Color(0.86, 0.72, 0.80), 0.04)
				else:
					IsoGridRef.draw_iso_box(self, pos, TILE_W * 0.96, TILE_H * 0.96, 36.0, Color(0.46, 0.38, 0.42), Color(0.34, 0.27, 0.31), Color(0.25, 0.20, 0.24))
			elif c == exit_cell and stairs_tex != null:
				SpriteLibraryRef.draw_bottom_aligned(self, stairs_tex, pos + Vector2(0, TILE_H * 0.34), TILE_W * 0.86, Color(0.86, 1.08, 0.96), 0.04)
				if font != null:
					draw_string(font, pos + Vector2(-18, -68), "出口", HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color(0.75, 1.0, 0.88))
			elif chests_by_cell.has(c):
				if chest_tex != null:
					SpriteLibraryRef.draw_bottom_aligned(self, chest_tex, pos + Vector2(0, TILE_H * 0.18), TILE_W * 0.56, Color(1, 1, 1), 0.04)
				else:
					IsoGridRef.draw_iso_box(self, pos, 44.0, 22.0, 24.0, Color(0.95, 0.78, 0.25), Color(0.75, 0.58, 0.16), Color(0.58, 0.42, 0.10))
				if font != null:
					draw_string(font, pos + Vector2(-16, -40), "寶箱", HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color(1, 1, 1))
		while actor_idx < actors.size() and int(floor(float(actors[actor_idx]["depth"]) + 0.5)) <= s:
			_draw_actor(actors[actor_idx], origin, font)
			actor_idx += 1

	while actor_idx < actors.size():
		_draw_actor(actors[actor_idx], origin, font)
		actor_idx += 1


func _draw_actor(entry: Dictionary, origin: Vector2, font: Font) -> void:
	var vpos: Vector2 = entry["vpos"]
	var base_pos := Vector2(
		origin.x + (vpos.x - vpos.y) * (TILE_W * 0.5),
		origin.y + (vpos.x + vpos.y) * (TILE_H * 0.5)
	)
	if str(entry["kind"]) == "hero":
		IsoGridRef.draw_diamond(self, base_pos, Color(0, 0, 0, 0.32), Color(0, 0, 0, 0), 50.0, 25.0)
		var body_pos: Vector2 = base_pos + Vector2(0.0, -player_hop_height) + player_lunge_offset
		var hero_tex: Texture2D = SpriteLibraryRef.get_hero()
		if hero_tex != null:
			SpriteLibraryRef.draw_bottom_aligned(self, hero_tex, body_pos + Vector2(0, 10.0), TILE_W * 0.68, Color(1, 1, 1), 0.04)
			if font != null:
				draw_string(font, body_pos + Vector2(-18, -70), "勇者", HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color(0.92, 0.98, 1.0))
		else:
			IsoGridRef.draw_iso_box(self, body_pos, 46.0, 23.0, 44.0, Color(0.38, 0.72, 1.0), Color(0.22, 0.52, 0.85), Color(0.16, 0.38, 0.68))
			if font != null:
				draw_string(font, body_pos + Vector2(-18, -50), "勇者", HORIZONTAL_ALIGNMENT_CENTER, -1, 16, Color(0.92, 0.98, 1.0))
	else:
		var e: Dictionary = entry["data"]
		var emp_elem: String = str(e.get("empowered_element", e.get("element", "physical")))
		var elem_col := Color(DataDB.get_element(emp_elem).get("color_hex", "#CCCCCC"))
		IsoGridRef.draw_diamond(self, base_pos, Color(elem_col.r, elem_col.g, elem_col.b, 0.28), Color(elem_col.r, elem_col.g, elem_col.b, 0.82), 58.0, 29.0)
		var e_pos: Vector2 = base_pos + Vector2(0.0, -enemy_hop_height)
		var e_def: Dictionary = DataDB.get_enemy(str(e.get("enemy_id", "")))
		var e_tex: Texture2D = SpriteLibraryRef.get_enemy(str(e_def.get("sprite_hint", "")))
		var hp_cur: int = max(0, int(e.get("hp", 0)))
		var hp_max: int = max(1, int(e.get("max_hp", 1)))
		var hp_ratio: float = clampf(float(hp_cur) / float(hp_max), 0.0, 1.0)
		var bar_y: float = -66.0 if e_tex != null else -44.0
		var bar_rect := Rect2(e_pos + Vector2(-28.0, bar_y), Vector2(56.0, 7.0))
		draw_rect(bar_rect, Color(0.08, 0.06, 0.10, 0.90))
		draw_rect(Rect2(bar_rect.position + Vector2(1, 1), Vector2((bar_rect.size.x - 2.0) * hp_ratio, bar_rect.size.y - 2.0)), Color(0.94, 0.36, 0.34).lerp(Color(0.36, 0.90, 0.48), hp_ratio))
		if e_tex != null:
			var e_tint: Color = Color(1, 1, 1).lerp(elem_col, 0.18)
			SpriteLibraryRef.draw_bottom_aligned(self, e_tex, e_pos + Vector2(0, 10.0), TILE_W * 0.72, e_tint, 0.04)
			if font != null:
				var el_zh: String = DataDB.get_element_display_name(emp_elem)
				draw_string(font, e_pos + Vector2(-32, bar_y - 4.0), "[%s]%d" % [el_zh, hp_cur], HORIZONTAL_ALIGNMENT_CENTER, -1, 14, elem_col.lightened(0.35))
		else:
			IsoGridRef.draw_iso_box(self, e_pos, 54.0, 27.0, 38.0, elem_col, elem_col.darkened(0.22), elem_col.darkened(0.38))
			if font != null:
				var el_zh_fb: String = DataDB.get_element_display_name(emp_elem)
				draw_string(font, e_pos + Vector2(-32, bar_y - 4.0), "[%s]%d" % [el_zh_fb, hp_cur], HORIZONTAL_ALIGNMENT_CENTER, -1, 14, elem_col.lightened(0.35))
