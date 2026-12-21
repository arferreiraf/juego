class_name SFXSynthesizer
extends Node

## Procedural retro-modern 16-bit mono AudioStreamWAV synthesizer and pooled SFX player.
## Generates all arcade sound effects and dramatic 8-bit stingers in memory (zero external audio files).

const MIX_RATE: int = 22050
const PLAYER_POOL_SIZE: int = 6
const POP_COMBO_WINDOW_MSEC: int = 1800
const POP_COMBO_MAX_SEMITONES: int = 7

const SOUND_FLAP: StringName = &"flap"
const SOUND_POP: StringName = &"pop"
const SOUND_BOUNCE: StringName = &"bounce"
const SOUND_INFLATE: StringName = &"inflate"
const SOUND_SPLASH: StringName = &"splash"
const SOUND_WAVE_CLEAR: StringName = &"wave_clear"
const SOUND_DEFEAT: StringName = &"defeat"
const SOUND_THUNDER: StringName = &"thunder"
const SOUND_FISH_LEAP: StringName = &"fish_leap"
const SOUND_BONUS_CLEAR: StringName = &"bonus_clear"

# Phase 4 dramatic 8-bit accents
const SOUND_WAVE_START: StringName = &"wave_start"
const SOUND_LAST_BALLOON: StringName = &"last_balloon_warning"
const SOUND_FISH_TELEGRAPH: StringName = &"fish_telegraph"
const SOUND_GAME_OVER: StringName = &"game_over"

static var _shared_streams: Dictionary = {}

@export var pop_combo_window_msec: int = POP_COMBO_WINDOW_MSEC

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player_index: int = 0
var _streams_built: bool = false
var _signals_connected: bool = false
var _last_played_sfx: StringName = &""
var _sfx_enabled: bool = true
var _pop_combo_count: int = 0
var _last_pop_time_msec: int = -1
var _last_pitch_scale: float = 1.0


func _ready() -> void:
	add_to_group("sfx_synthesizer")
	if GameManager != null and GameManager.save_manager != null:
		_sfx_enabled = GameManager.save_manager.get_sfx_enabled()
	_ensure_streams_built()
	_ensure_player_pool()
	_connect_event_bus()


func _exit_tree() -> void:
	_disconnect_event_bus()


func set_sfx_enabled(enabled: bool) -> void:
	_sfx_enabled = enabled
	if not _sfx_enabled:
		for player: AudioStreamPlayer in _players:
			if player != null and player.playing:
				player.stop()


func is_sfx_enabled() -> bool:
	return _sfx_enabled


func get_stream(sound_name: StringName) -> AudioStreamWAV:
	_ensure_streams_built()
	if not _streams.has(sound_name):
		return null
	var stream: AudioStreamWAV = _streams.get(sound_name) as AudioStreamWAV
	return stream


func get_available_sound_names() -> Array[StringName]:
	_ensure_streams_built()
	return [
		SOUND_FLAP,
		SOUND_POP,
		SOUND_BOUNCE,
		SOUND_INFLATE,
		SOUND_SPLASH,
		SOUND_WAVE_CLEAR,
		SOUND_DEFEAT,
		SOUND_THUNDER,
		SOUND_FISH_LEAP,
		SOUND_BONUS_CLEAR,
	]


func get_all_sound_names() -> Array[StringName]:
	_ensure_streams_built()
	var names: Array[StringName] = get_available_sound_names()
	names.append(SOUND_WAVE_START)
	names.append(SOUND_LAST_BALLOON)
	names.append(SOUND_FISH_TELEGRAPH)
	names.append(SOUND_GAME_OVER)
	return names


func get_player_pool_size() -> int:
	return _players.size()


func get_last_played_sfx() -> StringName:
	return _last_played_sfx


func get_pop_combo_count() -> int:
	if _last_pop_time_msec < 0:
		return 0
	var elapsed: int = Time.get_ticks_msec() - _last_pop_time_msec
	if elapsed > pop_combo_window_msec:
		return 0
	return _pop_combo_count


func get_last_pitch_scale() -> float:
	return _last_pitch_scale


