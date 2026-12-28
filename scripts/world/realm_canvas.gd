class_name RealmCanvas
extends Control
## 2.5D 等角（2:1）隨機秘境畫布：支援 5 大地形主題轉變、藍光菁英／金黃小黃王光環、鏡頭跟隨縮放平移與點擊回饋漣漪。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")
const CosmeticVFXRef = preload("res://scripts/world/cosmetic_vfx.gd")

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
var player_weapon_range: int = 1
var walkability_checker: Callable
var _ripples: Array[Dictionary] = []
var _trail_points: Array[Dictionary] = []
var _last_trail_cell := Vector2(-99.0, -99.0)
var _trail_seq: int = 0
var _particles: Array[Dictionary] = []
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
	var p_rng := RandomNumberGenerator.new()
	p_rng.seed = 202608
	for _i in range(28):
		_particles.append({
			"x": p_rng.randf(),
			"y": p_rng.randf(),
			"speed": p_rng.randf_range(0.03, 0.09),
			"size": p_rng.randf_range(2.2, 5.2),
			"phase": p_rng.randf_range(0.0, TAU)
		})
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
	if DisplayServer.get_name() != "headless":
		var trail_style: String = str(GameState.get_equipped_cosmetic_def("hero_trail").get("style", "none"))
		if trail_style != "none" and visual_player_cell.distance_to(_last_trail_cell) >= 0.16:
			_trail_points.append({"cell": visual_player_cell, "age": 0.0, "max_age": 0.56, "seed": _trail_seq})
			_trail_seq += 1
			_last_trail_cell = visual_player_cell
			while _trail_points.size() > 18:
				_trail_points.pop_front()
			need_redraw = true
	for i in range(_ripples.size() - 1, -1, -1):
		var rp: Dictionary = _ripples[i]
		rp["t"] = float(rp["t"]) + delta / 0.36
		if float(rp["t"]) >= 1.0:
			_ripples.remove_at(i)
		need_redraw = true
	for j in range(_trail_points.size() - 1, -1, -1):
		var tp: Dictionary = _trail_points[j]
		tp["age"] = float(tp["age"]) + delta
		if float(tp["age"]) >= float(tp["max_age"]):
			_trail_points.remove_at(j)
		need_redraw = true
	if need_redraw:
		queue_redraw()


