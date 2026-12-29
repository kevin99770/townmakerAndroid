class_name EquipmentGridUI
extends RefCounted
## 共用格狀裝備欄與右側裝備詳情卡工具（鐵匠鋪／主塔戰鬥儲物／秘境儲物統一介面）。

const SpriteLibraryRef = preload("res://scripts/world/sprite_library.gd")


static func matches_filter(eq: Dictionary, filter_id: String) -> bool:
	if filter_id == "all" or filter_id.is_empty():
		return true
	var slot_v: String = str(eq.get("slot", DataDB.get_item(str(eq.get("item_id", ""))).get("slot", "")))
	if filter_id == "accessory":
		return slot_v == "accessory" or slot_v == "accessory_1" or slot_v == "accessory_2"
	return slot_v == filter_id


static func get_tier_color(tier_num: int) -> Color:
	for t_v: Variant in DataDB.affixes_data.get("affix_tiers", []):
		if typeof(t_v) == TYPE_DICTIONARY and int((t_v as Dictionary).get("tier", 0)) == tier_num:
			return Color(str((t_v as Dictionary).get("color_hex", "#ECEFF1")))
	return Color(0.88, 0.94, 1.0)


static func get_best_affix_tier(eq: Dictionary) -> int:
	var best: int = 0
	for a_v: Variant in eq.get("affixes", []):
		if typeof(a_v) != TYPE_DICTIONARY:
			continue
		var t: int = int((a_v as Dictionary).get("tier", 0))
		if t > 0 and (best == 0 or t < best):
			best = t
	return best


static func get_best_tier_badge(eq: Dictionary) -> Dictionary:
	var best: int = get_best_affix_tier(eq)
	if best == 1:
		return {"tier": 1, "text": "★T1", "color": Color(1.0, 0.68, 0.24), "bg": Color(0.28, 0.12, 0.04, 0.92)}
	if best == 2:
		return {"tier": 2, "text": "◆T2", "color": Color(0.86, 0.62, 1.0), "bg": Color(0.18, 0.08, 0.28, 0.90)}
	return {"tier": best, "text": "", "color": Color.WHITE, "bg": Color(0, 0, 0, 0)}


static func format_affix_entry(a: Dictionary, show_range: bool = true, show_roll_pct: bool = false) -> String:
	var is_ratio: bool = bool(a.get("is_ratio", false))
	var val_str: String = ("+%.0f%%" % (float(a.get("value", 0.0)) * 100.0)) if is_ratio else ("+%d" % int(a.get("value", 0)))
	var tier_lbl: String = str(a.get("tier_label", ""))
	var prefix: String = ("[%s] " % tier_lbl) if not tier_lbl.is_empty() else ""
	var range_str: String = ""
	if show_range and a.has("tier_min") and a.has("tier_max"):
		var pct_tag: String = ""
		if show_roll_pct:
			var lo_f: float = float(a["tier_min"])
			var hi_f: float = float(a["tier_max"])
			if hi_f > lo_f + 0.00001:
				var r_pct: float = clampf((float(a.get("value", lo_f)) - lo_f) / (hi_f - lo_f), 0.0, 1.0)
				pct_tag = "｜MAX!" if r_pct >= 0.999 else ("｜%.0f%%" % (r_pct * 100.0))
		if is_ratio:
			var r_lo: int = int(round(float(a["tier_min"]) * 100.0))
			var r_hi: int = int(round(float(a["tier_max"]) * 100.0))
			if r_hi > r_lo:
				range_str = "（%d%%～%d%%%s）" % [r_lo, r_hi, pct_tag]
		else:
			var f_lo: int = int(a["tier_min"])
			var f_hi: int = int(a["tier_max"])
			if f_hi > f_lo:
				range_str = "（%d～%d%s）" % [f_lo, f_hi, pct_tag]
	return "%s%s %s%s" % [prefix, str(a.get("name_zh", "")), val_str, range_str]


