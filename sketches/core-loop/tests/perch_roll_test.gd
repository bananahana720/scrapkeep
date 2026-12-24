extends SceneTree

const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Events := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Mind := preload("res://src/combat/warden_mind.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("perch_roll_test")


class Hand extends Node:
	var home := Vector3(0, 30, 0)
	var target
	var hits := 0
	var landed_attack := ""
	var landed: Array[String] = []

	func chunks_left() -> int:
		return 3

	func height(_x, _z) -> float:
		return 0.0

	func deal_big_hit(_shove) -> void:
		hits += 1
		landed.append(landed_attack)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(800, 2, 800)
	shape.shape = box
	floor_body.position.y = -1.0
	floor_body.add_child(shape)
	root.add_child(floor_body)
	var normal := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for speed in [14, 20, 24, 28]:
			for key in ["straight", "turn", "brake", "jump"]:
				await _dodge(hz, speed, key)
	Engine.physics_ticks_per_second = normal
	floor_body.free()
	quit(t.verdict())


func _dodge(hz: int, speed: int, key: String) -> void:
	var player := Player.new()
	var events := Events.new()
	var tuning := Tuning.new()
	# Accelerate on the run-up. Restore stock handling before commitment.
	tuning.set_value("cruise", speed * 1.2)
	root.add_child(events)
	root.add_child(player)
	player.setup(tuning, events, Vector3(58, 1.2, 5))
	player.source = Intent.Scripted.new()
	player.source.hold = {"move": Vector2(0, 1)}
	for tick in hz * 4:
		await physics_frame
		if player.planar_velocity().length() >= speed:
			break
	tuning.reset()
	var speed_in := player.planar_velocity()
	var hand := Hand.new()
	hand.target = player
	var mind := Mind.new()
	var point := mind.aim(hand)
	var ring := Telegraph.ring(root, hand, Threat.Type.INSTANT, point, Mind.MARK_M, 3.0)
	for tick in ceili(hz * Mind.MARK_S):
		if tick == roundi(0.18 * hz):
			match key:
				"turn":
					player.source.hold = {"move": Vector2.RIGHT}
				"brake":
					player.source.hold = {"brake_held": true}
		if key == "jump" and tick == roundi((Mind.MARK_S - 0.48) * hz):
			player.source.press = {"jump_pressed": true}
		await physics_frame
	var end := player.shown_position()
	var flat := Vector2(end.x - point.x, end.z - point.z).length()
	print("DRIVE %d %d %s actual=%.2f delta=%.2f height=%.2f" % [hz, speed, key, speed_in.length(), flat, end.y])
	mind.strike_ground(hand, ring)
	t.check("roll %s at %d m/s %d Hz" % [key, speed, hz], absf(speed_in.length() - speed) < 0.3 \
			and hand.hits == (1 if key == "straight" else 0) and hand.landed.all(func(attack): return attack == "pulse"))
	ring.free()
	hand.free()
	player.free()
	events.free()
	await physics_frame
