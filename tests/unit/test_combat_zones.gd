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
