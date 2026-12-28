class_name TouchScrollContainer
extends ScrollContainer
## 觸控／滑鼠直滑捲動容器：按住內容區（含按鈕上方）直接上下或左右滑動與慣性減速，不需瞄準捲軸橫桿。

const DRAG_THRESHOLD: float = 12.0
const INERTIA_DAMPING: float = 7.5
const MIN_INERTIA_SPEED: float = 12.0

var _tracking: bool = false
var _dragging: bool = false
var _active_touch_index: int = -1
var _down_pos := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _velocity := Vector2.ZERO
var _last_move_time_ms: int = 0
var _buttons_cancelled: bool = false


func _ready() -> void:
	follow_focus = false
	set_process(false)


func _process(delta: float) -> void:
	if _dragging:
		return
	if _velocity.length() < MIN_INERTIA_SPEED:
		_velocity = Vector2.ZERO
		set_process(false)
		return
	var h_ok: bool = _can_scroll_h()
	var v_ok: bool = _can_scroll_v()
	var moved: bool = false
	if h_ok and absf(_velocity.x) >= MIN_INERTIA_SPEED:
		var prev_h: int = scroll_horizontal
		scroll_horizontal = maxi(0, scroll_horizontal - int(round(_velocity.x * delta)))
		if scroll_horizontal != prev_h:
			moved = true
		else:
			_velocity.x = 0.0
	else:
		_velocity.x = 0.0
	if v_ok and absf(_velocity.y) >= MIN_INERTIA_SPEED:
		var prev_v: int = scroll_vertical
		scroll_vertical = maxi(0, scroll_vertical - int(round(_velocity.y * delta)))
		if scroll_vertical != prev_v:
			moved = true
		else:
			_velocity.y = 0.0
	else:
		_velocity.y = 0.0
	var decay: float = exp(-INERTIA_DAMPING * delta)
	_velocity *= decay
	if not moved and _velocity.length() < MIN_INERTIA_SPEED:
		_velocity = Vector2.ZERO
		set_process(false)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			if not _tracking and _point_hits_self(event.position) and not _is_blocked_by_higher_layer(event.position) and not _is_point_in_own_drag_child(self, event.position):
				_begin_track(event.position, event.index)
		elif _tracking and event.index == _active_touch_index:
			var was_drag: bool = _dragging
			_end_track()
			if was_drag:
				get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		if _tracking and event.index == _active_touch_index:
			if _handle_move(event.position):
				get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if not _tracking and _point_hits_self(event.position) and not _is_blocked_by_higher_layer(event.position) and not _is_point_in_own_drag_child(self, event.position):
				_begin_track(event.position, -2)
		elif _tracking and _active_touch_index == -2:
			var was_drag_m: bool = _dragging
			_end_track()
			if was_drag_m:
				get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		if _tracking and _active_touch_index == -2:
			if _handle_move(event.position):
				get_viewport().set_input_as_handled()


func _begin_track(pos: Vector2, pointer_id: int) -> void:
	_tracking = true
	_dragging = false
	_buttons_cancelled = false
	_active_touch_index = pointer_id
	_down_pos = pos
	_last_pos = pos
	_velocity = Vector2.ZERO
	_last_move_time_ms = Time.get_ticks_msec()
	set_process(false)


