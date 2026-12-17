extends GutTest


func test_feet_hitbox_pops_hurtbox_and_emits_eventbus() -> void:
	var cfg: FlightConfig = load("res://src/resources/presets/player_flight.tres") as FlightConfig

	var attacker: CharacterBody2D = CharacterBody2D.new()
	attacker.velocity = Vector2(25.0, 110.0)
	add_child_autofree(attacker)

	var feet: FeetHitbox = FeetHitbox.new()
	feet.flight_config = cfg
	feet.owner_entity = attacker
	attacker.add_child(feet)

	var victim: CharacterBody2D = CharacterBody2D.new()
	add_child_autofree(victim)

	var hurtbox: BalloonHurtbox = BalloonHurtbox.new()
	hurtbox.max_balloons = 2
	hurtbox.owner_entity = victim
	victim.add_child(hurtbox)

	var popped_events: Array[Array] = []
	var cb: Callable = func(v: Node, a: Node, rem: int) -> void:
		popped_events.append([v, a, rem])
	EventBus.balloon_popped.connect(cb)

	var stomp_bounces: Array[Vector2] = []
	feet.balloon_stomped.connect(func(_h: BalloonHurtbox, b_vel: Vector2) -> void:
		stomp_bounces.append(b_vel)
	)

	var hit_first: bool = feet.try_stomp_area(hurtbox)
	var hit_same_frame: bool = feet.try_stomp_area(hurtbox)

	EventBus.balloon_popped.disconnect(cb)

	assert_true(hit_first, "First stomp in frame should succeed")
	assert_false(hit_same_frame, "Duplicate stomp in same physics frame must be ignored")
	assert_eq(hurtbox.current_balloons, 1, "Victim should drop from 2 to 1 balloon")
	assert_eq(stomp_bounces.size(), 1)
	assert_almost_eq(stomp_bounces[0].y, cfg.stomp_bounce_impulse, 0.01)
	assert_eq(popped_events.size(), 1)
	assert_eq(popped_events[0][0], victim)
	assert_eq(popped_events[0][1], attacker)
	assert_eq(popped_events[0][2], 1)


func test_self_hurtbox_is_ignored() -> void:
	var cfg: FlightConfig = load("res://src/resources/presets/player_flight.tres") as FlightConfig
	var entity: CharacterBody2D = CharacterBody2D.new()
	add_child_autofree(entity)

	var feet: FeetHitbox = FeetHitbox.new()
	feet.flight_config = cfg
	feet.owner_entity = entity
	entity.add_child(feet)

	var hurtbox: BalloonHurtbox = BalloonHurtbox.new()
	hurtbox.owner_entity = entity
	entity.add_child(hurtbox)

	assert_false(feet.try_stomp_area(hurtbox), "Entity must never pop its own balloons")
	assert_eq(hurtbox.current_balloons, 2)


func test_real_physics_stomp_defers_monitorable_without_double_hit() -> void:
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene
	var enemy_scene: PackedScene = load("res://src/entities/enemy/enemy.tscn") as PackedScene

	var enemy: Enemy = enemy_scene.instantiate() as Enemy
	enemy.global_position = Vector2(200.0, 200.0)
	add_child_autofree(enemy)
	enemy.set_physics_process(false)
	enemy._enter_state(Enemy.State.FLY)

	var player: Player = player_scene.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)
	player.reset_for_spawn(Vector2(200.0, 100.0), false)

	await wait_physics_frames(4)

	var pop_events: Array[int] = []
	var pop_cb: Callable = func(_v: Node, _a: Node, rem: int) -> void:
		pop_events.append(rem)
	EventBus.balloon_popped.connect(pop_cb)

	var player_feet: FeetHitbox = player.get_node("FeetHitbox") as FeetHitbox
	var stomp_events: Array[Vector2] = []
	player_feet.balloon_stomped.connect(func(_h: BalloonHurtbox, b_vel: Vector2) -> void:
		stomp_events.append(b_vel)
	)

	# Align Player/FeetHitbox (y+10) with Enemy/BalloonHurtbox (y-17) -> 200 - 17 - 10 = 173
	player.global_position = Vector2(200.0, 173.0)
	await wait_physics_frames(4)

	EventBus.balloon_popped.disconnect(pop_cb)

	var enemy_hurtbox: BalloonHurtbox = enemy.get_node("BalloonHurtbox") as BalloonHurtbox
	var enemy_feet: FeetHitbox = enemy.get_node("FeetHitbox") as FeetHitbox

	assert_eq(pop_events.size(), 1, "Real area_entered should pop enemy balloon exactly once")
	assert_eq(stomp_events.size(), 1, "FeetHitbox should emit balloon_stomped exactly once")
	assert_eq(enemy.current_state, Enemy.State.PARACHUTE, "Enemy should transition FLY -> PARACHUTE")
	assert_false(enemy_hurtbox.is_vulnerable, "Hurtbox synchronous guard should be false")
	assert_false(enemy_hurtbox.monitorable, "Hurtbox monitorable should be deferred false")
	assert_false(enemy_feet.is_active, "Enemy feet synchronous guard should be false")
	assert_false(enemy_feet.monitoring, "Enemy feet monitoring should be deferred false")


func test_real_physics_water_body_entered_defers_toggles_without_double_death() -> void:
	var water_scene: PackedScene = load("res://src/entities/hazards/water_zone.tscn") as PackedScene
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene

	var water: WaterZone = water_scene.instantiate() as WaterZone
	add_child_autofree(water)

	var player: Player = player_scene.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)
	player.reset_for_spawn(Vector2(320.0, 200.0), false)

	await wait_physics_frames(4)

	var death_events: Array[String] = []
	var death_cb: Callable = func(_p: Node, cause: String) -> void:
		death_events.append(cause)
	EventBus.player_died.connect(death_cb)

	# Move player into WaterZone/SurfaceKillArea (center y=348)
	player.global_position = Vector2(320.0, 348.0)
	await wait_physics_frames(4)

	EventBus.player_died.disconnect(death_cb)

	var player_hurtbox: BalloonHurtbox = player.get_node("BalloonHurtbox") as BalloonHurtbox
	var player_feet: FeetHitbox = player.get_node("FeetHitbox") as FeetHitbox

	assert_eq(death_events.size(), 1, "Water body_entered should trigger player_died exactly once")
	assert_true(player.is_dead, "Player should be marked dead")
	assert_false(player_hurtbox.is_vulnerable, "Player hurtbox synchronous guard should be false")
	assert_false(player_hurtbox.monitorable, "Player hurtbox monitorable should be deferred false")
	assert_false(player_feet.is_active, "Player feet synchronous guard should be false")
	assert_false(player_feet.monitoring, "Player feet monitoring should be deferred false")
