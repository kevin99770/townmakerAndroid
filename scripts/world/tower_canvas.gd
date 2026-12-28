class_name TowerCanvas
extends Control
## 2.5D 等角（2:1）固定主塔地城畫布：支援鏡頭跟隨勇者、雙指縮放拖曳平移、點擊回饋漣漪、逐格平滑跳躍與影子。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")
const EnemyScalerRef = preload("res://scripts/core/enemy_scaler.gd")
const CosmeticVFXRef = preload("res://scripts/world/cosmetic_vfx.gd")

signal tile_clicked(cell: Vector2i)
signal zoom_changed(new_zoom: float)

const TILE_W: float = 128.0
const TILE_H: float = 64.0
const MIN_ZOOM: float = 0.72
const MAX_ZOOM: float = 2.0
const DRAG_THRESHOLD_TOUCH: float = 18.0
const DRAG_THRESHOLD_MOUSE: float = 10.0
const IDLE_REDRAW_INTERVAL: float = 0.06

var floor_data: Dictionary = {}
var floor_delta: Dictionary = {}
var player_cell := Vector2i(1, 7)
var visual_player_cell := Vector2(1.0, 7.0)
var camera_focus_cell := Vector2(1.0, 7.0)
var follow_camera: bool = true
var zoom: float = 1.12
var pan_offset := Vector2.ZERO
var player_hop_height: float = 0.0
var hover_cell := Vector2i(-1, -1)
var hover_path: Array[Vector2i] = []
var _hover_path_set: Dictionary = {}
var walkability_checker: Callable
var _ripples: Array[Dictionary] = []
var _trail_points: Array[Dictionary] = []
var _last_trail_cell := Vector2(-99.0, -99.0)
var _trail_seq: int = 0
var _anim_time: float = 0.0
var _redraw_accum: float = 0.0

# 樓層快取（避免每幀重算 EnemyScaler、重建 Dictionary 與查貼圖）
var _c_grid_size := Vector2i(9, 9)
var _c_theme: String = "forest"
var _c_theme_palette: Dictionary = {}
var _c_wall_mask: PackedByteArray = PackedByteArray()
var _c_doors_by_cell: Dictionary = {}
var _c_pickups_by_cell: Dictionary = {}
var _c_enemies_by_cell: Dictionary = {}
var _c_up_cell := Vector2i(-1, -1)
var _c_down_cell := Vector2i(-1, -1)
var _c_floor_tex: Texture2D
var _c_wall_tex: Texture2D
var _c_door_tex: Texture2D
var _c_chest_tex: Texture2D
var _c_stairs_tex: Texture2D
var _c_hero_tex: Texture2D
var _c_aura_def: Dictionary = {}
var _c_trail_def: Dictionary = {}
var _c_is_nightmare: bool = false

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
	var active_anim: bool = false
	if follow_camera and camera_focus_cell.distance_to(visual_player_cell) > 0.01:
		camera_focus_cell = camera_focus_cell.lerp(visual_player_cell, minf(1.0, delta * 9.0))
		active_anim = true
	for i in range(_ripples.size() - 1, -1, -1):
		var rp: Dictionary = _ripples[i]
		rp["t"] = float(rp["t"]) + delta / 0.34
		if float(rp["t"]) >= 1.0:
			_ripples.remove_at(i)
		active_anim = true
	for j in range(_trail_points.size() - 1, -1, -1):
		var tp: Dictionary = _trail_points[j]
		tp["age"] = float(tp["age"]) + delta
		if float(tp["age"]) >= float(tp["max_age"]):
			_trail_points.remove_at(j)
		active_anim = true
	if active_anim:
		_redraw_accum = 0.0
		queue_redraw()
		return
	if str(_c_aura_def.get("style", "none")) != "none":
		_redraw_accum += delta
		if _redraw_accum >= IDLE_REDRAW_INTERVAL:
			_redraw_accum = 0.0
			queue_redraw()


func set_state(p_floor_data: Dictionary, p_delta: Dictionary, p_player_cell: Vector2i, snap_visual: bool = true) -> void:
	floor_data = p_floor_data
	floor_delta = p_delta
	player_cell = p_player_cell
	_rebuild_floor_cache()
	if snap_visual:
		visual_player_cell = Vector2(float(p_player_cell.x), float(p_player_cell.y))
		_last_trail_cell = visual_player_cell
		if follow_camera and camera_focus_cell.distance_to(visual_player_cell) > 4.0:
			camera_focus_cell = visual_player_cell
		player_hop_height = 0.0
	queue_redraw()


