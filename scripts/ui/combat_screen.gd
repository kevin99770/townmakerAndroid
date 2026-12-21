extends Control
## 固定主塔專用：獨立回合制戰鬥畫面（共用 CombatEngine，強制無撤退、禁換裝、用道具耗 1 回合）。
const CombatEngineRef = preload("res://scripts/core/combat_engine.gd")
const DropResolverRef = preload("res://scripts/core/drop_resolver.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")

var engine: CombatEngineRef
var drop_resolver: DropResolverRef
var hero_unit: Dictionary = {}
var enemy_unit: Dictionary = {}
var combat_ctx: Dictionary = {}
var turn_count: int = 1
var battle_over: bool = false

var header_label: Label
var hero_panel_label: Label
var enemy_panel_label: Label
var log_label: RichTextLabel
var skill_buttons: Dictionary = {}
var potion_hp_btn: Button
var potion_mp_btn: Button
var basic_btn: Button
var defend_btn: Button


func _ready() -> void:
	engine = CombatEngineRef.new(
		DataDB.elements_raw,
		DataDB.statuses_by_id,
		DataDB.combat_balance,
		DataDB.skills_by_id,
		DataDB.items_by_id
	)
	drop_resolver = DropResolverRef.new(DataDB.realm_rules)
	combat_ctx = GameState.pending_combat.duplicate(true)
	hero_unit = GameState.build_player_combat_unit()
	enemy_unit = _build_enemy_unit(combat_ctx)
	_build_ui()
	_append_log("遭遇【%s】（%s屬性）！主塔戰鬥無法撤退，且戰鬥中禁止切換裝備。" % [
		str(enemy_unit.get("name_zh", "怪物")),
		DataDB.get_element_display_name(str(enemy_unit.get("element", "physical")))
	])
	var relic_start: Dictionary = engine.apply_battle_start_relics(hero_unit)
	if int(relic_start.get("shield_added", 0)) > 0 or int(relic_start.get("mp_recovered", 0)) > 0:
		var r_parts: PackedStringArray = []
		if int(relic_start.get("shield_added", 0)) > 0:
			r_parts.append("護盾 +%d" % int(relic_start["shield_added"]))
		if int(relic_start.get("mp_recovered", 0)) > 0:
			r_parts.append("MP +%d" % int(relic_start["mp_recovered"]))
		_append_log("遺物開戰觸發：%s" % "、".join(r_parts))
	_refresh_ui()