func reset_pop_combo() -> void:
	_pop_combo_count = 0
	_last_pop_time_msec = -1


func play_sfx(sound_name: StringName) -> bool:
	if not _sfx_enabled:
		return false
	_ensure_streams_built()
	var stream: AudioStreamWAV = get_stream(sound_name)
	if stream == null:
		return false
	if _players.is_empty():
		_ensure_player_pool()
	if _players.is_empty():
		return false

	var pitch: float = 1.0
	if sound_name == SOUND_POP:
		pitch = _compute_pop_combo_pitch()

	var chosen: AudioStreamPlayer = _acquire_player()
	chosen.stream = stream
	chosen.volume_db = _get_volume_db(sound_name)
	chosen.pitch_scale = pitch
	chosen.play()
	_last_played_sfx = sound_name
	_last_pitch_scale = pitch
	return true


func _compute_pop_combo_pitch() -> float:
	var now_msec: int = Time.get_ticks_msec()
	if _last_pop_time_msec >= 0 and (now_msec - _last_pop_time_msec) <= pop_combo_window_msec:
		_pop_combo_count += 1
	else:
		_pop_combo_count = 1
	_last_pop_time_msec = now_msec
	var semitones: int = mini(_pop_combo_count - 1, POP_COMBO_MAX_SEMITONES)
	return pow(2.0, float(semitones) / 12.0)


