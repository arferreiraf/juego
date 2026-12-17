class_name HUD
extends CanvasLayer

## EventBus-driven HUD displaying score, lives, wave, and status banners.

@onready var _score_label: Label = $TopBar/ScoreLabel as Label
@onready var _wave_label: Label = $TopBar/WaveLabel as Label
@onready var _lives_label: Label = $TopBar/LivesLabel as Label
@onready var _banner_label: Label = $BannerLabel as Label


func _ready() -> void:
	EventBus.score_changed.connect(_on_score_changed)
	EventBus.lives_changed.connect(_on_lives_changed)
	EventBus.wave_cleared.connect(_on_wave_cleared)
	EventBus.game_over.connect(_on_game_over)
	refresh_from_manager()


func refresh_from_manager() -> void:
	_score_label.text = "SCORE: %06d" % GameManager.score
	_wave_label.text = "WAVE: %d" % GameManager.current_wave
	_lives_label.text = "LIVES: %d" % GameManager.lives
	_banner_label.visible = false


func show_banner(text: String, duration_sec: float = 1.5) -> void:
	_banner_label.text = text
	_banner_label.visible = true
	if duration_sec > 0.0 and is_inside_tree():
		var t: SceneTreeTimer = get_tree().create_timer(duration_sec)
		t.timeout.connect(func() -> void:
			if is_instance_valid(_banner_label) and not GameManager.is_game_over:
				_banner_label.visible = false
		)


func _on_score_changed(new_score: int, _delta_points: int) -> void:
	_score_label.text = "SCORE: %06d" % new_score


func _on_lives_changed(new_lives: int) -> void:
	_lives_label.text = "LIVES: %d" % new_lives


func _on_wave_cleared(wave_number: int) -> void:
	show_banner("WAVE %d CLEAR!" % wave_number, 1.4)


func _on_game_over(final_score: int) -> void:
	_banner_label.text = "GAME OVER (%06d)\nPRESS R TO RESTART" % final_score
	_banner_label.visible = true
