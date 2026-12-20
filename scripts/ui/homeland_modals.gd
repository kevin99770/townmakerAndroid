class_name HomelandModals
extends CanvasLayer
## 家園四大功能建築互動面板：鐵匠鋪／工坊、煉金屋／廚房、商店／交易站、類 PoE 天賦樹。
const TalentCalcRef = preload("res://scripts/core/talent_calc.gd")
const EnvCalcRef = preload("res://scripts/core/environment_calc.gd")
const LootGeneratorRef = preload("res://scripts/core/loot_generator.gd")
const TalentTreeCanvasRef = preload("res://scripts/world/talent_tree_canvas.gd")

signal message_emitted(text: String)

var panel_root: Control
var title_label: Label
var body_container: VBoxContainer
var feedback_label: Label
var current_tab: String = ""
var loot_gen: LootGeneratorRef
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 10
	rng.randomize()
	loot_gen = LootGeneratorRef.new(DataDB.affixes_data)
	_build_shell()
	panel_root.visible = false


func _build_shell() -> void:
	panel_root = Control.new()
	panel_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel_root)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.05, 0.05, 0.08, 0.72)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_root.add_child(dimmer)

	var center := MarginContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 120)
	center.add_theme_constant_override("margin_right", 120)
	center.add_theme_constant_override("margin_top", 70)
	center.add_theme_constant_override("margin_bottom", 70)
	panel_root.add_child(center)

	var frame := PanelContainer.new()
	center.add_child(frame)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 32)
	pad.add_theme_constant_override("margin_right", 32)
	pad.add_theme_constant_override("margin_top", 24)
	pad.add_theme_constant_override("margin_bottom", 24)
	frame.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	pad.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 34)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)

	var close_btn := Button.new()
	close_btn.text = "關閉"
	close_btn.custom_minimum_size = Vector2(130, 52)
	close_btn.pressed.connect(func() -> void: panel_root.visible = false)
	header.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	body_container = VBoxContainer.new()
	body_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_container.add_theme_constant_override("separation", 12)
	scroll.add_child(body_container)

	feedback_label = Label.new()
	feedback_label.add_theme_font_size_override("font_size", 21)
	feedback_label.modulate = Color(0.98, 0.86, 0.45)
	vbox.add_child(feedback_label)


func open_tab(tab_name: String) -> void:
	current_tab = tab_name
	feedback_label.text = ""
	panel_root.visible = true
	_rebuild_content()


func _clear_body() -> void:
	for child in body_container.get_children():
		body_container.remove_child(child)
		child.queue_free()


func _rebuild_content() -> void:
	_clear_body()
	match current_tab:
		"forge":
			title_label.text = "鐵匠鋪／工坊（鍛造・詞綴洗鍊・非戰鬥換裝）"
			_build_forge()
		"alchemy":
			title_label.text = "煉金屋／廚房（藥水與補給煉製）"
			_build_alchemy()
		"shop":
			title_label.text = "商店／交易站（買賣材料與鑰匙）"
			_build_shop()
		"talent_tree":
			title_label.text = "天賦石碑（類 PoE 天賦樹骨架 — 試玩迭代版）"
			_build_talent_tree()


