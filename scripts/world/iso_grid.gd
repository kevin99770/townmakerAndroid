class_name IsoGrid
extends RefCounted
## 2.5D 等角視角（2:1 菱形比例）座標換算、幾何繪製與 BFS 尋路工具。

const DEFAULT_TILE_W: float = 128.0
const DEFAULT_TILE_H: float = 64.0


static func cell_to_world(cell: Vector2i, origin: Vector2 = Vector2.ZERO, tile_w: float = DEFAULT_TILE_W, tile_h: float = DEFAULT_TILE_H) -> Vector2:
	return Vector2(
		origin.x + float(cell.x - cell.y) * (tile_w * 0.5),
		origin.y + float(cell.x + cell.y) * (tile_h * 0.5)
	)


static func world_to_cell(world_pos: Vector2, origin: Vector2 = Vector2.ZERO, tile_w: float = DEFAULT_TILE_W, tile_h: float = DEFAULT_TILE_H) -> Vector2i:
	var dx: float = world_pos.x - origin.x
	var dy: float = world_pos.y - origin.y
	var half_w: float = tile_w * 0.5
	var half_h: float = tile_h * 0.5
	var fx: float = (dx / half_w + dy / half_h) * 0.5
	var fy: float = (dy / half_h - dx / half_w) * 0.5
	return Vector2i(int(floor(fx + 0.5)), int(floor(fy + 0.5)))


static func get_diamond_points(center: Vector2, tile_w: float = DEFAULT_TILE_W, tile_h: float = DEFAULT_TILE_H, scale: float = 1.0) -> PackedVector2Array:
	var hw: float = tile_w * 0.5 * scale
	var hh: float = tile_h * 0.5 * scale
	return PackedVector2Array([
		center + Vector2(0.0, -hh),
		center + Vector2(hw, 0.0),
		center + Vector2(0.0, hh),
		center + Vector2(-hw, 0.0)
	])


static func draw_diamond(canvas: CanvasItem, center: Vector2, fill_color: Color, border_color: Color = Color(0, 0, 0, 0.25), tile_w: float = DEFAULT_TILE_W, tile_h: float = DEFAULT_TILE_H, scale: float = 1.0, antialiased: bool = false) -> void:
	var pts: PackedVector2Array = get_diamond_points(center, tile_w, tile_h, scale)
	canvas.draw_colored_polygon(pts, fill_color)
	if border_color.a > 0.0:
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		canvas.draw_polyline(closed, border_color, 1.5, antialiased)


## 在等角菱形上繪製簡易 2.5D 立體方塊佔位物（不需外部貼圖）。
static func draw_iso_box(canvas: CanvasItem, base_center: Vector2, box_w: float, box_h: float, height: float, top_color: Color, left_color: Color, right_color: Color, outline: Color = Color(0.1, 0.08, 0.06, 0.7), antialiased: bool = false) -> void:
	var hw: float = box_w * 0.5
	var hh: float = box_h * 0.5
	var top_offset := Vector2(0.0, -height)

	var left_face := PackedVector2Array([
		base_center + Vector2(-hw, 0.0),
		base_center + Vector2(0.0, hh),
		base_center + Vector2(0.0, hh) + top_offset,
		base_center + Vector2(-hw, 0.0) + top_offset
	])
	var right_face := PackedVector2Array([
		base_center + Vector2(0.0, hh),
		base_center + Vector2(hw, 0.0),
		base_center + Vector2(hw, 0.0) + top_offset,
		base_center + Vector2(0.0, hh) + top_offset
	])
	var top_face := PackedVector2Array([
		base_center + Vector2(0.0, -hh) + top_offset,
		base_center + Vector2(hw, 0.0) + top_offset,
		base_center + Vector2(0.0, hh) + top_offset,
		base_center + Vector2(-hw, 0.0) + top_offset
	])

	canvas.draw_colored_polygon(left_face, left_color)
	canvas.draw_colored_polygon(right_face, right_color)
	canvas.draw_colored_polygon(top_face, top_color)
	if outline.a > 0.0:
		for face: PackedVector2Array in [left_face, right_face, top_face]:
			var closed := PackedVector2Array(face)
			closed.append(face[0])
			canvas.draw_polyline(closed, outline, 1.5, antialiased)