func set_state(p_floor_state: Dictionary, p_player_cell: Vector2i, snap_visual: bool = true) -> void:
	floor_state = p_floor_state
	player_cell = p_player_cell
	if snap_visual:
		visual_player_cell = Vector2(float(p_player_cell.x), float(p_player_cell.y))
		_last_trail_cell = visual_player_cell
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
	var strips: int = 18
	for i in range(strips):
		var t: float = float(i) / float(strips)
		draw_rect(Rect2(0.0, size.y * t, size.x, (size.y / float(strips)) + 1.5), top_col.lerp(bot_col, t))
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 1.4)
	draw_circle(Vector2(size.x * 0.5, size.y * 0.46), minf(size.x, size.y) * (0.45 + 0.05 * pulse), Color(glow_col.r, glow_col.g, glow_col.b, 0.16))
	draw_circle(Vector2(size.x * 0.5, size.y * 0.46), minf(size.x, size.y) * 0.24, Color(glow_col.r, glow_col.g, glow_col.b, 0.09))

	# 環境詞綴氛圍光暈（例：血月紅暈、地熱暖邊、迷霧淡層）
	var affix: Dictionary = floor_state.get("floor_affix", {})
	if not affix.is_empty():
		var acol := Color(str(affix.get("color_hex", "#FFFFFF")))
		var aid: String = str(affix.get("id", ""))
		if aid == "blood_moon":
			draw_circle(Vector2(size.x * 0.18, size.y * 0.18), minf(size.x, size.y) * 0.18, Color(acol.r, acol.g, acol.b, 0.15 + 0.05 * pulse))
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.55, 0.08, 0.15, 0.09))
		elif aid == "scorching_ground":
			draw_rect(Rect2(0.0, size.y * 0.72, size.x, size.y * 0.28), Color(acol.r, acol.g, acol.b, 0.08 + 0.05 * pulse))
		elif aid == "thick_fog":
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.75, 0.82, 0.90, 0.06))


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

	var floor_a := Color(str(biome.get("floor_a", "#7E6796")))
	var floor_b := Color(str(biome.get("floor_b", "#6A5480")))
	var floor_edge := Color(str(biome.get("floor_edge", "#362745")))
	var wall_tint := Color(str(biome.get("wall_tint", "#9D80B8")))
	var hazard_a := Color(str(biome.get("hazard_a", "#2B1045")))
	var hazard_b := Color(str(biome.get("hazard_b", "#170728")))
	var accent_col := Color(str(biome.get("accent_color", "#E0A8FF")))
	var prop_style: String = str(biome.get("prop_style", "void_monolith"))
	var particle_type: String = str(biome.get("particle_type", "runes"))
	var biome_id: String = str(biome.get("id", "void_sanctum"))

	var exit_arr: Array = floor_state.get("exit_cell", [-1, -1])
	var exit_cell := Vector2i(int(exit_arr[0]), int(exit_arr[1]))
	var start_arr: Array = floor_state.get("start_cell", [-1, -1])
	var start_cell := Vector2i(int(start_arr[0]), int(start_arr[1]))

	var chests_by_cell: Dictionary = {}
	for ch_var: Variant in floor_state.get("chests", []):
		var ch: Dictionary = ch_var
		if not bool(ch.get("opened", false)):
			var chc: Array = ch.get("cell", [0, 0])
			chests_by_cell[Vector2i(int(chc[0]), int(chc[1]))] = ch

	var events_by_cell: Dictionary = {}
	for ev_var: Variant in floor_state.get("events", []):
		var ev: Dictionary = ev_var
		var evc: Array = ev.get("cell", [-1, -1])
		events_by_cell[Vector2i(int(evc[0]), int(evc[1]))] = ev

	var path_set: Dictionary = {}
	for p_cell: Vector2i in hover_path:
		path_set[p_cell] = true

	var chest_tex: Texture2D = SpriteLibraryRef.get_tower_prop("chest_closed")
	var stairs_tex: Texture2D = SpriteLibraryRef.get_tower_prop("stairs_up")

	# 1. 程序等角地貌地板（厚層邊緣石板、主題紋理與動態岩漿／冰河／沼澤／深淵）
	var portal_pulse: float = 0.5 + 0.5 * sin(_anim_time * 3.8)
	var slab_h: float = 12.0 * zoom
	for s in range(grid_size.x + grid_size.y):
		for x in range(grid_size.x):
			var y: int = s - x
			if y < 0 or y >= grid_size.y:
				continue
			var c := Vector2i(x, y)
			var pos: Vector2 = IsoGridRef.cell_to_world(c, origin, tw, th)
			var tile_type: String = str(tiles.get("%d,%d" % [x, y], "wall"))
			if tile_type == "chasm":
				_draw_chasm_tile(c, pos, tw, th, biome_id, hazard_a, hazard_b, accent_col)
			else:
				var top_col: Color = floor_a if ((x + y) % 2 == 0) else floor_b
				if c == exit_cell:
					top_col = Color(0.28, 0.86, 0.68).lerp(Color(0.62, 1.0, 0.88), portal_pulse)
				elif c == hover_cell:
					top_col = top_col.lightened(0.26)
				# 畫出立體石板厚度，讓橋樑與祭壇有懸空／高低落差層次感
				var left_p := pos + Vector2(-tw * 0.5, 0.0)
				var bot_p := pos + Vector2(0.0, th * 0.5)
				var right_p := pos + Vector2(tw * 0.5, 0.0)
				draw_colored_polygon(PackedVector2Array([left_p, bot_p, bot_p + Vector2(0, slab_h), left_p + Vector2(0, slab_h)]), floor_edge.darkened(0.18))
				draw_colored_polygon(PackedVector2Array([bot_p, right_p, right_p + Vector2(0, slab_h), bot_p + Vector2(0, slab_h)]), floor_edge.lightened(0.08))
				IsoGridRef.draw_diamond(self, pos, top_col, floor_edge.lightened(0.25), tw, th)
				if tile_type == "floor":
					_draw_biome_floor_detail(c, pos, tw, th, biome_id, accent_col, top_col)
					if c == start_cell:
						IsoGridRef.draw_diamond(self, pos, Color(0.55, 0.85, 1.0, 0.14), Color(0.70, 0.92, 1.0, 0.45), tw * 0.72, th * 0.72)

			if path_set.has(c):
				var is_next_step: bool = (not hover_path.is_empty() and c == hover_path[0])
				IsoGridRef.draw_diamond(self, pos, Color(0.95, 0.85, 0.42, 0.48 if is_next_step else 0.22), Color(1, 0.92, 0.55, 0.65), tw, th, 0.58)
			elif c == exit_cell and stairs_tex == null and font != null:
				draw_string(font, pos + Vector2(-22, 6), "傳送門", HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color(0.08, 0.16, 0.12))

	# 點擊回饋漣漪與移動星屑拖尾
	for rp: Dictionary in _ripples:
		var rcell: Vector2i = rp["cell"]
		var rt: float = clampf(float(rp["t"]), 0.0, 1.0)
		var rcol: Color = rp["color"]
		rcol.a = (1.0 - rt) * 0.92
		var rpos: Vector2 = IsoGridRef.cell_to_world(rcell, origin, tw, th)
		IsoGridRef.draw_diamond(self, rpos, Color(rcol.r, rcol.g, rcol.b, (1.0 - rt) * 0.28), rcol, tw, th, 0.35 + rt * 0.65)
	CosmeticVFXRef.draw_hero_trail(self, _trail_points, origin, tw, th, zoom, GameState.get_equipped_cosmetic_def("hero_trail"))

	# 2. 主題障礙／寶箱／傳送門／事件房與動態實體依深度排序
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
			var tile_type: String = str(tiles.get("%d,%d" % [x, y], "wall"))
			if tile_type == "wall":
				_draw_biome_obstacle(c, pos, tw, th, prop_style, wall_tint, accent_col, grid_size)
			elif c == exit_cell:
				var p_glow := Color(0.42, 0.98, 0.80, 0.28 + 0.18 * portal_pulse)
				IsoGridRef.draw_diamond(self, pos, p_glow, Color(0.78, 1.0, 0.92, 0.92), tw * 0.88, th * 0.88)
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
			elif events_by_cell.has(c):
				var ev: Dictionary = events_by_cell[c]
				var is_done: bool = bool(ev.get("resolved", false))
				var ev_col := Color(str(ev.get("color_hex", "#C48CFF")))
				if is_done:
					IsoGridRef.draw_diamond(self, pos, Color(0.28, 0.28, 0.34, 0.24), Color(0.52, 0.52, 0.58, 0.52), tw * 0.66, th * 0.66)
					if font != null:
						draw_string(font, pos + Vector2(-26, -12 * zoom), "已觸發", HORIZONTAL_ALIGNMENT_CENTER, 52, clampi(int(round(12 * sqrt(zoom))), 11, 16), Color(0.68, 0.70, 0.76))
				else:
					var ev_pulse: float = 0.5 + 0.5 * sin(_anim_time * 3.4 + float(x + y))
					IsoGridRef.draw_diamond(self, pos, Color(ev_col.r, ev_col.g, ev_col.b, 0.22 + 0.16 * ev_pulse), ev_col.lightened(0.22), tw * (0.72 + 0.06 * ev_pulse), th * (0.72 + 0.06 * ev_pulse))
					var bob: float = (18.0 + 5.0 * ev_pulse) * zoom
					var orb_pos := pos + Vector2(0.0, -bob)
					draw_circle(orb_pos, 10.0 * zoom, Color(ev_col.r, ev_col.g, ev_col.b, 0.34))
					draw_circle(orb_pos, 6.2 * zoom, ev_col.lightened(0.32))
					draw_line(pos, orb_pos + Vector2(0.0, 6.0 * zoom), Color(ev_col.r, ev_col.g, ev_col.b, 0.55), maxf(1.2, 1.8 * zoom))
					if font != null:
						draw_string(font, pos + Vector2(-34, -bob - 14.0 * zoom), "✦" + str(ev.get("short_label", "奇遇")), HORIZONTAL_ALIGNMENT_CENTER, 68, clampi(int(round(14 * sqrt(zoom))), 12, 19), ev_col.lightened(0.35))
		while actor_idx < actors.size() and int(floor(float(actors[actor_idx]["depth"]) + 0.5)) <= s:
			_draw_actor(actors[actor_idx], origin, tw, th, font)
			actor_idx += 1

	while actor_idx < actors.size():
		_draw_actor(actors[actor_idx], origin, tw, th, font)
		actor_idx += 1

	# 3. 動態環境粒子（飄雪／上升火星／孢子／岩塵／虛空符文）
	_draw_ambient_particles(particle_type, accent_col)


