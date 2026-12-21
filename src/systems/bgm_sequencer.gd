class_name BgmSequencer
extends Node

## Procedural 8-bit NES-style chiptune BGM synthesizer and dynamic music controller.
## Synthesizes 4 seamless looping 16-bit mono AudioStreamWAV tracks in memory
## (zero external audio files), with EventBus ducking, tension mode, and HTML5 gesture resume.

const MIX_RATE: int = 22050
const BASE_VOLUME_DB: float = -16.0
const MUTED_VOLUME_DB: float = -80.0
const TENSION_PITCH_SCALE: float = 1.045
const DEFAULT_DUCK_DURATION_SEC: float = 0.6
const DEFAULT_DUCK_DROP_DB: float = -6.0

const THEME_TITLE: StringName = &"title"
const THEME_CLASSIC: StringName = &"classic"
const THEME_BALLOON_TRIP: StringName = &"balloon_trip"
const THEME_BONUS_STAGE: StringName = &"bonus_stage"

const BPM_TITLE: float = 124.0
const BPM_CLASSIC: float = 136.0
const BPM_BALLOON_TRIP: float = 164.0
const BPM_BONUS_STAGE: float = 152.0

# Static PCM cache (raw PackedByteArray, not ObjectDB Resources) so tracks are
# synthesized once per session across scenes with zero ObjectDB leaks on exit.
static var _shared_pcm_cache: Dictionary = {}

var _instance_streams: Dictionary = {}
var _player: AudioStreamPlayer = null
var _current_theme: StringName = &""
var _pending_web_theme: StringName = &""
var _music_enabled: bool = true
var _tension_mode: bool = false
var _signals_connected: bool = false
var _user_gesture_received: bool = true

var _duck_active: bool = false
var _duck_offset_db: float = 0.0
var _duck_target_offset_db: float = 0.0
var _duck_elapsed: float = 0.0
var _duck_total_duration: float = 0.0
var _duck_hold_duration: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("bgm_sequencer")
	_user_gesture_received = not OS.has_feature("web")
	if GameManager != null and GameManager.save_manager != null:
		_music_enabled = GameManager.save_manager.get_music_enabled()
	_ensure_player()
	_connect_event_bus()
	_apply_player_state()


func _exit_tree() -> void:
	_disconnect_event_bus()
	if _player != null and is_instance_valid(_player):
		if _player.playing:
			_player.stop()
		_player.stream = null
	_instance_streams.clear()


func _input(event: InputEvent) -> void:
	if _user_gesture_received:
		return
	if _is_user_gesture_event(event):
		notify_user_gesture()


func _process(delta: float) -> void:
	if not _duck_active:
		return
	if delta <= 0.0:
		return
	_duck_elapsed += delta
	if _duck_elapsed >= _duck_total_duration:
		_duck_active = false
		_duck_offset_db = 0.0
		_duck_target_offset_db = 0.0
		_duck_elapsed = 0.0
		_duck_total_duration = 0.0
		_duck_hold_duration = 0.0
	elif _duck_elapsed <= _duck_hold_duration:
		_duck_offset_db = _duck_target_offset_db
	else:
		var release_len: float = maxf(0.001, _duck_total_duration - _duck_hold_duration)
		var release_t: float = clampf((_duck_elapsed - _duck_hold_duration) / release_len, 0.0, 1.0)
		_duck_offset_db = lerpf(_duck_target_offset_db, 0.0, release_t)
	_apply_player_state()


static func get_cached_theme_count() -> int:
	return _shared_pcm_cache.size()


static func get_theme_bpm(theme_name: StringName) -> float:
	match theme_name:
		THEME_TITLE:
			return BPM_TITLE
		THEME_CLASSIC:
			return BPM_CLASSIC
		THEME_BALLOON_TRIP:
			return BPM_BALLOON_TRIP
		THEME_BONUS_STAGE:
			return BPM_BONUS_STAGE
		_:
			return 0.0


func get_available_themes() -> Array[StringName]:
	return [
		THEME_TITLE,
		THEME_CLASSIC,
		THEME_BALLOON_TRIP,
		THEME_BONUS_STAGE,
	]


