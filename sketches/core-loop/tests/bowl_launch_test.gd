extends SceneTree

const Heavy := preload("res://src/combat/ballast_heavy.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Events := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("bowl_launch_test")


class Bowl:
	func height(_x, _z) -> float:
		return 128.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(800, 2, 800)
	shape.shape = box
	floor_body.position = Vector3(0, 127, 470)
	floor_body.add_child(shape)
	root.add_child(floor_body)
	var normal := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for speed in [14, 24, 40]:
			await _roll(hz, speed, true)
			await _roll(hz, speed, false)
	Engine.physics_ticks_per_second = normal
	floor_body.free()
	quit(t.verdict())


func _roll(hz: int, speed: int, touching: bool) -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var player := Player.new()
	var events := Events.new()
	var tuning := Tuning.new()
	arena.add_child(events)
	arena.add_child(player)
	player.setup(tuning, events, Vector3(-12, 129.2, 530))
	player.source = Intent.Scripted.new()
	player.source.hold = {"move": Vector2(0, 1)}
	tuning.set_mod("cruise", speed * 1.2 / tuning.f("cruise"))
	for tick in hz * 5:
		await physics_frame
		if player.planar_velocity().length() >= speed:
			break
	tuning.clear_mods()
	var entry := player.planar_velocity().length()
	# Seed 9 was already brushing the brake when the heavy aimed.
	# Also roll in from clear ground and wake it on first contact.
	var heavy := Heavy.new()
	var offset := Vector3(-2.6, 0.1, -1.1) if touching else Vector3(-2.59, 0.1, -2.5)
	heavy.position = player.shown_position() + offset
	arena.add_child(heavy)
	heavy.setup(player, Bowl.new(), arena, func(): return true, 1.0, {"kind": "ballast_heavy"})
	heavy.set_physics_process(touching)
	var prior := player.body().linear_velocity.length()
	var gain := 0.0
	var met := false
	var turn := 0.0
	var yaw := heavy.rotation.y
	for tick in hz:
		await physics_frame
		if not met and heavy in player.body().get_colliding_bodies():
			met = true
			heavy.set_physics_process(true)
		turn = maxf(turn, absf(angle_difference(yaw, heavy.rotation.y)))
		yaw = heavy.rotation.y
		var now := player.body().linear_velocity.length()
		gain = maxf(gain, now - prior)
		prior = now
	var detail := "entry %.3f m/s, max gain %.3f m/s, turn %.3f rad, met %s" % [entry, gain, turn, met]
	var label := "%s at %d m/s %d Hz" % ["brush" if touching else "approach", speed, hz]
	t.check("roll into the brake " + label, met and absf(entry - speed) < 0.3, detail)
	t.check("turn at warning pace " + label, turn > 0.0 and turn <= PI / (Heavy.TUG_WARN * hz) + 0.00001, detail)
	t.check("no launch " + label, gain <= Tuning.BOOST_IMPULSE, detail)
	arena.free()
	await physics_frame