func _draw_chasm_tile(cell: Vector2i, pos: Vector2, tw: float, th: float, biome_id: String, haz_a: Color, haz_b: Color, accent: Color) -> void:
	var depth_pos: Vector2 = pos + Vector2(0.0, 10.0 * zoom)
	var phase: float = float(cell.x * 13 + cell.y * 7) * 0.65
	var wave: float = 0.5 + 0.5 * sin(_anim_time * 2.6 + phase)
	var base_c: Color = haz_a.lerp(haz_b, wave)
	IsoGridRef.draw_diamond(self, depth_pos, base_c, base_c.darkened(0.28), tw * 0.98, th * 0.98)
	if biome_id == "magma_rift":
		# 冒泡熔岩裂紋
		draw_circle(depth_pos + Vector2(sin(phase) * tw * 0.14, cos(phase) * th * 0.10), (3.5 + 2.5 * wave) * zoom, Color(1.0, 0.84, 0.25, 0.78))
		draw_line(depth_pos + Vector2(-tw * 0.22, -th * 0.06), depth_pos + Vector2(tw * 0.20, th * 0.08), Color(1.0, 0.78, 0.20, 0.62), maxf(1.2, 2.0 * zoom))
	elif biome_id == "frost_grotto":
		# 冰河水波反光
		draw_line(depth_pos + Vector2(-tw * 0.24, -th * 0.05 + wave * 3.0), depth_pos + Vector2(tw * 0.10, -th * 0.12 + wave * 3.0), Color(0.84, 0.96, 1.0, 0.52), maxf(1.2, 2.0 * zoom))
		draw_line(depth_pos + Vector2(-tw * 0.06, th * 0.12 - wave * 2.0), depth_pos + Vector2(tw * 0.26, th * 0.04 - wave * 2.0), Color(0.75, 0.94, 1.0, 0.38), maxf(1.0, 1.5 * zoom))
	elif biome_id == "moss_ruins":
		# 沼澤氣泡
		draw_arc(depth_pos + Vector2(sin(phase) * tw * 0.10, 0.0), (4.0 + 4.0 * wave) * zoom, 0.0, TAU, 10, Color(accent.r, accent.g, accent.b, 0.35), maxf(1.0, 1.5 * zoom))
	elif biome_id == "void_sanctum":
		# 虛空裂隙旋弧
		draw_arc(depth_pos, (8.0 + 4.0 * wave) * zoom, _anim_time + phase, _anim_time + phase + 2.1, 10, Color(accent.r, accent.g, accent.b, 0.55), maxf(1.0, 1.8 * zoom))