func _format_cost(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for iid: String in cost.keys():
		var name_zh: String = str(DataDB.get_item(iid).get("name_zh", iid))
		parts.append("%s×%d" % [name_zh, int(cost[iid])])
	return "、".join(parts)


func _format_affixes(eq: Dictionary) -> String:
	var arr: Array = eq.get("affixes", [])
	if arr.is_empty():
		return "無詞綴"
	var parts: PackedStringArray = []
	for a_var: Variant in arr:
		var a: Dictionary = a_var
		var val_str: String = ("+%.0f%%" % (float(a.get("value", 0.0)) * 100.0)) if bool(a.get("is_ratio", false)) else ("+%d" % int(a.get("value", 0)))
		parts.append("%s%s" % [str(a.get("name_zh", "")), val_str])
	return "｜".join(parts)


func _build_forge() -> void:
	var forge_cfg: Dictionary = DataDB.recipes_data.get("forge", {})
	var craft_header := Label.new()
	craft_header.text = "【鍛造隨機詞綴裝備】"
	craft_header.add_theme_font_size_override("font_size", 24)
	body_container.add_child(craft_header)

	for r_var: Variant in forge_cfg.get("craft_recipes", []):
		var r: Dictionary = r_var
		var cost: Dictionary = r.get("cost", {})
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		body_container.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s  （消耗：%s）" % [str(r.get("name_zh", "")), _format_cost(cost)]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 21)
		row.add_child(lbl)

		var btn := Button.new()
		btn.text = "鍛造"
		btn.custom_minimum_size = Vector2(140, 50)
		btn.disabled = not GameState.has_materials(cost)
		btn.pressed.connect(func() -> void:
			if not GameState.spend_materials(cost):
				return
			var env_bonus: float = EnvCalcRef.new(DataDB.realm_rules).get_rarity_bonus(GameState.homeland.get("computed_env_weights", {}))
			var eq: Dictionary = loot_gen.generate_equipment(str(r.get("base_item_id", "element_blade")), env_bonus, rng)
			var inv: Array = GameState.player.get("inventory_equipment", [])
			inv.append(eq)
			GameState.player["inventory_equipment"] = inv
			SaveManager.save_game()
			var msg: String = "鍛造完成：[%s] %s（%s）" % [str(eq["rarity"]), str(eq["name_zh"]), _format_affixes(eq)]
			feedback_label.text = msg
			message_emitted.emit(msg)
			_rebuild_content()
		)
		row.add_child(btn)

	var inv_header := Label.new()
	inv_header.text = "\n【背包裝備（可裝備或洗鍊詞綴）】"
	inv_header.add_theme_font_size_override("font_size", 24)
	body_container.add_child(inv_header)

	var reroll_cost: Dictionary = forge_cfg.get("reroll_cost", {"gold": 30, "stone_chunk": 3})
	var inv: Array = GameState.player.get("inventory_equipment", [])
	if inv.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "目前背包沒有額外裝備，可從上方鍛造或去隨機秘境打寶！"
		empty_lbl.add_theme_font_size_override("font_size", 20)
		body_container.add_child(empty_lbl)
	else:
		for i in range(inv.size()):
			var eq: Dictionary = inv[i]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			body_container.add_child(row)
			var lbl := Label.new()
			lbl.text = "[%s] %s（%s）" % [str(eq.get("rarity", "common")), str(eq.get("name_zh", "")), _format_affixes(eq)]
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.add_theme_font_size_override("font_size", 20)
			row.add_child(lbl)

			var eq_btn := Button.new()
			eq_btn.text = "裝備"
			eq_btn.custom_minimum_size = Vector2(110, 48)
			eq_btn.pressed.connect(func() -> void:
				if GameState.equip_from_inventory(i):
					SaveManager.save_game()
					feedback_label.text = "已裝備：%s" % str(eq.get("name_zh", ""))
					_rebuild_content()
			)
			row.add_child(eq_btn)

			var rr_btn := Button.new()
			rr_btn.text = "洗鍊(%s)" % _format_cost(reroll_cost)
			rr_btn.custom_minimum_size = Vector2(220, 48)
			rr_btn.disabled = not GameState.has_materials(reroll_cost)
			rr_btn.pressed.connect(func() -> void:
				if not GameState.spend_materials(reroll_cost):
					return
				var updated: Dictionary = loot_gen.reroll_equipment(inv[i], rng)
				inv[i] = updated
				GameState.player["inventory_equipment"] = inv
				SaveManager.save_game()
				feedback_label.text = "洗鍊完成：[%s] %s（%s）" % [str(updated["rarity"]), str(updated["name_zh"]), _format_affixes(updated)]
				_rebuild_content()
			)
			row.add_child(rr_btn)


func _build_alchemy() -> void:
	for r_var: Variant in DataDB.recipes_data.get("alchemy", []):
		var r: Dictionary = r_var
		var cost: Dictionary = r.get("cost", {})
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		body_container.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s  （消耗：%s）" % [str(r.get("name_zh", "")), _format_cost(cost)]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 22)
		row.add_child(lbl)

		var btn := Button.new()
		btn.text = "煉製"
		btn.custom_minimum_size = Vector2(140, 54)
		btn.disabled = not GameState.has_materials(cost)
		btn.pressed.connect(func() -> void:
			if not GameState.spend_materials(cost):
				return
			GameState.add_consumable(str(r.get("output_id", "")), int(r.get("amount", 1)))
			SaveManager.save_game()
			feedback_label.text = "煉製成功：%s" % str(r.get("name_zh", ""))
			_rebuild_content()
		)
		row.add_child(btn)


func _build_shop() -> void:
	var shop_cfg: Dictionary = DataDB.recipes_data.get("shop", {})
	var buy_h := Label.new()
	buy_h.text = "【購買補給與鑰匙】"
	buy_h.add_theme_font_size_override("font_size", 24)
	body_container.add_child(buy_h)

	for b_var: Variant in shop_cfg.get("buy", []):
		var b: Dictionary = b_var
		var gold_cost: int = int(b.get("gold_cost", 10))
		var row := HBoxContainer.new()
		body_container.add_child(row)
		var lbl := Label.new()
		lbl.text = "%s（%d 金幣）" % [str(b.get("name_zh", "")), gold_cost]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 21)
		row.add_child(lbl)
		var btn := Button.new()
		btn.text = "購買"
		btn.custom_minimum_size = Vector2(130, 50)
		btn.disabled = int(GameState.player.get("materials", {}).get("gold", 0)) < gold_cost
		btn.pressed.connect(func() -> void:
			if not GameState.spend_materials({"gold": gold_cost}):
				return
			if str(b.get("output_type", "")) == "key":
				GameState.add_key(str(b.get("output_id", "key_gold")), int(b.get("amount", 1)))
			else:
				GameState.add_consumable(str(b.get("output_id", "")), int(b.get("amount", 1)))
			SaveManager.save_game()
			feedback_label.text = "已購買：%s" % str(b.get("name_zh", ""))
			_rebuild_content()
		)
		row.add_child(btn)

	var sell_h := Label.new()
	sell_h.text = "\n【出售多餘材料換金幣】"
	sell_h.add_theme_font_size_override("font_size", 24)
	body_container.add_child(sell_h)

	for s_var: Variant in shop_cfg.get("sell_materials", []):
		var s: Dictionary = s_var
		var iid: String = str(s.get("item_id", ""))
		var have: int = int(GameState.player.get("materials", {}).get(iid, 0))
		var val: int = int(s.get("gold_value", 5))
		var row := HBoxContainer.new()
		body_container.add_child(row)
		var lbl := Label.new()
		lbl.text = "%s（持有：%d｜單價：%d 金幣）" % [str(s.get("name_zh", iid)), have, val]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 21)
		row.add_child(lbl)
		var btn := Button.new()
		btn.text = "賣出 1 個"
		btn.custom_minimum_size = Vector2(150, 48)
		btn.disabled = have <= 0
		btn.pressed.connect(func() -> void:
			if GameState.spend_materials({iid: 1}):
				GameState.add_material("gold", val)
				SaveManager.save_game()
				feedback_label.text = "已售出 1 個 %s，獲得 %d 金幣。" % [str(DataDB.get_item(iid).get("name_zh", iid)), val]
				_rebuild_content()
		)
		row.add_child(btn)


