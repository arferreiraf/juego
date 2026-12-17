extends GutTest


func after_each() -> void:
	Engine.time_scale = 1.0


func test_trip_spawner_fairness_invariant_over_50_patterns() -> void:
	var spawner: TripSpawner = TripSpawner.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 198405

	var total_sparks: int = 0
	var total_oscillating_sparks: int = 0
	var total_balloons: int = 0
	var total_bubbles: int = 0

	for i: int in range(50):
		var difficulty: float = float(i) / 49.0
		var col_x: float = 400.0 + float(i) * 180.0
		var pattern: Dictionary = spawner.generate_pattern(col_x, difficulty, rng)

		var safe_gap_y: float = float(pattern["safe_gap_y"])
		var safe_gap_height: float = float(pattern["safe_gap_height"])
		var safe_gap_top: float = float(pattern["safe_gap_top"])
		var safe_gap_bottom: float = float(pattern["safe_gap_bottom"])

		assert_gte(safe_gap_height, TripSpawner.MIN_SAFE_GAP_HEIGHT, "Pattern %d safe_gap_height must be >= 76 px" % i)
		assert_gte(safe_gap_y, TripSpawner.CORRIDOR_TOP_Y, "Pattern %d safe_gap_y inside corridor top" % i)
		assert_lte(safe_gap_y, TripSpawner.CORRIDOR_BOTTOM_Y, "Pattern %d safe_gap_y inside corridor bottom" % i)

		var sparks_raw: Array = pattern["sparks"] as Array
		var sparks: Array[Dictionary] = []
		for item: Variant in sparks_raw:
			var s_dict: Dictionary = item as Dictionary
			sparks.append(s_dict)
			total_sparks += 1
			if bool(s_dict.get("oscillating", false)):
				total_oscillating_sparks += 1

			# Verify spark oscillation envelope never intrudes into the guaranteed safe gap
			var base_y: float = float(s_dict["base_y"])
			var radius: float = float(s_dict["radius"])
			var osc_amp: float = float(s_dict["osc_amp"])
			var env_top: float = base_y - osc_amp - radius
			var env_bottom: float = base_y + osc_amp + radius
			var outside_gap: bool = (env_bottom <= safe_gap_top + 0.01) or (env_top >= safe_gap_bottom - 0.01)
			assert_true(outside_gap, "Pattern %d spark envelope must stay outside safe gap" % i)

		var actual_max_gap: float = TripSpawner.compute_max_vertical_gap(sparks)
		assert_gte(
			actual_max_gap,
			TripSpawner.MIN_SAFE_GAP_HEIGHT - 0.01,
			"Pattern %d must NEVER create an impossible wall (max gap >= 76 px)" % i
		)

		var balloons_raw: Array = pattern["balloons"] as Array
		total_balloons += balloons_raw.size()
		assert_gt(balloons_raw.size(), 0, "Pattern %d should include at least 1 bonus balloon" % i)

		var bubble: Dictionary = pattern["bubble"] as Dictionary
		if not bubble.is_empty():
			total_bubbles += 1

	assert_gt(total_sparks, 50, "50 patterns should generate sparks")
	assert_gt(total_oscillating_sparks, 5, "50 patterns should generate oscillating sparks")
	assert_gt(total_balloons, 50, "50 patterns should generate bonus balloons")
	assert_gt(total_bubbles, 3, "50 patterns should generate slow-mo/bonus bubbles")

	# Verify determinism with identical RNG seeds
	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 777
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_b.seed = 777
	var pat_a: Dictionary = spawner.generate_pattern(500.0, 0.6, rng_a)
	var pat_b: Dictionary = spawner.generate_pattern(500.0, 0.6, rng_b)
	assert_almost_eq(float(pat_a["safe_gap_y"]), float(pat_b["safe_gap_y"]), 0.001, "Deterministic safe_gap_y")
	assert_eq((pat_a["sparks"] as Array).size(), (pat_b["sparks"] as Array).size(), "Deterministic spark count")