func _rebuild_floor_cache() -> void:
	if floor_data.is_empty():
		return
	var gs: Array = floor_data.get("grid_size", [9, 9])
	var gw: int = max(1, int(gs[0]))
	var gh: int = max(1, int(gs[1]))
	_c_grid_size = Vector2i(gw, gh)
	_c_theme = str(floor_data.get("theme", "forest"))
	_c_theme_palette = _theme_colors(_c_theme)

	_c_floor_tex = SpriteLibraryRef.get_tile("tower_stone")
	_c_wall_tex = SpriteLibraryRef.get_tower_prop("wall_stone")
	_c_door_tex = SpriteLibraryRef.get_tower_prop("door_gold")
	_c_chest_tex = SpriteLibraryRef.get_tower_prop("chest_closed")
	_c_stairs_tex = SpriteLibraryRef.get_tower_prop("stairs_up")
	_c_hero_tex = SpriteLibraryRef.get_hero()
	_c_aura_def = GameState.get_equipped_cosmetic_def("hero_aura")
	_c_trail_def = GameState.get_equipped_cosmetic_def("hero_trail")

	_c_wall_mask = PackedByteArray()
	_c_wall_mask.resize(gw * gh)
	_c_wall_mask.fill(0)
	for w_var: Variant in floor_data.get("walls", []):
		var w: Array = w_var
		var wx: int = int(w[0])
		var wy: int = int(w[1])
		if wx >= 0 and wx < gw and wy >= 0 and wy < gh:
			_c_wall_mask[wy * gw + wx] = 1

	var opened_doors: Array = floor_delta.get("opened_doors", [])
	var collected: Array = floor_delta.get("collected_pickups", [])
	var defeated: Array = floor_delta.get("defeated_enemies", [])

	_c_doors_by_cell.clear()
	for d_var: Variant in floor_data.get("doors", []):
		var d: Dictionary = d_var
		if not opened_doors.has(str(d.get("id", ""))):
			var dc: Array = d.get("cell", [0, 0])
			_c_doors_by_cell[Vector2i(int(dc[0]), int(dc[1]))] = d

	_c_pickups_by_cell.clear()
	for p_var: Variant in floor_data.get("pickups", []):
		var p: Dictionary = p_var
		if not collected.has(str(p.get("id", ""))):
			var pc: Array = p.get("cell", [0, 0])
			var ptype: String = str(p.get("type", ""))
			var lbl: String = "鑰匙" if ptype == "key" else ("寶箱" if ptype == "chest" else ("藥水" if ptype == "consumable" else "材料"))
			var p_tex: Texture2D = null
			if ptype == "chest":
				p_tex = _c_chest_tex
			elif ptype == "consumable":
				p_tex = SpriteLibraryRef.get_icon("hp" if "hp" in str(p.get("item_id", "")) else "mp")
			elif ptype == "material":
				p_tex = SpriteLibraryRef.get_icon(str(p.get("item_id", "")))
			var col: Color = Color(0.95, 0.78, 0.25) if ptype in ["key", "chest"] else Color(0.42, 0.85, 0.58)
			if ptype == "consumable":
				col = Color(0.95, 0.42, 0.48)
			_c_pickups_by_cell[Vector2i(int(pc[0]), int(pc[1]))] = {
				"ptype": ptype,
				"lbl": lbl,
				"p_tex": p_tex,
				"col": col
			}

	_c_enemies_by_cell.clear()
	var fl_num: int = int(floor_data.get("floor", GameState.tower.get("current_floor", 1)))
	var is_nm: bool = GameState.is_tower_nightmare()
	_c_is_nightmare = is_nm
	var scaler := EnemyScalerRef.new(DataDB.combat_balance)
	for e_var: Variant in floor_data.get("enemies", []):
		var e: Dictionary = e_var
		if not defeated.has(str(e.get("id", ""))):
			var ec: Array = e.get("cell", [0, 0])
			var eid: String = str(e.get("enemy_id", ""))
			var e_def: Dictionary = DataDB.get_enemy(eid)
			var is_boss: bool = bool(e_def.get("is_boss", false))
			var det_seed: int = fl_num * 997 + str(e.get("id", eid)).hash()
			var prev_u := {"max_hp": 100, "hp": 100, "atk": 10, "def": 5, "speed": 10}
			scaler.apply_floor_scaling_and_affixes(prev_u, fl_num, "tower", "boss" if is_boss else "normal", det_seed)
			if is_nm:
				scaler.apply_nightmare_scaling(prev_u, fl_num, det_seed)
			_c_enemies_by_cell[Vector2i(int(ec[0]), int(ec[1]))] = {
				"is_boss": is_boss,
				"e_tex": SpriteLibraryRef.get_enemy(str(e_def.get("sprite_hint", ""))),
				"elem_col": Color(DataDB.get_element(str(e_def.get("element", "physical"))).get("color_hex", "#CCCCCC")),
				"e_name": str(e.get("name_override", e_def.get("name_zh", "怪"))).left(4),
				"affixes": prev_u.get("floor_affixes", [])
			}

	var stairs_up: Variant = floor_data.get("stairs_up", null)
	var stairs_down: Variant = floor_data.get("stairs_down", null)
	_c_up_cell = Vector2i(int(stairs_up[0]), int(stairs_up[1])) if stairs_up != null else Vector2i(-1, -1)
	_c_down_cell = Vector2i(int(stairs_down[0]), int(stairs_down[1])) if stairs_down != null else Vector2i(-1, -1)


