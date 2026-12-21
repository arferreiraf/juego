extends GutTest


func test_autoloads_exist() -> void:
	var bus: Node = get_node_or_null("/root/EventBus")
	var mgr: Node = get_node_or_null("/root/GameManager")
	assert_not_null(bus, "EventBus autoload should exist")
	assert_not_null(mgr, "GameManager autoload should exist")


func test_viewport_and_input_map() -> void:
	var width: int = int(ProjectSettings.get_setting("display/window/size/viewport_width"))
	var height: int = int(ProjectSettings.get_setting("display/window/size/viewport_height"))
	assert_eq(width, 640, "Viewport width must be 640")
	assert_eq(height, 360, "Viewport height must be 360")
	assert_false(bool(ProjectSettings.get_setting("display/window/dpi/allow_hidpi.web", true)), "Web HiDPI must be disabled to prevent WebGL overfill")
	for action_name: String in ["p1_left", "p1_right", "p1_flap", "p2_left", "p2_right", "p2_flap", "restart_game"]:
		assert_true(InputMap.has_action(action_name), "InputMap should have action: " + action_name)


func test_game_manager_scoring_and_wave() -> void:
	GameManager.reset_game()
	assert_eq(GameManager.score, 0)
	assert_eq(GameManager.lives, GameManager.INITIAL_LIVES)
	GameManager.start_wave(1, 2)
	EventBus.enemy_defeated.emit(null, null, 500)
	assert_eq(GameManager.score, 500)
	assert_eq(GameManager.remaining_enemies, 1)
