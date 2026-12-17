class_name TitleScreen
extends Control

## Retro-modern animated 640x360 title screen with mode selection,
## 2P Friendly Pop toggle, and per-mode persisted high scores.

signal mode_selected(mode_key: StringName, friendly_fire_pop: bool)

const VIEWPORT_WIDTH: float = 640.0
const VIEWPORT_HEIGHT: float = 360.0

const MODE_CLASSIC_1P: StringName = &"classic_1p"
const MODE_CLASSIC_2P: StringName = &"classic_2p"
const MODE_BALLOON_TRIP: StringName = &"balloon_trip"

const CLASSIC_ARENA_SCENE: String = "res://src/modes/classic_arena/classic_arena.tscn"
const BALLOON_TRIP_SCENE: String = "res://src/modes/balloon_trip/balloon_trip.tscn"
const ORIENTATION_GUARD_SCENE: PackedScene = preload("res://src/ui/orientation_guard.tscn")

const MENU_BASE_LABELS: Array[String] = [
	"1P CLASSIC",
	"2P COOP",
	"BALLOON TRIP",
	"2P FRIENDLY POP",
]

@export var auto_change_scene: bool = true

var save_manager: SaveManager = null
var _selected_index: int = 0
var _friendly_fire_pop: bool = true
var _anim_time: float = 0.0
var _stars: Array[Dictionary] = []
var _clouds: Array[Dictionary] = []
var _floating_balloons: Array[Dictionary] = []
var _menu_buttons: Array[Button] = []
var _orientation_guard: OrientationGuard = null

@onready var _title_label: Label = $HeaderBox/TitleLabel as Label
@onready var _subtitle_label: Label = $HeaderBox/SubtitleLabel as Label
@onready var _menu_panel: PanelContainer = $MenuPanel as PanelContainer
@onready var _btn_classic_1p: Button = $MenuPanel/Margin/MenuVBox/Classic1PButton as Button
@onready var _btn_classic_2p: Button = $MenuPanel/Margin/MenuVBox/Classic2PButton as Button
@onready var _btn_balloon_trip: Button = $MenuPanel/Margin/MenuVBox/BalloonTripButton as Button
@onready var _btn_friendly_pop: Button = $MenuPanel/Margin/MenuVBox/FriendlyPopButton as Button
@onready var _scores_panel: PanelContainer = $ScoresPanel as PanelContainer
@onready var _score_1p_label: Label = $ScoresPanel/Margin/ScoresHBox/HighScore1PLabel as Label
@onready var _score_2p_label: Label = $ScoresPanel/Margin/ScoresHBox/HighScore2PLabel as Label
@onready var _score_trip_label: Label = $ScoresPanel/Margin/ScoresHBox/HighScoreTripLabel as Label
@onready var _controls_label: Label = $ControlsLabel as Label


func _ready() -> void:
	if save_manager == null:
		save_manager = SaveManager.new()
	_friendly_fire_pop = save_manager.get_friendly_fire_pop()

	_menu_buttons = [
		_btn_classic_1p,
		_btn_classic_2p,
		_btn_balloon_trip,
		_btn_friendly_pop,
	]

	for i: int in range(_menu_buttons.size()):
		var idx: int = i
		var btn: Button = _menu_buttons[i]
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_entered.connect(func() -> void: set_selected_index(idx))
		btn.pressed.connect(func() -> void:
			set_selected_index(idx)
			activate_selected()
		)

	_generate_background_props()
	_apply_retro_styles()
	_attach_orientation_guard()
	refresh_ui()


func _attach_orientation_guard() -> void:
	_orientation_guard = ORIENTATION_GUARD_SCENE.instantiate() as OrientationGuard
	if _orientation_guard != null:
		_orientation_guard.name = "OrientationGuard"
		_orientation_guard.pause_on_portrait = false
		add_child(_orientation_guard)


func set_save_manager(manager: SaveManager) -> void:
	if manager == null:
		return
	save_manager = manager
	_friendly_fire_pop = save_manager.get_friendly_fire_pop()
	if is_node_ready():
		refresh_ui()


