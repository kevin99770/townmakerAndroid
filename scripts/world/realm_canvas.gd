class_name RealmCanvas
extends Control
## 2.5D 等角（2:1）隨機秘境畫布：支援 5 大地形主題轉變、藍光菁英／金黃小黃王光環、鏡頭跟隨縮放平移與點擊回饋漣漪。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")

signal tile_clicked(cell: Vector2i)
signal zoom_changed(new_zoom: float)

const TILE_W: float = 112.0
const TILE_H: float = 56.0
const MIN_ZOOM: float = 0.70
const MAX_ZOOM: float = 2.05
const DRAG_THRESHOLD_TOUCH: float = 18.0
const DRAG_THRESHOLD_MOUSE: float = 10.0

var floor_state: Dictionary = {}
var player_cell := Vector2i(1, 5)
var visual_player_cell := Vector2(1.0, 5.0)
var camera_focus_cell := Vector2(1.0, 5.0)
var follow_camera: bool = true
var zoom: float = 1.24
var pan_offset := Vector2.ZERO
var player_hop_height: float = 0.0
var player_lunge_offset := Vector2.ZERO
var enemy_visual_cells: Dictionary = {}
var enemy_hop_height: float = 0.0
var hover_cell := Vector2i(-1, -1)
var hover_path: Array[Vector2i] = []
var walkability_checker: Callable
var _ripples: Array[Dictionary] = []
var _anim_time: float = 0.0

var _active_touches: Dictionary = {}
var _touch_down_pos := Vector2.ZERO
var _touch_moved: bool = false
var _touch_ignored: bool = false
var _pinch_active: bool = false
var _pinch_prev_dist: float = 0.0
var _pinch_prev_center := Vector2.ZERO

var _mouse_down: bool = false
var _mouse_down_pos := Vector2.ZERO
var _mouse_last_pos := Vector2.ZERO
var _mouse_dragged: bool = false
var input_locked: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	if DisplayServer.get_name() == "headless":
		set_process(false)


func _process(delta: float) -> void:
	_anim_time += delta
	var need_redraw: bool = false
	# 有菁英／小黃王／出口傳送門時呈現柔光脈動
	if not floor_state.is_empty():
		need_redraw = true
	if follow_camera and camera_focus_cell.distance_to(visual_player_cell) > 0.01:
		camera_focus_cell = camera_focus_cell.lerp(visual_player_cell, minf(1.0, delta * 9.0))
		need_redraw = true
	for i in range(_ripples.size() - 1, -1, -1):
		var rp: Dictionary = _ripples[i]
		rp["t"] = float(rp["t"]) + delta / 0.36
		if float(rp["t"]) >= 1.0:
			_ripples.remove_at(i)
		need_redraw = true
	if need_redraw:
		queue_redraw()


func set_state(p_floor_state: Dictionary, p_player_cell: Vector2i, snap_visual: bool = true) -> void:
	floor_state = p_floor_state
	player_cell = p_player_cell
	if snap_visual:
		visual_player_cell = Vector2(float(p_player_cell.x), float(p_player_cell.y))
		if follow_camera and camera_focus_cell.distance_to(visual_player_cell) > 4.0:
			camera_focus_cell = visual_player_cell
		player_hop_height = 0.0
		player_lunge_offset = Vector2.ZERO
		enemy_hop_height = 0.0
		sync_enemy_visuals()
	queue_redraw()


func snap_camera_to_player() -> void:
	follow_camera = true
	pan_offset = Vector2.ZERO
	camera_focus_cell = visual_player_cell
	queue_redraw()


func zoom_by(factor: float) -> void:
	var next_zoom: float = clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(zoom, next_zoom):
		return
	zoom = next_zoom
	zoom_changed.emit(zoom)
	queue_redraw()


func reset_camera() -> void:
	zoom = 1.24
	pan_offset = Vector2.ZERO
	follow_camera = true
	camera_focus_cell = visual_player_cell
	zoom_changed.emit(zoom)
	queue_redraw()


func add_tap_ripple(cell: Vector2i, col: Color) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ripples.append({"cell": cell, "color": col, "t": 0.0})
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
	var tw: float = TILE_W * zoom
	var th: float = TILE_H * zoom
	var center: Vector2 = size * 0.5 + pan_offset + Vector2(0.0, 12.0)
	return Vector2(
		center.x - (camera_focus_cell.x - camera_focus_cell.y) * (tw * 0.5),
		center.y - (camera_focus_cell.x + camera_focus_cell.y) * (th * 0.5)
	)


