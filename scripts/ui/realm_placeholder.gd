extends Control
## Milestone 1 隨機秘境可玩原型：11x11 2.5D 等角原格回合戰鬥、逆向掉落與風險撤離結算。
const IsoGridRef = preload("res://scripts/world/iso_grid.gd")
const CombatEngineRef = preload("res://scripts/core/combat_engine.gd")
const DropResolverRef = preload("res://scripts/core/drop_resolver.gd")
const LootGeneratorRef = preload("res://scripts/core/loot_generator.gd")
const RealmGeneratorRef = preload("res://scripts/core/realm_generator.gd")
const RealmCanvasRef = preload("res://scripts/world/realm_canvas.gd")

var canvas: RealmCanvasRef
var info_label: Label
var status_label: Label
var engine: CombatEngineRef
var drop_resolver: DropResolverRef
var hero_unit: Dictionary = {}
var floor_state: Dictionary = {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = int(GameState.realm.get("seed", 1))
	engine = CombatEngineRef.new(
		DataDB.elements_raw,
		DataDB.statuses_by_id,
		DataDB.combat_balance,
		DataDB.skills_by_id,
		DataDB.items_by_id,
		rng
	)
	drop_resolver = DropResolverRef.new(DataDB.realm_rules)

	var is_fresh_floor: bool = false
	if GameState.realm.get("floor_state", {}).is_empty():
		var gen := RealmGeneratorRef.new(DataDB.realm_rules, DataDB.enemies_by_id)
		floor_state = gen.generate_floor(
			int(GameState.realm.get("seed", 1)),
			int(GameState.realm.get("floor_index", 1)),
			GameState.realm.get("env_snapshot", {})
		)
		floor_state["relics_applied"] = false
		GameState.realm["floor_state"] = floor_state
		var sc: Array = floor_state.get("start_cell", [1, 5])
		GameState.realm["player_cell"] = [int(sc[0]), int(sc[1])]
		is_fresh_floor = true
	else:
		floor_state = GameState.realm["floor_state"]

	hero_unit = GameState.build_player_combat_unit()
	var relic_notice := ""
	if not bool(floor_state.get("relics_applied", false)):
		var relic_start: Dictionary = engine.apply_battle_start_relics(hero_unit)
		floor_state["relics_applied"] = true
		floor_state["cached_start_shield"] = int(hero_unit.get("shield", 0))
		GameState.sync_player_after_combat(hero_unit)
		var r_parts: PackedStringArray = []
		if int(relic_start.get("shield_added", 0)) > 0:
			r_parts.append("護盾 +%d" % int(relic_start["shield_added"]))
		if int(relic_start.get("mp_recovered", 0)) > 0:
			r_parts.append("MP +%d" % int(relic_start["mp_recovered"]))
		if not r_parts.is_empty():
			relic_notice = "｜遺物觸發：%s" % "、".join(r_parts)
	elif int(floor_state.get("cached_start_shield", 0)) > 0:
		hero_unit["shield"] = int(floor_state["cached_start_shield"])
	if is_fresh_floor:
		SaveManager.save_game()

	_build_ui()
	if not relic_notice.is_empty():
		status_label.text += relic_notice
	SceneRouter.transition_blocked.connect(_on_transition_blocked)
	_refresh()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.18, 0.13, 0.16, 1.0)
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
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 14)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "隨機秘境（原格回合制｜逆向掉落｜不可中途暫存回家）"
	title.add_theme_font_size_override("font_size", 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title)

	var blocked_home_btn := Button.new()
	blocked_home_btn.text = "嘗試回家園"
	blocked_home_btn.custom_minimum_size = Vector2(160, 56)
	blocked_home_btn.pressed.connect(func() -> void: SceneRouter.go_to_homeland())
	top_bar.add_child(blocked_home_btn)

	var retreat_btn := Button.new()
	retreat_btn.text = "主動撤退 (70%材料+新裝)"
	retreat_btn.custom_minimum_size = Vector2(280, 56)
	retreat_btn.pressed.connect(func() -> void:
		GameState.sync_player_after_combat(hero_unit)
		SceneRouter.exit_realm("retreat")
	)
	top_bar.add_child(retreat_btn)

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 20)
	root.add_child(middle)

	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_child(frame)

	canvas = RealmCanvasRef.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.tile_clicked.connect(_on_tile_clicked)
	frame.add_child(canvas)

	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(400, 0)
	middle.add_child(side)

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 21)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(info_label)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 12)
	root.add_child(action_row)

	for skill_id_var: Variant in GameState.player.get("unlocked_skills", []):
		var skill_id: String = str(skill_id_var)
		var sk: Dictionary = DataDB.get_skill(skill_id)
		var btn := Button.new()
		btn.text = "%s (MP:%d)" % [str(sk.get("name_zh", skill_id)), int(sk.get("mp_cost", 0))]
		btn.custom_minimum_size = Vector2(210, 62)
		btn.pressed.connect(func() -> void: _cast_quick_skill(skill_id))
		action_row.add_child(btn)

	var def_btn := Button.new()
	def_btn.text = "防禦 (+8MP)"
	def_btn.custom_minimum_size = Vector2(160, 62)
	def_btn.pressed.connect(func() -> void: _perform_turn_action({"type": "defend"}, null))
	action_row.add_child(def_btn)

	var hp_btn := Button.new()
	hp_btn.text = "HP藥水(耗1T)"
	hp_btn.custom_minimum_size = Vector2(180, 62)
	hp_btn.pressed.connect(func() -> void: _drink_potion("hp_potion_small"))
	action_row.add_child(hp_btn)

	var mp_btn := Button.new()
	mp_btn.text = "MP藥水(耗1T)"
	mp_btn.custom_minimum_size = Vector2(180, 62)
	mp_btn.pressed.connect(func() -> void: _drink_potion("mp_potion_small"))
	action_row.add_child(mp_btn)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 21)
	status_label.modulate = Color(0.98, 0.80, 0.50)
	status_label.text = "點擊地板移動；點擊相鄰怪物直接攻擊（原格回合）；到達綠色「出口」帶出 100% 戰利品！"
	root.add_child(status_label)