func _ensure_player_pool() -> void:
	if not _players.is_empty():
		return
	for i: int in range(PLAYER_POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SFXPlayer_%d" % i
		add_child(player)
		_players.append(player)


func _acquire_player() -> AudioStreamPlayer:
	for player: AudioStreamPlayer in _players:
		if not player.playing:
			return player
	var chosen: AudioStreamPlayer = _players[_next_player_index]
	_next_player_index = (_next_player_index + 1) % _players.size()
	return chosen


func _stop_sound_in_pool(sound_name: StringName) -> void:
	var target_stream: AudioStreamWAV = get_stream(sound_name)
	if target_stream == null:
		return
	for player: AudioStreamPlayer in _players:
		if player != null and player.playing and player.stream == target_stream:
			player.stop()


func _get_volume_db(sound_name: StringName) -> float:
	match sound_name:
		SOUND_FLAP:
			return -8.0
		SOUND_INFLATE:
			return -7.0
		SOUND_POP:
			return -4.0
		SOUND_BOUNCE:
			return -5.0
		SOUND_SPLASH:
			return -5.0
		SOUND_WAVE_CLEAR:
			return -4.0
		SOUND_WAVE_START:
			return -4.5
		SOUND_DEFEAT:
			return -4.5
		SOUND_GAME_OVER:
			return -3.5
		SOUND_THUNDER:
			return -3.5
		SOUND_FISH_LEAP:
			return -4.0
		SOUND_FISH_TELEGRAPH:
			return -5.5
		SOUND_LAST_BALLOON:
			return -4.0
		SOUND_BONUS_CLEAR:
			return -3.5
		_:
			return -6.0


func _connect_event_bus() -> void:
	if _signals_connected or EventBus == null:
		return
	if EventBus.has_signal("entity_flapped") and not EventBus.is_connected("entity_flapped", _on_entity_flapped):
		EventBus.connect("entity_flapped", _on_entity_flapped)
	if not EventBus.balloon_popped.is_connected(_on_balloon_popped):
		EventBus.balloon_popped.connect(_on_balloon_popped)
	if EventBus.has_signal("body_bounced") and not EventBus.is_connected("body_bounced", _on_body_bounced):
		EventBus.connect("body_bounced", _on_body_bounced)
	if not EventBus.enemy_state_changed.is_connected(_on_enemy_state_changed):
		EventBus.enemy_state_changed.connect(_on_enemy_state_changed)
	if not EventBus.hazard_triggered.is_connected(_on_hazard_triggered):
		EventBus.hazard_triggered.connect(_on_hazard_triggered)
	if not EventBus.wave_cleared.is_connected(_on_wave_cleared):
		EventBus.wave_cleared.connect(_on_wave_cleared)
	if not EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.connect(_on_player_died)
	if not EventBus.game_over.is_connected(_on_game_over):
		EventBus.game_over.connect(_on_game_over)
	if EventBus.has_signal("game_over_triggered") and not EventBus.is_connected("game_over_triggered", _on_game_over_triggered):
		EventBus.connect("game_over_triggered", _on_game_over_triggered)
	if EventBus.has_signal("lightning_spark_spawned") and not EventBus.is_connected("lightning_spark_spawned", _on_lightning_spark_spawned):
		EventBus.connect("lightning_spark_spawned", _on_lightning_spark_spawned)
	if EventBus.has_signal("fish_attack_started") and not EventBus.is_connected("fish_attack_started", _on_fish_attack_started):
		EventBus.connect("fish_attack_started", _on_fish_attack_started)
	if EventBus.has_signal("bonus_stage_finished") and not EventBus.is_connected("bonus_stage_finished", _on_bonus_stage_finished):
		EventBus.connect("bonus_stage_finished", _on_bonus_stage_finished)
	_signals_connected = true


func _disconnect_event_bus() -> void:
	if EventBus == null:
		_signals_connected = false
		return
	if EventBus.has_signal("entity_flapped") and EventBus.is_connected("entity_flapped", _on_entity_flapped):
		EventBus.disconnect("entity_flapped", _on_entity_flapped)
	if EventBus.balloon_popped.is_connected(_on_balloon_popped):
		EventBus.balloon_popped.disconnect(_on_balloon_popped)
	if EventBus.has_signal("body_bounced") and EventBus.is_connected("body_bounced", _on_body_bounced):
		EventBus.disconnect("body_bounced", _on_body_bounced)
	if EventBus.enemy_state_changed.is_connected(_on_enemy_state_changed):
		EventBus.enemy_state_changed.disconnect(_on_enemy_state_changed)
	if EventBus.hazard_triggered.is_connected(_on_hazard_triggered):
		EventBus.hazard_triggered.disconnect(_on_hazard_triggered)
	if EventBus.wave_cleared.is_connected(_on_wave_cleared):
		EventBus.wave_cleared.disconnect(_on_wave_cleared)
	if EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.disconnect(_on_player_died)
	if EventBus.game_over.is_connected(_on_game_over):
		EventBus.game_over.disconnect(_on_game_over)
	if EventBus.has_signal("game_over_triggered") and EventBus.is_connected("game_over_triggered", _on_game_over_triggered):
		EventBus.disconnect("game_over_triggered", _on_game_over_triggered)
	if EventBus.has_signal("lightning_spark_spawned") and EventBus.is_connected("lightning_spark_spawned", _on_lightning_spark_spawned):
		EventBus.disconnect("lightning_spark_spawned", _on_lightning_spark_spawned)
	if EventBus.has_signal("fish_attack_started") and EventBus.is_connected("fish_attack_started", _on_fish_attack_started):
		EventBus.disconnect("fish_attack_started", _on_fish_attack_started)
	if EventBus.has_signal("bonus_stage_finished") and EventBus.is_connected("bonus_stage_finished", _on_bonus_stage_finished):
		EventBus.disconnect("bonus_stage_finished", _on_bonus_stage_finished)
	_signals_connected = false


func _on_entity_flapped(_entity: Node, _world_position: Vector2) -> void:
	play_sfx(SOUND_FLAP)


func _on_balloon_popped(victim: Node, _attacker: Node, remaining_balloons: int) -> void:
	play_sfx(SOUND_POP)
	if victim is Player and remaining_balloons == 1:
		play_sfx(SOUND_LAST_BALLOON)


func _on_body_bounced(_entity: Node, _other: Node, _world_position: Vector2) -> void:
	play_sfx(SOUND_BOUNCE)


func _on_enemy_state_changed(_enemy: Node, old_state: StringName, new_state: StringName) -> void:
	if new_state == &"INFLATE" and old_state != &"INFLATE":
		play_sfx(SOUND_INFLATE)


func _on_hazard_triggered(hazard_type: StringName, _target: Node, _world_position: Vector2) -> void:
	if hazard_type == &"water_splash" or hazard_type == &"giant_fish":
		play_sfx(SOUND_SPLASH)
	elif hazard_type == &"fish_telegraph":
		play_sfx(SOUND_FISH_TELEGRAPH)


func _on_wave_cleared(_wave_number: int) -> void:
	play_sfx(SOUND_WAVE_CLEAR)


func _on_player_died(_player: Node, _cause: String) -> void:
	play_sfx(SOUND_DEFEAT)


func _on_game_over(_final_score: int) -> void:
	play_sfx(SOUND_DEFEAT)


func _on_game_over_triggered(_final_score: int) -> void:
	_stop_sound_in_pool(SOUND_DEFEAT)
	play_sfx(SOUND_GAME_OVER)


func _on_lightning_spark_spawned(_spark: Node, _world_position: Vector2) -> void:
	play_sfx(SOUND_THUNDER)


func _on_fish_attack_started(_target: Node, _world_position: Vector2) -> void:
	play_sfx(SOUND_FISH_LEAP)


func _on_bonus_stage_finished(_bonus_score: int, _perfect: bool) -> void:
	play_sfx(SOUND_BONUS_CLEAR)


func _ensure_streams_built() -> void:
	if _streams_built:
		return
	if _shared_streams.is_empty():
		_shared_streams[SOUND_FLAP] = _synth_flap()
		_shared_streams[SOUND_POP] = _synth_pop()
		_shared_streams[SOUND_BOUNCE] = _synth_bounce()
		_shared_streams[SOUND_INFLATE] = _synth_inflate()
		_shared_streams[SOUND_SPLASH] = _synth_splash()
		_shared_streams[SOUND_WAVE_CLEAR] = _synth_wave_clear()
		_shared_streams[SOUND_DEFEAT] = _synth_defeat()
		_shared_streams[SOUND_THUNDER] = _synth_thunder()
		_shared_streams[SOUND_FISH_LEAP] = _synth_fish_leap()
		_shared_streams[SOUND_BONUS_CLEAR] = _synth_bonus_clear()
		_shared_streams[SOUND_WAVE_START] = _synth_wave_start()
		_shared_streams[SOUND_LAST_BALLOON] = _synth_last_balloon()
		_shared_streams[SOUND_FISH_TELEGRAPH] = _synth_fish_telegraph()
		_shared_streams[SOUND_GAME_OVER] = _synth_game_over()
	_streams = _shared_streams
	_streams_built = true


func _build_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.mix_rate = MIX_RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = false

	var count: int = samples.size()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(count * 2)
	for i: int in range(count):
		var val: float = samples[i]
		if is_nan(val) or is_inf(val):
			val = 0.0
		var clamped: float = clampf(val, -0.95, 0.95)
		var pcm: int = int(roundf(clamped * 32767.0))
		bytes.encode_s16(i * 2, pcm)
	wav.data = bytes
	return wav


func _triangle_wave(phase: float) -> float:
	var norm: float = fposmod(phase / TAU, 1.0)
	return 1.0 - 4.0 * absf(norm - 0.5)


func _square_wave(phase: float, duty: float = 0.5) -> float:
	var norm: float = fposmod(phase / TAU, 1.0)
	return 1.0 if norm < duty else -1.0


func _synth_flap() -> AudioStreamWAV:
	# Soft airy pitch-up chirp (~70ms)
	var duration: float = 0.070
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 101
	var phase: float = 0.0
	var lp_noise: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(260.0, 560.0, pow(t, 0.85))
		phase += TAU * freq / float(MIX_RATE)
		var tone: float = sin(phase) * 0.7 + _triangle_wave(phase) * 0.3
		lp_noise = lerpf(lp_noise, rng.randf_range(-1.0, 1.0), 0.28)
		var env: float = sin(t * PI) * pow(1.0 - t, 0.4)
		samples[i] = (tone * 0.55 + lp_noise * 0.25) * env * 0.72
	return _build_wav(samples)


func _synth_pop() -> AudioStreamWAV:
	# Crisp balloon pop: punchy noise crack + fast pitch drop (~90ms)
	var duration: float = 0.090
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 202
	var phase: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(620.0, 88.0, pow(t, 0.45))
		phase += TAU * freq / float(MIX_RATE)
		var body: float = sin(phase) * exp(-t * 8.5)
		var crack: float = rng.randf_range(-1.0, 1.0) * exp(-t * 24.0)
		var attack: float = minf(1.0, t * 40.0)
		samples[i] = (body * 0.65 + crack * 0.60) * attack * 0.90
	return _build_wav(samples)


func _synth_bounce() -> AudioStreamWAV:
	# Comic rubbery boing sweep (~130ms)
	var duration: float = 0.130
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var wobble: float = sin(t * TAU * 4.5) * 42.0 * (1.0 - t)
		var freq: float = lerpf(195.0, 490.0, 1.0 - pow(1.0 - t, 2.0)) + wobble
		phase += TAU * maxf(60.0, freq) / float(MIX_RATE)
		var tone: float = sin(phase) * 0.75 + _triangle_wave(phase * 2.0) * 0.20
		var attack: float = minf(1.0, t * 25.0)
		var decay: float = pow(1.0 - t, 1.15)
		samples[i] = tone * attack * decay * 0.80
	return _build_wav(samples)


func _synth_inflate() -> AudioStreamWAV:
	# Rising pump puff (~140ms)
	var duration: float = 0.140
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 404
	var phase: float = 0.0
	var air: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(185.0, 440.0, t * t)
		phase += TAU * freq / float(MIX_RATE)
		air = lerpf(air, rng.randf_range(-1.0, 1.0), lerpf(0.18, 0.42, t))
		var tone: float = _triangle_wave(phase) * 0.48
		var env: float = sin(t * PI)
		samples[i] = (tone + air * 0.42) * env * 0.72
	return _build_wav(samples)


func _synth_splash() -> AudioStreamWAV:
	# Filtered water splash noise sweep + tiny bubble blips (~200ms)
	var duration: float = 0.200
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 505
	var lp: float = 0.0
	var bubble_phase: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var cutoff: float = lerpf(0.55, 0.08, t)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), cutoff)
		var bubble_freq: float = lerpf(320.0, 740.0, fposmod(t * 3.0, 1.0))
		bubble_phase += TAU * bubble_freq / float(MIX_RATE)
		var bubble: float = sin(bubble_phase) * 0.18 * (1.0 - t)
		var attack: float = minf(1.0, t * 22.0)
		var decay: float = pow(1.0 - t, 1.4)
		samples[i] = (lp * 0.85 + bubble) * attack * decay * 0.86
	return _build_wav(samples)


