extends "res://tests/tarn_claw_drag_test.gd"
# smoke: fixed-fps=60

# The machines Tarn's big attack tows are pulled at up to 90 m/s to a place 3 m behind the ball. They never strike the ball.
# The whole attack is played in the running game, with two heavy machines in the way that are pulled right through the ball,
# at 60, 90 and 120 Hz. It is played again with the same two held out of the ball's way from the start.
#   touch   no towed machine touches the ball, and the attack lasts as long;
#   way     the ball goes the same way at the same speed;
#   back    once let go and clear, a machine is in the ball's way again: the ball is rolled at it.
# PLANT --plant-strikes -> [90 Hz, crew: none touches it], [90 Hz, crew: the ball goes the same way at the same speed]: towed machines strike the ball. solid_watch.gd only reports then, or it would end the run at the first of them

const PackMuster := preload("res://src/combat/pack_muster.gd")

const RATES := [60, 90, 120]
const ROLL_MPS := 20.0
const REACH_M := 34.0
const AFTER_S := 1.5
const CLAW := "res://src/combat/tarn_claw.gd"
const WATCH := "res://src/movement/solid_watch.gd"
# How far ahead of the ball the nearer one stands when the attack is called, and as what.
const CASES := {"crew": [-12.0, false], "leader": [-15.0, true]}
const SAME_MPS := 0.05
const SAME_DEG := 0.2


func _initialize() -> void:
	if T.plant_active("--plant-strikes"):
		_plant(CLAW, "ctx.player.hold_ahead(enemy)", "pass")
		_plant(WATCH, "if not AppShell.headless():", "if true:")
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_t = T.new("tarn_tow_ball_test")
	_run()


func _plant(path: String, old: String, new: String) -> void:
	var script: GDScript = load(path)
	assert(script.source_code.contains(old), "the planted line is gone from %s" % path)
	script.source_code = script.source_code.replace(old, new)
	script.reload()


func _run() -> void:
	await _boot()
	for node in [_player, _combat, _claw, _combat.ultimate]:
		node.set_physics_process(true)
	var usual := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for named: String in CASES:
			await _twice("%d Hz, %s" % [hz, named], CASES[named][0], CASES[named][1])
	Engine.physics_ticks_per_second = usual
	_game.free()
	quit(_t.verdict())


func _twice(label: String, ahead: float, leads: bool) -> void:
	var bare := await _attack(ahead, leads, true)
	var towed := await _attack(ahead, leads, false)
	_t.check("%s: both machines are towed" % label, bare.towed == 2 and towed.towed == 2, "%d and %d" % [bare.towed, towed.towed])
	_t.check("%s: they are pulled through the ball" % label, towed.inside > 0, "%d steps" % towed.inside)
	_t.eq("%s: none touches it" % label, towed.touches, 0)
	_t.near("%s: the attack lasts as long" % label, towed.lasted, bare.lasted, 0.02)
	var worst := _apart(bare.way, towed.way)
	_t.check("%s: the ball goes the same way at the same speed" % label, worst[0] <= SAME_MPS and worst[1] <= SAME_DEG,
			"%.2f m/s and %.2f degrees apart, %.2f m" % worst)
	_t.check("%s: let go, they are in the ball's way again" % label, towed.back)


# The largest difference in speed, in direction and in place.
func _apart(a: Array, b: Array) -> Array:
	var out := [0.0, 0.0, 0.0]
	for i in mini(a.size(), b.size()):
		var va: Vector3 = a[i][1]
		var vb: Vector3 = b[i][1]
		out[0] = maxf(out[0], absf(va.length() - vb.length()))
		if va.length() > 1.0 and vb.length() > 1.0:
			out[1] = maxf(out[1], rad_to_deg(va.angle_to(vb)))
		out[2] = maxf(out[2], (a[i][0] as Vector3).distance_to(b[i][0]))
	return out


func _attack(ahead: float, leads: bool, out_of_the_way: bool) -> Dictionary:
	await _fresh()
	_game.run.mass = 1500.0
	_player.body().freeze = false
	_player.reset_to(SHELF, Vector3.FORWARD * ROLL_MPS)
	await physics_frame
	var machines := [_enemy("plated_brute", 0.3, ahead), _enemy("plated_brute", -0.3, ahead - 6.0)]
	if leads:
		for machine in machines:
			machine.take_rank({"kind": "plated_brute", "lead": true, "size": PackMuster.LEAD_SIZE, "share": 1.0, "nth": -1, "of": 1})
	var from: Vector3 = _player.ball_position()
	_player.abilities.ultimate_id = "redjaw_rend"
	_combat.ultimate.meter.value = 100.0
	_combat.ultimate.start({"path": "arc", "from": from, "to": from + Vector3.FORWARD * REACH_M, "target": null, "beats": 8,
		"flight": 1.6, "seconds": 2.0, "legs": [{"mode": "arc", "to": from + Vector3.FORWARD * REACH_M, "beats": 8, "seconds": 1.6, "strike": true}]})
	var out := {"towed": 0, "touches": 0, "lasted": 0.0, "inside": 0, "way": [], "back": false}
	var let_go := 0.0
	var step := 1.0 / Engine.physics_ticks_per_second
	while let_go < AFTER_S and out.way.size() < 6 * Engine.physics_ticks_per_second:
		if out_of_the_way:
			for machine in machines:
				_player.hold_ahead(machine)
		await physics_frame
		out.way.append([_player.ball_position(), _player.state.velocity])
		out.towed = maxi(out.towed, _claw.tow.size())
		if _claw.tow.any(func(machine): return not _player.exceptions.clear_of(machine)):
			out.inside += 1
		if _claw.tow.any(func(machine): return _player.touches(machine)):
			out.touches += 1
		if _combat.ultimate.active():
			out.lasted += step
		else:
			let_go += step
	if out_of_the_way:
		for machine in machines:
			_player.put_down(machine)
	else:
		out.back = await _meets(machines[0]) and await _meets(machines[1])
	return out


# Rolls the ball at it from a little way off.
func _meets(machine: Node3D) -> bool:
	machine.set_physics_process(false)
	var from := machine.global_position + Vector3.BACK * 8.0
	_player.reset_to(Vector3(from.x, _player.ball_position().y, from.z), Vector3.FORWARD * 8.0)
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		if _player.touches(machine):
			return true
	return false