func set_visual_player(p_cell: Vector2, p_hop: float) -> void:
	if DisplayServer.get_name() != "headless":
		var trail_style: String = str(_c_trail_def.get("style", "none"))
		if trail_style != "none" and p_cell.distance_to(_last_trail_cell) >= 0.16:
			_trail_points.append({"cell": p_cell, "age": 0.0, "max_age": 0.56, "seed": _trail_seq})
			_trail_seq += 1
			_last_trail_cell = p_cell
			while _trail_points.size() > 14:
				_trail_points.pop_front()
	visual_player_cell = p_cell
	player_hop_height = p_hop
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
	zoom = 1.12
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
	if floor_data.is_empty() or hover_cell == Vector2i(-1, -1) or hover_cell == player_cell:
		return
	if not walkability_checker.is_valid():
		return
	hover_path = IsoGridRef.find_path(player_cell, hover_cell, _c_grid_size, walkability_checker)
	for pc: Vector2i in hover_path:
		_hover_path_set[pc] = true


func _clamp_pan() -> void:
	var max_x: float = 480.0 * zoom
	var max_y: float = 340.0 * zoom
	pan_offset.x = clampf(pan_offset.x, -max_x, max_x)
	pan_offset.y = clampf(pan_offset.y, -max_y, max_y)


func _gui_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if floor_data.is_empty():
		return
	var gs: Array = floor_data.get("grid_size", [9, 9])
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
					_hover_path_set.clear()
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
						_hover_path_set.clear()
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


func _draw_theme_backdrop(theme_id: String) -> void:
	var top_col := Color(0.10, 0.16, 0.12)
	var bot_col := Color(0.05, 0.08, 0.07)
	var glow_col := Color(0.32, 0.58, 0.36, 0.12)
	match theme_id:
		"spring":
			top_col = Color(0.08, 0.16, 0.24)
			bot_col = Color(0.04, 0.08, 0.13)
			glow_col = Color(0.30, 0.68, 0.92, 0.14)
		"magma":
			top_col = Color(0.24, 0.10, 0.08)
			bot_col = Color(0.10, 0.05, 0.05)
			glow_col = Color(0.95, 0.42, 0.22, 0.13)
		"cavern":
			top_col = Color(0.18, 0.15, 0.11)
			bot_col = Color(0.08, 0.07, 0.06)
			glow_col = Color(0.84, 0.68, 0.38, 0.12)
	if _c_is_nightmare:
		top_col = top_col.lerp(Color(0.28, 0.06, 0.14), 0.45)
		bot_col = bot_col.lerp(Color(0.10, 0.03, 0.06), 0.45)
		glow_col = Color(0.95, 0.24, 0.40, 0.17)
	var strips: int = 6
	var strip_h: float = (size.y / float(strips)) + 2.0
	for i in range(strips):
		var t: float = float(i) / float(strips)
		draw_rect(Rect2(0.0, size.y * t, size.x, strip_h), top_col.lerp(bot_col, t))
	draw_circle(Vector2(size.x * 0.5, size.y * 0.45), minf(size.x, size.y) * 0.46, glow_col)