func _synth_wave_clear() -> AudioStreamWAV:
	# Dramatic 5-note arcade victory fanfare (~520ms): C5 -> E5 -> G5 -> B5 -> C6 with harmony & bass
	var duration: float = 0.520
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var notes: Array[float] = [523.25, 659.25, 783.99, 987.77, 1046.50]
	var harmony: Array[float] = [329.63, 392.00, 523.25, 659.25, 783.99]
	var boundaries: Array[float] = [0.0, 0.085, 0.170, 0.255, 0.340, 0.520]
	var phase: float = 0.0
	var harm_phase: float = 0.0
	var sub_phase: float = 0.0

	for i: int in range(count):
		var sec: float = float(i) / float(MIX_RATE)
		var note_idx: int = 4
		for n: int in range(5):
			if sec < boundaries[n + 1]:
				note_idx = n
				break
		var note_start: float = boundaries[note_idx]
		var note_len: float = boundaries[note_idx + 1] - note_start
		var local_t: float = clampf((sec - note_start) / maxf(0.001, note_len), 0.0, 1.0)
		var freq: float = notes[note_idx]
		var h_freq: float = harmony[note_idx]
		phase += TAU * freq / float(MIX_RATE)
		harm_phase += TAU * h_freq / float(MIX_RATE)
		sub_phase += TAU * (freq * 0.25) / float(MIX_RATE)

		var wave: float = (
			_square_wave(phase, 0.25) * 0.38
			+ _square_wave(harm_phase, 0.50) * 0.22
			+ _triangle_wave(sub_phase) * 0.34
		)
		var attack: float = minf(1.0, local_t * 24.0)
		var release: float = pow(1.0 - local_t, 0.65 if note_idx == 4 else 1.15)
		samples[i] = wave * attack * release * 0.78
	return _build_wav(samples)


