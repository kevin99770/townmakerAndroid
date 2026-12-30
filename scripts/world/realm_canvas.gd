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
const IDLE_REDRAW_INTERVAL: float = 0.06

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
var _hover_path_set: Dictionary = {}
var player_weapon_range: int = 1
var walkability_checker: Callable
var _ripples: Array[Dictionary] = []
var _trail_points: Array[Dictionary] = []
var _last_trail_cell := Vector2(-99.0, -99.0)
var _trail_seq: int = 0
var _particles: Array[Dictionary] = []
var _anim_time: float = 0.0
var _idle_redraw_accum: float = 0.0

# 樓層與渲染快取（避免每幀重複做字串拼接、顏色解析、DataDB 查詢與 LoS 計算）
var _cached_grid_size := Vector2i(11, 11)
var _tile_types: PackedInt32Array = PackedInt32Array() # 0=floor, 1=wall, 2=chasm
var _tile_hashes: PackedInt32Array = PackedInt32Array()
var _c_biome_id: String = "void_sanctum"
var _c_prop_style: String = "void_monolith"
var _c_particle_type: String = "runes"
var _c_bg_top := Color("#241730")
var _c_bg_bot := Color("#100917")
var _c_glow := Color("#9B58CC")
var _c_floor_a := Color("#7E6796")
var _c_floor_b := Color("#6A5480")
var _c_floor_edge := Color("#362745")
var _c_wall_tint := Color("#9D80B8")
var _c_hazard_a := Color("#2B1045")
var _c_hazard_b := Color("#170728")
var _c_accent_col := Color("#E0A8FF")
var _c_affix_id: String = ""
var _c_affix_col := Color("#FFFFFF")
var _c_exit_cell := Vector2i(-1, -1)
var _c_start_cell := Vector2i(-1, -1)
var _c_chest_tex: Texture2D
var _c_stairs_tex: Texture2D
var _c_hero_tex: Texture2D
var _c_aura_def: Dictionary = {}
var _c_trail_def: Dictionary = {}
var _c_enemy_meta: Dictionary = {}
var _c_los_in_range: Dictionary = {}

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
	for _i in range(14):
		_particles.append({
			"x": p_rng.randf(),
			"y": p_rng.randf(),
			"speed": p_rng.randf_range(0.03, 0.09),
			"size": p_rng.randf_range(2.2, 4.8),
			"phase": p_rng.randf_range(0.0, TAU)
		})
	if DisplayServer.get_name() == "headless":
		set_process(false)


func _process(delta: float) -> void:
	_anim_time += delta
	var fast_redraw: bool = false
	if follow_camera and camera_focus_cell.distance_to(visual_player_cell) > 0.01:
		camera_focus_cell = camera_focus_cell.lerp(visual_player_cell, minf(1.0, delta * 9.0))
		fast_redraw = true
	if DisplayServer.get_name() != "headless":
		var trail_style: String = str(_c_trail_def.get("style", "none"))
		if trail_style != "none" and visual_player_cell.distance_to(_last_trail_cell) >= 0.16:
			_trail_points.append({"cell": visual_player_cell, "age": 0.0, "max_age": 0.56, "seed": _trail_seq})
			_trail_seq += 1
			_last_trail_cell = visual_player_cell
			while _trail_points.size() > 14:
				_trail_points.pop_front()
			fast_redraw = true
	for i in range(_ripples.size() - 1, -1, -1):
		var rp: Dictionary = _ripples[i]
		rp["t"] = float(rp["t"]) + delta / 0.36
		if float(rp["t"]) >= 1.0:
			_ripples.remove_at(i)
		fast_redraw = true
	for j in range(_trail_points.size() - 1, -1, -1):
		var tp: Dictionary = _trail_points[j]
		tp["age"] = float(tp["age"]) + delta
		if float(tp["age"]) >= float(tp["max_age"]):
			_trail_points.remove_at(j)
		fast_redraw = true
	if fast_redraw:
		_idle_redraw_accum = 0.0
		queue_redraw()
	elif not floor_state.is_empty():
		# 待機時節流至約 16 FPS，保留柔光／粒子動畫同時大幅降低手機發熱與掉幀
		_idle_redraw_accum += delta
		if _idle_redraw_accum >= IDLE_REDRAW_INTERVAL:
			_idle_redraw_accum = 0.0
			queue_redraw()