func _draw_biome_floor_detail(cell: Vector2i, pos: Vector2, tw: float, th: float, biome_id: String, accent: Color, floor_col: Color) -> void:
	var h: int = abs((cell.x * 73 + cell.y * 197) % 11)
	if h >= 6:
		return
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 2.2 + float(h))
	match biome_id:
		"moss_ruins":
			# 青苔點綴與細小石縫
			draw_circle(pos + Vector2((float(h) - 2.5) * 6.0 * zoom, (float(h % 3) - 1.0) * 4.5 * zoom), 4.5 * zoom, Color(0.24, 0.68, 0.30, 0.45))
			if h == 1 or h == 4:
				draw_circle(pos + Vector2(-tw * 0.14, th * 0.06), 2.3 * zoom, Color(0.95, 0.98, 0.55, 0.85))
		"frost_grotto":
			# 冰面反光斜線
			draw_line(pos + Vector2(-tw * 0.18, th * 0.04), pos + Vector2(tw * 0.14, -th * 0.10), Color(0.92, 0.99, 1.0, 0.42), maxf(1.0, 1.6 * zoom))
			if h <= 2:
				draw_circle(pos + Vector2(tw * 0.12, th * 0.05), 2.0 * zoom, Color(1.0, 1.0, 1.0, 0.55))
		"magma_rift":
			# 暗玄武岩上微亮岩漿細裂紋
			if h <= 3:
				var glow_a: float = 0.35 + 0.35 * pulse
				draw_line(pos + Vector2(-tw * 0.16, -th * 0.04), pos + Vector2(0.0, th * 0.05), Color(1.0, 0.55, 0.16, glow_a), maxf(1.0, 2.0 * zoom))
				draw_line(pos + Vector2(0.0, th * 0.05), pos + Vector2(tw * 0.18, -th * 0.06), Color(1.0, 0.78, 0.25, glow_a), maxf(1.0, 1.5 * zoom))
		"amber_chasm":
			# 琥珀礦脈閃點
			draw_line(pos + Vector2(-tw * 0.20, th * 0.06), pos + Vector2(tw * 0.16, -th * 0.06), floor_col.darkened(0.28), maxf(1.0, 1.4 * zoom))
			if h <= 2:
				draw_circle(pos + Vector2((float(h) - 1.0) * 8.0 * zoom, 2.0 * zoom), 3.0 * zoom, Color(accent.r, accent.g, accent.b, 0.65))
		"void_sanctum":
			# 符文星紋
			if h <= 2:
				draw_arc(pos, 10.0 * zoom, 0.0, TAU, 12, Color(accent.r, accent.g, accent.b, 0.26 + 0.20 * pulse), maxf(1.0, 1.4 * zoom))
				draw_circle(pos, 2.2 * zoom, Color(accent.r, accent.g, accent.b, 0.65))


