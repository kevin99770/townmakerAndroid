class_name HomelandCanvas
extends Control
## 2.5D 等角（2:1）全螢幕家園畫布：溫馨晨光背景、外圈樹木圍界、雙指捏合縮放與拖曳平移。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")

signal tile_clicked(cell: Vector2i)
signal road_painted(cell: Vector2i)
signal building_moved(instance_id: String, new_cell: Vector2i)
signal zoom_changed(new_zoom: float)
signal rotation_changed(new_rotation: int)

const TILE_W: float = 96.0
const TILE_H: float = 48.0
const MIN_ZOOM: float = 0.55
const MAX_ZOOM: float = 2.2
const DRAG_THRESHOLD_TOUCH: float = 14.0
const DRAG_THRESHOLD_MOUSE: float = 8.0
const IDLE_REDRAW_INTERVAL: float = 0.05

var grid_size := Vector2i(16, 16)
var hover_cell := Vector2i(-1, -1)
var selected_building_id: String = "env_fire_crystal"
var build_mode: bool = false
var remove_mode: bool = false
var flip_mode: bool = false
var xray_mode: bool = false
var view_rotation: int = 0 # 0=0°, 1=90°, 2=180°, 3=270°
var road_mode: String = "" # "", "paint", "erase"
var _last_painted_cell := Vector2i(-1, -1)

# 建造模式直接拖曳建築換位狀態
var _drag_obj: Dictionary = {}
var _drag_grab_offset := Vector2i.ZERO
var _drag_target_cell := Vector2i(-1, -1)
var _drag_moving_building: bool = false

var zoom: float = 0.92
var pan_offset := Vector2.ZERO

# 觸控與滑鼠狀態（避免 Android simulate mouse 雙重觸發）
var _active_touches: Dictionary = {}
var _touch_down_pos := Vector2.ZERO
var _touch_moved: bool = false
var _pinch_active: bool = false
var _pinch_prev_dist: float = 0.0
var _pinch_prev_center := Vector2.ZERO

var _mouse_down: bool = false
var _mouse_down_pos := Vector2.ZERO
var _mouse_dragged: bool = false
var _mouse_last_pos := Vector2.ZERO
var _border_tree_cache: Array[Dictionary] = []
var _anim_time: float = 0.0
var _redraw_accum: float = 0.0
var _motes: Array[Dictionary] = []

# 每幀零配置渲染快取（於 state_changed / 視角旋轉時重建）
var _c_path_mask: PackedByteArray = PackedByteArray()
var _c_draw_list: Array[Dictionary] = []
var _c_road_points: PackedVector2Array = PackedVector2Array()
var _c_residents_meta: Array[Dictionary] = []
var _c_grass_tex: Texture2D
var _c_path_tex: Texture2D
var _c_tree_tex: Texture2D
var _c_theme_style: String = "morning"
var _c_slot_pal: Dictionary = {}
var _pill_style: StyleBoxFlat
var _bubble_style: StyleBoxFlat


static func logical_to_view_vec(cell: Vector2, p_grid_size: Vector2i, rot: int) -> Vector2:
	return IsoGridRef.rotate_grid_vec(cell, p_grid_size, rot)


static func logical_to_view_cell(cell: Vector2i, p_grid_size: Vector2i, rot: int) -> Vector2i:
	return IsoGridRef.rotate_grid_cell(cell, p_grid_size, rot)


static func view_to_logical_cell(vcell: Vector2i, p_grid_size: Vector2i, rot: int) -> Vector2i:
	return IsoGridRef.unrotate_grid_cell(vcell, p_grid_size, rot)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_pill_style = StyleBoxFlat.new()
	_pill_style.bg_color = Color(0.24, 0.16, 0.11, 0.84)
	_pill_style.border_color = Color(0.95, 0.82, 0.54, 0.88)
	_pill_style.set_border_width_all(2)
	_pill_style.set_corner_radius_all(12)
	_bubble_style = StyleBoxFlat.new()
	_bubble_style.bg_color = Color(1.0, 0.98, 0.92, 0.90)
	_bubble_style.border_color = Color(0.62, 0.48, 0.32, 0.85)
	_bubble_style.set_border_width_all(1)
	_bubble_style.set_corner_radius_all(8)
	_rebuild_border_trees()
	_init_motes()
	_rebuild_render_cache()
	GameState.state_changed.connect(_on_state_changed)
	if DisplayServer.get_name() == "headless":
		set_process(false)


func _on_state_changed() -> void:
	_rebuild_render_cache()
	queue_redraw()


func _init_motes() -> void:
	_motes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261221
	for i in range(12):
		_motes.append({
			"nx": rng.randf(),
			"ny": rng.randf_range(0.18, 0.90),
			"spd": rng.randf_range(0.008, 0.022),
			"phase": rng.randf() * TAU,
			"r": rng.randf_range(2.2, 4.4)
		})


func _process(delta: float) -> void:
	_anim_time += delta
	var interacting: bool = not _active_touches.is_empty() or _mouse_down or _drag_moving_building
	if interacting:
		_redraw_accum = 0.0
		queue_redraw()
		return
	_redraw_accum += delta
	if _redraw_accum >= IDLE_REDRAW_INTERVAL:
		_redraw_accum = 0.0
		queue_redraw()


func _rebuild_border_trees() -> void:
	_border_tree_cache.clear()
	var gs: Array = GameState.homeland.get("grid_size", [16, 16])
	var gw: int = int(gs[0])
	var gh: int = int(gs[1])
	# 外圍一圈樹木邊界（x=-1, x=gw, y=-1, y=gh），形成自然可愛的可建造圍界
	for y in range(-1, gh + 1):
		for x in range(-1, gw + 1):
			if x >= 0 and x < gw and y >= 0 and y < gh:
				continue
			var h: int = absi((x * 73856093) ^ (y * 19349663))
			var tint_pick: int = h % 3
			var tint: Color = Color(0.96, 1.0, 0.92)
			if tint_pick == 1:
				tint = Color(1.04, 1.0, 0.86)
			elif tint_pick == 2:
				tint = Color(0.86, 0.96, 0.82)
			var scale_var: float = 0.92 + float(h % 22) * 0.01
			_border_tree_cache.append({
				"x": x,
				"y": y,
				"depth": x + y,
				"tint": tint,
				"scale": scale_var
			})


