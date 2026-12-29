class_name TacticalGuideModal
extends RefCounted
## 共用戰鬥戰術手冊彈窗（主塔獨立戰鬥與隨機秘境共用）：資料驅動列出出戰技能詳解、異常狀態規則、套裝共鳴、遺物與本局秘境增益。

const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")
const TouchScrollContainerRef = preload("res://scripts/ui/touch_scroll_container.gd")
const CombatEngineRef = preload("res://scripts/core/combat_engine.gd")

const MODAL_NAME := "TacticalGuideModal"


static func open(parent: Node, hero_unit: Dictionary, enemy_unit: Dictionary = {}, mode: String = "tower") -> CanvasLayer:
	var old_m: Node = parent.get_node_or_null(MODAL_NAME)
	if old_m != null:
		old_m.queue_free()

	var layer := CanvasLayer.new()
	layer.name = MODAL_NAME
	layer.layer = 24
	parent.add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.03, 0.03, 0.07, 0.80)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 96)
	margin.add_theme_constant_override("margin_right", 96)
	margin.add_theme_constant_override("margin_top", 50)
	margin.add_theme_constant_override("margin_bottom", 50)
	layer.add_child(margin)
	UIThemeHelperRef.apply_safe_margins(margin, 96, 50, 96, 50)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UIThemeHelperRef.make_wood_panel(0.96, 16, 0, 0))
	margin.add_child(frame)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 24)
	pad.add_theme_constant_override("margin_right", 24)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 18)
	frame.add_child(pad)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	pad.add_child(root_vb)

	var hdr := HBoxContainer.new()
	root_vb.add_child(hdr)

	var title := Label.new()
	title.text = "ℹ 戰術手冊（出戰技能詳解・異常狀態規則・套裝與遺物）"
	title.add_theme_font_size_override("font_size", 25)
	title.modulate = Color(1.0, 0.90, 0.56)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "關閉"
	close_btn.custom_minimum_size = Vector2(110, 44)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play("tap")
		layer.queue_free()
	)
	hdr.add_child(close_btn)

	var scroll: ScrollContainer = TouchScrollContainerRef.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	# 1. 目前出戰技能詳解（資料驅動）
	var sk_hdr := Label.new()
	sk_hdr.text = "【目前出戰主動技能詳解（含實際耗魔、冷卻與特殊機制）】"
	sk_hdr.add_theme_font_size_override("font_size", 20)
	sk_hdr.modulate = Color(0.72, 0.94, 1.0)
	body.add_child(sk_hdr)

	var skill_ids: Array[String] = GameState.get_combat_skill_bar()
	for sid: String in skill_ids:
		var sk: Dictionary = DataDB.get_skill(sid)
		if sk.is_empty():
			continue
		var sk_lv: int = GameState.get_skill_level(sid)
		var eff_mp: int = CombatEngineRef.get_actor_skill_mp_cost(sk, hero_unit, DataDB.combat_balance)
		var elem_id: String = str(sk.get("element", "physical"))
		var el_col := Color(str(DataDB.get_element(elem_id).get("color_hex", "#CFD8DC")))
		var tags: PackedStringArray = []
		tags.append("Lv.%d" % sk_lv)
		tags.append("屬性：%s" % DataDB.get_element_display_name(elem_id))
		tags.append("MP %d" % eff_mp)
		tags.append("CD %d回合" % int(sk.get("cooldown", 0)))
		if mode == "realm":
			tags.append("射程 %d格" % DataDB.get_skill_range(sid))
		var hits_n: int = int(sk.get("hits", 1))
		if hits_n > 1:
			tags.append("%d段連擊" % hits_n)
		if bool(sk.get("cannot_be_dodged", false)):
			tags.append("必中")
		if float(sk.get("bonus_crit_chance", 0.0)) > 0.001:
			tags.append("額外暴率+%.0f%%" % (float(sk["bonus_crit_chance"]) * 100.0))
		if float(sk.get("bonus_lifesteal", 0.0)) > 0.001:
			tags.append("額外吸血+%.0f%%" % (float(sk["bonus_lifesteal"]) * 100.0))
		if int(sk.get("shield_on_hit", 0)) > 0:
			tags.append("命中護盾+%d" % int(sk["shield_on_hit"]))
		if bool(sk.get("bonus_vs_any_debuff", false)):
			tags.append("對異常目標追擊")
		var sk_card := PanelContainer.new()
		sk_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(el_col.r, el_col.g, el_col.b, 0.72), 0.78, 14, 8))
		body.add_child(sk_card)
		var sk_lbl := Label.new()
		sk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sk_lbl.add_theme_font_size_override("font_size", 17)
		var eq_pfx: String = "★[裝備技] " if str(sk.get("source_type", "base")) == "equipment" else ""
		sk_lbl.text = "%s%s（%s）\n%s" % [
			eq_pfx,
			str(sk.get("name_zh", sid)),
			"｜".join(tags),
			str(sk.get("desc", ""))
		]
		sk_lbl.modulate = Color(0.96, 0.96, 0.90)
		sk_card.add_child(sk_lbl)

	# 2. 場上即時異常與 5 大異常狀態規則速查
	var st_hdr := Label.new()
	st_hdr.text = "\n【異常狀態速查與進階連段（潮濕＋水／冰技 → 冰凍跳過 1 回合！）】"
	st_hdr.add_theme_font_size_override("font_size", 20)
	st_hdr.modulate = Color(1.0, 0.86, 0.54)
	body.add_child(st_hdr)

	var active_lines: PackedStringArray = []
	active_lines.append("• 勇者目前狀態：%s" % _format_unit_statuses(hero_unit))
	if not enemy_unit.is_empty():
		active_lines.append("• 目標敵人狀態：%s" % _format_unit_statuses(enemy_unit))
	var act_card := PanelContainer.new()
	act_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.58, 0.82, 0.98, 0.68), 0.76, 14, 8))
	body.add_child(act_card)
	var act_lbl := Label.new()
	act_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	act_lbl.add_theme_font_size_override("font_size", 17)
	act_lbl.text = "\n".join(active_lines)
	act_lbl.modulate = Color(0.92, 0.96, 1.0)
	act_card.add_child(act_lbl)

	for st_id: String in ["burn", "poison", "wet", "freeze", "armor_break"]:
		var sdef: Dictionary = DataDB.get_status(st_id)
		if sdef.is_empty():
			continue
		var st_l := Label.new()
		st_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		st_l.add_theme_font_size_override("font_size", 16)
		st_l.text = "• 【%s】上限 %d 層｜持續 %d 回合 — %s" % [
			str(sdef.get("name_zh", st_id)),
			int(sdef.get("max_stacks", 1)),
			int(sdef.get("default_duration", 1)),
			str(sdef.get("desc", ""))
		]
		st_l.modulate = Color(0.90, 0.92, 0.96)
		body.add_child(st_l)

	# 3. 生效中的套裝共鳴、全局遺物與秘境當局增益
	var syn_hdr := Label.new()
	syn_hdr.text = "\n【已啟動套裝・全局遺物與特殊增益】"
	syn_hdr.add_theme_font_size_override("font_size", 20)
	syn_hdr.modulate = Color(0.68, 0.98, 0.76)
	body.add_child(syn_hdr)

	var syn_lines: PackedStringArray = []
	for s_entry: Dictionary in GameState.get_active_equipment_sets():
		if bool(s_entry.get("active", false)):
			var sd: Dictionary = s_entry["def"]
			syn_lines.append("★ 套裝【%s】：%s" % [str(sd.get("name_zh", "")), str(sd.get("desc", ""))])
	for rid_v: Variant in GameState.player.get("relics", []):
		var rd: Dictionary = DataDB.get_relic(str(rid_v))
		if not rd.is_empty():
			syn_lines.append("◆ 遺物【%s】：%s" % [str(rd.get("name_zh", str(rid_v))), str(rd.get("desc", ""))])
	if mode == "realm":
		var rb: Dictionary = GameState.realm.get("run_buffs", {})
		if not rb.is_empty():
			var rb_parts: PackedStringArray = []
			for bk_v: Variant in rb.keys():
				rb_parts.append(DataDB.format_stat_entry(str(bk_v), float(rb[bk_v])))
			syn_lines.append("✨ 本局秘境奇遇增益：%s" % "、".join(rb_parts))
	if syn_lines.is_empty():
		syn_lines.append("目前尚未啟動裝備套裝或持有全局遺物（擊敗主塔 5/10/15/20F 頭目必掉遺物）。")

	var syn_card := PanelContainer.new()
	syn_card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.54, 0.88, 0.62, 0.65), 0.74, 14, 8))
	body.add_child(syn_card)
	var syn_lbl := Label.new()
	syn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	syn_lbl.add_theme_font_size_override("font_size", 17)
	syn_lbl.text = "\n".join(syn_lines)
	syn_lbl.modulate = Color(0.94, 0.98, 0.90)
	syn_card.add_child(syn_lbl)

	return layer


static func _format_unit_statuses(unit: Dictionary) -> String:
	var st_dict: Dictionary = unit.get("statuses", {})
	if st_dict.is_empty():
		return "無"
	var parts: PackedStringArray = []
	for sid_v: Variant in st_dict.keys():
		var sid: String = str(sid_v)
		var info: Dictionary = st_dict[sid_v]
		var def: Dictionary = DataDB.get_status(sid)
		parts.append("%s×%d（剩%d回合）" % [str(def.get("name_zh", sid)), int(info.get("stacks", 1)), int(info.get("duration", 1))])
	return "、".join(parts)