func _draw() -> void:
	if floor_data.is_empty():
		return
	if _c_wall_mask.size() != _c_grid_size.x * _c_grid_size.y:
		_rebuild_floor_cache()
	_draw_theme_backdrop(_c_theme)
	var grid_size: Vector2i = _c_grid_size
	var gw: int = grid_size.x
	var gh: int = grid_size.y
	var tw: float = TILE_W * zoom
	var th: float = TILE_H * zoom
	var origin: Vector2 = _get_origin()
	var font: Font = get_theme_default_font()
	var fsz: int = clampi(int(round(16.0 * sqrt(zoom))), 13, 21)

	var up_cell: Vector2i = _c_up_cell
	var down_cell: Vector2i = _c_down_cell
	var floor_even: Color = _c_theme_palette["floor_even"]
	var floor_odd: Color = _c_theme_palette["floor_odd"]
	var wall_top: Color = _c_theme_palette["wall_top"]
	var wall_left: Color = _c_theme_palette["wall_left"]
	var wall_right: Color = _c_theme_palette["wall_right"]
	var tile_tint: Color = _c_theme_palette["tile_tint"]
	var wall_tint: Color = _c_theme_palette["wall_tint"]

	var floor_tex: Texture2D = _c_floor_tex
	var wall_tex: Texture2D = _c_wall_tex
	var door_tex: Texture2D = _c_door_tex
	var stairs_tex: Texture2D = _c_stairs_tex
	var vp_w: float = size.x
	var vp_h: float = size.y
	var cull_x: float = tw * 1.4
	var cull_y: float = th * 2.2

	# 1. 地板與路徑預覽（含視口裁切）
	for s in range(gw + gh):
		for x in range(gw):
			var y: int = s - x
			if y < 0 or y >= gh:
				continue
			var c := Vector2i(x, y)
			var pos: Vector2 = IsoGridRef.cell_to_world(c, origin, tw, th)
			if pos.x < -cull_x or pos.x > vp_w + cull_x or pos.y < -cull_y or pos.y > vp_h + cull_y:
				continue
			if floor_tex != null:
				var f_tint: Color = tile_tint if ((x + y) & 1) == 0 else tile_tint.darkened(0.08)
				if c == down_cell:
					f_tint = Color(0.68, 0.85, 1.05)
				elif c == hover_cell:
					f_tint = f_tint.lightened(0.24)
				SpriteLibraryRef.draw_diamond_tile(self, floor_tex, pos, tw, th, f_tint)
			else:
				var floor_col: Color = floor_even if ((x + y) & 1) == 0 else floor_odd
				if c == up_cell:
					floor_col = Color(0.84, 0.72, 0.28)
				elif c == down_cell:
					floor_col = Color(0.36, 0.56, 0.74)
				elif c == hover_cell:
					floor_col = floor_col.lightened(0.22)
				IsoGridRef.draw_diamond(self, pos, floor_col, Color(0.14, 0.14, 0.18, 0.7), tw, th)
			if _hover_path_set.has(c):
				IsoGridRef.draw_diamond(self, pos, Color(0.95, 0.85, 0.42, 0.28 if c != hover_cell else 0.48), Color(1, 0.92, 0.55, 0.6), tw, th, 0.55)
			elif c == down_cell and font != null:
				draw_string(font, pos + Vector2(-22, 6), "下樓", HORIZONTAL_ALIGNMENT_CENTER, 44, fsz, Color(0.95, 0.98, 1.0))

	# 點擊回饋漣漪與移動星屑拖尾
	for rp: Dictionary in _ripples:
		var rcell: Vector2i = rp["cell"]
		var rt: float = clampf(float(rp["t"]), 0.0, 1.0)
		var rcol: Color = rp["color"]
		rcol.a = (1.0 - rt) * 0.9
		var rpos: Vector2 = IsoGridRef.cell_to_world(rcell, origin, tw, th)
		IsoGridRef.draw_diamond(self, rpos, Color(rcol.r, rcol.g, rcol.b, (1.0 - rt) * 0.28), rcol, tw, th, 0.35 + rt * 0.65)
	CosmeticVFXRef.draw_hero_trail(self, _trail_points, origin, tw, th, zoom, _c_trail_def)

	# 2. 牆壁／門／樓梯／道具／怪物與平滑移動勇者（使用預快取與視口裁切）
	var hero_depth: int = int(floor(visual_player_cell.x + visual_player_cell.y + 0.5))
	var hero_drawn: bool = false
	var obj_cull_x: float = tw * 1.8
	var obj_cull_y: float = th * 3.2
	for s in range(gw + gh):
		for x in range(gw):
			var y: int = s - x
			if y < 0 or y >= gh:
				continue
			var c := Vector2i(x, y)
			var pos: Vector2 = IsoGridRef.cell_to_world(c, origin, tw, th)
			if pos.x < -obj_cull_x or pos.x > vp_w + obj_cull_x or pos.y < -obj_cull_y or pos.y > vp_h + obj_cull_y:
				continue
			if _c_wall_mask[y * gw + x] == 1:
				if wall_tex != null:
					SpriteLibraryRef.draw_bottom_aligned(self, wall_tex, pos + Vector2(0, th * 0.48), tw * 0.88, wall_tint, 0.04)
				else:
					IsoGridRef.draw_iso_box(self, pos, tw * 0.96, th * 0.96, 44.0 * zoom, wall_top, wall_left, wall_right)
			elif c == up_cell:
				if stairs_tex != null:
					SpriteLibraryRef.draw_bottom_aligned(self, stairs_tex, pos + Vector2(0, th * 0.36), tw * 0.88, Color(1, 1, 1), 0.04)
				elif font != null:
					draw_string(font, pos + Vector2(-22, 6), "上樓", HORIZONTAL_ALIGNMENT_CENTER, 44, fsz, Color(0.12, 0.1, 0.04))
				if font != null:
					draw_string(font, pos + Vector2(-24, -74 * zoom), "上樓", HORIZONTAL_ALIGNMENT_CENTER, 48, fsz, Color(0.95, 0.96, 0.72))
			elif _c_doors_by_cell.has(c):
				if door_tex != null:
					SpriteLibraryRef.draw_bottom_aligned(self, door_tex, pos + Vector2(0, th * 0.38), tw * 0.86, Color(1, 1, 1), 0.04)
				else:
					IsoGridRef.draw_iso_box(self, pos, tw * 0.78, th * 0.78, 46.0 * zoom, Color(0.92, 0.74, 0.26), Color(0.75, 0.55, 0.16), Color(0.58, 0.40, 0.10))
				if font != null:
					draw_string(font, pos + Vector2(-24, -68 * zoom), "鎖門", HORIZONTAL_ALIGNMENT_CENTER, 48, fsz, Color(1, 0.95, 0.7))
			elif _c_pickups_by_cell.has(c):
				var p_meta: Dictionary = _c_pickups_by_cell[c]
				var ptype: String = str(p_meta["ptype"])
				var lbl: String = str(p_meta["lbl"])
				var p_tex: Texture2D = p_meta["p_tex"]
				if p_tex != null:
					var w_scale: float = 0.56 if ptype == "chest" else 0.42
					SpriteLibraryRef.draw_bottom_aligned(self, p_tex, pos + Vector2(0, th * 0.18), tw * w_scale, Color(1, 1, 1), 0.04)
				else:
					var col: Color = p_meta["col"]
					IsoGridRef.draw_iso_box(self, pos, 44.0 * zoom, 22.0 * zoom, 24.0 * zoom, col, col.darkened(0.2), col.darkened(0.35))
				if font != null:
					draw_string(font, pos + Vector2(-24, -42 * zoom), lbl, HORIZONTAL_ALIGNMENT_CENTER, 48, fsz - 1, Color(1, 1, 1))
			elif _c_enemies_by_cell.has(c):
				var e_meta: Dictionary = _c_enemies_by_cell[c]
				var is_boss: bool = bool(e_meta["is_boss"])
				var e_tex: Texture2D = e_meta["e_tex"]
				if is_boss:
					IsoGridRef.draw_diamond(self, pos, Color(0.98, 0.78, 0.22, 0.34), Color(1.0, 0.88, 0.35, 0.94), tw * 0.78, th * 0.78)
				else:
					IsoGridRef.draw_diamond(self, pos, Color(0, 0, 0, 0.28), Color(0, 0, 0, 0), tw * 0.45, th * 0.45)
				if e_tex != null:
					SpriteLibraryRef.draw_bottom_aligned(self, e_tex, pos + Vector2(0, th * 0.22), tw * (0.94 if is_boss else 0.72), Color(1, 1, 1), 0.04)
				else:
					var elem_col: Color = e_meta["elem_col"]
					IsoGridRef.draw_iso_box(self, pos, 58.0 * zoom, 29.0 * zoom, 40.0 * zoom, elem_col, elem_col.darkened(0.22), elem_col.darkened(0.38))
				if font != null:
					var e_name: String = str(e_meta["e_name"])
					var lbl_y: float = (-82 if is_boss else -66) * zoom
					draw_string(font, pos + Vector2(-42, lbl_y), e_name, HORIZONTAL_ALIGNMENT_CENTER, 84, fsz, Color(1, 0.95, 0.72) if is_boss else Color(1, 1, 1))
					_draw_affix_badges(e_meta["affixes"] as Array, pos + Vector2(0.0, lbl_y - 22.0), font)
		if not hero_drawn and s == hero_depth:
			_draw_hero(origin, tw, th, font, fsz)
			hero_drawn = true

	if not hero_drawn:
		_draw_hero(origin, tw, th, font, fsz)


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