func _handle_move(pos: Vector2) -> bool:
	var h_ok: bool = _can_scroll_h()
	var v_ok: bool = _can_scroll_v()
	if not h_ok and not v_ok:
		return false

	var total: Vector2 = pos - _down_pos
	if not _dragging:
		var pass_h: bool = h_ok and absf(total.x) >= DRAG_THRESHOLD and (not v_ok or absf(total.x) >= absf(total.y) * 0.85)
		var pass_v: bool = v_ok and absf(total.y) >= DRAG_THRESHOLD and (not h_ok or absf(total.y) >= absf(total.x) * 0.85)
		if not pass_h and not pass_v:
			return false
		_dragging = true
		if not _buttons_cancelled:
			_buttons_cancelled = true
			_cancel_pressed_buttons(self)

	var delta: Vector2 = pos - _last_pos
	_last_pos = pos
	var now_ms: int = Time.get_ticks_msec()
	var dt: float = maxf(0.008, float(now_ms - _last_move_time_ms) / 1000.0)
	_last_move_time_ms = now_ms

	if h_ok:
		scroll_horizontal = maxi(0, scroll_horizontal - int(round(delta.x)))
		_velocity.x = lerpf(_velocity.x, clampf(delta.x / dt, -2600.0, 2600.0), 0.55)
	else:
		_velocity.x = 0.0
	if v_ok:
		scroll_vertical = maxi(0, scroll_vertical - int(round(delta.y)))
		_velocity.y = lerpf(_velocity.y, clampf(delta.y / dt, -2600.0, 2600.0), 0.55)
	else:
		_velocity.y = 0.0
	return true


func _end_track() -> void:
	var had_drag: bool = _dragging
	_tracking = false
	_dragging = false
	_active_touch_index = -1
	_buttons_cancelled = false
	if had_drag and _velocity.length() >= MIN_INERTIA_SPEED:
		set_process(true)
	else:
		_velocity = Vector2.ZERO


func _can_scroll_h() -> bool:
	if horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
		return false
	var hb: HScrollBar = get_h_scroll_bar()
	return hb != null and hb.max_value > hb.page + 1.0


func _can_scroll_v() -> bool:
	if vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
		return false
	var vb: VScrollBar = get_v_scroll_bar()
	return vb != null and vb.max_value > vb.page + 1.0


func _point_hits_self(pos: Vector2) -> bool:
	return get_global_rect().has_point(pos)


func _is_blocked_by_higher_layer(pos: Vector2) -> bool:
	var my_layer_node: CanvasLayer = _find_ancestor_canvas_layer(self)
	var my_layer: int = my_layer_node.layer if my_layer_node != null else 0
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return false
	return _check_children_for_blocker(tree.root, my_layer, pos)


func _find_ancestor_canvas_layer(node: Node) -> CanvasLayer:
	var cur: Node = node.get_parent()
	while cur != null:
		if cur is CanvasLayer:
			return cur as CanvasLayer
		cur = cur.get_parent()
	return null


func _check_children_for_blocker(parent: Node, my_layer: int, pos: Vector2) -> bool:
	for ch: Node in parent.get_children():
		if ch is CanvasLayer:
			var cl := ch as CanvasLayer
			if cl.visible and cl.layer > my_layer and _subtree_blocks_point(cl, pos):
				return true
			if cl.visible and _check_children_for_blocker(cl, my_layer, pos):
				return true
		elif ch is Node and not (ch is SubViewport):
			if ch is Control and not (ch as Control).visible:
				continue
			if _check_children_for_blocker(ch, my_layer, pos):
				return true
	return false


func _subtree_blocks_point(node: Node, pos: Vector2) -> bool:
	for ch: Node in node.get_children():
		if ch is Control:
			var c := ch as Control
			if not c.visible:
				continue
			if c.mouse_filter == Control.MOUSE_FILTER_STOP and c.get_global_rect().has_point(pos):
				return true
			if _subtree_blocks_point(c, pos):
				return true
	return false


func _cancel_pressed_buttons(node: Node) -> void:
	for ch: Node in node.get_children():
		if ch is BaseButton:
			var btn := ch as BaseButton
			if not btn.disabled and btn.get_global_rect().has_point(_down_pos):
				btn.disabled = true
				btn.disabled = false
		if ch.get_child_count() > 0:
			_cancel_pressed_buttons(ch)


func _is_point_in_own_drag_child(node: Node, pos: Vector2) -> bool:
	for ch: Node in node.get_children():
		if ch is Control:
			var ctrl := ch as Control
			if not ctrl.visible:
				continue
			if bool(ctrl.get_meta("handles_own_drag", false)) and ctrl.get_global_rect().has_point(pos):
				return true
			if _is_point_in_own_drag_child(ctrl, pos):
				return true
	return false