func _get_player_cell() -> Vector2i:
	var arr: Array = GameState.realm.get("player_cell", [1, 5])
	return Vector2i(int(arr[0]), int(arr[1]))


const STEP_DURATION: float = 0.15
const ENEMY_STEP_DURATION: float = 0.13

var is_animating: bool = false


func _on_tile_clicked(cell: Vector2i) -> void:
	if is_animating:
		return
	var player_cell: Vector2i = _get_player_cell()
	var enemy_idx: int = _find_alive_enemy_index(cell)
	if enemy_idx >= 0:
		if IsoGridRef.manhattan(player_cell, cell) == 1:
			_perform_turn_action({"type": "attack"}, floor_state["enemies"][enemy_idx])
		else:
			status_label.text = "請先移動到怪物相鄰格再攻擊！"
		return

	if str(floor_state.get("tiles", {}).get("%d,%d" % [cell.x, cell.y], "wall")) == "wall":
		return

	if IsoGridRef.manhattan(player_cell, cell) == 1:
		_step_player_to(cell)
		return

	var gs: Array = floor_state.get("grid_size", [11, 11])
	var path: Array[Vector2i] = IsoGridRef.find_path(
		player_cell,
		cell,
		Vector2i(int(gs[0]), int(gs[1])),
		func(p: Vector2i) -> bool: return _is_realm_cell_walkable(p)
	)
	if not path.is_empty():
		_step_player_to(path[0])


func _is_realm_cell_walkable(p: Vector2i) -> bool:
	if str(floor_state.get("tiles", {}).get("%d,%d" % [p.x, p.y], "wall")) == "wall":
		return false
	return _find_alive_enemy_index(p) < 0