func _rebuild_render_cache() -> void:
	var gs: Array = GameState.homeland.get("grid_size", [16, 16])
	var gw: int = max(1, int(gs[0]))
	var gh: int = max(1, int(gs[1]))
	if Vector2i(gw, gh) != grid_size:
		grid_size = Vector2i(gw, gh)
		_rebuild_border_trees()

	_c_grass_tex = SpriteLibraryRef.get_tile("homeland_grass")
	_c_path_tex = SpriteLibraryRef.get_tile("homeland_path")
	_c_tree_tex = SpriteLibraryRef.get_building("env_spirit_tree")
	_c_theme_style = str(GameState.get_equipped_cosmetic_def("homeland_theme").get("style", "morning"))

	# 預解析拉霸攤配色
	var skin_def: Dictionary = GameState.get_equipped_cosmetic_def("slot_skin")
	var pal: Dictionary = skin_def.get("palette", {})
	_c_slot_pal = {
		"glow": Color(str(pal.get("glow", "#FFD647"))),
		"body_top": Color(str(pal.get("body_top", "#DB9E3D"))),
		"body_left": Color(str(pal.get("body_left", "#AD6B2E"))),
		"body_right": Color(str(pal.get("body_right", "#854C24"))),
		"awning_top": Color(str(pal.get("awning_top", "#EB4747"))),
		"awning_left": Color(str(pal.get("awning_left", "#C22E38"))),
		"awning_right": Color(str(pal.get("awning_right", "#94242E"))),
		"cap_top": Color(str(pal.get("cap_top", "#FFD647"))),
		"cap_left": Color(str(pal.get("cap_left", "#E0AD2E"))),
		"cap_right": Color(str(pal.get("cap_right", "#B38524"))),
		"bulb_a": Color(str(pal.get("bulb_a", "#FFF594"))),
		"bulb_b": Color(str(pal.get("bulb_b", "#FF854C")))
	}

	# 快取道路與建築鋪地遮罩（O(1) 查表，消滅 _draw 內 256 次線性掃描）
	_c_path_mask = PackedByteArray()
	_c_path_mask.resize(gw * gh)
	_c_path_mask.fill(0)
	var roads: Array = GameState.homeland.get("roads", [])
	_c_road_points = PackedVector2Array()
	for r_var: Variant in roads:
		var parts: PackedStringArray = str(r_var).split(",")
		if parts.size() == 2:
			var rx: int = int(parts[0])
			var ry: int = int(parts[1])
			_c_road_points.append(Vector2(float(rx), float(ry)))
			if rx >= 0 and rx < gw and ry >= 0 and ry < gh:
				_c_path_mask[ry * gw + rx] = 1

	# 預先合併外圍樹與已放置建築並依目前旋轉視角排序（旋轉 0°/90°/180°/270° 遮擋順序完全正確）
	_c_draw_list.clear()
	for tree: Dictionary in _border_tree_cache:
		var v_tree: Vector2i = logical_to_view_cell(Vector2i(int(tree["x"]), int(tree["y"])), grid_size, view_rotation)
		_c_draw_list.append({
			"kind": "border_tree",
			"depth": v_tree.x + v_tree.y,
			"vx": v_tree.x,
			"vy": v_tree.y,
			"is_front_border": (v_tree.x >= gw or v_tree.y >= gh),
			"data": tree
		})
	var rot_odd: bool = (posmod(view_rotation, 2) == 1)
	for obj_var: Variant in GameState.homeland.get("placed_objects", []):
		if typeof(obj_var) != TYPE_DICTIONARY:
			continue
		var obj: Dictionary = obj_var
		var bid: String = str(obj.get("building_id", ""))
		var b_def: Dictionary = DataDB.get_building(bid)
		var c_arr: Array = obj.get("cell", [0, 0])
		var cx: int = int(c_arr[0])
		var cy: int = int(c_arr[1])
		var fp: Array = b_def.get("footprint", [1, 1])
		var fw_i: int = max(1, int(fp[0]))
		var fh_i: int = max(1, int(fp[1]))
		for dy in range(fh_i):
			for dx in range(fw_i):
				var tx: int = cx + dx
				var ty: int = cy + dy
				if tx >= 0 and tx < gw and ty >= 0 and ty < gh:
					_c_path_mask[ty * gw + tx] = 1
		var fw: float = float(fw_i)
		var fh: float = float(fh_i)
		var b_cat: String = str(b_def.get("category", ""))
		var glow_col: Color = Color(0.45, 0.92, 0.55)
		match bid:
			"env_water_spring":
				glow_col = Color(0.40, 0.85, 1.0)
			"env_fire_crystal":
				glow_col = Color(1.0, 0.58, 0.28)
			"env_earth_pillar":
				glow_col = Color(0.95, 0.78, 0.42)
		var corners: Array[Vector2i] = [
			Vector2i(cx, cy),
			Vector2i(cx + fw_i - 1, cy),
			Vector2i(cx, cy + fh_i - 1),
			Vector2i(cx + fw_i - 1, cy + fh_i - 1)
		]
		var front_depth: int = -9999
		for co: Vector2i in corners:
			var vc: Vector2i = logical_to_view_cell(co, grid_size, view_rotation)
			front_depth = max(front_depth, vc.x + vc.y)
		var logical_center := Vector2(float(cx) + (fw - 1.0) * 0.5, float(cy) + (fh - 1.0) * 0.5)
		var view_center: Vector2 = logical_to_view_vec(logical_center, grid_size, view_rotation)
		var eff_flip: bool = bool(obj.get("flip_h", false)) != rot_odd
		_c_draw_list.append({
			"kind": "building",
			"depth": front_depth,
			"bid": bid,
			"cx": float(cx),
			"cy": float(cy),
			"center_cell": view_center,
			"span": maxf(fw, fh),
			"flip_h": eff_flip,
			"is_decor": b_cat == "decor",
			"is_func": b_cat == "functional",
			"is_env": b_cat == "environment",
			"glow_col": glow_col,
			"tex": SpriteLibraryRef.get_building(bid),
			"palette": _building_palette(bid, b_def),
			"b_tint": Color(1.06, 0.94, 0.84, 1.0) if bid == "citizen_house" else Color(1, 1, 1, 1),
			"has_smoke": bid in ["forge", "alchemy_lab", "citizen_house"],
			"tint_magic": bid == "alchemy_lab",
			"label_text": str(b_def.get("name_zh", bid)).split("／")[0]
		})
	_c_draw_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["depth"]) < int(b["depth"])
	)

	# 預查居民名與對話氣泡
	_c_residents_meta.clear()
	var residents: Array = GameState.player.get("residents", [])
	var max_draw: int = min(residents.size(), 8)
	for i in range(max_draw):
		var r_def: Dictionary = DataDB.get_resident(str(residents[i]))
		_c_residents_meta.append({
			"name_short": str(r_def.get("name_zh", "")).left(2),
			"bubbles": r_def.get("bubble_lines", [])
		})


func zoom_by(factor: float, pivot: Vector2 = Vector2(-1, -1)) -> void:
	var use_pivot: Vector2 = pivot if pivot.x >= 0.0 else (size * 0.5)
	var old_zoom: float = zoom
	var next_zoom: float = clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(old_zoom, next_zoom):
		return
	var map_center_before: Vector2 = _get_base_center() + pan_offset
	var rel: Vector2 = use_pivot - map_center_before
	zoom = next_zoom
	var ratio: float = zoom / old_zoom
	pan_offset += rel * (1.0 - ratio)
	_clamp_pan()
	zoom_changed.emit(zoom)
	queue_redraw()


func rotate_view(step: int) -> int:
	_cancel_building_drag()
	view_rotation = posmod(view_rotation + step, 4)
	_rebuild_render_cache()
	rotation_changed.emit(view_rotation)
	queue_redraw()
	return view_rotation


func set_xray_mode(enabled: bool) -> void:
	if xray_mode == enabled:
		return
	xray_mode = enabled
	queue_redraw()


func reset_view() -> void:
	zoom = 0.92
	pan_offset = Vector2.ZERO
	if view_rotation != 0:
		view_rotation = 0
		_rebuild_render_cache()
		rotation_changed.emit(view_rotation)
	zoom_changed.emit(zoom)
	queue_redraw()


func _get_base_center() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.52)


func _get_origin() -> Vector2:
	# 讓 16x16 網格的幾何中心精準落在畫面中央＋平移偏移處
	var tw: float = TILE_W * zoom
	var th: float = TILE_H * zoom
	var half_span_y: float = float(grid_size.x + grid_size.y - 2) * 0.5 * (th * 0.5)
	var center: Vector2 = _get_base_center() + pan_offset
	return Vector2(center.x, center.y - half_span_y)


func _clamp_pan() -> void:
	var max_x: float = 680.0 * zoom
	var max_y: float = 420.0 * zoom
	pan_offset.x = clampf(pan_offset.x, -max_x, max_x)
	pan_offset.y = clampf(pan_offset.y, -max_y, max_y)


func _screen_to_cell(screen_pos: Vector2) -> Vector2i:
	var vcell: Vector2i = IsoGridRef.world_to_cell(screen_pos, _get_origin(), TILE_W * zoom, TILE_H * zoom)
	return view_to_logical_cell(vcell, grid_size, view_rotation)


