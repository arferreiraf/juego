class_name ClassicArena
extends Node2D

## Phase 1 Classic Arena: starry sky, 5 platforms, water hazard, player, and wave enemies.

const PLAYER_SCENE: PackedScene = preload("res://src/entities/player/player.tscn")
const ENEMY_SCENE: PackedScene = preload("res://src/entities/enemy/enemy.tscn")

const PLAYER_SPAWN: Vector2 = Vector2(72.0, 294.0)
const ENEMY_SPAWNS: Array[Vector2] = [
	Vector2(320.0, 202.0),
	Vector2(144.0, 106.0),
	Vector2(496.0, 106.0)
]

var _stars: Array[Vector2] = []
var _player: Player = null
var _wave_pending: bool = false

@onready var _entities_root: Node2D = $Entities as Node2D
@onready var _hud: HUD = $HUD as HUD
@onready var _water_zone: WaterZone = $WaterZone as WaterZone


func _ready() -> void:
	_generate_stars()
	EventBus.player_died.connect(_on_player_died)
	EventBus.wave_cleared.connect(_on_wave_cleared)
	EventBus.enemy_defeated.connect(_on_enemy_defeated)
	start_new_game()


func _generate_stars() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1984
	for i: int in range(48):
		_stars.append(Vector2(rng.randf_range(8.0, 632.0), rng.randf_range(16.0, 280.0)))


func start_new_game() -> void:
	_wave_pending = false
	_clear_entities()
	GameManager.reset_game()
	_hud.refresh_from_manager()
	_spawn_player()
	_spawn_wave(1)


func _clear_entities() -> void:
	for child: Node in _entities_root.get_children():
		child.queue_free()
	_player = null


func _spawn_player() -> void:
	_player = PLAYER_SCENE.instantiate() as Player
	_player.add_to_group("players")
	_entities_root.add_child(_player)
	_player.reset_for_spawn(PLAYER_SPAWN, true)


func _spawn_wave(wave_num: int) -> void:
	_wave_pending = false
	GameManager.start_wave(wave_num, ENEMY_SPAWNS.size())
	_hud.refresh_from_manager()
	_hud.show_banner("WAVE %d" % wave_num, 1.3)
	for pos: Vector2 in ENEMY_SPAWNS:
		var enemy: Enemy = ENEMY_SCENE.instantiate() as Enemy
		enemy.position = pos
		enemy.add_to_group("enemies")
		_entities_root.add_child(enemy)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart_game"):
		start_new_game()


func _on_player_died(_player_node: Node, _cause: String) -> void:
	if GameManager.consume_player_life():
		var t: SceneTreeTimer = get_tree().create_timer(1.0)
		t.timeout.connect(func() -> void:
			if is_instance_valid(_player) and not GameManager.is_game_over:
				_player.reset_for_spawn(PLAYER_SPAWN, true)
		)


func _on_wave_cleared(wave_number: int) -> void:
	if _wave_pending or GameManager.is_game_over:
		return
	_wave_pending = true
	var t: SceneTreeTimer = get_tree().create_timer(1.6)
	t.timeout.connect(func() -> void:
		if is_inside_tree() and not GameManager.is_game_over:
			_spawn_wave(wave_number + 1)
	)


func _on_enemy_defeated(enemy: Node, _attacker: Node, points: int) -> void:
	if not (enemy is Node2D):
		return
	var e2d: Node2D = enemy as Node2D
	var popup: Label = Label.new()
	popup.text = "+%d" % points
	popup.position = e2d.global_position + Vector2(-14.0, -24.0)
	add_child(popup)
	var tw: Tween = create_tween()
	tw.tween_property(popup, "position:y", popup.position.y - 22.0, 0.7)
	tw.parallel().tween_property(popup, "modulate:a", 0.0, 0.7)
	tw.tween_callback(popup.queue_free)


func _draw() -> void:
	# Night sky
	draw_rect(Rect2(0.0, 0.0, 640.0, 360.0), Color(0.04, 0.06, 0.14))
	for s: Vector2 in _stars:
		draw_rect(Rect2(s, Vector2(2.0, 2.0)), Color(0.85, 0.90, 1.0, 0.7))

	# Procedural platforms matching StaticBody2D colliders
	_draw_platform(Rect2(0.0, 316.0, 144.0, 24.0))
	_draw_platform(Rect2(496.0, 316.0, 144.0, 24.0))
	_draw_platform(Rect2(220.0, 224.0, 200.0, 18.0))
	_draw_platform(Rect2(92.0, 128.0, 104.0, 16.0))
	_draw_platform(Rect2(444.0, 128.0, 104.0, 16.0))


func _draw_platform(rect: Rect2) -> void:
	draw_rect(rect, Color(0.36, 0.24, 0.18))
	draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 4.0), Color(0.24, 0.72, 0.36))


func get_water_zone() -> WaterZone:
	return _water_zone
