class_name HUD
extends CanvasLayer

## EventBus-driven HUD displaying score, lives (label + procedural mini balloons),
## wave, level name, and status banners. Anchored full-rect for expanded viewports
## and hides keyboard hints automatically in touch mode.

const MAX_VISIBLE_LIFE_ICONS: int = 6
const LIFE_ICON_SPACING: float = 12.0
const BALLOON_OUTLINE_COLOR: Color = Color("#141824")
const BALLOON_P1_COLOR: Color = Color("#FA4757")
const BALLOON_P2_COLOR: Color = Color("#26B8FF")

var _current_level_name: String = ""
var _banner_token: int = 0
var _touch_mode: bool = false
var _displayed_lives: int = GameManager.INITIAL_LIVES
var _last_score: int = -1
var _last_wave: int = -1
var _last_lives: int = -1
var _last_lives_p1: int = -1
var _last_is_coop: bool = false
var _last_level_upper: String = ""
var _lives_draw_count: int = 0

@onready var _root: Control = $Root as Control
@onready var _score_label: Label = $Root/TopBar/ScoreLabel as Label
@onready var _wave_label: Label = $Root/TopBar/WaveLabel as Label
@onready var _lives_icons: Control = $Root/TopBar/LivesBox/LivesIcons as Control
@onready var _lives_label: Label = $Root/TopBar/LivesBox/LivesLabel as Label
@onready var _level_label: Label = $Root/LevelLabel as Label
@onready var _banner_label: Label = $Root/BannerLabel as Label
@onready var _hint_label: Label = $Root/HintLabel as Label


func _ready() -> void:
	if _root != null:
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _lives_icons != null:
		_lives_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lives_icons.draw.connect(_on_lives_icons_draw)

	_touch_mode = DisplayServer.is_touchscreen_available()
	_sync_hint_visibility()

	EventBus.score_changed.connect(_on_score_changed)
	EventBus.lives_changed.connect(_on_lives_changed)
	EventBus.wave_cleared.connect(_on_wave_cleared)
	EventBus.game_over.connect(_on_game_over)
	refresh_from_manager()


func _exit_tree() -> void:
	if EventBus.score_changed.is_connected(_on_score_changed):
		EventBus.score_changed.disconnect(_on_score_changed)
	if EventBus.lives_changed.is_connected(_on_lives_changed):
		EventBus.lives_changed.disconnect(_on_lives_changed)
	if EventBus.wave_cleared.is_connected(_on_wave_cleared):
		EventBus.wave_cleared.disconnect(_on_wave_cleared)
	if EventBus.game_over.is_connected(_on_game_over):
		EventBus.game_over.disconnect(_on_game_over)


func _input(event: InputEvent) -> void:
	if not _touch_mode and event is InputEventScreenTouch:
		set_touch_mode(true)


func set_touch_mode(enabled: bool) -> void:
	_touch_mode = enabled
	_sync_hint_visibility()


func is_touch_mode() -> bool:
	return _touch_mode


func is_hint_visible() -> bool:
	return _hint_label != null and _hint_label.visible


func get_root_control() -> Control:
	return _root


func get_lives_label() -> Label:
	return _lives_label


func get_lives_icons() -> Control:
	return _lives_icons


func get_displayed_lives() -> int:
	return _displayed_lives


func set_level_name(level_name: String) -> void:
	_current_level_name = level_name
	var upper_name: String = level_name.to_upper()
	if upper_name == _last_level_upper:
		return
	_last_level_upper = upper_name
	if _level_label != null:
		_level_label.text = upper_name


func get_level_name_text() -> String:
	if _level_label != null:
		return _level_label.text
	return _current_level_name.to_upper()


func get_banner_text() -> String:
	if _banner_label != null:
		return _banner_label.text
	return ""


func get_lives_draw_count() -> int:
	return _lives_draw_count


func refresh_from_manager() -> void:
	_on_score_changed(GameManager.score, 0)
	if _wave_label != null and _last_wave != GameManager.current_wave:
		_last_wave = GameManager.current_wave
		_wave_label.text = "WAVE: %d" % GameManager.current_wave
	_update_lives_display(GameManager.lives)
	set_level_name(_current_level_name)
	_banner_label.visible = false
	_sync_hint_visibility()


