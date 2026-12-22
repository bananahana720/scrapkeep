extends SceneTree

const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Events := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("hook_stretch_test")


class Hoist extends Node3D:
	var travel := Vector3.ZERO

	func anchor_point(_point: Vector3, _from = null) -> Vector3:
		return global_position

	func anchor_velocity() -> Vector3:
		return travel


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for speed in [5, 15, 30]:
			await _wedge(hz, speed)
	Engine.physics_ticks_per_second = original
	quit(t.verdict())


func _wedge(hz: int, speed: int) -> void:
	var rig := Node3D.new()
	root.add_child(rig)
	# Pull vertically against a ledge so gravity cannot add sideways speed.
	var ledge := StaticBody3D.new()
	var face := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 1, 8)
	face.shape = box
	ledge.add_child(face)
	ledge.position.y = 1.51
	rig.add_child(ledge)
	var hook := Hoist.new()
	hook.position.y = 8.0
	hook.travel = Vector3.UP * speed
	rig.add_child(hook)
	hook.add_to_group(Augments.ANCHOR_GROUP)
	var player := Player.new()
	var events := Events.new()
	var tuning := Tuning.new()
	rig.add_child(events)
	rig.add_child(player)
	player.setup(tuning, events, Vector3.ZERO)
	player.source = Intent.Scripted.new()
	player.source.hold = {"harpoon_held": true}
	await physics_frame
	player.grapple_to(hook.position, Vector3.DOWN, hook)
	var contacts := 0
	for tick in hz:
		hook.position += hook.travel / hz
		await physics_frame
		if ledge in player.body().get_colliding_bodies():
			contacts += 1
	var label := "%d m/s at %d Hz" % [speed, hz]
	var pinned := player.shown_position()
	var stretch: float = pinned.distance_to(hook.position) - player.kit.rope
	t.check("wedged " + label, contacts > hz / 2 and player.kit.hooked and stretch >= speed - 0.5,
			"%d contacts, %.2f m stretched" % [contacts, stretch])
	ledge.collision_layer = 0
	var peak := 0.0
	for tick in roundi(hz * 0.2):
		hook.position += hook.travel / hz
		await physics_frame
		peak = maxf(peak, player.body().linear_velocity.length())
	var rise := player.shown_position().y - pinned.y
	var limit := speed + tuning.f("reel_speed")
	t.check("free and following " + label, player.kit.hooked and rise >= 0.18 * speed and peak >= speed)
	t.check("no stored launch " + label, peak <= limit + 0.001, "peak %.4f, hook plus reel %.2f" % [peak, limit])
	rig.free()
	await physics_frame