func cell_to_world_pos(cell: Vector2) -> Vector2:
	var tw: float = TILE_W * zoom
	var th: float = TILE_H * zoom
	var origin: Vector2 = _get_origin()
	return Vector2(
		origin.x + (cell.x - cell.y) * (tw * 0.5),
		origin.y + (cell.x + cell.y) * (th * 0.5)
	)


func _update_hover_path() -> void:
	hover_path.clear()
	if floor_state.is_empty() or hover_cell == Vector2i(-1, -1) or hover_cell == player_cell:
		return
	if not walkability_checker.is_valid():
		return
	var gs: Array = floor_state.get("grid_size", [11, 11])
	hover_path = IsoGridRef.find_path(player_cell, hover_cell, Vector2i(int(gs[0]), int(gs[1])), walkability_checker)


func _clamp_pan() -> void:
	var max_x: float = 520.0 * zoom
	var max_y: float = 360.0 * zoom
	pan_offset.x = clampf(pan_offset.x, -max_x, max_x)
	pan_offset.y = clampf(pan_offset.y, -max_y, max_y)


func _gui_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if floor_state.is_empty():
		return
	var gs: Array = floor_state.get("grid_size", [11, 11])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var tw: float = TILE_W * zoom
	var th: float = TILE_H * zoom
	var origin: Vector2 = _get_origin()

	if event is InputEventScreenTouch:
		if event.pressed:
			_active_touches[event.index] = event.position
			if _active_touches.size() == 1:
				_touch_down_pos = event.position
				_touch_moved = false
				_pinch_active = false
				_touch_ignored = input_locked
			elif _active_touches.size() == 2:
				_pinch_active = true
				_touch_moved = true
				var pts: Array = _active_touches.values()
				_pinch_prev_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
				_pinch_prev_center = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
		else:
			var was_tap: bool = (_active_touches.size() == 1 and not _touch_moved and not _pinch_active and not _touch_ignored and not input_locked)
			_active_touches.erase(event.index)
			if _active_touches.is_empty():
				_pinch_active = false
				_touch_ignored = false
			elif _active_touches.size() == 1:
				_pinch_prev_dist = 0.0
			if was_tap:
				var c: Vector2i = IsoGridRef.world_to_cell(event.position, origin, tw, th)
				if IsoGridRef.is_in_bounds(c, grid_size):
					hover_path.clear()
					tile_clicked.emit(c)
		accept_event()
		return

	if event is InputEventScreenDrag:
		_active_touches[event.index] = event.position
		if _active_touches.size() >= 2:
			_pinch_active = true
			_touch_moved = true
			var pts: Array = _active_touches.values()
			var p0: Vector2 = pts[0]
			var p1: Vector2 = pts[1]
			var cur_dist: float = p0.distance_to(p1)
			var cur_center: Vector2 = (p0 + p1) * 0.5
			if _pinch_prev_dist > 10.0:
				follow_camera = false
				pan_offset += cur_center - _pinch_prev_center
				_clamp_pan()
				zoom_by(cur_dist / _pinch_prev_dist)
			_pinch_prev_dist = cur_dist
			_pinch_prev_center = cur_center
		elif _active_touches.size() == 1 and not _pinch_active:
			if event.position.distance_to(_touch_down_pos) > DRAG_THRESHOLD_TOUCH:
				_touch_moved = true
			if _touch_moved:
				follow_camera = false
				pan_offset += event.relative
				_clamp_pan()
				queue_redraw()
		accept_event()
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_by(1.12)
			accept_event()
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_by(0.89)
			accept_event()
			return
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_mouse_down = true
				_mouse_down_pos = event.position
				_mouse_last_pos = event.position
				_mouse_dragged = false
			else:
				var was_tap: bool = _mouse_down and not _mouse_dragged and not input_locked
				_mouse_down = false
				if was_tap:
					var c: Vector2i = IsoGridRef.world_to_cell(event.position, origin, tw, th)
					if IsoGridRef.is_in_bounds(c, grid_size):
						hover_path.clear()
						tile_clicked.emit(c)
			accept_event()
			return

	if event is InputEventMouseMotion:
		if _mouse_down:
			var delta: Vector2 = event.position - _mouse_last_pos
			_mouse_last_pos = event.position
			if event.position.distance_to(_mouse_down_pos) > DRAG_THRESHOLD_MOUSE:
				_mouse_dragged = true
			if _mouse_dragged:
				follow_camera = false
				pan_offset += delta
				_clamp_pan()
				queue_redraw()
		var c: Vector2i = IsoGridRef.world_to_cell(event.position, origin, tw, th)
		var next_hover: Vector2i = c if IsoGridRef.is_in_bounds(c, grid_size) else Vector2i(-1, -1)
		if next_hover != hover_cell:
			hover_cell = next_hover
			_update_hover_path()
			queue_redraw()


