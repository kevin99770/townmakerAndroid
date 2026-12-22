class_name CosmeticVFX
extends RefCounted
## 共用純視覺外觀特效繪製器（主塔與隨機秘境共用）：勇者腳底光環與移動星屑拖尾。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")


static func draw_hero_trail(
	canvas: CanvasItem,
	trail_points: Array[Dictionary],
	origin: Vector2,
	tw: float,
	th: float,
	zoom: float,
	trail_def: Dictionary
) -> void:
	var style: String = str(trail_def.get("style", "none"))
	if style == "none" or trail_points.is_empty():
		return
	var base_col := Color(str(trail_def.get("color_hex", "#FFD54F")))
	var sec_col := Color(str(trail_def.get("secondary_hex", "#FFF8E1")))
	var prism_cols: Array[Color] = [
		Color(1.0, 0.56, 0.62), Color(1.0, 0.84, 0.38), Color(0.56, 0.96, 0.66),
		Color(0.42, 0.86, 1.0), Color(0.80, 0.58, 0.98)
	]
	for idx in range(trail_points.size()):
		var pt: Dictionary = trail_points[idx]
		var age: float = float(pt.get("age", 0.0))
		var max_age: float = maxf(0.1, float(pt.get("max_age", 0.55)))
		var life: float = clampf(1.0 - (age / max_age), 0.0, 1.0)
		if life <= 0.02:
			continue
		var vc: Vector2 = pt["cell"]
		var wp := Vector2(
			origin.x + (vc.x - vc.y) * (tw * 0.5),
			origin.y + (vc.x + vc.y) * (th * 0.5)
		)
		var seed_i: int = int(pt.get("seed", idx))
		var col: Color = base_col
		if style == "prism":
			col = prism_cols[(seed_i + idx) % prism_cols.size()]
		elif (seed_i % 2) == 1:
			col = sec_col
		var drift_y: float = -age * 16.0 * zoom
		var ox: float = sin(float(seed_i) * 1.9 + age * 5.0) * 8.0 * zoom
		var r: float = (2.6 + 3.6 * life) * zoom
		canvas.draw_circle(wp + Vector2(ox, drift_y), r * 1.55, Color(col.r, col.g, col.b, life * 0.24))
		canvas.draw_circle(wp + Vector2(ox, drift_y), r * 0.72, Color(col.r, col.g, col.b, life * 0.88))


static func draw_hero_aura(
	canvas: CanvasItem,
	base_pos: Vector2,
	tw: float,
	th: float,
	zoom: float,
	aura_def: Dictionary,
	anim_time: float,
	default_scale: float = 0.48
) -> void:
	var style: String = str(aura_def.get("style", "none"))
	if style == "none":
		IsoGridRef.draw_diamond(canvas, base_pos, Color(0.35, 0.75, 1.0, 0.22), Color(0.72, 0.92, 1.0, 0.62), tw * default_scale, th * default_scale)
		return
	var col := Color(str(aura_def.get("color_hex", "#FFB300")))
	var sec := Color(str(aura_def.get("secondary_hex", "#FFF176")))
	var pulse: float = 0.5 + 0.5 * sin(anim_time * 3.8)
	var outer_s: float = default_scale + 0.22 + 0.08 * pulse
	var inner_s: float = default_scale + 0.04
	IsoGridRef.draw_diamond(canvas, base_pos, Color(col.r, col.g, col.b, 0.20 + 0.12 * pulse), Color(col.r, col.g, col.b, 0.90), tw * outer_s, th * outer_s)
	IsoGridRef.draw_diamond(canvas, base_pos, Color(sec.r, sec.g, sec.b, 0.14), Color(sec.r, sec.g, sec.b, 0.78), tw * inner_s, th * inner_s)

	var orb_count: int = 5 if style == "sakura" else (4 if style == "frost" else 6)
	var speed: float = 1.6 if style == "sakura" else (2.4 if style == "frost" else 2.0)
	var rx: float = tw * (default_scale * 0.66)
	var ry: float = th * (default_scale * 0.66)
	for i in range(orb_count):
		var ang: float = anim_time * speed + (TAU * float(i) / float(orb_count))
		var op := base_pos + Vector2(cos(ang) * rx, sin(ang) * ry - 2.0 * zoom)
		if style == "frost":
			canvas.draw_rect(Rect2(op - Vector2(3.0, 3.0) * zoom, Vector2(6.0, 6.0) * zoom), Color(sec.r, sec.g, sec.b, 0.90))
		elif style == "sakura":
			canvas.draw_circle(op, (4.2 + 1.0 * pulse) * zoom, Color(col.r, col.g, col.b, 0.86))
			canvas.draw_circle(op + Vector2(2.0 * zoom, -1.0 * zoom), 2.4 * zoom, Color(sec.r, sec.g, sec.b, 0.88))
		else:
			canvas.draw_circle(op, (3.4 + 1.2 * pulse) * zoom, Color(sec.r, sec.g, sec.b, 0.92))
			canvas.draw_circle(op, (6.0 + 1.6 * pulse) * zoom, Color(col.r, col.g, col.b, 0.25))
