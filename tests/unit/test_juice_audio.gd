extends GutTest


func after_each() -> void:
	Engine.time_scale = 1.0


func test_all_seven_sfx_streams_synthesized_and_playable() -> void:
	var sfx: SFXSynthesizer = SFXSynthesizer.new()
	add_child_autofree(sfx)

	var expected_names: Array[StringName] = [
		&"flap",
		&"pop",
		&"bounce",
		&"inflate",
		&"splash",
		&"wave_clear",
		&"defeat",
	]

	assert_eq(sfx.get_player_pool_size(), 6, "SFXSynthesizer should maintain a pool of 6 AudioStreamPlayers")

	for sound_name: StringName in expected_names:
		var stream: AudioStreamWAV = sfx.get_stream(sound_name)
		assert_not_null(stream, "Stream should exist for %s" % String(sound_name))
		assert_eq(stream.mix_rate, 22050, "Stream mix_rate should be 22050 for %s" % String(sound_name))
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS, "Stream format should be 16-bit for %s" % String(sound_name))
		assert_false(stream.stereo, "Stream should be mono for %s" % String(sound_name))
		assert_gt(stream.data.size(), 0, "Stream PCM data should be non-empty for %s" % String(sound_name))
		assert_true(sfx.play_sfx(sound_name), "play_sfx should succeed for %s" % String(sound_name))
		assert_eq(sfx.get_last_played_sfx(), sound_name, "Last played SFX should match %s" % String(sound_name))

	assert_null(sfx.get_stream(&"nonexistent_sound"), "Unknown sound should return null")
	assert_false(sfx.play_sfx(&"nonexistent_sound"), "play_sfx should return false for unknown sound")


func test_sfx_event_bus_routing_and_clean_disconnect() -> void:
	var sfx: SFXSynthesizer = SFXSynthesizer.new()
	add_child(sfx)

	var dummy: Node2D = Node2D.new()
	add_child_autofree(dummy)

	EventBus.entity_flapped.emit(dummy, Vector2(100.0, 100.0))
	assert_eq(sfx.get_last_played_sfx(), &"flap")

	EventBus.balloon_popped.emit(dummy, dummy, 1)
	assert_eq(sfx.get_last_played_sfx(), &"pop")

	EventBus.body_bounced.emit(dummy, dummy, Vector2(120.0, 120.0))
	assert_eq(sfx.get_last_played_sfx(), &"bounce")

	EventBus.enemy_state_changed.emit(dummy, &"LANDED", &"INFLATE")
	assert_eq(sfx.get_last_played_sfx(), &"inflate")

	EventBus.hazard_triggered.emit(&"water_splash", dummy, Vector2(200.0, 336.0))
	assert_eq(sfx.get_last_played_sfx(), &"splash")

	EventBus.wave_cleared.emit(1)
	assert_eq(sfx.get_last_played_sfx(), &"wave_clear")

	EventBus.player_died.emit(dummy, "water")
	assert_eq(sfx.get_last_played_sfx(), &"defeat")

	# Removing from tree must cleanly disconnect all EventBus listeners
	remove_child(sfx)
	sfx.free()

	# Emitting signals after removal should not error
	EventBus.entity_flapped.emit(dummy, Vector2.ZERO)
	EventBus.balloon_popped.emit(dummy, dummy, 0)
	EventBus.body_bounced.emit(dummy, dummy, Vector2.ZERO)
	EventBus.enemy_state_changed.emit(dummy, &"LANDED", &"INFLATE")
	EventBus.hazard_triggered.emit(&"giant_fish", dummy, Vector2(320.0, 336.0))
	EventBus.wave_cleared.emit(2)
	EventBus.player_died.emit(dummy, "water")
	EventBus.game_over.emit(1000)
	assert_true(true, "Emitting all EventBus signals after SFXSynthesizer removal produced no errors")


