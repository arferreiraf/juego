extends GutTest

var _temp_save_paths: Array[String] = []


func _make_temp_save_path(tag: String) -> String:
	var path: String = "user://test_scores_%s_%d.json" % [tag, Time.get_ticks_usec()]
	_temp_save_paths.append(path)
	return path


func after_each() -> void:
	PauseOverlay.set_fps_visible(false)
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false
	for path: String in _temp_save_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_temp_save_paths.clear()


func test_save_manager_high_scores_and_friendly_fire_persistence() -> void:
	var temp_path: String = _make_temp_save_path("persistence")
	var mgr: SaveManager = SaveManager.new(temp_path)

	# Defaults before any file exists
	assert_eq(mgr.get_high_score("classic_1p"), 0)
	assert_eq(mgr.get_high_score("classic_2p"), 0)
	assert_eq(mgr.get_high_score("balloon_trip"), 0)
	assert_true(mgr.get_friendly_fire_pop(), "friendly_fire_pop should default to true")

	# Submit scores across modes
	assert_true(mgr.submit_score("classic_1p", 4500), "Higher score should be accepted as new high")
	assert_false(mgr.submit_score("classic_1p", 3200), "Lower score must not overwrite high score")
	assert_false(mgr.submit_score("classic_1p", 4500), "Equal score should return false")
	assert_true(mgr.submit_score("classic_2p", 8900))
	assert_true(mgr.submit_score("balloon_trip", 12350))

	# Toggle friendly fire pop and verify immediate persistence
	mgr.set_friendly_fire_pop(false)
	assert_false(mgr.get_friendly_fire_pop())
	assert_true(FileAccess.file_exists(temp_path), "Temp JSON save file must exist on disk")

	# Fresh SaveManager instance reading same file
	var reloaded: SaveManager = SaveManager.new(temp_path)
	assert_eq(reloaded.get_high_score("classic_1p"), 4500)
	assert_eq(reloaded.get_high_score("classic_2p"), 8900)
	assert_eq(reloaded.get_high_score("balloon_trip"), 12350)
	assert_false(reloaded.get_friendly_fire_pop(), "friendly_fire_pop=false must persist across reload")

	reloaded.set_friendly_fire_pop(true)
	var reloaded_again: SaveManager = SaveManager.new(temp_path)
	assert_true(reloaded_again.get_friendly_fire_pop(), "friendly_fire_pop=true must persist across reload")


func test_save_manager_handles_corrupt_json_gracefully() -> void:
	var temp_path: String = _make_temp_save_path("corrupt")
	var f: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	assert_not_null(f)
	f.store_string("{invalid json!!!")
	f.close()

	var mgr: SaveManager = SaveManager.new(temp_path)
	assert_eq(mgr.get_high_score("classic_1p"), 0)
	assert_true(mgr.get_friendly_fire_pop())
	assert_true(mgr.save_data())


func test_player_p1_p2_input_prefix_id_sync_and_visual_palettes() -> void:
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene

	var p1: Player = player_scene.instantiate() as Player
	p1.player_id = 1
	add_child_autofree(p1)
	p1.set_physics_process(false)

	var p2: Player = player_scene.instantiate() as Player
	p2.player_id = 2
	add_child_autofree(p2)
	p2.set_physics_process(false)

	assert_eq(p1.player_index, 1)
	assert_eq(p1.player_id, 1)
	assert_eq(p1.get_input_prefix(), "p1_")

	assert_eq(p2.player_index, 2)
	assert_eq(p2.player_id, 2)
	assert_eq(p2.get_input_prefix(), "p2_")

	# Syncing player_index <-> player_id dynamically
	p1.player_index = 2
	assert_eq(p1.player_id, 2)
	assert_eq(p1.get_input_prefix(), "p2_")
	p1.player_id = 1
	assert_eq(p1.player_index, 1)
	assert_eq(p1.get_input_prefix(), "p1_")

	var vis1: PlayerVisual = p1.get_node("Visual") as PlayerVisual
	var vis2: PlayerVisual = p2.get_node("Visual") as PlayerVisual
	var mir2: PlayerVisual = p2.get_node("MirrorVisual") as PlayerVisual

	assert_eq(vis1.get_badge_text(), "P1")
	assert_eq(vis2.get_badge_text(), "P2")
	assert_eq(vis1.get_balloon_color(), Color("#FA4757"))
	assert_eq(vis1.get_scarf_color(), Color("#FFD93D"))
	assert_eq(vis2.get_balloon_color(), Color("#26B8FF"))
	assert_eq(vis2.get_scarf_color(), Color("#7CFF5B"))
	assert_ne(vis1.get_suit_color(), vis2.get_suit_color())
	assert_ne(vis1.get_helmet_color(), vis2.get_helmet_color())

	# Mirror visual sync_from preserves P2 identity & state
	vis2.balloon_count = 1
	vis2.facing_dir = -1.0
	vis2.velocity = Vector2(-45.0, 20.0)
	mir2.sync_from(vis2)
	assert_eq(mir2.player_index, 2)
	assert_eq(mir2.get_badge_text(), "P2")
	assert_eq(mir2.get_balloon_color(), vis2.get_balloon_color())
	assert_eq(mir2.balloon_count, 1)

	# Exercise _draw cleanly for both P1 and P2
	vis1.queue_redraw()
	vis2.queue_redraw()
	await wait_process_frames(1)


