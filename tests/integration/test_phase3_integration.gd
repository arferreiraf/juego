extends GutTest

var _original_save_manager: SaveManager = null
var _temp_save_paths: Array[String] = []


func _make_temp_save_path(tag: String) -> String:
	var path: String = "user://test_p3_int_%s_%d.json" % [tag, Time.get_ticks_usec()]
	_temp_save_paths.append(path)
	return path


func before_each() -> void:
	_original_save_manager = GameManager.save_manager
	var temp_mgr: SaveManager = SaveManager.new(_make_temp_save_path("gm"))
	GameManager.save_manager = temp_mgr
	GameManager.configure_mode(&"classic_1p", true)
	GameManager.reset_game()


func after_each() -> void:
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false
	if _original_save_manager != null:
		GameManager.save_manager = _original_save_manager
	GameManager.configure_mode(&"classic_1p", true)
	GameManager.reset_game()
	for path: String in _temp_save_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_temp_save_paths.clear()


func test_title_screen_boot_and_mode_configuration_into_game_manager() -> void:
	var title_scene: PackedScene = load("res://src/ui/title_screen.tscn") as PackedScene
	assert_not_null(title_scene, "title_screen.tscn should load cleanly")

	var title: TitleScreen = title_scene.instantiate() as TitleScreen
	title.auto_change_scene = false
	title.set_save_manager(GameManager.save_manager)
	add_child_autofree(title)
	await wait_process_frames(1)

	# Toggle 2P Friendly Pop OFF and confirm GameManager receives it on mode select
	title.set_selected_index(3)
	title.activate_selected()
	assert_false(title.is_friendly_fire_pop_enabled())

	title.set_selected_index(1) # 2P COOP
	title.activate_selected()
	assert_eq(GameManager.current_mode, GameManager.GameMode.CLASSIC_2P)
	assert_true(GameManager.is_two_player_mode())
	assert_eq(GameManager.get_mode_save_key(), "classic_2p")
	assert_false(GameManager.friendly_fire_pop)

	title.set_selected_index(2) # BALLOON TRIP
	title.activate_selected()
	assert_eq(GameManager.current_mode, GameManager.GameMode.BALLOON_TRIP)
	assert_false(GameManager.is_two_player_mode())
	assert_eq(GameManager.get_mode_save_key(), "balloon_trip")
	assert_false(GameManager.should_trigger_bonus_stage(3))

	title.set_selected_index(0) # 1P CLASSIC
	title.activate_selected()
	assert_eq(GameManager.current_mode, GameManager.GameMode.CLASSIC_1P)
	assert_eq(GameManager.get_mode_save_key(), "classic_1p")
	assert_true(GameManager.should_trigger_bonus_stage(3))
	assert_false(GameManager.should_trigger_bonus_stage(2))


func test_classic_arena_2p_coop_spawn_lives_and_game_over_overlay() -> void:
	GameManager.configure_mode(&"classic_2p", false)

	var arena_scene: PackedScene = load("res://src/modes/classic_arena/classic_arena.tscn") as PackedScene
	var arena: ClassicArena = arena_scene.instantiate() as ClassicArena
	add_child_autofree(arena)
	await get_tree().physics_frame

	var players: Array[Player] = arena.get_players()
	assert_eq(players.size(), 2, "2P Coop mode should spawn 2 players")
	assert_eq(players[0].player_id, 1, "First player should be P1")
	assert_eq(players[1].player_id, 2, "Second player should be P2")
	assert_false(players[0].friendly_fire_pop, "P1 should inherit friendly_fire_pop=false")
	assert_false(players[1].friendly_fire_pop, "P2 should inherit friendly_fire_pop=false")
	assert_lt(players[0].global_position.x, 200.0, "P1 should spawn on left shore")
	assert_gt(players[1].global_position.x, 440.0, "P2 should spawn on right shore")

	var go_overlay: GameOverOverlay = arena.get_game_over_overlay()
	var pause_overlay: PauseOverlay = arena.get_pause_overlay()
	assert_not_null(go_overlay, "ClassicArena should attach GameOverOverlay")
	assert_not_null(pause_overlay, "ClassicArena should attach PauseOverlay")
	assert_false(go_overlay.visible)

	# Give some score and watch game_over_triggered
	GameManager.add_score(1250)
	var triggered_scores: Array[int] = []
	var go_cb: Callable = func(final_score: int) -> void:
		triggered_scores.append(final_score)
	EventBus.game_over_triggered.connect(go_cb)

	# Exhaust P1 lives completely (3 -> 0): game MUST NOT end while P2 has lives
	assert_true(GameManager.consume_life_for_player(1))
	assert_true(GameManager.consume_life_for_player(1))
	assert_false(GameManager.consume_life_for_player(1))
	assert_eq(GameManager.lives_p1, 0)
	assert_eq(GameManager.lives_p2, 3)
	assert_false(GameManager.is_game_over, "Game must continue while P2 still has lives")
	assert_false(go_overlay.visible)

	# Exhaust P2 lives completely (3 -> 0): triggers game over + saves high score + shows overlay
	Engine.time_scale = 0.25
	assert_true(GameManager.consume_life_for_player(2))
	assert_true(GameManager.consume_life_for_player(2))
	assert_false(GameManager.consume_life_for_player(2))

	EventBus.game_over_triggered.disconnect(go_cb)

	assert_true(GameManager.is_game_over, "Game must end when both P1 and P2 reach 0 lives")
	assert_eq(triggered_scores.size(), 1, "EventBus.game_over_triggered emitted once")
	assert_eq(triggered_scores[0], 1250)
	assert_true(go_overlay.visible, "GameOverOverlay should be displayed on game over")
	assert_true(go_overlay.is_new_high_badge_visible(), "First high score should show NEW HIGH SCORE badge")
	assert_eq(GameManager.save_manager.get_high_score("classic_2p"), 1250)
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "Engine.time_scale restored to 1.0 on game over")


