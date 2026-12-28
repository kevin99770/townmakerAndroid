extends Node
## 管理家園、固定主塔與隨機秘境之間的場景切換與規則檢查。

signal transition_blocked(reason: String)

const SCENE_PATHS := {
	"homeland": "res://scenes/homeland/homeland.tscn",
	"tower": "res://scenes/tower/tower.tscn",
	"realm": "res://scenes/realm/realm.tscn",
	"combat": "res://scenes/combat/combat_screen.tscn"
}

var last_realm_summary: Dictionary = {}
var last_tower_notice: String = ""


func go_to_initial_scene() -> void:
	if SaveManager.has_save():
		SaveManager.load_game()

	var target: String = GameState.active_scene
	if not SCENE_PATHS.has(target) or target == "combat":
		target = "homeland"
	# 若舊存檔停在進行中的秘境但未啟用，安全退回家園
	if target == "realm" and not bool(GameState.realm.get("active", false)):
		target = "homeland"

	_change_scene_immediate(target)


func go_to_homeland() -> bool:
	if not GameState.can_switch_to_home():
		var msg: String = "戰鬥中禁止切換回家園（主塔無撤退）！" if GameState.active_scene in ["tower", "combat"] else "隨機秘境中途不可暫存回家園，請使用「主動撤退」或尋找「通關出口」。"
		transition_blocked.emit(msg)
		return false

	return _change_scene_immediate("homeland")


func go_to_tower() -> bool:
	if GameState.active_scene == "realm" and bool(GameState.realm.get("active", false)):
		transition_blocked.emit("請先結束或撤退目前的隨機秘境。")
		return false
	return _change_scene_immediate("tower")


func enter_tower_combat(combat_context: Dictionary) -> bool:
	GameState.is_in_combat = true
	GameState.pending_combat = combat_context.duplicate(true)
	return _change_scene_immediate("combat")


func finish_tower_combat(victory: bool, notice_text: String = "") -> bool:
	GameState.is_in_combat = false
	GameState.pending_combat = {}
	last_tower_notice = notice_text
	if not victory:
		var respawn_floor: int = GameState.handle_tower_death()
		last_tower_notice = "戰敗！已退回當前主題區第一層（%dF）並恢復體力。" % respawn_floor
	return _change_scene_immediate("tower")


func enter_new_realm(custom_seed: int = 0, map_device_mod_ids: Array = []) -> bool:
	if (GameState.active_scene in ["tower", "combat"]) and GameState.is_in_combat:
		transition_blocked.emit("戰鬥中無法離開主塔進入秘境！")
		return false
	GameState.start_realm_run(custom_seed, map_device_mod_ids)
	return _change_scene_immediate("realm")


func exit_realm(exit_type: String) -> Dictionary:
	last_realm_summary = GameState.settle_realm_exit(exit_type)
	_change_scene_immediate("homeland")
	return last_realm_summary


func _change_scene_immediate(scene_key: String) -> bool:
	if not SCENE_PATHS.has(scene_key):
		push_error("未知的場景鍵值：%s" % scene_key)
		return false

	if scene_key != "combat":
		GameState.active_scene = scene_key
		SaveManager.save_game()

	var err: Error = get_tree().change_scene_to_file(str(SCENE_PATHS[scene_key]))
	if err != OK:
		push_error("切換場景失敗：%s (error=%d)" % [scene_key, err])
		return false
	var bgm_track: String = "tower" if scene_key == "combat" else scene_key
	AudioManager.play_bgm(bgm_track)
	return true