static func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func is_in_bounds(cell: Vector2i, grid_size: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y


## 取得四方向鄰居（符合魔塔格狀移動）。
static func get_neighbors4(cell: Vector2i) -> Array[Vector2i]:
	return [
		cell + Vector2i(1, 0),
		cell + Vector2i(-1, 0),
		cell + Vector2i(0, 1),
		cell + Vector2i(0, -1)
	]


## 簡易 BFS 尋路，回傳不含起點、含終點的步驟陣列；找不到回傳空陣列。
static func find_path(start: Vector2i, goal: Vector2i, grid_size: Vector2i, is_walkable: Callable) -> Array[Vector2i]:
	if start == goal:
		return []
	var queue: Array[Vector2i] = [start]
	var came_from: Dictionary = {start: start}

	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		if current == goal:
			break
		for nxt: Vector2i in get_neighbors4(current):
			if not is_in_bounds(nxt, grid_size):
				continue
			if came_from.has(nxt):
				continue
			if nxt != goal and not bool(is_walkable.call(nxt)):
				continue
			if nxt == goal and not bool(is_walkable.call(nxt)):
				continue
			came_from[nxt] = current
			queue.append(nxt)

	if not came_from.has(goal):
		return []

	var path: Array[Vector2i] = []
	var step: Vector2i = goal
	while step != start:
		path.push_front(step)
		step = came_from[step]
	return path


## 簡易整數 Bresenham 視線檢查（排除起終點）；任一經過格被 is_blocking 判定為 true 即視為遮擋。
static func has_line_of_sight(from: Vector2i, to: Vector2i, is_blocking: Callable) -> bool:
	if from == to:
		return true
	var x0: int = from.x
	var y0: int = from.y
	var x1: int = to.x
	var y1: int = to.y
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	while true:
		var e2: int = 2 * err
		if e2 >= dy:
			if x0 == x1:
				break
			err += dy
			x0 += sx
		if e2 <= dx:
			if y0 == y1:
				break
			err += dx
			y0 += sy
		if x0 == x1 and y0 == y1:
			break
		if bool(is_blocking.call(Vector2i(x0, y0))):
			return false
	return true


## 90° 四向等角視角邏輯座標 → 檢視座標（支援浮點中心與格點座標，rot = 0/1/2/3 分別為 0°/90°/180°/270°）。
static func rotate_grid_vec(cell: Vector2, p_grid_size: Vector2i, rot: int) -> Vector2:
	var r: int = posmod(rot, 4)
	var mx: float = float(p_grid_size.x - 1)
	var my: float = float(p_grid_size.y - 1)
	match r:
		1:
			return Vector2(my - cell.y, cell.x)
		2:
			return Vector2(mx - cell.x, my - cell.y)
		3:
			return Vector2(cell.y, mx - cell.x)
		_:
			return cell


static func rotate_grid_cell(cell: Vector2i, p_grid_size: Vector2i, rot: int) -> Vector2i:
	var v: Vector2 = rotate_grid_vec(Vector2(float(cell.x), float(cell.y)), p_grid_size, rot)
	return Vector2i(int(round(v.x)), int(round(v.y)))


static func unrotate_grid_cell(vcell: Vector2i, p_grid_size: Vector2i, rot: int) -> Vector2i:
	var r: int = posmod(rot, 4)
	var mx: int = p_grid_size.x - 1
	var my: int = p_grid_size.y - 1
	match r:
		1:
			return Vector2i(vcell.y, my - vcell.x)
		2:
			return Vector2i(mx - vcell.x, my - vcell.y)
		3:
			return Vector2i(mx - vcell.y, vcell.x)
		_:
			return vcell