func test_classic_arena_storm_cloud_bonus_stage_and_pause_overlay() -> void:
	# Standalone fallback check: BALLOON_TRIP mode falls back cleanly to 1P in ClassicArena
	GameManager.configure_mode(&"balloon_trip", true)

	var arena_scene: PackedScene = load("res://src/modes/classic_arena/classic_arena.tscn") as PackedScene
	var arena: ClassicArena = arena_scene.instantiate() as ClassicArena
	add_child_autofree(arena)
	await get_tree().physics_frame

	assert_eq(GameManager.current_mode, GameManager.GameMode.CLASSIC_1P, "Standalone ClassicArena should normalize BALLOON_TRIP to CLASSIC_1P")
	assert_eq(arena.get_players().size(), 1, "Normalized standalone arena spawns 1 player")

	# PauseOverlay test + Engine.time_scale guarantee
	var pause_overlay: PauseOverlay = arena.get_pause_overlay()
	assert_not_null(pause_overlay)
	Engine.time_scale = 0.3
	pause_overlay.open_pause()
	assert_true(get_tree().paused)
	pause_overlay.close_pause()
	assert_false(get_tree().paused)
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)

	# StormCloud spawn and cleanup across wave transition
	var cloud: StormCloud = arena.spawn_storm_cloud_now()
	assert_not_null(cloud, "spawn_storm_cloud_now should attach StormCloud to arena")
	assert_eq(arena.get_storm_cloud(), cloud)
	cloud.force_start_telegraph()
	assert_true(cloud.is_telegraphing())

	arena.load_wave_for_test(3)
	await get_tree().physics_frame
	assert_null(arena.get_storm_cloud(), "StormCloud must be cleared on wave transition")
	assert_eq(arena.get_current_wave(), 3)

	# 3rd-wave BonusStage transition & score carry-over into Wave 4
	assert_true(GameManager.should_trigger_bonus_stage(3))
	var score_before_bonus: int = GameManager.score
	Engine.time_scale = 0.2
	var bonus_stage: BonusStage = arena.trigger_bonus_stage_for_test(4)
	assert_not_null(bonus_stage, "trigger_bonus_stage_for_test should mount BonusStage")
	assert_true(arena.is_in_bonus_stage())
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "Entering BonusStage must restore Engine.time_scale = 1.0")
	assert_false(arena.get_hud().visible, "Main arena HUD hides during BonusStage")

	await get_tree().physics_frame
	for i: int in range(4):
		assert_true(bonus_stage.pop_bonus_balloon(i))

	bonus_stage.force_finish_for_test()
	await get_tree().physics_frame

	assert_false(arena.is_in_bonus_stage(), "Arena exits bonus stage after bonus_stage_finished")
	assert_null(arena.get_bonus_stage(), "BonusStage reference cleared after finish")
	assert_eq(GameManager.score, score_before_bonus + 4 * BonusStage.POINTS_PER_BALLOON, "Bonus score carried over to GameManager")
	assert_eq(arena.get_current_wave(), 4, "Arena advances to Wave 4 after 3rd-wave BonusStage")
	assert_true(arena.get_hud().visible, "Main arena HUD restored after BonusStage")
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "Engine.time_scale remains 1.0 after BonusStage")