func _gui_input(event: InputEvent) -> void:
	# 同時過濾桌機模擬觸控與 Android 模擬滑鼠，徹底杜絕雙重觸發
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	# Android 真實多點觸控（單指點選放開觸發 / 單指拖曳建築或平移 / 雙指捏合縮放）
	if event is InputEventScreenTouch:
		if event.pressed:
			_active_touches[event.index] = event.position
			if _active_touches.size() == 1:
				_touch_down_pos = event.position
				_touch_moved = false
				_pinch_active = false
				_last_painted_cell = Vector2i(-1, -1)
				if build_mode and not road_mode.is_empty():
					_try_paint_road(event.position)
				elif build_mode and not remove_mode and not flip_mode:
					_try_begin_building_drag(event.position)
			elif _active_touches.size() == 2:
				_cancel_building_drag()
				_pinch_active = true
				_touch_moved = true
				var pts: Array = _active_touches.values()
				_pinch_prev_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
				_pinch_prev_center = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
		else:
			var was_single_tap: bool = (
				_active_touches.size() == 1
				and not _touch_moved
				and not _pinch_active
			)
			var was_dragging_bldg: bool = (_active_touches.size() == 1 and _drag_moving_building and not _pinch_active)
			_active_touches.erase(event.index)
			if _active_touches.is_empty():
				_pinch_active = false
				_last_painted_cell = Vector2i(-1, -1)
			elif _active_touches.size() == 1:
				_pinch_prev_dist = 0.0
			if was_dragging_bldg:
				_finish_building_drag()
			elif was_single_tap and (not build_mode or road_mode.is_empty()):
				_cancel_building_drag()
				_emit_tap_if_in_bounds(event.position)
			elif _active_touches.is_empty():
				_cancel_building_drag()
		accept_event()
		return

	if event is InputEventScreenDrag:
		_active_touches[event.index] = event.position
		if _active_touches.size() >= 2:
			_cancel_building_drag()
			_pinch_active = true
			_touch_moved = true
			var pts: Array = _active_touches.values()
			var p0: Vector2 = pts[0]
			var p1: Vector2 = pts[1]
			var cur_dist: float = p0.distance_to(p1)
			var cur_center: Vector2 = (p0 + p1) * 0.5
			if _pinch_prev_dist > 10.0:
				pan_offset += cur_center - _pinch_prev_center
				zoom_by(cur_dist / _pinch_prev_dist, cur_center)
			_pinch_prev_dist = cur_dist
			_pinch_prev_center = cur_center
		elif _active_touches.size() == 1 and not _pinch_active:
			if build_mode and not road_mode.is_empty():
				_touch_moved = true
				_try_paint_road(event.position)
			elif not _drag_obj.is_empty():
				if event.position.distance_to(_touch_down_pos) > DRAG_THRESHOLD_TOUCH:
					_touch_moved = true
					_drag_moving_building = true
				if _drag_moving_building:
					_update_building_drag_target(event.position)
			else:
				if event.position.distance_to(_touch_down_pos) > DRAG_THRESHOLD_TOUCH:
					_touch_moved = true
				if _touch_moved:
					pan_offset += event.relative
					_clamp_pan()
					queue_redraw()
		accept_event()
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_by(1.12, event.position)
			accept_event()
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_by(0.89, event.position)
			accept_event()
			return
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_mouse_down = true
				_mouse_down_pos = event.position
				_mouse_last_pos = event.position
				_mouse_dragged = false
				_last_painted_cell = Vector2i(-1, -1)
				if build_mode and not road_mode.is_empty():
					_try_paint_road(event.position)
				elif build_mode and not remove_mode and not flip_mode:
					_try_begin_building_drag(event.position)
			else:
				var was_tap: bool = _mouse_down and not _mouse_dragged
				var was_dragging_bldg_m: bool = _mouse_down and _drag_moving_building
				_mouse_down = false
				_last_painted_cell = Vector2i(-1, -1)
				if was_dragging_bldg_m:
					_finish_building_drag()
				elif was_tap and (not build_mode or road_mode.is_empty()):
					_cancel_building_drag()
					_emit_tap_if_in_bounds(event.position)
				else:
					_cancel_building_drag()
			accept_event()
			return
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_down = event.pressed
			_mouse_last_pos = event.position
			_mouse_dragged = true
			return

	if event is InputEventMouseMotion:
		if _mouse_down:
			if build_mode and not road_mode.is_empty():
				_mouse_dragged = true
				_try_paint_road(event.position)
			elif not _drag_obj.is_empty():
				if event.position.distance_to(_mouse_down_pos) > DRAG_THRESHOLD_MOUSE:
					_mouse_dragged = true
					_drag_moving_building = true
				if _drag_moving_building:
					_update_building_drag_target(event.position)
			else:
				var delta: Vector2 = event.position - _mouse_last_pos
				_mouse_last_pos = event.position
				if event.position.distance_to(_mouse_down_pos) > DRAG_THRESHOLD_MOUSE:
					_mouse_dragged = true
				if _mouse_dragged:
					pan_offset += delta
					_clamp_pan()
					queue_redraw()
		var cell: Vector2i = _screen_to_cell(event.position)
		var next_hover: Vector2i = cell if IsoGridRef.is_in_bounds(cell, grid_size) else Vector2i(-1, -1)
		if next_hover != hover_cell:
			hover_cell = next_hover
			queue_redraw()


func _emit_tap_if_in_bounds(screen_pos: Vector2) -> void:
	var cell: Vector2i = _screen_to_cell(screen_pos)
	if IsoGridRef.is_in_bounds(cell, grid_size):
		tile_clicked.emit(cell)


func _try_paint_road(screen_pos: Vector2) -> void:
	var cell: Vector2i = _screen_to_cell(screen_pos)
	if not IsoGridRef.is_in_bounds(cell, grid_size):
		return
	if cell == _last_painted_cell:
		return
	_last_painted_cell = cell
	road_painted.emit(cell)


func _try_begin_building_drag(screen_pos: Vector2) -> void:
	var cell: Vector2i = _screen_to_cell(screen_pos)
	if not IsoGridRef.is_in_bounds(cell, grid_size):
		_cancel_building_drag()
		return
	var obj: Dictionary = GameState.get_homeland_object_at(cell)
	if obj.is_empty():
		_cancel_building_drag()
		return
	var c_arr: Array = obj.get("cell", [0, 0])
	var origin_cell := Vector2i(int(c_arr[0]), int(c_arr[1]))
	_drag_obj = obj
	_drag_grab_offset = cell - origin_cell
	_drag_target_cell = origin_cell
	_drag_moving_building = false


func _update_building_drag_target(screen_pos: Vector2) -> void:
	if _drag_obj.is_empty():
		return
	var bid: String = str(_drag_obj.get("building_id", ""))
	var fp: Array = DataDB.get_building(bid).get("footprint", [1, 1])
	var raw_origin: Vector2i = _screen_to_cell(screen_pos) - _drag_grab_offset
	var clamped := Vector2i(
		clampi(raw_origin.x, 0, max(0, grid_size.x - int(fp[0]))),
		clampi(raw_origin.y, 0, max(0, grid_size.y - int(fp[1])))
	)
	if clamped != _drag_target_cell:
		_drag_target_cell = clamped
		queue_redraw()


func _finish_building_drag() -> void:
	if not _drag_obj.is_empty() and _drag_moving_building:
		var inst_id: String = str(_drag_obj.get("instance_id", ""))
		var c_arr: Array = _drag_obj.get("cell", [0, 0])
		var orig_cell := Vector2i(int(c_arr[0]), int(c_arr[1]))
		var target_cell: Vector2i = _drag_target_cell
		_cancel_building_drag()
		if not inst_id.is_empty() and target_cell != orig_cell:
			building_moved.emit(inst_id, target_cell)
		return
	_cancel_building_drag()


func _cancel_building_drag() -> void:
	if not _drag_obj.is_empty() or _drag_moving_building:
		_drag_obj = {}
		_drag_moving_building = false
		_drag_target_cell = Vector2i(-1, -1)
		queue_redraw()