func test_vfx_balloon_pop_spawns_particles_shake_and_restores_hitstop() -> void:
	var shake_target: Node2D = Node2D.new()
	add_child_autofree(shake_target)

	var vfx: VFXManager = VFXManager.new()
	add_child_autofree(vfx)
	vfx.set_shake_target(shake_target)

	var victim: Node2D = Node2D.new()
	victim.global_position = Vector2(240.0, 150.0)
	add_child_autofree(victim)

	assert_eq(vfx.get_active_particle_count(), 0)
	assert_false(vfx.is_shaking())
	assert_false(vfx.is_hitstop_active())

	EventBus.balloon_popped.emit(victim, null, 1)

	assert_gt(vfx.get_active_particle_count(), 0, "balloon_popped should spawn fragment particles")
	assert_true(vfx.is_shaking(), "balloon_popped should trigger screen shake")
	assert_true(vfx.is_hitstop_active(), "balloon_popped should activate mini hitstop")
	assert_lt(Engine.time_scale, 1.0, "Engine.time_scale should drop during hitstop")

	# Wait longer than the 35ms wall-clock hitstop duration and tick process
	OS.delay_msec(45)
	vfx._process(0.016)

	assert_false(vfx.is_hitstop_active(), "Hitstop should expire via wall-clock time")
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "Engine.time_scale must restore cleanly to 1.0")

	# Advance past shake duration and confirm target resets to Vector2.ZERO
	for _i: int in range(10):
		vfx._process(0.05)

	assert_false(vfx.is_shaking(), "Shake should finish after its duration")
	assert_eq(shake_target.position, Vector2.ZERO, "Shake target position must reset to Vector2.ZERO")


func test_vfx_enemy_defeated_hazard_and_bounce_reactions() -> void:
	var vfx: VFXManager = VFXManager.new()
	add_child_autofree(vfx)

	var enemy_stub: Node2D = Node2D.new()
	enemy_stub.global_position = Vector2(300.0, 190.0)
	add_child_autofree(enemy_stub)

	EventBus.enemy_defeated.emit(enemy_stub, null, 500)
	assert_gt(vfx.get_active_bubble_count(), 0, "enemy_defeated should spawn rising bubbles")
	assert_gt(vfx.get_active_particle_count(), 0, "enemy_defeated should spawn sparkles")
	assert_true(vfx.is_shaking(), "enemy_defeated should trigger mild shake")

	var particles_before_splash: int = vfx.get_active_particle_count()
	EventBus.hazard_triggered.emit(&"water_splash", enemy_stub, Vector2(320.0, 336.0))
	assert_gt(vfx.get_active_particle_count(), particles_before_splash, "water_splash should spawn splash droplets")

	var particles_before_bounce: int = vfx.get_active_particle_count()
	EventBus.body_bounced.emit(enemy_stub, enemy_stub, Vector2(180.0, 140.0))
	assert_gt(vfx.get_active_particle_count(), particles_before_bounce, "body_bounced should spawn comic star/sparks")

	# Advance time to verify particles and bubbles update and expire cleanly
	for _i: int in range(60):
		vfx._process(0.05)

	assert_eq(vfx.get_active_particle_count(), 0, "Particles should expire cleanly over time")
	assert_eq(vfx.get_active_bubble_count(), 0, "Bubbles should expire cleanly over time")
	assert_false(vfx.is_processing(), "VFXManager should stop _process() when idle")

	# Repeated bursts must stay capped at VFXManager.MAX_PARTICLES (<= 40)
	assert_lte(VFXManager.MAX_PARTICLES, 40, "MAX_PARTICLES must be capped <= 40 for WebGL")
	for _burst: int in range(8):
		EventBus.balloon_popped.emit(enemy_stub, null, 1)
	assert_lte(vfx.get_active_particle_count(), VFXManager.MAX_PARTICLES, "Active particles must stay <= MAX_PARTICLES")
	OS.delay_msec(45)
	vfx._process(0.016)
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)


