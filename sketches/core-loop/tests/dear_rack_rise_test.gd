# smoke: fixed-fps=60 timeout=2400s (the parks with a dear piece, about 350 s each and as long again for a river; --park=N runs one park, --courses=free or river one kind of course; roll-on seconds are counted in physics ticks)
# PLANT --plant-for-sale-at-once
# PLANT --plant-key-swapped
extends SceneTree

# The dear piece hangs with the free gates while the ball still flies on from the win. In each park with one, the
# Warden breaks for real once, to learn how long after the win the piece hangs. Then the ball leaves the Warden's
# body in eight headings at 15, 25 and 40 m/s: straight on, turning hard left or right, or thrown up by the
# Warden's lift with no hand on the stick. It flies on for as long as the break takes to hang the piece, then
# 1.5 s more, and must not buy it. One kind also runs at 90 and 120 Hz. In a park whose break sends the ball down a
# river, the same courses run again with the Warden breaking for real each time, so the river carries the ball as it
# carries a player's. Rows count per kind of course, with the nearest pass. A piece with a price is bought with the use
# key, so these balls press it all the time they are near the piece. Then a ball comes for the piece once it is for
# sale: rolling through it costs nothing, and the key pressed at its first hit buys it. Last, a ball that rolls right under the piece as it hangs, at the speed the
# Dam's course once bought it at, neither buys it with the key nor slows.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const RingRows := preload("res://src/core/ring_rows.gd")
const Warden := preload("res://src/combat/warden.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const STAGES := [1, 2, 3, 4, 5, 6]
const SPEEDS := [15.0, 25.0, 40.0]
const RATES := [60, 90, 120]
const HEADINGS := 8
const KINDS := ["straight on", "turning left", "turning right", "thrown up"]
# The other clocks run every heading of this kind at this speed.
const CLOCK_KIND := "turning left"
const CLOCK_SPEED := 25.0
const TURN_STICK := 0.7
const ROLL_ON_S := 1.5
const LIFT := 1.05
const SPARE_COGS := 500
const BREAK_WAIT_S := 6.0
# A ball that comes for the piece starts this far in front of it, this fast, this long after it hung.
const PURPOSE_M := 14.0
const PURPOSE_SPEED := 15.0
const PURPOSE_WAIT_S := 1.5
const PURPOSE_S := 2.5
# A ball that passes the piece as it hangs starts this far in front of it, this fast, and must pass within this much
# of its place; this far past it, it has kept its speed.
const PASS_M := 6.0
const PASS_SPEED := 14.0
const PASS_UNDER_M := 1.0
const PASS_CLEAR_M := 3.0
# The ball leaves the Warden just outside its body.
const OUT_M := Warden.RADIUS + Tuning.RADIUS + 0.6

var _t := T.new("dear_rack_rise_test")
var _game
var _build
var _source := Intent.Scripted.new()
var _rows: Array[String] = []
var _open_state := ""
var _stages: Array = STAGES
var _courses := ["free", "river"]


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--park="):
			_stages = [int(arg.substr(7))]
		if arg.begins_with("--courses="):
			_courses = [arg.substr(10)]
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	await _frames(2)
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_build = _game.ctx.build
	await _frames(3)
	_open_state = _game.flow.state_name()
	for stage in _stages:
		await _park(stage)
	for row in _rows:
		print(row)
	Engine.physics_ticks_per_second = RATES[0]
	quit(_t.verdict())


func _park(stage: int) -> void:
	Engine.physics_ticks_per_second = RATES[0]
	await _enter(stage)
	var name: String = _game.ctx.terrain.map().title
	if not _t.check("%s is built" % name, _game.run.stage == stage and _game.ctx.terrain.is_ready(stage)):
		return
	if RingRows.dear_price(stage) <= 0 or _game.ctx.stages.is_world_last(stage):
		return
	# The Warden stands on the beacon; with the park kept calm none is spawned.
	var home: Vector3 = _game.ctx.terrain.beacon_point(stage)
	var hang_s: float = await _real_break(name, home)
	if not _t.check("%s: the Warden breaks and the piece hangs" % name, hang_s >= 0.0):
		return
	var rides: bool = _game.flow.riding_exit()
	for courses in _courses:
		if courses == "free" or rides:
			await _count(stage, "%s%s" % [name, " down the river" if courses == "river" else ""], home, hang_s, courses == "river")
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		var held: Array = _game.run.parts.duplicate()
		for key: bool in [false, true]:
			await _on_purpose("%s at %d Hz" % [name, hz], stage, home, key)
			_give_back(held)
		await _passing("%s at %d Hz" % [name, hz], stage, home)
		_give_back(held)
	Engine.physics_ticks_per_second = RATES[0]


# Every course of every kind; `river` lets the Warden break for real each time.
func _count(stage: int, name: String, home: Vector3, hang_s: float, river: bool) -> void:
	for kind in KINDS:
		var bought: Array[String] = []
		var cases := 0
		var near := INF
		var near_speed := 0.0
		for r in RATES.size():
			if r > 0 and kind != CLOCK_KIND:
				continue
			Engine.physics_ticks_per_second = RATES[r]
			for speed in SPEEDS:
				if r > 0 and speed != CLOCK_SPEED:
					continue
				for k in HEADINGS:
					var heading := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / HEADINGS)
					await _enter(stage)
					var label := "%s %dHz %.0fm/s heading %d deg, %s" % [name, RATES[r], speed, roundi(360.0 * k / HEADINGS), kind]
					var got: Dictionary = await _fly_on(label, home, heading, speed, kind, hang_s, river)
					if got.is_empty():
						continue
					cases += 1
					if got["paid"] >= 0.0:
						bought.append("%.0f m/s %d deg %dHz, %.2f s after it hung %.0f m off" % [got["paid"], roundi(360.0 * k / HEADINGS), RATES[r],
							got["after_s"], got["off"]])
					if got["near"] < near:
						near = got["near"]
						near_speed = got["near_speed"]
		_rows.append("%s, %s: bought the dear piece in %d of %d courses%s; nearest pass %.1f m at %.0f m/s" % [name, kind, bought.size(), cases,
			" (%s)" % ", ".join(PackedStringArray(bought)) if not bought.is_empty() else "", near, near_speed])
	Engine.physics_ticks_per_second = RATES[0]