func get_track_stream(theme_name: StringName) -> AudioStreamWAV:
	if not _is_valid_theme(theme_name):
		return null
	if _instance_streams.has(theme_name):
		var cached_inst: AudioStreamWAV = _instance_streams.get(theme_name) as AudioStreamWAV
		if cached_inst != null:
			return cached_inst
	if _shared_pcm_cache.has(theme_name):
		var cached_pcm: PackedByteArray = _shared_pcm_cache.get(theme_name) as PackedByteArray
		if not cached_pcm.is_empty():
			var wrapped: AudioStreamWAV = _wrap_pcm_wav(cached_pcm)
			_instance_streams[theme_name] = wrapped
			return wrapped
	var built: AudioStreamWAV = _synthesize_theme(theme_name)
	if built != null:
		_shared_pcm_cache[theme_name] = built.data
		_instance_streams[theme_name] = built
	return built


func _wrap_pcm_wav(bytes: PackedByteArray) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.mix_rate = MIX_RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = bytes.size() / 2
	wav.data = bytes
	return wav


func play_theme(theme_name: StringName) -> bool:
	if not _is_valid_theme(theme_name):
		return false
	var stream: AudioStreamWAV = get_track_stream(theme_name)
	if stream == null:
		return false

	_ensure_player()
	var theme_changed: bool = (_current_theme != theme_name)
	_current_theme = theme_name
	_tension_mode = false

	if not _music_enabled:
		if _player != null and _player.playing:
			_player.stop()
		_apply_player_state()
		return true

	if not _user_gesture_received:
		_pending_web_theme = theme_name
		_apply_player_state()
		return true

	_pending_web_theme = &""
	if _player != null:
		if theme_changed or _player.stream != stream:
			_player.stream = stream
			_apply_player_state()
			_play_audio_stream()
		elif not _player.playing:
			_apply_player_state()
			_play_audio_stream()
		else:
			_apply_player_state()
	return true


func stop_music() -> void:
	_current_theme = &""
	_pending_web_theme = &""
	_tension_mode = false
	_duck_active = false
	_duck_offset_db = 0.0
	_duck_target_offset_db = 0.0
	_duck_elapsed = 0.0
	_duck_total_duration = 0.0
	_duck_hold_duration = 0.0
	if _player != null and _player.playing:
		_player.stop()
	_apply_player_state()


func set_tension_mode(active: bool) -> void:
	_tension_mode = active
	_apply_player_state()


func is_tension_mode() -> bool:
	return _tension_mode


func duck(duration_sec: float = DEFAULT_DUCK_DURATION_SEC, drop_db: float = DEFAULT_DUCK_DROP_DB) -> void:
	var safe_duration: float = maxf(0.05, duration_sec)
	var signed_drop: float = -absf(drop_db)
	if _duck_active:
		var remaining: float = maxf(0.0, _duck_total_duration - _duck_elapsed)
		_duck_target_offset_db = minf(_duck_target_offset_db, signed_drop)
		_duck_offset_db = minf(_duck_offset_db, _duck_target_offset_db)
		_duck_total_duration = maxf(remaining, safe_duration)
		_duck_hold_duration = _duck_total_duration * 0.65
		_duck_elapsed = 0.0
	else:
		_duck_active = true
		_duck_target_offset_db = signed_drop
		_duck_offset_db = signed_drop
		_duck_total_duration = safe_duration
		_duck_hold_duration = safe_duration * 0.65
		_duck_elapsed = 0.0
	_apply_player_state()


func is_ducking() -> bool:
	return _duck_active


func set_music_enabled(enabled: bool) -> void:
	_music_enabled = enabled
	if not _music_enabled:
		if _player != null and _player.playing:
			_player.stop()
		_apply_player_state()
		return

	if _current_theme != &"":
		var stream: AudioStreamWAV = get_track_stream(_current_theme)
		_ensure_player()
		if not _user_gesture_received:
			_pending_web_theme = _current_theme
		elif _player != null and stream != null:
			_player.stream = stream
			_apply_player_state()
			if not _player.playing:
				_play_audio_stream()
			return
	_apply_player_state()


func _play_audio_stream() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	# Headless AudioDriverDummy does not drain playback handles on immediate --quit.
	if DisplayServer.get_name() == "headless":
		return
	_player.play()


func is_music_enabled() -> bool:
	return _music_enabled


func get_current_theme() -> StringName:
	return _current_theme


func get_effective_volume_db() -> float:
	if not _music_enabled:
		return MUTED_VOLUME_DB
	return BASE_VOLUME_DB + _duck_offset_db


