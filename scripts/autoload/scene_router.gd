extends Node
## 管理家園、固定主塔與隨機秘境之間的場景切換與規則檢查。

signal transition_blocked(reason: String)

const SCENE_PATHS := {
	"homeland": "res://scenes/homeland/homeland.tscn",
	"tower": "res://scenes/tower/tower.tscn",
	"realm": "res://scenes/realm/realm.tscn"
}

var last_realm_summary: Dictionary = {}


func go_to_initial_scene() -> void:
	if SaveManager.has_save():
		SaveManager.load_game()

	var target: String = GameState.active_scene
	if not SCENE_PATHS.has(target):
		target = "homeland"
	# 若舊存檔停在進行中的秘境但未啟用，安全退回家園
	if target == "realm" and not bool(GameState.realm.get("active", false)):
		target = "homeland"

	_change_scene_immediate(target)


func go_to_homeland() -> bool:
	if not GameState.can_switch_to_home():
		var msg: String = "戰鬥中禁止切換回家園（主塔無撤退）！" if GameState.active_scene == "tower" else "隨機秘境中途不可暫存回家園，請使用「主動撤退」或尋找「通關出口」。"
		transition_blocked.emit(msg)
		return false

	return _change_scene_immediate("homeland")


func go_to_tower() -> bool:
	if GameState.active_scene == "realm" and bool(GameState.realm.get("active", false)):
		transition_blocked.emit("請先結束或撤退目前的隨機秘境。")
		return false
	return _change_scene_immediate("tower")


func enter_new_realm(custom_seed: int = 0) -> bool:
	if GameState.active_scene == "tower" and GameState.is_in_combat:
		transition_blocked.emit("戰鬥中無法離開主塔進入秘境！")
		return false
	GameState.start_realm_run(custom_seed)
	return _change_scene_immediate("realm")


func exit_realm(exit_type: String) -> Dictionary:
	last_realm_summary = GameState.settle_realm_exit(exit_type)
	_change_scene_immediate("homeland")
	return last_realm_summary


func _change_scene_immediate(scene_key: String) -> bool:
	if not SCENE_PATHS.has(scene_key):
		push_error("未知的場景鍵值：%s" % scene_key)
		return false

	GameState.active_scene = scene_key
	SaveManager.save_game()

	var err: Error = get_tree().change_scene_to_file(str(SCENE_PATHS[scene_key]))
	if err != OK:
		push_error("切換場景失敗：%s (error=%d)" % [scene_key, err])
		return false
	return true