func _draw() -> void:
	if _c_path_mask.size() != grid_size.x * grid_size.y:
		_rebuild_render_cache()

	_draw_cozy_background()

	var tw: float = TILE_W * zoom
	var th: float = TILE_H * zoom
	var origin: Vector2 = _get_origin()
	var font: Font = get_theme_default_font()
	var grass_tex: Texture2D = _c_grass_tex
	var path_tex: Texture2D = _c_path_tex
	var tree_tex: Texture2D = _c_tree_tex
	var gw: int = grid_size.x
	var gh: int = grid_size.y
	var vp_w: float = size.x
	var vp_h: float = size.y
	var cull_x: float = tw * 1.4
	var cull_y: float = th * 2.2

	# 1. 外圈森林底座草皮（含視角旋轉與視口裁切）
	for entry: Dictionary in _border_tree_cache:
		var bx: int = int(entry["x"])
		var by: int = int(entry["y"])
		var b_vc: Vector2i = logical_to_view_cell(Vector2i(bx, by), grid_size, view_rotation)
		var bpos: Vector2 = IsoGridRef.cell_to_world(b_vc, origin, tw, th)
		if bpos.x < -cull_x or bpos.x > vp_w + cull_x or bpos.y < -cull_y or bpos.y > vp_h + cull_y:
			continue
		if grass_tex != null:
			SpriteLibraryRef.draw_diamond_tile(self, grass_tex, bpos, tw, th, Color(0.76, 0.86, 0.72))
		else:
			IsoGridRef.draw_diamond(self, bpos, Color(0.40, 0.56, 0.34), Color(0.28, 0.40, 0.24, 0.35), tw, th)

	# 2. 中央 16×16 可建造區地板（O(1) 查表＋視角旋轉＋視口裁切）
	for y in range(gh):
		var row_off: int = y * gw
		for x in range(gw):
			var c := Vector2i(x, y)
			var vc: Vector2i = logical_to_view_cell(c, grid_size, view_rotation)
			var pos: Vector2 = IsoGridRef.cell_to_world(vc, origin, tw, th)
			if pos.x < -cull_x or pos.x > vp_w + cull_x or pos.y < -cull_y or pos.y > vp_h + cull_y:
				continue
			var even: bool = ((x + y) & 1) == 0
			var has_paving: bool = (_c_path_mask[row_off + x] == 1)
			var use_path: bool = (path_tex != null and has_paving)
			var active_tex: Texture2D = path_tex if use_path else grass_tex
			if active_tex != null:
				var tile_tint: Color = Color(1.02, 1.01, 0.98) if even else Color(0.96, 0.98, 0.94)
				if build_mode and c == hover_cell:
					if flip_mode:
						tile_tint = Color(0.76, 1.04, 1.12)
					elif remove_mode or road_mode == "erase":
						tile_tint = Color(1.06, 0.86, 0.66)
					else:
						tile_tint = Color(1.08, 1.12, 0.88)
				SpriteLibraryRef.draw_diamond_tile(self, active_tex, pos, tw, th, tile_tint)
			else:
				var fill: Color = Color(0.84, 0.76, 0.60) if has_paving else (Color(0.60, 0.78, 0.46) if even else Color(0.55, 0.73, 0.42))
				IsoGridRef.draw_diamond(self, pos, fill, Color(0.32, 0.45, 0.25, 0.45), tw, th)

			if build_mode or xray_mode:
				IsoGridRef.draw_diamond(self, pos, Color(0, 0, 0, 0), Color(1.0, 0.98, 0.85, 0.28 if xray_mode else 0.22), tw, th)
			elif not has_paving:
				# 空草地綴飾柔和野花與草叢（改用輕量矩形與線段降低頂點數）
				var dhash: int = absi((x * 374761393) ^ (y * 668265263))
				if (dhash % 5) == 0:
					var fx: float = float((dhash >> 4) % 18 - 9) * zoom
					var fy: float = float((dhash >> 9) % 10 - 5) * zoom
					var fl_s: float = 4.2 * zoom
					var flower_col: Color = Color(1.0, 0.92, 0.42, 0.82) if (dhash & 1) == 0 else Color(1.0, 0.98, 0.92, 0.82)
					draw_rect(Rect2(pos.x + fx - fl_s * 0.5, pos.y + fy - fl_s * 0.5, fl_s, fl_s), flower_col)
					draw_rect(Rect2(pos.x + fx + 4.0 * zoom, pos.y + fy + 1.0 * zoom, fl_s * 0.8, fl_s * 0.8), Color(0.98, 0.72, 0.76, 0.78))
				elif (dhash % 7) == 0:
					var gx: float = float((dhash >> 6) % 16 - 8) * zoom
					var gy: float = float((dhash >> 11) % 8 - 4) * zoom
					var sway: float = sin(_anim_time * 1.9 + float(x + y)) * 1.5 * zoom
					draw_line(pos + Vector2(gx, gy), pos + Vector2(gx - 2.0 * zoom + sway, gy - 6.0 * zoom), Color(0.32, 0.56, 0.26, 0.65), 1.6)
					draw_line(pos + Vector2(gx + 3.0 * zoom, gy + 1.0 * zoom), pos + Vector2(gx + 5.0 * zoom + sway, gy - 5.0 * zoom), Color(0.36, 0.62, 0.28, 0.65), 1.6)

	# 建造模式：直接拖曳既有建築換位時顯示綠／紅佔格預覽框
	if build_mode and _drag_moving_building and not _drag_obj.is_empty():
		var d_bid: String = str(_drag_obj.get("building_id", ""))
		var d_inst: String = str(_drag_obj.get("instance_id", ""))
		var d_def: Dictionary = DataDB.get_building(d_bid)
		var d_fp: Array = d_def.get("footprint", [1, 1])
		var can_move: bool = GameState.can_move_homeland_object(d_inst, _drag_target_cell)
		var m_fill: Color = Color(0.45, 0.96, 0.55, 0.42) if can_move else Color(0.98, 0.34, 0.30, 0.42)
		var m_edge: Color = Color(0.88, 1.0, 0.75, 0.98) if can_move else Color(1.0, 0.75, 0.68, 0.98)
		for dy in range(int(d_fp[1])):
			for dx in range(int(d_fp[0])):
				var tc := Vector2i(_drag_target_cell.x + dx, _drag_target_cell.y + dy)
				if IsoGridRef.is_in_bounds(tc, grid_size):
					var t_vc: Vector2i = logical_to_view_cell(tc, grid_size, view_rotation)
					IsoGridRef.draw_diamond(self, IsoGridRef.cell_to_world(t_vc, origin, tw, th), m_fill, m_edge, tw, th)
	elif build_mode and hover_cell != Vector2i(-1, -1):
		var h_vc: Vector2i = logical_to_view_cell(hover_cell, grid_size, view_rotation)
		if road_mode == "paint":
			var ppos: Vector2 = IsoGridRef.cell_to_world(h_vc, origin, tw, th)
			IsoGridRef.draw_diamond(self, ppos, Color(0.95, 0.84, 0.50, 0.35), Color(1.0, 0.94, 0.72, 0.95), tw, th)
		elif flip_mode:
			var fpos: Vector2 = IsoGridRef.cell_to_world(h_vc, origin, tw, th)
			IsoGridRef.draw_diamond(self, fpos, Color(0.36, 0.86, 1.0, 0.34), Color(0.74, 0.96, 1.0, 0.96), tw, th)
		elif road_mode == "erase" or remove_mode:
			var rpos: Vector2 = IsoGridRef.cell_to_world(h_vc, origin, tw, th)
			IsoGridRef.draw_diamond(self, rpos, Color(0.98, 0.36, 0.30, 0.35), Color(1.0, 0.72, 0.65, 0.92), tw, th)
		else:
			var b_def: Dictionary = DataDB.get_building(selected_building_id)
			var fp: Array = b_def.get("footprint", [1, 1])
			var can_place: bool = GameState.can_place_homeland_object(selected_building_id, hover_cell)
			var fill_col: Color = Color(0.45, 0.95, 0.55, 0.34) if can_place else Color(0.96, 0.36, 0.30, 0.36)
			var edge_col: Color = Color(0.88, 1.0, 0.75, 0.95) if can_place else Color(1.0, 0.75, 0.68, 0.95)
			for dy in range(int(fp[1])):
				for dx in range(int(fp[0])):
					var tc := Vector2i(hover_cell.x + dx, hover_cell.y + dy)
					if IsoGridRef.is_in_bounds(tc, grid_size):
						var t_vc2: Vector2i = logical_to_view_cell(tc, grid_size, view_rotation)
						IsoGridRef.draw_diamond(self, IsoGridRef.cell_to_world(t_vc2, origin, tw, th), fill_col, edge_col, tw, th)

	# 3. 使用已依視角預排好深度的外圈樹木與中央建築快取陣列（支援翻轉朝向與透視半透明）
	var obj_cull_x: float = tw * 2.4
	var obj_cull_y: float = th * 4.2
	var font_sz: int = clampi(int(round(17.0 * sqrt(zoom))), 13, 24)
	var bldg_alpha: float = 0.34 if xray_mode else 1.0
	for item: Dictionary in _c_draw_list:
		if str(item["kind"]) == "border_tree":
			var tr: Dictionary = item["data"]
			var tpos: Vector2 = IsoGridRef.cell_to_world(Vector2i(int(item["vx"]), int(item["vy"])), origin, tw, th)
			if tpos.x < -obj_cull_x or tpos.x > vp_w + obj_cull_x or tpos.y < -obj_cull_y or tpos.y > vp_h + obj_cull_y:
				continue
			var t_scale: float = float(tr["scale"])
			var tree_alpha: float = 1.0
			if bool(item.get("is_front_border", false)):
				if xray_mode:
					tree_alpha = 0.22
				elif build_mode:
					tree_alpha = 0.48
			var t_col: Color = tr["tint"] as Color
			t_col.a *= tree_alpha
			if tree_tex != null:
				SpriteLibraryRef.draw_bottom_aligned(self, tree_tex, tpos + Vector2(0.0, th * 0.42), tw * 1.18 * t_scale, t_col, 0.06)
			else:
				IsoGridRef.draw_iso_box(self, tpos, tw * 0.55, th * 0.55, 36.0 * zoom, Color(0.32, 0.62, 0.34, tree_alpha), Color(0.24, 0.48, 0.26, tree_alpha), Color(0.18, 0.38, 0.20, tree_alpha))
		else:
			var center_cell: Vector2 = item["center_cell"]
			var center_pos := Vector2(
				origin.x + (center_cell.x - center_cell.y) * (tw * 0.5),
				origin.y + (center_cell.x + center_cell.y) * (th * 0.5)
			)
			if center_pos.x < -obj_cull_x or center_pos.x > vp_w + obj_cull_x or center_pos.y < -obj_cull_y or center_pos.y > vp_h + obj_cull_y:
				continue
			var bid: String = str(item["bid"])
			var eff_flip: bool = bool(item.get("flip_h", false))
			if bool(item["is_decor"]):
				_draw_decor_object(bid, center_pos, tw, th, float(item["cx"]) + float(item["cy"]), eff_flip, bldg_alpha)
				continue
			var footprint_span: float = float(item["span"])
			if bool(item["is_env"]):
				var pulse: float = 0.5 + 0.5 * sin(_anim_time * 2.2 + float(item["cx"]) * 1.1 + float(item["cy"]) * 0.7)
				var glow_col: Color = item["glow_col"]
				draw_circle(center_pos + Vector2(0.0, -18.0 * zoom), (28.0 + 10.0 * pulse) * zoom, Color(glow_col.r, glow_col.g, glow_col.b, (0.14 + 0.08 * pulse) * bldg_alpha))
			if bid == "lucky_stall":
				_draw_lucky_stall(center_pos, tw, th, eff_flip, bldg_alpha)
			elif item["tex"] != null:
				var anchor_pos: Vector2 = center_pos + Vector2(0.0, th * 0.5 * footprint_span)
				var target_w: float = tw * (1.06 if footprint_span <= 1.0 else footprint_span * 1.05)
				var b_col: Color = item["b_tint"] as Color
				b_col.a *= bldg_alpha
				SpriteLibraryRef.draw_bottom_aligned(self, item["tex"] as Texture2D, anchor_pos, target_w, b_col, 0.04, eff_flip)
			else:
				var colors: Dictionary = item["palette"]
				var ct: Color = colors["top"]
				var cl: Color = colors["left"]
				var cr: Color = colors["right"]
				ct.a *= bldg_alpha
				cl.a *= bldg_alpha
				cr.a *= bldg_alpha
				IsoGridRef.draw_iso_box(self, center_pos, tw * 0.9 * footprint_span, th * 0.9 * footprint_span, 50.0 * zoom, ct, cl, cr)

			if bool(item["has_smoke"]) and not xray_mode:
				var smk_x: float = (-18.0 if eff_flip else 18.0) * zoom
				_draw_chimney_smoke(center_pos + Vector2(smk_x, -th * 1.05 * footprint_span), float(item["cx"]) * 1.3 + float(item["cy"]), bool(item["tint_magic"]))

			if bool(item["is_func"]) and font != null and not xray_mode:
				var label_text: String = str(item["label_text"])
				var pill_w: float = maxf(76.0, float(label_text.length() * font_sz) + 22.0)
				var pill_h: float = float(font_sz) + 12.0
				var pill_pos := Vector2(center_pos.x - pill_w * 0.5, center_pos.y - th * 0.98 * footprint_span - pill_h)
				draw_style_box(_pill_style, Rect2(pill_pos, Vector2(pill_w, pill_h)))
				draw_string(font, pill_pos + Vector2(0.0, pill_h - 8.0), label_text, HORIZONTAL_ALIGNMENT_CENTER, pill_w, font_sz, Color(1.0, 0.96, 0.86))

	_draw_villagers(origin, tw, th, font)
	_draw_ambient_motes()

	# 拖曳建築中的半透明跟手殘影（同步套用視角旋轉與左右朝向）
	if build_mode and _drag_moving_building and not _drag_obj.is_empty():
		var g_bid: String = str(_drag_obj.get("building_id", ""))
		var g_inst: String = str(_drag_obj.get("instance_id", ""))
		var g_def: Dictionary = DataDB.get_building(g_bid)
		var g_fp: Array = g_def.get("footprint", [1, 1])
		var g_fw: float = float(g_fp[0])
		var g_fh: float = float(g_fp[1])
		var g_span: float = maxf(g_fw, g_fh)
		var g_log_center := Vector2(float(_drag_target_cell.x) + (g_fw - 1.0) * 0.5, float(_drag_target_cell.y) + (g_fh - 1.0) * 0.5)
		var g_center_cell: Vector2 = logical_to_view_vec(g_log_center, grid_size, view_rotation)
		var g_pos := Vector2(
			origin.x + (g_center_cell.x - g_center_cell.y) * (tw * 0.5),
			origin.y + (g_center_cell.x + g_center_cell.y) * (th * 0.5) - 10.0 * zoom
		)
		var g_ok: bool = GameState.can_move_homeland_object(g_inst, _drag_target_cell)
		var g_tint: Color = Color(0.85, 1.0, 0.85, 0.72) if g_ok else Color(1.0, 0.55, 0.55, 0.72)
		var g_flip: bool = bool(_drag_obj.get("flip_h", false)) != (posmod(view_rotation, 2) == 1)
		var g_tex: Texture2D = SpriteLibraryRef.get_building(g_bid)
		if g_tex != null:
			SpriteLibraryRef.draw_bottom_aligned(self, g_tex, g_pos + Vector2(0.0, th * 0.5 * g_span), tw * (1.06 if g_span <= 1.0 else g_span * 1.05), g_tint, 0.04, g_flip)
		else:
			var g_cols: Dictionary = _building_palette(g_bid, g_def)
			IsoGridRef.draw_iso_box(self, g_pos, tw * 0.9 * g_span, th * 0.9 * g_span, 48.0 * zoom, g_cols["top"] * g_tint, g_cols["left"] * g_tint, g_cols["right"] * g_tint)


