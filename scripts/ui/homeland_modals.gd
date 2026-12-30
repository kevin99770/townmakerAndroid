class_name HomelandModals
extends CanvasLayer
## 家園功能建築互動面板：鐵匠鋪／工坊、煉金屋／廚房、商店／交易站、類 PoE 天賦樹與技能配置、居民名冊與系統設定。
const TalentCalcRef = preload("res://scripts/core/talent_calc.gd")
const EnvCalcRef = preload("res://scripts/core/environment_calc.gd")
const LootGeneratorRef = preload("res://scripts/core/loot_generator.gd")
const TalentTreeCanvasRef = preload("res://scripts/world/talent_tree_canvas.gd")
const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")
const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")
const CombatEngineRef = preload("res://scripts/core/combat_engine.gd")
const SlotMachineRef = preload("res://scripts/core/slot_machine.gd")
const ElementInfusionRef = preload("res://scripts/core/element_infusion.gd")
const TouchScrollContainerRef = preload("res://scripts/ui/touch_scroll_container.gd")
const CraftCardSystemRef = preload("res://scripts/core/craft_card_system.gd")
const EquipmentGridUIRef = preload("res://scripts/ui/equipment_grid_ui.gd")
const AchievementSystemRef = preload("res://scripts/core/achievement_system.gd")

const APP_VERSION_TEXT := "v1.20.0-test"

signal message_emitted(text: String)

var panel_root: Control
var shell_margin: MarginContainer
var title_label: Label
var body_container: VBoxContainer
var feedback_label: Label
var current_tab: String = ""
var selected_equip_slot: String = "weapon"
var forge_subtab: String = "bag" # "bag", "craft", "runes"
var forge_selected_source: String = "equipped" # "equipped", "inventory"
var forge_selected_inv_index: int = -1
var forge_locked_affix_indices: Array[int] = []
var forge_bag_filter: String = "all" # "all", "weapon", "armor", "accessory"
var forge_bag_sort: String = "default" # "default", "power_desc", "quality_desc", "ilvl_desc", "rarity_desc"
var forge_confirm_salvage_mode: String = "" # "", "common", "magic"
var forge_infusion_elements: Array[String] = []
var selected_skill_slot: int = 0
var selected_talent_node_id: String = ""
var talent_subtab: String = "tree" # "tree", "skills"
var talent_branch_filter: String = "all" # "all", "berserk", "bastion", "shadow", "arcane", "hybrid"
var talent_view_zoom: float = 0.78
var talent_view_pan := Vector2.ZERO
var ach_filter_cat: String = "all"
var confirm_new_game_armed: bool = false
var _slot_spinning: bool = false
var _slot_last_reels: Array[String] = ["crown", "gem", "sword"]
var _slot_last_batch_text: String = ""
var _slot_spin_seq: int = 0
var loot_gen: LootGeneratorRef
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 10
	rng.randomize()
	loot_gen = LootGeneratorRef.new(DataDB.affixes_data)
	_build_shell()
	panel_root.visible = false


func is_open() -> bool:
	return panel_root != null and panel_root.visible


func close() -> void:
	_slot_spinning = false
	_slot_spin_seq += 1
	if panel_root != null:
		panel_root.visible = false
	confirm_new_game_armed = false


func _build_shell() -> void:
	panel_root = Control.new()
	panel_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel_root)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.05, 0.04, 0.07, 0.72)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_root.add_child(dimmer)

	shell_margin = MarginContainer.new()
	shell_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	shell_margin.add_theme_constant_override("margin_left", 96)
	shell_margin.add_theme_constant_override("margin_right", 96)
	shell_margin.add_theme_constant_override("margin_top", 56)
	shell_margin.add_theme_constant_override("margin_bottom", 56)
	panel_root.add_child(shell_margin)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.95, 18, 0, 0))
	shell_margin.add_child(frame)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 28)
	pad.add_theme_constant_override("margin_right", 28)
	pad.add_theme_constant_override("margin_top", 20)
	pad.add_theme_constant_override("margin_bottom", 20)
	frame.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	pad.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 32)
	title_label.modulate = Color(1.0, 0.92, 0.65)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)

	var close_btn := Button.new()
	close_btn.text = "關閉"
	close_btn.custom_minimum_size = Vector2(124, 50)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		close()
	)
	header.add_child(close_btn)

	var scroll: ScrollContainer = TouchScrollContainerRef.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	body_container = VBoxContainer.new()
	body_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_container.add_theme_constant_override("separation", 12)
	scroll.add_child(body_container)

	feedback_label = Label.new()
	feedback_label.add_theme_font_size_override("font_size", 20)
	feedback_label.modulate = Color(0.98, 0.86, 0.45)
	feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(feedback_label)


func open_tab(tab_name: String) -> void:
	current_tab = tab_name
	if tab_name == "forge":
		GameState.mark_tutorial_flag("visited_forge", true)
	confirm_new_game_armed = false
	forge_confirm_salvage_mode = ""
	forge_locked_affix_indices.clear()
	feedback_label.text = ""
	UIThemeHelperRef.apply_safe_margins(shell_margin, 96, 56, 96, 56)
	panel_root.visible = true
	AudioManager.play("tap")
	_rebuild_content()


func _clear_body() -> void:
	for child in body_container.get_children():
		body_container.remove_child(child)
		child.queue_free()


func _rebuild_content() -> void:
	_clear_body()
	match current_tab:
		"forge":
			title_label.text = "鐵匠鋪／工坊（格狀裝備・鎖詞綴洗鍊・分解・鍛造）"
			_build_forge()
		"alchemy":
			title_label.text = "煉金屋／廚房（藥水與補給煉製）"
			_build_alchemy()
		"shop":
			title_label.text = "商店／交易站（買賣材料與鑰匙）"
			_build_shop()
		"talent_tree":
			title_label.text = "天賦石碑（類 PoE 被動天賦・4 格主動技能配置・遺物）"
			_build_talent_tree()
		"residents":
			title_label.text = "市民房屋（居民職能名冊・村莊委託派遣）"
			_build_residents()
		"overview":
			title_label.text = "🏘 家園領地總覽（一鍵直達設施・繁榮與環境・委託進度）"
			_build_homeland_overview()
		"codex":
			title_label.text = "冒險者圖鑑（生涯戰績・裝備套裝・怪物弱點・遺物）"
			_build_codex()
		"achievements":
			title_label.text = "冒險者成就（16 項里程碑・一鍵領取星鑽／功能卡）"
			_build_achievements()
		"bounties":
			title_label.text = "冒險懸賞板（輪替 3 張委託・每滿 3 單贈星鑽＋功能卡）"
			_build_bounties()
		"lucky_slot":
			title_label.text = "幸運拉霸攤（金幣娛樂抽裝・雙重保底）"
			_build_lucky_slot()
		"cosmetics":
			title_label.text = "星鑽外觀工坊（純視覺特效・零戰力課金）"
			_build_cosmetics()
		"stats":
			title_label.text = "勇者詳細屬性總覽"
			_build_character_stats()
		"settings":
			title_label.text = "系統設定與存檔管理"
			_build_settings()


func _add_resource_strip() -> void:
	var mats: Dictionary = GameState.player.get("materials", {})
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.62, 0.56, 0.42, 0.7), 0.72, 16, 8))
	body_container.add_child(bar)

	var lbl := Label.new()
	lbl.add_theme_font_size_override("font_size", 19)
	lbl.modulate = Color(0.98, 0.94, 0.82)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.text = "持有資源｜金幣 %d　木材 %d　石材 %d　木碎 %d　水碎 %d　火碎 %d　土碎 %d" % [
		int(mats.get("gold", 0)),
		int(mats.get("wood_log", 0)),
		int(mats.get("stone_chunk", 0)),
		int(mats.get("wood_shard", 0)),
		int(mats.get("water_shard", 0)),
		int(mats.get("fire_shard", 0)),
		int(mats.get("earth_shard", 0))
	]
	bar.add_child(lbl)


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


func _format_base_stats(eq: Dictionary) -> String:
	var bs: Dictionary = DataDB.get_equipment_base_stats(eq)
	if bs.is_empty():
		return "無基礎屬性"
	var parts: PackedStringArray = []
	for k: Variant in bs.keys():
		parts.append(DataDB.format_stat_entry(str(k), float(bs[k])))
	return "、".join(parts)


func _compute_equipment_core_stats(eq: Variant) -> Dictionary:
	var out := {"max_hp": 0, "max_mp": 0, "atk": 0, "def": 0, "speed": 0, "base_crit_chance": 0.0, "dodge_chance": 0.0, "hp_regen_per_turn": 0, "physical_lifesteal": 0.0, "elemental_lifesteal": 0.0}
	if typeof(eq) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = eq
	var bs: Dictionary = DataDB.get_equipment_base_stats(d)
	for k: Variant in out.keys():
		var ks: String = str(k)
		if bs.has(ks):
			out[ks] = float(bs[ks]) if DataDB.is_ratio_stat(ks) else int(round(float(bs[ks])))
	for a_var: Variant in d.get("affixes", []):
		if typeof(a_var) == TYPE_DICTIONARY:
			var a: Dictionary = a_var
			var sk: String = str(a.get("stat", ""))
			if out.has(sk):
				if DataDB.is_ratio_stat(sk):
					out[sk] = float(out[sk]) + float(a.get("value", 0.0))
				else:
					out[sk] = int(out[sk]) + int(round(float(a.get("value", 0.0))))
	return out


func _get_compare_slot_for_item(candidate: Dictionary) -> String:
	var slot_type: String = str(candidate.get("slot", DataDB.get_item(str(candidate.get("item_id", ""))).get("slot", "weapon")))
	if slot_type == "accessory":
		var equip: Dictionary = GameState.player.get("equipment", {})
		return "accessory_1" if equip.get("accessory_1", null) == null else "accessory_2"
	return slot_type


func _format_equip_delta(candidate: Dictionary) -> String:
	var equip: Dictionary = GameState.player.get("equipment", {})
	var target_slot: String = _get_compare_slot_for_item(candidate)
	var cur_eq: Variant = equip.get(target_slot, null)
	var c_stats: Dictionary = _compute_equipment_core_stats(candidate)
	var o_stats: Dictionary = _compute_equipment_core_stats(cur_eq)
	var labels := {"atk": "攻", "def": "防", "max_hp": "HP", "max_mp": "MP", "speed": "速", "base_crit_chance": "暴", "dodge_chance": "閃", "hp_regen_per_turn": "回", "physical_lifesteal": "物吸", "elemental_lifesteal": "元吸"}
	var parts: PackedStringArray = []
	for k: String in ["atk", "def", "max_hp", "max_mp", "speed", "base_crit_chance", "dodge_chance", "hp_regen_per_turn", "physical_lifesteal", "elemental_lifesteal"]:
		if DataDB.is_ratio_stat(k):
			var rdiff: float = float(c_stats[k]) - float(o_stats[k])
			if rdiff > 0.004:
				parts.append("%s+%.0f%%▲" % [labels[k], rdiff * 100.0])
			elif rdiff < -0.004:
				parts.append("%s%.0f%%▼" % [labels[k], rdiff * 100.0])
		else:
			var diff: int = int(c_stats[k]) - int(o_stats[k])
			if diff > 0:
				parts.append("%s+%d▲" % [labels[k], diff])
			elif diff < 0:
				parts.append("%s%d▼" % [labels[k], diff])
	if parts.is_empty():
		return "與現裝持平"
	return "相較現裝：" + " ".join(parts)


func _build_forge() -> void:
	_add_resource_strip()
	var forge_cfg: Dictionary = DataDB.recipes_data.get("forge", {})
	var forge_disc: float = GameState.get_resident_perk_value("forge_discount")
	var sell_bonus: float = GameState.get_resident_perk_value("shop_sell_bonus")
	var inv: Array = GameState.player.get("inventory_equipment", [])
	var rune_total: int = 0
	for rv: Variant in (GameState.player.get("runes", {}) as Dictionary).values():
		rune_total += int(rv)

	# 鐵匠／商人職能提示（精簡單行）
	var perk_parts: PackedStringArray = []
	if forge_disc > 0.0:
		perk_parts.append("阿火協助：鍛造／洗鍊 -%.0f%%" % (forge_disc * 100.0))
	if sell_bonus > 0.0:
		perk_parts.append("石叔協助：出售 +%.0f%%" % (sell_bonus * 100.0))
	if not perk_parts.is_empty():
		var perk_note := Label.new()
		perk_note.text = "★ " + "　｜　".join(perk_parts)
		perk_note.add_theme_font_size_override("font_size", 16)
		perk_note.modulate = Color(1.0, 0.86, 0.46)
		body_container.add_child(perk_note)

	# 頂部三子分頁切換列
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 12)
	body_container.add_child(tab_row)

	var subtab_defs: Array = [
		["bag", "裝備背包（%d）" % inv.size()],
		["craft", "鍛造裝備（%d）" % (forge_cfg.get("craft_recipes", []) as Array).size()],
		["runes", "符文鑲嵌（持 %d）" % rune_total]
	]
	for st_arr: Array in subtab_defs:
		var st_id: String = str(st_arr[0])
		var st_btn := Button.new()
		st_btn.text = str(st_arr[1])
		st_btn.custom_minimum_size = Vector2(204, 48)
		st_btn.add_theme_font_size_override("font_size", 19)
		if forge_subtab == st_id:
			st_btn.modulate = Color(1.0, 0.90, 0.46)
		st_btn.pressed.connect(func() -> void:
			forge_subtab = st_id
			forge_confirm_salvage_mode = ""
			forge_locked_affix_indices.clear()
			AudioManager.play("tap")
			_rebuild_content()
		)
		tab_row.add_child(st_btn)

	# 防止背包裝備數量變動後選取索引越界
	if forge_selected_source == "inventory" and (forge_selected_inv_index < 0 or forge_selected_inv_index >= inv.size()):
		if not inv.is_empty():
			forge_selected_inv_index = clampi(forge_selected_inv_index, 0, inv.size() - 1)
		else:
			forge_selected_source = "equipped"
			forge_selected_inv_index = -1
		forge_locked_affix_indices.clear()

	match forge_subtab:
		"craft":
			_build_forge_craft_view(forge_cfg)
		"runes":
			_build_rune_section()
		_:
			_build_forge_bag_view(forge_cfg)


func _build_forge_bag_view(forge_cfg: Dictionary) -> void:
	var inv: Array = GameState.player.get("inventory_equipment", [])
	var equip: Dictionary = GameState.player.get("equipment", {})
	var hero_unit: Dictionary = GameState.build_player_combat_unit()

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 20)
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_container.add_child(split)

	# ── 左欄：穿戴 4 格＋精簡數值＋篩選／批次分解＋5 欄格狀背包 ──
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.26
	left_col.add_theme_constant_override("separation", 10)
	split.add_child(left_col)

	var stat_sum := Label.new()
	stat_sum.text = "勇者 Lv.%d｜HP %d｜MP %d｜攻 %d｜防 %d｜速 %d｜暴 %.0f%%｜閃 %.0f%%｜吸 物%.0f%%/元%.0f%%" % [
		int(GameState.player.get("level", 1)),
		int(hero_unit["max_hp"]), int(hero_unit["max_mp"]),
		int(hero_unit["atk"]), int(hero_unit["def"]), int(hero_unit["speed"]),
		float(hero_unit.get("total_crit_chance", 0.05)) * 100.0,
		float(hero_unit.get("dodge_chance", 0.0)) * 100.0,
		float(hero_unit.get("physical_lifesteal", 0.0)) * 100.0,
		float(hero_unit.get("elemental_lifesteal", 0.0)) * 100.0
	]
	stat_sum.add_theme_font_size_override("font_size", 16)
	stat_sum.modulate = Color(0.90, 0.94, 0.98)
	stat_sum.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_col.add_child(stat_sum)

	var eq_hdr := Label.new()
	eq_hdr.text = "【已穿戴裝備（點格查看詳情）】"
	eq_hdr.add_theme_font_size_override("font_size", 19)
	eq_hdr.modulate = Color(1.0, 0.90, 0.58)
	left_col.add_child(eq_hdr)

	var worn_row := HBoxContainer.new()
	worn_row.add_theme_constant_override("separation", 12)
	left_col.add_child(worn_row)

	var slot_short := {"weapon": "武", "armor": "防", "accessory_1": "飾1", "accessory_2": "飾2"}
	for sk: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
		var slot_key: String = sk
		var ev: Variant = equip.get(slot_key, null)
		var is_sel: bool = (forge_selected_source == "equipped" and selected_equip_slot == slot_key)
		var tile: Button = _make_item_grid_tile(ev, str(slot_short[slot_key]), is_sel, true, Vector2(114, 114))
		tile.pressed.connect(func() -> void:
			forge_selected_source = "equipped"
			selected_equip_slot = slot_key
			forge_locked_affix_indices.clear()
			forge_confirm_salvage_mode = ""
			AudioManager.play("tap")
			_rebuild_content()
		)
		worn_row.add_child(tile)

	# 若已存有流派構築預設，提供一鍵換裝＋切換天賦技能列
	var saved_presets: Array = GameState.get_build_presets()
	var has_any_preset: bool = false
	for sp_v: Variant in saved_presets:
		if typeof(sp_v) == TYPE_DICTIONARY and not (sp_v as Dictionary).is_empty():
			has_any_preset = true
			break
	if has_any_preset:
		var preset_bar := HFlowContainer.new()
		preset_bar.add_theme_constant_override("h_separation", 6)
		preset_bar.add_theme_constant_override("v_separation", 4)
		left_col.add_child(preset_bar)
		var p_tag := Label.new()
		p_tag.text = "流派快切："
		p_tag.add_theme_font_size_override("font_size", 15)
		p_tag.modulate = Color(0.76, 0.92, 1.0)
		preset_bar.add_child(p_tag)
		for pi in range(saved_presets.size()):
			var p_idx: int = pi
			var pd: Dictionary = saved_presets[p_idx]
			if pd.is_empty():
				continue
			var qbtn := Button.new()
			qbtn.text = "⚡" + str(pd.get("name", "流派 %d" % (p_idx + 1))).left(8)
			qbtn.custom_minimum_size = Vector2(118, 34)
			qbtn.modulate = Color(0.76, 0.96, 1.0)
			qbtn.tooltip_text = "一鍵切換此流派的裝備、天賦、屬性與 4 招主動技能（%s）" % str(pd.get("gear_summary", ""))
			qbtn.pressed.connect(func() -> void:
				var ares: Dictionary = GameState.apply_build_preset(p_idx)
				if bool(ares.get("ok", false)):
					forge_selected_source = "equipped"
					forge_selected_inv_index = -1
					forge_locked_affix_indices.clear()
					SaveManager.save_game()
					AudioManager.play("skill")
					var g_sw: int = int(ares.get("gear_swapped", 0))
					var g_miss: Array = ares.get("gear_missing", [])
					var miss_s: String = ("；缺件略過：%s" % "、".join(PackedStringArray(g_miss))) if not g_miss.is_empty() else ""
					feedback_label.text = "⚡ 已快切流派【%s】（換裝 %d 部位、還原 %d 天賦點%s）" % [str(ares["name"]), g_sw, int(ares["talents_applied"]), miss_s]
					_rebuild_content()
				else:
					AudioManager.play("error")
					feedback_label.text = str(ares.get("reason", "切換失敗"))
			)
			preset_bar.add_child(qbtn)

	# 篩選與批次分解列
	var bag_hdr := Label.new()
	bag_hdr.text = "【背包裝備格（共 %d 件｜點格子查看數值與操作）】" % inv.size()
	bag_hdr.add_theme_font_size_override("font_size", 19)
	bag_hdr.modulate = Color(1.0, 0.90, 0.58)
	left_col.add_child(bag_hdr)

	var ctrl_row := HFlowContainer.new()
	ctrl_row.add_theme_constant_override("h_separation", 8)
	ctrl_row.add_theme_constant_override("v_separation", 6)
	left_col.add_child(ctrl_row)

	for flt_arr: Array in [["all", "全部"], ["weapon", "武器"], ["armor", "防具"], ["accessory", "飾品"]]:
		var f_id: String = str(flt_arr[0])
		var f_btn := Button.new()
		f_btn.text = str(flt_arr[1])
		f_btn.custom_minimum_size = Vector2(72, 38)
		if forge_bag_filter == f_id:
			f_btn.modulate = Color(1.0, 0.90, 0.48)
		f_btn.pressed.connect(func() -> void:
			forge_bag_filter = f_id
			forge_confirm_salvage_mode = ""
			AudioManager.play("tap")
			_rebuild_content()
		)
		ctrl_row.add_child(f_btn)

	var sort_labels := {
		"default": "排序：預設",
		"power_desc": "排序：裝評↓",
		"quality_desc": "排序：品質↓",
		"ilvl_desc": "排序：裝等↓",
		"rarity_desc": "排序：稀有↓"
	}
	var sort_order: Array[String] = ["default", "power_desc", "quality_desc", "ilvl_desc", "rarity_desc"]
	var sort_btn := Button.new()
	sort_btn.text = str(sort_labels.get(forge_bag_sort, "排序：預設"))
	sort_btn.custom_minimum_size = Vector2(124, 38)
	sort_btn.modulate = Color(0.76, 0.92, 1.0) if forge_bag_sort != "default" else Color(1, 1, 1)
	sort_btn.pressed.connect(func() -> void:
		var cur_i: int = sort_order.find(forge_bag_sort)
		forge_bag_sort = sort_order[(cur_i + 1) % sort_order.size()]
		forge_confirm_salvage_mode = ""
		AudioManager.play("tap")
		_rebuild_content()
	)
	ctrl_row.add_child(sort_btn)

	var common_prev: Dictionary = GameState.preview_salvage_batch("common")
	var magic_prev: Dictionary = GameState.preview_salvage_batch("magic")
	var common_cnt: int = int(common_prev.get("count", 0))
	var magic_cnt: int = int(magic_prev.get("count", 0))

	var sv_common_btn := Button.new()
	sv_common_btn.custom_minimum_size = Vector2(138, 38)
	sv_common_btn.disabled = common_cnt == 0
	if forge_confirm_salvage_mode == "common" and common_cnt > 0:
		sv_common_btn.text = "確認分解 %d件(+%dG/%d石)" % [common_cnt, int(common_prev["gold"]), int(common_prev["stone_chunk"])]
		sv_common_btn.modulate = Color(1.0, 0.52, 0.44)
	else:
		sv_common_btn.text = "分解普通(%d)" % common_cnt
	sv_common_btn.pressed.connect(func() -> void:
		if forge_confirm_salvage_mode != "common":
			forge_confirm_salvage_mode = "common"
			AudioManager.play("error")
			var sh_note: String = ("、隨機靈碎×%d" % int(common_prev["random_shards"])) if int(common_prev["random_shards"]) > 0 else ""
			var fav_note: String = ("（已保護 %d 件⭐鎖定裝）" % int(common_prev["skipped_favorites"])) if int(common_prev["skipped_favorites"]) > 0 else ""
			feedback_label.text = "再次點擊即可分解 %d 件普通白裝，預計獲得：金幣 +%d、石材 +%d%s%s。" % [common_cnt, int(common_prev["gold"]), int(common_prev["stone_chunk"]), sh_note, fav_note]
			_rebuild_content()
			return
		var sres: Dictionary = GameState.salvage_inventory_by_max_rarity("common", rng)
		forge_confirm_salvage_mode = ""
		if bool(sres.get("ok", false)):
			forge_selected_inv_index = -1
			forge_selected_source = "equipped"
			forge_locked_affix_indices.clear()
			SaveManager.save_game()
			AudioManager.play("coin")
			feedback_label.text = "已分解 %d 件普通裝備！獲得：%s" % [int(sres["count"]), DataDB.format_materials(sres["rewards"])]
			_rebuild_content()
	)
	ctrl_row.add_child(sv_common_btn)

	var sv_magic_btn := Button.new()
	sv_magic_btn.custom_minimum_size = Vector2(138, 38)
	sv_magic_btn.disabled = magic_cnt == 0
	if forge_confirm_salvage_mode == "magic" and magic_cnt > 0:
		sv_magic_btn.text = "確認分解 %d件(+%dG/%d石)" % [magic_cnt, int(magic_prev["gold"]), int(magic_prev["stone_chunk"])]
		sv_magic_btn.modulate = Color(1.0, 0.52, 0.44)
	else:
		sv_magic_btn.text = "分解藍白(%d)" % magic_cnt
	sv_magic_btn.pressed.connect(func() -> void:
		if forge_confirm_salvage_mode != "magic":
			forge_confirm_salvage_mode = "magic"
			AudioManager.play("error")
			var sh_note2: String = ("、隨機靈碎×%d" % int(magic_prev["random_shards"])) if int(magic_prev["random_shards"]) > 0 else ""
			var fav_note2: String = ("（已保護 %d 件⭐鎖定與 %d 件高階裝）" % [int(magic_prev["skipped_favorites"]), int(magic_prev["skipped_protected"])]) if (int(magic_prev["skipped_favorites"]) > 0 or int(magic_prev["skipped_protected"]) > 0) else ""
			feedback_label.text = "再次點擊即可分解 %d 件藍白裝，預計獲得：金幣 +%d、石材 +%d%s%s。" % [magic_cnt, int(magic_prev["gold"]), int(magic_prev["stone_chunk"]), sh_note2, fav_note2]
			_rebuild_content()
			return
		var sres: Dictionary = GameState.salvage_inventory_by_max_rarity("magic", rng)
		forge_confirm_salvage_mode = ""
		if bool(sres.get("ok", false)):
			forge_selected_inv_index = -1
			forge_selected_source = "equipped"
			forge_locked_affix_indices.clear()
			SaveManager.save_game()
			AudioManager.play("coin")
			feedback_label.text = "已分解 %d 件藍白裝備！獲得：%s" % [int(sres["count"]), DataDB.format_materials(sres["rewards"])]
			_rebuild_content()
	)
	ctrl_row.add_child(sv_magic_btn)

	var auto_eq_btn := Button.new()
	auto_eq_btn.text = "⚔ 一鍵最強配裝"
	auto_eq_btn.custom_minimum_size = Vector2(148, 38)
	auto_eq_btn.modulate = Color(0.68, 0.98, 0.78)
	auto_eq_btn.tooltip_text = "依裝備綜合戰力評分自動替換各部位可穿戴最強裝備（不影響需求等級不足的裝備）"
	auto_eq_btn.pressed.connect(func() -> void:
		var ares: Dictionary = GameState.auto_equip_best_gear()
		if not bool(ares.get("ok", false)):
			AudioManager.play("error")
			feedback_label.text = str(ares.get("reason", "無法自動配裝。"))
			return
		var ch_cnt: int = int(ares.get("changed_count", 0))
		if ch_cnt <= 0:
			AudioManager.play("tap")
			feedback_label.text = str(ares.get("reason", "目前已穿戴各部位最強裝備！"))
			return
		forge_selected_source = "equipped"
		forge_selected_inv_index = -1
		forge_locked_affix_indices.clear()
		forge_confirm_salvage_mode = ""
		SaveManager.save_game()
		AudioManager.play("level_up")
		var slot_map := {"weapon": "武器", "armor": "防具", "accessory_1": "飾品1", "accessory_2": "飾品2"}
		var ch_zh: PackedStringArray = []
		for sk_v: Variant in ares.get("changed_slots", []):
			ch_zh.append(str(slot_map.get(str(sk_v), str(sk_v))))
		feedback_label.text = "⚔ 一鍵最強配裝完成！已自動更換 %d 個部位（%s），總裝評 %.1f。" % [
			ch_cnt, "、".join(ch_zh), float(ares.get("total_score", 0.0))
		]
		_rebuild_content()
	)
	ctrl_row.add_child(auto_eq_btn)

	# 排序後再過濾的原始背包索引列表（保持選取／穿戴／鎖定／分解索引精確一致）
	var sorted_indices: Array[int] = LootGeneratorRef.sort_equipment_indices(inv, DataDB.items_by_id, forge_bag_sort)
	var filtered_indices: Array[int] = []
	for s_idx: int in sorted_indices:
		var eq: Dictionary = inv[s_idx]
		var eq_slot: String = str(eq.get("slot", DataDB.get_item(str(eq.get("item_id", ""))).get("slot", "weapon")))
		if forge_bag_filter == "all" or eq_slot == forge_bag_filter:
			filtered_indices.append(s_idx)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	left_col.add_child(grid)

	for inv_idx: int in filtered_indices:
		var pick_idx: int = inv_idx
		var eq: Dictionary = inv[pick_idx]
		var is_sel_bag: bool = (forge_selected_source == "inventory" and forge_selected_inv_index == pick_idx)
		var cmp_eq: Dictionary = GameState.compare_equipment_to_worn(eq)
		var is_upg_eq: bool = bool(cmp_eq.get("is_upgrade", false)) and bool(cmp_eq.get("can_equip_now", false))
		var tile: Button = _make_item_grid_tile(eq, "", is_sel_bag, false, Vector2(106, 106), is_upg_eq)
		tile.pressed.connect(func() -> void:
			forge_selected_source = "inventory"
			forge_selected_inv_index = pick_idx
			forge_locked_affix_indices.clear()
			forge_confirm_salvage_mode = ""
			AudioManager.play("tap")
			_rebuild_content()
		)
		grid.add_child(tile)

	# 補齊空背包格（至少 15 格，且湊齊 5 的倍數）營造經典格狀背包視覺
	var min_cells: int = max(15, int(ceil(float(max(1, filtered_indices.size())) / 5.0)) * 5)
	for _e in range(filtered_indices.size(), min_cells):
		var empty_slot := PanelContainer.new()
		empty_slot.custom_minimum_size = Vector2(106, 106)
		var es := StyleBoxFlat.new()
		es.bg_color = Color(0.08, 0.07, 0.11, 0.56)
		es.border_color = Color(0.36, 0.32, 0.28, 0.45)
		es.set_border_width_all(1)
		es.set_corner_radius_all(10)
		empty_slot.add_theme_stylebox_override("panel", es)
		grid.add_child(empty_slot)

	# ── 右欄：點選裝備的完整數值、差值、鎖詞綴洗鍊與操作卡 ──
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.0
	right_panel.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.86, 0.74, 0.48, 0.85), 0.84, 18, 14))
	split.add_child(right_panel)

	var dbox := VBoxContainer.new()
	dbox.add_theme_constant_override("separation", 10)
	right_panel.add_child(dbox)
	_build_forge_detail_panel(dbox, forge_cfg)