func _generate_background_props() -> void:
	_stars.clear()
	_clouds.clear()
	_floating_balloons.clear()

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2026
	for _i: int in range(56):
		_stars.append({
			"pos": Vector2(rng.randf_range(8.0, VIEWPORT_WIDTH - 8.0), rng.randf_range(10.0, 290.0)),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(1.6, 4.4),
			"size": 2.0 if rng.randf() > 0.35 else 1.5,
		})

	for _j: int in range(5):
		_clouds.append({
			"x": rng.randf_range(0.0, VIEWPORT_WIDTH),
			"y": rng.randf_range(44.0, 175.0),
			"width": rng.randf_range(58.0, 118.0),
			"height": rng.randf_range(16.0, 24.0),
			"speed": rng.randf_range(6.0, 14.0),
		})

	var palette: Array[Color] = [
		Color("#FA4757"),
		Color("#26B8FF"),
		Color("#FFD93D"),
		Color("#7CFF5B"),
		Color("#FF7A2F"),
		Color("#C06BFF"),
		Color("#FA4757"),
	]
	var x_slots: Array[float] = [44.0, 96.0, 134.0, 506.0, 550.0, 598.0, 74.0]
	for k: int in range(x_slots.size()):
		_floating_balloons.append({
			"x": x_slots[k],
			"y": rng.randf_range(50.0, 315.0),
			"radius": rng.randf_range(7.0, 10.0),
			"speed_y": rng.randf_range(10.0, 20.0),
			"sway_amp": rng.randf_range(5.0, 12.0),
			"phase": rng.randf_range(0.0, TAU),
			"color": palette[k % palette.size()],
		})


func _apply_retro_styles() -> void:
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.05, 0.08, 0.19, 0.88)
	panel_style.border_color = Color(0.18, 0.68, 0.98, 0.92)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(4)
	_menu_panel.add_theme_stylebox_override("panel", panel_style)

	var score_style: StyleBoxFlat = StyleBoxFlat.new()
	score_style.bg_color = Color(0.04, 0.07, 0.16, 0.84)
	score_style.border_color = Color(1.0, 0.85, 0.24, 0.72)
	score_style.set_border_width_all(1)
	score_style.set_corner_radius_all(3)
	_scores_panel.add_theme_stylebox_override("panel", score_style)

	_title_label.add_theme_font_size_override("font_size", 28)
	_title_label.add_theme_color_override("font_color", Color("#FFD93D"))
	_title_label.add_theme_color_override("font_outline_color", Color(0.08, 0.09, 0.20))
	_title_label.add_theme_constant_override("outline_size", 4)

	_subtitle_label.add_theme_font_size_override("font_size", 11)
	_subtitle_label.add_theme_color_override("font_color", Color("#26B8FF"))

	_controls_label.add_theme_font_size_override("font_size", 10)
	_controls_label.add_theme_color_override("font_color", Color(0.84, 0.90, 1.0, 0.80))

	for lbl: Label in [_score_1p_label, _score_2p_label, _score_trip_label]:
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))