func _rebuild_floor_cache() -> void:
	if floor_state.is_empty():
		_tile_types.clear()
		_tile_hashes.clear()
		_c_enemy_meta.clear()
		_c_los_in_range.clear()
		return
	var gs: Array = floor_state.get("grid_size", [11, 11])
	_cached_grid_size = Vector2i(int(gs[0]), int(gs[1]))
	var total: int = _cached_grid_size.x * _cached_grid_size.y
	_tile_types.resize(total)
	_tile_hashes.resize(total)
	var tiles: Dictionary = floor_state.get("tiles", {})
	for y in range(_cached_grid_size.y):
		for x in range(_cached_grid_size.x):
			var idx: int = y * _cached_grid_size.x + x
			var tt: String = str(tiles.get("%d,%d" % [x, y], "wall"))
			_tile_types[idx] = 0 if tt == "floor" else (2 if tt == "chasm" else 1)
			_tile_hashes[idx] = abs((x * 73 + y * 197) % 11)

	var biome: Dictionary = floor_state.get("biome", {})
	_c_biome_id = str(biome.get("id", "void_sanctum"))
	_c_prop_style = str(biome.get("prop_style", "void_monolith"))
	_c_particle_type = str(biome.get("particle_type", "runes"))
	_c_bg_top = Color(str(biome.get("bg_top", "#241730")))
	_c_bg_bot = Color(str(biome.get("bg_bot", "#100917")))
	_c_glow = Color(str(biome.get("glow", "#9B58CC")))
	_c_floor_a = Color(str(biome.get("floor_a", "#7E6796")))
	_c_floor_b = Color(str(biome.get("floor_b", "#6A5480")))
	_c_floor_edge = Color(str(biome.get("floor_edge", "#362745")))
	_c_wall_tint = Color(str(biome.get("wall_tint", "#9D80B8")))
	_c_hazard_a = Color(str(biome.get("hazard_a", "#2B1045")))
	_c_hazard_b = Color(str(biome.get("hazard_b", "#170728")))
	_c_accent_col = Color(str(biome.get("accent_color", "#E0A8FF")))
	var affix: Dictionary = floor_state.get("floor_affix", {})
	_c_affix_id = str(affix.get("id", ""))
	_c_affix_col = Color(str(affix.get("color_hex", "#FFFFFF")))
	var exit_arr: Array = floor_state.get("exit_cell", [-1, -1])
	_c_exit_cell = Vector2i(int(exit_arr[0]), int(exit_arr[1]))
	var start_arr: Array = floor_state.get("start_cell", [-1, -1])
	_c_start_cell = Vector2i(int(start_arr[0]), int(start_arr[1]))
	_c_chest_tex = SpriteLibraryRef.get_tower_prop("chest_closed")
	_c_stairs_tex = SpriteLibraryRef.get_tower_prop("stairs_up")
	_c_hero_tex = SpriteLibraryRef.get_hero()
	_c_aura_def = GameState.get_equipped_cosmetic_def("hero_aura")
	_c_trail_def = GameState.get_equipped_cosmetic_def("hero_trail")

	_c_enemy_meta.clear()
	for e_var: Variant in floor_state.get("enemies", []):
		var e: Dictionary = e_var
		var eid: String = str(e.get("instance_id", ""))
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
		var e_def: Dictionary = DataDB.get_enemy(str(e.get("enemy_id", "")))
		var e_tex: Texture2D = SpriteLibraryRef.get_enemy(str(e_def.get("sprite_hint", "")))
		var el_zh: String = "%s/%s" % [DataDB.get_element_display_name(emp_elem), DataDB.get_element_display_name(sec_elem)] if is_dual else DataDB.get_element_display_name(emp_elem)
		_c_enemy_meta[eid] = {
			"tex": e_tex,
			"elem_col": elem_col,
			"sec_col": sec_col,
			"is_dual": is_dual,
			"is_gold_boss": is_gold_boss,
			"is_elite": is_elite,
			"size_mult": 1.20 if is_gold_boss else (1.08 if is_elite else 1.0),
			"el_zh": el_zh,
			"tag_prefix": "★王 " if is_gold_boss else ("◆菁 " if is_elite else ""),
			"tag_col": Color(1.0, 0.90, 0.28) if is_gold_boss else (Color(0.60, 0.90, 1.0) if is_elite else elem_col.lightened(0.35)),
			"tint": Color(1.06, 1.0, 0.88) if is_gold_boss else (Color(0.88, 0.96, 1.12) if is_elite else Color(1, 1, 1).lerp(elem_col, 0.16))
		}
	_rebuild_los_cache()