func _make_item_grid_tile(eq_var: Variant, slot_label: String, is_selected: bool, is_equipped: bool, tile_size: Vector2, show_upgrade_arrow: bool = false) -> Button:
	return EquipmentGridUIRef.make_item_grid_tile(eq_var, is_selected, slot_label, tile_size, is_equipped, "", Color(1.0, 0.90, 0.42), show_upgrade_arrow)


func _build_forge_detail_panel(dbox: VBoxContainer, forge_cfg: Dictionary) -> void:
	var base_rr_raw: Dictionary = forge_cfg.get("reroll_cost", {"gold": 30, "stone_chunk": 3})
	var equip: Dictionary = GameState.player.get("equipment", {})
	var inv: Array = GameState.player.get("inventory_equipment", [])
	var slot_labels := {"weapon": "武器", "armor": "防具", "accessory_1": "飾品1", "accessory_2": "飾品2", "accessory": "飾品"}

	var lock_cards: int = GameState.get_craft_card_count(CraftCardSystemRef.CARD_LOCK_REROLL)
	var divine_cards: int = GameState.get_craft_card_count(CraftCardSystemRef.CARD_DIVINE_ROLL)
	var exalt_cards: int = GameState.get_craft_card_count(CraftCardSystemRef.CARD_EXALT_TIER)

	# 頂部功能卡庫存列
	var card_bar := PanelContainer.new()
	var cbs := StyleBoxFlat.new()
	cbs.bg_color = Color(0.14, 0.12, 0.19, 0.90)
	cbs.border_color = Color(0.86, 0.72, 0.40, 0.65)
	cbs.set_border_width_all(1)
	cbs.set_corner_radius_all(8)
	cbs.content_margin_left = 10.0
	cbs.content_margin_right = 10.0
	cbs.content_margin_top = 6.0
	cbs.content_margin_bottom = 6.0
	card_bar.add_theme_stylebox_override("panel", cbs)
	dbox.add_child(card_bar)
	var card_lbl := Label.new()
	card_lbl.text = "🃏 裝備調整功能卡：🔒鎖定卡 ×%d ｜ ✦神聖卡 ×%d ｜ ⬆昇華卡 ×%d\n（主塔頭目必掉；秘境寶箱／藍菁英／小黃王低機率掉落）" % [lock_cards, divine_cards, exalt_cards]
	card_lbl.add_theme_font_size_override("font_size", 14)
	card_lbl.modulate = Color(1.0, 0.92, 0.66)
	card_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_bar.add_child(card_lbl)

	var is_bag: bool = (forge_selected_source == "inventory" and forge_selected_inv_index >= 0 and forge_selected_inv_index < inv.size())
	var sel_var: Variant = inv[forge_selected_inv_index] if is_bag else equip.get(selected_equip_slot, null)
	if typeof(sel_var) != TYPE_DICTIONARY:
		var empty_hdr := Label.new()
		empty_hdr.text = "【%s】目前為空" % str(slot_labels.get(selected_equip_slot, "欄位"))
		empty_hdr.add_theme_font_size_override("font_size", 21)
		empty_hdr.modulate = Color(1.0, 0.90, 0.58)
		dbox.add_child(empty_hdr)
		var empty_tip := Label.new()
		empty_tip.text = "點選左側任一裝備格即可查看完整數值、差值比較、使用功能卡洗鍊／重骰／升階、分解與出售。"
		empty_tip.add_theme_font_size_override("font_size", 17)
		empty_tip.modulate = Color(0.84, 0.86, 0.90)
		empty_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dbox.add_child(empty_tip)
		return

	var sel_eq: Dictionary = sel_var
	var sel_iid: String = str(sel_eq.get("item_id", ""))
	var sel_item_def: Dictionary = DataDB.get_item(sel_iid)
	var sel_rid: String = str(sel_eq.get("rarity", "common"))
	var sel_col: Color = DataDB.get_rarity_color(sel_rid)
	var sel_slot: String = str(sel_eq.get("slot", sel_item_def.get("slot", "weapon")))
	var ilvl: int = max(1, int(sel_eq.get("item_level", 1)))
	var req_lvl: int = max(1, int(sel_eq.get("req_level", 1)))
	var can_eq: bool = GameState.can_equip_item(sel_eq)
	var sell_val: int = GameState.get_equipment_sell_value_with_perks(sel_eq)
	var salvage_prev: Dictionary = GameState.get_salvage_preview(sel_eq)

	# 標題列
	var d_hdr := HBoxContainer.new()
	d_hdr.add_theme_constant_override("separation", 12)
	dbox.add_child(d_hdr)
	var sel_tex: Texture2D = SpriteLibraryRef.get_item_icon(sel_item_def)
	if sel_tex != null:
		var sir := TextureRect.new()
		sir.texture = sel_tex
		sir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sir.custom_minimum_size = Vector2(58, 58)
		d_hdr.add_child(sir)
	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_hdr.add_child(title_vb)
	var d_title := Label.new()
	d_title.text = "[Lv.%d %s] %s" % [ilvl, DataDB.get_rarity_display_name(sel_rid), str(sel_eq.get("name_zh", ""))]
	d_title.add_theme_font_size_override("font_size", 21)
	d_title.modulate = sel_col.lightened(0.22)
	d_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_vb.add_child(d_title)
	var is_fav: bool = bool(sel_eq.get("is_favorite", false))
	var eq_score: float = GameState.get_equipment_power_score(sel_eq)
	var eq_rq: Dictionary = LootGeneratorRef.evaluate_equipment_roll_quality(sel_eq)
	var q_badge: String = ("｜評等【%s %s %.0f%%】" % [str(eq_rq["grade"]), str(eq_rq["grade_zh"]), float(eq_rq["score_pct"])]) if bool(eq_rq.get("has_quality", false)) else ""
	var sub_l := Label.new()
	sub_l.text = "%s｜部位：%s｜需求 Lv.%d%s｜裝評 %.1f%s%s" % [
		"背包中" if is_bag else ("穿戴於：" + str(slot_labels.get(selected_equip_slot, ""))),
		str(slot_labels.get(sel_slot, sel_slot)),
		req_lvl,
		"" if can_eq else "（等級不足！）",
		eq_score,
		q_badge,
		"｜⭐已鎖定" if is_fav else ""
	]
	sub_l.add_theme_font_size_override("font_size", 15)
	sub_l.modulate = Color(1.0, 0.56, 0.52) if (is_bag and not can_eq) else (Color(1.0, 0.92, 0.54) if is_fav else Color(0.84, 0.86, 0.90))
	sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_vb.add_child(sub_l)

	# 基礎屬性與差值
	var base_lbl := Label.new()
	base_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	base_lbl.add_theme_font_size_override("font_size", 17)
	var delta_line: String = ("\n" + _format_equip_delta(sel_eq)) if is_bag else ""
	base_lbl.text = "基礎屬性：%s%s" % [_format_base_stats(sel_eq), delta_line]
	base_lbl.modulate = Color(0.95, 0.96, 0.88)
	dbox.add_child(base_lbl)

	# 詞綴（有鎖定卡時可勾選多條留存；無鎖定卡只能全部重洗；附 T 階級區間 Roll % 與品質建議）
	var affixes: Array = sel_eq.get("affixes", [])
	forge_locked_affix_indices = CraftCardSystemRef.sanitize_locked_indices(affixes.size(), forge_locked_affix_indices)
	var max_lockable: int = mini(max(0, affixes.size() - 1), lock_cards) if sel_rid != "unique" else 0
	if forge_locked_affix_indices.size() > max_lockable:
		forge_locked_affix_indices.resize(max_lockable)

	var rq_hint: String = str(eq_rq.get("divine_hint", ""))
	var rq_hint_sfx: String = ("｜" + rq_hint) if not rq_hint.is_empty() else ""
	var af_hdr := Label.new()
	if sel_rid == "unique":
		af_hdr.text = "【傳說固定詞綴（%d 條）— 不可洗鍊%s】" % [affixes.size(), rq_hint_sfx]
	elif lock_cards > 0 and affixes.size() > 1:
		af_hdr.text = "【詞綴（%d 條）— 點選欲留存詞綴（已鎖 %d/%d，每條耗 1 鎖定卡）%s】" % [affixes.size(), forge_locked_affix_indices.size(), max_lockable, rq_hint_sfx]
	else:
		af_hdr.text = "【詞綴（%d 條）— 無鎖定卡僅能全部重洗%s】" % [affixes.size(), rq_hint_sfx]
	af_hdr.add_theme_font_size_override("font_size", 15)
	af_hdr.modulate = Color(1.0, 0.90, 0.56) if (lock_cards > 0 and affixes.size() > 1 and sel_rid != "unique") else (Color(str(eq_rq.get("color_hex", "#C2E5FF"))) if bool(eq_rq.get("has_quality", false)) else Color(0.76, 0.90, 1.0))
	af_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dbox.add_child(af_hdr)

	if affixes.is_empty():
		var no_af := Label.new()
		no_af.text = "目前無詞綴（執行洗鍊可升級為魔法藍裝並產生詞綴）"
		no_af.add_theme_font_size_override("font_size", 15)
		no_af.modulate = Color(0.72, 0.74, 0.80)
		dbox.add_child(no_af)
	else:
		for ai in range(affixes.size()):
			var af_idx: int = ai
			var a: Dictionary = affixes[af_idx]
			var is_locked: bool = forge_locked_affix_indices.has(af_idx)
			var af_btn := Button.new()
			af_btn.custom_minimum_size = Vector2(0, 38)
			af_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			if sel_rid == "unique":
				af_btn.text = "• %s" % EquipmentGridUIRef.format_affix_entry(a, true, true)
				af_btn.disabled = true
			else:
				var can_add_more: bool = is_locked or (forge_locked_affix_indices.size() < max_lockable)
				var prefix_icon: String = "🔒" if is_locked else ("🔓" if lock_cards > 0 else "・")
				var suffix_note: String = "　（已鎖定留存）" if is_locked else ("" if lock_cards > 0 else "　（需鎖定卡）")
				af_btn.text = "%s %s%s" % [prefix_icon, EquipmentGridUIRef.format_affix_entry(a, true, true), suffix_note]
				af_btn.disabled = (lock_cards <= 0 or affixes.size() <= 1) and not is_locked
				af_btn.pressed.connect(func() -> void:
					if forge_locked_affix_indices.has(af_idx):
						forge_locked_affix_indices.erase(af_idx)
						AudioManager.play("tap")
					elif forge_locked_affix_indices.size() < max_lockable:
						forge_locked_affix_indices.append(af_idx)
						forge_locked_affix_indices.sort()
						AudioManager.play("tap")
					else:
						AudioManager.play("error")
						feedback_label.text = "最多可鎖定 %d 條詞綴（須至少留 1 條重洗，且受持有鎖定卡張數限制）。" % max_lockable
					_rebuild_content()
				)
				if not can_add_more and not is_locked and lock_cards > 0 and affixes.size() > 1:
					af_btn.tooltip_text = "已達目前可鎖定上限"
			af_btn.modulate = Color(1.0, 0.90, 0.44) if is_locked else (EquipmentGridUIRef.get_tier_color(int(a.get("tier", 0))) if a.has("tier") else Color(0.88, 0.92, 0.98))
			dbox.add_child(af_btn)

	# 符文／套裝／技能資訊
	var socketed: Array = sel_eq.get("socketed_runes", [])
	var limit: int = DataDB.get_socket_limit(sel_rid)
	var r_names: PackedStringArray = []
	for sid_var: Variant in socketed:
		r_names.append(str(DataDB.get_rune(str(sid_var)).get("name_zh", str(sid_var))))
	var extra_lines: PackedStringArray = ["符文插槽（%d/%d）：%s" % [socketed.size(), limit, "、".join(r_names) if not r_names.is_empty() else "空"]]
	var eq_set_badges: PackedStringArray = GameState.get_item_set_badges(sel_iid)
	if not eq_set_badges.is_empty():
		extra_lines.append("◆ 套裝共鳴：%s" % "、".join(eq_set_badges))
	var sel_gsid: String = str(sel_item_def.get("granted_skill_id", ""))
	if not sel_gsid.is_empty():
		var sdef: Dictionary = DataDB.get_skill(sel_gsid)
		extra_lines.append("★ 裝備技能：【%s】— %s" % [str(sdef.get("name_zh", sel_gsid)), str(sdef.get("desc", ""))])
	var extra_lbl := Label.new()
	extra_lbl.text = "\n".join(extra_lines)
	extra_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	extra_lbl.add_theme_font_size_override("font_size", 15)
	extra_lbl.modulate = Color(0.92, 0.88, 0.72)
	dbox.add_child(extra_lbl)

	# 費用與卡片改造預覽
	var lock_cnt: int = forge_locked_affix_indices.size()
	var rr_raw_cost: Dictionary = CraftCardSystemRef.compute_lock_reroll_material_cost(base_rr_raw, DataDB.craft_cards_raw, lock_cnt)
	var active_rr_cost: Dictionary = GameState.get_discounted_cost(rr_raw_cost, "forge_discount")
	var rr_chk: Dictionary = CraftCardSystemRef.can_reroll_with_locks(sel_eq, forge_locked_affix_indices, lock_cards)
	var rr_ok: bool = bool(rr_chk.get("ok", false)) and GameState.has_materials(active_rr_cost)

	var div_chk: Dictionary = CraftCardSystemRef.can_divine_reroll(sel_eq, DataDB.affixes_data, divine_cards)
	var div_cost: Dictionary = GameState.get_discounted_cost(CraftCardSystemRef.get_card_material_cost(DataDB.craft_cards_raw, CraftCardSystemRef.CARD_DIVINE_ROLL), "forge_discount")
	var div_ok: bool = bool(div_chk.get("ok", false)) and GameState.has_materials(div_cost)

	var ex_chk: Dictionary = CraftCardSystemRef.can_exalt_or_upgrade(sel_eq, DataDB.affixes_data, exalt_cards)
	var ex_mode: String = str(ex_chk.get("mode", ""))
	var ex_cost: Dictionary = GameState.get_discounted_cost(CraftCardSystemRef.get_card_material_cost(DataDB.craft_cards_raw, CraftCardSystemRef.CARD_EXALT_TIER), "forge_discount")
	var ex_ok: bool = bool(ex_chk.get("ok", false)) and GameState.has_materials(ex_cost)

	var cost_lbl := Label.new()
	if sel_rid == "unique":
		cost_lbl.text = "傳說詞綴不可洗鍊／昇華｜神聖重骰消耗：神聖卡×1＋%s" % _format_cost(div_cost)
	elif lock_cnt > 0:
		cost_lbl.text = "鎖定 %d 條洗鍊消耗：鎖定卡×%d ＋ %s" % [lock_cnt, lock_cnt, _format_cost(active_rr_cost)]
	else:
		cost_lbl.text = "全部重洗消耗：%s（持有鎖定卡時可勾選留存詞綴）" % _format_cost(active_rr_cost)
	cost_lbl.add_theme_font_size_override("font_size", 14)
	cost_lbl.modulate = Color(1.0, 0.86, 0.44) if lock_cnt > 0 else Color(0.80, 0.84, 0.90)
	cost_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dbox.add_child(cost_lbl)

	# 操作按鈕列（裝備操作＋全洗／鎖洗）
	var act_row := HFlowContainer.new()
	act_row.add_theme_constant_override("h_separation", 8)
	act_row.add_theme_constant_override("v_separation", 8)
	dbox.add_child(act_row)

	var target_src: String = "inventory" if is_bag else "equipped"
	var target_ref: Variant = forge_selected_inv_index if is_bag else selected_equip_slot

	if is_bag:
		var target_idx: int = forge_selected_inv_index
		var eq_btn := Button.new()
		eq_btn.text = "穿戴裝備" if can_eq else ("需 Lv.%d" % req_lvl)
		eq_btn.custom_minimum_size = Vector2(124, 46)
		eq_btn.disabled = not can_eq
		eq_btn.modulate = Color(0.74, 0.98, 0.78) if can_eq else Color(1, 1, 1)
		eq_btn.pressed.connect(func() -> void:
			if GameState.equip_from_inventory(target_idx):
				forge_selected_source = "equipped"
				if sel_slot == "accessory":
					var eq_map: Dictionary = GameState.player.get("equipment", {})
					var acc2: Variant = eq_map.get("accessory_2", null)
					if typeof(acc2) == TYPE_DICTIONARY and str((acc2 as Dictionary).get("uid", "")) == str(sel_eq.get("uid", "")):
						selected_equip_slot = "accessory_2"
					else:
						selected_equip_slot = "accessory_1"
				else:
					selected_equip_slot = sel_slot
				forge_selected_inv_index = -1
				forge_locked_affix_indices.clear()
				SaveManager.save_game()
				AudioManager.play("tap")
				feedback_label.text = "已穿戴：%s" % str(sel_eq.get("name_zh", ""))
				_rebuild_content()
		)
		act_row.add_child(eq_btn)
	else:
		var unequip_btn := Button.new()
		unequip_btn.text = "換下（回背包）"
		unequip_btn.custom_minimum_size = Vector2(146, 46)
		unequip_btn.pressed.connect(func() -> void:
			if GameState.unequip_to_inventory(selected_equip_slot):
				var next_inv: Array = GameState.player.get("inventory_equipment", [])
				forge_selected_source = "inventory"
				forge_selected_inv_index = max(0, next_inv.size() - 1)
				forge_locked_affix_indices.clear()
				SaveManager.save_game()
				AudioManager.play("tap")
				feedback_label.text = "已換下【%s】並放回背包。" % str(sel_eq.get("name_zh", ""))
				_rebuild_content()
		)
		act_row.add_child(unequip_btn)

	# 全部重洗 / 鎖定 N 條洗鍊
	var rr_btn := Button.new()
	rr_btn.text = ("🔒鎖%d條洗鍊" % lock_cnt) if lock_cnt > 0 else "全部重洗"
	rr_btn.custom_minimum_size = Vector2(130, 46)
	rr_btn.disabled = not rr_ok
	rr_btn.modulate = Color(1.0, 0.90, 0.48) if lock_cnt > 0 else Color(1, 1, 1)
	rr_btn.pressed.connect(func() -> void:
		var rres: Dictionary = GameState.apply_equipment_reroll(target_src, target_ref, forge_locked_affix_indices, rng)
		if not bool(rres.get("ok", false)):
			AudioManager.play("error")
			feedback_label.text = str(rres.get("reason", "洗鍊失敗。"))
			return
		var updated: Dictionary = rres["equipment"]
		var used_locks: int = int(rres.get("locked_count", 0))
		SaveManager.save_game()
		AudioManager.play("skill")
		feedback_label.text = "%s完成：[%s] %s（%s）" % [
			("鎖定 %d 條洗鍊" % used_locks) if used_locks > 0 else "全部重洗",
			DataDB.get_rarity_display_name(str(updated.get("rarity", "common"))),
			str(updated["name_zh"]),
			_format_affixes(updated)
		]
		_rebuild_content()
	)
	act_row.add_child(rr_btn)

	# 神聖重骰卡按鈕
	var div_btn := Button.new()
	div_btn.text = "✦神聖重骰 (%d)" % divine_cards
	div_btn.custom_minimum_size = Vector2(146, 46)
	div_btn.disabled = not div_ok
	div_btn.modulate = Color(0.54, 0.92, 1.0) if div_ok else Color(0.82, 0.86, 0.92)
	div_btn.tooltip_text = "消耗 1 張神聖卡＋%s，在 T1～T5 區間內重骰數值" % _format_cost(div_cost)
	div_btn.pressed.connect(func() -> void:
		var dres: Dictionary = GameState.apply_equipment_divine_card(target_src, target_ref, rng)
		if not bool(dres.get("ok", false)):
			AudioManager.play("error")
			feedback_label.text = str(dres.get("reason", "無法使用神聖重骰卡。"))
			return
		var updated: Dictionary = dres["equipment"]
		SaveManager.save_game()
		AudioManager.play("skill")
		feedback_label.text = "✦ 神聖重骰完成！新數值：%s" % _format_affixes(updated)
		_rebuild_content()
	)
	act_row.add_child(div_btn)

	# 昇華升階卡按鈕
	var ex_btn := Button.new()
	var ex_action_lbl: String = "⬆昇華增詞" if ex_mode == "add_affix" else ("⬆昇華升階" if ex_mode == "upgrade_tier" else "⬆昇華卡")
	ex_btn.text = "%s (%d)" % [ex_action_lbl, exalt_cards]
	ex_btn.custom_minimum_size = Vector2(146, 46)
	ex_btn.disabled = not ex_ok
	ex_btn.modulate = Color(1.0, 0.72, 0.46) if ex_ok else Color(0.82, 0.86, 0.92)
	ex_btn.tooltip_text = "消耗 1 張昇華卡＋%s：%s" % [_format_cost(ex_cost), "詞綴未滿時新增 1 條" if ex_mode == "add_affix" else "隨機 1 條詞綴提升 1 階"]
	ex_btn.pressed.connect(func() -> void:
		var eres: Dictionary = GameState.apply_equipment_exalt_card(target_src, target_ref, rng)
		if not bool(eres.get("ok", false)):
			AudioManager.play("error")
			feedback_label.text = str(eres.get("reason", "無法使用昇華升階卡。"))
			return
		var ch_af: Dictionary = eres.get("changed_affix", {})
		SaveManager.save_game()
		AudioManager.play("level_up")
		if str(eres.get("mode", "")) == "add_affix":
			feedback_label.text = "⬆ 昇華新增詞綴：%s！" % EquipmentGridUIRef.format_affix_entry(ch_af, true)
		else:
			feedback_label.text = "⬆ 昇華升階成功！T%d → T%d：%s" % [int(eres.get("old_tier", 0)), int(eres.get("new_tier", 0)), EquipmentGridUIRef.format_affix_entry(ch_af, true)]
		_rebuild_content()
	)
	act_row.add_child(ex_btn)

	# 裝備淬鍊升等（iLv +1，上限對齊目前勇者等級，保留全部詞綴／符文／灌注）
	var eq_cur_ilvl: int = max(1, int(sel_eq.get("item_level", 1)))
	var temper_cap: int = GameState.get_equipment_temper_cap()
	var temper_cost: Dictionary = GameState.get_equipment_temper_cost(sel_eq)
	var temper_ok: bool = (eq_cur_ilvl < temper_cap) and GameState.has_materials(temper_cost)
	var temper_btn := Button.new()
	temper_btn.text = ("⬆淬鍊 Lv.%d→%d" % [eq_cur_ilvl, eq_cur_ilvl + 1]) if eq_cur_ilvl < temper_cap else ("⬆淬鍊已滿 (Lv.%d)" % temper_cap)
	temper_btn.custom_minimum_size = Vector2(158, 46)
	temper_btn.disabled = not temper_ok
	temper_btn.modulate = Color(0.64, 0.98, 0.72) if temper_ok else Color(0.82, 0.86, 0.92)
	temper_btn.tooltip_text = "消耗 %s 將裝備等級 +1（重算底材基礎攻防，保留所有詞綴與符文；上限隨勇者等級提高）" % _format_cost(temper_cost)
	temper_btn.pressed.connect(func() -> void:
		var tres: Dictionary = GameState.upgrade_equipment_level(target_src, target_ref)
		if not bool(tres.get("ok", false)):
			AudioManager.play("error")
			feedback_label.text = str(tres.get("reason", "無法淬鍊升等。"))
			return
		SaveManager.save_game()
		AudioManager.play("level_up")
		var up_eq: Dictionary = tres["equipment"]
		feedback_label.text = "⬆ 淬鍊升等成功！【%s】iLv.%d → iLv.%d（消耗 %s）" % [
			str(up_eq.get("name_zh", "裝備")),
			int(tres["old_ilvl"]),
			int(tres["new_ilvl"]),
			DataDB.format_materials(tres["cost"])
		]
		_rebuild_content()
	)
	act_row.add_child(temper_btn)

	# 收藏鎖定（防誤賣／誤分解）
	var fav_btn := Button.new()
	fav_btn.text = "⭐ 已鎖定" if is_fav else "☆ 收藏鎖定"
	fav_btn.custom_minimum_size = Vector2(126, 46)
	fav_btn.modulate = Color(1.0, 0.90, 0.42) if is_fav else Color(0.86, 0.88, 0.94)
	fav_btn.tooltip_text = "開啟收藏鎖定後，此裝備不會被出售、單件分解或一鍵批次分解誤刪"
	fav_btn.pressed.connect(func() -> void:
		var fres: Dictionary = GameState.toggle_equipment_favorite(target_src, target_ref)
		if bool(fres.get("ok", false)):
			SaveManager.save_game()
			AudioManager.play("tap")
			var now_fav: bool = bool(fres.get("is_favorite", false))
			feedback_label.text = ("⭐ 已收藏鎖定【%s】（防誤賣／防誤分解）" if now_fav else "已解除【%s】的收藏鎖定。") % str(fres.get("name_zh", "裝備"))
			_rebuild_content()
	)
	act_row.add_child(fav_btn)

	if is_bag:
		var target_idx2: int = forge_selected_inv_index
		var sv_btn := Button.new()
		var sh_note: String = ("+%d碎" % int(salvage_prev["random_shards"])) if int(salvage_prev["random_shards"]) > 0 else ""
		sv_btn.text = "分解（已鎖定）" if is_fav else ("分解 (+%dG+%d石%s)" % [int(salvage_prev["gold"]), int(salvage_prev["stone_chunk"]), sh_note])
		sv_btn.custom_minimum_size = Vector2(180, 46)
		sv_btn.disabled = is_fav
		sv_btn.modulate = Color(0.80, 0.94, 1.0)
		sv_btn.pressed.connect(func() -> void:
			var sres: Dictionary = GameState.salvage_inventory_equipment(target_idx2, rng)
			if bool(sres.get("ok", false)):
				forge_locked_affix_indices.clear()
				forge_confirm_salvage_mode = ""
				SaveManager.save_game()
				AudioManager.play("build")
				feedback_label.text = "已分解【%s】，獲得：%s" % [str(sres["name_zh"]), DataDB.format_materials(sres["rewards"])]
				_rebuild_content()
		)
		act_row.add_child(sv_btn)

		var sell_btn := Button.new()
		sell_btn.text = "出售（已鎖定）" if is_fav else ("出售 (+%dG)" % sell_val)
		sell_btn.custom_minimum_size = Vector2(132, 46)
		sell_btn.disabled = is_fav
		sell_btn.pressed.connect(func() -> void:
			var gained: int = GameState.sell_inventory_equipment(target_idx2)
			if gained > 0:
				forge_locked_affix_indices.clear()
				SaveManager.save_game()
				AudioManager.play("coin")
				feedback_label.text = "已售出【%s】，獲得 %d 金幣。" % [str(sel_eq.get("name_zh", "")), gained]
				_rebuild_content()
		)
		act_row.add_child(sell_btn)
	else:
		if not socketed.is_empty():
			var rm_rune_btn := Button.new()
			rm_rune_btn.text = "拆下符文"
			rm_rune_btn.custom_minimum_size = Vector2(114, 46)
			rm_rune_btn.pressed.connect(func() -> void:
				var cnt: int = GameState.unsocket_runes_from_equipped(selected_equip_slot)
				SaveManager.save_game()
				AudioManager.play("tap")
				feedback_label.text = "已免費拆下 %d 顆符文並退回背包。" % cnt
				_rebuild_content()
			)
			act_row.add_child(rm_rune_btn)

		if socketed.size() < limit:
			var rune_inv: Dictionary = GameState.player.get("runes", {})
			var socket_row := HFlowContainer.new()
			socket_row.add_theme_constant_override("h_separation", 8)
			socket_row.add_theme_constant_override("v_separation", 6)
			dbox.add_child(socket_row)
			for rid_k: String in rune_inv.keys():
				var rune_id: String = rid_k
				if int(rune_inv[rune_id]) <= 0:
					continue
				var r_def: Dictionary = DataDB.get_rune(rune_id)
				var sbtn := Button.new()
				sbtn.text = "鑲嵌 %s" % str(r_def.get("name_zh", rune_id)).left(2)
				sbtn.custom_minimum_size = Vector2(106, 40)
				sbtn.pressed.connect(func() -> void:
					if GameState.socket_rune_into_equipped(selected_equip_slot, rune_id):
						SaveManager.save_game()
						AudioManager.play("build")
						feedback_label.text = "已將【%s】鑲嵌至 %s！" % [str(r_def.get("name_zh", rune_id)), str(slot_labels.get(selected_equip_slot, ""))]
						_rebuild_content()
				)
				socket_row.add_child(sbtn)

		var worn_note := Label.new()
		worn_note.text = "估價約 %dG（需先換下至背包才能出售或分解）" % sell_val
		worn_note.add_theme_font_size_override("font_size", 14)
		worn_note.modulate = Color(0.76, 0.78, 0.84)
		dbox.add_child(worn_note)

	# 卡片詳細消耗提示
	var card_hint := Label.new()
	card_hint.text = "✦神聖卡耗 %s｜⬆昇華卡耗 %s" % [_format_cost(div_cost), _format_cost(ex_cost)]
	card_hint.add_theme_font_size_override("font_size", 13)
	card_hint.modulate = Color(0.72, 0.78, 0.86)
	dbox.add_child(card_hint)


