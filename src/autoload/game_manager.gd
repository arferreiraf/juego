extends Node

## Tracks global game state (score, lives, wave progression) via EventBus.

const INITIAL_LIVES: int = 3

var score: int = 0
var lives: int = INITIAL_LIVES
var current_wave: int = 1
var remaining_enemies: int = 0
var is_game_over: bool = false


func _ready() -> void:
	EventBus.enemy_defeated.connect(_on_enemy_defeated)


func reset_game() -> void:
	score = 0
	lives = INITIAL_LIVES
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
	EventBus.lives_changed.emit(lives)
	if lives <= 0:
		is_game_over = true
		EventBus.game_over.emit(score)
		return false
	return true


func _on_enemy_defeated(_enemy: Node, _attacker: Node, points: int) -> void:
	add_score(points)
	if remaining_enemies > 0:
		remaining_enemies -= 1
		if remaining_enemies == 0:
			EventBus.wave_cleared.emit(current_wave)