# Once the piece is for sale, a ball rolls straight at it at 15 m/s. One press of the use key the first time it comes
# within reach buys it; without the key it rolls through and keeps its cogs.
func _on_purpose(name: String, stage: int, home: Vector3, key: bool) -> void:
	await _enter(stage)
	_build.racks.clear()
	_build.gates.close()
	_place_ball(home, Vector3.ZERO, {})
	await _ticks(1)
	_rise()
	var rack = _dear()
	_build.gates.close()
	if not _t.check("%s: a dear piece hangs for a ball that comes for it" % name, rack != null):
		return
	var hz := Engine.physics_ticks_per_second
	var facing: Vector3 = -rack.global_basis.z
	var at: Vector3 = rack.hooks[0].at()
	var start := Vector3(at.x, 0.0, at.z) - facing * PURPOSE_M
	# A rack counts its wait only while a ball is within HookRacks.BUILD_M of it, as one that rolls back for the piece
	# is long before it gets there: the ball waits in front of the piece, out of its reach, until it is for sale.
	_game.run.cogs = rack.price(rack.hooks[0].ware) + SPARE_COGS
	_place_ball(start, Vector3.ZERO, {})
	await _ticks(roundi((HookRacks.HOIST_S + PURPOSE_WAIT_S) * hz))
	if not _t.check("%s: the piece is for sale once a ball has waited in front of it" % name, rack.hooks[0].open,
			"still %.2f s to wait" % rack.hooks[0].wait):
		return
	_place_ball(start, facing * PURPOSE_SPEED, {"move": Vector2(0.0, 1.0)})
	var purse: int = _game.run.cogs
	var presses := key != T.plant_active("--plant-key-swapped")
	var first := -1
	var paid := -1
	var told := ""
	for i in roundi(PURPOSE_S * hz):
		await physics_frame
		var ball: Vector3 = _game.player.shown_position()
		if first < 0 and (rack.purchases > 0 or ball.distance_to(rack.hooks[0].at()) <= Tuning.RADIUS + HookRacks.PART_REACH):
			first = i
			if presses:
				_source.press["mount_pressed"] = true
		if rack.purchases > 0:
			paid = i
			break
		if first >= 0 and i == first + 1:
			@warning_ignore("unsafe_method_access")
			told = "the key is on %s, taken by something else %s, open %s, state %s, %d cogs, ball %s, piece %s" % [_build.racks.on_the_key(),
				_build.racks.key_busy, rack.hooks[0].open, _game.flow.state_name(), _game.run.cogs, ball, rack.hooks[0].at()]
	if not key:
		@warning_ignore("return_value_discarded")
		_t.check("%s: a ball that rolls through the piece without the key pays nothing" % name, first >= 0 and paid < 0 and _game.run.cogs >= purse,
			"came within reach at tick %d, bought at tick %d" % [first, paid])
		return
	@warning_ignore("return_value_discarded")
	_t.check("%s: a ball that comes for the piece once it is for sale buys it with the key at the first hit" % name, paid >= 0 and paid <= first + 1,
		"came within reach at tick %d, bought at tick %d; a tick after the press: %s" % [first, paid, told])


