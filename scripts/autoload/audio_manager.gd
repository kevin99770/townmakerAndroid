extends Node
## 輕量級程序合成音效與 BGM 管理器（免外部音檔，支援音效／BGM 獨立開關與音量並記憶於 user://settings.json）。

const SETTINGS_PATH := "user://settings.json"
const SAMPLE_RATE: int = 22050

var sfx_enabled: bool = true
var bgm_enabled: bool = true
var sfx_volume: float = 0.85
var bgm_volume: float = 0.42
var default_combat_speed: int = 1
var current_bgm_track: String = ""

var _players: Array[AudioStreamPlayer] = []
var _bgm_player: AudioStreamPlayer
var _streams: Dictionary = {}
var _bgm_streams: Dictionary = {}
var _next_player_idx: int = 0


func _ready() -> void:
	_load_settings()
	# 無頭伺服器環境跳過音訊播放器初始化以避免無效驅動警告
	if DisplayServer.get_name() == "headless":
		return
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = "Master"
	_bgm_player.finished.connect(_on_bgm_finished)
	_apply_bgm_volume()
	add_child(_bgm_player)
	_build_sfx_bank()
	_build_bgm_bank()


func _notification(what: int) -> void:
	if _bgm_player == null:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_bgm_player.stream_paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_bgm_player.stream_paused = false
		if bgm_enabled and not current_bgm_track.is_empty() and not _bgm_player.playing:
			call_deferred("play_bgm", current_bgm_track)


func _on_bgm_finished() -> void:
	if bgm_enabled and not current_bgm_track.is_empty() and _bgm_player != null:
		call_deferred("_replay_bgm_safe", current_bgm_track)


func _replay_bgm_safe(track_id: String) -> void:
	if not bgm_enabled or _bgm_player == null or current_bgm_track != track_id:
		return
	if _bgm_player.playing:
		return
	var stream: AudioStreamWAV = _bgm_streams.get(track_id, null)
	if stream == null:
		return
	_bgm_player.stream = stream
	_apply_bgm_volume()
	_bgm_player.play()


func is_sfx_enabled() -> bool:
	return sfx_enabled


func is_bgm_enabled() -> bool:
	return bgm_enabled


func get_sfx_volume() -> float:
	return sfx_volume


func get_bgm_volume() -> float:
	return bgm_volume


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled
	_save_settings()


func toggle_sfx() -> bool:
	set_sfx_enabled(not sfx_enabled)
	if sfx_enabled:
		play("tap")
	return sfx_enabled


func set_bgm_enabled(enabled: bool) -> void:
	bgm_enabled = enabled
	_save_settings()
	if _bgm_player == null:
		return
	if bgm_enabled:
		var track: String = current_bgm_track if not current_bgm_track.is_empty() else "homeland"
		play_bgm(track)
	else:
		_bgm_player.stop()


func toggle_bgm() -> bool:
	set_bgm_enabled(not bgm_enabled)
	return bgm_enabled


func set_sfx_volume(vol: float) -> void:
	sfx_volume = clampf(vol, 0.0, 1.0)
	_save_settings()


func set_bgm_volume(vol: float) -> void:
	bgm_volume = clampf(vol, 0.0, 1.0)
	_apply_bgm_volume()
	_save_settings()


func _apply_bgm_volume() -> void:
	if _bgm_player == null:
		return
	_bgm_player.volume_db = linear_to_db(maxf(0.001, bgm_volume * 0.55))


func play_bgm(track_id: String) -> void:
	current_bgm_track = track_id
	if not bgm_enabled or _bgm_player == null:
		return
	var stream: AudioStreamWAV = _bgm_streams.get(track_id, null)
	if stream == null:
		return
	if _bgm_player.stream == stream and _bgm_player.playing:
		return
	if _bgm_player.playing:
		_bgm_player.stop()
	_bgm_player.stream = stream
	_bgm_player.stream_paused = false
	_apply_bgm_volume()
	_bgm_player.play()


func play(sfx_id: String) -> void:
	if not sfx_enabled or _players.is_empty():
		return
	var stream: AudioStreamWAV = _streams.get(sfx_id, null)
	if stream == null:
		return
	var p: AudioStreamPlayer = _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	if p.playing:
		p.stop()
	p.volume_db = linear_to_db(maxf(0.001, sfx_volume))
	p.stream = stream
	p.play()