func test_friendly_fire_pop_enabled_pops_teammate_balloon_via_physics() -> void:
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene

	var p1: Player = player_scene.instantiate() as Player
	p1.player_id = 1
	p1.set_friendly_fire_pop(true)
	add_child_autofree(p1)
	p1.set_physics_process(false)
	p1.reset_for_spawn(Vector2(200.0, 100.0), false)

	var p2: Player = player_scene.instantiate() as Player
	p2.player_id = 2
	p2.set_friendly_fire_pop(true)
	add_child_autofree(p2)
	p2.set_physics_process(false)
	p2.reset_for_spawn(Vector2(200.0, 220.0), false)

	await wait_physics_frames(4)

	var p1_feet: FeetHitbox = p1.get_node("FeetHitbox") as FeetHitbox
	assert_eq(p1_feet.collision_mask, 36, "Friendly fire ON must set FeetHitbox mask to 36 (32 | 4)")
	assert_true(p1.can_pop_target(p2))
	assert_true(p2.can_be_popped_by(p1))

	var pop_events: Array[int] = []
	var pop_cb: Callable = func(victim: Node, attacker: Node, rem: int) -> void:
		if victim == p2 and attacker == p1:
			pop_events.append(rem)
	EventBus.balloon_popped.connect(pop_cb)

	# Align P1 FeetHitbox (y+10) with P2 BalloonHurtbox (y-18) -> 220 - 18 - 10 = 192
	p1.global_position = Vector2(200.0, 192.0)
	await wait_physics_frames(4)

	EventBus.balloon_popped.disconnect(pop_cb)

	assert_eq(pop_events.size(), 1, "P1 stomping P2 with friendly_fire_pop=true must pop exactly 1 balloon")
	assert_eq(p2.balloon_count, 1, "P2 should drop from 2 to 1 balloon")


func test_friendly_fire_pop_disabled_blocks_teammate_pop_via_physics() -> void:
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene

	var p1: Player = player_scene.instantiate() as Player
	p1.player_id = 1
	p1.set_friendly_fire_pop(false)
	add_child_autofree(p1)
	p1.set_physics_process(false)
	p1.reset_for_spawn(Vector2(260.0, 100.0), false)

	var p2: Player = player_scene.instantiate() as Player
	p2.player_id = 2
	p2.set_friendly_fire_pop(false)
	add_child_autofree(p2)
	p2.set_physics_process(false)
	p2.reset_for_spawn(Vector2(260.0, 220.0), false)

	await wait_physics_frames(4)

	var p1_feet: FeetHitbox = p1.get_node("FeetHitbox") as FeetHitbox
	assert_eq(p1_feet.collision_mask, 32, "Friendly fire OFF must set FeetHitbox mask to 32 (enemy_balloons only)")
	assert_false(p1.can_pop_target(p2))
	assert_false(p2.can_be_popped_by(p1))

	var pop_events: Array[int] = []
	var pop_cb: Callable = func(victim: Node, attacker: Node, rem: int) -> void:
		if victim == p2 and attacker == p1:
			pop_events.append(rem)
	EventBus.balloon_popped.connect(pop_cb)

	# Align P1 FeetHitbox directly over P2 BalloonHurtbox
	p1.global_position = Vector2(260.0, 192.0)
	await wait_physics_frames(4)

	EventBus.balloon_popped.disconnect(pop_cb)

	assert_eq(pop_events.size(), 0, "P1 must not pop P2 when friendly_fire_pop=false")
	assert_eq(p2.balloon_count, 2, "P2 must retain both balloons")


