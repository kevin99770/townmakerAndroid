class_name TalentTreeCanvas
extends Control
## 類 PoE 四分支被動天賦樹互動畫布：顯示象限色塊、連線狀態、顯著節點／核心大點外框與選取光環。
const TalentCalcRef = preload("res://scripts/core/talent_calc.gd")

signal node_clicked(node_id: String)

var tree_data: Dictionary = {}
var talent_calc: TalentCalcRef
var allocated: Array = []
var player_level: int = 1
var selected_node_id: String = ""


func setup(p_tree_data: Dictionary, p_allocated: Array, p_level: int, p_selected_id: String = "") -> void:
	tree_data = p_tree_data
	talent_calc = TalentCalcRef.new(tree_data)
	allocated = p_allocated
	player_level = p_level
	selected_node_id = p_selected_id
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if not event.pressed:
			_hit_test(event.position)
		accept_event()
		return
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_hit_test(event.position)


func _hit_test(pos: Vector2) -> void:
	var best_id: String = ""
	var best_dist: float = 40.0
	for n_var: Variant in tree_data.get("nodes", []):
		var n: Dictionary = n_var
		var d: float = pos.distance_to(_node_pos(n))
		if d <= best_dist:
			best_dist = d
			best_id = str(n.get("id", ""))
	if not best_id.is_empty():
		node_clicked.emit(best_id)


func _node_pos(node_def: Dictionary) -> Vector2:
	var p: Array = node_def.get("pos", [0.5, 0.5])
	return Vector2(float(p[0]) * size.x, float(p[1]) * size.y)


func _branch_color(branch_id: String) -> Color:
	match branch_id:
		"berserk": return Color("#FF8A65")
		"bastion": return Color("#81C784")
		"shadow": return Color("#4DD0E1")
		"arcane": return Color("#BA68C8")
		_: return Color("#FFD54F")


static func make_edge_key(a: String, b: String) -> String:
	return ("%s|%s" % [a, b]) if a < b else ("%s|%s" % [b, a])


func _draw() -> void:
	if tree_data.is_empty():
		return
	var font: Font = get_theme_default_font()
	var start_id: String = str(tree_data.get("starting_node_id", "origin_core"))

	# 0. 四象限柔和背景與分支標籤
	draw_rect(Rect2(0.0, 0.0, size.x * 0.5, size.y * 0.5), Color(0.24, 0.11, 0.09, 0.28))
	draw_rect(Rect2(size.x * 0.5, 0.0, size.x * 0.5, size.y * 0.5), Color(0.09, 0.20, 0.12, 0.28))
	draw_rect(Rect2(0.0, size.y * 0.5, size.x * 0.5, size.y * 0.5), Color(0.07, 0.18, 0.22, 0.28))
	draw_rect(Rect2(size.x * 0.5, size.y * 0.5, size.x * 0.5, size.y * 0.5), Color(0.18, 0.10, 0.25, 0.28))
	draw_line(Vector2(size.x * 0.5, 0.0), Vector2(size.x * 0.5, size.y), Color(1, 1, 1, 0.08), 2.0)
	draw_line(Vector2(0.0, size.y * 0.5), Vector2(size.x, size.y * 0.5), Color(1, 1, 1, 0.08), 2.0)

	if font != null:
		for b_var: Variant in tree_data.get("branches", []):
			var b: Dictionary = b_var
			var lp: Array = b.get("label_pos", [0.2, 0.05])
			var bc := Color(str(b.get("color_hex", "#FFFFFF")))
			draw_string(font, Vector2(float(lp[0]) * size.x - 56.0, float(lp[1]) * size.y), str(b.get("name_zh", "")), HORIZONTAL_ALIGNMENT_CENTER, 112.0, 18, bc)

	var nodes_by_id: Dictionary = {}
	for n_var: Variant in tree_data.get("nodes", []):
		var n: Dictionary = n_var
		nodes_by_id[str(n.get("id", ""))] = n

	# 1. 連線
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
			var b_pos: Vector2 = _node_pos(nodes_by_id[tid])
			var both_active: bool = (nid == start_id or allocated.has(nid)) and (tid == start_id or allocated.has(tid))
			var either_active: bool = (nid == start_id or allocated.has(nid)) or (tid == start_id or allocated.has(tid))
			var col: Color = Color(0.96, 0.80, 0.34) if both_active else (Color(0.55, 0.78, 0.72, 0.82) if either_active else Color(0.42, 0.45, 0.52, 0.65))
			draw_line(a_pos, b_pos, col, 4.5 if both_active else (3.0 if either_active else 2.0), true)

	# 2. 節點本體（小點／顯著被動菱形環／核心大點雙環）
	for nid: String in nodes_by_id.keys():
		var n: Dictionary = nodes_by_id[nid]
		var pos: Vector2 = _node_pos(n)
		var ntype: String = str(n.get("type", "minor"))
		var bcol: Color = _branch_color(str(n.get("branch", "core")))
		var radius: float = 28.0 if ntype == "keystone" else (25.0 if ntype == "start" else (22.0 if ntype == "notable" else 17.0))
		var is_active: bool = (nid == start_id) or allocated.has(nid)
		var can_pick: bool = talent_calc != null and talent_calc.can_allocate(nid, allocated, player_level)
		var is_sel: bool = (nid == selected_node_id)

		if is_sel:
			draw_circle(pos, radius + 9.0, Color(1.0, 0.96, 0.65, 0.28))
			draw_arc(pos, radius + 9.0, 0.0, TAU, 28, Color(1.0, 0.96, 0.65, 0.95), 2.5, true)

		var fill: Color = bcol.darkened(0.65)
		if is_active:
			fill = bcol if ntype != "keystone" else Color(1.0, 0.72, 0.26)
		elif can_pick:
			fill = bcol.darkened(0.28)
		draw_circle(pos, radius, fill)

		if ntype == "keystone":
			draw_arc(pos, radius + 3.0, 0.0, TAU, 8, Color(1.0, 0.88, 0.45, 0.95 if (is_active or can_pick) else 0.45), 3.0, true)
		elif ntype == "notable":
			var pts := PackedVector2Array([
				pos + Vector2(0, -radius - 4.0),
				pos + Vector2(radius + 4.0, 0),
				pos + Vector2(0, radius + 4.0),
				pos + Vector2(-radius - 4.0, 0),
				pos + Vector2(0, -radius - 4.0)
			])
			draw_polyline(pts, Color(1.0, 0.95, 0.78, 0.92 if (is_active or can_pick) else 0.45), 2.4, true)
		else:
			draw_arc(pos, radius, 0.0, TAU, 24, Color(0.95, 0.95, 0.95, 0.88 if (is_active or can_pick) else 0.35), 2.2, true)

		if font != null:
			var label: String = str(n.get("name_zh", nid)).replace("核心：", "")
			var lcol: Color = Color(1.0, 0.94, 0.72) if is_active else (Color(0.95, 0.98, 0.96) if can_pick else Color(0.76, 0.78, 0.84))
			draw_string(font, pos + Vector2(-56.0, radius + 16.0), label, HORIZONTAL_ALIGNMENT_CENTER, 112.0, 13 if ntype == "minor" else 14, lcol)