func _draw_lucky_stall(pos: Vector2, tw: float, th: float, flip_h: bool = false, alpha: float = 1.0) -> void:
	var glow_c: Color = _c_slot_pal.get("glow", Color("#FFD647"))
	var body_t: Color = _c_slot_pal.get("body_top", Color("#DB9E3D"))
	var body_l: Color = _c_slot_pal.get("body_left", Color("#AD6B2E"))
	var body_r: Color = _c_slot_pal.get("body_right", Color("#854C24"))
	var awn_t: Color = _c_slot_pal.get("awning_top", Color("#EB4747"))
	var awn_l: Color = _c_slot_pal.get("awning_left", Color("#C22E38"))
	var awn_r: Color = _c_slot_pal.get("awning_right", Color("#94242E"))
	var cap_t: Color = _c_slot_pal.get("cap_top", Color("#FFD647"))
	var cap_l: Color = _c_slot_pal.get("cap_left", Color("#E0AD2E"))
	var cap_r: Color = _c_slot_pal.get("cap_right", Color("#B38524"))
	var bulb_a: Color = _c_slot_pal.get("bulb_a", Color("#FFF594"))
	var bulb_b: Color = _c_slot_pal.get("bulb_b", Color("#FF854C"))
	body_t.a *= alpha
	body_l.a *= alpha
	body_r.a *= alpha
	awn_t.a *= alpha
	awn_l.a *= alpha
	awn_r.a *= alpha
	cap_t.a *= alpha
	cap_l.a *= alpha
	cap_r.a *= alpha
	bulb_a.a *= alpha
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 4.5)
	draw_circle(pos + Vector2(0, -18.0 * zoom), (46.0 + 10.0 * pulse) * zoom, Color(glow_c.r, glow_c.g, glow_c.b, (0.16 + 0.08 * pulse) * alpha))
	IsoGridRef.draw_iso_box(self, pos, tw * 1.48, th * 1.48, 36.0 * zoom, body_t, body_l, body_r)
	var win_w: float = 54.0 * zoom
	var win_h: float = 22.0 * zoom
	var win_rect := Rect2(pos + Vector2(-win_w * 0.5, -24.0 * zoom), Vector2(win_w, win_h))
	draw_rect(win_rect, Color(0.14, 0.09, 0.12, 0.94 * alpha))
	draw_rect(win_rect, cap_t, false, 2.2)
	var reel_cols: Array[Color] = [Color(1.0, 0.78, 0.22, alpha), Color(0.38, 0.84, 1.0, alpha), Color(0.96, 0.46, 0.62, alpha)]
	for ri in range(3):
		var c_idx: int = (ri + int(floor(_anim_time * 2.2))) % 3
		draw_rect(Rect2(win_rect.position + Vector2((4.0 + float(ri) * 16.5) * zoom, 4.0 * zoom), Vector2(13.0 * zoom, 14.0 * zoom)), reel_cols[c_idx])
	IsoGridRef.draw_iso_box(self, pos + Vector2(0, -38.0 * zoom), tw * 1.56, th * 1.56, 18.0 * zoom, awn_t, awn_l, awn_r)
	IsoGridRef.draw_iso_box(self, pos + Vector2(0, -54.0 * zoom), tw * 0.98, th * 0.98, 12.0 * zoom, cap_t, cap_l, cap_r)
	for bi in range(6):
		var bx: float = (-36.0 + float(bi) * 14.4) * zoom
		var lit: bool = ((bi + int(floor(_anim_time * 5.0))) & 1) == 0
		var bcol: Color = bulb_a if lit else Color(bulb_b.r, bulb_b.g, bulb_b.b, 0.80 * alpha)
		var bs: float = 6.4 * zoom
		draw_rect(Rect2(pos.x + bx - bs * 0.5, pos.y - 36.0 * zoom - bs * 0.5, bs, bs), bcol)
	var dir_s: float = -1.0 if flip_h else 1.0
	var lever_x: float = 38.0 * dir_s * zoom
	var knob_pos := pos + Vector2(lever_x + 8.0 * dir_s * zoom, (-30.0 + sin(_anim_time * 3.0) * 6.0) * zoom)
	draw_line(pos + Vector2(lever_x, -10.0 * zoom), knob_pos, Color(0.92, 0.84, 0.62, alpha), 3.0)
	draw_circle(knob_pos, 5.0 * zoom, Color(awn_t.r, awn_t.g, awn_t.b, alpha).lightened(0.15))