func _build_forge_craft_view(forge_cfg: Dictionary) -> void:
	var inf_rules: Dictionary = forge_cfg.get("infusion_rules", {})
	forge_infusion_elements = ElementInfusionRef.sanitize_elements(forge_infusion_elements)
	var sel_cnt: int = forge_infusion_elements.size()
	var fail_pct: int = int(round(ElementInfusionRef.get_fail_chance(inf_rules, sel_cnt) * 100.0))
	var ok_pct: int = 100 - fail_pct
	var per_elem: int = max(1, int(inf_rules.get("shards_per_element", 2)))
	var mats: Dictionary = GameState.player.get("materials", {})

	# ── 自由多元素碎片注入面板（0～4 種，注入越多加成越強、失敗率越高） ──
	var inf_card := PanelContainer.new()
	inf_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.84, 0.68, 0.98, 0.85), 0.86, 16, 12))
	body_container.add_child(inf_card)

	var inf_vbox := VBoxContainer.new()
	inf_vbox.add_theme_constant_override("separation", 8)
	inf_card.add_child(inf_vbox)

	var inf_hdr := Label.new()
	inf_hdr.text = "【自由元素碎片注入（可多選 0～4 種｜每種額外消耗 %d 碎）】" % per_elem
	inf_hdr.add_theme_font_size_override("font_size", 19)
	inf_hdr.modulate = Color(0.92, 0.82, 1.0)
	inf_vbox.add_child(inf_hdr)

	var chip_row := HBoxContainer.new()
	chip_row.add_theme_constant_override("separation", 10)
	inf_vbox.add_child(chip_row)

	var elem_meta := [
		["wood", "木靈碎片", Color(0.42, 0.88, 0.48)],
		["water", "水靈碎片", Color(0.40, 0.78, 1.0)],
		["fire", "火靈碎片", Color(1.0, 0.52, 0.34)],
		["earth", "土靈碎片", Color(0.94, 0.76, 0.38)]
	]
	for em: Array in elem_meta:
		var ek: String = str(em[0])
		var ename: String = str(em[1])
		var ecol: Color = em[2]
		var owned: int = int(mats.get(ek + "_shard", 0))
		var is_on: bool = forge_infusion_elements.has(ek)
		var cb := Button.new()
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 48)
		cb.text = "%s %s ×%d（持有 %d）" % ["☑" if is_on else "☐", ename.left(2) + "碎", per_elem, owned]
		var cst := StyleBoxFlat.new()
		cst.bg_color = Color(ecol.r * 0.28 + 0.06, ecol.g * 0.26 + 0.06, ecol.b * 0.26 + 0.06, 0.94) if is_on else Color(0.11, 0.10, 0.16, 0.86)
		cst.border_color = ecol if is_on else Color(0.45, 0.44, 0.50, 0.72)
		cst.set_border_width_all(3 if is_on else 1)
		cst.set_corner_radius_all(8)
		for sn: String in ["normal", "hover", "pressed", "focus"]:
			cb.add_theme_stylebox_override(sn, cst)
		cb.pressed.connect(func() -> void:
			AudioManager.play("tap")
			if forge_infusion_elements.has(ek):
				forge_infusion_elements.erase(ek)
			else:
				forge_infusion_elements.append(ek)
			_rebuild_content()
		)
		chip_row.add_child(cb)

	var inf_desc := Label.new()
	inf_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inf_desc.add_theme_font_size_override("font_size", 16)
	if sel_cnt == 0:
		inf_desc.text = "未注入碎片：穩定鍛造（成功率 100%）。勾選碎片可注入武器元素傷／防具抗性／飾品對應功能！"
		inf_desc.modulate = Color(0.76, 0.96, 0.80)
	else:
		var ck: String = str(sel_cnt)
		var wd_pct: int = int(round(float((inf_rules.get("weapon_elem_dmg_by_count", {}) as Dictionary).get(ck, 0.10)) * 100.0))
		var ar_pct: int = int(round(float((inf_rules.get("armor_res_by_count", {}) as Dictionary).get(ck, 0.12)) * 100.0))
		inf_desc.text = "已注入 %d 種｜成功率 %d%%（失敗率 %d%%，失敗退回 50%% 石材）\n武器：各元素傷 +%d%%｜防具：各元素抗性 +%d%%｜飾品：附對應回血／回魔／暴率／減傷" % [sel_cnt, ok_pct, fail_pct, wd_pct, ar_pct]
		inf_desc.modulate = Color(0.98, 0.88, 0.44) if fail_pct <= 30 else Color(1.0, 0.56, 0.48)
	inf_vbox.add_child(inf_desc)

	var craft_header := Label.new()
	craft_header.text = "【鍛造隨機詞綴裝備（成品自動選取｜目前成功率 %d%%）】" % ok_pct
	craft_header.add_theme_font_size_override("font_size", 20)
	craft_header.modulate = Color(1.0, 0.90, 0.62)
	body_container.add_child(craft_header)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	body_container.add_child(grid)

	for r_var: Variant in forge_cfg.get("craft_recipes", []):
		var r: Dictionary = r_var
		var base_cost_disc: Dictionary = GameState.get_discounted_cost(r.get("cost", {}), "forge_discount")
		var total_cost: Dictionary = ElementInfusionRef.build_total_cost(base_cost_disc, inf_rules, forge_infusion_elements)
		var base_def: Dictionary = DataDB.get_item(str(r.get("base_item_id", "element_blade")))
		var r_slot: String = str(base_def.get("slot", "weapon"))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.76, 0.64, 0.44, 0.78), 0.78, 14, 12))
		grid.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var r_tex: Texture2D = SpriteLibraryRef.get_item_icon(base_def)
		if r_tex != null:
			var ir := TextureRect.new()
			ir.texture = r_tex
			ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ir.custom_minimum_size = Vector2(52, 52)
			row.add_child(ir)

		var lbl := Label.new()
		lbl.text = "%s\n消耗：%s" % [str(r.get("name_zh", "")), _format_cost(total_cost)]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lbl)

		var btn := Button.new()
		btn.text = ("鍛造\n%d%%" % ok_pct) if sel_cnt > 0 else "鍛造"
		btn.custom_minimum_size = Vector2(106, 54)
		btn.disabled = not GameState.has_materials(total_cost)
		btn.modulate = Color(1.0, 0.88, 0.48) if sel_cnt > 0 else Color(1, 1, 1)
		btn.pressed.connect(func() -> void:
			if not GameState.spend_materials(total_cost):
				return
			var env_bonus: float = EnvCalcRef.new(DataDB.realm_rules).get_rarity_bonus(GameState.homeland.get("computed_env_weights", {}))
			var craft_ilvl: int = max(1, int(GameState.player.get("level", 1)))
			var raw_eq: Dictionary = loot_gen.generate_equipment(str(r.get("base_item_id", "element_blade")), env_bonus, rng, "", craft_ilvl)
			var inf_res: Dictionary = ElementInfusionRef.resolve_craft_attempt(raw_eq, r_slot, inf_rules, forge_infusion_elements, base_cost_disc, rng)
			if not bool(inf_res.get("success", false)):
				var refund: Dictionary = inf_res.get("refund", {})
				for rk_v: Variant in refund.keys():
					GameState.add_material(str(rk_v), int(refund[rk_v]))
				SaveManager.save_game()
				AudioManager.play("error")
				var fail_msg: String = "鍛造失敗！多元素失控碎裂（失敗率 %d%%）%s" % [
					fail_pct,
					("，退回：%s" % DataDB.format_materials(refund)) if not refund.is_empty() else ""
				]
				feedback_label.text = fail_msg
				message_emitted.emit(fail_msg)
				_rebuild_content()
				return
			var eq: Dictionary = inf_res["equipment"]
			var inv: Array = GameState.player.get("inventory_equipment", [])
			inv.append(eq)
			GameState.player["inventory_equipment"] = inv
			GameState.record_stat("forge_actions", 1)
			forge_subtab = "bag"
			forge_selected_source = "inventory"
			forge_selected_inv_index = inv.size() - 1
			forge_locked_affix_indices.clear()
			SaveManager.save_game()
			AudioManager.play("build")
			var r_name: String = DataDB.get_rarity_display_name(str(eq.get("rarity", "common")))
			var msg: String = "鍛造成功：[Lv.%d %s] %s（已於右側顯示詳情）" % [craft_ilvl, r_name, str(eq["name_zh"])]
			feedback_label.text = msg
			message_emitted.emit(msg)
			_rebuild_content()
		)
		row.add_child(btn)


func _build_residents() -> void:
	var unlocked: Array = GameState.player.get("residents", [])
	var cap: int = GameState.get_housing_capacity()
	var houses: int = GameState.count_homeland_building("citizen_house")
	var pros: Dictionary = GameState.compute_homeland_prosperity()

	var summary := Label.new()
	summary.text = (
		"村莊繁榮度：%d（%s）｜ 裝飾 %d・道路 %d・建築 %d\n"
		+ "目前居民：%d 位 ／ 村莊床位：%d（已建市民房屋 %d 座，每座 +3 床位）\n"
		+ "已入住居民會在道路漫步並提供家園生活加成，亦可派遣執行物資委託！"
	) % [
		int(pros["score"]), str(pros["rank_zh"]),
		int(pros["decor_count"]), int(pros["road_count"]), int(pros["building_count"]),
		unlocked.size(), cap, houses
	]
	summary.add_theme_font_size_override("font_size", 19)
	summary.modulate = Color(1.0, 0.92, 0.62)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_container.add_child(summary)

	# ── 村莊委託派遣面板 ──
	var exp_card := PanelContainer.new()
	exp_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.54, 0.86, 0.94, 0.78), 0.78, 16, 12))
	body_container.add_child(exp_card)
	var exp_vbox := VBoxContainer.new()
	exp_vbox.add_theme_constant_override("separation", 8)
	exp_card.add_child(exp_vbox)

	var exp_hdr := Label.new()
	exp_hdr.text = "【村莊委託派遣（打怪推進進度或小額金幣加速）】"
	exp_hdr.add_theme_font_size_override("font_size", 21)
	exp_hdr.modulate = Color(0.84, 0.96, 1.0)
	exp_vbox.add_child(exp_hdr)

	var active_exp: Dictionary = GameState.homeland.get("expedition", {})
	if not active_exp.is_empty():
		var edef: Dictionary = DataDB.get_expedition(str(active_exp.get("id", "")))
		var prog: int = int(active_exp.get("progress", 0))
		var req: int = max(1, int(active_exp.get("required", 1)))
		var ready: bool = prog >= req
		var erow := HBoxContainer.new()
		erow.add_theme_constant_override("separation", 12)
		exp_vbox.add_child(erow)
		var elbl := Label.new()
		elbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		elbl.add_theme_font_size_override("font_size", 19)
		elbl.text = "進行中：【%s】（進度 %d / %d 場戰鬥）%s" % [
			str(edef.get("name_zh", "")), prog, req,
			"　★ 已完成可領取！" if ready else ""
		]
		erow.add_child(elbl)

		if ready:
			var claim_btn := Button.new()
			claim_btn.text = "領取報酬！"
			claim_btn.custom_minimum_size = Vector2(150, 48)
			claim_btn.modulate = Color(1.0, 0.90, 0.45)
			claim_btn.pressed.connect(func() -> void:
				var cres: Dictionary = GameState.claim_expedition(false, rng)
				if bool(cres.get("ok", false)):
					SaveManager.save_game()
					AudioManager.play("chest")
					feedback_label.text = "委託【%s】完成！獲得：%s" % [str(cres["name_zh"]), DataDB.format_materials(cres["rewards"])]
					message_emitted.emit(feedback_label.text)
					_rebuild_content()
			)
			erow.add_child(claim_btn)
		else:
			var sp_cost: int = GameState.get_expedition_speedup_cost()
			var sp_btn := Button.new()
			sp_btn.text = "加速領取(%dG)" % sp_cost
			sp_btn.custom_minimum_size = Vector2(170, 48)
			sp_btn.disabled = int(GameState.player.get("materials", {}).get("gold", 0)) < sp_cost
			sp_btn.pressed.connect(func() -> void:
				var cres: Dictionary = GameState.claim_expedition(true, rng)
				if bool(cres.get("ok", false)):
					SaveManager.save_game()
					AudioManager.play("chest")
					feedback_label.text = "加速完成委託【%s】！獲得：%s" % [str(cres["name_zh"]), DataDB.format_materials(cres["rewards"])]
					message_emitted.emit(feedback_label.text)
					_rebuild_content()
			)
			erow.add_child(sp_btn)
	else:
		for e_var: Variant in DataDB.get_all_expeditions():
			var ed: Dictionary = e_var
			var eid: String = str(ed.get("id", ""))
			var erow := HBoxContainer.new()
			erow.add_theme_constant_override("separation", 12)
			exp_vbox.add_child(erow)
			var elbl := Label.new()
			elbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			elbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			elbl.add_theme_font_size_override("font_size", 18)
			elbl.text = "%s — %s" % [str(ed.get("name_zh", eid)), str(ed.get("desc", ""))]
			erow.add_child(elbl)
			var go_b := Button.new()
			go_b.text = "派遣"
			go_b.custom_minimum_size = Vector2(110, 44)
			go_b.pressed.connect(func() -> void:
				if GameState.start_expedition(eid):
					SaveManager.save_game()
					AudioManager.play("door")
					feedback_label.text = "已派遣居民執行【%s】！" % str(ed.get("name_zh", eid))
					_rebuild_content()
			)
			erow.add_child(go_b)

	for r_var: Variant in DataDB.get_all_residents():
		var r: Dictionary = r_var
		var rid: String = str(r.get("id", ""))
		var req_floor: int = int(r.get("unlock_floor", 0))
		var joined: bool = unlocked.has(rid)
		var perk: Dictionary = r.get("perk", {})
		var perk_txt: String = str(perk.get("label_zh", ""))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(
			Color(0.95, 0.80, 0.45, 0.72) if joined else Color(0.45, 0.48, 0.56, 0.50),
			0.70, 16, 10
		))
		body_container.add_child(card)
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 18)
		var cond: String = "初始居民" if req_floor <= 0 else ("主塔 %dF 招募" % req_floor)
		var perk_line: String = ("\n★ 職能加成：%s%s" % [perk_txt, "（生效中）" if joined else "（招募後啟用）"]) if not perk_txt.is_empty() else ""
		lbl.text = "%s 【%s — %s】（%s）%s\n%s" % [
			"★ 已入住" if joined else "○ 待招募",
			str(r.get("name_zh", rid)),
			str(r.get("role_zh", "")),
			cond,
			perk_line,
			str(r.get("desc", ""))
		]
		lbl.modulate = Color(0.98, 0.96, 0.88) if joined else Color(0.68, 0.70, 0.76)
		card.add_child(lbl)