func _synth_defeat() -> AudioStreamWAV:
	# Punchy 3-step comical-dramatic retro descending slide (~420ms)
	var duration: float = 0.420
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var bass_phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var base_freq: float = 440.0
		if t < 0.28:
			base_freq = lerpf(466.16, 392.00, t / 0.28)
		elif t < 0.56:
			base_freq = lerpf(369.99, 293.66, (t - 0.28) / 0.28)
		else:
			base_freq = lerpf(277.18, 128.00, (t - 0.56) / 0.44)
		var vibrato: float = sin(t * TAU * 9.0) * 15.0
		var final_freq: float = maxf(55.0, base_freq + vibrato)
		phase += TAU * final_freq / float(MIX_RATE)
		bass_phase += TAU * (final_freq * 0.5) / float(MIX_RATE)
		var wave: float = _square_wave(phase, 0.30) * 0.38 + _triangle_wave(bass_phase) * 0.48
		var attack: float = minf(1.0, t * 28.0)
		var tail: float = 1.0 if t < 0.78 else (1.0 - (t - 0.78) / 0.22)
		samples[i] = wave * attack * tail * 0.80
	return _build_wav(samples)


func _synth_thunder() -> AudioStreamWAV:
	# Dramatic electric bolt snap + modulated 8-bit zap + deep rolling sub-bass thunder (~300ms)
	var duration: float = 0.300
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 707
	var zap_phase: float = 0.0
	var sub_phase: float = 0.0
	var rumble_lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var zap_freq: float = lerpf(1680.0, 175.0, pow(t, 0.50)) + sin(t * TAU * 22.0) * 150.0
		zap_phase += TAU * maxf(80.0, zap_freq) / float(MIX_RATE)
		sub_phase += TAU * lerpf(98.0, 44.0, t) / float(MIX_RATE)
		var zap: float = _square_wave(zap_phase, 0.25) * exp(-t * 8.5) * 0.52
		var raw_noise: float = rng.randf_range(-1.0, 1.0)
		var bolt_snap: float = raw_noise * exp(-t * 34.0) * 0.55
		var crackle: float = raw_noise * (1.0 if (i % 17 < 4) else 0.22) * exp(-t * 6.0) * 0.44
		rumble_lp = lerpf(rumble_lp, raw_noise, 0.055)
		var rumble: float = (rumble_lp * 0.85 + _triangle_wave(sub_phase) * 0.35) * pow(1.0 - t, 1.05) * 0.82
		var attack: float = minf(1.0, t * 48.0)
		samples[i] = (zap + bolt_snap + crackle + rumble) * attack * 0.90
	return _build_wav(samples)


