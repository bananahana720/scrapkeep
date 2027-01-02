# smoke: timeout=240s
extends SceneTree

# Every kind of machine that lets the ball pass is solid again once it is clear of the ball, whatever way it moves and
# whoever let it pass: a jump past the ball, a claw that carried it, or a step so fast that it is far off a tick later.
# It is never solid while the ball is still inside it. In the first park, at 60, 90 and 120 Hz.
# --plant=forget holds each one without an end: every kind must then be named.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Roster := preload("res://src/combat/roster.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const T := preload("res://tests/support/t.gd")

const WAYS := ["jumped", "carried", "gone far"]
# Not in the roster's rows, or without a script there.
const ALSO := ["crew_fitter", "chaser", "lobber", "miniboss", "warden", "vault"]
const KINDS := 37
const FAR := Vector3(0.0, 60.0, 0.0)
const INSIDE_S := 0.15
const BACK_S := 1.0

var t := T.new("passed_is_solid_again_test")
var game
var _plant := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_plant = T.plant_active("--plant=forget")
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	for i in 5:
		await physics_frame
	var at: Vector3 = game.player.ball_position() + Vector3.UP * 0.2
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		var tried := {}
		var early := {}
		var never := {}
		for way in WAYS:
			never[way] = []
			early[way] = []
		for kind: String in _kinds():
			for way in WAYS:
				var seen := await _passes(kind, way, at, hz)
				if seen.is_empty():
					continue
				tried[kind] = true
				if seen["early"] > 0:
					early[way].append(kind)
				if not seen["back"]:
					never[way].append(kind)
		print("TRIED %d Hz: %d %s" % [hz, tried.size(), tried.keys()])
		t.check("%d Hz: every kind is tried" % hz, tried.size() >= KINDS, str(tried.size()))
		for way in WAYS:
			t.check("%d Hz, %s: none is solid while the ball is in it" % [hz, way], early[way].is_empty(), str(early[way]))
			t.check("%d Hz, %s: each is solid again once clear" % [hz, way], never[way].is_empty(), str(never[way]))
	Engine.physics_ticks_per_second = original
	game.free()
	quit(t.verdict())


func _kinds() -> Array:
	var out: Array = Fleet.SCRIPTS.keys() + Fleet.LAZY_SCRIPTS.keys()
	for kind in Roster.ROWS.keys().filter(func(row): return Roster.ROWS[row].has("script")) + ALSO:
		if not kind in out:
			out.append(kind)
	return out


func _passes(kind: String, way: String, at: Vector3, hz: int) -> Dictionary:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var player = game.player
	player.set_frozen(true)
	player.reset_to(at)
	var machine = game.combat.spawn_enemy(kind, at + Vector3(7.0, 1.3, 0.0))
	if not is_instance_valid(machine) or not machine.has_method("steps_off_ball"):
		return {}
	if "hp" in machine:
		machine.hp = 1.0e7
	for i in 3:
		await physics_frame
	var inside := at + Vector3(0.3, 0.2, 0.0)
	match way:
		"jumped":
			machine.global_position = inside
			machine.steps_off_ball()
		"carried":
			machine.ride_past_ball(true)
			machine.global_position = inside
			await physics_frame
			machine.ride_past_ball(false)
		"gone far":
			machine.global_position = inside
			player.exceptions.lend(machine)
	if _plant:
		player.exceptions.hold(machine)
	var early := 0
	for i in ceili(INSIDE_S * hz) if way != "gone far" else 0:
		await physics_frame
		if is_instance_valid(machine) and machine.collision_layer != 0 and not player.exceptions.holding(machine) and player.exceptions.way_out_of(machine) != Vector3.ZERO:
			early += 1
	player.reset_to(at + FAR)
	for i in ceili(BACK_S * hz):
		await physics_frame
		if not is_instance_valid(machine):
			return {}
		if not player.exceptions.holding(machine):
			return {"early": early, "back": true}
	return {"early": early, "back": false}