func _build_codex() -> void:
	# 0. 冒險生涯統計與圖鑑蒐集進度總覽
	var bsum: Dictionary = GameState.get_bestiary_summary()
	var sl: Dictionary = GameState.player.get("stats_log", {})
	var career_card := PanelContainer.new()
	career_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.95, 0.80, 0.40, 0.85), 0.84, 16, 12))
	body_container.add_child(career_card)
	var career_lbl := Label.new()
	career_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	career_lbl.add_theme_font_size_override("font_size", 18)
	career_lbl.modulate = Color(1.0, 0.94, 0.72)
	var nm_tag: String = "（🔥惡夢已解鎖）" if GameState.is_tower_nightmare_unlocked() else ""
	career_lbl.text = (
		"【冒險生涯總覽】\n"
		+ "累計擊殺：%d 隻｜怪物圖鑑解鎖：%d / %d 種（★精通 ≥10 殺：%d 種）\n"
		+ "主塔最高層：%dF%s｜最高秘境層數：%dF\n"
		+ "主塔掃蕩：%d 次｜秘境奇遇：%d 次｜鐵匠打造／洗鍊：%d 次"
	) % [
		int(sl.get("total_kills", 0)),
		int(bsum.get("discovered", 0)),
		int(bsum.get("total_species", DataDB.enemies_by_id.size())),
		int(bsum.get("mastered", 0)),
		int(GameState.tower.get("unlocked_max_floor", 1)),
		nm_tag,
		int(GameState.player.get("best_realm_floor", 0)),
		int(sl.get("quick_sweeps", 0)),
		int(sl.get("realm_events_resolved", 0)),
		int(sl.get("forge_actions", 0))
	]
	career_card.add_child(career_lbl)

	# 0.5 隨機秘境歷史戰績（個人最佳＋最近 5 場）
	var rrec: Dictionary = GameState.player.get("realm_records", {})
	var recent_runs: Array = rrec.get("recent_runs", [])
	var rrec_card := PanelContainer.new()
	rrec_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.68, 0.58, 0.96, 0.80), 0.78, 16, 10))
	body_container.add_child(rrec_card)
	var rrec_lines: PackedStringArray = [
		"【隨機秘境歷史戰績】場次：%d（通關 %d｜撤退 %d｜陣亡 %d）｜最高 %dF｜單場最多擊殺 %d｜單場最多小黃王 %d" % [
			int(rrec.get("total_runs", 0)),
			int(rrec.get("clears", 0)),
			int(rrec.get("retreats", 0)),
			int(rrec.get("deaths", 0)),
			max(int(rrec.get("best_floor", 0)), int(GameState.player.get("best_realm_floor", 0))),
			int(rrec.get("most_kills_in_run", 0)),
			int(rrec.get("most_gold_bosses_in_run", 0))
		]
	]
	if recent_runs.is_empty():
		rrec_lines.append("尚無秘境出征紀錄（進入隨機秘境並結算後自動記錄最近 5 場戰報）。")
	else:
		var exit_map := {"clear": "🏆通關", "retreat": "🏃撤退", "death": "💀陣亡"}
		for ri in range(recent_runs.size()):
			var run_v: Variant = recent_runs[ri]
			if typeof(run_v) != TYPE_DICTIONARY:
				continue
			var rd: Dictionary = run_v
			var mods_a: Array = rd.get("mods", [])
			var mod_sfx: String = ("｜詞條:%s" % "、".join(PackedStringArray(mods_a))) if not mods_a.is_empty() else ""
			rrec_lines.append("  #%d %s %dF｜殺 %d（菁英%d／黃王%d）｜事件 %d｜帶回裝 %d｜星鑽+%d%s" % [
				ri + 1,
				str(exit_map.get(str(rd.get("exit_type", "")), "結算")),
				int(rd.get("max_floor", 1)),
				int(rd.get("kills", 0)),
				int(rd.get("elites", 0)),
				int(rd.get("gold_bosses", 0)),
				int(rd.get("events", 0)),
				int(rd.get("kept_equip", 0)),
				int(rd.get("gems", 0)),
				mod_sfx
			])
	var rrec_lbl := Label.new()
	rrec_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rrec_lbl.add_theme_font_size_override("font_size", 16)
	rrec_lbl.modulate = Color(0.92, 0.90, 1.0)
	rrec_lbl.text = "\n".join(rrec_lines)
	rrec_card.add_child(rrec_lbl)

	# 1. 裝備套裝共鳴圖鑑
	var s_hdr := Label.new()
	s_hdr.text = "\n【裝備套裝共鳴（7 套雙件組合，可混搭觸發雙套裝，支援翠綠套裝獨立詞綴）】"
	s_hdr.add_theme_font_size_override("font_size", 22)
	s_hdr.modulate = Color(1.0, 0.90, 0.56)
	body_container.add_child(s_hdr)

	for s_entry: Dictionary in GameState.get_active_equipment_sets():
		var sd: Dictionary = s_entry["def"]
		var is_act: bool = bool(s_entry["active"])
		var item_names: PackedStringArray = []
		for iid_v: Variant in sd.get("item_ids", []):
			item_names.append(str(DataDB.get_item(str(iid_v)).get("name_zh", str(iid_v))))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(
			Color(1.0, 0.86, 0.36, 0.88) if is_act else Color(0.50, 0.56, 0.64, 0.60),
			0.75, 16, 10
		))
		body_container.add_child(card)
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.text = "%s【%s】（%d / %d）｜部件：%s\n效果：%s" % [
			"★ 已啟動 " if is_act else "○ ",
			str(sd.get("name_zh", "")),
			int(s_entry["count"]), int(s_entry["required"]),
			" ＋ ".join(item_names),
			str(sd.get("desc", ""))
		]
		lbl.modulate = Color(1.0, 0.94, 0.68) if is_act else Color(0.86, 0.88, 0.92)
		card.add_child(lbl)

	# 2. 怪物弱點、狩獵統計與逆向掉落提示圖鑑
	var e_hdr := Label.new()
	e_hdr.text = "\n【怪物狩獵圖鑑（已解鎖 %d/%d｜★精通 %d｜屬性・弱點・秘境逆向掉落）】" % [
		int(bsum.get("discovered", 0)),
		int(bsum.get("total_species", DataDB.enemies_by_id.size())),
		int(bsum.get("mastered", 0))
	]
	e_hdr.add_theme_font_size_override("font_size", 22)
	e_hdr.modulate = Color(1.0, 0.90, 0.56)
	body_container.add_child(e_hdr)

	var elem_map: Dictionary = DataDB.realm_rules.get("reverse_drop", {}).get("element_material_map", {})
	for eid_v: Variant in DataDB.enemies_by_id.keys():
		var eid_s: String = str(eid_v)
		var ed: Dictionary = DataDB.enemies_by_id[eid_v]
		var elem_id: String = str(ed.get("element", "physical"))
		var el_def: Dictionary = DataDB.get_element(elem_id)
		var weak_names: PackedStringArray = []
		for w_v: Variant in el_def.get("weak_to", []):
			weak_names.append(DataDB.get_element_display_name(str(w_v)))
		var ex_mat: String = str(DataDB.get_item(str(elem_map.get(elem_id, ""))).get("name_zh", "無")) if elem_map.has(elem_id) else "無"
		var kill_cnt: int = GameState.get_enemy_kill_count(eid_s)
		var badge_txt: String = "★精通(%d殺)" % kill_cnt if kill_cnt >= 10 else ("✓已遭遇(%d殺)" % kill_cnt if kill_cnt >= 1 else "？未遭遇")
		var p2_raw: Variant = ed.get("phase2", null)
		var p2_note: String = ("｜🔥二階：%s" % str((p2_raw as Dictionary).get("title_zh", "狂暴"))) if typeof(p2_raw) == TYPE_DICTIONARY else ""
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(str(el_def.get("color_hex", "#90A4AE"))), 0.65, 14, 8))
		body_container.add_child(row)
		var st: Dictionary = ed.get("stats", {})
		var elbl := Label.new()
		elbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		elbl.add_theme_font_size_override("font_size", 17)
		elbl.text = "[%s] %s%s [%s] — HP %d／攻 %d／防 %d｜弱點：%s｜秘境排除：%s%s" % [
			badge_txt,
			"★頭目 " if bool(ed.get("is_boss", false)) else "",
			str(ed.get("name_zh", eid_s)),
			DataDB.get_element_display_name(elem_id),
			int(st.get("max_hp", 0)), int(st.get("atk", 0)), int(st.get("def", 0)),
			"/".join(weak_names) if not weak_names.is_empty() else "無",
			ex_mat,
			p2_note
		]
		elbl.modulate = Color(1.0, 0.92, 0.56) if kill_cnt >= 10 else (Color(0.94, 0.96, 0.98) if kill_cnt >= 1 else Color(0.74, 0.78, 0.84))
		row.add_child(elbl)

	# 3. 遺物圖鑑
	var r_hdr := Label.new()
	r_hdr.text = "\n【全局遺物（固定主塔主題 Boss 掉落）】"
	r_hdr.add_theme_font_size_override("font_size", 22)
	r_hdr.modulate = Color(1.0, 0.90, 0.56)
	body_container.add_child(r_hdr)
	var owned_relics: Array = GameState.player.get("relics", [])
	for rid_v: Variant in DataDB.relics_by_id.keys():
		var rd: Dictionary = DataDB.get_relic(str(rid_v))
		var owned: bool = owned_relics.has(str(rid_v))
		var rlbl := Label.new()
		rlbl.text = "%s %s — %s" % ["★ 已獲得" if owned else "○ 未解鎖", str(rd.get("name_zh", str(rid_v))), str(rd.get("desc", ""))]
		rlbl.modulate = Color(1.0, 0.92, 0.48) if owned else Color(0.68, 0.72, 0.78)
		rlbl.add_theme_font_size_override("font_size", 18)
		body_container.add_child(rlbl)


func _build_rune_section() -> void:
	var r_header := Label.new()
	r_header.text = "\n【符文製作與快速鑲嵌（已穿戴裝備）】"
	r_header.add_theme_font_size_override("font_size", 22)
	r_header.modulate = Color(1.0, 0.90, 0.62)
	body_container.add_child(r_header)

	var rune_inv: Dictionary = GameState.player.get("runes", {})
	var craft_row := HFlowContainer.new()
	craft_row.add_theme_constant_override("h_separation", 10)
	craft_row.add_theme_constant_override("v_separation", 10)
	body_container.add_child(craft_row)

	for rid_k: String in DataDB.runes_by_id.keys():
		var rid: String = rid_k
		var r_def: Dictionary = DataDB.get_rune(rid)
		var r_cost: Dictionary = r_def.get("craft_cost", {})
		var cbtn := Button.new()
		cbtn.text = "製 %s (持:%d)\n%s" % [str(r_def.get("name_zh", rid)), int(rune_inv.get(rid, 0)), _format_cost(r_cost)]
		cbtn.custom_minimum_size = Vector2(248, 66)
		cbtn.disabled = not GameState.has_materials(r_cost)
		cbtn.pressed.connect(func() -> void:
			if GameState.spend_materials(r_cost):
				GameState.add_rune(rid, 1)
				SaveManager.save_game()
				AudioManager.play("build")
				feedback_label.text = "已製作符文【%s】（%s）" % [str(r_def.get("name_zh", rid)), str(r_def.get("desc", ""))]
				_rebuild_content()
		)
		craft_row.add_child(cbtn)

	var equip: Dictionary = GameState.player.get("equipment", {})
	var slot_labels := {"weapon": "武器", "armor": "防具", "accessory_1": "飾品1", "accessory_2": "飾品2"}
	for sk: String in ["weapon", "armor", "accessory_1", "accessory_2"]:
		var slot_key: String = sk
		var eq_var: Variant = equip.get(slot_key, null)
		if typeof(eq_var) != TYPE_DICTIONARY:
			continue
		var eq: Dictionary = eq_var
		var socketed: Array = eq.get("socketed_runes", [])
		var limit: int = DataDB.get_socket_limit(str(eq.get("rarity", "common")))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 6)
		body_container.add_child(row)

		var s_names: PackedStringArray = []
		for sid_var: Variant in socketed:
			s_names.append(str(DataDB.get_rune(str(sid_var)).get("name_zh", str(sid_var))))
		var lbl := Label.new()
		lbl.text = "%s：%s（插槽 %d/%d：%s）" % [slot_labels[slot_key], str(eq.get("name_zh", "")), socketed.size(), limit, "、".join(s_names) if not s_names.is_empty() else "空"]
		lbl.custom_minimum_size = Vector2(460, 0)
		lbl.add_theme_font_size_override("font_size", 19)
		row.add_child(lbl)

		if socketed.size() < limit:
			for rid_k: String in rune_inv.keys():
				var rid: String = rid_k
				if int(rune_inv[rid]) <= 0:
					continue
				var r_def: Dictionary = DataDB.get_rune(rid)
				var sbtn := Button.new()
				sbtn.text = "嵌 %s" % str(r_def.get("name_zh", rid)).left(2)
				sbtn.custom_minimum_size = Vector2(96, 42)
				sbtn.pressed.connect(func() -> void:
					if GameState.socket_rune_into_equipped(slot_key, rid):
						SaveManager.save_game()
						AudioManager.play("build")
						feedback_label.text = "已將【%s】鑲嵌至 %s！" % [str(r_def.get("name_zh", rid)), slot_labels[slot_key]]
						_rebuild_content()
				)
				row.add_child(sbtn)

		if not socketed.is_empty():
			var ubtn := Button.new()
			ubtn.text = "拆下符文"
			ubtn.custom_minimum_size = Vector2(110, 42)
			ubtn.pressed.connect(func() -> void:
				var removed: int = GameState.unsocket_runes_from_equipped(slot_key)
				SaveManager.save_game()
				AudioManager.play("tap")
				feedback_label.text = "已免費拆下 %d 顆符文並退回背包。" % removed
				_rebuild_content()
			)
			row.add_child(ubtn)


