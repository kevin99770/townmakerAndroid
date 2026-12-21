extends Node
## 輕量級程序合成音效管理器（免外部音檔，支援靜音開關並記憶於 user://settings.json）。

const SETTINGS_PATH := "user://settings.json"
const SAMPLE_RATE: int = 22050

var sfx_enabled: bool = true
var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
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
	_build_sfx_bank()


func is_sfx_enabled() -> bool:
	return sfx_enabled


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled
	_save_settings()


func toggle_sfx() -> bool:
	set_sfx_enabled(not sfx_enabled)
	if sfx_enabled:
		play("tap")
	return sfx_enabled


func play(sfx_id: String) -> void:
	if not sfx_enabled or _players.is_empty():
		return
	var stream: AudioStreamWAV = _streams.get(sfx_id, null)
	if stream == null:
		return
	var p: AudioStreamPlayer = _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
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
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm_data
	return wav


func _save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"sfx_enabled": sfx_enabled}, "\t"))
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
		sfx_enabled = bool((json.data as Dictionary).get("sfx_enabled", true))
