extends Node
## 管理主標題畫面、家園、固定主塔與隨機秘境之間的場景切換與規則檢查。

signal transition_blocked(reason: String)

const SCENE_PATHS := {
	"title": "res://scenes/main/main.tscn",
	"homeland": "res://scenes/homeland/homeland.tscn",
	"tower": "res://scenes/tower/tower.tscn",
	"realm": "res://scenes/realm/realm.tscn",
	"combat": "res://scenes/combat/combat_screen.tscn"
}

var is_on_title_screen: bool = true
var last_realm_summary: Dictionary = {}
var last_tower_notice: String = ""
var pending_tower_clear_summary: Dictionary = {}


func go_to_title(save_before: bool = true) -> bool:
	if save_before and not is_on_title_screen and not GameState.is_in_combat:
		SaveManager.save_game()
	is_on_title_screen = true
	var err: Error = get_tree().change_scene_to_file(str(SCENE_PATHS["title"]))
	if err != OK:
		push_error("切換至標題畫面失敗 (error=%d)" % err)
		return false
	AudioManager.play_bgm("homeland")
	return true


func start_new_game_in_slot(slot_idx: int) -> bool:
	SaveManager.set_active_slot(slot_idx)
	GameState.reset_new_game()
	GameState.ensure_starter_homeland_buildings()
	GameState.set_combat_speed(AudioManager.get_default_combat_speed())
	last_realm_summary = {}
	last_tower_notice = ""
	pending_tower_clear_summary = {}
	is_on_title_screen = false
	return _change_scene_immediate("homeland")


func load_game_from_slot(slot_idx: int) -> bool:
	SaveManager.set_active_slot(slot_idx)
	if not SaveManager.load_slot(slot_idx):
		transition_blocked.emit("讀取存檔槽 %d 失敗：%s" % [slot_idx + 1, SaveManager.last_error])
		return false
	last_realm_summary = {}
	last_tower_notice = ""
	pending_tower_clear_summary = {}
	var target: String = GameState.active_scene
	if not SCENE_PATHS.has(target) or target == "combat" or target == "title":
		target = "homeland"
	if target == "realm" and not bool(GameState.realm.get("active", false)):
		target = "homeland"
	is_on_title_screen = false
	return _change_scene_immediate(target)


func go_to_initial_scene() -> void:
	var latest_slot: int = SaveManager.get_most_recent_slot()
	if latest_slot >= 0:
		load_game_from_slot(latest_slot)
		return
	start_new_game_in_slot(0)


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


func enter_new_realm(custom_seed: int = 0, map_device_mod_ids: Array = [], start_floor: int = 1) -> bool:
	if (GameState.active_scene in ["tower", "combat"]) and GameState.is_in_combat:
		transition_blocked.emit("戰鬥中無法離開主塔進入秘境！")
		return false
	if GameState.has_method("is_realm_unlocked") and not bool(GameState.call("is_realm_unlocked")):
		transition_blocked.emit("請先通關固定主塔 20F（擊敗穹岩古王），即可解鎖無盡隨機秘境！")
		return false
	GameState.start_realm_run(custom_seed, map_device_mod_ids, start_floor)
	return _change_scene_immediate("realm")


func exit_realm(exit_type: String) -> Dictionary:
	last_realm_summary = GameState.settle_realm_exit(exit_type)
	_change_scene_immediate("homeland")
	return last_realm_summary


func _change_scene_immediate(scene_key: String) -> bool:
	if not SCENE_PATHS.has(scene_key):
		push_error("未知的場景鍵值：%s" % scene_key)
		return false

	is_on_title_screen = (scene_key == "title")
	if scene_key != "combat" and scene_key != "title":
		GameState.active_scene = scene_key
		SaveManager.save_game()

	var err: Error = get_tree().change_scene_to_file(str(SCENE_PATHS[scene_key]))
	if err != OK:
		push_error("切換場景失敗：%s (error=%d)" % [scene_key, err])
		return false
	var bgm_track: String = "tower" if scene_key == "combat" else ("homeland" if scene_key == "title" else scene_key)
	AudioManager.play_bgm(bgm_track)
	return true
