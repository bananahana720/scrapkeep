# old map: extends tarn_claw_drag_test.gd to reuse its calm flat shelf for isolated Tarn claw and ram collision checks
extends "res://tests/tarn_claw_drag_test.gd"
# smoke: fixed-fps=60

# Tarn's own moves pull, throw and leap past machines at up to 90 m/s. No machine strikes the ball while such a move has it in
# hand, or while the ball itself flies in a big attack. Each move is played in the running game at 60, 90 and 120 Hz with heavy
# machines that come right through the ball, and again with the same ones held out of the ball's way from the start.
#   touch   none touches the ball, and a big attack lasts as long;
#   way     the ball goes the same way at the same speed;
#   back    let go inside the ball, a machine makes way within a second. Then it is in the ball's way again: the ball is
#           rolled at each, with the others out of the way.
#   ram     a straight Rake Run through three machines in the middle, and through two heavy ones, one without its plate: each takes the ball's ram once
#           and no claw besides, and the ball arrives as with nobody there.
# PLANT --plant-harmless -> [90 Hz, three in the middle: each takes the ram once, and no claw], [90 Hz, two heavy ones in the middle: it tells on each]: the ball goes through them and nothing happens
# PLANT --plant-strikes -> [90 Hz, towed crew: none touches it], [90 Hz, leader brushed on the way up: none touches it], [90 Hz, leapt crew: none touches it], [90 Hz, clamped crew: none touches it]: they strike the ball. solid_watch.gd only reports then, or it would end the run at the first of them

const PackMuster := preload("res://src/combat/pack_muster.gd")

const RATES := [60, 90, 120]
const ROLL_MPS := 20.0
const REACH_M := 34.0
const AFTER_S := 1.5
const WAY_S := 1.0
const TOUGH_HP := 10000.0
const CLAW := "res://src/combat/tarn_claw.gd"
const WATCH := "res://src/movement/solid_watch.gd"
# The move, how far ahead of the ball the nearer machine stands when it is called, and whether they lead a pack.
const CASES := {
	"towed crew": ["redjaw_rend", -12.0, false],
	"towed leader": ["redjaw_rend", -15.0, true],
	"leader brushed on the way up": ["redjaw_rend", -12.0, true],
	"leapt crew": ["vice_leap", -12.0, false],
	"leapt leader": ["vice_leap", -12.0, true],
	"clamped crew": ["clamp", -6.0, false],
	"clamped leader": ["clamp", -6.0, true],
	"dragged crew": ["drag", -20.0, false],
	"dragged leader": ["drag", -10.0, true],
}
const SAME_MPS := 0.05
const SAME_DEG := 0.2


func _initialize() -> void:
	if T.plant_active("--plant-strikes"):
		_plant(CLAW, "ctx.player.hold_ahead(enemy)", "pass")
		_plant(WATCH, "if not AppShell.headless():", "if true:")
	if T.plant_active("--plant-harmless"):
		_plant(CLAW, "ctx.player.ram_passing(enemy)", "pass")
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
			await _twice("%d Hz, %s" % [hz, named], CASES[named])
		await _rake("%d Hz, three in the middle" % hz, "chaser", [-9.0, -15.0, -21.0])
		await _rake("%d Hz, two heavy ones in the middle" % hz, "plated_brute", [-12.0, -21.0])
	Engine.physics_ticks_per_second = usual
	_game.free()
	quit(_t.verdict())


func _twice(label: String, row: Array) -> void:
	var bare := await _play(row, true)
	var ran := await _play(row, false)
	_t.check("%s: it has them in hand" % label, bare.in_hand > 0 and ran.in_hand == bare.in_hand, "%d and %d" % [bare.in_hand, ran.in_hand])
	if row[0] != "drag":
		_t.check("%s: they come through the ball" % label, ran.inside > 0, "%d steps" % ran.inside)
	_t.eq("%s: none touches it" % label, ran.touches, 0)
	_t.check("%s: none takes the ram and the claw" % label, not ran.both)
	_t.near("%s: the attack lasts as long" % label, ran.lasted, bare.lasted, 0.02)
	# A thrown machine is met again later, as any other.
	var steps: int = bare.way.size() if row[0] in _claw.SET_PIECES else mini(bare.until, ran.until)
	var worst := _apart(bare.way.slice(0, steps), ran.way.slice(0, steps))
	_t.check("%s: the ball goes the same way at the same speed" % label, worst[0] <= SAME_MPS and worst[1] <= SAME_DEG,
			"%.2f m/s and %.2f degrees apart, %.2f m" % worst)
	_t.check("%s: let go, they make way" % label, ran.making_way <= WAY_S, "%.2f s" % ran.making_way)
	_t.check("%s: let go, they are in the ball's way again" % label, ran.back)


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