func show_banner(text: String, duration_sec: float = 1.5) -> void:
	_banner_token += 1
	var my_token: int = _banner_token
	_banner_label.text = text
	_banner_label.visible = true
	if duration_sec > 0.0 and is_inside_tree():
		var t: SceneTreeTimer = get_tree().create_timer(duration_sec)
		t.timeout.connect(func() -> void:
			if is_instance_valid(_banner_label) and my_token == _banner_token and not GameManager.is_game_over:
				_banner_label.visible = false
		)


func _sync_hint_visibility() -> void:
	if _hint_label != null:
		_hint_label.visible = not _touch_mode


func _update_lives_display(new_lives: int) -> void:
	var clamped_lives: int = maxi(0, new_lives)
	var is_coop: bool = GameManager.is_two_player_mode()
	var p1_lives: int = GameManager.lives_p1
	if (
		clamped_lives == _last_lives
		and is_coop == _last_is_coop
		and (not is_coop or p1_lives == _last_lives_p1)
	):
		return
	_last_lives = clamped_lives
	_last_is_coop = is_coop
	_last_lives_p1 = p1_lives
	_displayed_lives = clamped_lives
	if _lives_label != null:
		_lives_label.text = "LIVES: %d" % _displayed_lives
	if _lives_icons != null:
		var icon_count: int = clampi(_displayed_lives, 0, MAX_VISIBLE_LIFE_ICONS)
		var width: float = float(icon_count) * LIFE_ICON_SPACING + (4.0 if icon_count > 0 else 0.0)
		_lives_icons.custom_minimum_size = Vector2(width, 18.0)
		_lives_icons.visible = icon_count > 0
		_lives_icons.queue_redraw()


func _on_lives_icons_draw() -> void:
	_lives_draw_count += 1
	if _lives_icons == null or _displayed_lives <= 0:
		return
	var icon_count: int = clampi(_displayed_lives, 0, MAX_VISIBLE_LIFE_ICONS)
	var is_coop: bool = GameManager.is_two_player_mode()
	var p1_count: int = clampi(GameManager.lives_p1, 0, icon_count)
	var start_x: float = _lives_icons.size.x - float(icon_count) * LIFE_ICON_SPACING + LIFE_ICON_SPACING * 0.5
	var cy: float = _lives_icons.size.y * 0.42

	for i: int in range(icon_count):
		var cx: float = start_x + float(i) * LIFE_ICON_SPACING
		var col: Color = BALLOON_P1_COLOR
		if is_coop and i >= p1_count:
			col = BALLOON_P2_COLOR
		_draw_mini_balloon(Vector2(cx, cy), col)


func _draw_mini_balloon(center: Vector2, body_color: Color) -> void:
	# Delicate vertical string
	_canvas_draw_line_icon(center + Vector2(0.0, 5.2), center + Vector2(0.0, 9.2), Color(0.92, 0.94, 1.0, 0.78), 1.0)
	# Crisp dark outline + balloon body
	_lives_icons.draw_circle(center, 5.1, BALLOON_OUTLINE_COLOR)
	_lives_icons.draw_circle(center, 4.1, body_color)
	# Tiny bottom knot
	var knot: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, 3.8),
		center + Vector2(-1.4, 5.6),
		center + Vector2(1.4, 5.6),
	])
	_lives_icons.draw_colored_polygon(knot, body_color.darkened(0.22))
	# Crisp specular glint
	_lives_icons.draw_circle(center + Vector2(-1.5, -1.5), 1.15, Color(1.0, 1.0, 1.0, 0.72))


func _canvas_draw_line_icon(from_pos: Vector2, to_pos: Vector2, col: Color, width: float) -> void:
	_lives_icons.draw_line(from_pos, to_pos, col, width)


func _on_score_changed(new_score: int, _delta_points: int) -> void:
	if new_score == _last_score:
		return
	_last_score = new_score
	_score_label.text = "SCORE: %06d" % new_score


func _on_lives_changed(new_lives: int) -> void:
	_update_lives_display(new_lives)


func _on_wave_cleared(wave_number: int) -> void:
	show_banner("WAVE %d CLEAR!" % wave_number, 1.4)


func _on_game_over(final_score: int) -> void:
	_banner_token += 1
	_banner_label.text = "GAME OVER (%06d)\nPRESS R TO RESTART" % final_score
	_banner_label.visible = true
