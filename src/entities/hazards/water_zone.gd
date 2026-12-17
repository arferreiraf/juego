class_name WaterZone
extends Node2D

## Bottom water surface kill zone + open-water Giant Fish hover hazard (Layer 7).

@export var fish_trigger_time: float = 1.2
@export var fish_lunge_duration: float = 0.55

var _wave_time: float = 0.0
var _dwell_timers: Dictionary = {}
var _fish_active: bool = false
var _fish_pos: Vector2 = Vector2(320.0, 360.0)
var _fish_timer: float = 0.0
var _fish_target: Node2D = null
var _fish_bite_checked: bool = false

@onready var _surface_area: Area2D = $SurfaceKillArea as Area2D
@onready var _hover_area: Area2D = $FishHoverArea as Area2D


func _ready() -> void:
	_surface_area.body_entered.connect(_on_surface_body_entered)
	_hover_area.body_exited.connect(_on_hover_body_exited)


func _physics_process(delta: float) -> void:
	_wave_time += delta
	var bodies: Array[Node2D] = _hover_area.get_overlapping_bodies()
	for body: Node2D in bodies:
		if not is_instance_valid(body):
			continue
		var id: int = body.get_instance_id()
		var t: float = float(_dwell_timers.get(id, 0.0)) + delta
		_dwell_timers[id] = t
		if t >= fish_trigger_time and not _fish_active:
			_trigger_fish_lunge(body)

	if _fish_active:
		_fish_timer += delta
		var progress: float = clampf(_fish_timer / maxf(0.1, fish_lunge_duration), 0.0, 1.0)
		var arc_y: float = sin(progress * PI) * 52.0
		_fish_pos.y = 352.0 - arc_y
		if progress >= 0.5 and not _fish_bite_checked:
			_fish_bite_checked = true
			if is_instance_valid(_fish_target) and _hover_area.overlaps_body(_fish_target):
				if _fish_target.has_method("on_water_entered"):
					_fish_target.call("on_water_entered")
		if progress >= 1.0:
			_fish_active = false
			_fish_target = null

	queue_redraw()


func _trigger_fish_lunge(target: Node2D) -> void:
	_fish_active = true
	_fish_timer = 0.0
	_fish_bite_checked = false
	_fish_target = target
	_fish_pos = Vector2(clampf(target.global_position.x, 160.0, 480.0), 352.0)
	_dwell_timers[target.get_instance_id()] = 0.0
	EventBus.hazard_triggered.emit(&"giant_fish", target, _fish_pos)


func trigger_surface_hit(body: Node2D) -> void:
	if body == null:
		return
	EventBus.hazard_triggered.emit(&"water_splash", body, body.global_position)
	if body.has_method("on_water_entered"):
		body.call("on_water_entered")


func _on_surface_body_entered(body: Node2D) -> void:
	trigger_surface_hit(body)


func _on_hover_body_exited(body: Node2D) -> void:
	if body != null:
		_dwell_timers.erase(body.get_instance_id())


func _draw() -> void:
	# Water body
	draw_rect(Rect2(0.0, 336.0, 640.0, 28.0), Color(0.07, 0.25, 0.58, 0.92))
	# Animated wave crest
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in range(33):
		var x: float = float(i) * 20.0
		var y: float = 336.0 + sin(_wave_time * 4.2 + float(i) * 0.6) * 2.5
		points.append(Vector2(x, y))
	draw_polyline(points, Color(0.35, 0.78, 1.0), 2.5)

	# Giant fish silhouette during lunge
	if _fish_active:
		draw_circle(_fish_pos, 16.0, Color(0.95, 0.36, 0.22))
		draw_circle(_fish_pos + Vector2(6.0, -4.0), 3.0, Color(1.0, 0.95, 0.8))
		draw_polygon(
			PackedVector2Array([
				_fish_pos + Vector2(-14.0, 0.0),
				_fish_pos + Vector2(-24.0, -9.0),
				_fish_pos + Vector2(-24.0, 9.0)
			]),
			PackedColorArray([Color(0.95, 0.36, 0.22), Color(0.95, 0.36, 0.22), Color(0.95, 0.36, 0.22)])
		)