func _play(row: Array, out_of_the_way: bool) -> Dictionary:
	await _fresh()
	_game.run.mass = 1500.0
	_player.body().freeze = false
	_player.reset_to(SHELF, Vector3.FORWARD * ROLL_MPS)
	await physics_frame
	var power: String = row[0]
	var attack: bool = power in _claw.SET_PIECES
	var machines := [_enemy("plated_brute", 0.3, row[1])]
	if attack:
		machines.append(_enemy("plated_brute", -0.3, row[1] - 6.0))
	if row[2]:
		for machine in machines:
			machine.take_rank({"kind": "plated_brute", "lead": true, "size": PackMuster.LEAD_SIZE, "share": 1.0, "nth": -1, "of": 1})
	var stood: Array = machines.map(func(machine): return machine.global_position)
	if out_of_the_way:
		_hold_all(machines)
	if attack:
		_call_attack(power)
	elif power == "clamp":
		_claw.try_seize(machines)
	else:
		_cast(machines[0])
	var out := {"in_hand": 0, "touches": 0, "lasted": 0.0, "inside": 0, "until": 0, "making_way": 0.0, "way": [], "back": false, "both": false}
	var let_go := 0.0
	var step := 1.0 / Engine.physics_ticks_per_second
	while let_go < AFTER_S and out.way.size() < 6 * Engine.physics_ticks_per_second:
		if out_of_the_way:
			_hold_all(machines)
		var flies: bool = _combat.ultimate.phase() == "flight"
		var landed_from := _struck.size()
		await physics_frame
		if flies and _combat.ultimate.phase() == "flight":
			for machine in machines:
				var by := _struck.slice(0, landed_from).filter(func(blow): return blow[0] == machine.get_instance_id()).map(func(blow): return blow[1])
				out.both = out.both or ("ram" in by and "claw" in by)
		out.way.append([_player.ball_position(), _player.state.velocity])
		var in_hand := _in_hand()
		var goes_on: bool = _combat.ultimate.active() or not in_hand.is_empty()
		out.in_hand = maxi(out.in_hand, in_hand.size())
		if goes_on:
			out.until = out.way.size()
			out.inside += int(machines.any(func(machine): return not _player.exceptions.clear_of(machine)))
			out.touches += int(machines.any(func(machine): return _player.touches(machine)))
		else:
			let_go += step
			if machines.any(func(machine): return _player.exceptions.holding(machine)):
				out.making_way = let_go
		if _combat.ultimate.active():
			out.lasted += step
	if out_of_the_way:
		for machine in machines:
			_player.put_down(machine)
	else:
		out.back = true
		for machine in machines:
			_hold_all(machines.filter(func(other): return other != machine))
			_player.put_down(machine)
			out.back = await _meets(machine, stood[machines.find(machine)]) and out.back
	return out


func _rake(label: String, kind: String, places: Array) -> void:
	var bare := await _rake_run(kind, [])
	var ran := await _rake_run(kind, places)
	_t.eq("%s: each takes the ram once, and no claw" % label, ran.blows, places.map(func(_z): return ["ram"]))
	_t.check("%s: it tells on each" % label, ran.told, str(ran.lost))
	_t.near("%s: the run lasts as long" % label, ran.way.size(), bare.way.size(), 1)
	var steps := mini(bare.way.size(), ran.way.size())
	var worst := _apart(bare.way.slice(0, steps), ran.way.slice(0, steps))
	_t.check("%s: the ball goes the same way at the same speed" % label, worst[0] <= SAME_MPS and worst[1] <= SAME_DEG,
			"%.2f m/s and %.2f degrees apart, %.2f m" % worst)


# Up to the end of the flight: what each took from the ball and the claw, and what it lost.
func _rake_run(kind: String, places: Array) -> Dictionary:
	await _fresh()
	_game.run.mass = 1500.0
	_player.body().freeze = false
	_player.reset_to(SHELF, Vector3.FORWARD * ROLL_MPS)
	await physics_frame
	var machines: Array = places.map(func(z: float): return _enemy(kind, 0.0, z))
	for machine in machines:
		machine.hp = TOUGH_HP
	if kind == "plated_brute" and not machines.is_empty():
		machines[-1].strip_outer_plate()
	var plates: Array = machines.map(func(machine): return _plates(machine))
	_struck.clear()
	_call_attack("rake_run", "line")
	var out := {"way": [], "blows": [], "lost": [], "told": true}
	var landed_from := 0
	while _combat.ultimate.phase() in ["windup", "flight"] and out.way.size() < 6 * Engine.physics_ticks_per_second:
		landed_from = _struck.size()
		await physics_frame
		out.way.append([_player.ball_position(), _player.state.velocity])
	# The last step is the landing, a blow of its own on all who stand there.
	_struck.resize(landed_from)
	for i in machines.size():
		var mine := _hits(machines[i]).map(func(row): return row[1]).filter(func(by): return by in ["ram", "claw"])
		out.blows.append(mine)
		out.lost.append([TOUGH_HP - machines[i].hp, plates[i] - _plates(machines[i])])
		out.told = out.told and (machines[i].hp < TOUGH_HP or _plates(machines[i]) < plates[i])
	return out


func _hold_all(machines: Array) -> void:
	for machine in machines:
		_player.hold_ahead(machine)


func _call_attack(id: String, path := "arc") -> void:
	var from: Vector3 = _player.ball_position()
	var to := from + Vector3.FORWARD * REACH_M
	_player.abilities.ultimate_id = id
	_combat.ultimate.meter.value = 100.0
	_combat.ultimate.start({"path": path, "from": from, "to": to, "target": null, "beats": 8, "flight": 1.6, "seconds": 2.0,
		"legs": [{"mode": path, "to": to, "beats": 8, "seconds": 1.6, "strike": true}]})


func _in_hand() -> Array:
	var out: Array = _claw.tow.duplicate()
	for hurl in _claw.hurls + _claw.clamp_hurls:
		out.append(hurl["enemy"])
	for held in [_claw.seized.get("enemy"), _claw.drag.get("target")]:
		if held != null:
			out.append(held)
	return out


# Puts it back where it stood on the open floor, away from what the map has around, and rolls the ball at it from a little way off.
func _meets(machine: Node3D, stood: Vector3) -> bool:
	machine.set_physics_process(false)
	machine.global_position = stood
	var from := machine.global_position + Vector3.BACK * 8.0
	_player.reset_to(Vector3(from.x, _player.ball_position().y, from.z), Vector3.FORWARD * 8.0)
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		if _player.touches(machine):
			return true
	return false


# The first blow on a heavy one breaks its outer plate, the next goes through.
func _plates(machine: Node3D) -> int:
	return machine.plates if "plates" in machine else 0