func test_vfx_exit_tree_restores_time_scale_shake_and_disconnects() -> void:
	var shake_target: Node2D = Node2D.new()
	add_child_autofree(shake_target)

	var vfx: VFXManager = VFXManager.new()
	add_child(vfx)
	vfx.set_shake_target(shake_target)

	var victim: Node2D = Node2D.new()
	victim.global_position = Vector2(160.0, 120.0)
	add_child_autofree(victim)

	EventBus.balloon_popped.emit(victim, null, 0)
	vfx._process(0.001)
	assert_true(vfx.is_hitstop_active(), "Hitstop should be active right after pop")
	assert_lt(Engine.time_scale, 1.0, "Engine.time_scale should be reduced before _exit_tree")

	# Removing VFXManager mid-hitstop and mid-shake must restore everything cleanly
	remove_child(vfx)
	vfx.free()

	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "_exit_tree must restore Engine.time_scale to 1.0")
	assert_eq(shake_target.position, Vector2.ZERO, "_exit_tree must reset shake target position to Vector2.ZERO")

	# Emitting events after removal must not error or mutate Engine.time_scale
	EventBus.balloon_popped.emit(victim, null, 0)
	EventBus.enemy_defeated.emit(victim, null, 500)
	EventBus.hazard_triggered.emit(&"water_splash", victim, Vector2(320.0, 336.0))
	EventBus.body_bounced.emit(victim, victim, Vector2(200.0, 200.0))
	EventBus.player_died.emit(victim, "water")
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "Disconnected VFXManager must not re-trigger hitstop")


func test_vfx_properties_player_died_and_giant_fish_sfx() -> void:
	var vfx: VFXManager = VFXManager.new()
	add_child_autofree(vfx)
	var sfx: SFXSynthesizer = SFXSynthesizer.new()
	add_child_autofree(sfx)

	assert_eq(vfx.process_mode, Node.PROCESS_MODE_ALWAYS, "VFXManager must run with PROCESS_MODE_ALWAYS")
	assert_eq(vfx.z_index, 50, "VFXManager z_index must be 50")

	var player_stub: Node2D = Node2D.new()
	player_stub.global_position = Vector2(200.0, 220.0)
	add_child_autofree(player_stub)

	EventBus.player_died.emit(player_stub, "water")
	assert_gt(vfx.get_active_particle_count(), 0, "player_died should spawn impact burst particles")
	assert_true(vfx.is_shaking(), "player_died should trigger medium shake")
	assert_eq(sfx.get_last_played_sfx(), &"defeat", "player_died should play defeat SFX")

	EventBus.hazard_triggered.emit(&"giant_fish", player_stub, Vector2(320.0, 340.0))
	assert_gt(vfx.get_active_bubble_count(), 0, "giant_fish should spawn splash foam bubbles")
	assert_eq(sfx.get_last_played_sfx(), &"splash", "giant_fish should play splash SFX")

	# INFLATE -> INFLATE must not re-trigger inflate SFX
	EventBus.enemy_state_changed.emit(player_stub, &"INFLATE", &"INFLATE")
	assert_eq(sfx.get_last_played_sfx(), &"splash", "Same-state INFLATE->INFLATE should not play inflate SFX")

	EventBus.game_over.emit(2500)
	assert_eq(sfx.get_last_played_sfx(), &"defeat", "game_over should play defeat SFX")


