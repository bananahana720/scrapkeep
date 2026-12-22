extends SceneTree

const T := preload("res://tests/support/t.gd")
const Warden := preload("res://src/combat/warden.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const IsleRig := preload("res://src/world/park/isle_rig.gd")

class Bowl:
	func height(_x: float, _z: float) -> float:
		return 46.0

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		out.resize(points.size())
		out.fill(46.0)
		return out

var t := T.new("island_moorings_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	physics_interpolation = false
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _pass(hz)
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _pass(hz: int) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var island := Node3D.new()
	island.position = Vector3(0, 200, 520)
	world.add_child(island)
	var rig = IsleRig.attach(island)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(360, 2, 360)
	shape.shape = box
	deck.add_child(shape)
	world.add_child(deck)
	deck.position = Vector3(0, 45, 520)
	var still := deck.global_transform
	var player := Player.new()
	var events := Events.new()
	world.add_child(events)
	world.add_child(player)
	player.source = Intent.Scripted.new()
	player.setup(Tuning.new(), events, Vector3(0, 47, 450))
	player.kit.open_sky = true
	var hand := Warden.new()
	world.add_child(hand)
	hand.setup(player, Bowl.new(), world, Callable(), 1.0, {"stage": 5, "family": "mind",
			"park_landmark": true, "harpoon_anchor": true, "mounting": "under_island", "anchor": [0, 66, 520]})
	await physics_frame
	await physics_frame
	var driver = hand.mount_driver
	if not t.check("park uses the braid fight", driver is Islands):
		world.free()
		return
	hand.apply_posture_hit({"gain": 999.0, "shatter": true, "dealt": hand.max_hp})
	hand.take_damage(hand.max_hp)
	t.eq("a closed eye cannot be skipped", hand.chunks_left(), 3)
	var roll := Vector3.BACK * 24.0
	for i in 3:
		if i == 1:
			var foot: Vector3 = Islands.FEET[i] + Vector3.UP
			player.reset_to(foot, roll)
			for tick in 5:
				await physics_frame
			t.check("one pass takes one tooth", driver.turns == 1 and not driver.open)
			player.reset_to(foot - Vector3.BACK * 25.0, roll)
			await physics_frame
			await physics_frame
			player.reset_to(foot, roll)
		else:
			player.reset_to(Islands.slice_at(i, 85.0), roll)
		for tick in 3:
			await physics_frame
		t.check("rope %d exposes the eye at %d Hz" % [i + 1, hz], driver.open)
		for tick in hz:
			await physics_frame
		t.check("bowl stays still while island tilts", deck.global_transform == still and rig.tilt_deg > 0.0)
		player.reset_to(hand.global_position, roll)
		for tick in 3:
			await physics_frame
		t.eq("one contact per rope", driver.cleared, i + 1)
		t.check("contact keeps the roll", player.state.velocity.dot(roll.normalized()) > 20.0)
	player.reset_to(Vector3(-55, 47, 520))
	for tick in hz * 7:
		await physics_frame
	t.check("released hand leaves the stage", not is_instance_valid(hand))
	t.check("stationary deck after release", deck.global_transform == still)
	t.near("keel meets the road", rig.tip_point().y, 52.0, 0.1)
	t.check("road has a collision surface", island.get_node_or_null("KeelRoad") is StaticBody3D)
	world.free()
	await physics_frame