func _build_talent_tree() -> void:
	var tc := TalentCalcRef.new(DataDB.talent_tree_data)
	var allocated: Array = GameState.player.get("allocated_talents", [])
	var lvl: int = int(GameState.player.get("level", 1))
	var remain: int = tc.get_remaining_points(lvl, allocated)
	var bonus: Dictionary = tc.compute_bonuses(allocated)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 20)
	body_container.add_child(top)

	var stat_lbl := Label.new()
	stat_lbl.text = "剩餘天賦點：%d ｜ 加成：攻+%d 防+%d HP+%d MP+%d 速+%d 暴+%.0f%% 增傷+%.0f%% 減傷+%.0f%%" % [
		remain,
		int(bonus["atk"]), int(bonus["def"]), int(bonus["max_hp"]), int(bonus["max_mp"]), int(bonus["speed"]),
		float(bonus["crit_chance_bonus"]) * 100.0,
		float(bonus["damage_bonus_ratio"]) * 100.0,
		float(bonus["damage_reduction_ratio"]) * 100.0
	]
	stat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_lbl.add_theme_font_size_override("font_size", 20)
	top.add_child(stat_lbl)

	var reset_btn := Button.new()
	reset_btn.text = "免費重置天賦"
	reset_btn.custom_minimum_size = Vector2(180, 48)
	reset_btn.pressed.connect(func() -> void:
		GameState.reset_talents()
		SaveManager.save_game()
		feedback_label.text = "已重置全部天賦點。"
		_rebuild_content()
	)
	top.add_child(reset_btn)

	var tree_canvas := TalentTreeCanvasRef.new()
	tree_canvas.custom_minimum_size = Vector2(1200, 560)
	tree_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_canvas.setup(DataDB.talent_tree_data, allocated, lvl)
	tree_canvas.node_clicked.connect(func(node_id: String) -> void:
		var node_def: Dictionary = tc.get_node_def(node_id)
		if GameState.allocate_talent(node_id):
			SaveManager.save_game()
			feedback_label.text = "已點亮【%s】：%s" % [str(node_def.get("name_zh", node_id)), str(node_def.get("desc", ""))]
			_rebuild_content()
		else:
			feedback_label.text = "無法配置【%s】（需相鄰已點亮節點且仍有剩餘點數）：%s" % [str(node_def.get("name_zh", node_id)), str(node_def.get("desc", ""))]
	)
	body_container.add_child(tree_canvas)
