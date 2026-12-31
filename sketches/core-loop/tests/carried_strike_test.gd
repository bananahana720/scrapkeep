# smoke: fixed-fps=90
extends SceneTree

# PLANT --plant-heavier-bolt -> [same rolling path at 60]
# PLANT --plant-needle-late -> [at 60 m/s it is in the ground before the ball is there, 60 Hz]

const Strike := preload("res://src/world/events/carried_strike.gd")
const Field := preload("res://src/world/events/strike_field.gd")
const Natural := preload("res://src/world/events/natural.gd")
const Machines := preload("res://src/world/contraptions.gd")
const Pieces := preload("res://src/world/destructibles.gd")
const Events := preload("res://src/core/game_events.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var t: T


class Park:
	var contraptions: Array

	func _init(row: Dictionary) -> void:
		contraptions = [row]


class Fixture extends Node:
	var events := Events.new()
	var destructibles := Pieces.new()
	var contraptions := {}
	var ctx = self
	var flow = self
	var run = self
	var player = self
	var terrain = self
	var tuning = preload("res://src/movement/tuning.gd").new()
	var max_hp := 200.0
	var loss := 0.0
	var at := Vector3.ZERO
	var speed := Vector3.ZERO

	func damage(amount: float, _source: String) -> void:
		loss += amount

	func stage() -> int:
		return 1

	func in_stage() -> bool:
		return true

	func alive() -> bool:
		return true

	func shown_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return speed

	func height(_x, _z) -> float:
		return 0.0


class Crew extends Node3D:
	var kind := "chaser"
	var last_damage_source := ""
	var hp := 120.0
	var taken := 1.0

	func take_damage(amount: float) -> void:
		hp = maxf(0, hp - amount * taken)


func _initialize() -> void:
	t = T.new("carried_strike_test")
	if t.refused:
		return
	_run.call_deferred()


# How long a strike warns and how long it can be picked up. Free kites shorten only the second.
func _round(hz: float, free: bool) -> void:
	var strike := Strike.new([Vector3(0, 0, 20)] as Array[Vector3])
	if free:
		strike.free_kites()
	var warned := 0
	var lit := 0
	strike.step(1.0 / hz, Vector3.ZERO, Vector3(0, 0, 14))
	while strike.needle().is_finite() and warned + lit < hz * 10.0:
		if strike.live():
			lit += 1
		else:
			warned += 1
		strike.step(1.0 / hz, Vector3.ZERO, Vector3(0, 0, 14))
	var label := "%s at %d Hz" % ["free kites" if free else "held kites", int(hz)]
	t.check("a strike warns for a full second, " + label, absf((warned + 1) / hz - 1.0) < 0.5 / hz, "%.3f s" % ((warned + 1) / hz))
	var want := 1.5 if free else 3.0
	t.check("and can be picked up for %.1f s, %s" % [want, label], absf(lit / hz - want) < 1.01 / hz, "%.3f s" % (lit / hz))


# The tick that crosses from the warning into the strike hurries only its last part: a whole tick at either speed
# makes one of these rounds a tick longer or shorter.
func _crossing() -> void:
	for uneven in [[0.07, 36], [0.08, 32]]:
		var strike := Strike.new([Vector3(0, 0, 20)] as Array[Vector3])
		strike.free_kites()
		var ticks := 1
		strike.step(uneven[0], Vector3.ZERO, Vector3(0, 0, 14))
		while strike.needle().is_finite() and ticks < 100:
			strike.step(uneven[0], Vector3.ZERO, Vector3(0, 0, 14))
			ticks += 1
		t.eq("a round of 2.5 s in ticks of %.2f s" % uneven[0], ticks, uneven[1])


# A strike that waits for the park's tick lands on it, also where free kites hurry it: they leave the warning alone.
func _beat(hz: float, free: bool) -> void:
	const BEAT_S := 0.7
	var strike := Strike.new([Vector3(0, 0, 20)] as Array[Vector3])
	if free:
		strike.free_kites()
	var clock := [0.13]
	strike.on_tick = func(hum_s: float, step_s: float) -> bool:
		return ceilf((clock[0] + hum_s) / BEAT_S) * BEAT_S < clock[0] + hum_s + step_s
	while not strike.live() and clock[0] < 5.0:
		strike.step(1.0 / hz, Vector3.ZERO, Vector3(0, 0, 14))
		clock[0] += 1.0 / hz
	var off: float = absf(clock[0] - roundf(clock[0] / BEAT_S) * BEAT_S)
	t.check("a strike lands on the tick, %s at %d Hz" % ["free kites" if free else "held kites", int(hz)], strike.live() and off < 1.01 / hz, "%.3f s beside it" % off)


func _run() -> void:
	_crossing()
	for hz in [60, 90, 120]:
		_clock(hz)
		_round(hz, false)
		_round(hz, true)
		_beat(hz, false)
		_beat(hz, true)
		_drum(hz)
		await _hardware(hz)
	_target()
	_throw()
	_terraces()
	await _spend()
	await _path()
	quit(t.verdict())


# The frame that sets a new clock still runs its remaining ticks at the old step.
func _set_clock(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	while not is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
		await physics_frame


func _hardware(hz: int) -> void:
	var original := Engine.physics_ticks_per_second
	await _set_clock(hz)
	var fixture := Fixture.new()
	var kit := preload("res://src/combat/rivet_kit.gd").new()
	kit.setup(fixture)
	var field := Field.new()
	root.add_child(field)
	fixture.at = Vector3.UP
	field.setup(fixture, [[0, 0]])
	var rod = field.get_child(0)
	var pivot := rod.find_child("Bend", true, false) as Node3D
	var lamp := rod.find_child("Lamp", true, false) as MeshInstance3D
	var dark := lamp.material_override
	fixture.at = Vector3(0, 1, -300)
	field.tell(2.0 * Field.TELL_S)
	var lit := 0
	var changes := 0
	var was := dark
	for i in ceili(3.0 * Field.TELL_S * hz):
		await physics_frame
		lit += int(lamp.material_override != dark)
		changes += int(lamp.material_override != was)
		was = lamp.material_override
	@warning_ignore("return_value_discarded")
	t.near("the lamp is lit half of the time the storm is announced %d" % hz, lit / float(hz), Field.TELL_S, 0.1)
	@warning_ignore("return_value_discarded")
	t.check("it blinks, and is dark once the announcement is over %d" % hz, changes == 4 and lamp.material_override == dark, str(changes))
	# The park's own announcement reaches the lamps, and its end stops them.
	var natural := Natural.new()
	natural.field = field
	var row := {"id": "storm", "kind": "lightning", "telegraph": {"lead_s": Field.TELL_S}, "effect": {"needles": []}}
	natural.handle("telegraph", row, {})
	await physics_frame
	await physics_frame
	@warning_ignore("return_value_discarded")
	t.check("the park's announcement lights the lamps %d" % hz, lamp.material_override != dark)
	natural.handle("land", row, {})
	await physics_frame
	await physics_frame
	@warning_ignore("return_value_discarded")
	t.check("the storm's start stops the blinking %d" % hz, lamp.material_override == dark)
	natural.field = null
	natural.free()
	fixture.at = Vector3(0, 1, -10)
	fixture.speed = Vector3.BACK * 9
	await physics_frame
	for i in hz:
		await physics_frame
	t.check("live lamp on shaft %d" % hz, lamp.material_override != dark and (lamp.global_transform * lamp.get_aabb().get_center()).y < Strike.HEIGHT_M)
	fixture.at = Vector3.UP
	await physics_frame
	t.check("slow pass takes bolt and leaves rod %d" % hz, field.carry.spend() and lamp.material_override == dark)
	fixture.speed = Vector3(-12, 0, 16)
	var fell := []
	fixture.events.rail_fell.connect(func(rail: Dictionary): fell.append(rail["clear"]))
	await physics_frame
	for i in hz:
		await physics_frame
	t.eq("the fall is told once, as it lands and not when the ball is off it %d" % hz, fell, [false])
	t.check("rail waits for clearance %d" % hz, kit.map_rails().is_empty() and not field.carry.needle().is_finite())
	fixture.at = Vector3.RIGHT * 10
	await physics_frame
	var rails := kit.map_rails()
	t.eq("Rivet gets one rail %d" % hz, rails.size(), 1)
	t.check("nothing solid lies in the ball's way %d" % hz, rod.find_children("*", "CollisionShape3D", true, false).is_empty())
	if rails.size() == 1:
		var along: Vector3 = rails[0].to - rails[0].from
		t.near("rail length", along.length(), 25.05)
		t.check("rail follows ram %d" % hz, along.normalized().is_equal_approx(fixture.speed.normalized())
			and pivot.basis.y.is_equal_approx(along.normalized()))
		await _pressed_in(fixture, kit, pivot, rails[0], hz)
	kit.free()
	field.free()
	fixture.events.free()
	fixture.destructibles.free()
	fixture.free()
	Engine.physics_ticks_per_second = original


# The fallen needle lies as a rail for whoever rides it. A ball that crosses it finds it in the ground already. Planted,
# must fail: `-- --plant-needle-late`, a needle that is not told where the ball is going.
func _pressed_in(fixture: Fixture, kit, pivot: Node3D, rail: Dictionary, hz: int) -> void:
	var from: Vector3 = rail["from"]
	var along: Vector3 = (rail["to"] - from).normalized()
	var stands := pivot.global_position
	fixture.speed = along * 30.0
	for i in hz / 4:
		fixture.at = from + along * (4.0 + 30.0 * i / hz) + Vector3.UP * 1.05
		await physics_frame
	t.check("a ball that rides it leaves it lying %d" % hz, pivot.global_position.is_equal_approx(stands))
	var speed := 60.0
	var side := along.cross(Vector3.UP).normalized()
	var over := from + along * 10.0
	over.y = Player.Tuning.RADIUS
	fixture.speed = Vector3.ZERO if T.plant_active("--plant-needle-late") else -side * speed
	var gap := INF
	for i in hz:
		fixture.at = over + side * (30.0 - speed * i / hz)
		await physics_frame
		var middle := pivot.global_position + pivot.global_basis.y.normalized() * 10.0
		if absf((fixture.at - over).dot(side)) < Player.Tuning.RADIUS:
			gap = minf(gap, fixture.at.y - Player.Tuning.RADIUS - (middle.y + Field.SHAFT_R))
	t.check("at %d m/s it is in the ground before the ball is there, %d Hz" % [speed, hz], gap >= -Field.FLUSH_M - 0.001, "%.2f m" % gap)
	fixture.at = Vector3.RIGHT * 40.0
	t.check("no part of it stands out %d" % hz, pivot.global_position.y + Field.SHAFT_R <= Field.FLUSH_M + 0.001
		and (pivot.global_position + pivot.global_basis.y.normalized() * 25.05).y + Field.CUP_R <= Field.FLUSH_M + 0.01)
	var rails: Array = kit.map_rails()
	t.check("Rivet still has the rail, along the ground %d" % hz, rails.size() == 1 and is_zero_approx(rails[0]["from"].y) and is_zero_approx(rails[0]["to"].y))


func _clock(hz: int) -> void:
	var dt := 1.0 / hz
	var Cycle := preload("res://src/world/steam_cycle.gd")
	var dial := Cycle.new(Cycle.ON_DEMAND, 0.0)
	dial.step(dt)
	dial.trigger()
	dial.step(Cycle.COOL)
	t.eq("zero-time thrower dial reads full on reset at %d" % hz, dial.gauge(), 1.0)
	var charge := Strike.new([Vector3.ZERO])
	var at := Vector3(8, 20, 0)
	for i in hz - 1:
		charge.step(dt, at, Vector3.ZERO)
	t.eq("hum at %d" % hz, charge.seconds_left(), 0.0)
	charge.step(dt, at, Vector3.ZERO)
	t.eq("air pickup at %d" % hz, charge.seconds_left(), 9.0)
	var premature := false
	for i in 9 * hz - 1:
		premature = charge.step(dt, at, Vector3.ZERO) or premature
	t.check("never expires early at %d" % hz, not premature and not charge.take())
	t.near("one tick left at %d" % hz, charge.seconds_left(), dt)
	t.check("expires at nine at %d" % hz, charge.step(dt, at, Vector3.ZERO))
	t.check("cannot spend expired strike", not charge.spend())
	charge.step(1, Vector3(150, 1, 0), Vector3.RIGHT)
	t.check("even past the last needle, another lights", charge.live())
	charge.reset()
	for i in 20 * hz - 1:
		charge.step(dt, Vector3(150, 1, 0), Vector3.RIGHT)
	t.check("still dark before twenty at %d" % hz, not charge.rescue_due())
	charge.step(dt, Vector3(150, 1, 0), Vector3.RIGHT)
	t.check("storm rescue at %d" % hz, charge.rescue_due())
	charge.take()
	charge.step(8.5, at, Vector3.ZERO)
	t.check("last half-second jumps once at %d" % hz, charge.jump() and not charge.jump() and charge.seconds_left() == 0.0)


func _drum(hz: int) -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_crown.json"))
	var thrower: Dictionary = park.contraption_rows.filter(func(row): return row.id == "thrower_drum")[0]
	var mouth := Vector3(thrower.at[0], 1, thrower.at[1])
	var points: Array[Vector3] = []
	var effect: Dictionary = park.event_rows.filter(func(row): return row.id == "needle_strikes")[0].effect
	for xz in effect.needles:
		points.append(Vector3(xz[0], 0, xz[1]))
	for speed in [12.0, 14.0]:
		var charge := Strike.new(points)
		var ball := Vector3(0, 1, 45)
		var jumped := false
		var expired := false
		for tick in 20 * hz:
			var target := charge.needle() if charge.needle().is_finite() else mouth
			var velocity: Vector3 = ball.direction_to(Vector3(target.x, 1, target.z)) * speed
			ball += velocity / hz
			if charge.step(1.0 / hz, ball, velocity):
				expired = true
				break
			if not jumped:
				jumped = charge.jump()
			if ball.distance_to(mouth) <= thrower.radius:
				break
		t.check("Drum at %d m/s and %d Hz survives one jump" % [speed, hz], jumped and not expired
			and ball.distance_to(mouth) <= thrower.radius and charge.spend())


func _target() -> void:
	var spent := Strike.new([Vector3(5, 0, 0), Vector3(-6, 0, 42)])
	spent.step(0.1, Vector3.ZERO, Vector3.BACK * 15)
	t.eq("light the next shaft after a ram", spent.needle(), Vector3(-6, 0, 42))
	var charge := Strike.new([Vector3(-12, 0, 0), Vector3(61, 0, 0), Vector3(25, 0, 25), Vector3(60, 0, 0)])
	charge.step(1, Vector3.ZERO, Vector3.RIGHT)
	t.eq("aim at the line ahead within sixty", charge.needle(), Vector3(60, 0, 0))
	charge.step(2.99, Vector3(51.9, 4, 0), Vector3.RIGHT)
	t.check("live outside reach", charge.live() and not charge.spend())
	charge.step(0.01, Vector3(60, 4, 0), Vector3.RIGHT)
	t.check("cold after three", not charge.live() and not charge.spend())
	charge.take()
	t.check("a future perch can spend only once", charge.spend() and not charge.spend())


func _throw() -> void:
	var machines := Machines.new()
	root.add_child(machines)
	var spec := {"id": "first", "kind": "launcher", "style": "cannon", "at": Vector2.ZERO,
		"radius": 14.0, "floor": 46.0, "charge": 1.0, "min_flight": 2.4,
		"target": Vector3(0, 56, 122), "wants": "strike_once"}
	machines.setup(Park.new(spec), func(x, z, y): return Vector3(x, y, z), 14, 28)
	var charge := Strike.new()
	machines.bind_strike(charge)
	t.check("roll through dark thrower", not _ride(machines))
	charge.take()
	t.check("thrower spends on actual launch", _ride(machines) and not charge.spend())
	charge.take()
	t.check("first stays lit, spare charge survives", _ride(machines) and charge.spend())
	charge.reset()
	t.check("reset clears first lamp", not _ride(machines))
	charge.step(20, Vector3.ZERO, Vector3.ZERO)
	t.check("storm hits one mouth", machines.rescue_thrower(Vector3.FORWARD * 30).is_finite()
		and charge.powered("first") and not charge.powered("second") and not charge.rescue_due())
	machines.pass_on_rescue(Vector3.FORWARD * 30, Vector3.ZERO, 0.0)
	t.check("the storm holds the mouth ahead of the ball", charge.powered("first") and not charge.rescue_due())
	machines.pass_on_rescue(Vector3.BACK * 30, Vector3.ZERO, 0.0)
	t.check("past that mouth the storm is free for the next one", not charge.powered("first") and charge.rescue_due())
	charge.rescue("first")
	t.check("storm fires an occupied thrower", _ride(machines))
	charge = Strike.new([Vector3(0, 0, -30)])
	machines.bind_strike(charge)
	var approach := Vector3(0, 0, -66)
	charge.step(1, approach, Vector3.BACK)
	t.eq("skipper steers to live needle", machines.strike_target(approach), charge.needle())
	charge.take()
	t.eq("skipper delivers", machines.strike_target(approach), machines.launchers[0].mouth)
	t.check("skipper passes thrower", not machines.strike_target(Vector3.BACK * 30).is_finite())
	machines.free()


func _terraces() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_crown.json"))
	var schema := preload("res://src/world/park/park_schema.gd")
	var broken := park.duplicate(true)
	var effect: Dictionary = broken.event_rows.filter(func(r): return r.id == "needle_strikes")[0].effect
	effect.erase("needles")
	t.check("refuse an unwinnable dark launcher", str(schema.validate(broken)).contains("needs a lightning event"))
	for invalid in [null, [], [[10]], [[0, "x"]]]:
		effect.needles = invalid
		t.check("refuse invalid strike coordinates", str(schema.validate(broken)).contains("needs a lightning event"))
	for id in ["thrower_landing", "thrower_yard", "thrower_drum"]:
		var machines := Machines.new()
		root.add_child(machines)
		var row: Dictionary = park.contraption_rows.filter(func(r): return r.id == id)[0]
		var spec: Dictionary = preload("res://src/world/park/park_map.gd").vectors(row)
		spec.at = Vector2.ZERO
		machines.setup(Park.new(spec), func(x, z, y): return Vector3(x, y, z), 14, 28)
		var fixture := Fixture.new()
		fixture.contraptions[fixture.stage()] = machines
		var field := Field.new()
		root.add_child(field)
		field.setup(fixture, [])
		var charge := field.carry
		t.check(id + " starts dark", not _ride(machines))
		var rig = machines.launchers[0].cradle
		var arm := rig.find_child("Arm", true, false) as Node3D
		var lamp := rig.find_child("Lamp", true, false) as MeshInstance3D
		var dark := _paint(lamp)
		charge.take()
		t.check(id + " outside edge keeps charge", not _ride(machines, 10.01) and charge.seconds_left() == 9.0)
		t.check(id + " shell overlaps left lip", _ride(machines, -9.26) and not charge.spend())
		t.check(id + " lamp on at launch", _paint(lamp) != dark)
		machines.step(0.15, Vector3.ONE * 80, Vector3.ZERO, null, false)
		t.check(id + " throws forward", arm.rotation.x < -1.0)
		machines.step(1.0, Vector3.ONE * 80, Vector3.ZERO, null, false)
		t.check(id + " dial finite after instant charge", machines.launchers[0].needle.transform.is_finite())
		t.check(id + " resets arm and lamp", arm.basis.is_equal_approx(Basis.IDENTITY)
			and (_paint(lamp) != dark) == (id == "thrower_landing"))
		t.eq(id + " stays lit only on first terrace", _ride(machines), id == "thrower_landing")
		field.free()
		fixture.events.free()
		fixture.destructibles.free()
		fixture.free()
		machines.free()


# The lamp's colour: while the ball lies in the basket the lamp wears a thin twin of the same paint.
func _paint(lamp: MeshInstance3D) -> Color:
	var worn: BaseMaterial3D = lamp.material_override
	return Color(worn.albedo_color, 1.0)


func _ride(machines, x := 0.0) -> bool:
	machines.step(1, Vector3.ONE * 80, Vector3.ZERO, null, false)
	var facts: Array = machines.step(2.0, Vector3(x, 1.0, 0), Vector3.BACK * 14, null, false)
	return facts.any(func(f): return f.kind == "ride")


func _spend() -> void:
	var fixture := Fixture.new()
	root.add_child(fixture.events)
	fixture.destructibles.build([], {"root": root, "no_visuals": true})
	var field := Field.new()
	root.add_child(field)
	field.setup(fixture, [], [[0, 0], [3, 0]])
	var crew := []
	for x in [0, 7, 15, 15.1]:
		var foe := Crew.new()
		root.add_child(foe)
		foe.position.x = x
		foe.add_to_group("enemy")
		crew.append(foe)
	field.carry.take()
	fixture.events.enemy_struck.emit(crew[0], "shot", 5)
	t.check("a shot is not contact", field.carry.seconds_left() > 0)
	crew[1].hp = 900
	crew[1].taken = 0.1
	fixture.events.enemy_struck.emit(crew[0], "ram", 20)
	fixture.events.enemy_struck.emit(crew[0], "slam", 20)
	t.eq("one ram takes one bite even across two contacts", field.carry.seconds_left(), 7.5)
	await physics_frame
	await physics_frame
	var hp := crew.map(func(foe): return foe.hp)
	print("CREW 0, 7, 15, 15.1 m: ", hp)
	t.check("ram chains once within fifteen", hp == [0.0, 0.0, 0.0, 120.0])
	t.near("three jumps leave half the fuse", field.carry.seconds_left(), 4.5, 0.05)
	t.check("the ring shows the torn section", field.bite_left > 0.0 and field.bite_from == 9.0)
	fixture.destructibles.hit_piece("charge_jar_0_0", "ram", 50, Vector3.ZERO, Vector3.RIGHT, 20)
	await physics_frame
	await physics_frame
	t.check("jar refreshes a spent fuse and bursts its neighbour", field.carry.seconds_left() > 8.9
		and field.bite_left == 0.0 and fixture.destructibles.intact_count() == 0)
	crew[3].kind = "warden"
	fixture.events.enemy_struck.emit(crew[3], "ram", 20)
	t.eq("warden takes all remaining charge", field.carry.seconds_left(), 0.0)
	field.carry.take()
	fixture.events.player_died.emit()
	t.check("death clears fuse and arcs", not field.carry.spend() and field.arcs.is_empty())
	field.free()
	field = Field.new()
	root.add_child(field)
	field.setup(fixture, [])
	field.carry.take()
	fixture.events.boss_arena_entered.emit()
	t.check("gate clears fuse", not field.carry.spend())
	field.free()
	field = Field.new()
	root.add_child(field)
	field.setup(fixture, [])
	field.carry.take()
	fixture.events.stage_cleared.emit(1)
	t.check("stage clears fuse", not field.carry.spend())
	field.free()
	for foe in crew:
		foe.free()
	fixture.destructibles.free()
	fixture.events.free()
	fixture.free()


func _path() -> void:
	var body := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(800, 2, 800)
	var shape := CollisionShape3D.new()
	shape.shape = box
	body.position.y = -1
	body.add_child(shape)
	root.add_child(body)
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		await _set_clock(hz)
		var valid_fuse := true
		var path := PackedVector3Array()
		var worst := 0.0
		for charged in [false, true]:
			var player := Player.new()
			var fixture := Fixture.new()
			root.add_child(fixture.events)
			root.add_child(player)
			player.setup(fixture.tuning, fixture.events, Vector3.UP * 1.2)
			player.source = Intent.Scripted.new()
			# The same push moves a heavier ball less.
			if charged and T.plant_active("--plant-heavier-bolt"):
				fixture.tuning.set_mod("drive_accel", 1.0 / 1.01)
			for i in 10:
				await physics_frame
			fixture.player = player
			var field := Field.new()
			root.add_child(field)
			field.setup(fixture, [[0, 0]] if charged else [])
			var strike := field.carry
			# Start driving on the pickup tick. The next tick after the last
			# sample is the first one affected by the expiry impulse.
			for i in hz - 1:
				await physics_frame
			for i in 9 * hz:
				var seconds: float = float(i) / hz
				player.source.hold = {"move": Vector2(sin(seconds * 1.4), 1).normalized()}
				if i == 3 * hz:
					player.source.press = {"jump_pressed": true}
				await physics_frame
				var at := player.shown_position()
				if charged:
					worst = maxf(worst, path[i].distance_to(at))
				else:
					path.append(at)
				if charged != (strike.seconds_left() > 0.0):
					valid_fuse = false
			await physics_frame
			valid_fuse = valid_fuse and strike.seconds_left() == 0.0
			var start := path[-1]
			var peak := 0.0
			if charged:
				for i in hz * 2:
					await physics_frame
					peak = maxf(peak, player.shown_position().y - start.y)
				print("POP %d Hz %.3f m, loss %.1f/200" % [hz, peak, fixture.loss])
				t.near("pop height %d" % hz, peak, 10.0, 1.0)
				t.eq("five percent %d" % hz, fixture.loss, 10.0)
			field.free()
			fixture.events.free()
			fixture.destructibles.free()
			fixture.free()
			player.free()
			await physics_frame
		print("PATH %d Hz %d samples worst %.8f m finish %s" % [hz, path.size(), worst, path[-1]])
		t.check("fuse covers all samples at %d" % hz, valid_fuse)
		t.check("same rolling path at %d" % hz, worst <= 0.01 and path[-1].length() > 20)
	Engine.physics_ticks_per_second = original
	body.free()