func _step_player_to(cell: Vector2i) -> void:
	is_animating = true
	var start_vec: Vector2 = canvas.visual_player_cell
	var end_vec := Vector2(float(cell.x), float(cell.y))
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(t: float) -> void:
		canvas.visual_player_cell = start_vec.lerp(end_vec, t)
		canvas.player_hop_height = sin(t * PI) * 14.0
		canvas.queue_redraw()
	, 0.0, 1.0, STEP_DURATION)
	await tw.finished
	if not is_inside_tree():
		return

	GameState.realm["player_cell"] = [cell.x, cell.y]
	canvas.set_state(floor_state, cell, true)

	# 開啟寶箱
	for ch_var: Variant in floor_state.get("chests", []):
		var ch: Dictionary = ch_var
		if bool(ch.get("opened", false)):
			continue
		var chc: Array = ch.get("cell", [-1, -1])
		if int(chc[0]) == cell.x and int(chc[1]) == cell.y:
			ch["opened"] = true
			var mats: Dictionary = ch.get("materials", {})
			for mid: String in mats.keys():
				GameState.add_realm_pending_material(mid, int(mats[mid]))
			status_label.text = "開啟秘境寶箱（暫存臨時背包）：%s" % DataDB.format_materials(mats)

	var exit_arr: Array = floor_state.get("exit_cell", [-1, -1])
	if int(exit_arr[0]) == cell.x and int(exit_arr[1]) == cell.y:
		is_animating = false
		GameState.sync_player_after_combat(hero_unit)
		SceneRouter.exit_realm("clear")
		return

	await get_tree().create_timer(0.05).timeout
	if not is_inside_tree():
		return
	await _advance_enemies_turn_animated()
	is_animating = false
	_refresh()


func _cast_quick_skill(skill_id: String) -> void:
	var sk: Dictionary = DataDB.get_skill(skill_id)
	if str(sk.get("target", "enemy")) == "self":
		_perform_turn_action({"type": "skill", "skill_id": skill_id}, null)
		return
	var adj_idx: int = _find_adjacent_enemy_index(_get_player_cell())
	if adj_idx < 0:
		status_label.text = "周圍 1 格內沒有怪物！"
		return
	_perform_turn_action({"type": "skill", "skill_id": skill_id}, floor_state["enemies"][adj_idx])


func _drink_potion(item_id: String) -> void:
	if not GameState.spend_consumable(item_id, 1):
		status_label.text = "道具不足！"
		return
	_perform_turn_action({"type": "item", "item_id": item_id}, null)