func _draw_decor_object(bid: String, pos: Vector2, tw: float, th: float, phase: float, flip_h: bool = false, alpha: float = 1.0) -> void:
	match bid:
		"decor_flower_bed":
			IsoGridRef.draw_diamond(self, pos, Color(0.42, 0.28, 0.16, 0.95 * alpha), Color(0.68, 0.50, 0.30, 0.90 * alpha), tw * 0.72, th * 0.72)
			IsoGridRef.draw_diamond(self, pos + Vector2(0, -2.0 * zoom), Color(0.32, 0.62, 0.28, 0.92 * alpha), Color(0, 0, 0, 0), tw * 0.58, th * 0.58)
			var offsets: Array[Vector2] = [Vector2(-12, -4), Vector2(0, -8), Vector2(12, -3), Vector2(-5, 4), Vector2(7, 5)]
			for idx in range(offsets.size()):
				var fpos: Vector2 = pos + offsets[idx] * zoom + Vector2(sin(_anim_time * 1.8 + phase + float(idx)) * 1.2 * zoom, 0)
				draw_circle(fpos, 5.2 * zoom, Color(1.0, 0.86, 0.22, alpha))
				draw_circle(fpos, 2.2 * zoom, Color(0.48, 0.26, 0.12, alpha))
		"decor_lantern":
			var glow_p: float = 0.5 + 0.5 * sin(_anim_time * 3.1 + phase)
			draw_circle(pos + Vector2(0, -24.0 * zoom), (28.0 + 6.0 * glow_p) * zoom, Color(1.0, 0.82, 0.38, (0.16 + 0.10 * glow_p) * alpha))
			draw_circle(pos + Vector2(0, 2.0 * zoom), 11.0 * zoom, Color(0, 0, 0, 0.24 * alpha))
			IsoGridRef.draw_iso_box(self, pos, 22.0 * zoom, 11.0 * zoom, 22.0 * zoom, Color(0.72, 0.70, 0.66, alpha), Color(0.56, 0.54, 0.50, alpha), Color(0.42, 0.40, 0.38, alpha))
			draw_circle(pos + Vector2(0, -24.0 * zoom), 6.2 * zoom, Color(1.0, 0.88, 0.45, alpha))
			IsoGridRef.draw_iso_box(self, pos + Vector2(0, -30.0 * zoom), 26.0 * zoom, 13.0 * zoom, 6.0 * zoom, Color(0.62, 0.58, 0.54, alpha), Color(0.48, 0.46, 0.42, alpha), Color(0.38, 0.36, 0.34, alpha))
		"decor_fountain":
			var rip: float = fposmod(_anim_time * 0.9 + phase, 1.0)
			IsoGridRef.draw_diamond(self, pos, Color(0.76, 0.76, 0.74, alpha), Color(0.52, 0.54, 0.58, alpha), tw * 0.78, th * 0.78)
			IsoGridRef.draw_diamond(self, pos + Vector2(0, -3.0 * zoom), Color(0.34, 0.74, 0.94, 0.94 * alpha), Color(0.76, 0.94, 1.0, 0.85 * alpha), tw * 0.62, th * 0.62)
			draw_arc(pos + Vector2(0, -4.0 * zoom), (6.0 + 15.0 * rip) * zoom, 0.0, TAU, 14, Color(0.88, 0.98, 1.0, (1.0 - rip) * 0.78 * alpha), 1.8)
			IsoGridRef.draw_iso_box(self, pos + Vector2(0, -4.0 * zoom), 16.0 * zoom, 8.0 * zoom, 18.0 * zoom, Color(0.82, 0.82, 0.84, alpha), Color(0.68, 0.68, 0.72, alpha), Color(0.54, 0.54, 0.58, alpha))
			var sp_h: float = 8.0 + 5.0 * sin(_anim_time * 5.2 + phase)
			draw_line(pos + Vector2(0, -20.0 * zoom), pos + Vector2(-8.0 * zoom, (-20.0 + sp_h * 0.5) * zoom), Color(0.76, 0.95, 1.0, 0.88 * alpha), 2.0)
			draw_line(pos + Vector2(0, -20.0 * zoom), pos + Vector2(8.0 * zoom, (-20.0 + sp_h * 0.5) * zoom), Color(0.76, 0.95, 1.0, 0.88 * alpha), 2.0)
			draw_circle(pos + Vector2(0, -24.0 * zoom - absf(sin(_anim_time * 4.5)) * 4.0 * zoom), 3.2 * zoom, Color(0.88, 0.98, 1.0, 0.95 * alpha))
		"decor_bench":
			var ds: float = -1.0 if flip_h else 1.0
			draw_circle(pos + Vector2(0, 3.0 * zoom), 16.0 * zoom, Color(0, 0, 0, 0.20 * alpha))
			IsoGridRef.draw_iso_box(self, pos + Vector2(-6.0 * ds * zoom, 0), 34.0 * zoom, 12.0 * zoom, 8.0 * zoom, Color(0.72, 0.48, 0.28, alpha), Color(0.56, 0.36, 0.20, alpha), Color(0.42, 0.28, 0.16, alpha))
			IsoGridRef.draw_iso_box(self, pos + Vector2(-8.0 * ds * zoom, -8.0 * zoom), 34.0 * zoom, 5.0 * zoom, 10.0 * zoom, Color(0.78, 0.54, 0.32, alpha), Color(0.60, 0.40, 0.22, alpha), Color(0.46, 0.30, 0.18, alpha))