func notify_user_gesture() -> void:
	_user_gesture_received = true
	if _pending_web_theme != &"" and _music_enabled:
		var queued: StringName = _pending_web_theme
		_pending_web_theme = &""
		play_theme(queued)


func _is_user_gesture_event(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		return key_ev.pressed and not key_ev.echo
	if event is InputEventMouseButton:
		var mouse_ev: InputEventMouseButton = event as InputEventMouseButton
		return mouse_ev.pressed
	if event is InputEventScreenTouch:
		var touch_ev: InputEventScreenTouch = event as InputEventScreenTouch
		return touch_ev.pressed
	if event is InputEventJoypadButton:
		var joy_ev: InputEventJoypadButton = event as InputEventJoypadButton
		return joy_ev.pressed
	return false


func _is_valid_theme(theme_name: StringName) -> bool:
	return (
		theme_name == THEME_TITLE
		or theme_name == THEME_CLASSIC
		or theme_name == THEME_BALLOON_TRIP
		or theme_name == THEME_BONUS_STAGE
	)


func _ensure_player() -> void:
	if _player != null and is_instance_valid(_player):
		return
	_player = AudioStreamPlayer.new()
	_player.name = "BGMPlayer"
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_player)


func _apply_player_state() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_player.volume_db = get_effective_volume_db()
	_player.pitch_scale = TENSION_PITCH_SCALE if _tension_mode else 1.0


func _connect_event_bus() -> void:
	if _signals_connected or EventBus == null:
		return
	if not EventBus.balloon_popped.is_connected(_on_balloon_popped):
		EventBus.balloon_popped.connect(_on_balloon_popped)
	if not EventBus.wave_cleared.is_connected(_on_wave_cleared):
		EventBus.wave_cleared.connect(_on_wave_cleared)
	if not EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.connect(_on_player_died)
	if not EventBus.game_over.is_connected(_on_game_over):
		EventBus.game_over.connect(_on_game_over)
	if EventBus.has_signal("fish_attack_started") and not EventBus.is_connected("fish_attack_started", _on_fish_attack_started):
		EventBus.connect("fish_attack_started", _on_fish_attack_started)
	if EventBus.has_signal("lightning_spark_spawned") and not EventBus.is_connected("lightning_spark_spawned", _on_lightning_spark_spawned):
		EventBus.connect("lightning_spark_spawned", _on_lightning_spark_spawned)
	if EventBus.has_signal("bonus_stage_finished") and not EventBus.is_connected("bonus_stage_finished", _on_bonus_stage_finished):
		EventBus.connect("bonus_stage_finished", _on_bonus_stage_finished)
	_signals_connected = true


func _disconnect_event_bus() -> void:
	if EventBus == null:
		_signals_connected = false
		return
	if EventBus.balloon_popped.is_connected(_on_balloon_popped):
		EventBus.balloon_popped.disconnect(_on_balloon_popped)
	if EventBus.wave_cleared.is_connected(_on_wave_cleared):
		EventBus.wave_cleared.disconnect(_on_wave_cleared)
	if EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.disconnect(_on_player_died)
	if EventBus.game_over.is_connected(_on_game_over):
		EventBus.game_over.disconnect(_on_game_over)
	if EventBus.has_signal("fish_attack_started") and EventBus.is_connected("fish_attack_started", _on_fish_attack_started):
		EventBus.disconnect("fish_attack_started", _on_fish_attack_started)
	if EventBus.has_signal("lightning_spark_spawned") and EventBus.is_connected("lightning_spark_spawned", _on_lightning_spark_spawned):
		EventBus.disconnect("lightning_spark_spawned", _on_lightning_spark_spawned)
	if EventBus.has_signal("bonus_stage_finished") and EventBus.is_connected("bonus_stage_finished", _on_bonus_stage_finished):
		EventBus.disconnect("bonus_stage_finished", _on_bonus_stage_finished)
	_signals_connected = false


func _on_balloon_popped(victim: Node, _attacker: Node, remaining_balloons: int) -> void:
	if victim is Player and remaining_balloons == 1:
		set_tension_mode(true)


func _on_wave_cleared(_wave_number: int) -> void:
	set_tension_mode(false)
	duck(0.75, -6.5)


func _on_player_died(_player: Node, _cause: String) -> void:
	duck(0.65, -6.5)


func _on_game_over(_final_score: int) -> void:
	set_tension_mode(false)
	duck(1.0, -8.0)


func _on_fish_attack_started(_target: Node, _world_position: Vector2) -> void:
	duck(0.55, -5.5)