func test_pause_overlay_open_close_toggle_and_restores_time_scale() -> void:
	var pause_scene: PackedScene = load("res://src/ui/pause_overlay.tscn") as PackedScene
	var overlay: PauseOverlay = pause_scene.instantiate() as PauseOverlay
	add_child_autofree(overlay)

	assert_eq(overlay.layer, 20)
	assert_eq(overlay.process_mode, Node.PROCESS_MODE_ALWAYS)
	assert_false(overlay.visible)
	assert_false(overlay.is_paused())

	var resumed_count: Array[int] = [0]
	var restart_count: Array[int] = [0]
	var title_count: Array[int] = [0]
	overlay.resumed.connect(func() -> void: resumed_count[0] += 1)
	overlay.restart_requested.connect(func() -> void: restart_count[0] += 1)
	overlay.title_requested.connect(func() -> void: title_count[0] += 1)

	# Open pause freezes scene tree
	Engine.time_scale = 0.25
	overlay.open_pause()
	assert_true(overlay.visible)
	assert_true(overlay.is_paused())
	assert_true(get_tree().paused, "open_pause must pause SceneTree")

	# Close pause unpauses and restores Engine.time_scale = 1.0
	overlay.close_pause()
	assert_false(overlay.visible)
	assert_false(overlay.is_paused())
	assert_false(get_tree().paused, "close_pause must unpause SceneTree")
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "close_pause must restore Engine.time_scale")
	assert_eq(resumed_count[0], 1)

	# Toggle pause open -> restart
	overlay.toggle_pause()
	assert_true(overlay.is_paused())
	assert_true(get_tree().paused)
	Engine.time_scale = 0.4
	overlay.move_selection(1)
	assert_eq(overlay.get_selected_index(), 1)
	overlay.activate_selected()
	assert_false(overlay.is_paused())
	assert_false(get_tree().paused)
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)
	assert_eq(restart_count[0], 1)

	# Toggle pause open -> title menu
	overlay.toggle_pause()
	assert_true(get_tree().paused)
	Engine.time_scale = 0.5
	overlay.move_selection(2)
	assert_eq(overlay.get_selected_index(), 2)
	overlay.activate_selected()
	assert_false(get_tree().paused)
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)
	assert_eq(title_count[0], 1)


func test_title_screen_navigation_toggle_and_mode_signals() -> void:
	var temp_path: String = _make_temp_save_path("title")
	var mgr: SaveManager = SaveManager.new(temp_path)
	mgr.submit_score("classic_1p", 1200)
	mgr.submit_score("classic_2p", 3400)
	mgr.submit_score("balloon_trip", 5600)

	var title_scene: PackedScene = load("res://src/ui/title_screen.tscn") as PackedScene
	var title: TitleScreen = title_scene.instantiate() as TitleScreen
	title.auto_change_scene = false
	title.set_save_manager(mgr)
	add_child_autofree(title)

	await wait_process_frames(1)

	assert_true(title.get_high_score_text("classic_1p").contains("001200"))
	assert_true(title.get_high_score_text("classic_2p").contains("003400"))
	assert_true(title.get_high_score_text("balloon_trip").contains("005600"))
	assert_true(title.is_friendly_fire_pop_enabled())
	assert_true(title.get_friendly_fire_button_text().contains("ON"))

	var selected_modes: Array[Array] = []
	title.mode_selected.connect(func(mode_key: StringName, ff_enabled: bool) -> void:
		selected_modes.append([mode_key, ff_enabled])
	)

	# Toggle item 3 (2P FRIENDLY POP) -> saves OFF to SaveManager
	title.set_selected_index(3)
	title.activate_selected()
	assert_false(title.is_friendly_fire_pop_enabled())
	assert_true(title.get_friendly_fire_button_text().contains("OFF"))
	var check_mgr: SaveManager = SaveManager.new(temp_path)
	assert_false(check_mgr.get_friendly_fire_pop(), "TitleScreen toggle must persist friendly_fire_pop")

	# Select 1P CLASSIC, 2P COOP, BALLOON TRIP
	Engine.time_scale = 0.5
	title.set_selected_index(0)
	title.activate_selected()
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)

	title.set_selected_index(1)
	title.activate_selected()

	title.set_selected_index(2)
	title.activate_selected()

	assert_eq(selected_modes.size(), 3)
	assert_eq(selected_modes[0][0], &"classic_1p")
	assert_eq(selected_modes[0][1], false)
	assert_eq(selected_modes[1][0], &"classic_2p")
	assert_eq(selected_modes[1][1], false)
	assert_eq(selected_modes[2][0], &"balloon_trip")
	assert_eq(selected_modes[2][1], false)


