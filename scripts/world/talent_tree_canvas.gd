class_name TalentTreeCanvas
extends Control
## 類 PoE 天賦樹節點連線互動畫布（支援點選配置相鄰節點與視覺狀態回饋）。
const TalentCalcRef = preload("res://scripts/core/talent_calc.gd")

signal node_clicked(node_id: String)

var tree_data: Dictionary = {}
var talent_calc: TalentCalcRef
var allocated: Array = []
var player_level: int = 1


func setup(p_tree_data: Dictionary, p_allocated: Array, p_level: int) -> void:
	tree_data = p_tree_data
	talent_calc = TalentCalcRef.new(tree_data)
	allocated = p_allocated
	player_level = p_level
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
	for n_var: Variant in tree_data.get("nodes", []):
		var n: Dictionary = n_var
		var np: Vector2 = _node_pos(n)
		if pos.distance_to(np) <= 42.0:
			node_clicked.emit(str(n.get("id", "")))
			return


func _node_pos(node_def: Dictionary) -> Vector2:
	var p: Array = node_def.get("pos", [0.5, 0.5])
	return Vector2(float(p[0]) * size.x, float(p[1]) * size.y)


func _draw() -> void:
	if tree_data.is_empty():
		return
	var font: Font = get_theme_default_font()
	var start_id: String = str(tree_data.get("starting_node_id", "origin_core"))
	var nodes_by_id: Dictionary = {}
	for n_var: Variant in tree_data.get("nodes", []):
		var n: Dictionary = n_var
		nodes_by_id[str(n.get("id", ""))] = n

	# 1. 畫連線
	var drawn: Dictionary = {}
	for nid: String in nodes_by_id.keys():
		var n: Dictionary = nodes_by_id[nid]
		var a_pos: Vector2 = _node_pos(n)
		for target_var: Variant in n.get("connections", []):
			var tid: String = str(target_var)
			if not nodes_by_id.has(tid):
				continue
			var edge_key: String = "%s|%s" % [min(nid, tid), max(nid, tid)]
			if drawn.has(edge_key):
				continue
			drawn[edge_key] = true
			var b_pos: Vector2 = _node_pos(nodes_by_id[tid])
			var both_active: bool = (nid == start_id or allocated.has(nid)) and (tid == start_id or allocated.has(tid))
			draw_line(a_pos, b_pos, Color(0.95, 0.80, 0.35) if both_active else Color(0.45, 0.48, 0.55), 5.0 if both_active else 3.0, true)

	# 2. 畫節點圓圈與名稱
	for nid: String in nodes_by_id.keys():
		var n: Dictionary = nodes_by_id[nid]
		var pos: Vector2 = _node_pos(n)
		var ntype: String = str(n.get("type", "minor"))
		var radius: float = 34.0 if ntype in ["start", "keystone"] else 26.0
		var is_active: bool = (nid == start_id) or allocated.has(nid)
		var can_pick: bool = talent_calc != null and talent_calc.can_allocate(nid, allocated, player_level)

		var fill := Color(0.24, 0.27, 0.34)
		if is_active:
			fill = Color(0.92, 0.72, 0.25) if ntype != "keystone" else Color(0.95, 0.48, 0.28)
		elif can_pick:
			fill = Color(0.32, 0.58, 0.48)
		draw_circle(pos, radius, fill)
		draw_arc(pos, radius, 0.0, TAU, 32, Color(0.95, 0.95, 0.95, 0.85 if (is_active or can_pick) else 0.35), 3.0, true)

		if font != null:
			var label: String = str(n.get("name_zh", nid))
			draw_string(font, pos + Vector2(-56.0, radius + 20.0), label, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 16, Color(0.95, 0.95, 0.92))