func _synth_fish_leap() -> AudioStreamWAV:
	# Dramatic low-to-high water lunge whoosh + punchy double-snap chomp + spray (~320ms)
	var duration: float = 0.320
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 808
	var sweep_phase: float = 0.0
	var water_lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(105.0, 620.0, pow(t, 0.80))
		sweep_phase += TAU * freq / float(MIX_RATE)
		var whoosh_tone: float = _triangle_wave(sweep_phase) * 0.46 + _square_wave(sweep_phase * 0.5, 0.25) * 0.22
		var cutoff: float = lerpf(0.14, 0.65, sin(t * PI))
		water_lp = lerpf(water_lp, rng.randf_range(-1.0, 1.0), cutoff)
		var chomp: float = 0.0
		if t >= 0.48 and t <= 0.68:
			var ct: float = (t - 0.48) / 0.20
			chomp = (_square_wave(ct * TAU * 8.0, 0.25) * 0.45 + rng.randf_range(-0.65, 0.65)) * exp(-ct * 7.0)
		elif t >= 0.70 and t <= 0.82:
			var ct2: float = (t - 0.70) / 0.12
			chomp = (sin(ct2 * TAU * 6.0) * 0.35 + rng.randf_range(-0.45, 0.45)) * exp(-ct2 * 9.0)
		var env: float = sin(t * PI) * 0.92 + 0.08 * (1.0 - t)
		samples[i] = ((whoosh_tone + water_lp * 0.56) * env + chomp * 0.82) * 0.85
	return _build_wav(samples)