func _draw_hero(origin: Vector2, tw: float, th: float, font: Font, fsz: int) -> void:
	var base_pos := Vector2(
		origin.x + (visual_player_cell.x - visual_player_cell.y) * (tw * 0.5),
		origin.y + (visual_player_cell.x + visual_player_cell.y) * (th * 0.5)
	)
	CosmeticVFXRef.draw_hero_aura(self, base_pos, tw, th, zoom, _c_aura_def, _anim_time, 0.46)
	var body_pos: Vector2 = base_pos + Vector2(0.0, -player_hop_height * zoom)
	var hero_tex: Texture2D = _c_hero_tex
	if hero_tex != null:
		SpriteLibraryRef.draw_bottom_aligned(self, hero_tex, body_pos + Vector2(0, 12.0 * zoom), tw * 0.66, Color(1, 1, 1), 0.04)
		if font != null:
			draw_string(font, body_pos + Vector2(-24, -76 * zoom), "勇者", HORIZONTAL_ALIGNMENT_CENTER, 48, fsz, Color(0.95, 0.98, 1.0))
	else:
		IsoGridRef.draw_iso_box(self, body_pos, 50.0 * zoom, 25.0 * zoom, 48.0 * zoom, Color(0.38, 0.72, 1.0), Color(0.22, 0.52, 0.85), Color(0.16, 0.38, 0.68))
		if font != null:
			draw_string(font, body_pos + Vector2(-24, -56 * zoom), "勇者", HORIZONTAL_ALIGNMENT_CENTER, 48, fsz, Color(0.9, 0.98, 1.0))


