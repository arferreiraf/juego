extends Node

## Tracks global game state (score, lives, wave progression, mode, 2P state, persistence) via EventBus.

enum GameMode { CLASSIC_1P, CLASSIC_2P, BALLOON_TRIP }

const INITIAL_LIVES: int = 3

var score: int = 0
var lives: int = INITIAL_LIVES
var current_wave: int = 1
var remaining_enemies: int = 0
var is_game_over: bool = false

var current_mode: GameMode = GameMode.CLASSIC_1P
var friendly_fire_pop: bool = true
var lives_p1: int = INITIAL_LIVES
var lives_p2: int = INITIAL_LIVES
var score_p1: int = 0
var score_p2: int = 0
var save_manager: SaveManager = SaveManager.new()


func _ready() -> void:
	EventBus.enemy_defeated.connect(_on_enemy_defeated)


func configure_mode(mode_key: StringName, friendly_fire: bool = true) -> void:
	match mode_key:
		&"classic_2p":
			current_mode = GameMode.CLASSIC_2P
		&"balloon_trip":
			current_mode = GameMode.BALLOON_TRIP
		_:
			current_mode = GameMode.CLASSIC_1P
	friendly_fire_pop = friendly_fire


func is_two_player_mode() -> bool:
	return current_mode == GameMode.CLASSIC_2P


func get_mode_save_key() -> String:
	match current_mode:
		GameMode.CLASSIC_2P:
			return "classic_2p"
		GameMode.BALLOON_TRIP:
			return "balloon_trip"
		_:
			return "classic_1p"


func should_trigger_bonus_stage(cleared_wave: int) -> bool:
	return cleared_wave > 0 and cleared_wave % 3 == 0 and current_mode != GameMode.BALLOON_TRIP


func reset_game() -> void:
	score = 0
	score_p1 = 0
	score_p2 = 0
	lives_p1 = INITIAL_LIVES
	lives_p2 = INITIAL_LIVES
	lives = (lives_p1 + lives_p2) if is_two_player_mode() else INITIAL_LIVES
	current_wave = 1
	remaining_enemies = 0
	is_game_over = false
	EventBus.score_changed.emit(score, 0)
	EventBus.lives_changed.emit(lives)


func start_wave(wave_number: int, enemy_count: int) -> void:
	current_wave = maxi(1, wave_number)
	remaining_enemies = maxi(0, enemy_count)


func add_score(points: int) -> void:
	if points == 0:
		return
	score += points
	EventBus.score_changed.emit(score, points)


func consume_player_life() -> bool:
	if is_game_over:
		return false
	lives = maxi(0, lives - 1)
	lives_p1 = lives
	EventBus.lives_changed.emit(lives)
	if lives <= 0:
		is_game_over = true
		EventBus.game_over.emit(score)
		EventBus.game_over_triggered.emit(score)
		return false
	return true


func consume_life_for_player(player_id: int) -> bool:
	if not is_two_player_mode():
		return consume_player_life()
	if is_game_over:
		return false

	var can_respawn: bool = false
	if player_id == 2:
		lives_p2 = maxi(0, lives_p2 - 1)
		can_respawn = lives_p2 > 0
	else:
		lives_p1 = maxi(0, lives_p1 - 1)
		can_respawn = lives_p1 > 0

	lives = lives_p1 + lives_p2
	EventBus.lives_changed.emit(lives)

	if lives_p1 <= 0 and lives_p2 <= 0:
		is_game_over = true
		EventBus.game_over.emit(score)
		EventBus.game_over_triggered.emit(score)
		return false

	return can_respawn


func submit_high_score(mode_key: String = "", final_score: int = -1) -> Dictionary:
	var key: String = mode_key if not mode_key.is_empty() else get_mode_save_key()
	var submitted_score: int = final_score if final_score >= 0 else score
	if save_manager == null:
		save_manager = SaveManager.new()
	var is_new_high: bool = save_manager.submit_score(key, submitted_score)
	var high_score: int = save_manager.get_high_score(key)
	return {
		"high_score": high_score,
		"is_new_high": is_new_high,
	}


func _on_enemy_defeated(_enemy: Node, attacker: Node, points: int) -> void:
	if attacker is Player:
		var attacker_player: Player = attacker as Player
		if attacker_player.player_id == 2:
			score_p2 += points
		else:
			score_p1 += points
	add_score(points)
	if remaining_enemies > 0:
		remaining_enemies -= 1
		if remaining_enemies == 0:
			EventBus.wave_cleared.emit(current_wave)