func test_bgm_sequencer_synthesizes_all_four_looping_tracks() -> void:
	var bgm: BgmSequencer = BgmSequencer.new()
	add_child_autofree(bgm)

	assert_eq(bgm.process_mode, Node.PROCESS_MODE_ALWAYS, "BgmSequencer must run with PROCESS_MODE_ALWAYS")
	assert_true(bgm.is_in_group("bgm_sequencer"), "BgmSequencer must register in bgm_sequencer group")
	assert_lte(BgmSequencer.BASE_VOLUME_DB, -15.0, "BGM base volume should be balanced (<= -15 dB)")
	assert_gte(BgmSequencer.BASE_VOLUME_DB, -17.0, "BGM base volume should be balanced (>= -17 dB)")
	assert_eq(BgmSequencer.MIX_RATE, 22050, "BGM mix rate should be 22050 Hz")

	var themes: Array[StringName] = bgm.get_available_themes()
	assert_eq(themes.size(), 4, "BgmSequencer must expose all 4 chiptune themes")
	assert_true(themes.has(BgmSequencer.THEME_TITLE))
	assert_true(themes.has(BgmSequencer.THEME_CLASSIC))
	assert_true(themes.has(BgmSequencer.THEME_BALLOON_TRIP))
	assert_true(themes.has(BgmSequencer.THEME_BONUS_STAGE))

	for theme: StringName in themes:
		var stream: AudioStreamWAV = bgm.get_track_stream(theme)
		assert_not_null(stream, "Track stream should exist for %s" % String(theme))
		assert_eq(stream.mix_rate, BgmSequencer.MIX_RATE)
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_false(stream.stereo, "BGM stream should be mono for %s" % String(theme))
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "BGM stream should loop forward for %s" % String(theme))
		assert_eq(stream.loop_begin, 0)
		assert_gt(stream.data.size(), 0, "BGM PCM data should be non-empty for %s" % String(theme))
		assert_eq(stream.loop_end, stream.data.size() / 2, "loop_end should match sample count for %s" % String(theme))
		assert_gt(stream.get_length(), 1.0, "BGM duration should be > 1.0s for %s" % String(theme))

		# Verify audio actually contains non-zero waveform energy AND a quiet rest tail before loop restart
		var peak: int = 0
		var total_samples: int = stream.data.size() / 2
		var sample_step: int = maxi(1, total_samples / 512)
		for idx: int in range(0, total_samples, sample_step):
			var s_val: int = absi(stream.data.decode_s16(idx * 2))
			if s_val > peak:
				peak = s_val
		assert_gt(peak, 500, "Track %s should contain audible synthesized waveform" % String(theme))

		var tail_start: int = int(float(total_samples) * 0.95)
		var tail_peak: int = 0
		for t_idx: int in range(tail_start, total_samples, maxi(1, (total_samples - tail_start) / 64)):
			var t_val: int = absi(stream.data.decode_s16(t_idx * 2))
			if t_val > tail_peak:
				tail_peak = t_val
		assert_lt(tail_peak, 250, "Track %s should end with a quiet breathing rest before loop restart" % String(theme))

	assert_eq(BgmSequencer.get_cached_theme_count(), 4, "All 4 BGM tracks should be cached in static PCM cache")
	assert_null(bgm.get_track_stream(&"unknown_theme"))
	assert_false(bgm.play_theme(&"unknown_theme"))

	# Verify BALLOON_TRIP is faster, distinct, and more frantic/energetic than CLASSIC
	var trip_bpm: float = BgmSequencer.get_theme_bpm(BgmSequencer.THEME_BALLOON_TRIP)
	var classic_bpm: float = BgmSequencer.get_theme_bpm(BgmSequencer.THEME_CLASSIC)
	assert_gte(trip_bpm, 158.0, "BALLOON_TRIP BPM must be >= 158")
	assert_lte(trip_bpm, 168.0, "BALLOON_TRIP BPM must be <= 168")
	assert_gt(trip_bpm, classic_bpm, "BALLOON_TRIP must have faster tempo than CLASSIC")

	var trip_stream: AudioStreamWAV = bgm.get_track_stream(BgmSequencer.THEME_BALLOON_TRIP)
	var classic_stream: AudioStreamWAV = bgm.get_track_stream(BgmSequencer.THEME_CLASSIC)
	assert_lt(trip_stream.get_length(), classic_stream.get_length(), "BALLOON_TRIP 64-step loop must be shorter/faster than CLASSIC")
	assert_ne(trip_stream.data, classic_stream.data, "BALLOON_TRIP composition must differ from CLASSIC")
	assert_almost_eq(BgmSequencer.BASE_VOLUME_DB, -16.0, 0.01)

	var trip_energy: float = _mean_abs_pcm_energy(trip_stream.data)
	var classic_energy: float = _mean_abs_pcm_energy(classic_stream.data)
	assert_gt(trip_energy, classic_energy, "Frantic BALLOON_TRIP track should have higher rhythmic energy than CLASSIC")


func _mean_abs_pcm_energy(pcm_bytes: PackedByteArray) -> float:
	var total_samples: int = pcm_bytes.size() / 2
	if total_samples <= 0:
		return 0.0
	var acc: float = 0.0
	var count: int = 0
	var step: int = maxi(1, total_samples / 1024)
	for i: int in range(0, total_samples, step):
		acc += float(absi(pcm_bytes.decode_s16(i * 2)))
		count += 1
	return acc / float(maxi(1, count))