func _build_sfx_bank() -> void:
	_streams["tap"] = _synth_tone(620.0, 480.0, 0.055, 0.16, "sine")
	_streams["step"] = _synth_tone(190.0, 130.0, 0.045, 0.12, "triangle")
	_streams["hit"] = _synth_noise_hit(240.0, 90.0, 0.11, 0.24)
	_streams["crit"] = _synth_chord([520.0, 780.0, 1040.0], 0.16, 0.24)
	_streams["skill"] = _synth_tone(360.0, 740.0, 0.18, 0.20, "triangle")
	_streams["heal"] = _synth_arpeggio([523.25, 659.25, 783.99], 0.075, 0.18)
	_streams["coin"] = _synth_arpeggio([987.77, 1318.51], 0.06, 0.18)
	_streams["door"] = _synth_tone(280.0, 170.0, 0.16, 0.22, "square")
	_streams["chest"] = _synth_arpeggio([440.0, 554.37, 659.25, 880.0], 0.07, 0.18)
	_streams["build"] = _synth_tone(300.0, 420.0, 0.09, 0.18, "triangle")
	_streams["error"] = _synth_tone(210.0, 140.0, 0.12, 0.18, "square")
	_streams["level_up"] = _synth_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.09, 0.22)
	_streams["victory"] = _synth_arpeggio([523.25, 659.25, 783.99, 659.25, 1046.5], 0.085, 0.22)
	_streams["defeat"] = _synth_arpeggio([392.0, 349.23, 311.13, 261.63], 0.13, 0.20)
	_streams["reaction"] = _synth_arpeggio([659.25, 880.0, 1174.66], 0.055, 0.24)
	_streams["shield_break"] = _synth_chord([330.0, 495.0, 990.0, 1320.0], 0.22, 0.26)
	_streams["charge_warn"] = _synth_tone(180.0, 420.0, 0.24, 0.22, "square")


func _build_bgm_bank() -> void:
	# 溫馨家園：C 大調五聲木琴循環
	_bgm_streams["homeland"] = _synth_loop(
		[261.63, 329.63, 392.0, 523.25, 440.0, 392.0, 329.63, 293.66, 329.63, 392.0, 523.25, 587.33, 523.25, 392.0, 329.63, 261.63],
		[130.81, 130.81, 130.81, 130.81, 174.61, 174.61, 174.61, 174.61, 196.0, 196.0, 196.0, 196.0, 130.81, 130.81, 196.0, 130.81],
		0.40, 0.16
	)
	# 固定主塔：D 小調低沉氛圍循環
	_bgm_streams["tower"] = _synth_loop(
		[293.66, 349.23, 440.0, 349.23, 261.63, 329.63, 392.0, 329.63, 233.08, 293.66, 349.23, 293.66, 220.0, 277.18, 329.63, 261.63],
		[146.83, 146.83, 146.83, 146.83, 130.81, 130.81, 130.81, 130.81, 116.54, 116.54, 116.54, 116.54, 110.0, 110.0, 110.0, 110.0],
		0.44, 0.14
	)
	# 隨機秘境：A 小調律動探索循環
	_bgm_streams["realm"] = _synth_loop(
		[220.0, 329.63, 261.63, 392.0, 220.0, 349.23, 329.63, 293.66, 196.0, 293.66, 246.94, 349.23, 220.0, 261.63, 329.63, 440.0],
		[110.0, 110.0, 110.0, 110.0, 130.81, 130.81, 130.81, 130.81, 98.0, 98.0, 98.0, 98.0, 110.0, 110.0, 110.0, 110.0],
		0.32, 0.15
	)


func _synth_loop(melody: Array, bass: Array, beat_dur: float, volume: float) -> AudioStreamWAV:
	var per_beat: int = int(SAMPLE_RATE * beat_dur)
	var total: int = per_beat * melody.size()
	var data := PackedByteArray()
	data.resize(total * 2)
	var fade_samples: int = mini(int(SAMPLE_RATE * 0.03), maxi(1, total / 8))
	var phase_m: float = 0.0
	var phase_b: float = 0.0
	for b_idx in range(melody.size()):
		var fm: float = float(melody[b_idx])
		var fb: float = float(bass[b_idx % bass.size()])
		for j in range(per_beat):
			var i: int = b_idx * per_beat + j
			var t: float = float(j) / maxf(1.0, float(per_beat))
			phase_m += TAU * fm / float(SAMPLE_RATE)
			phase_b += TAU * fb / float(SAMPLE_RATE)
			var env_m: float = minf(1.0, t * 18.0) * pow(1.0 - t * 0.72, 1.35)
			var env_b: float = minf(1.0, t * 10.0) * (0.65 + 0.35 * (1.0 - t))
			var edge_env: float = 1.0
			if i < fade_samples:
				edge_env = float(i) / float(fade_samples)
			elif i >= total - fade_samples:
				edge_env = float(total - 1 - i) / float(fade_samples)
			var sig_m: float = (sin(phase_m) * 0.8 + sin(phase_m * 2.0) * 0.2) * env_m * 0.65
			var sig_b: float = (2.0 / PI * asin(sin(phase_b))) * env_b * 0.35
			var sample: int = clampi(int(round((sig_m + sig_b) * edge_env * volume * 32767.0)), -32767, 32767)
			data.encode_s16(i * 2, sample)
	# 避開 Godot 4.8 Android OpenSL + LOOP_FORWARD 越界讀取閃退（#126555），改用 LOOP_DISABLED + finished 訊號循環
	return _wrap_wav(data)