func _rebuild_los_cache() -> void:
	_c_los_in_range.clear()
	if player_weapon_range <= 1 or floor_state.is_empty():
		return
	var gw: int = _cached_grid_size.x
	var gh: int = _cached_grid_size.y
	for e_var: Variant in floor_state.get("enemies", []):
		var e: Dictionary = e_var
		if not bool(e.get("alive", true)):
			continue
		var ec_arr: Array = e.get("cell", [-1, -1])
		var ec := Vector2i(int(ec_arr[0]), int(ec_arr[1]))
		var d: int = IsoGridRef.manhattan(player_cell, ec)
		if d > 1 and d <= player_weapon_range:
			var clear: bool = IsoGridRef.has_line_of_sight(player_cell, ec, func(c: Vector2i) -> bool:
				if c.x < 0 or c.y < 0 or c.x >= gw or c.y >= gh:
					return true
				return _tile_types[c.y * gw + c.x] == 1
			)
			if clear:
				_c_los_in_range[str(e.get("instance_id", ""))] = true


func set_state(p_floor_state: Dictionary, p_player_cell: Vector2i, snap_visual: bool = true) -> void:
	floor_state = p_floor_state
	player_cell = p_player_cell
	_rebuild_floor_cache()
	if snap_visual:
		visual_player_cell = Vector2(float(p_player_cell.x), float(p_player_cell.y))
		_last_trail_cell = visual_player_cell
		if follow_camera and camera_focus_cell.distance_to(visual_player_cell) > 4.0:
			camera_focus_cell = visual_player_cell
		player_hop_height = 0.0
		player_lunge_offset = Vector2.ZERO
		enemy_hop_height = 0.0
		sync_enemy_visuals()
	_idle_redraw_accum = 0.0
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
	_hover_path_set.clear()
	if floor_state.is_empty() or hover_cell == Vector2i(-1, -1) or hover_cell == player_cell:
		return
	if not walkability_checker.is_valid():
		return
	hover_path = IsoGridRef.find_path(player_cell, hover_cell, _cached_grid_size, walkability_checker)
	for p_cell: Vector2i in hover_path:
		_hover_path_set[p_cell] = true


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


func _draw_biome_backdrop() -> void:
	var strips: int = 6
	var strip_h: float = (size.y / float(strips)) + 1.5
	for i in range(strips):
		var t: float = float(i) / float(strips)
		draw_rect(Rect2(0.0, size.y * t, size.x, strip_h), _c_bg_top.lerp(_c_bg_bot, t))
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 1.4)
	var min_dim: float = minf(size.x, size.y)
	draw_circle(Vector2(size.x * 0.5, size.y * 0.46), min_dim * (0.44 + 0.04 * pulse), Color(_c_glow.r, _c_glow.g, _c_glow.b, 0.14))

	if not _c_affix_id.is_empty():
		if _c_affix_id == "blood_moon":
			draw_circle(Vector2(size.x * 0.18, size.y * 0.18), min_dim * 0.18, Color(_c_affix_col.r, _c_affix_col.g, _c_affix_col.b, 0.14 + 0.04 * pulse))
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.55, 0.08, 0.15, 0.08))
		elif _c_affix_id == "scorching_ground":
			draw_rect(Rect2(0.0, size.y * 0.72, size.x, size.y * 0.28), Color(_c_affix_col.r, _c_affix_col.g, _c_affix_col.b, 0.08 + 0.04 * pulse))
		elif _c_affix_id == "thick_fog":
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.75, 0.82, 0.90, 0.06))


