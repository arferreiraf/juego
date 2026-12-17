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