func _build_alchemy() -> void:
	_add_resource_strip()
	var bonus_ch: float = GameState.get_resident_perk_value("alchemy_bonus_chance")
	if bonus_ch > 0.0:
		var perk_l := Label.new()
		perk_l.text = "★ 草藥學徒莉娜協助中：煉製時有 %.0f%% 機率額外多產 1 瓶！" % (bonus_ch * 100.0)
		perk_l.add_theme_font_size_override("font_size", 17)
		perk_l.modulate = Color(0.72, 0.98, 0.72)
		body_container.add_child(perk_l)
	var cons: Dictionary = GameState.player.get("consumables", {})
	for r_var: Variant in DataDB.recipes_data.get("alchemy", []):
		var r: Dictionary = r_var
		var cost: Dictionary = r.get("cost", {})
		var out_id: String = str(r.get("output_id", ""))
		var have: int = int(cons.get(out_id, 0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		body_container.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s（持有：%d｜消耗：%s）" % [str(r.get("name_zh", "")), have, _format_cost(cost)]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 20)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lbl)

		var btn := Button.new()
		btn.text = "煉製"
		btn.custom_minimum_size = Vector2(130, 52)
		btn.disabled = not GameState.has_materials(cost)
		btn.pressed.connect(func() -> void:
			if not GameState.spend_materials(cost):
				return
			var made_amt: int = int(r.get("amount", 1))
			var extra: bool = (bonus_ch > 0.0 and rng.randf() < bonus_ch)
			if extra:
				made_amt += 1
			GameState.add_consumable(out_id, made_amt)
			SaveManager.save_game()
			AudioManager.play("heal")
			feedback_label.text = "煉製成功：%s ×%d%s" % [str(r.get("name_zh", "")), made_amt, "（莉娜大成功＋1！）" if extra else ""]
			_rebuild_content()
		)
		row.add_child(btn)


func _build_shop() -> void:
	_add_resource_strip()
	var sell_bonus: float = GameState.get_resident_perk_value("shop_sell_bonus")
	if sell_bonus > 0.0:
		var perk_s := Label.new()
		perk_s.text = "★ 穹岩長老石叔協助中：出售材料與裝備價格 +%.0f%%" % (sell_bonus * 100.0)
		perk_s.add_theme_font_size_override("font_size", 17)
		perk_s.modulate = Color(1.0, 0.90, 0.48)
		body_container.add_child(perk_s)
	var shop_cfg: Dictionary = DataDB.recipes_data.get("shop", {})
	var buy_h := Label.new()
	buy_h.text = "【購買補給與鑰匙】"
	buy_h.add_theme_font_size_override("font_size", 23)
	buy_h.modulate = Color(1.0, 0.90, 0.62)
	body_container.add_child(buy_h)

	var cons: Dictionary = GameState.player.get("consumables", {})
	var keys_dict: Dictionary = GameState.player.get("keys", {})
	for b_var: Variant in shop_cfg.get("buy", []):
		var b: Dictionary = b_var
		var gold_cost: int = int(b.get("gold_cost", 10))
		var out_type: String = str(b.get("output_type", ""))
		var out_id: String = str(b.get("output_id", "key_gold"))
		var have: int = int(keys_dict.get(out_id, 0)) if out_type == "key" else int(cons.get(out_id, 0))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		body_container.add_child(row)
		var lbl := Label.new()
		lbl.text = "%s（%d 金幣｜目前持有：%d）" % [str(b.get("name_zh", "")), gold_cost, have]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 20)
		row.add_child(lbl)
		var btn := Button.new()
		btn.text = "購買"
		btn.custom_minimum_size = Vector2(124, 48)
		btn.disabled = int(GameState.player.get("materials", {}).get("gold", 0)) < gold_cost
		btn.pressed.connect(func() -> void:
			if not GameState.spend_materials({"gold": gold_cost}):
				return
			if out_type == "key":
				GameState.add_key(out_id, int(b.get("amount", 1)))
			else:
				GameState.add_consumable(out_id, int(b.get("amount", 1)))
			SaveManager.save_game()
			AudioManager.play("coin")
			feedback_label.text = "已購買：%s" % str(b.get("name_zh", ""))
			_rebuild_content()
		)
		row.add_child(btn)

	var sell_h := Label.new()
	sell_h.text = "\n【出售多餘材料換金幣】"
	sell_h.add_theme_font_size_override("font_size", 23)
	sell_h.modulate = Color(1.0, 0.90, 0.62)
	body_container.add_child(sell_h)

	for s_var: Variant in shop_cfg.get("sell_materials", []):
		var s: Dictionary = s_var
		var iid: String = str(s.get("item_id", ""))
		var have: int = int(GameState.player.get("materials", {}).get(iid, 0))
		var val: int = GameState.get_material_sell_value_with_perks(int(s.get("gold_value", 5)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		body_container.add_child(row)
		var lbl := Label.new()
		lbl.text = "%s（持有：%d｜單價：%d 金幣）" % [str(s.get("name_zh", iid)), have, val]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 20)
		row.add_child(lbl)

		var btn1 := Button.new()
		btn1.text = "賣出 1 個"
		btn1.custom_minimum_size = Vector2(126, 46)
		btn1.disabled = have <= 0
		btn1.pressed.connect(func() -> void:
			if GameState.spend_materials({iid: 1}):
				GameState.add_material("gold", val)
				SaveManager.save_game()
				AudioManager.play("coin")
				feedback_label.text = "已售出 1 個 %s，獲得 %d 金幣。" % [str(DataDB.get_item(iid).get("name_zh", iid)), val]
				_rebuild_content()
		)
		row.add_child(btn1)

		var btn5 := Button.new()
		btn5.text = "賣出 5 個"
		btn5.custom_minimum_size = Vector2(126, 46)
		btn5.disabled = have < 5
		btn5.pressed.connect(func() -> void:
			if GameState.spend_materials({iid: 5}):
				GameState.add_material("gold", val * 5)
				SaveManager.save_game()
				AudioManager.play("coin")
				feedback_label.text = "已售出 5 個 %s，獲得 %d 金幣。" % [str(DataDB.get_item(iid).get("name_zh", iid)), val * 5]
				_rebuild_content()
		)
		row.add_child(btn5)


func _build_talent_tree() -> void:
	var tc := TalentCalcRef.new(DataDB.talent_tree_data)
	var allocated: Array = GameState.player.get("allocated_talents", [])
	var lvl: int = int(GameState.player.get("level", 1))
	var remain: int = tc.get_remaining_points(lvl, allocated)
	var total_nodes: int = (DataDB.talent_tree_data.get("nodes", []) as Array).size()

	# ── 頂部雙子分頁切換列（一打開就直達 53 節點跨界星盤，免向下捲動） ──
	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	body_container.add_child(sub_row)

	var tab_specs: Array[Array] = [
		["tree", "🌟 交聯天賦星盤（%d 點｜剩 %d 點）" % [total_nodes, remain]],
		["skills", "⚔ 技能配置・流派預設・遺物"]
	]
	for spec: Array in tab_specs:
		var t_id: String = str(spec[0])
		var btn := Button.new()
		btn.text = str(spec[1])
		btn.custom_minimum_size = Vector2(300, 48)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if talent_subtab == t_id:
			btn.modulate = Color(1.0, 0.90, 0.48)
		btn.pressed.connect(func() -> void:
			talent_subtab = t_id
			AudioManager.play("tap")
			_rebuild_content()
		)
		sub_row.add_child(btn)

	if talent_subtab == "tree":
		_build_talent_tree_canvas_view(tc, allocated, lvl, remain)
	else:
		_build_talent_skills_and_presets_view(tc)


func _build_talent_tree_canvas_view(tc: TalentCalcRef, allocated: Array, lvl: int, remain: int) -> void:
	var bonus: Dictionary = tc.compute_bonuses(allocated)
	var active_ks: Array[Dictionary] = tc.get_active_keystones(allocated)
	var ks_names: PackedStringArray = []
	for kd: Dictionary in active_ks:
		ks_names.append(str(kd.get("name_zh", "")).replace("核心：", ""))
	var ks_summary: String = ("已啟動核心：" + "、".join(ks_names)) if not ks_names.is_empty() else "已啟動核心：無（外環與四跨界橋共 9 個核心可自由組合）"

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	body_container.add_child(top)

	var hp_reg_txt: String = "禁回" if int(bonus.get("disable_hp_regen", 0)) > 0 else ("+%d" % int(bonus.get("hp_regen_per_turn", 0)))
	var special_parts: PackedStringArray = []
	if float(bonus.get("double_strike_bonus", 0.0)) > 0.0:
		special_parts.append("連擊+%.0f%%" % (float(bonus["double_strike_bonus"]) * 100.0))
	if float(bonus.get("thorns_reflect_ratio", 0.0)) > 0.0:
		special_parts.append("反傷%.0f%%" % (float(bonus["thorns_reflect_ratio"]) * 100.0))
	if float(bonus.get("dodge_counter_ratio", 0.0)) > 0.0:
		special_parts.append("閃避反擊%.0f%%" % (float(bonus["dodge_counter_ratio"]) * 100.0))
	if int(bonus.get("crit_shield_gain", 0)) > 0:
		special_parts.append("暴盾+%d" % int(bonus["crit_shield_gain"]))
	if int(bonus.get("shield_on_defend", 0)) > 0:
		special_parts.append("防盾+%d" % int(bonus["shield_on_defend"]))
	if float(bonus.get("status_damage_bonus", 0.0)) > 0.0:
		special_parts.append("異常增傷+%.0f%%" % (float(bonus["status_damage_bonus"]) * 100.0))
	if int(bonus.get("skill_mp_discount", 0)) > 0:
		special_parts.append("技耗-%dMP" % int(bonus["skill_mp_discount"]))
	if int(bonus.get("cannot_be_dodged", 0)) > 0:
		special_parts.append("必中")
	if int(bonus.get("disable_crit", 0)) > 0:
		special_parts.append("禁暴")
	var special_line: String = ("｜特技：" + " ".join(special_parts)) if not special_parts.is_empty() else ""

	var tier_alloc: Dictionary = tc.get_tier_counts(allocated)
	var stat_lbl := Label.new()
	stat_lbl.text = (
		"Lv.%d｜剩餘：%d 點（已配 %d：小%d・中%d・大%d）｜力+%d 敏+%d 智+%d 體+%d｜攻+%d 防+%d HP+%d MP+%d 速+%d｜回血%s 回魔+%d\n"
		+ "%s%s"
	) % [
		lvl, remain, allocated.size(),
		int(tier_alloc.get("minor", 0)), int(tier_alloc.get("notable", 0)), int(tier_alloc.get("keystone", 0)),
		int(bonus.get("str", 0)), int(bonus.get("agi", 0)), int(bonus.get("int", 0)), int(bonus.get("vit", 0)),
		int(bonus["atk"]), int(bonus["def"]), int(bonus["max_hp"]), int(bonus["max_mp"]), int(bonus["speed"]),
		hp_reg_txt, int(bonus.get("mp_regen_per_turn", 0)),
		ks_summary, special_line
	]
	stat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_lbl.add_theme_font_size_override("font_size", 16)
	stat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(stat_lbl)

	var reset_btn := Button.new()
	reset_btn.text = "免費重置"
	reset_btn.custom_minimum_size = Vector2(126, 46)
	reset_btn.pressed.connect(func() -> void:
		GameState.reset_talents()
		selected_talent_node_id = ""
		SaveManager.save_game()
		AudioManager.play("tap")
		feedback_label.text = "已免費重置全部天賦點。"
		_rebuild_content()
	)
	top.add_child(reset_btn)

	# ── 分支篩選高亮列 ＋ 畫布縮放快捷控制列 ──
	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 8)
	body_container.add_child(ctrl_row)

	var filter_specs: Array[Array] = [
		["all", "全部"],
		["berserk", "狂戰"],
		["bastion", "磐石"],
		["shadow", "迅影"],
		["arcane", "秘法"],
		["hybrid", "✦跨界橋"]
	]
	for fspec: Array in filter_specs:
		var fid: String = str(fspec[0])
		var fbtn := Button.new()
		fbtn.text = str(fspec[1])
		fbtn.custom_minimum_size = Vector2(96 if fid == "hybrid" else 76, 38)
		if talent_branch_filter == fid:
			fbtn.modulate = Color(1.0, 0.90, 0.45)
		fbtn.pressed.connect(func() -> void:
			talent_branch_filter = fid
			AudioManager.play("tap")
			_rebuild_content()
		)
		ctrl_row.add_child(fbtn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_row.add_child(spacer)

	var zoom_out_btn := Button.new()
	zoom_out_btn.text = "－"
	zoom_out_btn.custom_minimum_size = Vector2(46, 38)
	var zoom_lbl := Label.new()
	zoom_lbl.text = "%.0f%%" % (talent_view_zoom * 100.0)
	zoom_lbl.custom_minimum_size = Vector2(56, 38)
	zoom_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zoom_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	zoom_lbl.add_theme_font_size_override("font_size", 16)
	var zoom_in_btn := Button.new()
	zoom_in_btn.text = "＋"
	zoom_in_btn.custom_minimum_size = Vector2(46, 38)
	var center_btn := Button.new()
	center_btn.text = "置中"
	center_btn.custom_minimum_size = Vector2(68, 38)
	ctrl_row.add_child(zoom_out_btn)
	ctrl_row.add_child(zoom_lbl)
	ctrl_row.add_child(zoom_in_btn)
	ctrl_row.add_child(center_btn)

	# ── 節點預覽、最短路徑沿路點亮與單點退點操作列 ──
	var preview_card := PanelContainer.new()
	preview_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.95, 0.84, 0.45, 0.78), 0.84, 14, 8))
	body_container.add_child(preview_card)
	var prev_row := HBoxContainer.new()
	prev_row.add_theme_constant_override("separation", 12)
	preview_card.add_child(prev_row)
	var prev_lbl := Label.new()
	prev_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_lbl.add_theme_font_size_override("font_size", 17)
	prev_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prev_row.add_child(prev_lbl)

	var start_id: String = str(DataDB.talent_tree_data.get("starting_node_id", "origin_core"))
	if selected_talent_node_id.is_empty() or tc.get_node_def(selected_talent_node_id).is_empty():
		prev_lbl.text = "● 小天賦（基礎微幅）｜◆ 中天賦（顯著強化）｜❂ 大天賦（質變核心）— 點擊任一節點預覽效果與最短到達路徑！"
	else:
		var sel_def: Dictionary = tc.get_node_def(selected_talent_node_id)
		var ntype: String = str(sel_def.get("type", "minor"))
		var type_zh: String = tc.get_tier_display_name(ntype)
		var is_act: bool = (selected_talent_node_id == start_id) or allocated.has(selected_talent_node_id)
		var can_alloc: bool = tc.can_allocate(selected_talent_node_id, allocated, lvl)
		var can_refund: bool = tc.can_deallocate(selected_talent_node_id, allocated)
		var path_steps: Array[String] = []
		if not is_act:
			path_steps = tc.find_shortest_path(selected_talent_node_id, allocated)
		var st_zh: String = "已點亮" if is_act else ("可立即點亮" if can_alloc else (("沿路需 %d 點" % path_steps.size()) if not path_steps.is_empty() else "不可達"))
		prev_lbl.text = "【%s】（%s｜%s）— %s" % [str(sel_def.get("name_zh", selected_talent_node_id)), type_zh, st_zh, str(sel_def.get("desc", ""))]
		var target_nid: String = selected_talent_node_id
		if can_alloc:
			var confirm_btn := Button.new()
			confirm_btn.text = "點亮 (1點)"
			confirm_btn.custom_minimum_size = Vector2(138, 44)
			confirm_btn.modulate = Color(1.0, 0.92, 0.50)
			confirm_btn.pressed.connect(func() -> void:
				var nd: Dictionary = tc.get_node_def(target_nid)
				if GameState.allocate_talent(target_nid):
					SaveManager.save_game()
					AudioManager.play("skill")
					feedback_label.text = "已點亮【%s】：%s" % [str(nd.get("name_zh", target_nid)), str(nd.get("desc", ""))]
					_rebuild_content()
				else:
					AudioManager.play("error")
			)
			prev_row.add_child(confirm_btn)
		elif not is_act and path_steps.size() >= 2:
			var path_btn := Button.new()
			path_btn.text = "沿路點亮 (%d點)" % path_steps.size()
			path_btn.custom_minimum_size = Vector2(166, 44)
			path_btn.disabled = path_steps.size() > remain
			if not path_btn.disabled:
				path_btn.modulate = Color(0.55, 0.96, 1.0)
			path_btn.pressed.connect(func() -> void:
				var res: Dictionary = GameState.allocate_talent_path(target_nid)
				if bool(res.get("ok", false)):
					SaveManager.save_game()
					AudioManager.play("level_up")
					feedback_label.text = "已沿最短路徑一次點亮 %d 個節點，抵達【%s】！" % [int(res.get("spent", 0)), str(sel_def.get("name_zh", target_nid))]
					_rebuild_content()
				else:
					AudioManager.play("error")
					feedback_label.text = str(res.get("reason", "沿路點亮失敗"))
			)
			prev_row.add_child(path_btn)
		elif is_act and target_nid != start_id:
			var refund_btn := Button.new()
			refund_btn.text = "退回此點" if can_refund else "支撐他點中"
			refund_btn.custom_minimum_size = Vector2(140, 44)
			refund_btn.disabled = not can_refund
			if can_refund:
				refund_btn.modulate = Color(1.0, 0.72, 0.62)
			refund_btn.pressed.connect(func() -> void:
				if GameState.deallocate_talent(target_nid):
					SaveManager.save_game()
					AudioManager.play("tap")
					feedback_label.text = "已免費退回節點【%s】並返還 1 點天賦點。" % str(sel_def.get("name_zh", target_nid))
					_rebuild_content()
				else:
					AudioManager.play("error")
			)
			prev_row.add_child(refund_btn)

	# ── 可縮放平移之 53 節點星盤畫布 ──
	var tree_canvas := TalentTreeCanvasRef.new()
	tree_canvas.custom_minimum_size = Vector2(1200, 560)
	tree_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_canvas.setup(DataDB.talent_tree_data, allocated, lvl, selected_talent_node_id, talent_branch_filter, talent_view_zoom, talent_view_pan)
	tree_canvas.view_changed.connect(func(nz: float, np: Vector2) -> void:
		talent_view_zoom = nz
		talent_view_pan = np
		if is_instance_valid(zoom_lbl):
			zoom_lbl.text = "%.0f%%" % (nz * 100.0)
	)
	zoom_out_btn.pressed.connect(func() -> void:
		tree_canvas.zoom_by(-0.14)
		AudioManager.play("tap")
	)
	zoom_in_btn.pressed.connect(func() -> void:
		tree_canvas.zoom_by(0.14)
		AudioManager.play("tap")
	)
	center_btn.pressed.connect(func() -> void:
		tree_canvas.reset_view()
		AudioManager.play("tap")
	)
	tree_canvas.node_clicked.connect(func(node_id: String) -> void:
		var node_def: Dictionary = tc.get_node_def(node_id)
		if selected_talent_node_id == node_id and tc.can_allocate(node_id, allocated, lvl):
			if GameState.allocate_talent(node_id):
				SaveManager.save_game()
				AudioManager.play("skill")
				feedback_label.text = "已點亮【%s】：%s" % [str(node_def.get("name_zh", node_id)), str(node_def.get("desc", ""))]
				_rebuild_content()
				return
		selected_talent_node_id = node_id
		AudioManager.play("tap")
		if allocated.has(node_id) or node_id == start_id:
			var rf_hint: String = "（可點上方「退回此點」單點退還）" if tc.can_deallocate(node_id, allocated) else ""
			feedback_label.text = "已點亮【%s】：%s%s" % [str(node_def.get("name_zh", node_id)), str(node_def.get("desc", "")), rf_hint]
		elif tc.can_allocate(node_id, allocated, lvl):
			feedback_label.text = "已選取【%s】：%s（再點一次或按上方「點亮」確認）" % [str(node_def.get("name_zh", node_id)), str(node_def.get("desc", ""))]
		else:
			var sp: Array[String] = tc.find_shortest_path(node_id, allocated)
			feedback_label.text = "預覽【%s】（距目前已點天賦 %d 步，星盤藍線已標示最短路徑）：%s" % [str(node_def.get("name_zh", node_id)), sp.size(), str(node_def.get("desc", ""))]
		_rebuild_content()
	)
	body_container.add_child(tree_canvas)


func _build_talent_skills_and_presets_view(_tc: TalentCalcRef) -> void:
	# ── 1. 三組流派構築預設（一鍵儲存／切換：天賦點＋四大屬性＋4 招主動技） ──
	var preset_hdr := Label.new()
	preset_hdr.text = "【流派構築預設（3 槽位｜一鍵同步儲存／切換天賦＋屬性配點＋出戰技能）】"
	preset_hdr.add_theme_font_size_override("font_size", 21)
	preset_hdr.modulate = Color(1.0, 0.90, 0.62)
	body_container.add_child(preset_hdr)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 12)
	body_container.add_child(preset_row)
	var presets: Array = GameState.get_build_presets()
	var default_labels: Array[String] = ["流派 1（主塔攻堅）", "流派 2（秘境速刷）", "流派 3（實驗構築）"]
	for pi in range(3):
		var slot_idx: int = pi
		var pd: Dictionary = presets[slot_idx]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.55, 0.86, 0.98, 0.72) if not pd.is_empty() else Color(0.50, 0.54, 0.62, 0.55), 0.80, 14, 10))
		preset_row.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)
		var p_lbl := Label.new()
		p_lbl.add_theme_font_size_override("font_size", 16)
		p_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if pd.is_empty():
			p_lbl.text = "%s\n（尚未儲存配置：含裝備＋天賦＋屬性＋技能）" % default_labels[slot_idx]
			p_lbl.modulate = Color(0.75, 0.78, 0.84)
		else:
			var t_cnt: int = (pd.get("allocated_talents", []) as Array).size()
			var g_sum: String = str(pd.get("gear_summary", ""))
			var g_line: String = ("\n裝備：%s" % g_sum) if not g_sum.is_empty() else ""
			p_lbl.text = "%s（%d 點天賦）\n核心：%s%s" % [str(pd.get("name", default_labels[slot_idx])), t_cnt, str(pd.get("keystone_summary", "自由構築")), g_line]
			p_lbl.modulate = Color(0.95, 0.96, 0.88)
		cv.add_child(p_lbl)

		var pb_row := HBoxContainer.new()
		pb_row.add_theme_constant_override("separation", 8)
		cv.add_child(pb_row)
		var save_p_btn := Button.new()
		save_p_btn.text = "存入目前"
		save_p_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		save_p_btn.custom_minimum_size = Vector2(0, 38)
		save_p_btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.save_build_preset(slot_idx, default_labels[slot_idx])
			if bool(res.get("ok", false)):
				SaveManager.save_game()
				AudioManager.play("coin")
				feedback_label.text = "已將目前裝備、天賦、屬性與技能儲存至【%s】！" % default_labels[slot_idx]
				_rebuild_content()
		)
		pb_row.add_child(save_p_btn)

		var load_p_btn := Button.new()
		load_p_btn.text = "一鍵套用"
		load_p_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		load_p_btn.custom_minimum_size = Vector2(0, 38)
		load_p_btn.disabled = pd.is_empty()
		if not pd.is_empty():
			load_p_btn.modulate = Color(0.72, 0.98, 0.82)
		load_p_btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.apply_build_preset(slot_idx)
			if bool(res.get("ok", false)):
				SaveManager.save_game()
				AudioManager.play("skill")
				var g_sw: int = int(res.get("gear_swapped", 0))
				var g_miss: Array = res.get("gear_missing", [])
				var miss_txt: String = ("；缺件已略過：%s" % "、".join(PackedStringArray(g_miss))) if not g_miss.is_empty() else ""
				feedback_label.text = "已套用流派【%s】（換裝 %d 部位、還原 %d 天賦點、剩餘屬性點 %d%s）。" % [str(res.get("name", "")), g_sw, int(res.get("talents_applied", 0)), int(res.get("unspent_stat_points", 0)), miss_txt]
				_rebuild_content()
			else:
				AudioManager.play("error")
				feedback_label.text = str(res.get("reason", "套用失敗"))
		)
		pb_row.add_child(load_p_btn)

	# ── 2. 嚴格上限 4 格主動技能配置（裝備專屬技能穿戴後可從下方選入） ──
	var sk_header := Label.new()
	sk_header.text = "\n【出戰主動技能配置（嚴格上限 4 招；裝備專屬技穿戴後可選入，被動技由天賦星盤點亮）】"
	sk_header.add_theme_font_size_override("font_size", 21)
	sk_header.modulate = Color(1.0, 0.90, 0.62)
	body_container.add_child(sk_header)

	var hero_u: Dictionary = GameState.build_player_combat_unit()
	var active_skills: Array = GameState.player.get("unlocked_skills", [])
	var max_slots: int = int(DataDB.combat_balance.get("turn_rules", {}).get("active_skill_slots", 4))
	var slot_row := HFlowContainer.new()
	slot_row.add_theme_constant_override("h_separation", 10)
	slot_row.add_theme_constant_override("v_separation", 8)
	body_container.add_child(slot_row)

	for s_idx in range(max_slots):
		var slot_i: int = s_idx
		var cur_sid: String = str(active_skills[slot_i]) if slot_i < active_skills.size() else ""
		var cur_def: Dictionary = DataDB.get_skill(cur_sid)
		var slot_btn := Button.new()
		slot_btn.custom_minimum_size = Vector2(220, 58)
		slot_btn.text = "%s槽位 %d：%s" % ["▶ " if slot_i == selected_skill_slot else "", slot_i + 1, str(cur_def.get("name_zh", "空"))]
		if slot_i == selected_skill_slot:
			slot_btn.modulate = Color(1.0, 0.92, 0.50)
		slot_btn.pressed.connect(func() -> void:
			selected_skill_slot = slot_i
			AudioManager.play("tap")
			_rebuild_content()
		)
		slot_row.add_child(slot_btn)

	var sk_disc: float = GameState.get_resident_perk_value("skill_upgrade_discount")
	var mp_disc: int = int(hero_u.get("skill_mp_discount", 0))
	if sk_disc > 0.0 or mp_disc > 0:
		var perk_notes: PackedStringArray = []
		if sk_disc > 0.0:
			perk_notes.append("翡翠學者阿葉：技能升級消耗 -%.0f%%" % (sk_disc * 100.0))
		if mp_disc > 0:
			perk_notes.append("天賦法力節流：全部技能耗魔 -%d MP" % mp_disc)
		var sk_perk_l := Label.new()
		sk_perk_l.text = "★ " + " ｜ ".join(perk_notes)
		sk_perk_l.add_theme_font_size_override("font_size", 17)
		sk_perk_l.modulate = Color(0.68, 0.98, 0.80)
		body_container.add_child(sk_perk_l)

	var pool_row := HFlowContainer.new()
	pool_row.add_theme_constant_override("h_separation", 10)
	pool_row.add_theme_constant_override("v_separation", 8)
	body_container.add_child(pool_row)

	for sk_var: Variant in DataDB.get_all_skills():
		var sk: Dictionary = sk_var
		var sid: String = str(sk.get("id", ""))
		var el_name: String = DataDB.get_element_display_name(str(sk.get("element", "physical")))
		var is_eq_sk: bool = str(sk.get("source_type", "base")) == "equipment"
		var unlocked: bool = GameState.is_skill_unlocked(sid)
		var equip_pos: int = active_skills.find(sid)
		var sk_lv: int = GameState.get_skill_level(sid)
		var eff_sk: Dictionary = CombatEngineRef.get_effective_skill_stats(sk, sk_lv, DataDB.combat_balance)
		var eff_mp: int = CombatEngineRef.get_actor_skill_mp_cost(sk, hero_u, DataDB.combat_balance)
		var max_sk_lv: int = int(eff_sk["max_level"])
		var up_cost: Dictionary = GameState.get_skill_upgrade_cost(sid)

		var cell_vbox := VBoxContainer.new()
		cell_vbox.add_theme_constant_override("separation", 4)
		pool_row.add_child(cell_vbox)

		var sk_btn := Button.new()
		sk_btn.custom_minimum_size = Vector2(252, 68)
		var status_line: String = ("已裝在槽 %d" % (equip_pos + 1)) if equip_pos >= 0 else ("點擊裝入槽 %d" % (selected_skill_slot + 1))
		if is_eq_sk and not unlocked:
			var req_item: String = str(DataDB.get_item(str(sk.get("granted_by_item", ""))).get("name_zh", "對應裝備"))
			status_line = "需穿戴：%s" % req_item
		var mult_tag: String = ("×%.2f" % float(eff_sk["damage_multiplier"])) if float(eff_sk["damage_multiplier"]) > 0.0 else ("回%d/盾%d" % [int(eff_sk["heal_hp"]), int(eff_sk["shield_amount"])])
		sk_btn.text = "%s%s Lv.%d [%s｜MP %d]\n%s｜%s" % [
			"★" if is_eq_sk else "",
			str(sk.get("name_zh", sid)),
			sk_lv,
			el_name,
			eff_mp,
			mult_tag,
			status_line
		]
		sk_btn.disabled = not unlocked
		if equip_pos >= 0 and unlocked:
			sk_btn.modulate = Color(0.84, 0.98, 0.84)
		elif is_eq_sk and unlocked:
			sk_btn.modulate = Color(1.0, 0.92, 0.58)
		sk_btn.pressed.connect(func() -> void:
			if GameState.set_active_skill_slot(selected_skill_slot, sid):
				SaveManager.save_game()
				AudioManager.play("skill")
				feedback_label.text = "已將【%s Lv.%d】配置至技能槽 %d！（%s）" % [
					str(sk.get("name_zh", sid)), sk_lv,
					selected_skill_slot + 1,
					str(sk.get("desc", ""))
				]
				_rebuild_content()
			else:
				AudioManager.play("error")
		)
		cell_vbox.add_child(sk_btn)

		var up_btn := Button.new()
		up_btn.custom_minimum_size = Vector2(252, 36)
		if sk_lv >= max_sk_lv:
			up_btn.text = "已滿級 Lv.%d" % max_sk_lv
			up_btn.disabled = true
		else:
			up_btn.text = "升級 Lv.%d (%s)" % [sk_lv + 1, _format_cost(up_cost)]
			up_btn.disabled = not GameState.has_materials(up_cost)
		up_btn.pressed.connect(func() -> void:
			if GameState.upgrade_skill(sid):
				SaveManager.save_game()
				AudioManager.play("level_up")
				feedback_label.text = "技能【%s】已升級至 Lv.%d！" % [str(sk.get("name_zh", sid)), GameState.get_skill_level(sid)]
				_rebuild_content()
		)
		cell_vbox.add_child(up_btn)

	# ── 3. 已解鎖全局遺物 ──
	var relic_header := Label.new()
	relic_header.text = "\n【已解鎖全局遺物（主塔主題區 Boss 戰勝掉落）】"
	relic_header.add_theme_font_size_override("font_size", 22)
	relic_header.modulate = Color(1.0, 0.90, 0.62)
	body_container.add_child(relic_header)

	var unlocked_relics: Array = GameState.player.get("relics", [])
	for relic_id_var: Variant in DataDB.relics_by_id.keys():
		var rid: String = str(relic_id_var)
		var r_def: Dictionary = DataDB.get_relic(rid)
		var owned: bool = unlocked_relics.has(rid)
		var r_lbl := Label.new()
		r_lbl.text = "%s %s — %s" % [
			"★" if owned else "○",
			str(r_def.get("name_zh", rid)),
			str(r_def.get("desc", ""))
		]
		r_lbl.modulate = Color(1.0, 0.9, 0.45) if owned else Color(0.65, 0.65, 0.72)
		r_lbl.add_theme_font_size_override("font_size", 19)
		body_container.add_child(r_lbl)


