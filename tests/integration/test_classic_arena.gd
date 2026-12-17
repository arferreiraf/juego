extends GutTest


func test_classic_arena_boot_and_enemy_fsm_and_water() -> void:
	var arena_scene: PackedScene = load("res://src/modes/classic_arena/classic_arena.tscn") as PackedScene
	assert_not_null(arena_scene, "classic_arena.tscn should load cleanly")

	var arena: ClassicArena = arena_scene.instantiate() as ClassicArena
	add_child_autofree(arena)
	await get_tree().physics_frame

	var players: Array[Node] = get_tree().get_nodes_in_group("players")
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	assert_eq(players.size(), 1, "Arena should spawn 1 player")
	assert_eq(enemies.size(), 3, "Arena should spawn 3 enemies")
	assert_not_null(arena.get_water_zone(), "WaterZone should be present")

	var player: Player = players[0] as Player
	var enemy: Enemy = enemies[0] as Enemy
	assert_eq(enemy.current_state, Enemy.State.INFLATE)

	# Simulate physics ticks past inflate_duration_sec (1.6s @ 60Hz = ~100 frames)
	for i: int in range(105):
		await get_tree().physics_frame
	assert_eq(enemy.current_state, Enemy.State.FLY, "Enemy should transition INFLATE -> FLY")

	# Pop enemy balloon -> PARACHUTE
	var hurtbox: BalloonHurtbox = enemy.get_node("BalloonHurtbox") as BalloonHurtbox
	var popped: bool = hurtbox.receive_hit(player)
	assert_true(popped, "Flying enemy balloon should pop")
	assert_eq(enemy.current_state, Enemy.State.PARACHUTE, "Enemy should transition FLY -> PARACHUTE")

	# Defeat parachuting enemy -> DEFEATED and score increments
	var score_before: int = GameManager.score
	enemy.on_player_body_contact(player, Vector2.UP)
	assert_eq(enemy.current_state, Enemy.State.DEFEATED, "Enemy should transition PARACHUTE -> DEFEATED")
	assert_eq(GameManager.score, score_before + Enemy.POINTS_PARACHUTE_KICK)

	# Verify WaterZone hazard signal on surface hit
	var hazard_types: Array[StringName] = []
	var h_cb: Callable = func(htype: StringName, _t: Node, _p: Vector2) -> void:
		hazard_types.append(htype)
	EventBus.hazard_triggered.connect(h_cb)
	arena.get_water_zone().trigger_surface_hit(player)
	EventBus.hazard_triggered.disconnect(h_cb)
	assert_true(hazard_types.has(&"water_splash"), "WaterZone should emit water_splash hazard")
	assert_true(player.is_dead, "Player entering water should die")