func test_bgm_sequencer_theme_switching_tension_ducking_and_mute() -> void:
	var bgm: BgmSequencer = BgmSequencer.new()
	add_child_autofree(bgm)
	bgm.set_music_enabled(true)

	assert_true(bgm.play_theme(BgmSequencer.THEME_TITLE))
	assert_eq(bgm.get_current_theme(), BgmSequencer.THEME_TITLE)
	assert_false(bgm.is_tension_mode())
	assert_almost_eq(bgm.get_effective_volume_db(), BgmSequencer.BASE_VOLUME_DB, 0.01)

	# Tension mode toggles and clears on theme change
	bgm.set_tension_mode(true)
	assert_true(bgm.is_tension_mode())
	assert_true(bgm.play_theme(BgmSequencer.THEME_CLASSIC))
	assert_eq(bgm.get_current_theme(), BgmSequencer.THEME_CLASSIC)
	assert_false(bgm.is_tension_mode(), "Switching themes should clear tension mode")

	# Ducking lowers volume and recovers cleanly over time
	bgm.duck(0.6, -6.0)
	assert_true(bgm.is_ducking())
	assert_almost_eq(bgm.get_effective_volume_db(), BgmSequencer.BASE_VOLUME_DB - 6.0, 0.05)

	for _i: int in range(8):
		bgm._process(0.1)

	assert_false(bgm.is_ducking(), "Ducking should finish cleanly after duration")
	assert_almost_eq(bgm.get_effective_volume_db(), BgmSequencer.BASE_VOLUME_DB, 0.05)

	# Mute toggle and gesture notification
	bgm.set_music_enabled(false)
	assert_false(bgm.is_music_enabled())
	assert_lt(bgm.get_effective_volume_db(), -50.0)
	bgm.set_music_enabled(true)
	assert_true(bgm.is_music_enabled())
	assert_almost_eq(bgm.get_effective_volume_db(), BgmSequencer.BASE_VOLUME_DB, 0.05)
	bgm.notify_user_gesture()

	bgm.stop_music()
	assert_eq(bgm.get_current_theme(), &"")


func test_bgm_sequencer_event_bus_auto_duck_tension_and_clean_disconnect() -> void:
	var bgm: BgmSequencer = BgmSequencer.new()
	add_child(bgm)
	bgm.set_music_enabled(true)
	bgm.play_theme(BgmSequencer.THEME_CLASSIC)

	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene
	var player: Player = player_scene.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)

	var dummy: Node2D = Node2D.new()
	add_child_autofree(dummy)

	# Player dropping to 1 balloon activates tension mode
	EventBus.balloon_popped.emit(player, dummy, 1)
	assert_true(bgm.is_tension_mode(), "Player dropping to 1 balloon should activate BGM tension mode")

	# wave_cleared clears tension and auto-ducks
	EventBus.wave_cleared.emit(1)
	assert_false(bgm.is_tension_mode(), "wave_cleared should clear BGM tension mode")
	assert_true(bgm.is_ducking(), "wave_cleared should auto-duck BGM")

	for _i: int in range(10):
		bgm._process(0.1)
	assert_false(bgm.is_ducking())

	# lightning_spark_spawned activates tension and ducks
	EventBus.lightning_spark_spawned.emit(dummy, Vector2(320.0, 80.0))
	assert_true(bgm.is_tension_mode(), "lightning_spark_spawned should activate tension mode")
	assert_true(bgm.is_ducking(), "lightning_spark_spawned should auto-duck BGM")

	for _j: int in range(8):
		bgm._process(0.1)
	assert_false(bgm.is_ducking())

	# fish_attack_started ducks
	EventBus.fish_attack_started.emit(player, Vector2(320.0, 336.0))
	assert_true(bgm.is_ducking(), "fish_attack_started should auto-duck BGM")
	for _k: int in range(8):
		bgm._process(0.1)

	# bonus_stage_finished clears tension and ducks
	EventBus.bonus_stage_finished.emit(5000, true)
	assert_false(bgm.is_tension_mode())
	assert_true(bgm.is_ducking())

	# Clean disconnect on removal
	remove_child(bgm)
	bgm.free()

	EventBus.balloon_popped.emit(player, dummy, 1)
	EventBus.wave_cleared.emit(2)
	EventBus.player_died.emit(player, "water")
	EventBus.game_over.emit(1000)
	EventBus.fish_attack_started.emit(player, Vector2.ZERO)
	EventBus.lightning_spark_spawned.emit(dummy, Vector2.ZERO)
	EventBus.bonus_stage_finished.emit(1000, false)
	assert_true(true, "Emitting EventBus signals after BgmSequencer removal produced no errors")