func test_balloon_trip_scoring_combo_spark_hits_and_timescale_restore() -> void:
	var trip_scene: PackedScene = load("res://src/modes/balloon_trip/balloon_trip.tscn") as PackedScene
	assert_not_null(trip_scene, "balloon_trip.tscn should load cleanly")

	var trip: BalloonTrip = trip_scene.instantiate() as BalloonTrip
	trip.persist_high_score = false
	add_child_autofree(trip)
	await get_tree().physics_frame

	assert_eq(trip.get_balloons(), 2, "BalloonTrip starts with 2 balloons")
	assert_eq(trip.get_score(), 0, "BalloonTrip starts with score 0")
	assert_false(trip.is_run_over(), "BalloonTrip starts active")
	assert_gt(trip.get_bonus_balloons().size(), 0, "Pre-seeded bonus balloons exist")

	# Advance a few physics frames to confirm scrolling increments distance & updates world objects
	var dist_px_before: float = trip._distance_px
	for _f: int in range(12):
		await get_tree().physics_frame
	assert_gt(trip._distance_px, dist_px_before, "Continuous leftward scroll advances distance")

	# Collect 2 bonus balloons: 100 + (100 + 1 * 50) = 250, combo = 2
	assert_true(trip.collect_bonus_balloon(0), "Collecting first bonus balloon succeeds")
	assert_eq(trip.get_score(), 100, "First balloon awards 100 points")
	assert_eq(trip.get_combo(), 1, "Combo increments to 1")

	assert_true(trip.collect_bonus_balloon(1), "Collecting second bonus balloon succeeds")
	assert_eq(trip.get_score(), 250, "Second balloon awards 100 + 1*50 = 150 points")
	assert_eq(trip.get_combo(), 2, "Combo increments to 2")

	# Ensure a bubble exists and test slow-mo + bonus points
	if trip.get_bubbles().is_empty():
		trip.get_bubbles().append({
			"x": 240.0,
			"y": 160.0,
			"base_y": 160.0,
			"radius": 10.0,
			"slow_duration": 2.5,
			"slow_factor": 0.55,
			"bonus_points": 300,
			"phase": 0.0,
			"collected": false,
		})
	var speed_before: float = trip.get_scroll_speed()
	assert_true(trip.collect_bubble(0), "Collecting bubble succeeds")
	assert_eq(trip.get_score(), 550, "Bubble adds +300 bonus points")
	assert_lt(trip.get_scroll_speed(), speed_before, "Bubble briefly slows scroll speed")

	# Watch trip_finished and EventBus.game_over signals
	var finished_calls: Array[Dictionary] = []
	var finish_cb: Callable = func(final_score: int, dist_m: int) -> void:
		finished_calls.append({"score": final_score, "dist": dist_m})
	trip.trip_finished.connect(finish_cb)

	var game_over_scores: Array[int] = []
	var go_cb: Callable = func(final_score: int) -> void:
		game_over_scores.append(final_score)
	EventBus.game_over.connect(go_cb)

	# Lose 1st balloon
	trip.apply_spark_hit()
	assert_eq(trip.get_balloons(), 1, "1st spark hit pops 1 balloon")
	assert_false(trip.is_run_over(), "Still alive with 1 balloon")

	# Lose 2nd balloon -> immediate run over + time_scale restored
	trip.apply_spark_hit()
	assert_eq(trip.get_balloons(), 0, "2nd spark hit leaves 0 balloons")
	assert_true(trip.is_run_over(), "Reaching 0 balloons ends the run immediately")
	assert_eq(finished_calls.size(), 1, "trip_finished emitted once")
	assert_eq(int(finished_calls[0]["score"]), 550, "trip_finished carries final score")
	assert_eq(game_over_scores.size(), 1, "EventBus.game_over emitted")
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "Engine.time_scale restored to 1.0 on trip finish")

	EventBus.game_over.disconnect(go_cb)
	trip.trip_finished.disconnect(finish_cb)

	# Restart cleanly resets state
	trip.restart_trip()
	assert_eq(trip.get_balloons(), 2, "restart_trip restores 2 balloons")
	assert_eq(trip.get_score(), 0, "restart_trip resets score")
	assert_false(trip.is_run_over(), "restart_trip clears run_over")


