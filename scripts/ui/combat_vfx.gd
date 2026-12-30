class_name CombatVFX
extends Control
## 程序繪製屬性打擊特效層：支援火/水/木/土/物理/治療/護盾與暴擊星芒，免外部貼圖、無頭安全。

var _effects: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 40
	if DisplayServer.get_name() == "headless":
		set_process(false)


func spawn_hit_effect(center: Vector2, element_id: String, is_crit: bool = false, scale_mult: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var base_col := Color(0.95, 0.92, 0.80)
	var accent_col := Color(1.0, 0.86, 0.42)
	match element_id:
		"fire":
			base_col = Color(1.0, 0.42, 0.16)
			accent_col = Color(1.0, 0.90, 0.34)
		"water":
			base_col = Color(0.24, 0.78, 1.0)
			accent_col = Color(0.84, 0.97, 1.0)
		"wood":
			base_col = Color(0.32, 0.88, 0.40)
			accent_col = Color(0.82, 1.0, 0.56)
		"earth":
			base_col = Color(0.86, 0.64, 0.28)
			accent_col = Color(1.0, 0.88, 0.52)
		"heal":
			base_col = Color(0.32, 0.96, 0.58)
			accent_col = Color(0.86, 1.0, 0.88)
		"shield":
			base_col = Color(0.38, 0.84, 1.0)
			accent_col = Color(0.85, 0.97, 1.0)
		"reaction":
			base_col = Color(0.82, 0.42, 1.0)
			accent_col = Color(1.0, 0.88, 0.34)
		"shield_break":
			base_col = Color(0.35, 0.88, 1.0)
			accent_col = Color(1.0, 1.0, 1.0)
		"charge":
			base_col = Color(1.0, 0.24, 0.22)
			accent_col = Color(1.0, 0.72, 0.26)

	var count: int = 18 if is_crit else 12
	var particles: Array[Dictionary] = []
	for i in range(count):
		var ang: float = (TAU * float(i) / float(count)) + rng.randf_range(-0.22, 0.22)
		var spd: float = rng.randf_range(120.0, 290.0) * (1.28 if is_crit else 1.0) * scale_mult
		var vy_bias: float = -120.0 if element_id in ["fire", "heal"] else (60.0 if element_id == "earth" else 0.0)
		particles.append({
			"dir": Vector2(cos(ang), sin(ang)) * spd + Vector2(0.0, vy_bias),
			"size": rng.randf_range(5.0, 12.0) * (1.25 if is_crit else 1.0) * scale_mult,
			"rot": rng.randf() * TAU,
			"rot_spd": rng.randf_range(-8.0, 8.0),
			"col": accent_col if (i % 2 == 0) else base_col
		})

	var dur: float = 0.52 if is_crit else (0.48 if element_id in ["heal", "shield"] else 0.42)
	_effects.append({
		"center": center,
		"element": element_id,
		"is_crit": is_crit,
		"scale": scale_mult,
		"base_col": base_col,
		"accent_col": accent_col,
		"particles": particles,
		"elapsed": 0.0,
		"duration": dur,
		"slash_angle": rng.randf_range(-0.65, -0.35)
	})
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	if _effects.is_empty():
		set_process(false)
		return
	for i in range(_effects.size() - 1, -1, -1):
		var fx: Dictionary = _effects[i]
		fx["elapsed"] = float(fx["elapsed"]) + delta
		if float(fx["elapsed"]) >= float(fx["duration"]):
			_effects.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for fx: Dictionary in _effects:
		var t: float = clampf(float(fx["elapsed"]) / maxf(0.01, float(fx["duration"])), 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
		var alpha: float = clampf(1.0 - pow(t, 1.7), 0.0, 1.0)
		var c: Vector2 = fx["center"]
		var elem: String = str(fx["element"])
		var sc: float = float(fx["scale"])
		var is_crit: bool = bool(fx["is_crit"])
		var base_col: Color = fx["base_col"]
		var accent_col: Color = fx["accent_col"]

		# 1. 核心衝擊光圈／元素波紋
		if elem == "heal":
			var ring_y: float = c.y + 34.0 - ease_out * 96.0 * sc
			draw_arc(Vector2(c.x, ring_y), (44.0 + ease_out * 40.0) * sc, 0.0, TAU, 32, Color(base_col.r, base_col.g, base_col.b, alpha * 0.9), 5.0 * sc)
			draw_circle(Vector2(c.x, c.y - ease_out * 28.0), 42.0 * sc * (1.0 - t * 0.4), Color(accent_col.r, accent_col.g, accent_col.b, alpha * 0.28))
		elif elem == "shield":
			draw_circle(c, (62.0 + ease_out * 36.0) * sc, Color(base_col.r, base_col.g, base_col.b, alpha * 0.22))
			draw_arc(c, (58.0 + ease_out * 42.0) * sc, 0.0, TAU, 6, Color(accent_col.r, accent_col.g, accent_col.b, alpha * 0.95), 5.0 * sc)
		else:
			# 初始白閃核心
			if t < 0.28:
				var f_alpha: float = (1.0 - t / 0.28)
				draw_circle(c, (48.0 if is_crit else 34.0) * sc * (0.8 + t * 1.4), Color(1.0, 1.0, 0.94, f_alpha * 0.72))

			# 擴散衝擊波環
			var ring_r: float = (26.0 + ease_out * (98.0 if is_crit else 72.0)) * sc
			draw_arc(c, ring_r, 0.0, TAU, 28, Color(base_col.r, base_col.g, base_col.b, alpha * 0.92), maxf(2.0, (9.0 - t * 6.0) * sc))
			if elem == "water" or is_crit:
				draw_arc(c, ring_r * 0.68, 0.0, TAU, 24, Color(accent_col.r, accent_col.g, accent_col.b, alpha * 0.85), maxf(1.5, (5.5 - t * 4.0) * sc))

			# 屬性斬擊弧光／十字裂痕
			var slash_len: float = (112.0 if is_crit else 84.0) * sc * (0.55 + ease_out * 0.6)
			var ang: float = float(fx["slash_angle"])
			var dir := Vector2(cos(ang), sin(ang))
			var w_thick: float = maxf(2.0, (14.0 if is_crit else 10.0) * (1.0 - t * 0.85) * sc)
			draw_line(c - dir * slash_len, c + dir * slash_len, Color(base_col.r, base_col.g, base_col.b, alpha), w_thick)
			draw_line(c - dir * slash_len * 0.82, c + dir * slash_len * 0.82, Color(accent_col.r, accent_col.g, accent_col.b, alpha), w_thick * 0.48)
			if is_crit or elem in ["fire", "earth", "wood"]:
				var perp := Vector2(-dir.y, dir.x)
				draw_line(c - perp * slash_len * 0.74, c + perp * slash_len * 0.74, Color(accent_col.r, accent_col.g, accent_col.b, alpha * 0.86), w_thick * 0.65)

			# 暴擊星芒放射
			if is_crit:
				var star_pts := PackedVector2Array()
				for k in range(16):
					var sa: float = TAU * float(k) / 16.0 + t * 0.8
					var sr: float = ((88.0 if (k % 2 == 0) else 28.0) * (0.45 + ease_out * 0.78)) * sc
					star_pts.append(c + Vector2(cos(sa), sin(sa)) * sr)
				draw_colored_polygon(star_pts, Color(1.0, 0.94, 0.45, alpha * 0.44))

		# 2. 飛散元素粒子（火焰火星／冰晶菱形／木葉／土石）
		for p: Dictionary in fx["particles"]:
			var ppos: Vector2 = c + (p["dir"] as Vector2) * (ease_out * 0.65)
			if elem == "earth":
				ppos.y += t * t * 90.0 * sc
			var pcol: Color = p["col"]
			pcol.a = alpha
			var sz: float = float(p["size"]) * (1.0 - t * 0.45)
			if elem in ["water", "earth", "wood"]:
				var r_ang: float = float(p["rot"]) + float(p["rot_spd"]) * t
				var poly := PackedVector2Array([
					ppos + Vector2(cos(r_ang), sin(r_ang)) * sz * 1.3,
					ppos + Vector2(cos(r_ang + 1.57), sin(r_ang + 1.57)) * sz * 0.65,
					ppos + Vector2(cos(r_ang + 3.14), sin(r_ang + 3.14)) * sz * 1.3,
					ppos + Vector2(cos(r_ang + 4.71), sin(r_ang + 4.71)) * sz * 0.65
				])
				draw_colored_polygon(poly, pcol)
			else:
				draw_circle(ppos, sz, pcol)