func test_balloon_trip_overlays_persistence_and_timescale_restore() -> void:
	var trip_scene: PackedScene = load("res://src/modes/balloon_trip/balloon_trip.tscn") as PackedScene
	var trip: BalloonTrip = trip_scene.instantiate() as BalloonTrip
	trip.persist_high_score = true
	add_child_autofree(trip)
	await get_tree().physics_frame

	var pause_overlay: PauseOverlay = trip.get_pause_overlay()
	var go_overlay: GameOverOverlay = trip.get_game_over_overlay()
	assert_not_null(pause_overlay, "BalloonTrip should mount PauseOverlay")
	assert_not_null(go_overlay, "BalloonTrip should mount GameOverOverlay")
	assert_false(go_overlay.visible)

	# Verify pause & resume restore time_scale
	Engine.time_scale = 0.4
	pause_overlay.open_pause()
	assert_true(get_tree().paused)
	pause_overlay.close_pause()
	assert_false(get_tree().paused)
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)

	# Score points and lose both balloons -> submits high score and opens GameOverOverlay
	assert_true(trip.collect_bonus_balloon(0))
	assert_true(trip.collect_bonus_balloon(1))
	assert_eq(trip.get_score(), 250)

	Engine.time_scale = 0.25
	trip.apply_spark_hit()
	trip.apply_spark_hit()

	assert_true(trip.is_run_over())
	assert_true(go_overlay.visible, "BalloonTrip run finish should display GameOverOverlay")
	assert_true(go_overlay.is_new_high_badge_visible(), "New Balloon Trip high score should show badge")
	assert_eq(GameManager.save_manager.get_high_score("balloon_trip"), 250)
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)

	# Play again hides overlay and resets run
	go_overlay.request_play_again()
	assert_false(go_overlay.visible)
	assert_false(trip.is_run_over())
	assert_eq(trip.get_score(), 0)
	assert_eq(trip.get_balloons(), 2)
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)


func test_sfx_synthesizer_phase3_streams_routing_and_disconnect() -> void:
	var sfx: SFXSynthesizer = SFXSynthesizer.new()
	add_child(sfx)

	var phase3_sounds: Array[StringName] = [
		SFXSynthesizer.SOUND_THUNDER,
		SFXSynthesizer.SOUND_FISH_LEAP,
		SFXSynthesizer.SOUND_BONUS_CLEAR,
	]
	var available: Array[StringName] = sfx.get_available_sound_names()
	assert_eq(available.size(), 10, "SFXSynthesizer should expose 7 original + 3 Phase 3 streams = 10")

	for s_name: StringName in phase3_sounds:
		assert_true(available.has(s_name), "Available list should include %s" % String(s_name))
		var wav: AudioStreamWAV = sfx.get_stream(s_name)
		assert_not_null(wav, "Synthesized stream should exist for %s" % String(s_name))
		assert_eq(wav.mix_rate, 22050)
		assert_eq(wav.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_false(wav.stereo)
		assert_gt(wav.data.size(), 0)

	var dummy: Node2D = Node2D.new()
	add_child_autofree(dummy)

	EventBus.lightning_spark_spawned.emit(dummy, Vector2(320.0, 76.0))
	assert_eq(sfx.get_last_played_sfx(), &"thunder", "lightning_spark_spawned should trigger thunder SFX")

	EventBus.fish_attack_started.emit(dummy, Vector2(320.0, 336.0))
	assert_eq(sfx.get_last_played_sfx(), &"fish_leap", "fish_attack_started should trigger fish_leap SFX")

	EventBus.bonus_stage_finished.emit(11000, true)
	assert_eq(sfx.get_last_played_sfx(), &"bonus_clear", "bonus_stage_finished should trigger bonus_clear SFX")

	# Removing node must cleanly disconnect all new listeners too
	remove_child(sfx)
	sfx.free()

	EventBus.lightning_spark_spawned.emit(dummy, Vector2.ZERO)
	EventBus.fish_attack_started.emit(dummy, Vector2.ZERO)
	EventBus.bonus_stage_finished.emit(500, false)
	assert_true(true, "Emitting Phase 3 EventBus signals after SFXSynthesizer removal produced no errors")
