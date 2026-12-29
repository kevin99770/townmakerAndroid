class_name TalentTreeCanvas
extends Control
## 類 PoE 跨象限交聯被動天賦星盤畫布：支援雙指捏合／滾輪縮放、單指拖曳平移、分支篩選高亮、跨界橋樑光軌與最短路徑預覽。
const TalentCalcRef = preload("res://scripts/core/talent_calc.gd")

signal node_clicked(node_id: String)
signal view_changed(new_zoom: float, new_pan: Vector2)

const WORLD_W: float = 1760.0
const WORLD_H: float = 1040.0
const MIN_ZOOM: float = 0.54
const MAX_ZOOM: float = 1.85
const DRAG_THRESHOLD_TOUCH: float = 14.0
const DRAG_THRESHOLD_MOUSE: float = 8.0

var tree_data: Dictionary = {}
var talent_calc: TalentCalcRef
var allocated: Array = []
var player_level: int = 1
var selected_node_id: String = ""
var branch_filter: String = "all" # "all", "berserk", "bastion", "shadow", "arcane", "hybrid"
var preview_path: Array[String] = []

var zoom: float = 0.78
var pan_offset := Vector2.ZERO

# 觸控與滑鼠拖曳／捏合狀態
var _active_touches: Dictionary = {}
var _touch_down_pos := Vector2.ZERO
var _touch_moved: bool = false
var _pinch_active: bool = false
var _pinch_prev_dist: float = 0.0
var _pinch_prev_center := Vector2.ZERO

var _mouse_down: bool = false
var _mouse_down_pos := Vector2.ZERO
var _mouse_last_pos := Vector2.ZERO
var _mouse_dragged: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	set_meta("handles_own_drag", true)


func setup(
	p_tree_data: Dictionary,
	p_allocated: Array,
	p_level: int,
	p_selected_id: String = "",
	p_branch_filter: String = "all",
	p_zoom: float = 0.78,
	p_pan: Vector2 = Vector2.ZERO
) -> void:
	tree_data = p_tree_data
	talent_calc = TalentCalcRef.new(tree_data)
	allocated = p_allocated
	player_level = p_level
	selected_node_id = p_selected_id
	branch_filter = p_branch_filter
	zoom = clampf(p_zoom, MIN_ZOOM, MAX_ZOOM)
	pan_offset = p_pan
	preview_path = []
	if talent_calc != null and not selected_node_id.is_empty():
		var start_id: String = str(tree_data.get("starting_node_id", "origin_core"))
		if selected_node_id != start_id and not allocated.has(selected_node_id):
			preview_path = talent_calc.find_shortest_path(selected_node_id, allocated)
	_clamp_pan()
	queue_redraw()


func zoom_by(delta_z: float) -> void:
	zoom = clampf(zoom + delta_z, MIN_ZOOM, MAX_ZOOM)
	_clamp_pan()
	view_changed.emit(zoom, pan_offset)
	queue_redraw()


func reset_view() -> void:
	zoom = 0.78
	pan_offset = Vector2.ZERO
	_clamp_pan()
	view_changed.emit(zoom, pan_offset)
	queue_redraw()


func _clamp_pan() -> void:
	var half_w: float = maxf(240.0, WORLD_W * zoom * 0.48)
	var half_h: float = maxf(180.0, WORLD_H * zoom * 0.48)
	pan_offset.x = clampf(pan_offset.x, -half_w, half_w)
	pan_offset.y = clampf(pan_offset.y, -half_h, half_h)


func _world_to_screen(world_pt: Vector2) -> Vector2:
	var center: Vector2 = size * 0.5 + pan_offset
	return center + (world_pt - Vector2(WORLD_W * 0.5, WORLD_H * 0.5)) * zoom


func _node_pos(node_def: Dictionary) -> Vector2:
	var p: Array = node_def.get("pos", [0.5, 0.5])
	return _world_to_screen(Vector2(float(p[0]) * WORLD_W, float(p[1]) * WORLD_H))