func _draw_biome_obstacle(cell: Vector2i, pos: Vector2, tw: float, th: float, prop_style: String, wall_tint: Color, accent: Color, grid_size: Vector2i) -> void:
	var is_border: bool = (cell.x == 0 or cell.y == 0 or cell.x == grid_size.x - 1 or cell.y == grid_size.y - 1)
	var h: float = (26.0 if is_border else 42.0) * zoom
	var w_scale: float = 0.88 if is_border else 0.72
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 2.4 + float(cell.x + cell.y))

	match prop_style:
		"moss_pillar":
			# 青苔藤蔓石柱
			IsoGridRef.draw_iso_box(self, pos, tw * w_scale, th * w_scale, h, wall_tint.lightened(0.08), wall_tint.darkened(0.22), wall_tint.darkened(0.38))
			draw_circle(pos + Vector2(0.0, -h - 2.0 * zoom), tw * (0.20 if is_border else 0.24), Color(0.22, 0.62, 0.30, 0.96))
			draw_circle(pos + Vector2(-tw * 0.12, -h + 4.0 * zoom), tw * 0.14, Color(0.34, 0.78, 0.36, 0.95))
			draw_circle(pos + Vector2(tw * 0.10, -h + 2.0 * zoom), tw * 0.12, Color(0.45, 0.88, 0.45, 0.90))
		"ice_crystal":
			# 透藍多面冰晶尖柱
			var tip := pos + Vector2(0.0, -h * 1.28)
			var base_l := pos + Vector2(-tw * 0.28 * w_scale, 2.0 * zoom)
			var base_m := pos + Vector2(0.0, th * 0.36 * w_scale)
			var base_r := pos + Vector2(tw * 0.28 * w_scale, 2.0 * zoom)
			draw_colored_polygon(PackedVector2Array([base_l, base_m, tip]), Color(0.56, 0.86, 1.0, 0.92))
			draw_colored_polygon(PackedVector2Array([base_m, base_r, tip]), Color(0.32, 0.66, 0.92, 0.92))
			if not is_border:
				var tip2 := pos + Vector2(tw * 0.18, -h * 0.82)
				draw_colored_polygon(PackedVector2Array([base_m, pos + Vector2(tw * 0.34, -2.0 * zoom), tip2]), Color(0.76, 0.96, 1.0, 0.86))
			draw_line(base_m, tip, Color(0.95, 1.0, 1.0, 0.78), maxf(1.2, 2.0 * zoom))
		"magma_spire":
			# 暗黑火山岩錐＋脈動橘紅岩漿裂紋
			var m_tip := pos + Vector2(0.0, -h * 1.18)
			var ml := pos + Vector2(-tw * 0.32 * w_scale, 4.0 * zoom)
			var mm := pos + Vector2(0.0, th * 0.38 * w_scale)
			var mr := pos + Vector2(tw * 0.32 * w_scale, 4.0 * zoom)
			draw_colored_polygon(PackedVector2Array([ml, mm, m_tip]), Color(0.34, 0.22, 0.20, 0.98))
			draw_colored_polygon(PackedVector2Array([mm, mr, m_tip]), Color(0.20, 0.13, 0.12, 0.98))
			draw_line(pos + Vector2(-tw * 0.08, -h * 0.25), m_tip + Vector2(0.0, 4.0 * zoom), Color(1.0, 0.52 + 0.30 * pulse, 0.12, 0.92), maxf(1.5, 2.4 * zoom))
			if not is_border:
				draw_circle(m_tip, (4.5 + 2.0 * pulse) * zoom, Color(1.0, 0.72, 0.18, 0.55))
		"amber_cluster":
			# 琥珀結晶簇
			IsoGridRef.draw_iso_box(self, pos, tw * w_scale * 0.82, th * w_scale * 0.82, h * 0.55, wall_tint, wall_tint.darkened(0.25), wall_tint.darkened(0.42))
			var atip := pos + Vector2(-tw * 0.05, -h * 1.15)
			draw_colored_polygon(PackedVector2Array([pos + Vector2(-tw * 0.20, -h * 0.35), pos + Vector2(0.0, -h * 0.18), atip]), Color(0.98, 0.80, 0.30, 0.94))
			draw_colored_polygon(PackedVector2Array([pos + Vector2(0.0, -h * 0.18), pos + Vector2(tw * 0.16, -h * 0.35), atip]), Color(0.84, 0.56, 0.16, 0.94))
			if not is_border:
				draw_circle(atip, 3.8 * zoom, Color(1.0, 0.92, 0.52, 0.45 + 0.25 * pulse))
		_:
			# 虛空懸浮符文柱
			IsoGridRef.draw_iso_box(self, pos, tw * w_scale * 0.78, th * w_scale * 0.78, h * 0.35, wall_tint.darkened(0.22), wall_tint.darkened(0.40), wall_tint.darkened(0.55))
			var hover_y: float = (8.0 + 4.0 * pulse) * zoom if not is_border else 2.0 * zoom
			var ob_base := pos + Vector2(0.0, -h * 0.32 - hover_y)
			IsoGridRef.draw_iso_box(self, ob_base, tw * 0.38 * w_scale, th * 0.38 * w_scale, h * 0.78, Color(0.26, 0.16, 0.40), Color(0.18, 0.10, 0.30), Color(0.12, 0.06, 0.22))
			draw_circle(ob_base + Vector2(0.0, -h * 0.44), (4.0 + 1.8 * pulse) * zoom, Color(accent.r, accent.g, accent.b, 0.82))