func _draw_chimney_smoke(base_pos: Vector2, seed_phase: float, tint_magic: bool) -> void:
	for k in range(2):
		var cyc: float = fposmod(_anim_time * 0.42 + float(k) * 0.5 + seed_phase * 0.1, 1.0)
		var sx: float = base_pos.x + sin(_anim_time * 1.4 + float(k) * 2.1 + seed_phase) * 9.0 * zoom + cyc * 14.0 * zoom
		var sy: float = base_pos.y - cyc * 38.0 * zoom
		var sr: float = (4.5 + cyc * 8.5) * zoom
		var scol: Color = Color(0.86, 0.72, 1.0, (1.0 - cyc) * 0.36) if tint_magic else Color(0.96, 0.94, 0.90, (1.0 - cyc) * 0.38)
		draw_circle(Vector2(sx, sy), sr, scol)


func get_villager_cell(idx: int) -> Vector2:
	var cell_f := Vector2(7.0 + sin(_anim_time * 0.42 + float(idx) * 1.9) * 2.1, 7.5 + cos(_anim_time * 0.36 + float(idx) * 1.3) * 1.8)
	var r_cnt: int = _c_road_points.size()
	if r_cnt >= 2:
		var r_idx: int = int(floor(_anim_time * 0.45 + float(idx) * 1.7)) % r_cnt
		var next_idx: int = (r_idx + 1) % r_cnt
		var frac: float = fposmod(_anim_time * 0.45 + float(idx) * 1.7, 1.0)
		var v0: Vector2 = _c_road_points[r_idx]
		var v1: Vector2 = _c_road_points[next_idx]
		if v0.distance_to(v1) <= 2.5:
			cell_f = v0.lerp(v1, frac)
		else:
			cell_f = v0 + Vector2(sin(_anim_time * 1.1 + float(idx)) * 0.18, cos(_anim_time * 0.9 + float(idx)) * 0.14)
	return cell_f


func find_resident_near_cell(tap_cell: Vector2i) -> String:
	var residents: Array = GameState.player.get("residents", [])
	var max_check: int = min(residents.size(), 8)
	var tc := Vector2(float(tap_cell.x), float(tap_cell.y))
	for i in range(max_check):
		if get_villager_cell(i).distance_to(tc) <= 0.95:
			return str(residents[i])
	return ""


func _draw_villagers(origin: Vector2, tw: float, th: float, font: Font) -> void:
	if _c_residents_meta.is_empty():
		return
	var tunic_cols: Array[Color] = [
		Color(0.92, 0.45, 0.36), Color(0.36, 0.68, 0.92), Color(0.94, 0.78, 0.32),
		Color(0.46, 0.80, 0.52), Color(0.76, 0.50, 0.86), Color(0.95, 0.62, 0.30),
		Color(0.42, 0.82, 0.78), Color(0.88, 0.48, 0.68)
	]
	var vp_w: float = size.x
	var vp_h: float = size.y
	for i in range(_c_residents_meta.size()):
		var cell_f: Vector2 = logical_to_view_vec(get_villager_cell(i), grid_size, view_rotation)
		var pos := Vector2(
			origin.x + (cell_f.x - cell_f.y) * (tw * 0.5),
			origin.y + (cell_f.x + cell_f.y) * (th * 0.5)
		)
		if pos.x < -80.0 or pos.x > vp_w + 80.0 or pos.y < -80.0 or pos.y > vp_h + 80.0:
			continue
		var bob: float = absf(sin(_anim_time * 4.2 + float(i) * 1.4)) * 3.5 * zoom
		draw_circle(pos + Vector2(0, 2.0 * zoom), 6.5 * zoom, Color(0, 0, 0, 0.24))
		draw_circle(pos + Vector2(0, -8.0 * zoom - bob), 7.0 * zoom, tunic_cols[i % tunic_cols.size()])
		draw_circle(pos + Vector2(0, -17.0 * zoom - bob), 5.2 * zoom, Color(0.98, 0.86, 0.74))
		if font != null and zoom >= 0.85:
			var r_meta: Dictionary = _c_residents_meta[i]
			var nm: String = str(r_meta["name_short"])
			if not nm.is_empty():
				draw_string(font, pos + Vector2(-18, -26.0 * zoom - bob), nm, HORIZONTAL_ALIGNMENT_CENTER, 36.0, 12, Color(1.0, 0.98, 0.92, 0.86))
			var b_cycle: float = fposmod(_anim_time * 0.22 + float(i) * 0.37, 1.0)
			var bubbles: Array = r_meta["bubbles"]
			if not bubbles.is_empty() and b_cycle < 0.28:
				var line_idx: int = int(floor(_anim_time * 0.22 + float(i))) % bubbles.size()
				var b_txt: String = str(bubbles[line_idx])
				var bw: float = maxf(54.0, float(b_txt.length() * 11) + 16.0)
				var bpos := Vector2(pos.x - bw * 0.5, pos.y - 54.0 * zoom - bob)
				draw_style_box(_bubble_style, Rect2(bpos, Vector2(bw, 20.0)))
				draw_string(font, bpos + Vector2(0, 14.5), b_txt, HORIZONTAL_ALIGNMENT_CENTER, bw, 11, Color(0.28, 0.18, 0.12))