func _draw_biome_backdrop(biome: Dictionary) -> void:
	var top_col := Color(str(biome.get("bg_top", "#241730")))
	var bot_col := Color(str(biome.get("bg_bot", "#100917")))
	var glow_col := Color(str(biome.get("glow", "#9B58CC")))
	var strips: int = 16
	for i in range(strips):
		var t: float = float(i) / float(strips)
		draw_rect(Rect2(0.0, size.y * t, size.x, (size.y / float(strips)) + 1.5), top_col.lerp(bot_col, t))
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 1.4)
	draw_circle(Vector2(size.x * 0.5, size.y * 0.46), minf(size.x, size.y) * (0.44 + 0.04 * pulse), Color(glow_col.r, glow_col.g, glow_col.b, 0.13))


func _draw() -> void:
	if floor_state.is_empty():
		return
	var biome: Dictionary = floor_state.get("biome", {})
	_draw_biome_backdrop(biome)

	var gs: Array = floor_state.get("grid_size", [11, 11])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var tiles: Dictionary = floor_state.get("tiles", {})
	var tw: float = TILE_W * zoom
	var th: float = TILE_H * zoom
	var origin: Vector2 = _get_origin()
	var font: Font = get_theme_default_font()

	var floor_a := Color(str(biome.get("floor_a", "#B499C9")))
	var floor_b := Color(str(biome.get("floor_b", "#A288B8")))
	var wall_tint := Color(str(biome.get("wall_tint", "#9D80B8")))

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

	# 1. 地板、傳送門脈動與路徑預覽
	var portal_pulse: float = 0.5 + 0.5 * sin(_anim_time * 3.8)
	for s in range(grid_size.x + grid_size.y):
		for x in range(grid_size.x):
			var y: int = s - x
			if y < 0 or y >= grid_size.y:
				continue
			var c := Vector2i(x, y)
			var pos: Vector2 = IsoGridRef.cell_to_world(c, origin, tw, th)
			if floor_tex != null:
				var f_tint: Color = floor_a if ((x + y) % 2 == 0) else floor_b
				if c == exit_cell:
					f_tint = Color(0.56, 1.08, 0.90).lerp(Color(0.85, 1.25, 1.05), portal_pulse)
				elif c == hover_cell:
					f_tint = f_tint.lightened(0.24)
				SpriteLibraryRef.draw_diamond_tile(self, floor_tex, pos, tw, th, f_tint)
			else:
				var floor_col: Color = floor_a.darkened(0.45) if ((x + y) % 2 == 0) else floor_b.darkened(0.45)
				if c == exit_cell:
					floor_col = Color(0.30, 0.88, 0.68)
				elif c == hover_cell:
					floor_col = floor_col.lightened(0.25)
				IsoGridRef.draw_diamond(self, pos, floor_col, Color(0.14, 0.10, 0.14, 0.65), tw, th)
			if path_set.has(c):
				var is_next_step: bool = (not hover_path.is_empty() and c == hover_path[0])
				IsoGridRef.draw_diamond(self, pos, Color(0.95, 0.85, 0.42, 0.48 if is_next_step else 0.22), Color(1, 0.92, 0.55, 0.62), tw, th, 0.58)
			elif c == exit_cell and stairs_tex == null and font != null:
				draw_string(font, pos + Vector2(-22, 6), "傳送門", HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color(0.08, 0.16, 0.12))

	# 點擊回饋漣漪（立刻讓玩家知道觸控已被接收）
	for rp: Dictionary in _ripples:
		var rcell: Vector2i = rp["cell"]
		var rt: float = clampf(float(rp["t"]), 0.0, 1.0)
		var rcol: Color = rp["color"]
		rcol.a = (1.0 - rt) * 0.9
		var rpos: Vector2 = IsoGridRef.cell_to_world(rcell, origin, tw, th)
		IsoGridRef.draw_diamond(self, rpos, Color(rcol.r, rcol.g, rcol.b, (1.0 - rt) * 0.28), rcol, tw, th, 0.35 + rt * 0.65)

	# 2. 靜態牆壁／寶箱／傳送門與動態實體依深度統一排序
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
			var pos: Vector2 = IsoGridRef.cell_to_world(c, origin, tw, th)
			var is_wall: bool = str(tiles.get("%d,%d" % [x, y], "wall")) == "wall"
			if is_wall:
				if wall_tex != null:
					SpriteLibraryRef.draw_bottom_aligned(self, wall_tex, pos + Vector2(0, th * 0.48), tw * 0.88, wall_tint, 0.04)
				else:
					IsoGridRef.draw_iso_box(self, pos, tw * 0.96, th * 0.96, 36.0 * zoom, wall_tint, wall_tint.darkened(0.25), wall_tint.darkened(0.4))
			elif c == exit_cell:
				var p_glow := Color(0.42, 0.98, 0.80, 0.25 + 0.16 * portal_pulse)
				IsoGridRef.draw_diamond(self, pos, p_glow, Color(0.75, 1.0, 0.90, 0.85), tw * 0.88, th * 0.88)
				if stairs_tex != null:
					SpriteLibraryRef.draw_bottom_aligned(self, stairs_tex, pos + Vector2(0, th * 0.34), tw * 0.86, Color(0.84, 1.12, 0.96), 0.04)
				if font != null:
					draw_string(font, pos + Vector2(-34, -68 * zoom), "傳送門", HORIZONTAL_ALIGNMENT_CENTER, 68, clampi(int(round(15 * sqrt(zoom))), 13, 20), Color(0.75, 1.0, 0.88))
			elif chests_by_cell.has(c):
				if chest_tex != null:
					SpriteLibraryRef.draw_bottom_aligned(self, chest_tex, pos + Vector2(0, th * 0.18), tw * 0.56, Color(1, 1, 1), 0.04)
				else:
					IsoGridRef.draw_iso_box(self, pos, 44.0 * zoom, 22.0 * zoom, 24.0 * zoom, Color(0.95, 0.78, 0.25), Color(0.75, 0.58, 0.16), Color(0.58, 0.42, 0.10))
				if font != null:
					draw_string(font, pos + Vector2(-20, -40 * zoom), "寶箱", HORIZONTAL_ALIGNMENT_CENTER, 40, clampi(int(round(14 * sqrt(zoom))), 12, 18), Color(1, 0.96, 0.75))
		while actor_idx < actors.size() and int(floor(float(actors[actor_idx]["depth"]) + 0.5)) <= s:
			_draw_actor(actors[actor_idx], origin, tw, th, font)
			actor_idx += 1

	while actor_idx < actors.size():
		_draw_actor(actors[actor_idx], origin, tw, th, font)
		actor_idx += 1