func _build_character_stats() -> void:
	var u: Dictionary = GameState.build_player_combat_unit()
	var lvl: int = int(GameState.player.get("level", 1))
	var equip: Dictionary = GameState.player.get("equipment", {})
	var weapon_var: Variant = equip.get("weapon", null)
	var weapon_label: String = "徒手（預設暴率 3%）"
	if typeof(weapon_var) == TYPE_DICTIONARY:
		var wd: Dictionary = weapon_var
		weapon_label = "[Lv.%d] %s（武器基礎暴率 %.0f%%）" % [
			max(1, int(wd.get("item_level", 1))),
			str(wd.get("name_zh", "武器")),
			float(u.get("base_crit_chance", 0.03)) * 100.0
		]

	# ── 四大基礎屬性配點卡（Lv.1 皆 10，每升 1 級 +5 點） ──
	var attr_cfg: Dictionary = DataDB.combat_balance.get("attributes", {})
	var base_attr_val: int = int(attr_cfg.get("base_value", 10))
	var attr_names: Dictionary = attr_cfg.get("names_zh", {"str": "力量", "agi": "敏捷", "int": "智力", "vit": "體質"})
	var attr_descs: Dictionary = attr_cfg.get("descs_zh", {})
	var raw_attrs: Dictionary = GameState.player.get("attributes", {"str": 10, "agi": 10, "int": 10, "vit": 10})
	var total_attrs: Dictionary = u.get("attributes", raw_attrs)
	var unspent: int = int(GameState.player.get("unspent_stat_points", 0))
	var invested_total: int = 0
	for k: String in ["str", "agi", "int", "vit"]:
		invested_total += max(0, int(raw_attrs.get(k, base_attr_val)) - base_attr_val)

	var attr_card := PanelContainer.new()
	attr_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.95, 0.72, 0.36, 0.85), 0.84, 20, 14))
	body_container.add_child(attr_card)
	var attr_vbox := VBoxContainer.new()
	attr_vbox.add_theme_constant_override("separation", 8)
	attr_card.add_child(attr_vbox)

	var attr_hdr_row := HBoxContainer.new()
	attr_hdr_row.add_theme_constant_override("separation", 12)
	attr_vbox.add_child(attr_hdr_row)
	var attr_title := Label.new()
	attr_title.text = "【四大基礎屬性配點】剩餘可用：%d 點（Lv.1 基礎皆 %d，每升 1 級 +%d 點）" % [unspent, base_attr_val, int(attr_cfg.get("points_per_level", 5))]
	attr_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attr_title.add_theme_font_size_override("font_size", 20)
	attr_title.modulate = Color(1.0, 0.90, 0.52)
	attr_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	attr_hdr_row.add_child(attr_title)

	var reset_attr_btn := Button.new()
	reset_attr_btn.text = "免費重置屬性點"
	reset_attr_btn.custom_minimum_size = Vector2(180, 44)
	reset_attr_btn.disabled = invested_total <= 0
	reset_attr_btn.pressed.connect(func() -> void:
		GameState.reset_attributes()
		SaveManager.save_game()
		AudioManager.play("tap")
		feedback_label.text = "已免費重置所有已配屬性點（全部歸回基礎 %d）。" % base_attr_val
		_rebuild_content()
	)
	attr_hdr_row.add_child(reset_attr_btn)

	for ak: String in ["str", "agi", "int", "vit"]:
		var attr_key: String = ak
		var a_row := HBoxContainer.new()
		a_row.add_theme_constant_override("separation", 10)
		attr_vbox.add_child(a_row)
		var base_v: int = int(raw_attrs.get(attr_key, base_attr_val))
		var tot_v: int = int(total_attrs.get(attr_key, base_v))
		var extra_tag: String = ("（總 %d）" % tot_v) if tot_v != base_v else ""
		var a_lbl := Label.new()
		a_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		a_lbl.add_theme_font_size_override("font_size", 18)
		a_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		a_lbl.text = "%s (%s)：%d%s — %s" % [
			str(attr_names.get(attr_key, attr_key)),
			attr_key.to_upper(),
			base_v,
			extra_tag,
			str(attr_descs.get(attr_key, ""))
		]
		a_row.add_child(a_lbl)

		var add1_btn := Button.new()
		add1_btn.text = "+1"
		add1_btn.custom_minimum_size = Vector2(72, 42)
		add1_btn.disabled = unspent < 1
		add1_btn.pressed.connect(func() -> void:
			if GameState.allocate_attribute(attr_key, 1):
				SaveManager.save_game()
				AudioManager.play("coin")
				feedback_label.text = "已將 1 點分配至 %s！" % str(attr_names.get(attr_key, attr_key))
				_rebuild_content()
		)
		a_row.add_child(add1_btn)

		var add5_btn := Button.new()
		add5_btn.text = "+5"
		add5_btn.custom_minimum_size = Vector2(72, 42)
		add5_btn.disabled = unspent < 5
		add5_btn.pressed.connect(func() -> void:
			if GameState.allocate_attribute(attr_key, 5):
				SaveManager.save_game()
				AudioManager.play("coin")
				feedback_label.text = "已將 5 點分配至 %s！" % str(attr_names.get(attr_key, attr_key))
				_rebuild_content()
		)
		a_row.add_child(add5_btn)

	var core_card := PanelContainer.new()
	core_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.45, 0.72, 0.96, 0.80), 0.80, 20, 14))
	body_container.add_child(core_card)
	var core_lbl := Label.new()
	core_lbl.add_theme_font_size_override("font_size", 21)
	core_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var spd_val: int = int(u["speed"])
	var base_ds_pct: float = CombatEngineRef.compute_double_strike_chance(spd_val, spd_val, DataDB.combat_balance) * 100.0
	var talent_ds_pct: float = float(u.get("double_strike_bonus", 0.0)) * 100.0
	var total_ds_pct: float = minf(65.0 if talent_ds_pct > 0.0 else 45.0, base_ds_pct + talent_ds_pct)
	core_lbl.text = (
		"【基礎戰鬥屬性】\n"
		+ "等級：Lv.%d（EXP %d / %d）｜目前武器：%s\n"
		+ "生命上限：%d（目前 %d）｜魔力上限：%d（目前 %d）\n"
		+ "攻擊：%d｜防禦：%d｜速度：%d（同速疾速連擊 %.1f%%［含天賦 +%.0f%%］，每高敵 1 速再 +1%%）\n"
		+ "開戰護盾：+%d｜開戰額外 MP：+%d｜防禦額外護盾：+%d"
	) % [
		lvl, int(GameState.player.get("exp", 0)), GameState.get_exp_to_next_level(lvl), weapon_label,
		int(u["max_hp"]), int(u["hp"]), int(u["max_mp"]), int(u["mp"]),
		int(u["atk"]), int(u["def"]), spd_val, total_ds_pct, talent_ds_pct,
		int(u.get("first_turn_shield", 0)), int(u.get("start_mp_bonus", 0)), int(u.get("shield_on_defend", 0))
	]
	core_card.add_child(core_lbl)

	var adv_card := PanelContainer.new()
	adv_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(1.0, 0.82, 0.42, 0.80), 0.80, 20, 14))
	body_container.add_child(adv_card)
	var regen_str: String = "已禁用（血債血償核心）" if bool(u.get("disable_hp_regen", false)) else ("+%d" % int(u.get("hp_regen_per_turn", 0)))
	var crit_str: String = "0.0%%（不屈戰神：禁暴換必中）" if bool(u.get("disable_crit", false)) else ("%.1f%%（武器 %.0f%% × (1+%.0f%%) ＋ %.0f%%，上限 85%%）" % [
		float(u.get("total_crit_chance", 0.03)) * 100.0,
		float(u.get("base_crit_chance", 0.03)) * 100.0,
		float(u.get("crit_chance_increased_ratio", 0.0)) * 100.0,
		float(u.get("crit_chance_bonus", 0.0)) * 100.0
	])
	var must_hit_tag: String = "｜★ 攻擊必中（不可被閃避）" if bool(u.get("cannot_be_dodged", false)) else ""
	var adv_lbl := Label.new()
	adv_lbl.add_theme_font_size_override("font_size", 19)
	adv_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	adv_lbl.text = (
		"【進階戰鬥細節與跨界天賦特效】\n"
		+ "總暴擊率：%s｜對燃燒暴率 +%.0f%%%s\n"
		+ "暴擊傷害倍率：%.0f%%（基礎 150%% ＋ 加成 %.0f%%）｜暴擊獲盾：+%d\n"
		+ "閃避率：%.1f%%（上限 60%%）｜閃避反擊：%.0f%% 威力｜荊棘反傷：%.0f%%\n"
		+ "總傷害加成：+%.0f%%｜異常目標增傷：+%.0f%%｜總減傷：%.0f%%｜技能耗魔減免：-%d MP\n"
		+ "每回合回復：HP %s ／ MP +%d｜物理吸血：%.0f%%｜元素吸血：%.0f%%"
	) % [
		crit_str,
		float(u.get("crit_vs_burn_bonus", 0.0)) * 100.0,
		must_hit_tag,
		float(u.get("total_crit_multiplier", 1.5)) * 100.0,
		float(u.get("crit_multiplier_bonus", 0.0)) * 100.0,
		int(u.get("crit_shield_gain", 0)),
		float(u.get("dodge_chance", 0.0)) * 100.0,
		float(u.get("dodge_counter_ratio", 0.0)) * 100.0,
		float(u.get("thorns_reflect_ratio", 0.0)) * 100.0,
		float(u.get("damage_bonus_ratio", 0.0)) * 100.0,
		float(u.get("status_damage_bonus", 0.0)) * 100.0,
		float(u.get("damage_reduction_ratio", 0.0)) * 100.0,
		int(u.get("skill_mp_discount", 0)),
		regen_str,
		int(u.get("mp_regen_per_turn", 0)),
		float(u.get("physical_lifesteal", 0.0)) * 100.0,
		float(u.get("elemental_lifesteal", 0.0)) * 100.0
	]
	adv_card.add_child(adv_lbl)

	var res_d: Dictionary = u.get("resistances", {})
	var edmg_d: Dictionary = u.get("element_damage_bonus", {})
	var res_card := PanelContainer.new()
	res_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.56, 0.90, 0.72, 0.78), 0.80, 20, 14))
	body_container.add_child(res_card)
	var bar_names: PackedStringArray = []
	for sid: String in GameState.get_combat_skill_bar():
		bar_names.append("%s Lv.%d" % [str(DataDB.get_skill(sid).get("name_zh", sid)), GameState.get_skill_level(sid)])
	var set_lines: PackedStringArray = []
	for s_entry: Dictionary in GameState.get_active_equipment_sets():
		if bool(s_entry["active"]):
			var sd: Dictionary = s_entry["def"]
			set_lines.append("★【%s】%s" % [str(sd.get("name_zh", "")), str(sd.get("desc", ""))])
	var set_summary: String = ("已啟動套裝：\n" + "\n".join(set_lines)) if not set_lines.is_empty() else "已啟動套裝：無（可至「圖鑑」查看 7 套雙件共鳴）"
	var tc_stats := TalentCalcRef.new(DataDB.talent_tree_data)
	var ks_lines: PackedStringArray = []
	for kd: Dictionary in tc_stats.get_active_keystones(GameState.player.get("allocated_talents", [])):
		ks_lines.append("◆ %s" % str(kd.get("name_zh", "")))
	var ks_summary: String = ("已啟動核心大點：" + "、".join(ks_lines)) if not ks_lines.is_empty() else "已啟動核心大點：無"
	var res_lbl := Label.new()
	res_lbl.add_theme_font_size_override("font_size", 19)
	res_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	res_lbl.text = (
		"【元素抗性、元素增傷、套裝共鳴與核心大點】\n"
		+ "元素抗性：木 %.0f%% ｜ 水 %.0f%% ｜ 火 %.0f%% ｜ 土 %.0f%%\n"
		+ "元素增傷：木 +%.0f%% ｜ 水 +%.0f%% ｜ 火 +%.0f%% ｜ 土 +%.0f%%\n"
		+ "%s\n%s\n"
		+ "目前出戰主動技能（%d / 4）：%s"
	) % [
		float(res_d.get("wood", 0.0)) * 100.0,
		float(res_d.get("water", 0.0)) * 100.0,
		float(res_d.get("fire", 0.0)) * 100.0,
		float(res_d.get("earth", 0.0)) * 100.0,
		float(edmg_d.get("wood", 0.0)) * 100.0,
		float(edmg_d.get("water", 0.0)) * 100.0,
		float(edmg_d.get("fire", 0.0)) * 100.0,
		float(edmg_d.get("earth", 0.0)) * 100.0,
		ks_summary,
		set_summary,
		bar_names.size(),
		"、".join(bar_names)
	]
	res_card.add_child(res_lbl)


func _build_settings() -> void:
	var info_card := PanelContainer.new()
	info_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.75, 0.65, 0.45, 0.72), 0.78, 18, 14))
	body_container.add_child(info_card)

	var info_lbl := Label.new()
	info_lbl.add_theme_font_size_override("font_size", 20)
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var unlocked_relics: int = (GameState.player.get("relics", []) as Array).size()
	var total_relics: int = DataDB.relics_by_id.size()
	var unlocked_res: int = (GameState.player.get("residents", []) as Array).size()
	var total_res: int = DataDB.get_all_residents().size()
	var max_fl: int = int(GameState.tower.get("unlocked_max_floor", 1))
	var nm_tag: String = ("｜惡夢最高 %dF" % int(GameState.tower.get("nightmare_unlocked_max_floor", 1))) if GameState.is_tower_nightmare_unlocked() else ""
	var best_realm: int = int(GameState.player.get("best_realm_floor", 0))
	var best_realm_text: String = ("%dF" % best_realm) if best_realm > 0 else "尚未挑戰"
	var pros: Dictionary = GameState.compute_homeland_prosperity()
	var slot_num: int = SaveManager.active_slot + 1
	var active_path: String = SaveManager.get_active_save_path()
	info_lbl.text = "版本：%s（Godot 4.8 Android 橫式觸控版）｜使用中：存檔槽 %d / %d\n進度總覽：勇者 Lv.%d｜星鑽 %d｜繁榮度 %d（%s）｜主塔最高 %dF%s｜秘境最高 %s｜遺物 %d/%d｜居民 %d/%d\n目前存檔：%s｜滾動備份 (.bak)：%s" % [
		APP_VERSION_TEXT,
		slot_num, SaveManager.SLOT_COUNT,
		int(GameState.player.get("level", 1)),
		GameState.get_gems(),
		int(pros["score"]), str(pros["rank_zh"]),
		max_fl, nm_tag,
		best_realm_text,
		unlocked_relics, total_relics,
		unlocked_res, total_res,
		"存在" if FileAccess.file_exists(active_path) else "尚未建立",
		"已保護" if SaveManager.has_backup() else "尚未產生"
	]
	info_card.add_child(info_lbl)

	var sfx_row := HBoxContainer.new()
	sfx_row.add_theme_constant_override("separation", 10)
	body_container.add_child(sfx_row)

	var sfx_lbl := Label.new()
	sfx_lbl.text = "程序合成音效（音量 %d%%）" % int(round(AudioManager.get_sfx_volume() * 100.0))
	sfx_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_lbl.add_theme_font_size_override("font_size", 20)
	sfx_row.add_child(sfx_lbl)

	var sfx_dn := Button.new()
	sfx_dn.text = "－"
	sfx_dn.custom_minimum_size = Vector2(56, 48)
	sfx_dn.pressed.connect(func() -> void:
		AudioManager.set_sfx_volume(AudioManager.get_sfx_volume() - 0.15)
		AudioManager.play("tap")
		_rebuild_content()
	)
	sfx_row.add_child(sfx_dn)

	var sfx_up := Button.new()
	sfx_up.text = "＋"
	sfx_up.custom_minimum_size = Vector2(56, 48)
	sfx_up.pressed.connect(func() -> void:
		AudioManager.set_sfx_volume(AudioManager.get_sfx_volume() + 0.15)
		AudioManager.play("tap")
		_rebuild_content()
	)
	sfx_row.add_child(sfx_up)

	var sfx_btn := Button.new()
	sfx_btn.text = "音效：開啟" if AudioManager.is_sfx_enabled() else "音效：靜音"
	sfx_btn.custom_minimum_size = Vector2(156, 48)
	sfx_btn.pressed.connect(func() -> void:
		var now_on: bool = AudioManager.toggle_sfx()
		feedback_label.text = "音效已%s。" % ("開啟" if now_on else "靜音")
		_rebuild_content()
	)
	sfx_row.add_child(sfx_btn)

	var spd_row := HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 10)
	body_container.add_child(spd_row)

	var cur_spd: int = GameState.get_combat_speed()
	var spd_lbl := Label.new()
	spd_lbl.text = "戰鬥演出倍速（同時套用於主塔戰鬥與隨機秘境）"
	spd_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_lbl.add_theme_font_size_override("font_size", 20)
	spd_row.add_child(spd_lbl)

	var spd_btn := Button.new()
	spd_btn.text = "⚡ 2× 疾速" if cur_spd >= 2 else "⚡ 1× 標準"
	spd_btn.custom_minimum_size = Vector2(168, 48)
	spd_btn.modulate = Color(1.0, 0.88, 0.45) if cur_spd >= 2 else Color(1, 1, 1)
	spd_btn.pressed.connect(func() -> void:
		var nxt: int = GameState.toggle_combat_speed()
		AudioManager.set_default_combat_speed(nxt)
		AudioManager.play("tap")
		SaveManager.save_game()
		feedback_label.text = "戰鬥演出速度已切換為 %d×。" % nxt
		_rebuild_content()
	)
	spd_row.add_child(spd_btn)

	var bgm_row := HBoxContainer.new()
	bgm_row.add_theme_constant_override("separation", 10)
	body_container.add_child(bgm_row)

	var bgm_lbl := Label.new()
	bgm_lbl.text = "程序背景音樂 BGM（音量 %d%%）" % int(round(AudioManager.get_bgm_volume() * 100.0))
	bgm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bgm_lbl.add_theme_font_size_override("font_size", 20)
	bgm_row.add_child(bgm_lbl)

	var bgm_dn := Button.new()
	bgm_dn.text = "－"
	bgm_dn.custom_minimum_size = Vector2(56, 48)
	bgm_dn.pressed.connect(func() -> void:
		AudioManager.set_bgm_volume(AudioManager.get_bgm_volume() - 0.15)
		_rebuild_content()
	)
	bgm_row.add_child(bgm_dn)

	var bgm_up := Button.new()
	bgm_up.text = "＋"
	bgm_up.custom_minimum_size = Vector2(56, 48)
	bgm_up.pressed.connect(func() -> void:
		AudioManager.set_bgm_volume(AudioManager.get_bgm_volume() + 0.15)
		_rebuild_content()
	)
	bgm_row.add_child(bgm_up)

	var bgm_btn := Button.new()
	bgm_btn.text = "BGM：開啟" if AudioManager.is_bgm_enabled() else "BGM：靜音"
	bgm_btn.custom_minimum_size = Vector2(156, 48)
	bgm_btn.pressed.connect(func() -> void:
		var now_on: bool = AudioManager.toggle_bgm()
		feedback_label.text = "背景音樂已%s。" % ("開啟" if now_on else "靜音")
		_rebuild_content()
	)
	bgm_row.add_child(bgm_btn)

	var tut_st: Dictionary = GameState.get_tutorial_status()
	var tut_hidden: bool = bool(tut_st.get("hidden", false))
	var tut_btn := Button.new()
	tut_btn.text = "顯示冒險引導條（%d/%d）" % [int(tut_st.get("claimed_count", 0)), int(tut_st.get("total_steps", 8))] if tut_hidden else "隱藏冒險引導條（%d/%d）" % [int(tut_st.get("claimed_count", 0)), int(tut_st.get("total_steps", 8))]
	tut_btn.custom_minimum_size = Vector2(260, 46)
	tut_btn.pressed.connect(func() -> void:
		GameState.set_tutorial_hidden(not tut_hidden)
		GameState.player["homeland_tutorial_done"] = not tut_hidden
		SaveManager.save_game()
		AudioManager.play("tap")
		feedback_label.text = "已重新顯示家園冒險引導條！" if tut_hidden else "已暫時隱藏家園冒險引導條。"
		_rebuild_content()
	)
	body_container.add_child(tut_btn)

	var save_row := HFlowContainer.new()
	save_row.add_theme_constant_override("h_separation", 14)
	save_row.add_theme_constant_override("v_separation", 10)
	body_container.add_child(save_row)

	var save_btn := Button.new()
	save_btn.text = "立即存檔（槽 %d）" % slot_num
	save_btn.custom_minimum_size = Vector2(180, 54)
	save_btn.pressed.connect(func() -> void:
		var ok: bool = SaveManager.save_game()
		AudioManager.play("coin" if ok else "error")
		feedback_label.text = "已安全寫入存檔槽 %d（並同步更新 .bak 備份）。" % slot_num if ok else ("存檔失敗：" + SaveManager.last_error)
		_rebuild_content()
	)
	save_row.add_child(save_btn)

	var load_btn := Button.new()
	load_btn.text = "重讀本槽存檔"
	load_btn.custom_minimum_size = Vector2(170, 54)
	load_btn.disabled = not SaveManager.has_save()
	load_btn.pressed.connect(func() -> void:
		var ok: bool = SaveManager.load_game()
		AudioManager.play("door" if ok else "error")
		if ok:
			feedback_label.text = "已從備份檔還原！" if SaveManager.used_backup_recovery else "已讀取最新存檔。"
			message_emitted.emit(feedback_label.text)
		else:
			feedback_label.text = "讀取失敗：" + SaveManager.last_error
		_rebuild_content()
	)
	save_row.add_child(load_btn)

	var title_btn := Button.new()
	title_btn.text = "🏠 返回標題（切換存檔）"
	title_btn.custom_minimum_size = Vector2(230, 54)
	title_btn.modulate = Color(0.84, 0.94, 1.0)
	title_btn.pressed.connect(func() -> void:
		AudioManager.play("door")
		close()
		SceneRouter.go_to_title(true)
	)
	save_row.add_child(title_btn)

	var reset_btn := Button.new()
	reset_btn.custom_minimum_size = Vector2(260, 54)
	if confirm_new_game_armed:
		reset_btn.text = "再次點擊確認重置本槽！"
		reset_btn.modulate = Color(1.0, 0.45, 0.42)
	else:
		reset_btn.text = "重開本槽（清除槽 %d）" % slot_num
	reset_btn.pressed.connect(func() -> void:
		if not confirm_new_game_armed:
			confirm_new_game_armed = true
			AudioManager.play("error")
			feedback_label.text = "警告：再次點擊將清除存檔槽 %d 之裝備、樓層與家園配置並重新開始。" % slot_num
			_rebuild_content()
			return
		confirm_new_game_armed = false
		SaveManager.delete_save()
		GameState.reset_new_game()
		GameState.ensure_starter_homeland_buildings()
		SaveManager.save_game()
		AudioManager.play("level_up")
		feedback_label.text = "已於存檔槽 %d 重新開始新遊戲並建立初始村莊！" % slot_num
		message_emitted.emit(feedback_label.text)
		_rebuild_content()
	)
	save_row.add_child(reset_btn)

	var tip_lbl := Label.new()
	tip_lbl.text = "\n提示：離開 App 或返回鍵切回背景時會自動存檔。若主存檔異常，讀取時會自動嘗試從 .bak 滾動備份復原。"
	tip_lbl.add_theme_font_size_override("font_size", 18)
	tip_lbl.modulate = Color(0.78, 0.82, 0.88)
	tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_container.add_child(tip_lbl)


