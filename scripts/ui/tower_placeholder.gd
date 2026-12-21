extends Control
## Milestone 1 固定主塔可玩原型：3 層手工 JSON、2.5D 等角移動、鑰匙開門、寶箱、樓梯與獨立回合戰鬥切換。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const TowerCanvasRef = preload("res://scripts/world/tower_canvas.gd")

var canvas: TowerCanvasRef
var info_label: Label
var status_label: Label
var floor_data: Dictionary = {}


func _ready() -> void:
	_build_ui()
	GameState.state_changed.connect(_refresh)
	SceneRouter.transition_blocked.connect(_on_transition_blocked)
	_load_current_floor()
	if not SceneRouter.last_tower_notice.is_empty():
		status_label.text = SceneRouter.last_tower_notice
		SceneRouter.last_tower_notice = ""


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.14, 0.14, 0.19, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	margin.add_child(root)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 16)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "固定主塔（非戰鬥可隨時免費回家園｜遇怪進入獨立回合戰鬥）"
	title.add_theme_font_size_override("font_size", 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title)

	var hp_btn := Button.new()
	hp_btn.text = "喝生命藥水"
	hp_btn.custom_minimum_size = Vector2(180, 58)
	hp_btn.pressed.connect(func() -> void: _drink_potion("hp_potion_small"))
	top_bar.add_child(hp_btn)

	var home_btn := Button.new()
	home_btn.text = "切換回家園"
	home_btn.custom_minimum_size = Vector2(200, 58)
	home_btn.pressed.connect(func() -> void: SceneRouter.go_to_homeland())
	top_bar.add_child(home_btn)

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 20)
	root.add_child(middle)

	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_child(frame)

	canvas = TowerCanvasRef.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.tile_clicked.connect(_on_tile_clicked)
	frame.add_child(canvas)

	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(390, 0)
	middle.add_child(side)

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 22)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(info_label)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 22)
	status_label.modulate = Color(0.96, 0.84, 0.46)
	status_label.text = "點擊地板移動；點擊鎖門用金鑰匙開啟；點擊怪物進入獨立回合制戰鬥。"
	root.add_child(status_label)


func _load_current_floor() -> void:
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	floor_data = DataDB.get_tower_floor(floor_num)
	if floor_data.is_empty():
		floor_num = 1
		GameState.set_tower_floor(1)
		floor_data = DataDB.get_tower_floor(1)

	var pc_arr: Array = GameState.tower.get("player_cell", [])
	if pc_arr.size() != 2 or _is_wall(Vector2i(int(pc_arr[0]), int(pc_arr[1]))):
		var start_arr: Array = floor_data.get("start_cell", [1, 7])
		GameState.tower["player_cell"] = [int(start_arr[0]), int(start_arr[1])]
	_refresh()


func _is_wall(cell: Vector2i) -> bool:
	for w_var: Variant in floor_data.get("walls", []):
		var w: Array = w_var
		if int(w[0]) == cell.x and int(w[1]) == cell.y:
			return true
	return false


func _get_player_cell() -> Vector2i:
	var arr: Array = GameState.tower.get("player_cell", [1, 7])
	return Vector2i(int(arr[0]), int(arr[1]))


const STEP_DURATION: float = 0.16

var is_moving: bool = false


func _on_tile_clicked(cell: Vector2i) -> void:
	if floor_data.is_empty() or is_moving:
		return
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	var delta: Dictionary = GameState.get_floor_delta(floor_num)
	var player_cell: Vector2i = _get_player_cell()

	# 先檢查相鄰互動：怪物／門
	var enemy_at: Dictionary = _find_enemy_at(cell, delta)
	if not enemy_at.is_empty():
		if IsoGridRef.manhattan(player_cell, cell) == 1:
			_start_combat(floor_num, enemy_at)
			return
		status_label.text = "請先移動到怪物相鄰格再發起戰鬥！"
		return

	var door_at: Dictionary = _find_door_at(cell, delta)
	if not door_at.is_empty():
		if IsoGridRef.manhattan(player_cell, cell) == 1:
			var key_id: String = str(door_at.get("key_id", "key_gold"))
			if GameState.spend_key(key_id, 1):
				GameState.mark_tower_flag(floor_num, "opened_doors", str(door_at.get("id", "")))
				SaveManager.save_game()
				status_label.text = "使用金鑰匙開啟了鎖門！"
			else:
				status_label.text = "金鑰匙不足，無法開門！"
			return
		status_label.text = "請先走到鎖門旁邊。"
		return

	if _is_wall(cell):
		status_label.text = "這是牆壁。"
		return

	var gs: Array = floor_data.get("grid_size", [9, 9])
	var path: Array[Vector2i] = IsoGridRef.find_path(
		player_cell,
		cell,
		Vector2i(int(gs[0]), int(gs[1])),
		func(p: Vector2i) -> bool: return _is_cell_walkable(p, delta)
	)
	if path.is_empty():
		status_label.text = "無法直達該位置（可能被牆壁、門或怪物阻擋）。"
		return

	_walk_path_animated(floor_num, path)


