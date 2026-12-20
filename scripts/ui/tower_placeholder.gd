extends Control
## Milestone 0 固定主塔佔位畫面：驗證非戰鬥隨時回家園、戰鬥禁離／無撤退與死亡退回主題首層。

var info_label: Label
var status_label: Label


func _ready() -> void:
	_build_ui()
	GameState.state_changed.connect(_refresh)
	SceneRouter.transition_blocked.connect(_on_transition_blocked)
	_refresh()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.14, 0.14, 0.19, 1.0)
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
	title.text = "固定主塔（Classic Tower — Milestone 0 驗證頁）"
	title.add_theme_font_size_override("font_size", 42)
	root.add_child(title)

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 26)
	root.add_child(info_label)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 20)
	root.add_child(row1)

	var up_btn := Button.new()
	up_btn.text = "模擬上樓 (+1F)"
	up_btn.custom_minimum_size = Vector2(260, 70)
	up_btn.pressed.connect(func() -> void:
		GameState.set_tower_floor(int(GameState.tower.get("current_floor", 1)) + 1)
		status_label.text = "已移動至第 %d 層" % int(GameState.tower.get("current_floor", 1))
	)
	row1.add_child(up_btn)

	var combat_btn := Button.new()
	combat_btn.text = "切換模擬戰鬥中狀態"
	combat_btn.custom_minimum_size = Vector2(300, 70)
	combat_btn.pressed.connect(func() -> void:
		GameState.is_in_combat = not GameState.is_in_combat
		status_label.text = "模擬狀態：%s" % ("戰鬥中（禁止回家園／無撤退）" if GameState.is_in_combat else "非戰鬥（可免費回家園）")
		_refresh()
	)
	row1.add_child(combat_btn)

	var death_btn := Button.new()
	death_btn.text = "模擬主塔死亡（回主題首層）"
	death_btn.custom_minimum_size = Vector2(340, 70)
	death_btn.pressed.connect(func() -> void:
		var respawn_floor: int = GameState.handle_tower_death()
		status_label.text = "已退回主題區第一層：%dF" % respawn_floor
	)
	row1.add_child(death_btn)

	var home_btn := Button.new()
	home_btn.text = "切換回家園（保留進度）"
	home_btn.custom_minimum_size = Vector2(340, 76)
	home_btn.pressed.connect(func() -> void: SceneRouter.go_to_homeland())
	root.add_child(home_btn)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 24)
	status_label.modulate = Color(0.95, 0.78, 0.42)
	root.add_child(status_label)


func _refresh() -> void:
	var floor_num: int = int(GameState.tower.get("current_floor", 1))
	var theme: Dictionary = DataDB.get_theme_for_floor(floor_num)
	info_label.text = "目前樓層：%dF\n主題區：%s（%s｜首層 %dF）\n是否戰鬥中：%s" % [
		floor_num,
		str(theme.get("name_zh", "")),
		DataDB.get_element_display_name(str(theme.get("element", "physical"))),
		int(theme.get("start_floor", 1)),
		"是（禁離開）" if GameState.is_in_combat else "否（可隨時回家）"
	]


func _on_transition_blocked(reason: String) -> void:
	status_label.text = "操作被阻擋：%s" % reason
