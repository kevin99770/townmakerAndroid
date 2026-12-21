extends Node
## 管理本地離線存檔（user://save_slot_0.json），採用先寫 .tmp 再覆蓋的原子寫入策略。

const DEFAULT_SAVE_PATH := "user://save_slot_0.json"

var last_save_ok: bool = false
var last_error: String = ""
var used_backup_recovery: bool = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


func _backup_path(save_path: String) -> String:
	return save_path + ".bak"


func has_save(save_path: String = DEFAULT_SAVE_PATH) -> bool:
	return FileAccess.file_exists(save_path) or FileAccess.file_exists(_backup_path(save_path))


func has_backup(save_path: String = DEFAULT_SAVE_PATH) -> bool:
	return FileAccess.file_exists(_backup_path(save_path))


func save_game(save_path: String = DEFAULT_SAVE_PATH) -> bool:
	last_error = ""
	var payload: Dictionary = GameState.to_save_dict()
	var json_text: String = JSON.stringify(payload, "\t")
	var tmp_path: String = save_path + ".tmp"

	var tmp_file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if tmp_file == null:
		last_save_ok = false
		last_error = "無法建立暫存存檔：%s" % tmp_path
		push_error(last_error)
		return false

	tmp_file.store_string(json_text)
	tmp_file.flush()
	tmp_file.close()

	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_target: String = ProjectSettings.globalize_path(save_path)
	var abs_bak: String = ProjectSettings.globalize_path(_backup_path(save_path))

	# 覆蓋前將上一次有效的存檔複製為滾動備份
	if FileAccess.file_exists(save_path):
		DirAccess.copy_absolute(abs_target, abs_bak)

	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err != OK:
		last_save_ok = false
		last_error = "存檔覆蓋失敗 (error=%d)" % rename_err
		push_error(last_error)
		return false

	last_save_ok = true
	return true


func load_game(save_path: String = DEFAULT_SAVE_PATH) -> bool:
	last_error = ""
	used_backup_recovery = false
	if _try_load_single(save_path):
		return true
	var bak: String = _backup_path(save_path)
	if FileAccess.file_exists(bak):
		var main_err: String = last_error
		if _try_load_single(bak):
			used_backup_recovery = true
			push_warning("主存檔異常（%s），已自動從備份檔還原。" % main_err)
			return true
		last_error = "%s；備份檔亦無法讀取：%s" % [main_err, last_error]
	return false


func _try_load_single(path: String) -> bool:
	if not FileAccess.file_exists(path):
		last_error = "尚未有存檔：%s" % path
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "無法讀取存檔：%s" % path
		return false

	var text: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	var parse_err: Error = json.parse(text)
	if parse_err != OK:
		last_error = "存檔 JSON 損毀 (line %d): %s" % [json.get_error_line(), json.get_error_message()]
		push_error(last_error)
		return false

	if typeof(json.data) != TYPE_DICTIONARY:
		last_error = "存檔格式錯誤：根節點非 Dictionary"
		push_error(last_error)
		return false

	var migrated: Dictionary = _migrate_schema(json.data as Dictionary)
	GameState.from_save_dict(migrated)
	return true


func delete_save(save_path: String = DEFAULT_SAVE_PATH) -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	var bak: String = _backup_path(save_path)
	if FileAccess.file_exists(bak):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(bak))


func _migrate_schema(data: Dictionary) -> Dictionary:
	var version: int = int(data.get("schema_version", 1))
	# 後續版本升級遷移邏輯集中於此處
	if version < GameState.SAVE_SCHEMA_VERSION:
		data["schema_version"] = GameState.SAVE_SCHEMA_VERSION
	return data