func _is_cell_walkable(p: Vector2i, delta: Dictionary) -> bool:
	if _is_wall(p):
		return false
	if not _find_door_at(p, delta).is_empty():
		return false
	if not _find_enemy_at(p, delta).is_empty():
		return false
	return true


func _walk_path_animated(floor_num: int, path: Array[Vector2i]) -> void:
	is_moving = true
	canvas.input_locked = true
	for step: Vector2i in path:
		var actual_cell: Vector2i = _get_player_cell()
		var start_vec: Vector2 = canvas.visual_player_cell
		# 防呆：若視覺座標與實際座標偏離超過 1.5 格（例如換層未同步），強制先貼齊
		if start_vec.distance_to(Vector2(float(actual_cell.x), float(actual_cell.y))) > 1.5:
			start_vec = Vector2(float(actual_cell.x), float(actual_cell.y))
			canvas.set_visual_player(start_vec, 0.0)
		var end_vec := Vector2(float(step.x), float(step.y))
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw.tween_method(func(t: float) -> void:
			var pos: Vector2 = start_vec.lerp(end_vec, t)
			var hop: float = sin(t * PI) * 16.0
			canvas.set_visual_player(pos, hop)
		, 0.0, 1.0, STEP_DURATION)
		await tw.finished
		if not is_inside_tree():
			return

		# 若中途樓層已切換，立即中止舊路徑
		if int(GameState.tower.get("current_floor", 1)) != floor_num:
			is_moving = false
			canvas.input_locked = false
			return

		GameState.tower["player_cell"] = [step.x, step.y]
		var delta: Dictionary = GameState.get_floor_delta(floor_num)
		canvas.set_state(floor_data, delta, step, true)
		_collect_pickup_at(floor_num, step, delta)
		if _check_stairs(step):
			return
		await get_tree().create_timer(0.03).timeout
		if not is_inside_tree():
			return

	is_moving = false
	canvas.input_locked = false
	SaveManager.save_game()
	_refresh()


func _collect_pickup_at(floor_num: int, cell: Vector2i, delta: Dictionary) -> void:
	var collected: Array = delta.get("collected_pickups", [])
	for p_var: Variant in floor_data.get("pickups", []):
		var p: Dictionary = p_var
		var pid: String = str(p.get("id", ""))
		if collected.has(pid):
			continue
		var pc: Array = p.get("cell", [-1, -1])
		if int(pc[0]) == cell.x and int(pc[1]) == cell.y:
			GameState.mark_tower_flag(floor_num, "collected_pickups", pid)
			var ptype: String = str(p.get("type", ""))
			match ptype:
				"key":
					GameState.add_key(str(p.get("item_id", "key_gold")), int(p.get("amount", 1)))
					status_label.text = "獲得金鑰匙 +%d！" % int(p.get("amount", 1))
				"consumable":
					GameState.add_consumable(str(p.get("item_id", "hp_potion_small")), int(p.get("amount", 1)))
					status_label.text = "獲得道具：%s ×%d" % [str(DataDB.get_item(str(p.get("item_id", ""))).get("name_zh", "")), int(p.get("amount", 1))]
				"material":
					GameState.add_material(str(p.get("item_id", "wood_log")), int(p.get("amount", 1)))
					status_label.text = "獲得材料：%s ×%d" % [str(DataDB.get_item(str(p.get("item_id", ""))).get("name_zh", "")), int(p.get("amount", 1))]
				"chest":
					var rewards: Dictionary = p.get("rewards", {})
					for rid: String in rewards.keys():
						GameState.add_material(rid, int(rewards[rid]))
					status_label.text = "開啟寶箱！獲得：%s" % DataDB.format_materials(rewards)


