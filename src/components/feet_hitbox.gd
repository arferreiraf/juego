class_name FeetHitbox
extends Area2D

## Attacking lower Area2D that pops opposing BalloonHurtboxes and computes stomp bounce.

signal balloon_stomped(hurtbox: BalloonHurtbox, bounce_velocity: Vector2)

@export var flight_config: FlightConfig
@export var owner_entity: Node

var is_active: bool = true
var _last_victim_frame: Dictionary = {}


func _ready() -> void:
	if owner_entity == null:
		owner_entity = get_parent()
	area_entered.connect(_on_area_entered)


func get_owner_entity() -> Node:
	if owner_entity != null:
		return owner_entity
	return get_parent()


func set_active(active: bool) -> void:
	is_active = active
	set_deferred("monitoring", active)
	for child: Node in get_children():
		if child is CollisionShape2D:
			(child as CollisionShape2D).set_deferred("disabled", not active)


func try_stomp_area(area: Area2D) -> bool:
	if not is_active:
		return false
	if not (area is BalloonHurtbox):
		return false
	var hurtbox: BalloonHurtbox = area as BalloonHurtbox
	var my_owner: Node = get_owner_entity()
	var target_owner: Node = hurtbox.get_owner_entity()
	if target_owner == my_owner:
		return false

	var frame: int = int(Engine.get_physics_frames())
	var key: int = hurtbox.get_instance_id()
	if _last_victim_frame.has(key) and int(_last_victim_frame[key]) == frame:
		return false

	if not hurtbox.receive_hit(my_owner):
		return false

	_last_victim_frame[key] = frame
	var current_vel: Vector2 = Vector2.ZERO
	if my_owner is CharacterBody2D:
		current_vel = (my_owner as CharacterBody2D).velocity
	var bounce_vel: Vector2 = Vector2(current_vel.x, -140.0)
	if flight_config != null:
		bounce_vel = FlightMotor2D.compute_stomp_bounce(current_vel, flight_config)

	balloon_stomped.emit(hurtbox, bounce_vel)
	return true


func _on_area_entered(area: Area2D) -> void:
	try_stomp_area(area)