func _draw_ambient_particles(particle_type: String, accent: Color) -> void:
	if _particles.is_empty() or size.x <= 10.0 or size.y <= 10.0:
		return
	for p: Dictionary in _particles:
		var spd: float = float(p["speed"])
		var ph: float = float(p["phase"])
		var sz: float = float(p["size"])
		var px: float = float(p["x"])
		var py: float = float(p["y"])
		var draw_pos := Vector2.ZERO
		var col := accent
		match particle_type:
			"snow":
				var ny: float = fposmod(py + _anim_time * spd, 1.0)
				var nx: float = fposmod(px + sin(_anim_time * 0.8 + ph) * 0.04 + _anim_time * spd * 0.18, 1.0)
				draw_pos = Vector2(nx * size.x, ny * size.y)
				col = Color(0.92, 0.98, 1.0, 0.55)
			"embers":
				var ny_e: float = fposmod(py - _anim_time * spd * 1.4, 1.0)
				var nx_e: float = fposmod(px + sin(_anim_time * 1.7 + ph) * 0.025, 1.0)
				draw_pos = Vector2(nx_e * size.x, ny_e * size.y)
				col = Color(1.0, 0.62 + 0.30 * sin(_anim_time * 4.0 + ph), 0.18, 0.68)
			"spores":
				var ny_s: float = fposmod(py - _anim_time * spd * 0.45, 1.0)
				var nx_s: float = fposmod(px + sin(_anim_time * 0.9 + ph) * 0.035, 1.0)
				draw_pos = Vector2(nx_s * size.x, ny_s * size.y)
				col = Color(0.62, 1.0, 0.66, 0.35 + 0.25 * sin(_anim_time * 2.2 + ph))
			"runes":
				var ny_r: float = fposmod(py - _anim_time * spd * 0.65, 1.0)
				var nx_r: float = fposmod(px + cos(_anim_time * 0.7 + ph) * 0.02, 1.0)
				draw_pos = Vector2(nx_r * size.x, ny_r * size.y)
				col = Color(accent.r, accent.g, accent.b, 0.40 + 0.28 * sin(_anim_time * 3.0 + ph))
				draw_rect(Rect2(draw_pos - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), col)
				continue
			_:
				var ny_d: float = fposmod(py + _anim_time * spd * 0.25, 1.0)
				var nx_d: float = fposmod(px + _anim_time * spd * 0.15, 1.0)
				draw_pos = Vector2(nx_d * size.x, ny_d * size.y)
				col = Color(accent.r, accent.g, accent.b, 0.32 + 0.20 * sin(_anim_time * 1.8 + ph))
		draw_circle(draw_pos, sz * 0.65, col)