func _on_lightning_spark_spawned(_spark: Node, _world_position: Vector2) -> void:
	set_tension_mode(true)
	duck(0.45, -5.0)


func _on_bonus_stage_finished(_bonus_score: int, _perfect: bool) -> void:
	set_tension_mode(false)
	duck(0.85, -6.5)


# ==============================================================================
# Procedural 4-Channel NES Chiptune Synthesis (Pulse Lead, Pulse Arp, Tri Bass, Soft Noise)
# ==============================================================================

func _midi_to_freq(midi_note: int) -> float:
	if midi_note <= 0:
		return 0.0
	return 440.0 * pow(2.0, float(midi_note - 69) / 12.0)


func _synthesize_theme(theme_name: StringName) -> AudioStreamWAV:
	match theme_name:
		THEME_TITLE:
			return _build_title_theme()
		THEME_CLASSIC:
			return _build_classic_theme()
		THEME_BALLOON_TRIP:
			return _build_balloon_trip_theme()
		THEME_BONUS_STAGE:
			return _build_bonus_stage_theme()
		_:
			return null


func _build_title_theme() -> AudioStreamWAV:
	# Gentle, airy welcoming 8-bit motif in C Major (124 BPM, 64 steps, ~1.5-beat rest at loop end)
	var lead: PackedInt32Array = PackedInt32Array([
		72, 0, 76, 0, 79, 0, 76, 0, 74, 0, 0, 0, 72, 0, 0, 0,
		77, 0, 81, 0, 79, 0, 76, 0, 74, 0, 0, 0, 0, 0, 0, 0,
		72, 0, 76, 79, 81, 0, 79, 0, 77, 0, 76, 0, 74, 0, 0, 0,
		76, 0, 74, 0, 72, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	])
	var arp: PackedInt32Array = PackedInt32Array([
		0, 64, 0, 67, 0, 64, 0, 0, 0, 62, 0, 67, 0, 64, 0, 0,
		0, 69, 0, 72, 0, 67, 0, 0, 0, 65, 0, 62, 0, 0, 0, 0,
		0, 64, 0, 67, 0, 69, 0, 0, 0, 65, 0, 64, 0, 62, 0, 0,
		0, 64, 0, 62, 0, 64, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	])
	var bass: PackedInt32Array = PackedInt32Array([
		48, 0, 0, 0, 55, 0, 0, 0, 50, 0, 0, 0, 48, 0, 0, 0,
		53, 0, 0, 0, 48, 0, 0, 0, 55, 0, 0, 50, 0, 0, 0, 0,
		48, 0, 0, 0, 57, 0, 0, 0, 53, 0, 0, 0, 50, 0, 0, 0,
		55, 0, 50, 0, 48, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	])
	var drums: PackedInt32Array = PackedInt32Array([
		1, 0, 0, 3, 2, 0, 0, 0, 1, 0, 0, 3, 2, 0, 0, 0,
		1, 0, 0, 3, 2, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0,
		1, 0, 0, 3, 2, 0, 0, 0, 1, 0, 0, 3, 2, 0, 0, 0,
		1, 0, 2, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	])
	return _render_chiptune(BPM_TITLE, 2.0, lead, arp, bass, drums, 0.25, 0.25, 0.24, 0.07, 0.24, 0.06, 1001)