static func format_affixes(eq: Dictionary) -> String:
	var arr: Array = eq.get("affixes", [])
	if arr.is_empty():
		return "無詞綴"
	var parts: PackedStringArray = []
	for a_var: Variant in arr:
		parts.append(format_affix_entry(a_var as Dictionary, false))
	return "｜".join(parts)


static func format_base_stats(eq: Dictionary) -> String:
	var bs: Dictionary = DataDB.get_equipment_base_stats(eq)
	if bs.is_empty():
		return "無基礎屬性"
	var parts: PackedStringArray = []
	for k: Variant in bs.keys():
		parts.append(DataDB.format_stat_entry(str(k), float(bs[k])))
	return "、".join(parts)


static func compute_core_stats(eq: Variant) -> Dictionary:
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


static func get_compare_slot(candidate: Dictionary) -> String:
	var slot_type: String = str(candidate.get("slot", DataDB.get_item(str(candidate.get("item_id", ""))).get("slot", "weapon")))
	if slot_type == "accessory":
		var equip: Dictionary = GameState.player.get("equipment", {})
		return "accessory_1" if equip.get("accessory_1", null) == null else "accessory_2"
	return slot_type


static func format_equip_delta(candidate: Dictionary) -> String:
	var equip: Dictionary = GameState.player.get("equipment", {})
	var target_slot: String = get_compare_slot(candidate)
	var cur_eq: Variant = equip.get(target_slot, null)
	var c_stats: Dictionary = compute_core_stats(candidate)
	var o_stats: Dictionary = compute_core_stats(cur_eq)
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