func _draw_actor(entry: Dictionary, origin: Vector2, tw: float, th: float, font: Font) -> void:
	var vpos: Vector2 = entry["vpos"]
	var base_pos := Vector2(
		origin.x + (vpos.x - vpos.y) * (tw * 0.5),
		origin.y + (vpos.x + vpos.y) * (th * 0.5)
	)
	var fsz: int = clampi(int(round(14.0 * sqrt(zoom))), 12, 19)
	if str(entry["kind"]) == "hero":
		CosmeticVFXRef.draw_hero_aura(self, base_pos, tw, th, zoom, GameState.get_equipped_cosmetic_def("hero_aura"), _anim_time, 0.54)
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
		var emp_list: Array = e.get("empowered_elements", [str(e.get("empowered_element", e.get("element", "physical")))])
		if emp_list.is_empty():
			emp_list = [str(e.get("empowered_element", e.get("element", "physical")))]
		var emp_elem: String = str(emp_list[0])
		var is_dual: bool = bool(e.get("is_dual_element", false)) and emp_list.size() >= 2
		var sec_elem: String = str(emp_list[1]) if is_dual else ""
		var r_tier: String = str(e.get("rarity_tier", "normal"))
		var is_gold_boss: bool = (r_tier == "gold_boss")
		var is_elite: bool = (r_tier == "elite")
		var elem_col := Color(str(DataDB.get_element(emp_elem).get("color_hex", "#CCCCCC")))
		var sec_col := Color(str(DataDB.get_element(sec_elem).get("color_hex", "#FFFFFF"))) if is_dual else elem_col
		var pulse: float = 0.5 + 0.5 * sin(_anim_time * (4.2 if is_gold_boss else 2.8))

		# 菁英／小黃王專屬發光光環底座（雙屬性再加第二屬性外環）
		if is_gold_boss:
			var g_ring := Color(1.0, 0.84, 0.18, 0.36 + 0.20 * pulse)
			IsoGridRef.draw_diamond(self, base_pos, g_ring, Color(1.0, 0.94, 0.42, 0.98), tw * (0.86 + 0.06 * pulse), th * (0.86 + 0.06 * pulse))
			IsoGridRef.draw_diamond(self, base_pos, Color(0, 0, 0, 0), sec_col if is_dual else Color(1.0, 0.72, 0.12, 0.85), tw * 0.68, th * 0.68)
		elif is_elite:
			var b_ring := Color(0.24, 0.66, 1.0, 0.32 + 0.16 * pulse)
			IsoGridRef.draw_diamond(self, base_pos, b_ring, Color(0.58, 0.88, 1.0, 0.95), tw * 0.76, th * 0.76)
			if is_dual:
				IsoGridRef.draw_diamond(self, base_pos, Color(0, 0, 0, 0), sec_col, tw * 0.86, th * 0.86)
		else:
			IsoGridRef.draw_diamond(self, base_pos, Color(elem_col.r, elem_col.g, elem_col.b, 0.25), Color(elem_col.r, elem_col.g, elem_col.b, 0.75), tw * 0.56, th * 0.56)

		# 遠程武器可直射目標提示環（dist 2..player_weapon_range 且無牆阻擋）
		if player_weapon_range > 1:
			var ec_arr_r: Array = e.get("cell", [-1, -1])
			var ec_r := Vector2i(int(ec_arr_r[0]), int(ec_arr_r[1]))
			var r_dist: int = IsoGridRef.manhattan(player_cell, ec_r)
			if r_dist > 1 and r_dist <= player_weapon_range:
				var tiles_r: Dictionary = floor_state.get("tiles", {})
				var los_clear: bool = IsoGridRef.has_line_of_sight(player_cell, ec_r, func(c: Vector2i) -> bool:
					return str(tiles_r.get("%d,%d" % [c.x, c.y], "wall")) == "wall"
				)
				if los_clear:
					IsoGridRef.draw_diamond(self, base_pos, Color(0, 0, 0, 0), Color(1.0, 0.92, 0.35, 0.55 + 0.35 * pulse), tw * 0.96, th * 0.96)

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
			var el_zh: String = "%s/%s" % [DataDB.get_element_display_name(emp_elem), DataDB.get_element_display_name(sec_elem)] if is_dual else DataDB.get_element_display_name(emp_elem)
			var tag_prefix: String = "★王 " if is_gold_boss else ("◆菁 " if is_elite else "")
			var tag_col: Color = Color(1.0, 0.90, 0.28) if is_gold_boss else (Color(0.60, 0.90, 1.0) if is_elite else elem_col.lightened(0.35))
			draw_string(font, e_pos + Vector2(-72, bar_y - 5.0), "%s[%s]%d" % [tag_prefix, el_zh, hp_cur], HORIZONTAL_ALIGNMENT_CENTER, 144, fsz, tag_col)
			_draw_affix_badges(e.get("floor_affixes", []), e_pos + Vector2(0.0, bar_y - 22.0), font)


