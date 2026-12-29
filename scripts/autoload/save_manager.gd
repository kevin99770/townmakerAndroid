extends Node
## 管理多槽位本地離線存檔（3 槽：user://save_slot_0~2.json），採 .tmp 原子寫入與 .bak 滾動備份。

const SLOT_COUNT: int = 3
const DEFAULT_SAVE_PATH := "user://save_slot_0.json"
const META_PATH := "user://save_meta.json"

var active_slot: int = 0
var last_save_ok: bool = false
var last_error: String = ""
var used_backup_recovery: bool = false


func _ready() -> void:
	_load_meta()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		var sr: Node = get_node_or_null("/root/SceneRouter")
		if sr != null and bool(sr.get("is_on_title_screen")):
			return
		save_game()


func get_slot_path(slot_idx: int) -> String:
	var idx: int = clampi(slot_idx, 0, SLOT_COUNT - 1)
	return "user://save_slot_%d.json" % idx


func get_active_save_path() -> String:
	return get_slot_path(active_slot)


func set_active_slot(slot_idx: int) -> void:
	active_slot = clampi(slot_idx, 0, SLOT_COUNT - 1)
	_save_meta()


func _resolve_path(save_path: String) -> String:
	if save_path.is_empty():
		return get_active_save_path()
	return save_path


func _backup_path(save_path: String) -> String:
	return save_path + ".bak"


func has_save(save_path: String = "") -> bool:
	var target: String = _resolve_path(save_path)
	return FileAccess.file_exists(target) or FileAccess.file_exists(_backup_path(target))


func has_slot_save(slot_idx: int) -> bool:
	return has_save(get_slot_path(slot_idx))


func has_any_save() -> bool:
	for i in range(SLOT_COUNT):
		if has_slot_save(i):
			return true
	return false


func find_first_empty_slot() -> int:
	for i in range(SLOT_COUNT):
		if not has_slot_save(i):
			return i
	return -1


func get_most_recent_slot() -> int:
	var best_slot: int = -1
	var best_ts: int = -1
	for i in range(SLOT_COUNT):
		var sum: Dictionary = get_slot_summary(i)
		if bool(sum.get("exists", false)):
			var ts: int = int(sum.get("saved_at", 0))
			if best_slot == -1 or ts > best_ts:
				best_slot = i
				best_ts = ts
	if best_slot >= 0:
		return best_slot
	if has_slot_save(active_slot):
		return active_slot
	return -1


func has_backup(save_path: String = "") -> bool:
	var target: String = _resolve_path(save_path)
	return FileAccess.file_exists(_backup_path(target))


func save_game(save_path: String = "") -> bool:
	var target: String = _resolve_path(save_path)
	last_error = ""
	var payload: Dictionary = GameState.to_save_dict()
	payload["saved_at"] = int(Time.get_unix_time_from_system())
	payload["slot_index"] = active_slot
	var json_text: String = JSON.stringify(payload, "\t")
	var tmp_path: String = target + ".tmp"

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
	var abs_target: String = ProjectSettings.globalize_path(target)
	var abs_bak: String = ProjectSettings.globalize_path(_backup_path(target))

	# 覆蓋前將上一次有效的存檔複製為滾動備份
	if FileAccess.file_exists(target):
		DirAccess.copy_absolute(abs_target, abs_bak)

	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err != OK:
		last_save_ok = false
		last_error = "存檔覆蓋失敗 (error=%d)" % rename_err
		push_error(last_error)
		return false

	last_save_ok = true
	if save_path.is_empty():
		_save_meta()
	return true


func save_slot(slot_idx: int) -> bool:
	set_active_slot(slot_idx)
	return save_game(get_slot_path(active_slot))


func load_game(save_path: String = "") -> bool:
	var target: String = _resolve_path(save_path)
	last_error = ""
	used_backup_recovery = false
	if _try_load_single(target):
		return true
	var bak: String = _backup_path(target)
	if FileAccess.file_exists(bak):
		var main_err: String = last_error
		if _try_load_single(bak):
			used_backup_recovery = true
			push_warning("主存檔異常（%s），已自動從備份檔還原。" % main_err)
			return true
		last_error = "%s；備份檔亦無法讀取：%s" % [main_err, last_error]
	return false