func _perform_turn_action(action: Dictionary, target_enemy: Variant) -> void:
	if is_animating:
		return
	var dummy_target: Dictionary = target_enemy if typeof(target_enemy) == TYPE_DICTIONARY else {"hp": 1, "max_hp": 1, "def": 0, "element": "physical", "statuses": {}}
	var res: Dictionary = engine.execute_action(hero_unit, dummy_target, action, "realm")
	if not bool(res.get("ok", false)):
		status_label.text = "無法執行：%s" % str(res.get("error", ""))
		return

	is_animating = true
	if typeof(target_enemy) == TYPE_DICTIONARY:
		var target_ec: Array = (target_enemy as Dictionary).get("cell", [0, 0])
		var from_px: Vector2 = canvas.cell_to_world_pos(Vector2(float(_get_player_cell().x), float(_get_player_cell().y)))
		var to_px: Vector2 = canvas.cell_to_world_pos(Vector2(float(target_ec[0]), float(target_ec[1])))
		var lunge_dir: Vector2 = (to_px - from_px).normalized() * 18.0
		var lunge_tw := create_tween()
		lunge_tw.tween_method(func(t: float) -> void:
			canvas.player_lunge_offset = lunge_dir * sin(t * PI)
			canvas.queue_redraw()
		, 0.0, 1.0, 0.16)
		await lunge_tw.finished
		if not is_inside_tree():
			return
		canvas.player_lunge_offset = Vector2.ZERO

	var msg := ""
	if typeof(target_enemy) == TYPE_DICTIONARY:
		var e: Dictionary = target_enemy
		var dmg_amt: int = int(res.get("damage", {}).get("final_damage", 0))
		msg = "對[%s]%s 造成 %d 傷害！" % [DataDB.get_element_display_name(str(e.get("empowered_element", "physical"))), str(e.get("name_zh", "")), dmg_amt]
		if int(e.get("hp", 0)) <= 0:
			e["alive"] = false
			var e_def: Dictionary = DataDB.get_enemy(str(e.get("enemy_id", "")))
			var emp_elem: String = str(e.get("empowered_element", e.get("element", "wood")))
			var drops: Dictionary = drop_resolver.resolve_realm_enemy_drops(e_def, emp_elem, rng)
			for mid: String in drops.keys():
				GameState.add_realm_pending_material(mid, int(drops[mid]))
			var loot_note := ""
			if rng.randf() < 0.35:
				var loot_gen := LootGeneratorRef.new(DataDB.affixes_data)
				var rolled_eq: Dictionary = loot_gen.generate_equipment("", float(floor_state.get("rarity_bonus", 0.0)), rng)
				GameState.add_realm_pending_equipment(rolled_eq)
				loot_note = "＋[%s]%s" % [str(rolled_eq.get("rarity", "")), str(rolled_eq.get("name_zh", ""))]
			msg += " 擊殺！逆向掉落 %s %s" % [DataDB.format_materials(drops), loot_note]
	elif res.has("shield_added"):
		msg = "獲得護盾 +%d！" % int(res["shield_added"])
	elif str(action.get("type", "")) == "item":
		msg = "使用道具（耗1回合）HP +%d / MP +%d" % [int(res.get("restored_hp", 0)), int(res.get("restored_mp", 0))]
	else:
		msg = "進入防禦架勢（MP +%d）" % int(res.get("mp_recovered", 0))

	status_label.text = msg
	await get_tree().create_timer(0.05).timeout
	if not is_inside_tree():
		return
	await _advance_enemies_turn_animated()
	is_animating = false
	_refresh()


func _advance_enemies_turn_animated() -> void:
	var player_cell: Vector2i = _get_player_cell()
	var gs: Array = floor_state.get("grid_size", [11, 11])
	var grid_size := Vector2i(int(gs[0]), int(gs[1]))
	var move_anims: Array[Dictionary] = []

	for e_var: Variant in floor_state.get("enemies", []):
		var e: Dictionary = e_var
		if not bool(e.get("alive", true)):
			continue
		var ec_arr: Array = e.get("cell", [0, 0])
		var e_cell := Vector2i(int(ec_arr[0]), int(ec_arr[1]))
		var dist: int = IsoGridRef.manhattan(e_cell, player_cell)
		if dist == 1:
			var eres: Dictionary = engine.execute_action(e, hero_unit, {"type": "attack"}, "realm")
			if int(hero_unit.get("hp", 0)) <= 0:
				is_animating = false
				SceneRouter.exit_realm("death")
				return
			if not bool(eres.get("skipped_by_freeze", false)):
				var dmg_taken: int = int(eres.get("hit", {}).get("hp_damage", 0))
				status_label.text += " ｜受反擊 -%d HP" % dmg_taken
		elif dist <= 4:
			for n: Vector2i in IsoGridRef.get_neighbors4(e_cell):
				if not IsoGridRef.is_in_bounds(n, grid_size):
					continue
				if str(floor_state.get("tiles", {}).get("%d,%d" % [n.x, n.y], "wall")) == "wall":
					continue
				if n == player_cell or _find_alive_enemy_index(n) >= 0:
					continue
				if IsoGridRef.manhattan(n, player_cell) < dist:
					move_anims.append({
						"id": str(e.get("instance_id", "")),
						"from": Vector2(float(e_cell.x), float(e_cell.y)),
						"to": Vector2(float(n.x), float(n.y))
					})
					e["cell"] = [n.x, n.y]
					break

	if not move_anims.is_empty():
		var e_tw := create_tween()
		e_tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		e_tw.tween_method(func(t: float) -> void:
			canvas.enemy_hop_height = sin(t * PI) * 10.0
			for m: Dictionary in move_anims:
				canvas.enemy_visual_cells[str(m["id"])] = (m["from"] as Vector2).lerp(m["to"] as Vector2, t)
			canvas.queue_redraw()
		, 0.0, 1.0, ENEMY_STEP_DURATION)
		await e_tw.finished
		if not is_inside_tree():
			return
		canvas.enemy_hop_height = 0.0
		canvas.sync_enemy_visuals()

	floor_state["cached_start_shield"] = int(hero_unit.get("shield", 0))
	GameState.sync_player_after_combat(hero_unit)
	SaveManager.save_game()