static func make_item_grid_tile(
	eq_var: Variant,
	is_selected: bool,
	slot_label: String = "",
	tile_size: Vector2 = Vector2(92, 92),
	is_equipped: bool = false,
	custom_top_badge: String = "",
	custom_top_color: Color = Color(1.0, 0.90, 0.42),
	show_upgrade_arrow: bool = false
) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = tile_size
	btn.focus_mode = Control.FOCUS_NONE

	var has_item: bool = (typeof(eq_var) == TYPE_DICTIONARY)
	var border_col := Color(0.42, 0.38, 0.34, 0.65)
	var bg_col := Color(0.11, 0.09, 0.14, 0.78)
	var rid: String = "common"
	if has_item:
		var eq: Dictionary = eq_var
		rid = str(eq.get("rarity", "common"))
		var r_col: Color = DataDB.get_rarity_color(rid)
		border_col = Color(1.0, 0.88, 0.34, 1.0) if is_selected else Color(r_col.r, r_col.g, r_col.b, 0.88)
		bg_col = Color(0.22, 0.18, 0.12, 0.94) if is_selected else Color(r_col.r * 0.16 + 0.08, r_col.g * 0.14 + 0.07, r_col.b * 0.16 + 0.09, 0.88)
	elif is_selected:
		border_col = Color(1.0, 0.88, 0.34, 0.95)
		bg_col = Color(0.20, 0.17, 0.12, 0.88)

	for st_name: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var st := StyleBoxFlat.new()
		st.bg_color = bg_col.lightened(0.08) if st_name == "hover" else bg_col
		st.border_color = border_col
		st.set_border_width_all(3 if is_selected else 2)
		st.set_corner_radius_all(10)
		btn.add_theme_stylebox_override(st_name, st)

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 6)
	pad.add_theme_constant_override("margin_right", 6)
	pad.add_theme_constant_override("margin_top", 5)
	pad.add_theme_constant_override("margin_bottom", 5)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(pad)

	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 2)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(inner)

	if not has_item:
		var empty_top := Label.new()
		empty_top.text = slot_label
		empty_top.add_theme_font_size_override("font_size", 13)
		empty_top.modulate = Color(0.75, 0.72, 0.65)
		empty_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(empty_top)
		var empty_mid := Label.new()
		empty_mid.text = "空"
		empty_mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_mid.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
		empty_mid.add_theme_font_size_override("font_size", 22)
		empty_mid.modulate = Color(0.55, 0.54, 0.58, 0.75)
		empty_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(empty_mid)
		return btn

	var eq: Dictionary = eq_var
	var eq_iid: String = str(eq.get("item_id", ""))
	var item_def: Dictionary = DataDB.get_item(eq_iid)
	var eq_slot: String = str(eq.get("slot", item_def.get("slot", "weapon")))
	var ilvl: int = max(1, int(eq.get("item_level", 1)))
	var can_eq: bool = GameState.can_equip_item(eq)
	var r_col_t: Color = DataDB.get_rarity_color(rid)

	var top_bar := HBoxContainer.new()
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(top_bar)

	var is_fav: bool = bool(eq.get("is_favorite", false))
	var left_badge := Label.new()
	left_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_badge.add_theme_font_size_override("font_size", 11)
	left_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not custom_top_badge.is_empty():
		left_badge.text = ("⭐" + custom_top_badge) if is_fav else custom_top_badge
		left_badge.modulate = custom_top_color
	elif is_equipped:
		left_badge.text = ("⭐" + slot_label) if is_fav else slot_label
		left_badge.modulate = Color(1.0, 0.90, 0.52)
	elif is_fav:
		left_badge.text = "⭐鎖"
		left_badge.modulate = Color(1.0, 0.88, 0.34)
	elif not can_eq:
		left_badge.text = "🔒"
		left_badge.modulate = Color(1.0, 0.52, 0.48)
	elif rid == "set":
		left_badge.text = "✦套"
		left_badge.modulate = Color(0.46, 0.96, 0.56)
	elif not str(item_def.get("granted_skill_id", "")).is_empty():
		left_badge.text = "★技"
		left_badge.modulate = Color(0.58, 0.92, 1.0)
	elif not GameState.get_item_set_badges(eq_iid).is_empty():
		left_badge.text = "套"
		left_badge.modulate = Color(1.0, 0.86, 0.36)
	else:
		left_badge.text = ""
	top_bar.add_child(left_badge)

	var right_badge := Label.new()
	right_badge.add_theme_font_size_override("font_size", 11)
	right_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_equipped:
		var scnt: int = (eq.get("socketed_runes", []) as Array).size()
		var slim: int = DataDB.get_socket_limit(rid)
		right_badge.text = ("符%d/%d" % [scnt, slim]) if scnt > 0 else ("Lv.%d" % ilvl)
		right_badge.modulate = Color(0.76, 0.94, 1.0) if scnt > 0 else Color(0.90, 0.88, 0.80)
	else:
		var show_upg: bool = show_upgrade_arrow and can_eq
		right_badge.text = ("▲Lv.%d" % ilvl) if show_upg else ("Lv.%d" % ilvl)
		right_badge.modulate = Color(1.0, 0.56, 0.52) if not can_eq else (Color(0.45, 1.0, 0.62) if show_upg else Color(0.90, 0.88, 0.80))
	top_bar.add_child(right_badge)

	var eq_tex: Texture2D = SpriteLibraryRef.get_item_icon(item_def)
	if eq_tex != null:
		var icon_wrap := CenterContainer.new()
		icon_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(icon_wrap)
		var irec := TextureRect.new()
		irec.texture = eq_tex
		irec.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		irec.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		irec.custom_minimum_size = Vector2(44, 44)
		irec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_wrap.add_child(irec)
	else:
		var glyph := Label.new()
		glyph.text = "⚔" if eq_slot == "weapon" else ("🛡" if eq_slot == "armor" else "💍")
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.size_flags_vertical = Control.SIZE_EXPAND_FILL
		glyph.add_theme_font_size_override("font_size", 28)
		glyph.modulate = r_col_t.lightened(0.20)
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(glyph)

	var raw_name: String = str(eq.get("name_zh", ""))
	if raw_name.contains("的"):
		raw_name = raw_name.split("的")[1]
	var nm := Label.new()
	nm.text = raw_name.left(4)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 12)
	nm.modulate = Color(1.0, 0.62, 0.58) if (not is_equipped and not can_eq) else r_col_t.lightened(0.22)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(nm)

	# 含 T1 / T2 頂階詞綴時，於方格右側疊加醒目階級角標
	var tier_badge: Dictionary = get_best_tier_badge(eq)
	var tb_text: String = str(tier_badge.get("text", ""))
	if not tb_text.is_empty():
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.anchor_left = 1.0
		pill.anchor_right = 1.0
		pill.anchor_top = 0.0
		pill.anchor_bottom = 0.0
		pill.offset_left = -36.0
		pill.offset_right = -4.0
		pill.offset_top = 20.0
		pill.offset_bottom = 36.0
		var ps := StyleBoxFlat.new()
		ps.bg_color = tier_badge["bg"] as Color
		ps.border_color = tier_badge["color"] as Color
		ps.set_border_width_all(1)
		ps.set_corner_radius_all(5)
		ps.content_margin_left = 2.0
		ps.content_margin_right = 2.0
		ps.content_margin_top = 0.0
		ps.content_margin_bottom = 0.0
		pill.add_theme_stylebox_override("panel", ps)
		btn.add_child(pill)

		var pl := Label.new()
		pl.text = tb_text
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pl.add_theme_font_size_override("font_size", 10)
		pl.modulate = tier_badge["color"] as Color
		pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(pl)

	return btn