func _build_classic_theme() -> AudioStreamWAV:
	# Light bouncy arcade 8-bit theme in G Major (136 BPM, 64 steps, real rests & quiet turnaround)
	var lead: PackedInt32Array = PackedInt32Array([
		74, 0, 79, 0, 76, 74, 71, 0, 72, 0, 76, 0, 74, 0, 0, 0,
		74, 0, 79, 0, 81, 0, 76, 0, 71, 0, 0, 0, 0, 0, 0, 0,
		79, 0, 76, 0, 81, 0, 79, 0, 74, 0, 76, 74, 71, 0, 0, 0,
		72, 0, 74, 0, 76, 0, 74, 0, 79, 0, 0, 0, 0, 0, 0, 0,
	])
	var arp: PackedInt32Array = PackedInt32Array([
		0, 67, 0, 71, 0, 67, 0, 0, 0, 64, 0, 67, 0, 66, 0, 0,
		0, 67, 0, 71, 0, 67, 0, 0, 0, 62, 0, 66, 0, 0, 0, 0,
		0, 67, 0, 71, 0, 64, 0, 0, 0, 67, 0, 71, 0, 67, 0, 0,
		0, 64, 0, 67, 0, 66, 0, 0, 0, 67, 0, 0, 0, 0, 0, 0,
	])
	var bass: PackedInt32Array = PackedInt32Array([
		43, 0, 50, 0, 43, 0, 47, 0, 48, 0, 55, 0, 50, 0, 0, 0,
		43, 0, 50, 0, 52, 0, 55, 0, 50, 0, 54, 0, 50, 0, 0, 0,
		52, 0, 55, 0, 48, 0, 55, 0, 43, 0, 50, 0, 52, 0, 0, 0,
		48, 0, 55, 0, 50, 0, 54, 0, 43, 0, 0, 0, 0, 0, 0, 0,
	])
	var drums: PackedInt32Array = PackedInt32Array([
		1, 0, 2, 3, 1, 0, 2, 0, 1, 0, 2, 3, 1, 0, 0, 0,
		1, 0, 2, 3, 1, 0, 2, 0, 1, 0, 0, 0, 0, 0, 0, 0,
		1, 0, 2, 3, 1, 0, 2, 0, 1, 0, 2, 3, 1, 0, 0, 0,
		1, 0, 2, 3, 1, 0, 2, 0, 1, 0, 0, 0, 0, 0, 0, 0,
	])
	return _render_chiptune(BPM_CLASSIC, 2.0, lead, arp, bass, drums, 0.25, 0.25, 0.23, 0.06, 0.24, 0.06, 2002)


func _build_balloon_trip_theme() -> AudioStreamWAV:
	# Frantic, electric race-against-the-sparks 8-bit theme in E minor (164 BPM, 64 steps)
	var lead: PackedInt32Array = PackedInt32Array([
		76, 79, 83, 0, 81, 79, 76, 0, 79, 83, 86, 0, 83, 0, 0, 0,
		84, 83, 79, 0, 81, 84, 88, 0, 86, 83, 81, 79, 78, 0, 0, 0,
		88, 0, 86, 83, 81, 0, 79, 76, 81, 84, 83, 81, 79, 0, 76, 0,
		78, 81, 83, 0, 86, 83, 79, 78, 76, 0, 0, 0, 0, 0, 0, 0,
	])
	var arp: PackedInt32Array = PackedInt32Array([
		0, 64, 67, 71, 0, 67, 64, 0, 0, 67, 71, 74, 0, 71, 0, 0,
		0, 60, 64, 67, 0, 64, 69, 0, 0, 62, 66, 69, 0, 66, 0, 0,
		0, 71, 67, 64, 0, 69, 64, 60, 0, 64, 69, 72, 0, 67, 64, 0,
		0, 59, 63, 66, 0, 66, 63, 59, 0, 64, 0, 0, 0, 0, 0, 0,
	])
	var bass: PackedInt32Array = PackedInt32Array([
		40, 52, 40, 52, 40, 52, 43, 55, 40, 52, 43, 55, 40, 52, 0, 0,
		36, 48, 36, 48, 36, 48, 45, 57, 38, 50, 38, 50, 38, 50, 0, 0,
		40, 52, 43, 55, 45, 57, 43, 55, 45, 57, 48, 60, 43, 55, 40, 52,
		47, 59, 47, 59, 47, 59, 45, 57, 40, 52, 0, 0, 0, 0, 0, 0,
	])
	var drums: PackedInt32Array = PackedInt32Array([
		1, 3, 2, 3, 1, 3, 2, 3, 1, 3, 2, 3, 1, 3, 0, 0,
		1, 3, 2, 3, 1, 3, 2, 3, 1, 3, 2, 3, 1, 2, 0, 0,
		1, 3, 2, 3, 1, 3, 2, 3, 1, 3, 2, 3, 1, 3, 2, 3,
		1, 3, 2, 3, 1, 3, 2, 3, 1, 0, 0, 0, 0, 0, 0, 0,
	])
	return _render_chiptune(BPM_BALLOON_TRIP, 2.0, lead, arp, bass, drums, 0.25, 0.25, 0.26, 0.09, 0.27, 0.085, 3033)