func _build_lucky_slot() -> void:
	_add_resource_strip()
	var machine := SlotMachineRef.new(DataDB.gacha_data)
	var gacha_state: Dictionary = GameState.player.get("gacha", {})
	var pity_cfg: Dictionary = DataDB.gacha_data.get("pity", {})
	var rare_thr: int = max(1, int(pity_cfg.get("rare_pity_threshold", 5)))
	var leg_thr: int = max(1, int(pity_cfg.get("legendary_pity_threshold", 15)))
	var total_spins: int = int(gacha_state.get("total_spins", 0))
	var since_rare: int = int(gacha_state.get("spins_since_rare", 0))
	var since_leg: int = int(gacha_state.get("spins_since_legendary", 0))
	var left_rare: int = max(1, rare_thr - since_rare)
	var left_leg: int = max(1, leg_thr - since_leg)
	var gold: int = int(GameState.player.get("materials", {}).get("gold", 0))
	var cost1: int = GameState.get_gacha_cost(1)
	var cost5: int = GameState.get_gacha_cost(5)
	var base_ilvl: int = max(1, max(int(GameState.player.get("level", 1)), int(GameState.player.get("best_realm_floor", 1))))

	# ── 華麗拉霸主機台 ──
	var cabinet := PanelContainer.new()
	cabinet.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(1.0, 0.78, 0.28, 0.94), 0.90, 24, 18))
	body_container.add_child(cabinet)

	var cab_vbox := VBoxContainer.new()
	cab_vbox.add_theme_constant_override("separation", 14)
	cabinet.add_child(cab_vbox)

	var cab_title := Label.new()
	cab_title.text = "村莊慶典幸運拉霸機（純遊戲內金幣娛樂・零課金）"
	cab_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cab_title.add_theme_font_size_override("font_size", 24)
	cab_title.modulate = Color(1.0, 0.90, 0.45)
	cab_vbox.add_child(cab_title)

	var status_lbl := Label.new()
	status_lbl.text = "累計 %d 抽｜距稀有黃裝保底：%d 抽｜距傳說橘裝保底：%d 抽" % [total_spins, left_rare, left_leg]
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_lbl.add_theme_font_size_override("font_size", 19)
	status_lbl.modulate = Color(0.86, 0.94, 1.0)
	cab_vbox.add_child(status_lbl)

	var reel_row := HBoxContainer.new()
	reel_row.alignment = BoxContainer.ALIGNMENT_CENTER
	reel_row.add_theme_constant_override("separation", 24)
	cab_vbox.add_child(reel_row)

	var reel_cards: Array[PanelContainer] = []
	var reel_icons: Array[Label] = []
	var reel_names: Array[Label] = []
	for i in range(3):
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(216, 152)
		var rbox := VBoxContainer.new()
		rbox.alignment = BoxContainer.ALIGNMENT_CENTER
		rbox.add_theme_constant_override("separation", 4)
		card.add_child(rbox)

		var icon_lbl := Label.new()
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 56)
		rbox.add_child(icon_lbl)

		var name_lbl := Label.new()
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 20)
		rbox.add_child(name_lbl)

		var init_sym: String = _slot_last_reels[i] if i < _slot_last_reels.size() else "crown"
		_apply_reel_visual(machine, init_sym, card, icon_lbl, name_lbl)
		reel_row.add_child(card)
		reel_cards.append(card)
		reel_icons.append(icon_lbl)
		reel_names.append(name_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 22)
	cab_vbox.add_child(btn_row)

	var spin1_btn := Button.new()
	spin1_btn.text = "單抽（%dG）" % cost1
	spin1_btn.custom_minimum_size = Vector2(250, 62)
	spin1_btn.add_theme_font_size_override("font_size", 22)
	spin1_btn.modulate = Color(1.0, 0.90, 0.45)
	spin1_btn.disabled = _slot_spinning or gold < cost1
	btn_row.add_child(spin1_btn)

	var spin5_btn := Button.new()
	spin5_btn.text = "5 連抽（%dG・9 折）" % cost5
	spin5_btn.custom_minimum_size = Vector2(300, 62)
	spin5_btn.add_theme_font_size_override("font_size", 22)
	spin5_btn.modulate = Color(1.0, 0.72, 0.36)
	spin5_btn.disabled = _slot_spinning or gold < cost5
	btn_row.add_child(spin5_btn)

	spin1_btn.pressed.connect(func() -> void:
		_run_slot_spin(1, machine, reel_cards, reel_icons, reel_names, spin1_btn, spin5_btn, status_lbl)
	)
	spin5_btn.pressed.connect(func() -> void:
		_run_slot_spin(5, machine, reel_cards, reel_icons, reel_names, spin1_btn, spin5_btn, status_lbl)
	)

	var note_lbl := Label.new()
	note_lbl.text = "裝備等級隨勇者等級／秘境最高紀錄成長（目前裝備基準 Lv.%d），抽得裝備直接存入儲物背包。" % base_ilvl
	note_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note_lbl.add_theme_font_size_override("font_size", 17)
	note_lbl.modulate = Color(0.84, 0.80, 0.70)
	note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cab_vbox.add_child(note_lbl)

	# ── 本次抽獎結果摘要 ──
	if not _slot_last_batch_text.is_empty():
		var res_card := PanelContainer.new()
		res_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.55, 0.88, 0.65, 0.88), 0.84, 20, 12))
		body_container.add_child(res_card)
		var res_lbl := Label.new()
		res_lbl.text = "【上次抽獎結果】\n" + _slot_last_batch_text
		res_lbl.add_theme_font_size_override("font_size", 19)
		res_lbl.modulate = Color(0.96, 1.0, 0.90)
		res_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		res_card.add_child(res_lbl)

	# ── 透明機率與獎項表 ──
	var prob_card := PanelContainer.new()
	prob_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.50, 0.70, 0.96, 0.78), 0.80, 20, 12))
	body_container.add_child(prob_card)
	var prob_vbox := VBoxContainer.new()
	prob_vbox.add_theme_constant_override("separation", 6)
	prob_card.add_child(prob_vbox)

	var prob_hdr := Label.new()
	prob_hdr.text = "【透明機率與獎項說明（每次獨立擲出三軸）】"
	prob_hdr.add_theme_font_size_override("font_size", 20)
	prob_hdr.modulate = Color(0.84, 0.94, 1.0)
	prob_vbox.add_child(prob_hdr)

	var total_w: int = max(1, machine.total_weight)
	var sym_parts: PackedStringArray = []
	for s_var: Variant in machine.symbols:
		var sd: Dictionary = s_var
		var pct: float = (float(sd.get("weight", 0)) / float(total_w)) * 100.0
		sym_parts.append("%s %s %.1f%%" % [str(sd.get("icon", "✦")), str(sd.get("name_zh", "")), pct])
	var sym_lbl := Label.new()
	sym_lbl.text = "單軸符號機率：" + " ｜ ".join(sym_parts)
	sym_lbl.add_theme_font_size_override("font_size", 17)
	sym_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prob_vbox.add_child(sym_lbl)

	var triples: Dictionary = DataDB.gacha_data.get("triple_rewards", {})
	var pairs: Dictionary = DataDB.gacha_data.get("pair_rewards", {})
	var lines: PackedStringArray = []
	for s_var2: Variant in machine.symbols:
		var sd2: Dictionary = s_var2
		var sid: String = str(sd2.get("id", ""))
		var icon: String = str(sd2.get("icon", "✦"))
		var t_lbl: String = str((triples.get(sid, {}) as Dictionary).get("label_zh", ""))
		var p_lbl: String = str((pairs.get(sid, {}) as Dictionary).get("label_zh", ""))
		lines.append("• %s%s%s：%s　／　成對：%s" % [icon, icon, icon, t_lbl, p_lbl])
	var consol: Dictionary = DataDB.gacha_data.get("consolation", {})
	lines.append("• 三軸全異：%s" % str(consol.get("label_zh", "安慰獎！")))
	lines.append("• 雙重保底：每 %d 抽未出稀有以上必出稀有黃裝；每 %d 抽未出傳說必出傳說橘裝＋彩金。" % [rare_thr, leg_thr])
	var reward_lbl := Label.new()
	reward_lbl.text = "\n".join(lines)
	reward_lbl.add_theme_font_size_override("font_size", 17)
	reward_lbl.modulate = Color(0.92, 0.94, 0.98)
	reward_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prob_vbox.add_child(reward_lbl)

	# ── 最近抽獎紀錄 ──
	var hist_card := PanelContainer.new()
	hist_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.75, 0.65, 0.45, 0.72), 0.78, 20, 12))
	body_container.add_child(hist_card)
	var hist_lbl := Label.new()
	var hist_arr: Array = gacha_state.get("last_results", [])
	if hist_arr.is_empty():
		hist_lbl.text = "【最近抽獎紀錄】尚無紀錄，試試手氣吧！"
	else:
		var h_lines: PackedStringArray = ["【最近抽獎紀錄（最後 8 筆）】"]
		for entry_v: Variant in hist_arr:
			h_lines.append(str(entry_v))
		hist_lbl.text = "\n".join(h_lines)
	hist_lbl.add_theme_font_size_override("font_size", 17)
	hist_lbl.modulate = Color(0.95, 0.92, 0.84)
	hist_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hist_card.add_child(hist_lbl)


func _apply_reel_visual(machine: SlotMachineRef, sym_id: String, card: PanelContainer, icon_lbl: Label, name_lbl: Label) -> void:
	var sd: Dictionary = machine.get_symbol_def(sym_id)
	var col := Color.html(str(sd.get("color_hex", "#FFD54F")))
	card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(col.r, col.g, col.b, 0.95), 0.92, 16, 12))
	icon_lbl.text = str(sd.get("icon", "✦"))
	icon_lbl.modulate = col.lightened(0.18)
	name_lbl.text = str(sd.get("name_zh", sym_id))
	name_lbl.modulate = Color(0.98, 0.95, 0.86)


func _run_slot_spin(
	spin_count: int,
	machine: SlotMachineRef,
	reel_cards: Array[PanelContainer],
	reel_icons: Array[Label],
	reel_names: Array[Label],
	spin1_btn: Button,
	spin5_btn: Button,
	status_lbl: Label
) -> void:
	if _slot_spinning:
		return
	var res: Dictionary = GameState.spin_lucky_slot(spin_count, rng)
	if not bool(res.get("ok", false)):
		AudioManager.play("error")
		feedback_label.text = "金幣不足（需要 %dG）。" % int(res.get("cost_gold", GameState.get_gacha_cost(spin_count)))
		return
	# 立即落地存檔，避免動畫期間強制關閉導致獎勵遺失或重骰
	SaveManager.save_game()

	var results: Array = res.get("results", [])
	if results.is_empty():
		return
	var summary_lines: PackedStringArray = []
	var tier_rank := {"consolation": 0, "small_win": 1, "win": 2, "big_win": 3, "jackpot": 4}
	var best_tier: String = "consolation"
	var best_rank: int = 0
	for r_v: Variant in results:
		var rd: Dictionary = r_v
		summary_lines.append(str(rd.get("summary_line", rd.get("label_zh", ""))))
		var t: String = str(rd.get("tier", "consolation"))
		var rk: int = int(tier_rank.get(t, 0))
		if rk > best_rank:
			best_rank = rk
			best_tier = t
	_slot_last_batch_text = "\n".join(summary_lines)

	var last_spin: Dictionary = results[results.size() - 1]
	var raw_final_reels: Array = last_spin.get("reels", ["crown", "gem", "sword"])
	var final_reels: Array[String] = []
	for i in range(3):
		final_reels.append(str(raw_final_reels[i]) if i < raw_final_reels.size() else "shard")

	if DisplayServer.get_name() != "headless":
		_slot_spin_seq += 1
		var my_seq: int = _slot_spin_seq
		_slot_spinning = true
		spin1_btn.disabled = true
		spin5_btn.disabled = true
		status_lbl.text = "轉輪旋轉中……祝你好運！"
		var sym_ids: Array[String] = []
		for s_v: Variant in machine.symbols:
			sym_ids.append(str((s_v as Dictionary).get("id", "shard")))
		if sym_ids.is_empty():
			sym_ids = ["crown", "gem", "sword", "flask", "shard"]

		var stop_ticks: Array[int] = [6, 11, 16]
		for tick in range(1, 17):
			await get_tree().create_timer(0.07).timeout
			if my_seq != _slot_spin_seq or not is_inside_tree() or not is_open() or current_tab != "lucky_slot":
				return
			if not is_instance_valid(reel_cards[0]):
				return
			var stopped_here: bool = false
			for idx in range(3):
				if tick < stop_ticks[idx]:
					var rand_sym: String = sym_ids[rng.randi_range(0, sym_ids.size() - 1)]
					_apply_reel_visual(machine, rand_sym, reel_cards[idx], reel_icons[idx], reel_names[idx])
				elif tick == stop_ticks[idx]:
					_apply_reel_visual(machine, final_reels[idx], reel_cards[idx], reel_icons[idx], reel_names[idx])
					stopped_here = true
			if stopped_here:
				AudioManager.play("coin")
			elif tick % 2 == 0:
				AudioManager.play("tap")
		_slot_spinning = false

	_slot_last_reels = final_reels
	match best_tier:
		"jackpot":
			AudioManager.play("level_up")
			message_emitted.emit("拉霸頭獎！獲得傳說橘裝、彩金 120G 與星鑽 +10！")
		"big_win":
			AudioManager.play("chest")
			message_emitted.emit("拉霸大獎！獲得稀有黃裝！")
		"win", "small_win":
			AudioManager.play("coin")
		_:
			AudioManager.play("build")

	feedback_label.text = "完成 %d 抽（花費 %dG）：%s" % [
		int(res.get("count", spin_count)),
		int(res.get("cost_gold", GameState.get_gacha_cost(spin_count))),
		str(last_spin.get("label_zh", ""))
	]
	if is_inside_tree() and current_tab == "lucky_slot":
		_rebuild_content()


func _build_cosmetics() -> void:
	var gems: int = GameState.get_gems()
	var pros: Dictionary = GameState.compute_homeland_prosperity()
	var pros_score: int = int(pros.get("score", 0))
	var rewards: Dictionary = DataDB.get_cosmetic_rewards()

	# ── 頂部星鑽總覽與零課金承諾 ──
	var top_card := PanelContainer.new()
	top_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.44, 0.88, 1.0, 0.92), 0.88, 22, 14))
	body_container.add_child(top_card)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	top_card.add_child(top_row)

	var gem_info := Label.new()
	gem_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gem_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gem_info.add_theme_font_size_override("font_size", 20)
	gem_info.modulate = Color(0.88, 0.98, 1.0)
	gem_info.text = "目前持有：💎 %d 星鑽　｜　全數為純視覺特效（零戰力加成・免費可肝・無真錢內購）\n取得來源：主塔 Boss 首殺 +%d（重刷 +%d）｜秘境小黃王 +%d（每深 5 層 +%d）｜拉霸頭獎 +%d" % [
		gems,
		int(rewards.get("tower_boss_first_kill", 25)),
		int(rewards.get("tower_boss_repeat_kill", 6)),
		int(rewards.get("realm_gold_boss_base", 12)),
		int(rewards.get("realm_gold_boss_per_5_floors", 3)),
		int(rewards.get("slot_jackpot_bonus", 10))
	]
	top_row.add_child(gem_info)

	var go_slot_btn := Button.new()
	go_slot_btn.text = "前往幸運拉霸"
	go_slot_btn.custom_minimum_size = Vector2(168, 52)
	go_slot_btn.modulate = Color(1.0, 0.88, 0.45)
	go_slot_btn.pressed.connect(func() -> void:
		open_tab("lucky_slot")
	)
	top_row.add_child(go_slot_btn)

	# ── 村莊繁榮度星鑽里程碑 ──
	var ms_card := PanelContainer.new()
	ms_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(1.0, 0.84, 0.38, 0.82), 0.82, 20, 12))
	body_container.add_child(ms_card)
	var ms_vbox := VBoxContainer.new()
	ms_vbox.add_theme_constant_override("separation", 8)
	ms_card.add_child(ms_vbox)

	var ms_hdr := Label.new()
	ms_hdr.text = "【村莊繁榮度星鑽里程碑】（目前繁榮度：%d・%s）" % [pros_score, str(pros.get("rank_zh", ""))]
	ms_hdr.add_theme_font_size_override("font_size", 20)
	ms_hdr.modulate = Color(1.0, 0.92, 0.56)
	ms_vbox.add_child(ms_hdr)

	var ms_row := HFlowContainer.new()
	ms_row.add_theme_constant_override("h_separation", 10)
	ms_row.add_theme_constant_override("v_separation", 8)
	ms_vbox.add_child(ms_row)

	var claimed_ms: Array = (GameState.player.get("cosmetics", {}) as Dictionary).get("claimed_prosperity_milestones", [])
	for m_var: Variant in DataDB.cosmetics_data.get("prosperity_milestones", []):
		var md: Dictionary = m_var
		var thr: int = int(md.get("threshold", 0))
		var r_gems: int = int(md.get("gems", 0))
		var is_claimed: bool = claimed_ms.has(thr)
		var reached: bool = pros_score >= thr
		var mb := Button.new()
		mb.custom_minimum_size = Vector2(226, 56)
		if is_claimed:
			mb.text = "✓ %s (%d)\n已領取 💎%d" % [str(md.get("rank_zh", "")), thr, r_gems]
			mb.disabled = true
			mb.modulate = Color(0.75, 0.90, 0.78)
		elif reached:
			mb.text = "★ %s (%d)\n點擊領取 💎+%d" % [str(md.get("rank_zh", "")), thr, r_gems]
			mb.modulate = Color(1.0, 0.92, 0.44)
			var target_thr: int = thr
			mb.pressed.connect(func() -> void:
				var cr: Dictionary = GameState.claim_prosperity_gem_milestone(target_thr)
				if bool(cr.get("ok", false)):
					SaveManager.save_game()
					AudioManager.play("level_up")
					feedback_label.text = "領取繁榮里程碑【%s】成功！獲得星鑽 +%d！" % [str(cr.get("rank_zh", "")), int(cr.get("gems", 0))]
					message_emitted.emit("領取星鑽 +%d！" % int(cr.get("gems", 0)))
					_rebuild_content()
			)
		else:
			mb.text = "%s (%d)\n獎勵 💎%d" % [str(md.get("rank_zh", "")), thr, r_gems]
			mb.disabled = true
		ms_row.add_child(mb)

	# ── 四大外觀分類卡片清單 ──
	for cat_var: Variant in DataDB.get_cosmetic_categories():
		var cd: Dictionary = cat_var
		var cat_id: String = str(cd.get("id", ""))
		var cat_name: String = str(cd.get("name_zh", cat_id))
		var scope_zh: String = str(cd.get("scope_zh", ""))
		var equipped_id: String = GameState.get_equipped_cosmetic(cat_id)

		var sec_lbl := Label.new()
		sec_lbl.text = "\n【%s】（套用範圍：%s）" % [cat_name, scope_zh]
		sec_lbl.add_theme_font_size_override("font_size", 22)
		sec_lbl.modulate = Color(1.0, 0.90, 0.62)
		body_container.add_child(sec_lbl)

		var grid := HFlowContainer.new()
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 10)
		body_container.add_child(grid)

		for item_d: Dictionary in DataDB.get_cosmetics_by_category(cat_id):
			var cid: String = str(item_d.get("id", ""))
			var owned: bool = GameState.is_cosmetic_owned(cid)
			var is_eq: bool = (cid == equipped_id)
			var cost: int = int(item_d.get("cost_gems", 0))
			var col_p := Color(str(item_d.get("color_hex", "#64B5F6")))
			var col_s := Color(str(item_d.get("secondary_hex", "#FFFFFF")))

			var border_c: Color = Color(1.0, 0.90, 0.42, 0.96) if is_eq else (Color(col_p.r, col_p.g, col_p.b, 0.85) if owned else Color(0.50, 0.56, 0.66, 0.72))
			var card := PanelContainer.new()
			card.custom_minimum_size = Vector2(316, 128)
			card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(border_c, 0.86, 16, 12))
			grid.add_child(card)

			var cv := VBoxContainer.new()
			cv.add_theme_constant_override("separation", 6)
			card.add_child(cv)

			var hr := HBoxContainer.new()
			hr.add_theme_constant_override("separation", 8)
			cv.add_child(hr)

			var swatch_a := ColorRect.new()
			swatch_a.color = col_p
			swatch_a.custom_minimum_size = Vector2(20, 20)
			hr.add_child(swatch_a)

			var swatch_b := ColorRect.new()
			swatch_b.color = col_s
			swatch_b.custom_minimum_size = Vector2(14, 20)
			hr.add_child(swatch_b)

			var nm_lbl := Label.new()
			nm_lbl.text = "%s%s" % ["★ " if is_eq else "", str(item_d.get("name_zh", cid))]
			nm_lbl.add_theme_font_size_override("font_size", 20)
			nm_lbl.modulate = Color(1.0, 0.95, 0.72) if is_eq else Color(0.96, 0.96, 0.98)
			nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hr.add_child(nm_lbl)

			var d_lbl := Label.new()
			d_lbl.text = str(item_d.get("desc_zh", ""))
			d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			d_lbl.add_theme_font_size_override("font_size", 15)
			d_lbl.modulate = Color(0.84, 0.86, 0.92)
			d_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
			cv.add_child(d_lbl)

			var act_btn := Button.new()
			act_btn.custom_minimum_size = Vector2(0, 42)
			var target_cid: String = cid
			var target_name: String = str(item_d.get("name_zh", cid))
			if is_eq:
				act_btn.text = "使用中"
				act_btn.disabled = true
			elif owned:
				act_btn.text = "套用外觀"
				act_btn.modulate = Color(0.76, 0.98, 0.82)
				act_btn.pressed.connect(func() -> void:
					if GameState.equip_cosmetic(target_cid):
						SaveManager.save_game()
						AudioManager.play("tap")
						feedback_label.text = "已套用【%s】！" % target_name
						_rebuild_content()
				)
			else:
				act_btn.text = "兌換 💎 %d" % cost
				act_btn.disabled = gems < cost
				act_btn.modulate = Color(0.70, 0.94, 1.0) if gems >= cost else Color(1, 1, 1)
				act_btn.pressed.connect(func() -> void:
					var br: Dictionary = GameState.buy_cosmetic(target_cid)
					if bool(br.get("ok", false)):
						SaveManager.save_game()
						AudioManager.play("chest")
						feedback_label.text = "已兌換並套用【%s】！" % target_name
						message_emitted.emit("解鎖新外觀【%s】！" % target_name)
						_rebuild_content()
					else:
						AudioManager.play("error")
						feedback_label.text = "星鑽不足（需要 %d 星鑽）。" % cost
				)
			cv.add_child(act_btn)


func _build_achievements() -> void:
	var all_status: Array[Dictionary] = GameState.get_achievements_status()
	var total_n: int = all_status.size()
	var unlocked_n: int = 0
	var claimed_n: int = 0
	var claimable_n: int = 0
	for st: Dictionary in all_status:
		if bool(st.get("unlocked", false)):
			unlocked_n += 1
		if bool(st.get("claimed", false)):
			claimed_n += 1
		if bool(st.get("claimable", false)):
			claimable_n += 1

	var top_card := PanelContainer.new()
	top_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.95, 0.80, 0.40, 0.86), 0.82, 16, 12))
	body_container.add_child(top_card)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_card.add_child(top_row)

	var sum_lbl := Label.new()
	sum_lbl.text = "🏆 冒險成就總進度：已達成 %d / %d｜已領取 %d｜可領取 %d 項\n達成主塔、秘境、家園與跨界天賦里程碑即可領取免費星鑽、金幣與裝備洗鍊功能卡！" % [
		unlocked_n, total_n, claimed_n, claimable_n
	]
	sum_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_lbl.add_theme_font_size_override("font_size", 18)
	sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_row.add_child(sum_lbl)

	var claim_all_btn := Button.new()
	claim_all_btn.text = ("✨ 一鍵全領 (%d)" % claimable_n) if claimable_n > 0 else "暫無可領獎勵"
	claim_all_btn.custom_minimum_size = Vector2(210, 52)
	claim_all_btn.disabled = claimable_n <= 0
	claim_all_btn.modulate = Color(1.0, 0.90, 0.42) if claimable_n > 0 else Color(0.82, 0.86, 0.90)
	claim_all_btn.pressed.connect(func() -> void:
		var res: Dictionary = GameState.claim_all_achievements()
		if bool(res.get("ok", false)):
			SaveManager.save_game()
			AudioManager.play("level_up")
			var parts: PackedStringArray = []
			if int(res.get("gems", 0)) > 0:
				parts.append("星鑽 +%d" % int(res["gems"]))
			var rm: Dictionary = res.get("materials", {})
			if not rm.is_empty():
				parts.append(DataDB.format_materials(rm))
			var rc: Dictionary = res.get("cards", {})
			if not rc.is_empty():
				parts.append(DataDB.format_craft_cards(rc))
			var msg: String = "🏆 一鍵領取 %d 項成就獎勵：%s！" % [int(res["count"]), "、".join(parts)]
			feedback_label.text = msg
			message_emitted.emit(msg)
			_rebuild_content()
	)
	top_row.add_child(claim_all_btn)

	# 分類篩選按鈕列
	var cat_row := HBoxContainer.new()
	cat_row.add_theme_constant_override("separation", 8)
	body_container.add_child(cat_row)
	var cat_entries: Array[Dictionary] = [{"id": "all", "name_zh": "全部 (16)", "color_hex": "#ECEFF1"}]
	for c_def: Dictionary in AchievementSystemRef.get_categories(DataDB.achievements_raw):
		cat_entries.append(c_def)
	for ce: Dictionary in cat_entries:
		var cid: String = str(ce.get("id", "all"))
		var cbtn := Button.new()
		cbtn.text = str(ce.get("name_zh", cid))
		cbtn.custom_minimum_size = Vector2(120, 42)
		cbtn.modulate = Color(str(ce.get("color_hex", "#FFD54F"))) if ach_filter_cat == cid else Color(0.82, 0.86, 0.90)
		cbtn.pressed.connect(func() -> void:
			AudioManager.play("tap")
			ach_filter_cat = cid
			_rebuild_content()
		)
		cat_row.add_child(cbtn)

	# 排序：可領取優先 → 進行中 → 已領取
	var filtered: Array[Dictionary] = []
	for st2: Dictionary in all_status:
		var d2: Dictionary = st2["def"]
		if ach_filter_cat != "all" and str(d2.get("category", "")) != ach_filter_cat:
			continue
		filtered.append(st2)
	filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = 0 if bool(a["claimable"]) else (2 if bool(a["claimed"]) else 1)
		var pb: int = 0 if bool(b["claimable"]) else (2 if bool(b["claimed"]) else 1)
		return pa < pb
	)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	body_container.add_child(grid)

	for st3: Dictionary in filtered:
		var d3: Dictionary = st3["def"]
		var aid: String = str(st3["id"])
		var is_claimable: bool = bool(st3["claimable"])
		var is_claimed: bool = bool(st3["claimed"])
		var cur_v: int = int(st3["current"])
		var tgt_v: int = int(st3["target"])

		var border_col: Color = Color(1.0, 0.86, 0.36, 0.96) if is_claimable else (Color(0.45, 0.82, 0.56, 0.72) if is_claimed else Color(0.55, 0.60, 0.70, 0.68))
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(border_col, 0.86, 14, 12))
		grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var hrow := HBoxContainer.new()
		hrow.add_theme_constant_override("separation", 8)
		cv.add_child(hrow)

		var nm_lbl := Label.new()
		nm_lbl.text = "%s%s" % ["★ " if is_claimable else ("✓ " if is_claimed else "◆ "), str(d3.get("name_zh", aid))]
		nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm_lbl.add_theme_font_size_override("font_size", 20)
		nm_lbl.modulate = Color(1.0, 0.92, 0.45) if is_claimable else (Color(0.68, 0.96, 0.72) if is_claimed else Color(0.95, 0.96, 0.98))
		hrow.add_child(nm_lbl)

		var prog_lbl := Label.new()
		prog_lbl.text = "%d / %d" % [mini(cur_v, tgt_v), tgt_v]
		prog_lbl.add_theme_font_size_override("font_size", 17)
		prog_lbl.modulate = Color(0.70, 0.98, 0.72) if bool(st3["unlocked"]) else Color(0.84, 0.88, 0.94)
		hrow.add_child(prog_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(d3.get("desc", ""))
		desc_lbl.add_theme_font_size_override("font_size", 16)
		desc_lbl.modulate = Color(0.86, 0.90, 0.94)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(desc_lbl)

		var pbar := ProgressBar.new()
		pbar.min_value = 0.0
		pbar.max_value = float(tgt_v)
		pbar.value = float(mini(cur_v, tgt_v))
		pbar.show_percentage = false
		pbar.custom_minimum_size = Vector2(0, 12)
		var bar_style: Dictionary = UIThemeHelperRef.make_bar_style(
			Color(0.12, 0.14, 0.20, 0.90),
			Color(0.96, 0.78, 0.26, 1.0) if is_claimable else Color(0.38, 0.80, 0.50, 1.0),
			6
		)
		pbar.add_theme_stylebox_override("background", bar_style["bg"])
		pbar.add_theme_stylebox_override("fill", bar_style["fg"])
		cv.add_child(pbar)

		var rew: Dictionary = d3.get("rewards", {})
		var rew_parts: PackedStringArray = []
		if int(rew.get("gems", 0)) > 0:
			rew_parts.append("💎 星鑽 +%d" % int(rew["gems"]))
		var rew_m: Dictionary = rew.get("materials", {})
		if not rew_m.is_empty():
			rew_parts.append(DataDB.format_materials(rew_m))
		var rew_c: Dictionary = rew.get("cards", {})
		if not rew_c.is_empty():
			rew_parts.append("🃏 " + DataDB.format_craft_cards(rew_c))

		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 8)
		cv.add_child(foot)

		var rew_lbl := Label.new()
		rew_lbl.text = "獎勵：" + "｜".join(rew_parts)
		rew_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rew_lbl.add_theme_font_size_override("font_size", 15)
		rew_lbl.modulate = Color(0.98, 0.92, 0.68)
		rew_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		foot.add_child(rew_lbl)

		var c_btn := Button.new()
		c_btn.custom_minimum_size = Vector2(126, 40)
		var target_aid: String = aid
		if is_claimed:
			c_btn.text = "已領取 ✓"
			c_btn.disabled = true
			c_btn.modulate = Color(0.66, 0.88, 0.70)
		elif is_claimable:
			c_btn.text = "領取獎勵"
			c_btn.modulate = Color(1.0, 0.90, 0.40)
			c_btn.pressed.connect(func() -> void:
				var cr: Dictionary = GameState.claim_achievement(target_aid)
				if bool(cr.get("ok", false)):
					SaveManager.save_game()
					AudioManager.play("chest")
					var msg_c: String = "🏆 已領取成就【%s】獎勵！" % str(cr["name_zh"])
					feedback_label.text = msg_c
					message_emitted.emit(msg_c)
					_rebuild_content()
			)
		else:
			c_btn.text = "進行中"
			c_btn.disabled = true
		foot.add_child(c_btn)