func test_game_over_overlay_display_and_actions() -> void:
	var go_scene: PackedScene = load("res://src/ui/game_over_overlay.tscn") as PackedScene
	var overlay: GameOverOverlay = go_scene.instantiate() as GameOverOverlay
	add_child_autofree(overlay)

	assert_eq(overlay.layer, 21)
	assert_eq(overlay.process_mode, Node.PROCESS_MODE_ALWAYS)
	assert_false(overlay.visible)
	assert_false(overlay.is_new_high_badge_visible())

	var play_again_count: Array[int] = [0]
	var title_count: Array[int] = [0]
	overlay.play_again_requested.connect(func() -> void: play_again_count[0] += 1)
	overlay.title_requested.connect(func() -> void: title_count[0] += 1)

	# Show with new high score
	overlay.show_game_over(7850, 7850, true)
	assert_true(overlay.visible)
	assert_true(overlay.is_new_high_badge_visible(), "NEW HIGH SCORE badge must be visible when is_new_high=true")
	assert_true(overlay.get_final_score_text().contains("007850"))
	assert_true(overlay.get_high_score_text().contains("007850"))

	# Exercise flash animation frame
	await wait_process_frames(1)

	# Activate PLAY AGAIN (index 0)
	get_tree().paused = true
	Engine.time_scale = 0.2
	overlay.activate_selected()
	assert_false(overlay.visible)
	assert_false(get_tree().paused)
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)
	assert_eq(play_again_count[0], 1)

	# Show without new high score -> activate TITLE MENU (index 1)
	overlay.show_game_over(1500, 7850, false)
	assert_true(overlay.visible)
	assert_false(overlay.is_new_high_badge_visible(), "NEW HIGH SCORE badge must stay hidden when is_new_high=false")
	get_tree().paused = true
	Engine.time_scale = 0.3
	overlay.move_selection(1)
	assert_eq(overlay.get_selected_index(), 1)
	overlay.activate_selected()
	assert_false(overlay.visible)
	assert_false(get_tree().paused)
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)
	assert_eq(title_count[0], 1)


func test_save_manager_audio_settings_persistence_and_backward_compat() -> void:
	# 1. Defaults & persistence for music_enabled and sfx_enabled
	var temp_path: String = _make_temp_save_path("audio_settings")
	var mgr: SaveManager = SaveManager.new(temp_path)
	assert_true(mgr.get_music_enabled(), "music_enabled should default to true")
	assert_true(mgr.get_sfx_enabled(), "sfx_enabled should default to true")

	mgr.set_music_enabled(false)
	mgr.set_sfx_enabled(false)
	assert_false(mgr.get_music_enabled())
	assert_false(mgr.get_sfx_enabled())

	var reloaded: SaveManager = SaveManager.new(temp_path)
	assert_false(reloaded.get_music_enabled(), "music_enabled=false must persist across reload")
	assert_false(reloaded.get_sfx_enabled(), "sfx_enabled=false must persist across reload")

	reloaded.set_music_enabled(true)
	reloaded.set_sfx_enabled(true)
	var reloaded_on: SaveManager = SaveManager.new(temp_path)
	assert_true(reloaded_on.get_music_enabled(), "music_enabled=true must persist across reload")
	assert_true(reloaded_on.get_sfx_enabled(), "sfx_enabled=true must persist across reload")

	# 2. Backward compatibility with legacy JSON lacking audio keys
	var legacy_path: String = _make_temp_save_path("legacy_audio")
	var f: FileAccess = FileAccess.open(legacy_path, FileAccess.WRITE)
	assert_not_null(f)
	f.store_string("{\"high_scores\":{\"classic_1p\":7777,\"classic_2p\":2222,\"balloon_trip\":3333},\"friendly_fire_pop\":false}")
	f.close()

	var legacy_mgr: SaveManager = SaveManager.new(legacy_path)
	assert_eq(legacy_mgr.get_high_score("classic_1p"), 7777)
	assert_false(legacy_mgr.get_friendly_fire_pop())
	assert_true(legacy_mgr.get_music_enabled(), "Legacy JSON without music_enabled must default to true")
	assert_true(legacy_mgr.get_sfx_enabled(), "Legacy JSON without sfx_enabled must default to true")