func _build_enemy_unit(ctx: Dictionary) -> Dictionary:
	var eid: String = str(ctx.get("enemy_id", "wood_treant"))
	var def: Dictionary = DataDB.get_enemy(eid)
	if def.is_empty():
		def = DataDB.get_enemy("wood_treant")
	var base_stats: Dictionary = def.get("stats", {})
	var mults: Dictionary = ctx.get("stat_multiplier", {})
	var max_hp: int = int(round(float(base_stats.get("max_hp", 60)) * float(mults.get("max_hp", 1.0))))
	var atk: int = int(round(float(base_stats.get("atk", 12)) * float(mults.get("atk", 1.0))))
	var def_val: int = int(round(float(base_stats.get("def", 4)) * float(mults.get("def", 1.0))))
	var name_zh: String = str(ctx.get("name_override", def.get("name_zh", "怪物")))
	return {
		"enemy_id": eid,
		"name_zh": name_zh,
		"element": str(def.get("element", "physical")),
		"hp": max_hp,
		"max_hp": max_hp,
		"atk": atk,
		"def": def_val,
		"speed": int(base_stats.get("speed", 10)),
		"resistances": (def.get("resistances", {}) as Dictionary).duplicate(true),
		"on_hit_status": def.get("on_hit_status", null),
		"statuses": {},
		"cooldowns": {},
		"shield": 0,
		"is_guarding": false,
		"_def": def
	}


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.11, 0.16, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 60)
	margin.add_theme_constant_override("margin_right", 60)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 24)
	margin.add_child(root)

	header_label = Label.new()
	header_label.add_theme_font_size_override("font_size", 36)
	header_label.modulate = Color(0.96, 0.84, 0.48)
	root.add_child(header_label)

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 32)
	root.add_child(middle)

	var hero_card := PanelContainer.new()
	hero_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(hero_card)
	var hero_vbox := VBoxContainer.new()
	hero_vbox.add_theme_constant_override("separation", 12)
	hero_card.add_child(hero_vbox)
	var hero_tex: Texture2D = SpriteLibraryRef.get_hero()
	if hero_tex != null:
		var hero_img := TextureRect.new()
		hero_img.texture = hero_tex
		hero_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hero_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hero_img.custom_minimum_size = Vector2(0, 260)
		hero_img.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hero_vbox.add_child(hero_img)
	hero_panel_label = Label.new()
	hero_panel_label.add_theme_font_size_override("font_size", 24)
	hero_panel_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero_vbox.add_child(hero_panel_label)

	var enemy_card := PanelContainer.new()
	enemy_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(enemy_card)
	var enemy_vbox := VBoxContainer.new()
	enemy_vbox.add_theme_constant_override("separation", 12)
	enemy_card.add_child(enemy_vbox)
	var e_def: Dictionary = enemy_unit.get("_def", {})
	var e_tex: Texture2D = SpriteLibraryRef.get_enemy(str(e_def.get("sprite_hint", "")))
	if e_tex != null:
		var enemy_img := TextureRect.new()
		enemy_img.texture = e_tex
		enemy_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		enemy_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		enemy_img.custom_minimum_size = Vector2(0, 260)
		enemy_img.size_flags_vertical = Control.SIZE_EXPAND_FILL
		enemy_vbox.add_child(enemy_img)
	enemy_panel_label = Label.new()
	enemy_panel_label.add_theme_font_size_override("font_size", 24)
	enemy_panel_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	enemy_vbox.add_child(enemy_panel_label)

	var log_card := PanelContainer.new()
	log_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_card.custom_minimum_size = Vector2(540, 0)
	middle.add_child(log_card)
	log_label = RichTextLabel.new()
	log_label.scroll_following = true
	log_label.add_theme_font_size_override("normal_font_size", 22)
	log_card.add_child(log_label)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 16)
	root.add_child(action_row)

	basic_btn = Button.new()
	basic_btn.text = "普通攻擊 (+4MP)"
	basic_btn.custom_minimum_size = Vector2(210, 82)
	basic_btn.pressed.connect(func() -> void: _player_act({"type": "attack"}))
	action_row.add_child(basic_btn)

	for skill_id_var: Variant in GameState.player.get("unlocked_skills", []):
		var skill_id: String = str(skill_id_var)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(210, 82)
		btn.pressed.connect(func() -> void: _player_act({"type": "skill", "skill_id": skill_id}))
		action_row.add_child(btn)
		skill_buttons[skill_id] = btn

	defend_btn = Button.new()
	defend_btn.text = "防禦 (+8MP)"
	defend_btn.custom_minimum_size = Vector2(180, 82)
	defend_btn.pressed.connect(func() -> void: _player_act({"type": "defend"}))
	action_row.add_child(defend_btn)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 16)
	root.add_child(sub_row)

	potion_hp_btn = Button.new()
	potion_hp_btn.custom_minimum_size = Vector2(240, 68)
	potion_hp_btn.icon = SpriteLibraryRef.get_icon("hp")
	potion_hp_btn.expand_icon = true
	potion_hp_btn.pressed.connect(func() -> void: _use_potion("hp_potion_small"))
	sub_row.add_child(potion_hp_btn)

	potion_mp_btn = Button.new()
	potion_mp_btn.custom_minimum_size = Vector2(240, 68)
	potion_mp_btn.icon = SpriteLibraryRef.get_icon("mp")
	potion_mp_btn.expand_icon = true
	potion_mp_btn.pressed.connect(func() -> void: _use_potion("mp_potion_small"))
	sub_row.add_child(potion_mp_btn)

	var storage_btn := Button.new()
	storage_btn.text = "儲物空間（查看道具／裝備）"
	storage_btn.custom_minimum_size = Vector2(280, 68)
	storage_btn.pressed.connect(_open_storage_modal)
	sub_row.add_child(storage_btn)

	var disabled_swap := Button.new()
	disabled_swap.text = "切換裝備（戰鬥中禁用）"
	disabled_swap.disabled = true
	disabled_swap.custom_minimum_size = Vector2(250, 68)
	sub_row.add_child(disabled_swap)

	var disabled_retreat := Button.new()
	disabled_retreat.text = "撤退／回家（主塔禁用）"
	disabled_retreat.disabled = true
	disabled_retreat.custom_minimum_size = Vector2(250, 68)
	sub_row.add_child(disabled_retreat)