func _build_homeland_overview() -> void:
	_add_resource_strip()

	# 1. 領地繁榮度、居民容量、環境權重與待領提醒總覽
	var pros: Dictionary = GameState.compute_homeland_prosperity()
	var weights: Dictionary = GameState.homeland.get("computed_env_weights", {})
	var placed: Array = GameState.homeland.get("placed_objects", [])
	var placed_counts: Dictionary = {}
	for po_v: Variant in placed:
		if typeof(po_v) == TYPE_DICTIONARY:
			var bid: String = str((po_v as Dictionary).get("building_id", ""))
			placed_counts[bid] = int(placed_counts.get(bid, 0)) + 1

	var env_total: int = 0
	var env_parts: PackedStringArray = []
	for ek: String in ["wood", "water", "fire", "earth"]:
		var wv: int = int(weights.get(ek, 0))
		env_total += wv
		env_parts.append("%s %d" % [DataDB.get_element_display_name(ek), wv])

	var claim_ach: int = GameState.get_claimable_achievement_count()
	var claim_bty: int = GameState.get_claimable_bounty_count()
	var claim_pros: int = GameState.get_claimable_prosperity_milestones().size()
	var res_cnt: int = (GameState.player.get("residents", []) as Array).size()
	var res_cap: int = GameState.get_housing_capacity()

	var sum_card := PanelContainer.new()
	sum_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.95, 0.80, 0.40, 0.84), 0.82, 16, 12))
	body_container.add_child(sum_card)
	var sum_vb := VBoxContainer.new()
	sum_vb.add_theme_constant_override("separation", 8)
	sum_card.add_child(sum_vb)

	var sum_lbl := Label.new()
	sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sum_lbl.add_theme_font_size_override("font_size", 18)
	sum_lbl.modulate = Color(1.0, 0.94, 0.72)
	var realm_status_line: String = ""
	if GameState.is_realm_unlocked():
		var cp_list: Array[int] = GameState.get_available_realm_start_floors()
		var cp_strs: PackedStringArray = []
		for f_cp: int in cp_list:
			cp_strs.append("%dF" % f_cp)
		realm_status_line = "秘境環境權重（合計 %d）：%s（掉寶稀有度 +%d%%）｜已解鎖起點：%s" % [
			env_total, "｜".join(env_parts), env_total, " / ".join(cp_strs)
		]
	else:
		realm_status_line = "🔒 隨機秘境尚未解鎖：請先通關固定主塔 20F（目前最高 %dF / 20F）" % int(GameState.tower.get("unlocked_max_floor", 1))
	sum_lbl.text = (
		"【領地狀態摘要】\n"
		+ "繁榮度：%d（%s）｜建築／設施總計：%d 座｜道路：%d 格｜居民：%d / %d\n"
		+ "%s"
	) % [
		int(pros.get("score", 0)), str(pros.get("rank_zh", "")),
		placed.size(), (GameState.homeland.get("roads", []) as Array).size(),
		res_cnt, res_cap,
		realm_status_line
	]
	sum_vb.add_child(sum_lbl)

	# 待領取快捷提醒（成就／懸賞／繁榮里程碑／已完成委託）
	var alert_row := HFlowContainer.new()
	alert_row.add_theme_constant_override("h_separation", 10)
	alert_row.add_theme_constant_override("v_separation", 8)
	sum_vb.add_child(alert_row)

	if claim_bty > 0:
		var b_btn := Button.new()
		b_btn.text = "📜 領取 %d 張懸賞獎勵" % claim_bty
		b_btn.custom_minimum_size = Vector2(210, 42)
		b_btn.modulate = Color(0.58, 0.98, 0.78)
		b_btn.pressed.connect(func() -> void: open_tab("bounties"))
		alert_row.add_child(b_btn)

	if claim_ach > 0:
		var a_btn := Button.new()
		a_btn.text = "🏆 領取 %d 項成就獎勵" % claim_ach
		a_btn.custom_minimum_size = Vector2(210, 42)
		a_btn.modulate = Color(1.0, 0.90, 0.42)
		a_btn.pressed.connect(func() -> void: open_tab("achievements"))
		alert_row.add_child(a_btn)

	if claim_pros > 0:
		var p_btn := Button.new()
		p_btn.text = "💎 領取 %d 項繁榮星鑽" % claim_pros
		p_btn.custom_minimum_size = Vector2(210, 42)
		p_btn.modulate = Color(0.56, 0.94, 1.0)
		p_btn.pressed.connect(func() -> void: open_tab("cosmetics"))
		alert_row.add_child(p_btn)

	var exp_d: Dictionary = GameState.homeland.get("expedition", {})
	if not exp_d.is_empty():
		var e_prog: int = int(exp_d.get("progress", 0))
		var e_req: int = max(1, int(exp_d.get("required", 1)))
		var e_ready: bool = e_prog >= e_req
		var exp_btn := Button.new()
		exp_btn.text = ("📦 領取已完成委託！" if e_ready else "🧭 委託進度 %d/%d（前往查看）" % [e_prog, e_req])
		exp_btn.custom_minimum_size = Vector2(230, 42)
		exp_btn.modulate = Color(0.64, 1.0, 0.72) if e_ready else Color(0.84, 0.90, 0.96)
		exp_btn.pressed.connect(func() -> void:
			if e_ready:
				var cr: Dictionary = GameState.claim_expedition(false, rng)
				if bool(cr.get("ok", false)):
					SaveManager.save_game()
					AudioManager.play("chest")
					var msg_e: String = "📦 已領取委託獎勵：%s" % DataDB.format_materials(cr.get("rewards", {}))
					feedback_label.text = msg_e
					message_emitted.emit(msg_e)
					_rebuild_content()
			else:
				open_tab("residents")
		)
		alert_row.add_child(exp_btn)

	# 2. 核心功能建築一鍵直達清單（免於樹叢或旋轉後找建築）
	var fac_hdr := Label.new()
	fac_hdr.text = "\n【功能建築與設施一鍵直達（已建造即可直接進入）】"
	fac_hdr.add_theme_font_size_override("font_size", 21)
	fac_hdr.modulate = Color(1.0, 0.90, 0.56)
	body_container.add_child(fac_hdr)

	var fac_grid := GridContainer.new()
	fac_grid.columns = 2
	fac_grid.add_theme_constant_override("h_separation", 12)
	fac_grid.add_theme_constant_override("v_separation", 10)
	body_container.add_child(fac_grid)

	var facilities: Array[Dictionary] = [
		{"id": "forge", "tab": "forge", "title": "⚒ 鐵匠鋪／工坊", "desc": "鍛造裝備、功能卡洗鍊、淬鍊升等、符文與一鍵配裝", "requires_build": true},
		{"id": "alchemy_lab", "tab": "alchemy", "title": "🧪 煉金屋／廚房", "desc": "煉製大小紅藍藥水與實戰補給品", "requires_build": true},
		{"id": "shop_stall", "tab": "shop", "title": "🪙 商店／交易站", "desc": "購買金鑰匙、基礎材料與素材交換", "requires_build": true},
		{"id": "talent_monument", "tab": "talent_tree", "title": "✨ 天賦石碑", "desc": "53 節點交聯天賦星盤、4 招主動技能與 3 組全套流派預設", "requires_build": true},
		{"id": "citizen_house", "tab": "residents", "title": "🏠 市民房屋", "desc": "居民職能加成檢視與 3 條村莊委託派遣（目前 %d 座）" % int(placed_counts.get("citizen_house", 0)), "requires_build": true},
		{"id": "lucky_stall", "tab": "lucky_slot", "title": "🎰 幸運拉霸攤", "desc": "金幣三軸拉霸抽裝（5/15 抽雙重保底）", "requires_build": true},
		{"id": "", "tab": "bounties", "title": "📜 冒險懸賞板", "desc": "3 張輪替契約（滿 3 單贈星鑽＋高階功能卡，可花金幣刷新）", "requires_build": false},
		{"id": "", "tab": "cosmetics", "title": "💎 星鑽外觀工坊", "desc": "切換勇者光環／拖尾／天色主題與領取繁榮星鑽", "requires_build": false},
		{"id": "", "tab": "codex", "title": "📖 冒險者圖鑑", "desc": "生涯統計、秘境歷史戰績、7 套裝與 16 怪物狩獵精通", "requires_build": false}
	]

	for f: Dictionary in facilities:
		var bid: String = str(f["id"])
		var target_tab: String = str(f["tab"])
		var req_b: bool = bool(f["requires_build"])
		var built_n: int = int(placed_counts.get(bid, 0))
		var is_ready: bool = (not req_b) or (built_n > 0)

		var fcard := PanelContainer.new()
		fcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fcard.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(
			Color(0.56, 0.90, 0.68, 0.78) if is_ready else Color(0.46, 0.48, 0.54, 0.58),
			0.78, 14, 10
		))
		fac_grid.add_child(fcard)

		var frow := HBoxContainer.new()
		frow.add_theme_constant_override("separation", 10)
		fcard.add_child(frow)

		var ftxt := VBoxContainer.new()
		ftxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ftxt.add_theme_constant_override("separation", 3)
		frow.add_child(ftxt)

		var ft_lbl := Label.new()
		ft_lbl.text = "%s%s" % [str(f["title"]), "（已建造）" if (req_b and built_n > 0) else ("（未建造）" if req_b else "")]
		ft_lbl.add_theme_font_size_override("font_size", 18)
		ft_lbl.modulate = Color(0.98, 0.94, 0.72) if is_ready else Color(0.72, 0.74, 0.80)
		ftxt.add_child(ft_lbl)

		var fd_lbl := Label.new()
		fd_lbl.text = str(f["desc"])
		fd_lbl.add_theme_font_size_override("font_size", 14)
		fd_lbl.modulate = Color(0.84, 0.88, 0.94) if is_ready else Color(0.64, 0.66, 0.72)
		fd_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ftxt.add_child(fd_lbl)

		var go_btn := Button.new()
		go_btn.custom_minimum_size = Vector2(108, 44)
		if is_ready:
			go_btn.text = "直接進入"
			go_btn.modulate = Color(0.72, 1.0, 0.78)
			go_btn.pressed.connect(func() -> void: open_tab(target_tab))
		else:
			go_btn.text = "待建造"
			go_btn.disabled = true
		frow.add_child(go_btn)


func _build_bounties() -> void:
	_add_resource_strip()
	var st: Dictionary = GameState.get_bounty_board_status()
	var entries: Array = st.get("entries", [])
	var streak_prog: int = int(st.get("streak_progress", 0))
	var streak_every: int = max(1, int(st.get("streak_every", 3)))
	var streak_gems: int = int(st.get("streak_gems", 15))
	var completed_total: int = int(st.get("completed_total", 0))
	var reroll_cost: int = int(st.get("reroll_gold_cost", 35))
	var cur_gold: int = int(GameState.player.get("materials", {}).get("gold", 0))

	var head_card := PanelContainer.new()
	head_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.58, 0.92, 0.82, 0.88), 0.84, 16, 12))
	body_container.add_child(head_card)
	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 14)
	head_card.add_child(head_row)

	var head_vb := VBoxContainer.new()
	head_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_vb.add_theme_constant_override("separation", 6)
	head_row.add_child(head_vb)

	var head_lbl := Label.new()
	head_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head_lbl.add_theme_font_size_override("font_size", 19)
	head_lbl.modulate = Color(0.95, 0.98, 0.86)
	head_lbl.text = "【連單獎勵進度】%d / %d（每完成 %d 單額外贈星鑽 +%d ＋ 隨機功能卡 ×1）｜累計完成：%d 單" % [
		streak_prog, streak_every, streak_every, streak_gems, completed_total
	]
	head_vb.add_child(head_lbl)

	var streak_bar := ProgressBar.new()
	streak_bar.custom_minimum_size = Vector2(0, 18)
	streak_bar.max_value = streak_every
	streak_bar.value = streak_prog
	streak_bar.show_percentage = false
	var sb_styles: Dictionary = UIThemeHelperRef.make_bar_style(Color(0.10, 0.14, 0.16, 0.9), Color(0.42, 0.92, 0.72, 1.0), 6)
	streak_bar.add_theme_stylebox_override("background", sb_styles["bg"])
	streak_bar.add_theme_stylebox_override("fill", sb_styles["fg"])
	head_vb.add_child(streak_bar)

	var reroll_btn := Button.new()
	reroll_btn.text = "🎲 刷新契約\n(%d 金幣)" % reroll_cost
	reroll_btn.custom_minimum_size = Vector2(154, 58)
	reroll_btn.disabled = cur_gold < reroll_cost
	reroll_btn.modulate = Color(1.0, 0.88, 0.45) if cur_gold >= reroll_cost else Color(0.75, 0.75, 0.78)
	reroll_btn.pressed.connect(func() -> void:
		var rr: Dictionary = GameState.refresh_bounty_board(true, rng)
		if bool(rr.get("ok", false)):
			SaveManager.save_game()
			AudioManager.play("coin")
			var msg_r: String = "已花費 %d 金幣刷新 %d 張未完成懸賞契約！" % [int(rr.get("gold_spent", reroll_cost)), int(rr.get("rerolled_count", 0))]
			feedback_label.text = msg_r
			message_emitted.emit(msg_r)
			_rebuild_content()
		else:
			AudioManager.play("error")
			feedback_label.text = str(rr.get("error", "無法刷新懸賞"))
	)
	head_row.add_child(reroll_btn)

	var grade_labels := {"bronze": "銅級", "silver": "銀級", "gold": "金級"}
	var grade_colors := {
		"bronze": Color(0.84, 0.62, 0.38),
		"silver": Color(0.68, 0.84, 1.0),
		"gold": Color(1.0, 0.84, 0.32)
	}

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	body_container.add_child(grid)

	for i in range(entries.size()):
		var slot_idx: int = i
		var e: Dictionary = entries[slot_idx]
		var def: Dictionary = e.get("def", {})
		var grade: String = str(def.get("grade", "bronze"))
		var g_col: Color = grade_colors.get(grade, Color(0.8, 0.8, 0.8))
		var prog: int = int(e.get("progress", 0))
		var target: int = max(1, int(e.get("target", 1)))
		var claimed: bool = bool(e.get("claimed", false))
		var claimable: bool = bool(e.get("claimable", false))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(280, 250)
		var b_col: Color = Color(0.45, 0.96, 0.66) if claimable else (Color(0.42, 0.44, 0.48) if claimed else g_col)
		card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(b_col, 0.88 if not claimed else 0.56, 16, 14))
		grid.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 8)
		card.add_child(vb)

		var badge := Label.new()
		badge.text = "[%s懸賞]%s" % [str(grade_labels.get(grade, grade)), "  ✨ 可領獎" if claimable else ("  ✓ 已領取" if claimed else "")]
		badge.add_theme_font_size_override("font_size", 16)
		badge.modulate = b_col.lightened(0.18)
		vb.add_child(badge)

		var t_lbl := Label.new()
		t_lbl.text = str(def.get("title_zh", str(e.get("id", "懸賞"))))
		t_lbl.add_theme_font_size_override("font_size", 22)
		t_lbl.modulate = Color(1.0, 0.95, 0.80)
		t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(t_lbl)

		var d_lbl := Label.new()
		d_lbl.text = str(def.get("desc_zh", ""))
		d_lbl.add_theme_font_size_override("font_size", 15)
		d_lbl.modulate = Color(0.86, 0.90, 0.96)
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(d_lbl)

		var p_bar := ProgressBar.new()
		p_bar.custom_minimum_size = Vector2(0, 18)
		p_bar.max_value = target
		p_bar.value = min(prog, target)
		p_bar.show_percentage = false
		var pb_styles: Dictionary = UIThemeHelperRef.make_bar_style(
			Color(0.12, 0.12, 0.16, 0.9),
			Color(0.36, 0.92, 0.56, 1.0) if claimable or claimed else g_col,
			6
		)
		p_bar.add_theme_stylebox_override("background", pb_styles["bg"])
		p_bar.add_theme_stylebox_override("fill", pb_styles["fg"])
		var p_lbl := Label.new()
		p_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		p_lbl.add_theme_font_size_override("font_size", 13)
		p_lbl.text = "%d / %d" % [min(prog, target), target]
		p_bar.add_child(p_lbl)
		vb.add_child(p_bar)

		var rew_d: Dictionary = def.get("rewards", {})
		var r_parts: PackedStringArray = []
		var r_mats: Dictionary = rew_d.get("materials", {})
		if not r_mats.is_empty():
			r_parts.append(DataDB.format_materials(r_mats))
		var r_cons: Dictionary = rew_d.get("consumables", {})
		for ck_v: Variant in r_cons.keys():
			r_parts.append("%s×%d" % [str(DataDB.get_item(str(ck_v)).get("name_zh", str(ck_v))), int(r_cons[ck_v])])
		var r_cards: Dictionary = rew_d.get("cards", {})
		if not r_cards.is_empty():
			r_parts.append(DataDB.format_craft_cards(r_cards))
		var r_gems: int = int(rew_d.get("gems", 0))
		if r_gems > 0:
			r_parts.append("星鑽×%d" % r_gems)

		var r_lbl := Label.new()
		r_lbl.text = "獎勵：" + "、".join(r_parts)
		r_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r_lbl.add_theme_font_size_override("font_size", 14)
		r_lbl.modulate = Color(1.0, 0.90, 0.56)
		vb.add_child(r_lbl)

		if claimable:
			var c_btn := Button.new()
			c_btn.text = "🎁 領取懸賞獎勵"
			c_btn.custom_minimum_size = Vector2(0, 48)
			c_btn.modulate = Color(0.58, 1.0, 0.72)
			c_btn.pressed.connect(func() -> void:
				var cr: Dictionary = GameState.claim_bounty(slot_idx, rng)
				if bool(cr.get("ok", false)):
					SaveManager.save_game()
					AudioManager.play("level_up" if bool(cr.get("streak_triggered", false)) else "chest")
					var msg_parts: PackedStringArray = ["已領取【%s】" % str(cr.get("title_zh", ""))]
					if int(cr.get("gems", 0)) > 0:
						msg_parts.append("星鑽 +%d" % int(cr["gems"]))
					if bool(cr.get("streak_triggered", false)):
						var sc_id: String = str(cr.get("streak_card_id", ""))
						var sc_name: String = str(DataDB.get_craft_card(sc_id).get("name_zh", sc_id)) if not sc_id.is_empty() else ""
						msg_parts.append("★滿 3 單連單大獎%s" % ("（＋%s）" % sc_name if not sc_name.is_empty() else ""))
					if bool(cr.get("board_rotated", false)):
						msg_parts.append("已自動更新新一輪 3 張契約！")
					var out_msg: String = "｜".join(msg_parts)
					feedback_label.text = out_msg
					message_emitted.emit(out_msg)
					_rebuild_content()
				else:
					AudioManager.play("error")
					feedback_label.text = str(cr.get("error", "無法領取"))
			)
			vb.add_child(c_btn)
		elif claimed:
			var done_btn := Button.new()
			done_btn.text = "✓ 已完成領取"
			done_btn.custom_minimum_size = Vector2(0, 44)
			done_btn.disabled = true
			vb.add_child(done_btn)
		else:
			var hint: String = str(def.get("action_hint", ""))
			var hint_btn := Button.new()
			hint_btn.custom_minimum_size = Vector2(0, 44)
			match hint:
				"open_forge":
					hint_btn.text = "前往鐵匠鋪 ▶"
					hint_btn.pressed.connect(func() -> void: open_tab("forge"))
				"go_tower":
					hint_btn.text = "前往主塔 ▶"
					hint_btn.pressed.connect(func() -> void:
						AudioManager.play("door")
						SceneRouter.go_to_tower()
					)
				"go_realm":
					hint_btn.text = "前往秘境（頂部列）"
					hint_btn.pressed.connect(func() -> void:
						AudioManager.play("tap")
						close()
						message_emitted.emit("請點擊家園上方「秘境」按鈕選擇起始層數進入隨機秘境！")
					)
				_:
					hint_btn.text = "進行中 (%d/%d)" % [prog, target]
					hint_btn.disabled = true
			vb.add_child(hint_btn)

	var note_lbl := Label.new()
	note_lbl.text = "※ 懸賞進度會於主塔、秘境、鐵匠鋪即時累計；若本輪 3 張契約全部完成領取，將自動補發新一輪 3 張不重複契約。\n※ 隨機秘境解鎖前僅會派發主塔與工坊相關契約，不會卡關。"
	note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_lbl.add_theme_font_size_override("font_size", 15)
	note_lbl.modulate = Color(0.76, 0.80, 0.88)
	body_container.add_child(note_lbl)





