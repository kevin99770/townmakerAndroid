class_name RealmBoonModal
extends RefCounted
## 隨機秘境三選一局內聖印（Run Boons）選擇彈窗：橫式 3 欄展示流派稀有度，支援重抽與略過回血（零閉包循環參照）。

const UIThemeHelperRef = preload("res://scripts/ui/ui_theme_helper.gd")

const MODAL_NAME := "RealmBoonModal"


static func open(
	parent: Node,
	choices: Array,
	rerolls_left: int,
	on_pick: Callable,
	on_reroll: Callable,
	on_skip: Callable
) -> CanvasLayer:
	var old_m: Node = parent.get_node_or_null(MODAL_NAME)
	if old_m != null:
		old_m.queue_free()

	var layer := CanvasLayer.new()
	layer.name = MODAL_NAME
	layer.layer = 29
	parent.add_child(layer)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.03, 0.02, 0.08, 0.84)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dimmer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 96)
	margin.add_theme_constant_override("margin_right", 96)
	margin.add_theme_constant_override("margin_top", 70)
	margin.add_theme_constant_override("margin_bottom", 70)
	layer.add_child(margin)
	UIThemeHelperRef.apply_safe_margins(margin, 96, 70, 96, 70)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(Color(0.86, 0.64, 1.0, 0.94), 0.96, 30, 24))
	margin.add_child(frame)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 18)
	frame.add_child(root_vb)

	var title := Label.new()
	title.text = "✦ 秘境聖印覺醒 — 請選擇 1 項本局強化"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.modulate = Color(1.0, 0.90, 0.56)
	root_vb.add_child(title)

	var sub := Label.new()
	sub.text = "聖印僅於本趟秘境生效，離場結算即清空；搭配不同聖印可構築專屬流派！"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	sub.modulate = Color(0.84, 0.88, 0.96)
	root_vb.add_child(sub)

	var cards_row := HBoxContainer.new()
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_row.add_theme_constant_override("separation", 18)
	root_vb.add_child(cards_row)

	var rar_labels := {"common": "普通聖印", "rare": "稀有聖印", "epic": "史詩聖印"}
	var rar_colors := {
		"common": Color(0.45, 0.78, 1.0),
		"rare": Color(1.0, 0.82, 0.34),
		"epic": Color(0.88, 0.48, 1.0)
	}
	var arch_labels := {
		"reaction": "元素連鎖",
		"burst": "爆發處決",
		"fortress": "堅壁反制",
		"sustain": "續航回能",
		"greed": "秘寶貪婪"
	}

	for entry_v: Variant in choices:
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		var boon: Dictionary = entry_v
		var bid: String = str(boon.get("id", ""))
		var rar: String = str(boon.get("rarity", "common"))
		var arch: String = str(boon.get("archetype", "burst"))
		var border_col: Color = rar_colors.get(rar, Color(0.75, 0.85, 1.0))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UIThemeHelperRef.make_slate_panel(border_col, 0.88, 22, 18))
		cards_row.add_child(card)

		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 12)
		card.add_child(cvb)

		var badge_lbl := Label.new()
		badge_lbl.text = "[%s｜%s]" % [str(rar_labels.get(rar, rar)), str(arch_labels.get(arch, arch))]
		badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge_lbl.add_theme_font_size_override("font_size", 17)
		badge_lbl.modulate = border_col.lightened(0.18)
		cvb.add_child(badge_lbl)

		var name_lbl := Label.new()
		name_lbl.text = str(boon.get("name_zh", bid))
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 28)
		name_lbl.modulate = Color(1.0, 0.96, 0.86)
		cvb.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(boon.get("desc", ""))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.add_theme_font_size_override("font_size", 20)
		desc_lbl.modulate = Color(0.92, 0.94, 0.98)
		cvb.add_child(desc_lbl)

		var pick_btn := Button.new()
		pick_btn.text = "選擇此聖印"
		pick_btn.custom_minimum_size = Vector2(0, 58)
		pick_btn.modulate = border_col.lightened(0.24)
		pick_btn.pressed.connect(func() -> void:
			layer.queue_free()
			if on_pick.is_valid():
				on_pick.call(bid)
		)
		cvb.add_child(pick_btn)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 20)
	root_vb.add_child(foot)

	var reroll_btn := Button.new()
	reroll_btn.text = "🎲 重抽聖印（剩 %d 次）" % max(0, rerolls_left)
	reroll_btn.custom_minimum_size = Vector2(250, 52)
	reroll_btn.disabled = rerolls_left <= 0
	reroll_btn.modulate = Color(0.84, 0.94, 1.0) if rerolls_left > 0 else Color(0.70, 0.72, 0.78)
	reroll_btn.pressed.connect(func() -> void:
		layer.queue_free()
		if on_reroll.is_valid():
			on_reroll.call()
	)
	foot.add_child(reroll_btn)

	var skip_btn := Button.new()
	skip_btn.text = "略過並回復 20% HP"
	skip_btn.custom_minimum_size = Vector2(250, 52)
	skip_btn.modulate = Color(0.68, 1.0, 0.78)
	skip_btn.pressed.connect(func() -> void:
		layer.queue_free()
		if on_skip.is_valid():
			on_skip.call()
	)
	foot.add_child(skip_btn)

	return layer