func test_bonus_stage_20_balloons_across_4_pipes_and_perfect_bonus() -> void:
	var bonus_scene: PackedScene = load("res://src/modes/bonus_stage/bonus_stage.tscn") as PackedScene
	assert_not_null(bonus_scene, "bonus_stage.tscn should load cleanly")

	var stage: BonusStage = bonus_scene.instantiate() as BonusStage
	add_child_autofree(stage)
	await get_tree().physics_frame

	var records: Array[Dictionary] = stage.get_balloon_records()
	assert_eq(records.size(), 20, "BonusStage prepares 20 balloons")
	assert_eq(stage.get_pipe_positions().size(), 4, "BonusStage has 4 launch pipes")

	# Advance past first launch delay (~0.35s = 25 frames @ 60Hz) to verify pipe launch & rise
	for _f: int in range(28):
		await get_tree().physics_frame
	assert_true(bool(records[0]["launched"]), "First bonus balloon launches from its pipe")
	assert_lt((records[0]["pos"] as Vector2).y, BonusStage.PIPE_TOP_Y - 2.0, "Launched balloon rises upward")

	var pipe_counts: Array[int] = [0, 0, 0, 0]
	for rec: Dictionary in records:
		var p_idx: int = int(rec["pipe_index"])
		assert_gte(p_idx, 0)
		assert_lt(p_idx, 4)
		pipe_counts[p_idx] += 1
	for p_i: int in range(4):
		assert_eq(pipe_counts[p_i], 5, "Pipe %d launches 5 of the 20 balloons" % p_i)

	var finished_events: Array[Dictionary] = []
	var fin_cb: Callable = func(bonus_score: int, perfect: bool) -> void:
		finished_events.append({"score": bonus_score, "perfect": perfect})
	stage.bonus_stage_finished.connect(fin_cb)

	# Pop first 19 balloons by index
	for i: int in range(19):
		assert_true(stage.pop_bonus_balloon(i), "Popping balloon %d succeeds" % i)
	assert_eq(stage.get_popped_count(), 19, "Tracks 19 popped balloons")
	assert_eq(stage.get_balloons_hud_text(), "BALLOONS: 19 / 20", "HUD tracks X / 20")
	assert_eq(stage.get_bonus_score(), 19 * BonusStage.POINTS_PER_BALLOON, "300 pts per popped balloon")
	assert_false(stage.is_stage_finished(), "Stage continues until 20/20 or timeout")

	# Pop final 20th balloon via Node2D reference -> triggers +5000 PERFECT BONUS & early finish
	var nodes: Array[Node2D] = stage.get_balloon_nodes()
	assert_true(stage.pop_bonus_balloon(nodes[19]), "Popping 20th balloon by Node succeeds")
	assert_eq(stage.get_popped_count(), 20, "All 20 balloons popped")
	assert_true(stage.is_perfect(), "20 / 20 triggers perfect flag")
	assert_true(stage.is_stage_finished(), "20 / 20 finishes stage early")
	var expected_total: int = 20 * BonusStage.POINTS_PER_BALLOON + BonusStage.PERFECT_BONUS_POINTS
	assert_eq(stage.get_bonus_score(), expected_total, "Awards 6000 + 5000 PERFECT BONUS = 11000")
	assert_true(stage.get_banner_text().contains("PERFECT! +5000"), "Banner announces PERFECT! +5000")
	assert_eq(finished_events.size(), 1, "bonus_stage_finished emitted once")
	assert_eq(int(finished_events[0]["score"]), expected_total, "Signal carries total bonus score")
	assert_true(bool(finished_events[0]["perfect"]), "Signal carries perfect == true")
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "Engine.time_scale restored to 1.0")

	stage.bonus_stage_finished.disconnect(fin_cb)


func test_bonus_stage_partial_finish_and_two_player_setup() -> void:
	var bonus_scene: PackedScene = load("res://src/modes/bonus_stage/bonus_stage.tscn") as PackedScene
	var stage: BonusStage = bonus_scene.instantiate() as BonusStage
	stage.setup_mode(true)
	add_child_autofree(stage)
	await get_tree().physics_frame

	var players: Array[Player] = stage.get_players()
	assert_eq(players.size(), 2, "setup_mode(true) spawns 2 players")
	assert_eq(players[0].player_index, 1, "Player 1 has index 1")
	assert_eq(players[1].player_index, 2, "Player 2 has index 2")

	var finished_events: Array[Dictionary] = []
	var fin_cb: Callable = func(bonus_score: int, perfect: bool) -> void:
		finished_events.append({"score": bonus_score, "perfect": perfect})
	stage.bonus_stage_finished.connect(fin_cb)

	for i: int in range(5):
		assert_true(stage.pop_bonus_balloon(i), "Popping balloon %d succeeds" % i)
	assert_false(stage.pop_bonus_balloon(0), "Duplicate pop returns false")

	stage.force_finish_for_test()
	assert_true(stage.is_stage_finished(), "force_finish_for_test finishes stage")
	assert_false(stage.is_perfect(), "5 / 20 is not perfect")
	assert_eq(stage.get_bonus_score(), 1500, "Partial bonus score is 5 * 300 = 1500")
	assert_true(stage.get_banner_text().contains("BONUS CLEAR!"), "Non-perfect banner shows BONUS CLEAR!")
	assert_eq(finished_events.size(), 1, "bonus_stage_finished emitted")
	assert_eq(int(finished_events[0]["score"]), 1500, "Signal carries partial bonus score")
	assert_false(bool(finished_events[0]["perfect"]), "Signal carries perfect == false")
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "Engine.time_scale remains 1.0")

	stage.bonus_stage_finished.disconnect(fin_cb)
