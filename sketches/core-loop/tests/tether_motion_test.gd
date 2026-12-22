# Real Jolt ball, scripted controls, moving anchor and a flat sheet bed.
extends SceneTree

const Augments := preload("res://src/movement/augments.gd")
const Kit := preload("res://src/movement/augment_kit.gd")
const Rigid := preload("res://src/movement/rigid_ball.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Reactor := preload("res://src/combat/warden_reactor.gd")
const T := preload("res://tests/support/t.gd")


class Pilot:
	var state := BallState.new()
	var kit := Kit.new()
	var tuning := Tuning.new()
	var rigid := Rigid.new()

	func start(world: Node, point: Vector3, incoming: Vector3) -> void:
		rigid.intent = Intent.new()
		rigid.kit = kit
		rigid.setup(tuning, state)
		world.add_child(rigid)
		rigid.set_active(true)
		rigid.teleport(point, incoming)
		rigid.linear_velocity = incoming

	func body():
		return rigid

	func ball_position() -> Vector3:
		return rigid.global_position

	func add_external_accel(accel: Vector3) -> void:
		rigid.external_accel += accel

	func add_velocity(push: Vector3) -> void:
		rigid.add_velocity(push)


class Floor:
	func height(_x: float, _z: float) -> float:
		return 15.0


class Hand extends Node3D:
	const FAMILY_POINT_RADIUS := 1.3
	var spec := {}
	var posture := Reactor.DamPosture.new({})

	func posture_model():
		return posture

	var family := "reactor"
	var mounting := "dam_face"
	var home := Vector3(0, 16.6, 0)
	var terrain := Floor.new()
	var target := Pilot.new()
	var fleet = null
	var radius := 2.8
	var carry := Vector3.ZERO

	func family_point_at() -> Vector3:
		return home + Vector3.UP * 5.2

	func is_charging() -> bool:
		return false

	func anchor_point(_at: Vector3, _from = null) -> Vector3:
		return global_position

	func anchor_velocity() -> Vector3:
		return carry


var t := T.new("tether_motion_test")
var completed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		await _sling(hz)
		await _swing(hz)
		var dry := await _ride(hz, false, true)
		for landmark in [false, true]:
			var wet := await _ride(hz, true, true, landmark)
			t.near("no extra lift during a haul at %d Hz (landmark %s)" % [hz, landmark], wet, dry, 0.05)
			await _ride(hz, true, false, landmark)
	Engine.physics_ticks_per_second = original
	t.eq("all live tether cases completed", completed, 21)
	quit(t.verdict())


func _sling(hz: int) -> void:
	var hand := Hand.new()
	root.add_child(hand)
	hand.add_to_group(Augments.ANCHOR_GROUP)
	var p := hand.target
	var k := p.kit
	var wall := StaticBody3D.new()
	var face := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 8, 8)
	face.shape = box
	wall.add_child(face)
	wall.position = Vector3.RIGHT * (Augments.MOUNT_OFFSET + 0.5)
	root.add_child(wall)
	hand.global_position = Vector3.FORWARD * 24.0
	p.start(root, Vector3.ZERO, Vector3.FORWARD * 24.0)
	k.set_on(Augments.PYLON, true)
	Augments.attach(k, Vector3.ZERO, hand.global_position, Vector3.ZERO, hand)
	p.rigid.intent.mount_pressed = true
	await physics_frame
	p.rigid.intent.mount_pressed = false
	p.rigid.intent.jump_held = true
	p.state.jump_buffer = Tuning.JUMP_BUFFER
	hand.carry = Vector3.FORWARD * 20.0
	for i in roundi(hz * 0.5):
		hand.global_position += hand.carry / hz
		await physics_frame
	var primed: bool = k.mounted and k.hooked and k.slingshot.charging and p.rigid.get_contact_count() == 0
	var events := []
	p.rigid.pylon_ejected.connect(func(v: Vector3): events.append(v))
	p.rigid.intent.jump_held = false
	hand.global_position += hand.carry / hz
	await physics_frame
	var launch: Vector3 = events[0] if events.size() == 1 else Vector3.ZERO
	t.check("plant against a wall, charge and release on a moving line at %d Hz" % hz,
		primed and k.hooked and not k.mounted and launch.length() > 0.0)
	t.check("the anchor's travel while pinned does not add a second launch at %d Hz" % hz,
		launch.distance_to(p.rigid.linear_velocity) < 0.05, "ejection %s, body %s" % [launch, p.rigid.linear_velocity])
	p.rigid.free()
	wall.free()
	hand.free()
	completed += 1


func _swing(hz: int) -> void:
	var hand := Hand.new()
	root.add_child(hand)
	hand.add_to_group(Augments.ANCHOR_GROUP)
	var p := hand.target
	var across := Vector3.RIGHT * 10.0
	p.start(root, Vector3.ZERO, across)
	hand.global_position = Vector3.FORWARD * 24.0
	Augments.attach(p.kit, Vector3.ZERO, hand.global_position, Vector3.ZERO, hand)
	hand.carry = Vector3.FORWARD * 12.0
	hand.global_position += hand.carry / hz
	await physics_frame
	var v := p.rigid.linear_velocity
	var toward := (p.kit.anchor - p.ball_position()).normalized()
	var side := toward.cross(Vector3.UP)
	t.check("a free swing keeps sideways momentum and still follows the taut line at %d Hz" % hz,
		p.kit.hooked and v.dot(toward) > hand.carry.dot(toward) and absf((v - across).dot(side)) < 0.05, str(v))
	p.rigid.free()
	hand.free()
	completed += 1


func _ride(hz: int, wet: bool, smash: bool, landmark := false) -> float:
	var hand := Hand.new()
	hand.spec.park_landmark = landmark
	root.add_child(hand)
	hand.global_position = hand.home
	var p := hand.target
	var driver := Reactor.new()
	driver.sheet_dir = Vector3.FORWARD
	driver.sheet_left = Reactor.SHEET_SECONDS if wet else 0.0
	var origin := Vector3(0.0, 16.0, -18.8)
	var entry := Vector3.BACK * p.tuning.f("harpoon_smash_speed")
	p.start(root, origin, entry)
	if smash:
		Augments.attach(p.kit, origin, hand.global_position, Vector3.ZERO, hand)
		Augments.commit_smash(p.kit, p.tuning, entry)
	var peak := 0.0
	var top := -INF
	var clear := true
	var committed: bool = Augments.landing_body(p.kit) == hand
	for i in ceili(hz * 0.27):
		driver.step(hand, 1.0 / hz)
		await physics_frame
		peak = maxf(peak, p.rigid.linear_velocity.length())
		top = maxf(top, p.ball_position().y)
		clear = clear and p.rigid.get_contact_count() == 0
	t.check("live sheet=%s haul=%s landmark=%s at %d Hz" % [wet, smash, landmark, hz],
		clear and committed == smash and peak >= entry.length() - 0.05 and (driver.rides == 1 if wet and not smash else driver.rides == 0),
		"rides=%d, peak=%.2f, top=%.2f" % [driver.rides, peak, top])
	if not smash:
		var min_y := hand.home.y + 0.5 if landmark else hand.family_point_at().y + Reactor.RIDE_TOP_MARGIN
		t.check("the free sheet still lifts at %d Hz (landmark %s)" % [hz, landmark],
			top > min_y, "highest %.3f m" % top)
	p.rigid.free()
	hand.free()
	completed += 1
	return peak