func test_pause_overlay_audio_toggles_persist_and_update_live_audio_nodes() -> void:
	var temp_path: String = _make_temp_save_path("pause_audio")
	var mgr: SaveManager = SaveManager.new(temp_path)

	var bgm: BgmSequencer = BgmSequencer.new()
	add_child_autofree(bgm)
	bgm.set_music_enabled(true)
	bgm.play_theme(BgmSequencer.THEME_CLASSIC)

	var sfx: SFXSynthesizer = SFXSynthesizer.new()
	add_child_autofree(sfx)
	sfx.set_sfx_enabled(true)

	var pause_scene: PackedScene = load("res://src/ui/pause_overlay.tscn") as PackedScene
	var overlay: PauseOverlay = pause_scene.instantiate() as PauseOverlay
	overlay.set_save_manager(mgr)
	add_child_autofree(overlay)

	var music_events: Array[bool] = []
	var sfx_events: Array[bool] = []
	overlay.music_toggled.connect(func(enabled: bool) -> void: music_events.append(enabled))
	overlay.sfx_toggled.connect(func(enabled: bool) -> void: sfx_events.append(enabled))

	overlay.open_pause()
	assert_true(overlay.is_paused())
	assert_eq(overlay.get_selected_index(), 0)
	assert_true(overlay.get_music_button_text().contains("MUSIC: ON"))
	assert_true(overlay.get_sfx_button_text().contains("SFX: ON"))

	# Index 3 = MUSIC toggle
	overlay.set_selected_index(3)
	overlay.activate_selected()
	assert_true(overlay.is_paused(), "Toggling MUSIC must keep PauseOverlay open")
	assert_false(overlay.is_music_enabled())
	assert_true(overlay.get_music_button_text().contains("MUSIC: OFF"))
	assert_false(mgr.get_music_enabled(), "PauseOverlay must persist music_enabled=false")
	assert_false(bgm.is_music_enabled(), "PauseOverlay must immediately mute live BgmSequencer")
	assert_eq(music_events.size(), 1)
	assert_false(music_events[0])

	# Index 4 = SFX toggle
	overlay.set_selected_index(4)
	overlay.activate_selected()
	assert_true(overlay.is_paused(), "Toggling SFX must keep PauseOverlay open")
	assert_false(overlay.is_sfx_enabled())
	assert_true(overlay.get_sfx_button_text().contains("SFX: OFF"))
	assert_false(mgr.get_sfx_enabled(), "PauseOverlay must persist sfx_enabled=false")
	assert_false(sfx.is_sfx_enabled(), "PauseOverlay must immediately mute live SFXSynthesizer")
	assert_eq(sfx_events.size(), 1)
	assert_false(sfx_events[0])

	# Verify persistence on disk
	var check_mgr: SaveManager = SaveManager.new(temp_path)
	assert_false(check_mgr.get_music_enabled())
	assert_false(check_mgr.get_sfx_enabled())

	# Helper methods toggle back ON
	assert_true(overlay.toggle_music())
	assert_true(overlay.toggle_sfx())
	assert_true(bgm.is_music_enabled())
	assert_true(sfx.is_sfx_enabled())
	assert_true(overlay.get_music_button_text().contains("MUSIC: ON"))
	assert_true(overlay.get_sfx_button_text().contains("SFX: ON"))
	assert_eq(music_events.size(), 2)
	assert_true(music_events[1])
	assert_eq(sfx_events.size(), 2)
	assert_true(sfx_events[1])

	overlay.close_pause()


func test_pause_overlay_fps_indicator_toggle_and_idle_process() -> void:
	var pause_scene: PackedScene = load("res://src/ui/pause_overlay.tscn") as PackedScene
	var overlay: PauseOverlay = pause_scene.instantiate() as PauseOverlay
	add_child_autofree(overlay)

	assert_false(overlay.is_fps_visible(), "SHOW FPS should default to OFF")
	assert_false(overlay.is_processing(), "PauseOverlay must not run _process() when FPS display is OFF")
	assert_true(overlay.get_fps_button_text().contains("SHOW FPS: OFF"))

	overlay.open_pause()
	overlay.set_selected_index(5)
	overlay.activate_selected()
	assert_true(overlay.is_fps_visible(), "Index 5 should toggle SHOW FPS ON")
	assert_true(overlay.is_processing(), "PauseOverlay should process at 2 Hz when FPS display is ON")
	assert_true(overlay.get_fps_button_text().contains("SHOW FPS: ON"))

	assert_false(overlay.toggle_fps(), "toggle_fps should toggle back OFF")
	assert_false(overlay.is_processing(), "PauseOverlay must stop _process() when FPS display is OFF")
	overlay.close_pause()