func _synth_bonus_clear() -> AudioStreamWAV:
	# Sparkling upbeat 7-note celebration jingle (~580ms): C5->E5->G5->B5->C6->D6->E6 with chordal finish
	var duration: float = 0.580
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var notes: Array[float] = [523.25, 659.25, 783.99, 987.77, 1046.50, 1174.66, 1318.51]
	var boundaries: Array[float] = [0.0, 0.065, 0.130, 0.195, 0.260, 0.330, 0.405, 0.580]
	var phase: float = 0.0
	var harm_phase: float = 0.0
	var shimmer_phase: float = 0.0

	for i: int in range(count):
		var sec: float = float(i) / float(MIX_RATE)
		var note_idx: int = 6
		for n: int in range(7):
			if sec < boundaries[n + 1]:
				note_idx = n
				break
		var note_start: float = boundaries[note_idx]
		var note_len: float = boundaries[note_idx + 1] - note_start
		var local_t: float = clampf((sec - note_start) / maxf(0.001, note_len), 0.0, 1.0)
		var freq: float = notes[note_idx]
		phase += TAU * freq / float(MIX_RATE)
		harm_phase += TAU * (freq * 0.75) / float(MIX_RATE)
		shimmer_phase += TAU * (freq * 1.5) / float(MIX_RATE)

		var wave: float = (
			_square_wave(phase, 0.25) * 0.36
			+ _triangle_wave(harm_phase) * 0.32
			+ sin(shimmer_phase) * 0.20
		)
		var attack: float = minf(1.0, local_t * 26.0)
		var release: float = pow(1.0 - local_t, 0.60 if note_idx == 6 else 1.20)
		samples[i] = wave * attack * release * 0.78
	return _build_wav(samples)


func _synth_wave_start() -> AudioStreamWAV:
	# Energetic 5-note arcade level-start fanfare (~480ms): G4 -> C5 -> E5 -> G5 -> C6
	var duration: float = 0.480
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var notes: Array[float] = [392.00, 523.25, 659.25, 783.99, 1046.50]
	var bass_notes: Array[float] = [196.00, 261.63, 261.63, 392.00, 261.63]
	var boundaries: Array[float] = [0.0, 0.075, 0.150, 0.225, 0.310, 0.480]
	var phase: float = 0.0
	var bass_phase: float = 0.0

	for i: int in range(count):
		var sec: float = float(i) / float(MIX_RATE)
		var note_idx: int = 4
		for n: int in range(5):
			if sec < boundaries[n + 1]:
				note_idx = n
				break
		var note_start: float = boundaries[note_idx]
		var note_len: float = boundaries[note_idx + 1] - note_start
		var local_t: float = clampf((sec - note_start) / maxf(0.001, note_len), 0.0, 1.0)
		phase += TAU * notes[note_idx] / float(MIX_RATE)
		bass_phase += TAU * bass_notes[note_idx] / float(MIX_RATE)

		var wave: float = _square_wave(phase, 0.25) * 0.44 + _triangle_wave(bass_phase) * 0.38
		var attack: float = minf(1.0, local_t * 28.0)
		var release: float = pow(1.0 - local_t, 0.65 if note_idx == 4 else 1.25)
		samples[i] = wave * attack * release * 0.78
	return _build_wav(samples)