func _draw() -> void:
	if floor_state.is_empty() or _tile_types.is_empty():
		return
	_draw_biome_backdrop()

	var gw: int = _cached_grid_size.x
	var gh: int = _cached_grid_size.y
	var tw: float = TILE_W * zoom
	var th: float = TILE_H * zoom
	var origin: Vector2 = _get_origin()
	var font: Font = get_theme_default_font()

	var cull_min_x: float = -tw
	var cull_max_x: float = size.x + tw
	var cull_min_y: float = -th - 110.0 * zoom
	var cull_max_y: float = size.y + th + 48.0 * zoom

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

	# 1. 程序等角地貌地板（使用預建索引陣列＋視窗裁剪）
	var portal_pulse: float = 0.5 + 0.5 * sin(_anim_time * 3.8)
	var slab_h: float = 12.0 * zoom
	var edge_dark: Color = _c_floor_edge.darkened(0.18)
	var edge_light: Color = _c_floor_edge.lightened(0.08)
	var edge_line: Color = _c_floor_edge.lightened(0.25)
	for s in range(gw + gh):
		for x in range(gw):
			var y: int = s - x
			if y < 0 or y >= gh:
				continue
			var pos: Vector2 = IsoGridRef.cell_to_world(Vector2i(x, y), origin, tw, th)
			if pos.x < cull_min_x or pos.x > cull_max_x or pos.y < cull_min_y or pos.y > cull_max_y:
				continue
			var c := Vector2i(x, y)
			var idx: int = y * gw + x
			var tt: int = _tile_types[idx]
			if tt == 2:
				_draw_chasm_tile(c, pos, tw, th, _c_biome_id, _c_hazard_a, _c_hazard_b, _c_accent_col)
			else:
				var top_col: Color = _c_floor_a if ((x + y) % 2 == 0) else _c_floor_b
				if c == _c_exit_cell:
					top_col = Color(0.28, 0.86, 0.68).lerp(Color(0.62, 1.0, 0.88), portal_pulse)
				elif c == hover_cell:
					top_col = top_col.lightened(0.26)
				var left_p := pos + Vector2(-tw * 0.5, 0.0)
				var bot_p := pos + Vector2(0.0, th * 0.5)
				var right_p := pos + Vector2(tw * 0.5, 0.0)
				draw_colored_polygon(PackedVector2Array([left_p, bot_p, bot_p + Vector2(0, slab_h), left_p + Vector2(0, slab_h)]), edge_dark)
				draw_colored_polygon(PackedVector2Array([bot_p, right_p, right_p + Vector2(0, slab_h), bot_p + Vector2(0, slab_h)]), edge_light)
				IsoGridRef.draw_diamond(self, pos, top_col, edge_line, tw, th)
				if tt == 0:
					_draw_biome_floor_detail(_tile_hashes[idx], pos, tw, th, _c_biome_id, _c_accent_col, top_col)
					if c == _c_start_cell:
						IsoGridRef.draw_diamond(self, pos, Color(0.55, 0.85, 1.0, 0.14), Color(0.70, 0.92, 1.0, 0.45), tw * 0.72, th * 0.72)

			if _hover_path_set.has(c):
				var is_next_step: bool = (not hover_path.is_empty() and c == hover_path[0])
				IsoGridRef.draw_diamond(self, pos, Color(0.95, 0.85, 0.42, 0.48 if is_next_step else 0.22), Color(1, 0.92, 0.55, 0.65), tw, th, 0.58)
			elif c == _c_exit_cell and _c_stairs_tex == null and font != null:
				draw_string(font, pos + Vector2(-22, 6), "傳送門", HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color(0.08, 0.16, 0.12))

	# 點擊回饋漣漪與移動星屑拖尾
	for rp: Dictionary in _ripples:
		var rcell: Vector2i = rp["cell"]
		var rt: float = clampf(float(rp["t"]), 0.0, 1.0)
		var rcol: Color = rp["color"]
		rcol.a = (1.0 - rt) * 0.92
		var rpos: Vector2 = IsoGridRef.cell_to_world(rcell, origin, tw, th)
		IsoGridRef.draw_diamond(self, rpos, Color(rcol.r, rcol.g, rcol.b, (1.0 - rt) * 0.28), rcol, tw, th, 0.35 + rt * 0.65)
	CosmeticVFXRef.draw_hero_trail(self, _trail_points, origin, tw, th, zoom, _c_trail_def)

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
	for s in range(gw + gh):
		for x in range(gw):
			var y: int = s - x
			if y < 0 or y >= gh:
				continue
			var c := Vector2i(x, y)
			var pos: Vector2 = IsoGridRef.cell_to_world(c, origin, tw, th)
			if pos.x >= cull_min_x and pos.x <= cull_max_x and pos.y >= cull_min_y and pos.y <= cull_max_y:
				var tt2: int = _tile_types[y * gw + x]
				if tt2 == 1:
					_draw_biome_obstacle(c, pos, tw, th, _c_prop_style, _c_wall_tint, _c_accent_col, _cached_grid_size)
				elif c == _c_exit_cell:
					var p_glow := Color(0.42, 0.98, 0.80, 0.28 + 0.18 * portal_pulse)
					IsoGridRef.draw_diamond(self, pos, p_glow, Color(0.78, 1.0, 0.92, 0.92), tw * 0.88, th * 0.88)
					if _c_stairs_tex != null:
						SpriteLibraryRef.draw_bottom_aligned(self, _c_stairs_tex, pos + Vector2(0, th * 0.34), tw * 0.86, Color(0.84, 1.12, 0.96), 0.04)
					if font != null:
						draw_string(font, pos + Vector2(-34, -68 * zoom), "傳送門", HORIZONTAL_ALIGNMENT_CENTER, 68, clampi(int(round(15 * sqrt(zoom))), 13, 20), Color(0.75, 1.0, 0.88))
				elif chests_by_cell.has(c):
					if _c_chest_tex != null:
						SpriteLibraryRef.draw_bottom_aligned(self, _c_chest_tex, pos + Vector2(0, th * 0.18), tw * 0.56, Color(1, 1, 1), 0.04)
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

	# 3. 動態環境粒子（精簡為 14 顆方點四邊形，大幅降低 Android 繪製三角數）
	_draw_ambient_particles(_c_particle_type, _c_accent_col)


