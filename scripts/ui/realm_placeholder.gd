extends Control
## Milestone 0 隨機秘境佔位畫面：驗證環境快照鎖定、禁止中途回家與通關／撤退／死亡結算比例。

var info_label: Label
var status_label: Label


func _ready() -> void:
	_build_ui()
	GameState.state_changed.connect(_refresh)
	SceneRouter.transition_blocked.connect(_on_transition_blocked)
	_refresh()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.20, 0.14, 0.16, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 64)
	margin.add_theme_constant_override("margin_right", 64)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 48)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 24)
	margin.add_child(root)

	var title := Label.new()
	title.text = "隨機秘境（Random Realm — Milestone 0 驗證頁）"
	title.add_theme_font_size_override("font_size", 42)
	root.add_child(title)

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 25)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(info_label)

	var loot_row := HBoxContainer.new()
	loot_row.add_theme_constant_override("separation", 20)
	root.add_child(loot_row)

	var mat_btn := Button.new()
	mat_btn.text = "模擬拾取 10 火靈碎片"
	mat_btn.custom_minimum_size = Vector2(300, 68)
	mat_btn.pressed.connect(func() -> void:
		GameState.add_realm_pending_material("fire_shard", 10)
		status_label.text = "已加入臨時背包：+10 火靈碎片"
	)
	loot_row.add_child(mat_btn)

	var eq_btn := Button.new()
	eq_btn.text = "模擬拾取 1 件新裝備"
	eq_btn.custom_minimum_size = Vector2(300, 68)
	eq_btn.pressed.connect(func() -> void:
		GameState.add_realm_pending_equipment({"item_id": "starter_sword", "name_zh": "秘境短劍", "rarity": "magic", "affixes": []})
		status_label.text = "已加入臨時背包：+1 件新裝備"
	)
	loot_row.add_child(eq_btn)

	var blocked_home_btn := Button.new()
	blocked_home_btn.text = "嘗試中途暫存回家園（應被阻擋）"
	blocked_home_btn.custom_minimum_size = Vector2(400, 68)
	blocked_home_btn.pressed.connect(func() -> void: SceneRouter.go_to_homeland())
	loot_row.add_child(blocked_home_btn)

	var exit_row := HBoxContainer.new()
	exit_row.add_theme_constant_override("separation", 24)
	root.add_child(exit_row)

	var clear_btn := Button.new()
	clear_btn.text = "通關出口（100% 材料＋新裝）"
	clear_btn.custom_minimum_size = Vector2(340, 76)
	clear_btn.pressed.connect(func() -> void: SceneRouter.exit_realm("clear"))
	exit_row.add_child(clear_btn)

	var retreat_btn := Button.new()
	retreat_btn.text = "主動撤退（70% 材料＋新裝）"
	retreat_btn.custom_minimum_size = Vector2(340, 76)
	retreat_btn.pressed.connect(func() -> void: SceneRouter.exit_realm("retreat"))
	exit_row.add_child(retreat_btn)

	var death_btn := Button.new()
	death_btn.text = "模擬死亡（20% 材料、失新裝）"
	death_btn.custom_minimum_size = Vector2(340, 76)
	death_btn.pressed.connect(func() -> void: SceneRouter.exit_realm("death"))
	exit_row.add_child(death_btn)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 24)
	status_label.modulate = Color(0.95, 0.72, 0.45)
	root.add_child(status_label)


func _refresh() -> void:
	var pending: Dictionary = GameState.realm.get("pending_loot", {"materials": {}, "equipment": []})
	info_label.text = "秘境種子：%d\n鎖定環境快照：%s\n臨時背包材料：%s\n臨時背包新裝備數：%d" % [
		int(GameState.realm.get("seed", 0)),
		JSON.stringify(GameState.realm.get("env_snapshot", {})),
		JSON.stringify(pending.get("materials", {})),
		(pending.get("equipment", []) as Array).size()
	]


func _on_transition_blocked(reason: String) -> void:
	status_label.text = "操作被阻擋：%s" % reason