func test_sfx_dramatic_accents_combo_pitch_escalation_and_mute_toggle() -> void:
	var sfx: SFXSynthesizer = SFXSynthesizer.new()
	add_child_autofree(sfx)
	sfx.set_sfx_enabled(true)

	assert_true(sfx.is_in_group("sfx_synthesizer"), "SFXSynthesizer must register in sfx_synthesizer group")
	assert_eq(sfx.get_available_sound_names().size(), 10, "Original 10 sound names preserved in get_available_sound_names()")
	assert_eq(sfx.get_all_sound_names().size(), 14, "All 14 sound names exposed via get_all_sound_names()")

	var new_accents: Array[StringName] = [
		SFXSynthesizer.SOUND_WAVE_START,
		SFXSynthesizer.SOUND_LAST_BALLOON,
		SFXSynthesizer.SOUND_FISH_TELEGRAPH,
		SFXSynthesizer.SOUND_GAME_OVER,
	]
	for accent: StringName in new_accents:
		var stream: AudioStreamWAV = sfx.get_stream(accent)
		assert_not_null(stream, "Dramatic accent stream should exist for %s" % String(accent))
		assert_eq(stream.mix_rate, SFXSynthesizer.MIX_RATE)
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_false(stream.stereo)
		assert_gt(stream.data.size(), 0)
		assert_true(sfx.play_sfx(accent))
		assert_eq(sfx.get_last_played_sfx(), accent)

	# Combo pitch escalation on SOUND_POP
	sfx.reset_pop_combo()
	assert_true(sfx.play_sfx(SFXSynthesizer.SOUND_POP))
	assert_eq(sfx.get_pop_combo_count(), 1)
	assert_almost_eq(sfx.get_last_pitch_scale(), 1.0, 0.001)

	var prev_pitch: float = sfx.get_last_pitch_scale()
	for step: int in range(2, 9):
		assert_true(sfx.play_sfx(SFXSynthesizer.SOUND_POP))
		assert_eq(sfx.get_pop_combo_count(), step)
		assert_gt(sfx.get_last_pitch_scale(), prev_pitch, "Rapid pop %d should escalate pitch_scale" % step)
		prev_pitch = sfx.get_last_pitch_scale()

	# Capped at +7 semitones
	var max_pitch: float = pow(2.0, 7.0 / 12.0)
	assert_almost_eq(sfx.get_last_pitch_scale(), max_pitch, 0.002)
	assert_true(sfx.play_sfx(SFXSynthesizer.SOUND_POP))
	assert_almost_eq(sfx.get_last_pitch_scale(), max_pitch, 0.002, "Combo pitch should clamp at +7 semitones")

	# Reset after idle gap
	sfx.pop_combo_window_msec = 30
	OS.delay_msec(45)
	assert_eq(sfx.get_pop_combo_count(), 0, "Combo count should expire after idle gap")
	assert_true(sfx.play_sfx(SFXSynthesizer.SOUND_POP))
	assert_eq(sfx.get_pop_combo_count(), 1)
	assert_almost_eq(sfx.get_last_pitch_scale(), 1.0, 0.001, "Pitch scale should reset to 1.0 after idle gap")

	# Player dropping to 1 balloon plays last_balloon_warning; fish_telegraph & game_over_triggered route cleanly
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene
	var player: Player = player_scene.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)

	EventBus.balloon_popped.emit(player, null, 1)
	assert_eq(sfx.get_last_played_sfx(), SFXSynthesizer.SOUND_LAST_BALLOON)

	EventBus.hazard_triggered.emit(&"fish_telegraph", player, Vector2(320.0, 336.0))
	assert_eq(sfx.get_last_played_sfx(), SFXSynthesizer.SOUND_FISH_TELEGRAPH)

	EventBus.game_over_triggered.emit(4200)
	assert_eq(sfx.get_last_played_sfx(), SFXSynthesizer.SOUND_GAME_OVER)

	# Mute toggle suppresses playback cleanly
	sfx.set_sfx_enabled(false)
	assert_false(sfx.is_sfx_enabled())
	assert_false(sfx.play_sfx(SFXSynthesizer.SOUND_FLAP), "Muted SFXSynthesizer must return false on play_sfx")
	sfx.set_sfx_enabled(true)
	assert_true(sfx.is_sfx_enabled())
	assert_true(sfx.play_sfx(SFXSynthesizer.SOUND_FLAP))