func _draw_chasm_tile(cell: Vector2i, pos: Vector2, tw: float, th: float, biome_id: String, haz_a: Color, haz_b: Color, accent: Color) -> void:
	var depth_pos: Vector2 = pos + Vector2(0.0, 10.0 * zoom)
	var phase: float = float(cell.x * 13 + cell.y * 7) * 0.65
	var wave: float = 0.5 + 0.5 * sin(_anim_time * 2.6 + phase)
	var base_c: Color = haz_a.lerp(haz_b, wave)
	IsoGridRef.draw_diamond(self, depth_pos, base_c, base_c.darkened(0.28), tw * 0.98, th * 0.98)
	if biome_id == "magma_rift":
		var b_sz: float = (4.5 + 2.5 * wave) * zoom
		draw_rect(Rect2(depth_pos + Vector2(sin(phase) * tw * 0.14, cos(phase) * th * 0.10) - Vector2(b_sz * 0.5, b_sz * 0.5), Vector2(b_sz, b_sz)), Color(1.0, 0.84, 0.25, 0.78))
		draw_line(depth_pos + Vector2(-tw * 0.22, -th * 0.06), depth_pos + Vector2(tw * 0.20, th * 0.08), Color(1.0, 0.78, 0.20, 0.62), maxf(1.2, 2.0 * zoom))
	elif biome_id == "frost_grotto":
		draw_line(depth_pos + Vector2(-tw * 0.24, -th * 0.05 + wave * 3.0), depth_pos + Vector2(tw * 0.10, -th * 0.12 + wave * 3.0), Color(0.84, 0.96, 1.0, 0.52), maxf(1.2, 2.0 * zoom))
	elif biome_id == "moss_ruins":
		var ms: float = (4.0 + 3.0 * wave) * zoom
		draw_rect(Rect2(depth_pos + Vector2(sin(phase) * tw * 0.10 - ms * 0.5, -ms * 0.5), Vector2(ms, ms)), Color(accent.r, accent.g, accent.b, 0.35), false, 1.3)
	elif biome_id == "void_sanctum":
		draw_arc(depth_pos, (8.0 + 4.0 * wave) * zoom, _anim_time + phase, _anim_time + phase + 2.1, 8, Color(accent.r, accent.g, accent.b, 0.55), maxf(1.0, 1.6 * zoom))