func _gui_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			_active_touches[event.index] = event.position
			if _active_touches.size() == 1:
				_touch_down_pos = event.position
				_touch_moved = false
				_pinch_active = false
			elif _active_touches.size() >= 2:
				_pinch_active = true
				_touch_moved = true
				var pts: Array = _active_touches.values()
				_pinch_prev_dist = maxf(1.0, (pts[0] as Vector2).distance_to(pts[1] as Vector2))
				_pinch_prev_center = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
		else:
			var was_single_tap: bool = (_active_touches.size() == 1 and not _touch_moved and not _pinch_active)
			_active_touches.erase(event.index)
			if _active_touches.size() < 2:
				_pinch_active = false
			if was_single_tap:
				_hit_test(event.position)
			elif _touch_moved:
				view_changed.emit(zoom, pan_offset)
		accept_event()
		return

	if event is InputEventScreenDrag:
		if not _active_touches.has(event.index):
			_active_touches[event.index] = event.position
		var prev_pos: Vector2 = _active_touches[event.index]
		_active_touches[event.index] = event.position
		if _active_touches.size() >= 2:
			var pts: Array = _active_touches.values()
			var dist: float = maxf(1.0, (pts[0] as Vector2).distance_to(pts[1] as Vector2))
			var center_p: Vector2 = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
			if _pinch_active and _pinch_prev_dist > 1.0:
				var factor: float = clampf(dist / _pinch_prev_dist, 0.80, 1.25)
				_zoom_at(center_p, zoom * factor)
				pan_offset += (center_p - _pinch_prev_center)
				_clamp_pan()
				queue_redraw()
			_pinch_prev_dist = dist
			_pinch_prev_center = center_p
			_pinch_active = true
			_touch_moved = true
		else:
			if not _touch_moved and event.position.distance_to(_touch_down_pos) >= DRAG_THRESHOLD_TOUCH:
				_touch_moved = true
			if _touch_moved:
				pan_offset += (event.position - prev_pos)
				_clamp_pan()
				queue_redraw()
		accept_event()
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_at(event.position, zoom + 0.12)
			view_changed.emit(zoom, pan_offset)
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_at(event.position, zoom - 0.12)
			view_changed.emit(zoom, pan_offset)
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_mouse_down = true
				_mouse_dragged = false
				_mouse_down_pos = event.position
				_mouse_last_pos = event.position
			else:
				var was_click: bool = _mouse_down and not _mouse_dragged
				_mouse_down = false
				if was_click:
					_hit_test(event.position)
				elif _mouse_dragged:
					view_changed.emit(zoom, pan_offset)
				_mouse_dragged = false
			accept_event()
			return

	if event is InputEventMouseMotion and _mouse_down:
		if not _mouse_dragged and event.position.distance_to(_mouse_down_pos) >= DRAG_THRESHOLD_MOUSE:
			_mouse_dragged = true
		if _mouse_dragged:
			pan_offset += (event.position - _mouse_last_pos)
			_mouse_last_pos = event.position
			_clamp_pan()
			queue_redraw()
		accept_event()