func _synth_last_balloon() -> AudioStreamWAV:
	# Tense short 3-chirp warning alert (~220ms) when player drops from 2 to 1 balloon
	var duration: float = 0.220
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var notes: Array[float] = [880.00, 1174.66, 880.00]
	var boundaries: Array[float] = [0.0, 0.070, 0.140, 0.220]
	var phase: float = 0.0

	for i: int in range(count):
		var sec: float = float(i) / float(MIX_RATE)
		var note_idx: int = 2
		for n: int in range(3):
			if sec < boundaries[n + 1]:
				note_idx = n
				break
		var note_start: float = boundaries[note_idx]
		var note_len: float = boundaries[note_idx + 1] - note_start
		var local_t: float = clampf((sec - note_start) / maxf(0.001, note_len), 0.0, 1.0)
		phase += TAU * notes[note_idx] / float(MIX_RATE)

		var wave: float = _square_wave(phase, 0.25) * 0.52 + _triangle_wave(phase * 0.5) * 0.26
		var attack: float = minf(1.0, local_t * 32.0)
		var release: float = pow(1.0 - local_t, 1.35)
		samples[i] = wave * attack * release * 0.76
	return _build_wav(samples)


func _synth_fish_telegraph() -> AudioStreamWAV:
	# Ascending suspense trill (~320ms) warning of imminent giant fish attack
	var duration: float = 0.320
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 909
	var phase: float = 0.0
	var water_lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var base_freq: float = lerpf(293.66, 554.37, pow(t, 0.90))
		var trill_step: float = 1.059463 if (int(floorf(t * 16.0)) % 2 == 1) else 1.0
		phase += TAU * (base_freq * trill_step) / float(MIX_RATE)
		water_lp = lerpf(water_lp, rng.randf_range(-1.0, 1.0), 0.16)
		var tone: float = _square_wave(phase, 0.30) * 0.38 + _triangle_wave(phase * 0.5) * 0.32
		var env: float = minf(1.0, t * 14.0) * (0.65 + 0.35 * t) * (1.0 if t < 0.88 else (1.0 - (t - 0.88) / 0.12))
		samples[i] = (tone + water_lp * 0.18) * env * 0.78
	return _build_wav(samples)


func _synth_game_over() -> AudioStreamWAV:
	# Richer comical-dramatic descending 8-bit arcade cadence (~760ms): E5->Eb5->D5->C5->G4->C4
	var duration: float = 0.760
	var count: int = int(roundf(duration * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var notes: Array[float] = [659.25, 622.25, 587.33, 523.25, 392.00, 261.63]
	var bass_notes: Array[float] = [329.63, 311.13, 293.66, 261.63, 196.00, 130.81]
	var boundaries: Array[float] = [0.0, 0.105, 0.210, 0.315, 0.430, 0.555, 0.760]
	var phase: float = 0.0
	var bass_phase: float = 0.0

	for i: int in range(count):
		var sec: float = float(i) / float(MIX_RATE)
		var note_idx: int = 5
		for n: int in range(6):
			if sec < boundaries[n + 1]:
				note_idx = n
				break
		var note_start: float = boundaries[note_idx]
		var note_len: float = boundaries[note_idx + 1] - note_start
		var local_t: float = clampf((sec - note_start) / maxf(0.001, note_len), 0.0, 1.0)

		var freq: float = notes[note_idx]
		var b_freq: float = bass_notes[note_idx]
		if note_idx == 5:
			# Comical subtle downward bend + vibrato on the final note
			var bend: float = lerpf(1.0, 0.91, local_t)
			var vib: float = sin(local_t * TAU * 6.0) * 6.0
			freq = freq * bend + vib
			b_freq = b_freq * bend

		phase += TAU * maxf(50.0, freq) / float(MIX_RATE)
		bass_phase += TAU * maxf(40.0, b_freq) / float(MIX_RATE)

		var wave: float = _square_wave(phase, 0.35) * 0.38 + _triangle_wave(bass_phase) * 0.46
		var attack: float = minf(1.0, local_t * 24.0)
		var release: float = pow(1.0 - local_t, 0.55 if note_idx == 5 else 1.15)
		samples[i] = wave * attack * release * 0.80
	return _build_wav(samples)