# The piece still waits, high, when it has just hung: a ball that rolls through its place then goes under it untouched.
func _passing(name: String, stage: int, home: Vector3) -> void:
	await _enter(stage)
	_build.racks.clear()
	_build.gates.close()
	_place_ball(home, Vector3.ZERO, {})
	await _ticks(1)
	_rise()
	var rack = _dear()
	_build.gates.close()
	if not _t.check("%s: a dear piece hangs for a ball that passes it" % name, rack != null):
		return
	if T.plant_active("--plant-for-sale-at-once"):
		rack.hooks[0].wait = 0.0
		rack.hooks[0].hoist = 0.0
	_game.run.cogs = rack.price(rack.hooks[0].ware) + SPARE_COGS
	var facing: Vector3 = -rack.global_basis.z
	var spot: Vector3 = rack.hooks[0].at()
	spot.y = 0.0
	_place_ball(spot - facing * PASS_M, facing * PASS_SPEED, {"move": Vector2(0.0, 1.0)})
	var under := INF
	var before := -1.0
	var after := -1.0
	for i in roundi(ROLL_ON_S * Engine.physics_ticks_per_second):
		# Pressed until it is past the place. A second later the piece is for sale, also to a ball that still rolls near.
		if after < 0.0:
			_press_near(rack)
		await physics_frame
		if not is_instance_valid(rack) or rack.purchases > 0:
			break
		var ball: Vector3 = _game.player.shown_position()
		var along := (ball - spot).dot(facing)
		under = minf(under, _flat(spot, ball))
		if before < 0.0 and along >= -PASS_CLEAR_M:
			before = _game.player.planar_velocity().length()
		if after < 0.0 and along >= PASS_CLEAR_M:
			after = _game.player.planar_velocity().length()
	var bought: bool = is_instance_valid(rack) and rack.purchases > 0
	_t.check("%s: a ball that rolls under the piece as it hangs passes its place" % name, bought or under <= PASS_UNDER_M,
		"nearest %.1f m" % under)
	_t.check("%s: and does not buy it" % name, not bought)
	_t.check("%s: and rolls on unslowed" % name, bought or before > 0.0 and after >= before * 0.95,
		"%.1f m/s before it, %.1f m/s past it" % [before, after])


# The Warden breaks for real with the ball leaving it: seconds until the piece hangs, or -1 if none does.
func _real_break(name: String, home: Vector3) -> float:
	_build.racks.clear()
	_build.gates.close()
	_place_ball(home + Vector3.FORWARD * OUT_M, Vector3.FORWARD * CLOCK_SPEED, {"move": Vector2(0.0, 1.0)})
	await _ticks(1)
	_game.flow.unseal()
	var hz := Engine.physics_ticks_per_second
	var waited := 0
	while _dear() == null and waited < BREAK_WAIT_S * hz:
		await physics_frame
		waited += 1
	var rack = _dear()
	if rack == null:
		return -1.0
	var hang_s := float(waited) / hz
	_rows.append("%s: the piece hangs %.2f s after the win, %.0f m from the Warden" % [name, hang_s, _flat(rack.hooks[0].at(), home)])
	return hang_s