func _find_alive_enemy_index(cell: Vector2i) -> int:
	var enemies: Array = floor_state.get("enemies", [])
	for i in range(enemies.size()):
		var e: Dictionary = enemies[i]
		if not bool(e.get("alive", true)):
			continue
		var ec: Array = e.get("cell", [-1, -1])
		if int(ec[0]) == cell.x and int(ec[1]) == cell.y:
			return i
	return -1


func _find_adjacent_enemy_index(cell: Vector2i) -> int:
	for n: Vector2i in IsoGridRef.get_neighbors4(cell):
		var idx: int = _find_alive_enemy_index(n)
		if idx >= 0:
			return idx
	return -1


func _refresh() -> void:
	canvas.walkability_checker = func(p: Vector2i) -> bool: return _is_realm_cell_walkable(p)
	canvas.set_state(floor_state, _get_player_cell(), not is_animating)
	var pending: Dictionary = GameState.realm.get("pending_loot", {"materials": {}, "equipment": []})
	var snap: Dictionary = GameState.realm.get("env_snapshot", {})
	var alive_count: int = 0
	for e_var: Variant in floor_state.get("enemies", []):
		if bool((e_var as Dictionary).get("alive", true)):
			alive_count += 1
	info_label.text = (
		"【秘境狀態】\n"
		+ "Seed：%d\n"
		+ "剩餘怪物：%d\n\n"
		+ "【鎖定環境快照（強化怪物）】\n"
		+ "木：%d｜水：%d｜火：%d｜土：%d\n"
		+ "稀有度加成：+%.0f%%\n\n"
		+ "【勇者狀態】\n"
		+ "HP：%d / %d ｜ 護盾：%d\n"
		+ "MP：%d / %d\n"
		+ "藥水：HP×%d / MP×%d\n\n"
		+ "【臨時背包（待結算）】\n"
		+ "材料：%s\n"
		+ "新裝備數：%d 件\n\n"
		+ "• 出口：100%% 材料＋新裝\n"
		+ "• 撤退：70%% 材料＋新裝\n"
		+ "• 死亡：20%% 材料、失新裝"
	) % [
		int(GameState.realm.get("seed", 0)),
		alive_count,
		int(snap.get("wood", 0)), int(snap.get("water", 0)),
		int(snap.get("fire", 0)), int(snap.get("earth", 0)),
		float(floor_state.get("rarity_bonus", 0.0)) * 100.0,
		int(hero_unit.get("hp", 0)), int(hero_unit.get("max_hp", 120)), int(hero_unit.get("shield", 0)),
		int(hero_unit.get("mp", 0)), int(hero_unit.get("max_mp", 50)),
		int(GameState.player.get("consumables", {}).get("hp_potion_small", 0)),
		int(GameState.player.get("consumables", {}).get("mp_potion_small", 0)),
		DataDB.format_materials(pending.get("materials", {})),
		(pending.get("equipment", []) as Array).size()
	]


func _on_transition_blocked(reason: String) -> void:
	status_label.text = "操作被阻擋：%s" % reason