func _draw_affix_badges(affixes: Array, center_pos: Vector2, font: Font) -> void:
	if affixes.is_empty():
		return
	var chip_w: float = 20.0 * clampf(zoom, 0.85, 1.35)
	var gap: float = 3.0
	var total_w: float = float(affixes.size()) * chip_w + float(max(0, affixes.size() - 1)) * gap
	var start_x: float = center_pos.x - total_w * 0.5
	var fsz_b: int = clampi(int(round(11.0 * sqrt(zoom))), 10, 14)
	for i in range(affixes.size()):
		var af: Dictionary = affixes[i]
		var st: String = str(af.get("stat", ""))
		var short_t: String = "強"
		var bcol := Color(0.95, 0.65, 0.35)
		match st:
			"max_hp_inc":
				short_t = "生"
				bcol = Color(0.92, 0.34, 0.34)
			"damage_inc":
				short_t = "傷"
				bcol = Color(0.96, 0.56, 0.22)
			"crit_chance_inc":
				short_t = "暴"
				bcol = Color(0.96, 0.84, 0.24)
			"def_inc":
				short_t = "甲"
				bcol = Color(0.42, 0.80, 0.96)
			"speed_inc":
				short_t = "速"
				bcol = Color(0.48, 0.92, 0.66)
			"physical_lifesteal":
				short_t = "血"
				bcol = Color(0.88, 0.42, 0.82)
		var r := Rect2(start_x + float(i) * (chip_w + gap), center_pos.y - chip_w * 0.5, chip_w, chip_w * 0.92)
		draw_rect(r, Color(0.08, 0.06, 0.10, 0.86))
		draw_rect(r, bcol, false, 1.8)
		draw_string(font, Vector2(r.position.x, r.position.y + r.size.y - 3.0), short_t, HORIZONTAL_ALIGNMENT_CENTER, chip_w, fsz_b, bcol.lightened(0.32))