func _synth_tone(freq_start: float, freq_end: float, duration: float, volume: float, wave: String) -> AudioStreamWAV:
	var total: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(total * 2)
	var phase: float = 0.0
	for i in range(total):
		var t: float = float(i) / maxf(1.0, float(total))
		var freq: float = lerpf(freq_start, freq_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var raw: float = 0.0
		match wave:
			"square":
				raw = 1.0 if sin(phase) >= 0.0 else -1.0
			"triangle":
				raw = 2.0 / PI * asin(sin(phase))
			_:
				raw = sin(phase)
		var env: float = (1.0 - t) * minf(1.0, t * 22.0)
		var sample: int = clampi(int(round(raw * env * volume * 32767.0)), -32767, 32767)
		data.encode_s16(i * 2, sample)
	return _wrap_wav(data)


func _synth_noise_hit(freq_start: float, freq_end: float, duration: float, volume: float) -> AudioStreamWAV:
	var total: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(total * 2)
	var phase: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for i in range(total):
		var t: float = float(i) / maxf(1.0, float(total))
		phase += TAU * lerpf(freq_start, freq_end, t) / float(SAMPLE_RATE)
		var raw: float = sin(phase) * 0.65 + rng.randf_range(-1.0, 1.0) * 0.35
		var env: float = pow(1.0 - t, 1.6)
		var sample: int = clampi(int(round(raw * env * volume * 32767.0)), -32767, 32767)
		data.encode_s16(i * 2, sample)
	return _wrap_wav(data)


func _synth_arpeggio(freqs: Array, note_dur: float, volume: float) -> AudioStreamWAV:
	var per_note: int = int(SAMPLE_RATE * note_dur)
	var total: int = per_note * freqs.size()
	var data := PackedByteArray()
	data.resize(total * 2)
	var phase: float = 0.0
	for n_idx in range(freqs.size()):
		var freq: float = float(freqs[n_idx])
		for j in range(per_note):
			var i: int = n_idx * per_note + j
			var t: float = float(j) / maxf(1.0, float(per_note))
			phase += TAU * freq / float(SAMPLE_RATE)
			var raw: float = sin(phase) * 0.78 + sin(phase * 2.0) * 0.22
			var env: float = (1.0 - t * 0.75) * minf(1.0, t * 25.0)
			var sample: int = clampi(int(round(raw * env * volume * 32767.0)), -32767, 32767)
			data.encode_s16(i * 2, sample)
	return _wrap_wav(data)


func _synth_chord(freqs: Array, duration: float, volume: float) -> AudioStreamWAV:
	var total: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(total * 2)
	var inv_n: float = 1.0 / maxf(1.0, float(freqs.size()))
	for i in range(total):
		var t: float = float(i) / maxf(1.0, float(total))
		var raw: float = 0.0
		for f_var: Variant in freqs:
			raw += sin(TAU * float(f_var) * float(i) / float(SAMPLE_RATE)) * inv_n
		var env: float = pow(1.0 - t, 1.35) * minf(1.0, t * 30.0)
		var sample: int = clampi(int(round(raw * env * volume * 32767.0)), -32767, 32767)
		data.encode_s16(i * 2, sample)
	return _wrap_wav(data)


func _wrap_wav(pcm_data: PackedByteArray) -> AudioStreamWAV:
	var safe_data: PackedByteArray = pcm_data.duplicate()
	if (safe_data.size() % 2) != 0:
		safe_data.append(0)
	# 補 32 樣本（64 bytes）靜音保護尾段，預防 Android 48kHz 重取樣插值讀取尾端越界
	var base_len: int = safe_data.size()
	safe_data.resize(base_len + 64)
	for zi in range(base_len, safe_data.size()):
		safe_data[zi] = 0
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.loop_begin = 0
	wav.loop_end = 0
	wav.data = safe_data
	return wav


func get_default_combat_speed() -> int:
	return 2 if default_combat_speed >= 2 else 1


func set_default_combat_speed(spd: int) -> void:
	default_combat_speed = 2 if spd >= 2 else 1
	_save_settings()


func _save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"sfx_enabled": sfx_enabled,
		"bgm_enabled": bgm_enabled,
		"sfx_volume": sfx_volume,
		"bgm_volume": bgm_volume,
		"default_combat_speed": get_default_combat_speed()
	}, "\t"))
	f.close()


func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if f == null:
		return
	var text: String = f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) == OK and typeof(json.data) == TYPE_DICTIONARY:
		var d: Dictionary = json.data
		sfx_enabled = bool(d.get("sfx_enabled", true))
		bgm_enabled = bool(d.get("bgm_enabled", true))
		sfx_volume = clampf(float(d.get("sfx_volume", 0.85)), 0.0, 1.0)
		bgm_volume = clampf(float(d.get("bgm_volume", 0.42)), 0.0, 1.0)
		default_combat_speed = 2 if int(d.get("default_combat_speed", 1)) >= 2 else 1