func _draw_biome_floor_detail(h: int, pos: Vector2, tw: float, th: float, biome_id: String, accent: Color, floor_col: Color) -> void:
	if h >= 6:
		return
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 2.2 + float(h))
	match biome_id:
		"moss_ruins":
			var msz: float = 6.0 * zoom
			draw_rect(Rect2(pos + Vector2((float(h) - 2.5) * 6.0 * zoom, (float(h % 3) - 1.0) * 4.5 * zoom), Vector2(msz, msz * 0.72)), Color(0.24, 0.68, 0.30, 0.45))
			if h == 1 or h == 4:
				var fs: float = 3.6 * zoom
				draw_rect(Rect2(pos + Vector2(-tw * 0.14, th * 0.06), Vector2(fs, fs)), Color(0.95, 0.98, 0.55, 0.85))
		"frost_grotto":
			draw_line(pos + Vector2(-tw * 0.18, th * 0.04), pos + Vector2(tw * 0.14, -th * 0.10), Color(0.92, 0.99, 1.0, 0.42), maxf(1.0, 1.5 * zoom))
		"magma_rift":
			if h <= 3:
				var glow_a: float = 0.35 + 0.35 * pulse
				draw_line(pos + Vector2(-tw * 0.16, -th * 0.04), pos + Vector2(tw * 0.14, th * 0.04), Color(1.0, 0.60, 0.18, glow_a), maxf(1.0, 1.8 * zoom))
		"amber_chasm":
			draw_line(pos + Vector2(-tw * 0.20, th * 0.06), pos + Vector2(tw * 0.16, -th * 0.06), floor_col.darkened(0.28), maxf(1.0, 1.4 * zoom))
			if h <= 2:
				var asz: float = 4.2 * zoom
				draw_rect(Rect2(pos + Vector2((float(h) - 1.0) * 8.0 * zoom, 2.0 * zoom), Vector2(asz, asz)), Color(accent.r, accent.g, accent.b, 0.65))
		"void_sanctum":
			if h <= 2:
				var vsz: float = 12.0 * zoom
				draw_rect(Rect2(pos - Vector2(vsz * 0.5, vsz * 0.3), Vector2(vsz, vsz * 0.6)), Color(accent.r, accent.g, accent.b, 0.24 + 0.18 * pulse), false, 1.2)


func _draw_biome_obstacle(cell: Vector2i, pos: Vector2, tw: float, th: float, prop_style: String, wall_tint: Color, accent: Color, grid_size: Vector2i) -> void:
	var is_border: bool = (cell.x == 0 or cell.y == 0 or cell.x == grid_size.x - 1 or cell.y == grid_size.y - 1)
	var h: float = (26.0 if is_border else 42.0) * zoom
	var w_scale: float = 0.88 if is_border else 0.72
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 2.4 + float(cell.x + cell.y))

	match prop_style:
		"moss_pillar":
			IsoGridRef.draw_iso_box(self, pos, tw * w_scale, th * w_scale, h, wall_tint.lightened(0.08), wall_tint.darkened(0.22), wall_tint.darkened(0.38))
			draw_circle(pos + Vector2(0.0, -h - 2.0 * zoom), tw * (0.20 if is_border else 0.24), Color(0.22, 0.62, 0.30, 0.96))
		"ice_crystal":
			var tip := pos + Vector2(0.0, -h * 1.28)
			var base_l := pos + Vector2(-tw * 0.28 * w_scale, 2.0 * zoom)
			var base_m := pos + Vector2(0.0, th * 0.36 * w_scale)
			var base_r := pos + Vector2(tw * 0.28 * w_scale, 2.0 * zoom)
			draw_colored_polygon(PackedVector2Array([base_l, base_m, tip]), Color(0.56, 0.86, 1.0, 0.92))
			draw_colored_polygon(PackedVector2Array([base_m, base_r, tip]), Color(0.32, 0.66, 0.92, 0.92))
			draw_line(base_m, tip, Color(0.95, 1.0, 1.0, 0.78), maxf(1.2, 2.0 * zoom))
		"magma_spire":
			var m_tip := pos + Vector2(0.0, -h * 1.18)
			var ml := pos + Vector2(-tw * 0.32 * w_scale, 4.0 * zoom)
			var mm := pos + Vector2(0.0, th * 0.38 * w_scale)
			var mr := pos + Vector2(tw * 0.32 * w_scale, 4.0 * zoom)
			draw_colored_polygon(PackedVector2Array([ml, mm, m_tip]), Color(0.34, 0.22, 0.20, 0.98))
			draw_colored_polygon(PackedVector2Array([mm, mr, m_tip]), Color(0.20, 0.13, 0.12, 0.98))
			draw_line(pos + Vector2(-tw * 0.08, -h * 0.25), m_tip + Vector2(0.0, 4.0 * zoom), Color(1.0, 0.52 + 0.30 * pulse, 0.12, 0.92), maxf(1.5, 2.2 * zoom))
		"amber_cluster":
			IsoGridRef.draw_iso_box(self, pos, tw * w_scale * 0.82, th * w_scale * 0.82, h * 0.55, wall_tint, wall_tint.darkened(0.25), wall_tint.darkened(0.42))
			var atip := pos + Vector2(-tw * 0.05, -h * 1.15)
			draw_colored_polygon(PackedVector2Array([pos + Vector2(-tw * 0.20, -h * 0.35), pos + Vector2(0.0, -h * 0.18), atip]), Color(0.98, 0.80, 0.30, 0.94))
			draw_colored_polygon(PackedVector2Array([pos + Vector2(0.0, -h * 0.18), pos + Vector2(tw * 0.16, -h * 0.35), atip]), Color(0.84, 0.56, 0.16, 0.94))
		_:
			IsoGridRef.draw_iso_box(self, pos, tw * w_scale * 0.78, th * w_scale * 0.78, h * 0.35, wall_tint.darkened(0.22), wall_tint.darkened(0.40), wall_tint.darkened(0.55))
			var hover_y: float = (8.0 + 4.0 * pulse) * zoom if not is_border else 2.0 * zoom
			var ob_base := pos + Vector2(0.0, -h * 0.32 - hover_y)
			IsoGridRef.draw_iso_box(self, ob_base, tw * 0.38 * w_scale, th * 0.38 * w_scale, h * 0.78, Color(0.26, 0.16, 0.40), Color(0.18, 0.10, 0.30), Color(0.12, 0.06, 0.22))
			var osz: float = (5.0 + 2.0 * pulse) * zoom
			draw_rect(Rect2(ob_base + Vector2(-osz * 0.5, -h * 0.44 - osz * 0.5), Vector2(osz, osz)), Color(accent.r, accent.g, accent.b, 0.82))