func _open_storage_modal() -> void:
	var old_modal: Node = get_node_or_null("CombatStorageModal")
	if old_modal != null:
		old_modal.queue_free()

	var layer := CanvasLayer.new()
	layer.name = "CombatStorageModal"
	layer.layer = 20
	add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.04, 0.04, 0.07, 0.78)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 180)
	margin.add_theme_constant_override("margin_right", 180)
	margin.add_theme_constant_override("margin_top", 90)
	margin.add_theme_constant_override("margin_bottom", 90)
	layer.add_child(margin)

	var frame := PanelContainer.new()
	margin.add_child(frame)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 28)
	pad.add_theme_constant_override("margin_right", 28)
	pad.add_theme_constant_override("margin_top", 22)
	pad.add_theme_constant_override("margin_bottom", 22)
	frame.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	pad.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title := Label.new()
	title.text = "人物儲物空間（戰鬥中禁換裝｜使用藥水耗 1 回合）"
	title.add_theme_font_size_override("font_size", 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "關閉"
	close_btn.custom_minimum_size = Vector2(120, 48)
	close_btn.pressed.connect(func() -> void: layer.queue_free())
	hdr.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	# 1. 藥水與消耗品（可直接點用，耗 1 回合）
	var p_hdr := Label.new()
	p_hdr.text = "【藥水與消耗品】"
	p_hdr.add_theme_font_size_override("font_size", 24)
	body.add_child(p_hdr)
	var cons: Dictionary = GameState.player.get("consumables", {})
	for cid: String in ["hp_potion_small", "mp_potion_small"]:
		var cnt: int = int(cons.get(cid, 0))
		var idef: Dictionary = DataDB.get_item(cid)
		var crow := HBoxContainer.new()
		body.add_child(crow)
		var clbl := Label.new()
		clbl.text = "%s ×%d" % [str(idef.get("name_zh", cid)), cnt]
		clbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clbl.add_theme_font_size_override("font_size", 21)
		crow.add_child(clbl)
		var use_btn := Button.new()
		use_btn.text = "使用（耗1回合）"
		use_btn.custom_minimum_size = Vector2(200, 46)
		use_btn.disabled = battle_over or cnt <= 0
		use_btn.pressed.connect(func() -> void:
			layer.queue_free()
			_use_potion(cid)
		)
		crow.add_child(use_btn)

	# 2. 目前穿戴裝備
	var eq_hdr := Label.new()
	eq_hdr.text = "\n【目前穿戴裝備（戰鬥中鎖定）】"
	eq_hdr.add_theme_font_size_override("font_size", 24)
	body.add_child(eq_hdr)
	var equip: Dictionary = GameState.player.get("equipment", {})
	var slot_labels := {"weapon": "武器", "armor": "防具", "accessory_1": "飾品1", "accessory_2": "飾品2"}
	for sk: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
		var ev: Variant = equip.get(sk, null)
		var elbl := Label.new()
		elbl.add_theme_font_size_override("font_size", 20)
		if typeof(ev) == TYPE_DICTIONARY:
			var ed: Dictionary = ev
			elbl.text = "• %s：[%s] %s（詞綴 %d／符文 %d）" % [
				slot_labels[sk], str(ed.get("rarity", "common")), str(ed.get("name_zh", "")),
				(ed.get("affixes", []) as Array).size(), (ed.get("socketed_runes", []) as Array).size()
			]
		else:
			elbl.text = "• %s：（空）" % slot_labels[sk]
		body.add_child(elbl)

	# 3. 背包已收集裝備
	var inv: Array = GameState.player.get("inventory_equipment", [])
	var inv_hdr := Label.new()
	inv_hdr.text = "\n【背包收集裝備（共 %d 件｜戰鬥中不可更換）】" % inv.size()
	inv_hdr.add_theme_font_size_override("font_size", 24)
	body.add_child(inv_hdr)
	if inv.is_empty():
		var empty_l := Label.new()
		empty_l.text = "目前背包尚未存放額外裝備。"
		empty_l.add_theme_font_size_override("font_size", 20)
		body.add_child(empty_l)
	else:
		for eq_var: Variant in inv:
			var eq: Dictionary = eq_var
			var ql := Label.new()
			ql.add_theme_font_size_override("font_size", 20)
			ql.text = "• [%s] %s（詞綴 %d｜符文 %d）" % [
				str(eq.get("rarity", "common")), str(eq.get("name_zh", "")),
				(eq.get("affixes", []) as Array).size(), (eq.get("socketed_runes", []) as Array).size()
			]
			body.add_child(ql)

	# 4. 鑰匙、符文與材料
	var mat_hdr := Label.new()
	mat_hdr.text = "\n【鑰匙・符文・材料】"
	mat_hdr.add_theme_font_size_override("font_size", 24)
	body.add_child(mat_hdr)
	var key_cnt: int = int(GameState.player.get("keys", {}).get("key_gold", 0))
	var mat_lbl := Label.new()
	mat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mat_lbl.add_theme_font_size_override("font_size", 20)
	mat_lbl.text = "金鑰匙 ×%d\n材料：%s\n符文總數：%d" % [
		key_cnt,
		DataDB.format_materials(GameState.player.get("materials", {})),
		_count_total_runes()
	]
	body.add_child(mat_lbl)


func _count_total_runes() -> int:
	var total: int = 0
	var rd: Dictionary = GameState.player.get("runes", {})
	for k: Variant in rd.keys():
		total += int(rd[k])
	return total


func _use_potion(item_id: String) -> void:
	if battle_over:
		return
	if not GameState.spend_consumable(item_id, 1):
		_append_log("道具不足！")
		return
	_player_act({"type": "item", "item_id": item_id})


func _player_act(action: Dictionary) -> void:
	if battle_over:
		return
	var res: Dictionary = engine.execute_action(hero_unit, enemy_unit, action, "tower")
	if not bool(res.get("ok", false)):
		_append_log("無法執行：%s" % str(res.get("error", "")))
		return

	_log_action_result("勇者", action, res)

	if int(enemy_unit.get("hp", 0)) <= 0:
		_handle_victory()
		return
	if int(hero_unit.get("hp", 0)) <= 0:
		_handle_defeat()
		return

	# 敵人回合
	var e_res: Dictionary = engine.execute_action(enemy_unit, hero_unit, {"type": "attack"}, "tower")
	_log_action_result(str(enemy_unit.get("name_zh", "敵人")), {"type": "attack"}, e_res)

	if int(enemy_unit.get("hp", 0)) <= 0:
		_handle_victory()
		return
	if int(hero_unit.get("hp", 0)) <= 0:
		_handle_defeat()
		return

	turn_count += 1
	GameState.sync_player_after_combat(hero_unit)
	_refresh_ui()


func _handle_victory() -> void:
	battle_over = true
	GameState.sync_player_after_combat(hero_unit)
	var floor_num: int = int(combat_ctx.get("floor", GameState.tower.get("current_floor", 1)))
	var inst_id: String = str(combat_ctx.get("instance_id", ""))
	if not inst_id.is_empty():
		GameState.mark_tower_flag(floor_num, "defeated_enemies", inst_id)

	var enemy_def: Dictionary = enemy_unit.get("_def", {})
	var base_drops: Dictionary = {}
	for drop_var: Variant in enemy_def.get("neutral_drops", []):
		var d: Dictionary = drop_var
		var amt: int = int(d.get("min", 1))
		var iid: String = str(d.get("item_id", ""))
		if not iid.is_empty():
			GameState.add_material(iid, amt)
			base_drops[iid] = amt

	# 主塔給予對應元素 1 個保底碎片，避免初期卡關
	var elem_map: Dictionary = DataDB.realm_rules.get("reverse_drop", {}).get("element_material_map", {})
	var elem_mat: String = str(elem_map.get(str(enemy_unit.get("element", "")), ""))
	if not elem_mat.is_empty():
		GameState.add_material(elem_mat, 1)
		base_drops[elem_mat] = 1

	var exp_gain: int = int(enemy_def.get("base_exp", 15))
	GameState.player["exp"] = int(GameState.player.get("exp", 0)) + exp_gain

	var bonus_notes: PackedStringArray = []
	var boss_relic_id: String = str(enemy_def.get("boss_relic_id", ""))
	if not boss_relic_id.is_empty():
		if GameState.unlock_relic(boss_relic_id):
			var r_def: Dictionary = DataDB.get_relic(boss_relic_id)
			bonus_notes.append("遺物【%s】" % str(r_def.get("name_zh", boss_relic_id)))
	var boss_rune_id: String = str(enemy_def.get("boss_rune_id", ""))
	if not boss_rune_id.is_empty():
		GameState.add_rune(boss_rune_id, 1)
		var rn_def: Dictionary = DataDB.get_rune(boss_rune_id)
		bonus_notes.append("符文【%s】×1" % str(rn_def.get("name_zh", boss_rune_id)))
	if str(enemy_def.get("id", "")) == "boss_cavern_monarch":
		var joined_20: Array[Dictionary] = GameState.check_and_unlock_residents(floor_num)
		for rd: Dictionary in joined_20:
			bonus_notes.append("新居民【%s】" % str(rd.get("name_zh", "")))
		bonus_notes.append("★ 恭喜通關固定主塔 20F！")
	elif bool(enemy_def.get("is_boss", false)):
		var joined_b: Array[Dictionary] = GameState.check_and_unlock_residents(floor_num)
		for rd: Dictionary in joined_b:
			bonus_notes.append("新居民【%s】" % str(rd.get("name_zh", "")))

	var extra_text: String = ("｜" + "、".join(bonus_notes)) if not bonus_notes.is_empty() else ""
	_refresh_ui()
	SceneRouter.finish_tower_combat(true, "擊敗【%s】！獲得 EXP +%d、戰利品 %s%s" % [str(enemy_unit.get("name_zh", "")), exp_gain, DataDB.format_materials(base_drops), extra_text])


func _handle_defeat() -> void:
	battle_over = true
	SceneRouter.finish_tower_combat(false)


func _log_action_result(actor_name: String, action: Dictionary, res: Dictionary) -> void:
	if bool(res.get("skipped_by_freeze", false)):
		_append_log("%s 處於【冰凍】跳過本回合！" % actor_name)
		return
	var atype: String = str(action.get("type", ""))
	match atype:
		"attack":
			var dmg_info: Dictionary = res.get("damage", {})
			var hit_info: Dictionary = res.get("hit", {})
			_append_log("%s 普攻造成 %d 傷（護盾吸收 %d）" % [actor_name, int(dmg_info.get("final_damage", 0)), int(hit_info.get("absorbed", 0))])
		"skill":
			var sk: Dictionary = DataDB.get_skill(str(action.get("skill_id", "")))
			if res.has("shield_added"):
				_append_log("%s 施放【%s】，獲得護盾 +%d" % [actor_name, str(sk.get("name_zh", "")), int(res["shield_added"])])
			else:
				var sd: Dictionary = res.get("damage", {})
				_append_log("%s 施放【%s】造成 %d 傷（克制 ×%.2f）" % [actor_name, str(sk.get("name_zh", "")), int(sd.get("final_damage", 0)), float(sd.get("matchup_multiplier", 1.0))])
		"defend":
			_append_log("%s 進入防禦架勢（本回合減傷、MP +%d）" % [actor_name, int(res.get("mp_recovered", 0))])
		"item":
			_append_log("%s 使用道具（消耗 1 回合）HP +%d / MP +%d" % [actor_name, int(res.get("restored_hp", 0)), int(res.get("restored_mp", 0))])

	if res.has("status_applied"):
		var st_res: Dictionary = res["status_applied"]
		var st_def: Dictionary = DataDB.get_status(str(st_res.get("status_id", "")))
		_append_log("  → 附加狀態：【%s】" % str(st_def.get("name_zh", st_res.get("status_id", ""))))
	var end_tick: Dictionary = res.get("end_tick", {})
	if int(end_tick.get("total_dot_damage", 0)) > 0:
		_append_log("  → %s 受到異常持續傷害 %d" % [actor_name, int(end_tick["total_dot_damage"])])


func _append_log(line: String) -> void:
	log_label.append_text(line + "\n")


func _format_statuses(unit: Dictionary) -> String:
	var st_dict: Dictionary = unit.get("statuses", {})
	if st_dict.is_empty():
		return "無"
	var parts: PackedStringArray = []
	for sid: String in st_dict.keys():
		var info: Dictionary = st_dict[sid]
		var def: Dictionary = DataDB.get_status(sid)
		parts.append("%s×%d(%dT)" % [str(def.get("name_zh", sid)), int(info.get("stacks", 1)), int(info.get("duration", 1))])
	return ", ".join(parts)


func _refresh_ui() -> void:
	var floor_num: int = int(combat_ctx.get("floor", GameState.tower.get("current_floor", 1)))
	header_label.text = "固定主塔 %dF — 獨立回合制戰鬥（第 %d 回合｜無撤退・禁換裝）" % [floor_num, turn_count]
	hero_panel_label.text = "\n  【勇者】\n  HP：%d / %d\n  MP：%d / %d\n  護盾：%d\n  攻：%d ｜ 防：%d ｜ 速：%d\n  狀態：%s\n" % [
		int(hero_unit["hp"]), int(hero_unit["max_hp"]),
		int(hero_unit["mp"]), int(hero_unit["max_mp"]),
		int(hero_unit.get("shield", 0)),
		int(hero_unit["atk"]), int(hero_unit["def"]), int(hero_unit["speed"]),
		_format_statuses(hero_unit)
	]
	var elem_id: String = str(enemy_unit.get("element", "physical"))
	var elem_def: Dictionary = DataDB.get_element(elem_id)
	var weak_list: Array = elem_def.get("weak_to", [])
	var weak_names: PackedStringArray = []
	for w: Variant in weak_list:
		weak_names.append(DataDB.get_element_display_name(str(w)))
	enemy_panel_label.text = "\n  【%s】\n  屬性：%s（弱點：%s）\n  HP：%d / %d\n  護盾：%d\n  攻：%d ｜ 防：%d ｜ 速：%d\n  狀態：%s\n" % [
		str(enemy_unit.get("name_zh", "怪物")),
		DataDB.get_element_display_name(elem_id),
		"/".join(weak_names) if not weak_names.is_empty() else "無",
		int(enemy_unit["hp"]), int(enemy_unit["max_hp"]),
		int(enemy_unit.get("shield", 0)),
		int(enemy_unit["atk"]), int(enemy_unit["def"]), int(enemy_unit["speed"]),
		_format_statuses(enemy_unit)
	]

	var cds: Dictionary = hero_unit.get("cooldowns", {})
	for skill_id: String in skill_buttons.keys():
		var sk: Dictionary = DataDB.get_skill(skill_id)
		var btn: Button = skill_buttons[skill_id]
		var cd_left: int = int(cds.get(skill_id, 0))
		var mp_cost: int = int(sk.get("mp_cost", 0))
		var el_name: String = DataDB.get_element_display_name(str(sk.get("element", "physical")))
		if cd_left > 0:
			btn.text = "%s\n[%s｜CD:%d]" % [str(sk.get("name_zh", "")), el_name, cd_left]
			btn.disabled = true
		else:
			btn.text = "%s\n[%s｜MP:%d]" % [str(sk.get("name_zh", "")), el_name, mp_cost]
			btn.disabled = battle_over or int(hero_unit["mp"]) < mp_cost

	var cons: Dictionary = GameState.player.get("consumables", {})
	var hp_cnt: int = int(cons.get("hp_potion_small", 0))
	var mp_cnt: int = int(cons.get("mp_potion_small", 0))
	potion_hp_btn.text = "生命藥水 +60HP（剩 %d｜耗1回合）" % hp_cnt
	potion_hp_btn.disabled = battle_over or hp_cnt <= 0
	potion_mp_btn.text = "魔力藥水 +35MP（剩 %d｜耗1回合）" % mp_cnt
	potion_mp_btn.disabled = battle_over or mp_cnt <= 0
	basic_btn.disabled = battle_over
	defend_btn.disabled = battle_over