func load_slot(slot_idx: int) -> bool:
	set_active_slot(slot_idx)
	return load_game(get_slot_path(active_slot))


func _parse_save_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text: String = file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	return json.data as Dictionary


func get_slot_summary(slot_idx: int) -> Dictionary:
	var idx: int = clampi(slot_idx, 0, SLOT_COUNT - 1)
	var path: String = get_slot_path(idx)
	var using_bak: bool = false
	var data: Dictionary = _parse_save_dict(path)
	if data.is_empty():
		data = _parse_save_dict(_backup_path(path))
		if not data.is_empty():
			using_bak = true
	if data.is_empty():
		return {
			"slot_index": idx,
			"exists": false,
			"path": path
		}
	var p: Dictionary = data.get("player", {}) if typeof(data.get("player", null)) == TYPE_DICTIONARY else {}
	var t: Dictionary = data.get("tower", {}) if typeof(data.get("tower", null)) == TYPE_DICTIONARY else {}
	var h: Dictionary = data.get("homeland", {}) if typeof(data.get("homeland", null)) == TYPE_DICTIONARY else {}
	var mats: Dictionary = p.get("materials", {}) if typeof(p.get("materials", null)) == TYPE_DICTIONARY else {}
	var placed: Array = h.get("placed_objects", []) if typeof(h.get("placed_objects", null)) == TYPE_ARRAY else []
	var saved_at: int = int(data.get("saved_at", 0))
	if saved_at <= 0:
		var m_path: String = _backup_path(path) if using_bak else path
		saved_at = int(FileAccess.get_modified_time(m_path))
	var recs: Dictionary = p.get("realm_records", {}) if typeof(p.get("realm_records", null)) == TYPE_DICTIONARY else {}
	var best_r: int = max(int(p.get("best_realm_floor", 0)), int(recs.get("best_floor", 0)))
	return {
		"slot_index": idx,
		"exists": true,
		"path": path,
		"using_backup": using_bak,
		"saved_at": saved_at,
		"saved_at_text": format_timestamp(saved_at),
		"level": max(1, int(p.get("level", 1))),
		"gold": int(mats.get("gold", 0)),
		"gems": int(p.get("gems", 0)),
		"tower_floor": max(1, int(t.get("current_floor", 1))),
		"tower_max_floor": max(1, int(t.get("unlocked_max_floor", 1))),
		"nightmare_unlocked": bool(t.get("nightmare_unlocked", false)),
		"best_realm_floor": best_r,
		"buildings_count": placed.size(),
		"active_scene": str(data.get("active_scene", "homeland"))
	}


func get_all_slot_summaries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in range(SLOT_COUNT):
		result.append(get_slot_summary(i))
	return result


static func format_timestamp(unix_ts: int) -> String:
	if unix_ts <= 0:
		return "舊版存檔"
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unix_ts)
	return "%04d/%02d/%02d %02d:%02d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0))
	]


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


func delete_save(save_path: String = "") -> void:
	var target: String = _resolve_path(save_path)
	if FileAccess.file_exists(target):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	var bak: String = _backup_path(target)
	if FileAccess.file_exists(bak):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(bak))


func delete_slot(slot_idx: int) -> void:
	delete_save(get_slot_path(slot_idx))


func _save_meta() -> void:
	var f := FileAccess.open(META_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"active_slot": active_slot}, "\t"))
	f.close()


func _load_meta() -> void:
	if not FileAccess.file_exists(META_PATH):
		active_slot = 0
		return
	var f := FileAccess.open(META_PATH, FileAccess.READ)
	if f == null:
		return
	var txt: String = f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) == OK and typeof(json.data) == TYPE_DICTIONARY:
		active_slot = clampi(int((json.data as Dictionary).get("active_slot", 0)), 0, SLOT_COUNT - 1)


func _migrate_schema(data: Dictionary) -> Dictionary:
	var version: int = int(data.get("schema_version", 1))
	# 後續版本升級遷移邏輯集中於此處
	if version < GameState.SAVE_SCHEMA_VERSION:
		data["schema_version"] = GameState.SAVE_SCHEMA_VERSION
	return data