func _zoom_at(pivot_screen: Vector2, new_zoom: float) -> void:
	var old_z: float = zoom
	var clamped: float = clampf(new_zoom, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(old_z, clamped):
		return
	var cur_center: Vector2 = size * 0.5 + pan_offset
	var rel: Vector2 = (pivot_screen - cur_center) / old_z
	zoom = clamped
	var new_center: Vector2 = pivot_screen - rel * zoom
	pan_offset = new_center - size * 0.5
	_clamp_pan()
	queue_redraw()


func _hit_test(pos: Vector2) -> void:
	var best_id: String = ""
	var best_dist: float = maxf(30.0, 38.0 * zoom)
	for n_var: Variant in tree_data.get("nodes", []):
		var n: Dictionary = n_var
		var d: float = pos.distance_to(_node_pos(n))
		if d <= best_dist:
			best_dist = d
			best_id = str(n.get("id", ""))
	if not best_id.is_empty():
		node_clicked.emit(best_id)


func _branch_color(branch_id: String) -> Color:
	match branch_id:
		"berserk": return Color("#FF8A65")
		"bastion": return Color("#81C784")
		"shadow": return Color("#4DD0E1")
		"arcane": return Color("#BA68C8")
		"hybrid": return Color("#FFE082")
		_: return Color("#FFD54F")


func _matches_filter(node_def: Dictionary) -> bool:
	if branch_filter == "all":
		return true
	var br: String = str(node_def.get("branch", "core"))
	if br == "core" or br == branch_filter:
		return true
	if br == "hybrid":
		var pair: Array = node_def.get("bridge_pair", [])
		if pair.has(branch_filter):
			return true
	return false


static func make_edge_key(a: String, b: String) -> String:
	return ("%s|%s" % [a, b]) if a < b else ("%s|%s" % [b, a])


func _draw_dashed_line_simple(a: Vector2, b: Vector2, col: Color, width: float, dash_len: float = 10.0, gap_len: float = 7.0) -> void:
	var diff: Vector2 = b - a
	var total: float = diff.length()
	if total <= 1.0:
		return
	var dir: Vector2 = diff / total
	var dist: float = 0.0
	while dist < total:
		var seg_end: float = minf(total, dist + dash_len)
		draw_line(a + dir * dist, a + dir * seg_end, col, width, false)
		dist += dash_len + gap_len


func _draw() -> void:
	if tree_data.is_empty():
		return
	var font: Font = get_theme_default_font()
	var start_id: String = str(tree_data.get("starting_node_id", "origin_core"))

	# 0. 深空星盤底色與四象限柔和色塊（跟隨平移縮放）
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.07, 0.11, 0.96))
	var tl: Vector2 = _world_to_screen(Vector2(0.0, 0.0))
	var mid: Vector2 = _world_to_screen(Vector2(WORLD_W * 0.5, WORLD_H * 0.5))
	var br_pt: Vector2 = _world_to_screen(Vector2(WORLD_W, WORLD_H))
	draw_rect(Rect2(tl, mid - tl), Color(0.24, 0.11, 0.09, 0.30))
	draw_rect(Rect2(Vector2(mid.x, tl.y), Vector2(br_pt.x - mid.x, mid.y - tl.y)), Color(0.09, 0.20, 0.12, 0.30))
	draw_rect(Rect2(Vector2(tl.x, mid.y), Vector2(mid.x - tl.x, br_pt.y - mid.y)), Color(0.07, 0.18, 0.22, 0.30))
	draw_rect(Rect2(mid, br_pt - mid), Color(0.18, 0.10, 0.25, 0.30))

	# 跨象限交聯星環參考線（視覺引導四橋位置）
	draw_line(Vector2(mid.x, tl.y), Vector2(mid.x, br_pt.y), Color(1.0, 0.92, 0.62, 0.14), 2.0)
	draw_line(Vector2(tl.x, mid.y), Vector2(br_pt.x, mid.y), Color(1.0, 0.92, 0.62, 0.14), 2.0)
	var ring_pts := PackedVector2Array([
		_world_to_screen(Vector2(WORLD_W * 0.50, WORLD_H * 0.07)),
		_world_to_screen(Vector2(WORLD_W * 0.94, WORLD_H * 0.50)),
		_world_to_screen(Vector2(WORLD_W * 0.50, WORLD_H * 0.93)),
		_world_to_screen(Vector2(WORLD_W * 0.06, WORLD_H * 0.50)),
		_world_to_screen(Vector2(WORLD_W * 0.50, WORLD_H * 0.07))
	])
	draw_polyline(ring_pts, Color(1.0, 0.88, 0.45, 0.10), 2.0, false)

	if font != null:
		var lbl_fs: int = clampi(int(round(20.0 * zoom)), 13, 24)
		for b_var: Variant in tree_data.get("branches", []):
			var b: Dictionary = b_var
			var lp: Array = b.get("label_pos", [0.2, 0.05])
			var bc := Color(str(b.get("color_hex", "#FFFFFF")))
			var b_screen: Vector2 = _world_to_screen(Vector2(float(lp[0]) * WORLD_W, float(lp[1]) * WORLD_H))
			draw_string(font, b_screen + Vector2(-74.0, 0.0), str(b.get("name_zh", "")), HORIZONTAL_ALIGNMENT_CENTER, 148.0, lbl_fs, bc)

	var nodes_by_id: Dictionary = {}
	for n_var: Variant in tree_data.get("nodes", []):
		var n: Dictionary = n_var
		nodes_by_id[str(n.get("id", ""))] = n

	# 建立最短路徑邊與步驟索引查表
	var preview_step_idx: Dictionary = {}
	var preview_edges: Dictionary = {}
	if not preview_path.is_empty():
		for i in range(preview_path.size()):
			preview_step_idx[preview_path[i]] = i + 1
		# 找出第 1 步連接的已啟動鄰居
		var first_n: Dictionary = nodes_by_id.get(preview_path[0], {})
		for nb_v: Variant in first_n.get("connections", []):
			var nbid: String = str(nb_v)
			if nbid == start_id or allocated.has(nbid):
				preview_edges[make_edge_key(preview_path[0], nbid)] = true
				break
		for i in range(preview_path.size() - 1):
			preview_edges[make_edge_key(preview_path[i], preview_path[i + 1])] = true

	# 1. 繪製連線（區分普通線、跨界交聯光軌與最短路徑預覽線）
	var drawn: Dictionary = {}
	for nid: String in nodes_by_id.keys():
		var n: Dictionary = nodes_by_id[nid]
		var a_pos: Vector2 = _node_pos(n)
		for target_var: Variant in n.get("connections", []):
			var tid: String = str(target_var)
			if not nodes_by_id.has(tid):
				continue
			var edge_key: String = make_edge_key(nid, tid)
			if drawn.has(edge_key):
				continue
			drawn[edge_key] = true
			var b_def: Dictionary = nodes_by_id[tid]
			var b_pos: Vector2 = _node_pos(b_def)
			var both_active: bool = (nid == start_id or allocated.has(nid)) and (tid == start_id or allocated.has(tid))
			var either_active: bool = (nid == start_id or allocated.has(nid)) or (tid == start_id or allocated.has(tid))
			var is_cross: bool = talent_calc != null and talent_calc.is_cross_branch_edge(nid, tid)
			var is_preview: bool = preview_edges.has(edge_key)
			var dim_mult: float = 1.0 if (_matches_filter(n) or _matches_filter(b_def) or both_active or is_preview) else 0.28

			if is_preview:
				draw_line(a_pos, b_pos, Color(0.42, 0.96, 1.0, 0.95), maxf(3.0, 5.2 * zoom), false)
			elif both_active:
				var act_col: Color = Color(1.0, 0.86, 0.36) if is_cross else Color(0.96, 0.80, 0.34)
				draw_line(a_pos, b_pos, act_col, maxf(2.6, 4.6 * zoom), false)
			elif is_cross:
				var br_col := Color(0.98, 0.84, 0.44, (0.76 if either_active else 0.48) * dim_mult)
				_draw_dashed_line_simple(a_pos, b_pos, br_col, maxf(1.8, (3.2 if either_active else 2.4) * zoom), 11.0 * zoom, 6.0 * zoom)
			else:
				var col: Color = Color(0.55, 0.78, 0.72, 0.82 * dim_mult) if either_active else Color(0.42, 0.46, 0.56, 0.56 * dim_mult)
				draw_line(a_pos, b_pos, col, maxf(1.4, (3.0 if either_active else 2.0) * zoom), false)

	# 2. 繪製節點本體（小點／顯著菱形環／跨界星芒／核心雙八角環）
	var font_minor: int = clampi(int(round(14.0 * zoom)), 10, 18)
	var font_notable: int = clampi(int(round(15.0 * zoom)), 11, 20)
	var font_step: int = clampi(int(round(13.0 * zoom)), 10, 16)
	for nid: String in nodes_by_id.keys():
		var n: Dictionary = nodes_by_id[nid]
		var pos: Vector2 = _node_pos(n)
		if pos.x < -80.0 or pos.x > size.x + 80.0 or pos.y < -80.0 or pos.y > size.y + 80.0:
			continue
		var ntype: String = str(n.get("type", "minor"))
		var br: String = str(n.get("branch", "core"))
		var bcol: Color = _branch_color(br)
		var base_r: float = 31.0 if ntype == "keystone" else (24.0 if ntype == "start" else (22.0 if ntype == "notable" else 14.0))
		var radius: float = base_r * zoom
		var is_active: bool = (nid == start_id) or allocated.has(nid)
		var can_pick: bool = talent_calc != null and talent_calc.can_allocate(nid, allocated, player_level)
		var is_sel: bool = (nid == selected_node_id)
		var in_preview: bool = preview_step_idx.has(nid)
		var filter_alpha: float = 1.0 if (_matches_filter(n) or is_active or is_sel or in_preview) else 0.28

		if is_sel:
			draw_circle(pos, radius + 9.0 * zoom, Color(1.0, 0.96, 0.65, 0.30))
			draw_arc(pos, radius + 9.0 * zoom, 0.0, TAU, 28, Color(1.0, 0.96, 0.65, 0.96), 2.5, false)
		elif in_preview:
			draw_circle(pos, radius + 7.0 * zoom, Color(0.38, 0.94, 1.0, 0.24))
			draw_arc(pos, radius + 7.0 * zoom, 0.0, TAU, 24, Color(0.42, 0.96, 1.0, 0.90), 2.2, false)

		var fill: Color = bcol.darkened(0.65)
		if is_active:
			fill = bcol if ntype != "keystone" else Color(1.0, 0.72, 0.26)
		elif can_pick:
			fill = bcol.darkened(0.24)
		fill.a *= filter_alpha
		draw_circle(pos, radius, fill)

		# 跨界橋樑中心徽紋（讓玩家一眼看出這是跨象限交匯節點）
		if br == "hybrid":
			var s_r: float = radius * 0.42
			var star := PackedVector2Array([
				pos + Vector2(0.0, -s_r),
				pos + Vector2(s_r, 0.0),
				pos + Vector2(0.0, s_r),
				pos + Vector2(-s_r, 0.0)
			])
			draw_colored_polygon(star, Color(1.0, 0.98, 0.85, (0.90 if is_active else 0.55) * filter_alpha))

		if ntype == "keystone":
			var k_col := Color(1.0, 0.88, 0.42, (0.98 if (is_active or can_pick) else 0.52) * filter_alpha)
			draw_arc(pos, radius + 3.5 * zoom, 0.0, TAU, 8, k_col, maxf(2.4, 3.4 * zoom), false)
			draw_arc(pos, radius + 7.5 * zoom, 0.0, TAU, 8, Color(0.55, 0.95, 1.0, (0.76 if br == "hybrid" else 0.40) * filter_alpha), 2.0, false)
		elif ntype == "notable":
			var pts := PackedVector2Array([
				pos + Vector2(0, -radius - 4.5 * zoom),
				pos + Vector2(radius + 4.5 * zoom, 0),
				pos + Vector2(0, radius + 4.5 * zoom),
				pos + Vector2(-radius - 4.5 * zoom, 0),
				pos + Vector2(0, -radius - 4.5 * zoom)
			])
			draw_polyline(pts, Color(1.0, 0.95, 0.78, (0.96 if (is_active or can_pick) else 0.50) * filter_alpha), 2.5, false)
		else:
			draw_arc(pos, radius, 0.0, TAU, 18, Color(0.92, 0.94, 0.98, (0.85 if (is_active or can_pick) else 0.34) * filter_alpha), 1.6, false)

		if font != null:
			if in_preview:
				var step_txt: String = str(int(preview_step_idx[nid]))
				draw_string(font, pos + Vector2(-12.0, 5.0), step_txt, HORIZONTAL_ALIGNMENT_CENTER, 24.0, font_step, Color(0.05, 0.14, 0.20))
			var label: String = str(n.get("name_zh", nid)).replace("核心：", "")
			var lcol: Color = Color(1.0, 0.94, 0.72) if is_active else (Color(0.95, 0.98, 0.96) if (can_pick or in_preview) else Color(0.76, 0.78, 0.84))
			lcol.a *= filter_alpha
			var lbl_w: float = 128.0 * maxf(0.85, zoom)
			draw_string(font, pos + Vector2(-lbl_w * 0.5, radius + 16.0 * maxf(0.85, zoom)), label, HORIZONTAL_ALIGNMENT_CENTER, lbl_w, font_minor if ntype == "minor" else font_notable, lcol)

	# 3. 左下角三階圖例與操作提示
	if font != null:
		draw_string(font, Vector2(14.0, size.y - 12.0), "● 小天賦（基礎微幅）｜◆ 中天賦（顯著強化）｜❂ 大天賦（規則質變核心）｜縮放 %.0f%%｜金色虛線＝跨界橋" % (zoom * 100.0), HORIZONTAL_ALIGNMENT_LEFT, size.x - 28.0, 14, Color(0.88, 0.90, 0.96, 0.78))