func _draw_actor(entry: Dictionary, origin: Vector2, tw: float, th: float, font: Font) -> void:
	var vpos: Vector2 = entry["vpos"]
	var base_pos := Vector2(
		origin.x + (vpos.x - vpos.y) * (tw * 0.5),
		origin.y + (vpos.x + vpos.y) * (th * 0.5)
	)
	var fsz: int = clampi(int(round(14.0 * sqrt(zoom))), 12, 19)
	if str(entry["kind"]) == "hero":
		IsoGridRef.draw_diamond(self, base_pos, Color(0.35, 0.75, 1.0, 0.24), Color(0.72, 0.92, 1.0, 0.65), tw * 0.54, th * 0.54)
		var body_pos: Vector2 = base_pos + Vector2(0.0, -player_hop_height * zoom) + player_lunge_offset
		var hero_tex: Texture2D = SpriteLibraryRef.get_hero()
		if hero_tex != null:
			SpriteLibraryRef.draw_bottom_aligned(self, hero_tex, body_pos + Vector2(0, 10.0 * zoom), tw * 0.72, Color(1, 1, 1), 0.04)
			if font != null:
				draw_string(font, body_pos + Vector2(-24, -74 * zoom), "勇者", HORIZONTAL_ALIGNMENT_CENTER, 48, fsz, Color(0.92, 0.98, 1.0))
		else:
			IsoGridRef.draw_iso_box(self, body_pos, 46.0 * zoom, 23.0 * zoom, 44.0 * zoom, Color(0.38, 0.72, 1.0), Color(0.22, 0.52, 0.85), Color(0.16, 0.38, 0.68))
			if font != null:
				draw_string(font, body_pos + Vector2(-24, -52 * zoom), "勇者", HORIZONTAL_ALIGNMENT_CENTER, 48, fsz, Color(0.92, 0.98, 1.0))
	else:
		var e: Dictionary = entry["data"]
		var emp_elem: String = str(e.get("empowered_element", e.get("element", "physical")))
		var r_tier: String = str(e.get("rarity_tier", "normal"))
		var is_gold_boss: bool = (r_tier == "gold_boss")
		var is_elite: bool = (r_tier == "elite")
		var elem_col := Color(str(DataDB.get_element(emp_elem).get("color_hex", "#CCCCCC")))
		var pulse: float = 0.5 + 0.5 * sin(_anim_time * (4.2 if is_gold_boss else 2.8))

		# 菁英／小黃王專屬發光光環底座
		if is_gold_boss:
			var g_ring := Color(1.0, 0.84, 0.18, 0.36 + 0.20 * pulse)
			IsoGridRef.draw_diamond(self, base_pos, g_ring, Color(1.0, 0.94, 0.42, 0.98), tw * (0.86 + 0.06 * pulse), th * (0.86 + 0.06 * pulse))
			IsoGridRef.draw_diamond(self, base_pos, Color(0, 0, 0, 0), Color(1.0, 0.72, 0.12, 0.85), tw * 0.66, th * 0.66)
		elif is_elite:
			var b_ring := Color(0.24, 0.66, 1.0, 0.32 + 0.16 * pulse)
			IsoGridRef.draw_diamond(self, base_pos, b_ring, Color(0.58, 0.88, 1.0, 0.95), tw * 0.76, th * 0.76)
		else:
			IsoGridRef.draw_diamond(self, base_pos, Color(elem_col.r, elem_col.g, elem_col.b, 0.25), Color(elem_col.r, elem_col.g, elem_col.b, 0.75), tw * 0.56, th * 0.56)

		var size_mult: float = 1.20 if is_gold_boss else (1.08 if is_elite else 1.0)
		var e_pos: Vector2 = base_pos + Vector2(0.0, -enemy_hop_height * zoom)
		var e_def: Dictionary = DataDB.get_enemy(str(e.get("enemy_id", "")))
		var e_tex: Texture2D = SpriteLibraryRef.get_enemy(str(e_def.get("sprite_hint", "")))

		var hp_cur: int = max(0, int(e.get("hp", 0)))
		var hp_max: int = max(1, int(e.get("max_hp", 1)))
		var hp_ratio: float = clampf(float(hp_cur) / float(hp_max), 0.0, 1.0)
		var bar_w: float = (72.0 if is_gold_boss else (62.0 if is_elite else 54.0)) * zoom
		var bar_y: float = (-82.0 if is_gold_boss else (-72.0 if is_elite else -64.0)) * zoom if e_tex != null else -44.0 * zoom
		var bar_rect := Rect2(e_pos + Vector2(-bar_w * 0.5, bar_y), Vector2(bar_w, 7.0 * zoom))
		draw_rect(bar_rect, Color(0.08, 0.06, 0.10, 0.92))
		var bar_col: Color = Color(1.0, 0.82, 0.18) if is_gold_boss else (Color(0.42, 0.78, 1.0) if is_elite else Color(0.94, 0.36, 0.34).lerp(Color(0.36, 0.90, 0.48), hp_ratio))
		draw_rect(Rect2(bar_rect.position + Vector2(1, 1), Vector2((bar_rect.size.x - 2.0) * hp_ratio, bar_rect.size.y - 2.0)), bar_col)

		if e_tex != null:
			var e_tint: Color = Color(1.06, 1.0, 0.88) if is_gold_boss else (Color(0.88, 0.96, 1.12) if is_elite else Color(1, 1, 1).lerp(elem_col, 0.16))
			SpriteLibraryRef.draw_bottom_aligned(self, e_tex, e_pos + Vector2(0, 10.0 * zoom), tw * 0.74 * size_mult, e_tint, 0.04)
		else:
			IsoGridRef.draw_iso_box(self, e_pos, 54.0 * zoom * size_mult, 27.0 * zoom * size_mult, 38.0 * zoom * size_mult, elem_col, elem_col.darkened(0.22), elem_col.darkened(0.38))

		if font != null:
			var el_zh: String = DataDB.get_element_display_name(emp_elem)
			var tag_prefix: String = "★王 " if is_gold_boss else ("◆菁 " if is_elite else "")
			var tag_col: Color = Color(1.0, 0.90, 0.28) if is_gold_boss else (Color(0.60, 0.90, 1.0) if is_elite else elem_col.lightened(0.35))
			draw_string(font, e_pos + Vector2(-56, bar_y - 5.0), "%s[%s]%d" % [tag_prefix, el_zh, hp_cur], HORIZONTAL_ALIGNMENT_CENTER, 112, fsz, tag_col)