static func populate_readonly_detail(
	dbox: VBoxContainer,
	eq_var: Variant,
	context_label: String,
	note_text: String,
	compare_vs_equipped: bool = true
) -> void:
	for ch: Node in dbox.get_children():
		ch.queue_free()

	var slot_labels := {"weapon": "武器", "armor": "防具", "accessory_1": "飾品1", "accessory_2": "飾品2", "accessory": "飾品"}
	if typeof(eq_var) != TYPE_DICTIONARY:
		var empty_hdr := Label.new()
		empty_hdr.text = "【%s】目前為空" % context_label
		empty_hdr.add_theme_font_size_override("font_size", 21)
		empty_hdr.modulate = Color(1.0, 0.90, 0.58)
		dbox.add_child(empty_hdr)
		var empty_tip := Label.new()
		empty_tip.text = "點選左側任一裝備方格，即可在此檢視完整基礎數值、詞綴、差值比較與符文。"
		empty_tip.add_theme_font_size_override("font_size", 17)
		empty_tip.modulate = Color(0.84, 0.86, 0.90)
		empty_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dbox.add_child(empty_tip)
		return

	var eq: Dictionary = eq_var
	var iid: String = str(eq.get("item_id", ""))
	var item_def: Dictionary = DataDB.get_item(iid)
	var rid: String = str(eq.get("rarity", "common"))
	var rcol: Color = DataDB.get_rarity_color(rid)
	var eq_slot: String = str(eq.get("slot", item_def.get("slot", "weapon")))
	var ilvl: int = max(1, int(eq.get("item_level", 1)))
	var req_lvl: int = max(1, int(eq.get("req_level", 1)))
	var can_eq: bool = GameState.can_equip_item(eq)

	var d_hdr := HBoxContainer.new()
	d_hdr.add_theme_constant_override("separation", 10)
	dbox.add_child(d_hdr)
	var tex: Texture2D = SpriteLibraryRef.get_item_icon(item_def)
	if tex != null:
		var ir := TextureRect.new()
		ir.texture = tex
		ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ir.custom_minimum_size = Vector2(54, 54)
		d_hdr.add_child(ir)
	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_hdr.add_child(title_vb)
	var title_l := Label.new()
	title_l.text = "[Lv.%d %s] %s" % [ilvl, DataDB.get_rarity_display_name(rid), str(eq.get("name_zh", ""))]
	title_l.add_theme_font_size_override("font_size", 20)
	title_l.modulate = rcol.lightened(0.22)
	title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_vb.add_child(title_l)
	var LootGenRef = preload("res://scripts/core/loot_generator.gd")
	var rq: Dictionary = LootGenRef.evaluate_equipment_roll_quality(eq)
	var eq_score: float = GameState.get_equipment_power_score(eq)
	var q_tag: String = ("｜評等【%s %s %.0f%%】" % [str(rq["grade"]), str(rq["grade_zh"]), float(rq["score_pct"])]) if bool(rq.get("has_quality", false)) else ""
	var sub_l := Label.new()
	sub_l.text = "%s｜部位：%s｜需求 Lv.%d%s｜裝評 %.1f%s" % [
		context_label,
		str(slot_labels.get(eq_slot, eq_slot)),
		req_lvl,
		"" if can_eq else "（等級不足）",
		eq_score,
		q_tag
	]
	sub_l.add_theme_font_size_override("font_size", 15)
	sub_l.modulate = Color(1.0, 0.56, 0.52) if (compare_vs_equipped and not can_eq) else Color(0.84, 0.86, 0.90)
	sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_vb.add_child(sub_l)

	var base_l := Label.new()
	base_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	base_l.add_theme_font_size_override("font_size", 17)
	var delta_line: String = ("\n" + format_equip_delta(eq)) if compare_vs_equipped else ""
	base_l.text = "基礎屬性：%s%s" % [format_base_stats(eq), delta_line]
	base_l.modulate = Color(0.95, 0.96, 0.88)
	dbox.add_child(base_l)

	var affixes: Array = eq.get("affixes", [])
	var af_hdr := Label.new()
	var div_hint: String = str(rq.get("divine_hint", ""))
	af_hdr.text = "【詞綴（%d 條）%s】" % [affixes.size(), (" — " + div_hint) if not div_hint.is_empty() else ""]
	af_hdr.add_theme_font_size_override("font_size", 16)
	af_hdr.modulate = Color(str(rq.get("color_hex", "#C2E5FF"))) if bool(rq.get("has_quality", false)) else Color(0.76, 0.90, 1.0)
	dbox.add_child(af_hdr)
	if affixes.is_empty():
		var no_af := Label.new()
		no_af.text = "• 無詞綴"
		no_af.add_theme_font_size_override("font_size", 15)
		no_af.modulate = Color(0.72, 0.74, 0.80)
		dbox.add_child(no_af)
	else:
		for a_v: Variant in affixes:
			var a: Dictionary = a_v
			var afl := Label.new()
			afl.text = "• " + format_affix_entry(a, true, true)
			afl.add_theme_font_size_override("font_size", 16)
			afl.modulate = get_tier_color(int(a.get("tier", 0))) if a.has("tier") else Color(0.88, 0.94, 1.0)
			dbox.add_child(afl)

	var socketed: Array = eq.get("socketed_runes", [])
	var limit: int = DataDB.get_socket_limit(rid)
	var r_names: PackedStringArray = []
	for sid_v: Variant in socketed:
		r_names.append(str(DataDB.get_rune(str(sid_v)).get("name_zh", str(sid_v))))
	var extra_lines: PackedStringArray = ["符文插槽（%d/%d）：%s" % [socketed.size(), limit, "、".join(r_names) if not r_names.is_empty() else "空"]]
	var set_badges: PackedStringArray = GameState.get_item_set_badges(iid)
	if not set_badges.is_empty():
		extra_lines.append("◆ 套裝共鳴：%s" % "、".join(set_badges))
	var gsid: String = str(item_def.get("granted_skill_id", ""))
	if not gsid.is_empty():
		var sdef: Dictionary = DataDB.get_skill(gsid)
		extra_lines.append("★ 裝備技能：【%s】— %s" % [str(sdef.get("name_zh", gsid)), str(sdef.get("desc", ""))])
	var extra_l := Label.new()
	extra_l.text = "\n".join(extra_lines)
	extra_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	extra_l.add_theme_font_size_override("font_size", 15)
	extra_l.modulate = Color(0.92, 0.88, 0.72)
	dbox.add_child(extra_l)

	if not note_text.is_empty():
		var note_l := Label.new()
		note_l.text = note_text
		note_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note_l.add_theme_font_size_override("font_size", 15)
		note_l.modulate = Color(1.0, 0.78, 0.48)
		dbox.add_child(note_l)