func _draw_ambient_particles(particle_type: String, accent: Color) -> void:
	if _particles.is_empty() or size.x <= 10.0 or size.y <= 10.0:
		return
	for p: Dictionary in _particles:
		var spd: float = float(p["speed"])
		var ph: float = float(p["phase"])
		var sz: float = float(p["size"]) * 1.15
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
			_:
				var ny_d: float = fposmod(py + _anim_time * spd * 0.25, 1.0)
				var nx_d: float = fposmod(px + _anim_time * spd * 0.15, 1.0)
				draw_pos = Vector2(nx_d * size.x, ny_d * size.y)
				col = Color(accent.r, accent.g, accent.b, 0.32 + 0.20 * sin(_anim_time * 1.8 + ph))
		draw_rect(Rect2(draw_pos - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), col)


func _draw_actor(entry: Dictionary, origin: Vector2, tw: float, th: float, font: Font) -> void:
	var vpos: Vector2 = entry["vpos"]
	var base_pos := Vector2(
		origin.x + (vpos.x - vpos.y) * (tw * 0.5),
		origin.y + (vpos.x + vpos.y) * (th * 0.5)
	)
	var fsz: int = clampi(int(round(14.0 * sqrt(zoom))), 12, 19)
	if str(entry["kind"]) == "hero":
		CosmeticVFXRef.draw_hero_aura(self, base_pos, tw, th, zoom, _c_aura_def, _anim_time, 0.54)
		var body_pos: Vector2 = base_pos + Vector2(0.0, -player_hop_height * zoom) + player_lunge_offset
		if _c_hero_tex != null:
			SpriteLibraryRef.draw_bottom_aligned(self, _c_hero_tex, body_pos + Vector2(0, 10.0 * zoom), tw * 0.72, Color(1, 1, 1), 0.04)
			if font != null:
				draw_string(font, body_pos + Vector2(-24, -74 * zoom), "勇者", HORIZONTAL_ALIGNMENT_CENTER, 48, fsz, Color(0.92, 0.98, 1.0))
		else:
			IsoGridRef.draw_iso_box(self, body_pos, 46.0 * zoom, 23.0 * zoom, 44.0 * zoom, Color(0.38, 0.72, 1.0), Color(0.22, 0.52, 0.85), Color(0.16, 0.38, 0.68))
			if font != null:
				draw_string(font, body_pos + Vector2(-24, -52 * zoom), "勇者", HORIZONTAL_ALIGNMENT_CENTER, 48, fsz, Color(0.92, 0.98, 1.0))
	else:
		var e: Dictionary = entry["data"]
		var eid: String = str(e.get("instance_id", ""))
		var meta: Dictionary = _c_enemy_meta.get(eid, {})
		var is_dual: bool = bool(meta.get("is_dual", false))
		var is_gold_boss: bool = bool(meta.get("is_gold_boss", false))
		var is_elite: bool = bool(meta.get("is_elite", false))
		var elem_col: Color = meta.get("elem_col", Color("#CCCCCC"))
		var sec_col: Color = meta.get("sec_col", elem_col)
		var pulse: float = 0.5 + 0.5 * sin(_anim_time * (4.2 if is_gold_boss else 2.8))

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

		# 遠程武器可直射目標提示環（直接查快取，零逐幀 LoS 運算）
		if _c_los_in_range.has(eid):
			IsoGridRef.draw_diamond(self, base_pos, Color(0, 0, 0, 0), Color(1.0, 0.92, 0.35, 0.55 + 0.35 * pulse), tw * 0.96, th * 0.96)

		var size_mult: float = float(meta.get("size_mult", 1.0))
		var e_pos: Vector2 = base_pos + Vector2(0.0, -enemy_hop_height * zoom)
		var e_tex: Texture2D = meta.get("tex", null)

		var hp_cur: int = max(0, int(e.get("hp", 0)))
		var hp_max: int = max(1, int(e.get("max_hp", 1)))
		var hp_ratio: float = clampf(float(hp_cur) / float(hp_max), 0.0, 1.0)
		var bar_w: float = (72.0 if is_gold_boss else (62.0 if is_elite else 54.0)) * zoom
		var bar_y: float = (-82.0 if is_gold_boss else (-72.0 if is_elite else -64.0)) * zoom if e_tex != null else -44.0 * zoom
		var bar_rect := Rect2(e_pos + Vector2(-bar_w * 0.5, bar_y), Vector2(bar_w, 7.0 * zoom))
		draw_rect(bar_rect, Color(0.08, 0.06, 0.10, 0.92))
		var bar_col: Color = Color(1.0, 0.82, 0.18) if is_gold_boss else (Color(0.42, 0.78, 1.0) if is_elite else Color(0.94, 0.36, 0.34).lerp(Color(0.36, 0.90, 0.48), hp_ratio))
		draw_rect(Rect2(bar_rect.position + Vector2(1, 1), Vector2((bar_rect.size.x - 2.0) * hp_ratio, bar_rect.size.y - 2.0)), bar_col)

		# 元素護盾小格（菁英 2 格／小黃王 4 格）
		var b_max: int = int(e.get("barrier_max", 0))
		var b_pts: int = int(e.get("barrier_points", 0))
		if b_max > 0 and b_pts > 0:
			var pip_w: float = maxf(6.0, (bar_w - float(b_max - 1) * 2.0) / float(b_max))
			var pip_y: float = bar_rect.position.y + bar_rect.size.y + 2.0
			var b_col := Color(str(DataDB.get_element(str(e.get("barrier_element", "wood"))).get("color_hex", "#80DEEA")))
			for bi in range(b_max):
				var pr := Rect2(bar_rect.position.x + float(bi) * (pip_w + 2.0), pip_y, pip_w, 4.5 * zoom)
				draw_rect(pr, b_col.lightened(0.18) if bi < b_pts else Color(0.12, 0.10, 0.16, 0.78))

		if e_tex != null:
			var e_tint: Color = meta.get("tint", Color(1, 1, 1))
			if str(e.get("charge_state", "")) == "charging":
				e_tint = e_tint.lerp(Color(1.0, 0.36, 0.30), 0.38 + 0.25 * pulse)
			SpriteLibraryRef.draw_bottom_aligned(self, e_tex, e_pos + Vector2(0, 10.0 * zoom), tw * 0.74 * size_mult, e_tint, 0.04)
		else:
			IsoGridRef.draw_iso_box(self, e_pos, 54.0 * zoom * size_mult, 27.0 * zoom * size_mult, 38.0 * zoom * size_mult, elem_col, elem_col.darkened(0.22), elem_col.darkened(0.38))

		if font != null:
			draw_string(font, e_pos + Vector2(-72, bar_y - 5.0), "%s[%s]%d" % [str(meta.get("tag_prefix", "")), str(meta.get("el_zh", "")), hp_cur], HORIZONTAL_ALIGNMENT_CENTER, 144, fsz, meta.get("tag_col", elem_col))
			if str(e.get("charge_state", "")) == "charging":
				draw_string(font, e_pos + Vector2(-56, bar_y - 40.0), "⚡蓄力!", HORIZONTAL_ALIGNMENT_CENTER, 112, clampi(fsz + 2, 13, 21), Color(1.0, 0.42 + 0.28 * pulse, 0.34))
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