func _theme_colors(theme_id: String) -> Dictionary:
	match theme_id:
		"spring":
			return {
				"floor_even": Color(0.24, 0.31, 0.38), "floor_odd": Color(0.20, 0.27, 0.34),
				"wall_top": Color(0.36, 0.48, 0.58), "wall_left": Color(0.25, 0.36, 0.46), "wall_right": Color(0.18, 0.27, 0.36),
				"tile_tint": Color(0.74, 0.88, 1.00), "wall_tint": Color(0.78, 0.90, 1.02)
			}
		"magma":
			return {
				"floor_even": Color(0.35, 0.26, 0.24), "floor_odd": Color(0.30, 0.22, 0.20),
				"wall_top": Color(0.50, 0.36, 0.30), "wall_left": Color(0.38, 0.25, 0.20), "wall_right": Color(0.28, 0.18, 0.14),
				"tile_tint": Color(0.98, 0.76, 0.68), "wall_tint": Color(1.00, 0.74, 0.62)
			}
		"cavern":
			return {
				"floor_even": Color(0.34, 0.31, 0.25), "floor_odd": Color(0.29, 0.26, 0.21),
				"wall_top": Color(0.49, 0.44, 0.35), "wall_left": Color(0.37, 0.32, 0.25), "wall_right": Color(0.27, 0.23, 0.18),
				"tile_tint": Color(0.90, 0.84, 0.72), "wall_tint": Color(0.92, 0.85, 0.70)
			}
		_:
			return {
				"floor_even": Color(0.26, 0.32, 0.28), "floor_odd": Color(0.22, 0.28, 0.24),
				"wall_top": Color(0.38, 0.46, 0.40), "wall_left": Color(0.28, 0.35, 0.30), "wall_right": Color(0.20, 0.26, 0.22),
				"tile_tint": Color(0.84, 0.94, 0.82), "wall_tint": Color(0.86, 0.96, 0.84)
			}