func _build_bonus_stage_theme() -> AudioStreamWAV:
	# Playful bouncy Bonus Stage theme in F Major (152 BPM, 64 steps, crisp staccato + rest pause)
	var lead: PackedInt32Array = PackedInt32Array([
		77, 0, 81, 0, 84, 0, 81, 0, 82, 0, 79, 0, 77, 0, 0, 0,
		79, 0, 82, 0, 84, 0, 79, 0, 77, 0, 0, 0, 0, 0, 0, 0,
		84, 0, 81, 0, 82, 0, 86, 0, 84, 0, 81, 0, 79, 0, 0, 0,
		81, 0, 79, 0, 77, 0, 84, 0, 77, 0, 0, 0, 0, 0, 0, 0,
	])
	var arp: PackedInt32Array = PackedInt32Array([
		0, 65, 0, 72, 0, 69, 0, 0, 0, 65, 0, 70, 0, 67, 0, 0,
		0, 67, 0, 70, 0, 67, 0, 0, 0, 65, 0, 69, 0, 0, 0, 0,
		0, 69, 0, 72, 0, 70, 0, 0, 0, 69, 0, 67, 0, 64, 0, 0,
		0, 69, 0, 67, 0, 65, 0, 0, 0, 65, 0, 0, 0, 0, 0, 0,
	])
	var bass: PackedInt32Array = PackedInt32Array([
		53, 0, 60, 0, 53, 0, 57, 0, 46, 0, 53, 0, 48, 0, 0, 0,
		43, 0, 50, 0, 48, 0, 55, 0, 53, 0, 57, 0, 53, 0, 0, 0,
		53, 0, 60, 0, 46, 0, 53, 0, 53, 0, 57, 0, 48, 0, 0, 0,
		46, 0, 48, 0, 53, 0, 48, 0, 53, 0, 0, 0, 0, 0, 0, 0,
	])
	var drums: PackedInt32Array = PackedInt32Array([
		1, 0, 2, 3, 1, 0, 2, 0, 1, 0, 2, 3, 1, 0, 0, 0,
		1, 0, 2, 3, 1, 0, 2, 0, 1, 0, 0, 0, 0, 0, 0, 0,
		1, 0, 2, 3, 1, 0, 2, 0, 1, 0, 2, 3, 1, 0, 0, 0,
		1, 0, 2, 3, 1, 0, 2, 0, 1, 0, 0, 0, 0, 0, 0, 0,
	])
	return _render_chiptune(BPM_BONUS_STAGE, 2.0, lead, arp, bass, drums, 0.25, 0.25, 0.23, 0.07, 0.24, 0.06, 4004)