func _check_stairs(cell: Vector2i) -> bool:
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	var up_var: Variant = floor_data.get("stairs_up", null)
	if up_var != null and int(up_var[0]) == cell.x and int(up_var[1]) == cell.y:
		var next_floor: int = floor_num + 1
		var next_data: Dictionary = DataDB.get_tower_floor(next_floor)
		if not next_data.is_empty():
			var next_start: Array = next_data.get("start_cell", [1, 7])
			is_moving = false
			canvas.input_locked = false
			GameState.set_tower_floor(next_floor, next_start)
			var newly_joined: Array[Dictionary] = GameState.check_and_unlock_residents(next_floor)
			SaveManager.save_game()
			_load_current_floor()
			canvas.set_state(floor_data, GameState.get_floor_delta(next_floor), _get_player_cell(), true)
			var msg: String = "登上主塔 %dF！" % next_floor
			if not newly_joined.is_empty():
				var r_names: PackedStringArray = []
				for rd: Dictionary in newly_joined:
					r_names.append(str(rd.get("name_zh", "")))
				msg += "  🎉 新居民加入家園：%s！" % "、".join(r_names)
			status_label.text = msg
			return true
	var down_var: Variant = floor_data.get("stairs_down", null)
	if down_var != null and int(down_var[0]) == cell.x and int(down_var[1]) == cell.y:
		var prev_floor: int = floor_num - 1
		var prev_data: Dictionary = DataDB.get_tower_floor(prev_floor)
		if prev_floor >= 1 and not prev_data.is_empty():
			var prev_up: Variant = prev_data.get("stairs_up", [1, 1])
			var target_cell: Array = prev_up if typeof(prev_up) == TYPE_ARRAY else [1, 1]
			is_moving = false
			canvas.input_locked = false
			GameState.set_tower_floor(prev_floor, target_cell)
			SaveManager.save_game()
			_load_current_floor()
			canvas.set_state(floor_data, GameState.get_floor_delta(prev_floor), _get_player_cell(), true)
			status_label.text = "回到主塔 %dF。" % prev_floor
			return true
	return false


func _find_enemy_at(cell: Vector2i, delta: Dictionary) -> Dictionary:
	var defeated: Array = delta.get("defeated_enemies", [])
	for e_var: Variant in floor_data.get("enemies", []):
		var e: Dictionary = e_var
		if defeated.has(str(e.get("id", ""))):
			continue
		var ec: Array = e.get("cell", [-1, -1])
		if int(ec[0]) == cell.x and int(ec[1]) == cell.y:
			return e
	return {}


func _find_door_at(cell: Vector2i, delta: Dictionary) -> Dictionary:
	var opened: Array = delta.get("opened_doors", [])
	for d_var: Variant in floor_data.get("doors", []):
		var d: Dictionary = d_var
		if opened.has(str(d.get("id", ""))):
			continue
		var dc: Array = d.get("cell", [-1, -1])
		if int(dc[0]) == cell.x and int(dc[1]) == cell.y:
			return d
	return {}


func _start_combat(floor_num: int, enemy_entry: Dictionary) -> void:
	SceneRouter.enter_tower_combat({
		"floor": floor_num,
		"instance_id": str(enemy_entry.get("id", "")),
		"enemy_id": str(enemy_entry.get("enemy_id", "wood_treant")),
		"name_override": str(enemy_entry.get("name_override", "")),
		"stat_multiplier": enemy_entry.get("stat_multiplier", {})
	})


func _drink_potion(item_id: String) -> void:
	if not GameState.spend_consumable(item_id, 1):
		status_label.text = "生命藥水不足！"
		return
	var eff: Dictionary = DataDB.get_item(item_id).get("effects", {})
	GameState.player["hp"] = min(int(GameState.player.get("max_hp", 120)), int(GameState.player.get("hp", 120)) + int(eff.get("restore_hp", 60)))
	SaveManager.save_game()
	status_label.text = "非戰鬥飲用生命藥水，HP 回復至 %d！" % int(GameState.player["hp"])
	_refresh()


func _refresh() -> void:
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	floor_data = DataDB.get_tower_floor(floor_num)
	var delta: Dictionary = GameState.get_floor_delta(floor_num)
	canvas.walkability_checker = func(p: Vector2i) -> bool: return _is_cell_walkable(p, delta)
	canvas.set_state(floor_data, delta, _get_player_cell(), not is_moving)
	var theme: Dictionary = DataDB.get_theme_for_floor(floor_num)
	info_label.text = (
		"【%s】\n"
		+ "主題：%s（首層 %dF）\n\n"
		+ "【勇者狀態】\n"
		+ "HP：%d / %d\n"
		+ "MP：%d / %d\n"
		+ "EXP：%d\n"
		+ "金鑰匙：%d\n"
		+ "HP藥水：%d｜MP藥水：%d\n\n"
		+ "【規則提醒】\n"
		+ "• 非戰鬥可隨時回家園保留進度\n"
		+ "• 戰鬥中禁止換裝、不可撤退\n"
		+ "• 戰敗退回主題首層（%dF）"
	) % [
		str(floor_data.get("name_zh", "主塔 %dF" % floor_num)),
		str(theme.get("name_zh", "")),
		int(theme.get("start_floor", 1)),
		int(GameState.player.get("hp", 120)), int(GameState.player.get("max_hp", 120)),
		int(GameState.player.get("mp", 50)), int(GameState.player.get("max_mp", 50)),
		int(GameState.player.get("exp", 0)),
		int(GameState.player.get("keys", {}).get("key_gold", 0)),
		int(GameState.player.get("consumables", {}).get("hp_potion_small", 0)),
		int(GameState.player.get("consumables", {}).get("mp_potion_small", 0)),
		int(theme.get("start_floor", 1))
	]


func _on_transition_blocked(reason: String) -> void:
	status_label.text = "操作被阻擋：%s" % reason