func _draw_ambient_motes() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var theme_style: String = _c_theme_style
	for m_idx in range(_motes.size()):
		var m: Dictionary = _motes[m_idx]
		var spd: float = float(m["spd"])
		var ph: float = float(m["phase"])
		var mr: float = float(m["r"])
		if theme_style == "sakura":
			var sx: float = fposmod(float(m["nx"]) + _anim_time * (spd * 1.45) + sin(_anim_time * 1.1 + ph) * 0.025, 1.0) * size.x
			var sy: float = fposmod(float(m["ny"]) + _anim_time * (spd * 2.2), 1.0) * size.y
			var pcol: Color = Color(1.0, 0.78, 0.86, 0.82) if (m_idx & 1) == 0 else Color(1.0, 0.90, 0.94, 0.78)
			draw_rect(Rect2(sx - mr, sy - mr * 0.7, mr * 2.0, mr * 1.4), pcol)
		elif theme_style == "starlight":
			var fx: float = fposmod(float(m["nx"]) + sin(_anim_time * 0.65 + ph) * 0.035 + _anim_time * spd * 0.45, 1.0) * size.x
			var fy: float = (float(m["ny"]) + cos(_anim_time * 0.85 + ph) * 0.032) * size.y
			var glow: float = 0.35 + 0.55 * (0.5 + 0.5 * sin(_anim_time * 2.8 + ph))
			draw_rect(Rect2(fx - mr * 1.6, fy - mr * 1.6, mr * 3.2, mr * 3.2), Color(1.0, 0.90, 0.44, glow * 0.25))
			draw_rect(Rect2(fx - mr * 0.7, fy - mr * 0.7, mr * 1.4, mr * 1.4), Color(1.0, 0.96, 0.68, glow))
		else:
			var mx: float = fposmod(float(m["nx"]) + _anim_time * spd, 1.0) * size.x
			var my: float = (float(m["ny"]) + sin(_anim_time * 0.9 + ph) * 0.025) * size.y
			if m_idx < 3:
				var flap: float = absf(sin(_anim_time * 12.0 + ph)) * 4.5 + 1.5
				var bcol: Color = Color(1.0, 0.86, 0.42, 0.82) if m_idx == 0 else Color(0.96, 0.72, 0.88, 0.78)
				draw_rect(Rect2(mx - flap * 0.7 - 2.4, my - 2.2, 4.8, 4.4), bcol)
				draw_rect(Rect2(mx + flap * 0.7 - 2.4, my - 2.2, 4.8, 4.4), bcol)
			else:
				var alpha: float = 0.20 + 0.20 * (0.5 + 0.5 * sin(_anim_time * 1.8 + ph))
				var mote_c: Color = Color(1.0, 0.82, 0.52, alpha) if theme_style == "sunset" else Color(1.0, 0.96, 0.72, alpha)
				draw_rect(Rect2(mx - mr, my - mr, mr * 2.0, mr * 2.0), mote_c)


func _draw_cozy_background() -> void:
	var theme_style: String = _c_theme_style
	var top_col := Color(0.76, 0.89, 0.96)
	var mid_col := Color(0.95, 0.96, 0.86)
	var bot_col := Color(0.68, 0.84, 0.62)
	var hill_back_col := Color(0.56, 0.74, 0.54, 0.42)
	var hill_front_col := Color(0.49, 0.69, 0.45, 0.48)
	var sun_pos := Vector2(size.x * 0.16, size.y * 0.18)
	var sun_halo := Color(1.0, 0.97, 0.82, 0.22)
	var sun_core := Color(1.0, 0.98, 0.88, 0.30)
	var cloud_col := Color(1.0, 1.0, 0.98, 0.45)

	match theme_style:
		"sunset":
			top_col = Color(0.54, 0.40, 0.66)
			mid_col = Color(0.98, 0.68, 0.46)
			bot_col = Color(0.76, 0.58, 0.40)
			hill_back_col = Color(0.46, 0.34, 0.42, 0.52)
			hill_front_col = Color(0.38, 0.30, 0.28, 0.58)
			sun_pos = Vector2(size.x * 0.78, size.y * 0.34)
			sun_halo = Color(1.0, 0.64, 0.30, 0.28)
			sun_core = Color(1.0, 0.88, 0.52, 0.48)
			cloud_col = Color(1.0, 0.84, 0.68, 0.42)
		"starlight":
			top_col = Color(0.10, 0.13, 0.26)
			mid_col = Color(0.18, 0.22, 0.40)
			bot_col = Color(0.18, 0.30, 0.28)
			hill_back_col = Color(0.12, 0.18, 0.26, 0.72)
			hill_front_col = Color(0.09, 0.16, 0.20, 0.80)
			sun_pos = Vector2(size.x * 0.80, size.y * 0.16)
			sun_halo = Color(0.72, 0.84, 1.0, 0.16)
			sun_core = Color(0.96, 0.96, 0.82, 0.88)
			cloud_col = Color(0.40, 0.46, 0.68, 0.24)
		"sakura":
			top_col = Color(0.86, 0.88, 0.98)
			mid_col = Color(0.99, 0.88, 0.92)
			bot_col = Color(0.78, 0.88, 0.74)
			hill_back_col = Color(0.76, 0.66, 0.74, 0.40)
			hill_front_col = Color(0.62, 0.72, 0.58, 0.46)
			sun_pos = Vector2(size.x * 0.20, size.y * 0.18)
			sun_halo = Color(1.0, 0.90, 0.94, 0.26)
			sun_core = Color(1.0, 0.96, 0.98, 0.36)
			cloud_col = Color(1.0, 0.96, 0.98, 0.50)

	var strips: int = 8
	var strip_h: float = (size.y / float(strips)) + 2.0
	for i in range(strips):
		var t0: float = float(i) / float(strips)
		var col: Color = top_col.lerp(mid_col, t0 * 2.0) if t0 < 0.5 else mid_col.lerp(bot_col, (t0 - 0.5) * 2.0)
		draw_rect(Rect2(0, size.y * t0, size.x, strip_h), col)

	if theme_style == "starlight":
		for si in range(16):
			var h_st: int = absi(si * 73856093 + 911)
			var sx: float = float(h_st % 1000) / 1000.0 * size.x
			var sy: float = float((h_st >> 5) % 480) / 1000.0 * size.y
			var twk: float = 0.35 + 0.65 * (0.5 + 0.5 * sin(_anim_time * 2.4 + float(si) * 1.3))
			var ss: float = 2.6 + float(si & 1) * 1.4
			draw_rect(Rect2(sx, sy, ss, ss), Color(1.0, 0.98, 0.88, twk * 0.88))
		draw_circle(sun_pos, 110.0, sun_halo)
		draw_circle(sun_pos, 34.0, sun_core)
		draw_circle(sun_pos + Vector2(12.0, -7.0), 30.0, top_col.lerp(mid_col, 0.32))
	else:
		draw_circle(sun_pos, 180.0, sun_halo)
		draw_circle(sun_pos, 105.0, sun_core)

	var cloud_defs: Array = [
		[0.14, 0.14, 52.0, 0.008],
		[0.78, 0.15, 62.0, 0.006],
		[0.44, 0.10, 42.0, 0.010]
	]
	for cl: Array in cloud_defs:
		var cx: float = fposmod(float(cl[0]) + _anim_time * float(cl[3]), 1.24) - 0.12
		var cp := Vector2(size.x * cx, size.y * float(cl[1]))
		var cr: float = float(cl[2])
		draw_circle(cp, cr, cloud_col)
		draw_circle(cp + Vector2(-cr * 0.8, cr * 0.18), cr * 0.72, Color(cloud_col.r, cloud_col.g, cloud_col.b, cloud_col.a * 0.92))
		draw_circle(cp + Vector2(cr * 0.82, cr * 0.2), cr * 0.68, Color(cloud_col.r, cloud_col.g, cloud_col.b, cloud_col.a * 0.92))

	var hill_pts := PackedVector2Array([
		Vector2(0, size.y),
		Vector2(0, size.y * 0.62),
		Vector2(size.x * 0.18, size.y * 0.48),
		Vector2(size.x * 0.38, size.y * 0.56),
		Vector2(size.x * 0.62, size.y * 0.44),
		Vector2(size.x * 0.84, size.y * 0.54),
		Vector2(size.x, size.y * 0.46),
		Vector2(size.x, size.y)
	])
	draw_colored_polygon(hill_pts, hill_back_col)

	var hill_front := PackedVector2Array([
		Vector2(0, size.y),
		Vector2(0, size.y * 0.72),
		Vector2(size.x * 0.25, size.y * 0.62),
		Vector2(size.x * 0.52, size.y * 0.68),
		Vector2(size.x * 0.76, size.y * 0.58),
		Vector2(size.x, size.y * 0.66),
		Vector2(size.x, size.y)
	])
	draw_colored_polygon(hill_front, hill_front_col)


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