func _render_chiptune(
	bpm: float,
	steps_per_beat: float,
	lead_notes: PackedInt32Array,
	arp_notes: PackedInt32Array,
	bass_notes: PackedInt32Array,
	drum_hits: PackedInt32Array,
	lead_duty: float,
	arp_duty: float,
	lead_gain: float,
	arp_gain: float,
	bass_gain: float,
	drum_gain: float,
	rng_seed: int
) -> AudioStreamWAV:
	var step_count: int = lead_notes.size()
	var step_duration: float = 60.0 / (bpm * steps_per_beat)
	var samples_per_step: int = int(roundf(step_duration * float(MIX_RATE)))
	var total_samples: int = step_count * samples_per_step
	var inv_mix_rate: float = 1.0 / float(MIX_RATE)
	var inv_step_samples: float = 1.0 / float(maxi(1, samples_per_step))

	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(total_samples)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = rng_seed

	var lead_phase: float = 0.0
	var arp_phase: float = 0.0
	var bass_phase: float = 0.0
	var kick_phase: float = 0.0

	var lead_lp: float = 0.0
	var arp_lp: float = 0.0
	var noise_lp: float = 0.0
	var master_lp: float = 0.0

	for step_idx: int in range(step_count):
		var lead_midi: int = lead_notes[step_idx]
		var arp_midi: int = arp_notes[step_idx] if step_idx < arp_notes.size() else 0
		var bass_midi: int = bass_notes[step_idx] if step_idx < bass_notes.size() else 0
		var drum_type: int = drum_hits[step_idx] if step_idx < drum_hits.size() else 0

		var lead_inc: float = _midi_to_freq(lead_midi) * inv_mix_rate
		var arp_inc: float = _midi_to_freq(arp_midi) * inv_mix_rate
		var bass_inc: float = _midi_to_freq(bass_midi) * inv_mix_rate

		if drum_type == 1:
			kick_phase = 0.0

		var base_offset: int = step_idx * samples_per_step
		for local_i: int in range(samples_per_step):
			var st: float = float(local_i) * inv_step_samples
			var mix: float = 0.0

			# Channel 1: Soft-plucked NES Pulse Lead (gated ~56% with fast gentle decay)
			if lead_inc > 0.0 and st < 0.58:
				lead_phase += lead_inc
				if lead_phase >= 1.0:
					lead_phase -= floorf(lead_phase)
				var raw_lead: float = 1.0 if lead_phase < lead_duty else -1.0
				lead_lp += (raw_lead - lead_lp) * 0.26
				var gate_t: float = st / 0.58
				var lead_att: float = minf(1.0, st * 26.0)
				var lead_rel: float = pow(maxf(0.0, 1.0 - gate_t), 1.85)
				mix += lead_lp * lead_att * lead_rel * lead_gain
			else:
				lead_lp *= 0.88

			# Channel 2: Sparse short plucked Arpeggio
			if arp_inc > 0.0 and st < 0.45:
				arp_phase += arp_inc
				if arp_phase >= 1.0:
					arp_phase -= floorf(arp_phase)
				var raw_arp: float = 1.0 if arp_phase < arp_duty else -1.0
				arp_lp += (raw_arp - arp_lp) * 0.24
				var arp_t: float = st / 0.45
				var arp_env: float = minf(1.0, st * 30.0) * pow(maxf(0.0, 1.0 - arp_t), 1.90)
				mix += arp_lp * arp_env * arp_gain
			else:
				arp_lp *= 0.86

			# Channel 3: Warm rounded NES Triangle Bass (cleanly gated)
			if bass_inc > 0.0 and st < 0.65:
				bass_phase += bass_inc
				if bass_phase >= 1.0:
					bass_phase -= floorf(bass_phase)
				var tri: float = 1.0 - 4.0 * absf(bass_phase - 0.5)
				var bass_t: float = st / 0.65
				var bass_att: float = minf(1.0, st * 28.0)
				var bass_rel: float = pow(maxf(0.0, 1.0 - bass_t), 1.15)
				mix += tri * bass_att * bass_rel * bass_gain

			# Channel 4: Gentle Soft-Noise Percussion
			if drum_type == 1:
				# Muted triangle kick thump
				var kick_freq: float = lerpf(130.0, 44.0, minf(1.0, st * 3.8))
				kick_phase += kick_freq * inv_mix_rate
				if kick_phase >= 1.0:
					kick_phase -= floorf(kick_phase)
				var kick_tri: float = 1.0 - 4.0 * absf(kick_phase - 0.5)
				var kick_env: float = maxf(0.0, 1.0 - st * 3.4)
				mix += kick_tri * kick_env * kick_env * drum_gain * 1.45
			elif drum_type == 2:
				# Soft filtered retro snare
				var raw_n: float = rng.randf_range(-1.0, 1.0)
				noise_lp += (raw_n - noise_lp) * 0.35
				var snare_env: float = maxf(0.0, 1.0 - st * 4.2)
				mix += noise_lp * snare_env * snare_env * drum_gain * 1.15
			elif drum_type == 3:
				# Very light closed hi-hat tick
				var raw_h: float = rng.randf_range(-1.0, 1.0)
				noise_lp += (raw_h - noise_lp) * 0.55
				var hat_env: float = maxf(0.0, 1.0 - st * 7.5)
				mix += (raw_h - noise_lp * 0.45) * hat_env * hat_env * drum_gain * 0.60

			# Gentle master smoothing to keep the 8-bit texture warm and non-fatiguing
			master_lp += (mix - master_lp) * 0.62
			samples[base_offset + local_i] = master_lp

	# Seamless loop edge micro-fade (~3ms at start and end) to prevent any boundary click
	var fade_samples: int = mini(66, total_samples / 8)
	for f: int in range(fade_samples):
		var gain: float = float(f) / float(maxi(1, fade_samples))
		samples[f] *= gain
		samples[total_samples - 1 - f] *= gain

	return _build_looping_wav(samples)


func _build_looping_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.mix_rate = MIX_RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0

	var count: int = samples.size()
	wav.loop_end = count

	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(count * 2)
	for i: int in range(count):
		var val: float = samples[i]
		if is_nan(val) or is_inf(val):
			val = 0.0
		var clamped: float = clampf(val, -0.92, 0.92)
		var pcm: int = int(roundf(clamped * 32767.0))
		bytes.encode_s16(i * 2, pcm)
	wav.data = bytes
	return wav