# The ball flies on from the Warden; the piece hangs `hang_s` later, or as the break hangs it when `river`. The ball's
# speed when it paid, or -1, how long after the piece hung and how far off the ball was then, and its nearest pass.
func _fly_on(label: String, home: Vector3, heading: Vector3, speed: float, kind: String, hang_s: float, river: bool) -> Dictionary:
	_build.racks.clear()
	_build.gates.close()
	var velocity := heading * speed
	var hold := {"move": Vector2(0.0, 1.0)}
	match kind:
		"turning left":
			hold = {"move": Vector2(-TURN_STICK, TURN_STICK)}
		"turning right":
			hold = {"move": Vector2(TURN_STICK, TURN_STICK)}
		"thrown up":
			velocity += Vector3.UP * Warden.PULSE_LIFT
			hold = {}
	_place_ball(home + heading * OUT_M, velocity, hold)
	var hz := Engine.physics_ticks_per_second
	if river:
		await _ticks(1)
		_game.flow.unseal()
		for i in roundi(BREAK_WAIT_S * hz):
			if _dear() != null:
				break
			await physics_frame
	else:
		for i in roundi(hang_s * hz) + 1:
			await physics_frame
		_rise()
	var rack = _dear()
	if not river:
		_build.gates.close()
	if not _t.check("%s: a dear piece hangs" % label, rack != null):
		return {}
	if T.plant_active("--plant-for-sale-at-once"):
		rack.hooks[0].wait = 0.0
		rack.hooks[0].hoist = 0.0
	_game.run.cogs = rack.price(rack.hooks[0].ware) + SPARE_COGS
	var off := _flat(rack.hooks[0].at(), _game.player.shown_position())
	var after_s := -1.0
	var paid := -1.0
	var near := INF
	var near_speed := 0.0
	for i in roundi(ROLL_ON_S * hz):
		var was: float = _game.player.planar_velocity().length()
		var at: Vector3 = rack.hooks[0].at()
		_press_near(rack)
		await physics_frame
		if not is_instance_valid(rack):
			break
		if rack.purchases > 0:
			paid = maxf(was, _game.player.planar_velocity().length())
			after_s = float(i + 1) / hz
			break
		var gap := _flat(at, _game.player.shown_position())
		if gap < near:
			near = gap
			near_speed = _game.player.planar_velocity().length()
	_t.check("%s: nothing bought while flying on" % label, paid < 0.0, "paid at %.1f m/s" % paid)
	return {"paid": paid, "after_s": after_s, "off": off, "near": 0.0 if paid >= 0.0 else near, "near_speed": paid if paid >= 0.0 else near_speed}


# Into the park before its Warden breaks, again whenever a break or a gate moved the flow on.
func _enter(stage: int) -> void:
	var settled: bool = _game.run.stage == stage and _game.flow.state_name() == _open_state and not _build.gate_taken()
	if not settled:
		_game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	for i in 600:
		if _game.run.stage == stage and _game.ctx.terrain.is_ready(stage):
			break
		await physics_frame
	if not settled:
		await _ticks(3)
		_open_state = _game.flow.state_name()


# A run hangs a dear piece only while it lacks one of the world's relics: what a check bought is handed back, so the
# next clock finds a piece to hang as the first did.
func _give_back(held: Array) -> void:
	for id in _game.run.parts.duplicate():
		if not held.has(id):
			_game.run.remove_part(id)


# The use key, as long as the ball is where the key could buy the piece. Farther off it would do something else.
func _press_near(rack: Variant) -> void:
	@warning_ignore("unsafe_method_access")
	if _flat(rack.hooks[0].at(), _game.player.shown_position()) <= HookRacks.BUY_KEEP_M:
		_source.press["mount_pressed"] = true


func _rise() -> void:
	_game.ctx.events.flow_changed.emit("gates")


func _dear():
	for rack in _build.racks.racks:
		if is_instance_valid(rack) and rack.kind == HookRacks.Ware.Kind.DEAR:
			return rack
	return null


func _place_ball(at: Vector3, velocity: Vector3, hold: Dictionary) -> void:
	var foot: Vector3 = _game.ctx.terrain.drop_point(at.x, at.z, LIFT)
	_game.player.reset_to(foot, velocity)
	_game.player.body().global_position = foot
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	_game.camera.snap(flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD)
	_source.hold = hold


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