func _process(delta: float) -> void:
	_anim_time += delta

	for cloud: Dictionary in _clouds:
		var cx: float = float(cloud["x"]) + float(cloud["speed"]) * delta
		var cw: float = float(cloud["width"])
		if cx - cw * 0.6 > VIEWPORT_WIDTH:
			cx = -cw * 0.6
		cloud["x"] = cx

	for b: Dictionary in _floating_balloons:
		var by: float = float(b["y"]) - float(b["speed_y"]) * delta
		if by < -24.0:
			by = VIEWPORT_HEIGHT + 24.0
		b["y"] = by

	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_up"):
		move_selection(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down"):
		move_selection(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("p1_left") or event.is_action_pressed("ui_left"):
		if _selected_index == 3:
			toggle_friendly_fire_pop()
		else:
			move_selection(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("p1_right") or event.is_action_pressed("ui_right"):
		if _selected_index == 3:
			toggle_friendly_fire_pop()
		else:
			move_selection(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("p1_flap"):
		activate_selected()
		get_viewport().set_input_as_handled()


func get_selected_index() -> int:
	return _selected_index


func set_selected_index(index: int) -> void:
	if _menu_buttons.is_empty():
		_selected_index = clampi(index, 0, MENU_BASE_LABELS.size() - 1)
		return
	_selected_index = posmod(index, _menu_buttons.size())
	_update_menu_visuals()


func move_selection(delta_index: int) -> void:
	set_selected_index(_selected_index + delta_index)


func is_friendly_fire_pop_enabled() -> bool:
	return _friendly_fire_pop


func toggle_friendly_fire_pop() -> bool:
	_friendly_fire_pop = not _friendly_fire_pop
	if save_manager != null:
		save_manager.set_friendly_fire_pop(_friendly_fire_pop)
	refresh_ui()
	return _friendly_fire_pop


func activate_selected() -> void:
	match _selected_index:
		0:
			_launch_mode(MODE_CLASSIC_1P)
		1:
			_launch_mode(MODE_CLASSIC_2P)
		2:
			_launch_mode(MODE_BALLOON_TRIP)
		3:
			toggle_friendly_fire_pop()


func _launch_mode(mode_key: StringName) -> void:
	Engine.time_scale = 1.0
	if is_inside_tree() and get_tree() != null:
		get_tree().paused = false

	GameManager.configure_mode(mode_key, _friendly_fire_pop)
	mode_selected.emit(mode_key, _friendly_fire_pop)

	if not auto_change_scene:
		return

	var target_scene: String = CLASSIC_ARENA_SCENE
	if mode_key == MODE_BALLOON_TRIP:
		target_scene = BALLOON_TRIP_SCENE

	if is_inside_tree() and get_tree() != null and ResourceLoader.exists(target_scene):
		get_tree().change_scene_to_file(target_scene)


func refresh_ui() -> void:
	if save_manager != null:
		_friendly_fire_pop = save_manager.get_friendly_fire_pop()
		var score_1p: int = save_manager.get_high_score("classic_1p")
		var score_2p: int = save_manager.get_high_score("classic_2p")
		var score_trip: int = save_manager.get_high_score("balloon_trip")
		if _score_1p_label != null:
			_score_1p_label.text = "1P CLASSIC\n%06d" % score_1p
		if _score_2p_label != null:
			_score_2p_label.text = "2P COOP\n%06d" % score_2p
		if _score_trip_label != null:
			_score_trip_label.text = "BALLOON TRIP\n%06d" % score_trip
	_update_menu_visuals()


func get_high_score_text(mode_key: String) -> String:
	match mode_key:
		"classic_1p":
			return _score_1p_label.text if _score_1p_label != null else ""
		"classic_2p":
			return _score_2p_label.text if _score_2p_label != null else ""
		"balloon_trip":
			return _score_trip_label.text if _score_trip_label != null else ""
		_:
			return ""


func get_friendly_fire_button_text() -> String:
	if _btn_friendly_pop != null:
		return _btn_friendly_pop.text
	var state_str: String = "ON" if _friendly_fire_pop else "OFF"
	return "2P FRIENDLY POP: %s" % state_str


func _update_menu_visuals() -> void:
	var ff_state: String = "ON" if _friendly_fire_pop else "OFF"
	var labels: Array[String] = [
		"1P CLASSIC",
		"2P COOP",
		"BALLOON TRIP",
		"2P FRIENDLY POP: %s" % ff_state,
	]

	for i: int in range(_menu_buttons.size()):
		var btn: Button = _menu_buttons[i]
		var is_sel: bool = (i == _selected_index)
		btn.text = ">  %s  <" % labels[i] if is_sel else labels[i]

		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.set_corner_radius_all(3)
		if is_sel:
			style.bg_color = Color(0.14, 0.22, 0.44, 0.96)
			style.border_color = Color("#FFD93D")
			style.set_border_width_all(2)
			btn.add_theme_color_override("font_color", Color("#FFD93D"))
			btn.add_theme_color_override("font_hover_color", Color("#FFD93D"))
		else:
			style.bg_color = Color(0.08, 0.12, 0.26, 0.85)
			style.border_color = Color(0.24, 0.36, 0.58, 0.70)
			style.set_border_width_all(1)
			var idle_col: Color = Color(0.90, 0.95, 1.0)
			if i == 3:
				idle_col = Color("#7CFF5B") if _friendly_fire_pop else Color("#FA4757")
			btn.add_theme_color_override("font_color", idle_col)
			btn.add_theme_color_override("font_hover_color", Color("#FFD93D"))

		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", style)
		btn.add_theme_stylebox_override("pressed", style)
		btn.add_theme_stylebox_override("focus", style)


func _draw() -> void:
	# 1. Deep retro night sky gradient
	var sky_pts: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(VIEWPORT_WIDTH, 0.0),
		Vector2(VIEWPORT_WIDTH, VIEWPORT_HEIGHT),
		Vector2(0.0, VIEWPORT_HEIGHT),
	])
	var top_col: Color = Color(0.03, 0.05, 0.14)
	var bot_col: Color = Color(0.10, 0.15, 0.32)
	var sky_cols: PackedColorArray = PackedColorArray([top_col, top_col, bot_col, bot_col])
	draw_polygon(sky_pts, sky_cols)

	# 2. Twinkling stars
	for star: Dictionary in _stars:
		var pos: Vector2 = star["pos"] as Vector2
		var phase: float = float(star["phase"])
		var speed: float = float(star["speed"])
		var sz: float = float(star["size"])
		var twinkle: float = 0.35 + 0.65 * (0.5 + 0.5 * sin(_anim_time * speed + phase))
		draw_rect(Rect2(pos, Vector2(sz, sz)), Color(0.92, 0.96, 1.0, twinkle))

	# 3. Crescent moon
	var moon_pos: Vector2 = Vector2(564.0, 48.0)
	draw_circle(moon_pos, 15.0, Color(0.98, 0.95, 0.78, 0.90))
	draw_circle(moon_pos + Vector2(5.5, -3.5), 13.0, Color(0.05, 0.08, 0.19))

	# 4. Slow drifting clouds
	var c_top: Color = Color(0.24, 0.34, 0.56, 0.38)
	var c_bot: Color = Color(0.14, 0.22, 0.40, 0.34)
	for cloud: Dictionary in _clouds:
		var cx: float = float(cloud["x"])
		var cy: float = float(cloud["y"])
		var w: float = float(cloud["width"])
		var h: float = float(cloud["height"])
		draw_rect(Rect2(cx - w * 0.5, cy, w, h * 0.55), c_bot)
		draw_rect(Rect2(cx - w * 0.36, cy - h * 0.34, w * 0.72, h * 0.55), c_top)

	# 5. Subtle shimmering night water along bottom strip
	draw_rect(Rect2(0.0, 336.0, VIEWPORT_WIDTH, 24.0), Color(0.05, 0.14, 0.32, 0.92))
	for i: int in range(14):
		var sx: float = 16.0 + float(i) * 45.0 + sin(_anim_time * 2.0 + float(i) * 0.8) * 6.0
		var sy: float = 340.0 + float(i % 3) * 5.0
		var sw: float = 14.0 + 6.0 * sin(_anim_time * 2.8 + float(i))
		draw_rect(Rect2(sx, sy, sw, 2.0), Color(0.38, 0.78, 1.0, 0.32))

	# 6. Procedural floating balloons framing the title menu
	for b: Dictionary in _floating_balloons:
		var bx: float = float(b["x"]) + sin(_anim_time * 1.4 + float(b["phase"])) * float(b["sway_amp"])
		var by: float = float(b["y"])
		var radius: float = float(b["radius"])
		var col: Color = b["color"] as Color
		var center: Vector2 = Vector2(bx, by)
		var anchor: Vector2 = center + Vector2(0.0, radius * 2.3)
		BalloonVisual2D.draw_balloon(self, anchor, center, radius, col, _anim_time, float(b["phase"]), 0.0)
