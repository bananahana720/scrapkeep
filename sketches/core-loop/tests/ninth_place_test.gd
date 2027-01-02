extends SceneTree
# smoke: fixed-fps=60 timeout=180s
# slow: 40 kinds, each alone and in the crowd, need their seconds of walking and striking
# guards: src/combat/enemy.gd needs_whole_step _wall_ahead _wall_between _over_deck
# guards: src/combat/kite_drone.gd _short_of_built
# PLANT --plant-blind -> [chaser: no wall lets it through]
# PLANT --plant-old-looks -> [splitter_pod: no wall lets it through]
# PLANT --plant-blind -> [chaser: it stays on a deck]
# PLANT --plant-blind -> [lamp_swarm: it stays on a deck]
# PLANT --plant-blind -> [winch_drone: it stays on a deck]
# PLANT --plant-level-look -> [splitter_pod: it stays on a bank]
# PLANT --plant-dive-through -> [kite_drone: no wall lets it through]
# PLANT --plant-fast-clock -> [hooker: its warning is as long as if it were alone]
# PLANT --plant-no-strike -> [hooker: it strikes as if it were alone]
# PLANT --plant-no-strike -> [hooker: it strikes from a deck]

# In a crowd not every machine takes every step in full. Each kind in the roster stands here alone, first of nine and in
# ninth place, for its attack in ninth place of a crowd of thirty, each on a small stage of its own:
# - behind a closed round or cornered wall, now led along it and now let go to the ball, it never gets in;
# - on a deck over the ground it does not sink, and strikes from there;
# - on its way down a steep bank to the ball its feet do not go under the ground;
# - its warning is as long, and it strikes, as if it were alone.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Combat := preload("res://src/combat/combat.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Habits := preload("res://src/combat/habits.gd")
const Roster := preload("res://src/combat/roster.gd")
const Swarm := preload("res://src/combat/swarm.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const WALLS := "no wall lets it through"
const DECK := "it stays on a deck"
const BANK := "it stays on a bank"
const DECK_STRIKE := "it strikes from a deck"
const WARNING := "its warning is as long as if it were alone"
const STRIKE := "it strikes as if it were alone"
const CHEAPER := "in the crowd it takes the cheaper step"

# Kinds that are not meant to, also alone. A row that no longer holds turns the test red.
const NOT_MEANT := {
	WALLS: {
		"burrower": "digs its way under the wall",
		"pit_jaw": "digs its way under the wall",
		"miniboss": "its leap is an arc from place to place",
	},
	DECK: {
		"burrower": "digs in the ground",
		"pit_jaw": "digs in the ground",
		"miniboss": "its leap comes down at the ground's own height",
		"kite_drone": "its dive ends at the ground's own height",
	},
	BANK: {
		"pit_jaw": "digs in the ground",
	},
	WARNING: {
		"vault": "never attacks",
		"linker": "never attacks, it guards another",
		"foreman": "never attacks, it mends its crew",
		"splitter": "never attacks, its pods do",
	},
	CHEAPER: {
		"miniboss": "takes every step in full in any place",
		"warden": "takes every step in full in any place",
		"linker": "takes every step in full in any place",
		"foreman": "takes every step in full in any place",
		"dispatcher": "takes every step in full in any place",
	},
}
# Faults of today, in words. Whoever cures one takes its row out: a row whose kind is green turns the test red.
const KNOWN := {}

# combat.gd makes these itself, all others come from the fleet.
const BY_HAND := {"chaser": Combat.Chaser, "lobber": Combat.Lobber, "miniboss": Combat.Miniboss, "warden": Combat.Warden, "vault": Combat.Vault}
# What a kind waits for before it attacks a ball that lies still on the ground.
const READY := {"line_cutter": {"next_attack": "boomerang"}}

enum Place { ALONE, FIRST, NINTH, CROWD }
const PLACES := ["alone", "first", "ninth", "crowd"]
const AHEAD := 8
const CROWD_BEHIND := 21
const APART_M := 130.0
const ROW := 12
const DECK_M := 6.0
const WALL_M := 1.0
# Half the width inside a wall, whether it has corners, how long a machine is led along it and then let go, and
# the seconds of the round. Corners catch far more than a round wall.
const RINGS := [[10.0, false, 1.3, 0.9, 2.2], [10.0, true, 0.9, 0.6, 6.0], [20.0, true, 1.3, 0.9, 6.0]]
# A valley with a level floor and straight banks of 35 degrees, its points so far apart that the floor ends on one.
const BANK_RISE := 0.7
const FLOOR_M := 6.0
const POINTS := 65
const POINT_M := 2.0
const BANK_FROM_M := 26.0
const BANK_S := 4.0
const DECK_S := 5.5
const ATTACK_S := 8.0
# Ticks in a second. The decks take the game's own rate: some kinds sink into one only then. The others need fewer.
# On a bank fewer are also harder: a machine is asked every tenth tick, and has come further down by then.
const HZ := 60
const DECK_HZ := 90
# The cheaper step may look at its clock one tick later.
const SPARE_TICKS := 3
# The line is sorted every tenth tick. Two stages of one kind stand this far apart in it, so that an attack begins at
# another moment between two sortings.
const LATE_TICKS := 6
const SUNK_M := 0.5

const BLIND := "func needs_whole_step() -> bool:\n\treturn false\n"
# The look ahead as it was: only the way it went, and nobody is put back.
const OLD_LOOKS := """
func _wall_ahead() -> bool:
	var at := global_position
	var way := _lod_steer if lod_tier == LodTier.NEAR else at - _asked_at
	_asked_at = at
	way.y = 0.0
	if way.length_squared() < 0.0001:
		return _floor_ahead(Vector3.ZERO)
	return _floor_ahead(way.normalized()) or not _met(at, at + way.normalized() * _sees_walls_m()).is_empty()
"""
# One that a wall stopped was put back at the height it had now, on a way down under the ground.
const LEVEL_LOOK := """
func _wall_ahead() -> bool:
	var at := global_position
	var level := Vector3(_asked_at.x, at.y, _asked_at.z)
	if _whole and lod_tier == LodTier.MID and _asked_at.distance_to(at) < UNASKED_M and _wall_between(level, at):
		global_position = level
		_asked_at = level
		soa_dirty = true
		return true
	return super()
"""
const DIVE_THROUGH := "func _short_of_built(_from: Vector3, to: Vector3) -> Vector3:\n\treturn to\n"
const FAST_CLOCK := "func should_step_lod(delta: float) -> float:\n\treturn super(delta) * 1.5\n"
const NO_STRIKE := "func _facts_phase(phase: String) -> void:\n\tif phase != PHASE_STRIKE:\n\t\tsuper(phase)\n"


class Kit:
	var hooked := false
	var gliding := false
	var slamming := false
	var sprinting := false


class Abilities:
	var jam_left := 0.0

	func jammed() -> bool:
		return false

	func jam(_seconds: float) -> void:
		pass

	func cooldown_of(_slot: int) -> float:
		return 0.0


class Ball extends Node3D:
	var state := BallState.new()
	var tuning := Tuning.new()
	var kit := Kit.new()
	var abilities := Abilities.new()
	var class_def: Object = null
	var shown := Vector3.ZERO

	func ball_position() -> Vector3:
		return global_position

	func shown_position() -> Vector3:
		return shown

	func planar_velocity() -> Vector3:
		return Vector3.ZERO

	func speed_tier() -> int:
		return 0

	func add_external_accel(_accel: Vector3) -> void:
		pass

	func crowd_control(_kind: String, _shove := Vector3.ZERO, _interrupts := true) -> bool:
		return false


class Ground:
	# A valley runs along z through its middle. Without a rise it is level.
	var rise := 0.0
	var middle_x := 0.0

	func height(x: float, _z: float) -> float:
		return maxf(absf(x - middle_x) - FLOOR_M, 0.0) * rise

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		for point in points:
			var _full := out.append(height(point.x, point.y))
		return out

	func drop_point(x: float, z: float, lift := 0.0) -> Vector3:
		return Vector3(x, height(x, z) + lift, z)


class Ctx:
	var root: Node3D
	var player: Ball
	var run: Object = null
	var flow: Object = null
	var destructibles: Object = null
	var events := GameEvents.new()


class Holds extends Node:
	@warning_ignore("unused_signal")
	signal released(source_id: int, kind: String, reason: String)
	const PLAYER_BREAKS: Array[String] = []
	var player: Ball
	var ctx: Ctx

	func held(_unit: Node) -> bool:
		return false

	func catch(_source: Node3D, _kind: String, _breaks: Array, _seconds := 0.0, _shove := Vector3.ZERO, _anchor: Variant = null) -> bool:
		return false


# The real line from nearest to farthest, and nothing else of the fight.
class Line extends Combat:
	func step(delta: float, machines: Array) -> void:
		_step_horde_lod(delta, machines)

	func discover(_id: String, _at: Vector3) -> void:
		pass

	func spawn_enemy(_kind: String, _at: Vector3, _affix := "", _perch := Vector3.INF, _health := 1.0, _world := 0, _rank := {}) -> Node3D:
		return null


class Habit:
	func top() -> String:
		return Habits.BRACES.keys()[0]


class Crews extends Node:
	var ctx: Ctx
	var combat: Line
	var habits := Habit.new()

	func events() -> GameEvents:
		return ctx.events

	func discover(_id: String, _at: Vector3) -> void:
		pass

	func mind_adapt(_habit: String, _icon: String, _at: Vector3) -> void:
		pass


# Takes a place in the line and does nothing else.
class Stander extends Enemy:
	func start(ball: Ball, ground: Ground, stage: Node3D) -> void:
		_setup_common(ball, ground, stage, Callable())
		remove_from_group("enemy")
		set_physics_process(false)


class Stage extends Node3D:
	var kind := ""
	var place := Place.ALONE
	var ring := []
	var ground := Ground.new()
	var ball := Ball.new()
	var line := Line.new()
	var one: Enemy
	var machines: Array = []
	# The line is first looked at so many ticks late.
	var late := 0
	var tick := 0
	# Ticks of the cheaper step.
	var cheap := 0
	# How near its middle came to the ball, as the wall goes round it, and how low its feet were over the ground there.
	var nearest := INF
	var lowest := INF
	# Ticks from the start of each warning to its blow.
	var warnings: Array[int] = []
	var strikes := 0
	var _warns_since := -1

	func step() -> void:
		tick += 1
		machines = machines.filter(func(body: Variant) -> bool: return is_instance_valid(body))
		if tick > late:
			line.step(1.0 / Engine.physics_ticks_per_second, machines)
		if not is_instance_valid(one) or one.is_dead():
			return
		cheap += int(one.is_whole() and one.lod_tier == Enemy.LodTier.MID)
		lowest = minf(lowest, one.position.y - one.half_height - ground.height(one.global_position.x, one.global_position.z))
		if not ring.is_empty():
			nearest = minf(nearest, _off(one.position))
			if fmod(float(tick) / Engine.physics_ticks_per_second, ring[2] + ring[3]) < ring[2]:
				_lead()

	# In the wall itself counts too. Every hull is wider than this.
	func got_in() -> bool:
		return nearest < ring[0] + WALL_M + 0.3

	func on_phase(facts: Dictionary) -> void:
		match facts.phase:
			"windup":
				_warns_since = tick
			"strike":
				strikes += 1
				if _warns_since >= 0:
					warnings.append(tick - _warns_since)
				_warns_since = -1

	func _off(at: Vector3) -> float:
		return maxf(absf(at.x), absf(at.z)) if ring[1] else Vector2(at.x, at.z).length()

	# Along the wall, a few metres on.
	func _lead() -> void:
		var ahead := (one.position * Vector3(1, 0, 1)).rotated(Vector3.UP, 4.0 / maxf(_off(one.position), 4.0))
		ahead *= (ring[0] + WALL_M + one.radius + 0.6) / maxf(_off(ahead), 0.1)
		var _heard := one.rally_to(to_global(ahead + Vector3.UP * one.position.y), 0.2)


var t := T.new("ninth_place_test")
var fleet := Fleet.new()
var kinds: Array = Roster.ROWS.keys()
var _plant := ""
var _planted := {}


func _initialize() -> void:
	for row: Array in [["--plant-blind", BLIND], ["--plant-old-looks", OLD_LOOKS], ["--plant-level-look", LEVEL_LOOK],
			["--plant-dive-through", DIVE_THROUGH], ["--plant-fast-clock", FAST_CLOCK], ["--plant-no-strike", NO_STRIKE]]:
		if T.plant_active(row[0]):
			_plant = row[1]
	_run.call_deferred()


func _run() -> void:
	await _attacks()
	await _decks()
	await _banks()
	await _walls()
	fleet.free()
	quit(t.verdict())


func _attacks() -> void:
	var rows := await _play([Place.ALONE, Place.FIRST, Place.CROWD], ATTACK_S)
	for kind: String in kinds:
		var got: Array = rows[kind]
		var alone: Stage = got[0]
		var behind: Stage = got[2]
		_judge(CHEAPER, kind, behind.cheap > 0, "%d ticks" % behind.cheap)
		var said := ", ".join(got.map(func(stage: Stage) -> String: return "%s %s" % [PLACES[stage.place], stage.warnings]))
		if NOT_MEANT[WARNING].has(kind):
			var _never := t.check("%s: %s" % [kind, NOT_MEANT[WARNING][kind]], alone.strikes == 0, said)
			continue
		var long := true
		for stage: Stage in got:
			for i in mini(alone.warnings.size(), stage.warnings.size()):
				long = long and absi(alone.warnings[i] - stage.warnings[i]) <= SPARE_TICKS
		_judge(WARNING, kind, long, "ticks: " + said)
		_judge(STRIKE, kind, got.all(func(stage: Stage) -> bool: return stage.strikes > 0), said)
	_clear(rows)


func _decks() -> void:
	var rows := await _play([Place.ALONE, Place.FIRST, Place.NINTH, Place.NINTH], DECK_S, DECK_M)
	for kind: String in kinds:
		var got: Array = rows[kind]
		var stays := got.all(func(stage: Stage) -> bool: return stage.lowest > DECK_M - SUNK_M)
		_judge(DECK, kind, stays, "lowest " + ", ".join(got.map(func(stage: Stage) -> String: return "%s %.1f m" % [PLACES[stage.place], stage.lowest])))
		var alone: Stage = got[0]
		if alone.strikes > 0:
			_judge(DECK_STRIKE, kind, got.all(func(stage: Stage) -> bool: return stage.strikes > 0), "blows " + str(got.map(func(stage: Stage) -> int: return stage.strikes)))
	_clear(rows)


func _banks() -> void:
	var rows := await _play([Place.NINTH], BANK_S, 0.0, [], BANK_RISE)
	for kind: String in kinds:
		var got: Array = rows[kind]
		var ninth: Stage = got[0]
		_judge(BANK, kind, ninth.lowest > -SUNK_M, "lowest %.1f m, %d ticks of the cheaper step" % [ninth.lowest, ninth.cheap])
	_clear(rows)


func _walls() -> void:
	var held := {}
	var said := {}
	for ring: Array in RINGS:
		var rows := await _play([Place.FIRST, Place.NINTH], ring[4], 0.0, ring)
		for kind: String in kinds:
			for stage: Stage in rows[kind]:
				held[kind] = held.get(kind, true) and not stage.got_in()
				said[kind] = said.get(kind, "") + "%.1f of %d m, " % [stage.nearest, ring[0]]
		_clear(rows)
	for kind: String in kinds:
		_judge(WALLS, kind, held[kind], "nearest " + str(said[kind]).trim_suffix(", "))


func _judge(what: String, kind: String, good: bool, said: String) -> void:
	var label := "%s: %s" % [kind, what]
	var _told: bool
	var not_meant: Dictionary = NOT_MEANT.get(what, {})
	var known: Dictionary = KNOWN.get(what, {})
	if not_meant.has(kind):
		_told = t.check("%s: %s" % [kind, not_meant[kind]], not good, said + ("; take its row out of NOT_MEANT" if good else ""))
	elif known.has(kind):
		if good:
			_told = t.check(label, false, "it does again, take its row out of KNOWN: " + said)
		else:
			_told = t.known_failure(label, false, "%s: %s" % [known[kind], said])
	else:
		_told = t.check(label, good, said)


# Every kind in each of these places at once. Their stages come back by kind.
func _play(places: Array, seconds: float, deck := 0.0, ring := [], rise := 0.0) -> Dictionary:
	# The same dice every time.
	seed(9)
	Engine.physics_ticks_per_second = HZ if deck == 0.0 else DECK_HZ
	var rows := {}
	var stages: Array[Stage] = []
	for kind: String in kinds:
		var got: Array[Stage] = []
		rows[kind] = got
		for place: Place in places:
			var at := Vector3(stages.size() % ROW - ROW * 0.5, 0, floori(stages.size() / float(ROW)) - ROW * 0.5) * APART_M
			var stage := _stage(kind, place, at, deck, ring, rise)
			stage.late = LATE_TICKS * got.size()
			stages.append(stage)
			got.append(stage)
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		for stage in stages:
			stage.step()
	return rows


func _clear(rows: Dictionary) -> void:
	for got: Array in rows.values():
		for stage: Stage in got:
			stage.line.free()
			stage.free()


func _stage(kind: String, place: Place, at: Vector3, deck: float, ring: Array, rise: float) -> Stage:
	var stage := Stage.new()
	stage.kind = kind
	stage.place = place
	stage.ring = ring
	stage.ground.rise = rise
	stage.ground.middle_x = at.x
	# No machine waits for its turn to strike.
	stage.set_meta(AttackBudget.OFF_META, true)
	stage.set_meta("horde_pool", stage.line.horde_pool)
	stage.position = at
	root.add_child(stage)
	stage.add_child(stage.ball)
	stage.ball.position.y = deck + Tuning.RADIUS
	stage.ball.shown = stage.ball.global_position
	stage.ball.state.grounded = true
	if rise > 0.0:
		_valley(stage)
	else:
		_solid(stage, Vector3(0, -0.5, 0), Vector3(APART_M, 1, APART_M))
	if deck > 0.0:
		_solid(stage, Vector3(0, deck - 0.5, 0), Vector3(APART_M, 1, APART_M))
	if not ring.is_empty():
		_wall(stage, ring[0], 4 if ring[1] else 32)
	var ctx := Ctx.new()
	ctx.root = stage
	ctx.player = stage.ball
	stage.line.ctx = {"player": stage.ball}
	stage.line.ground = stage.ground
	var holds := Holds.new()
	holds.player = stage.ball
	holds.ctx = ctx
	var crews := Crews.new()
	crews.ctx = ctx
	crews.combat = stage.line
	for node: Node in [ctx.events, holds, crews]:
		stage.add_child(node)
	var from := Vector3(16.0 if ring.is_empty() else ring[0] + 5.0, deck, 0.0 if ring.is_empty() else 3.0)
	if rise > 0.0:
		from = stage.ground.drop_point(at.x + BANK_FROM_M, 0.0) - Vector3(at.x, 0, 0)
	_machines(stage, from, {"kind": kind, "holds": holds, "fleet": crews})
	# Near the ball they stand in front of it, far off behind it.
	for i: int in [0, AHEAD, AHEAD, AHEAD + CROWD_BEHIND][place]:
		var ahead := place >= Place.NINTH and i < AHEAD
		var stander := Stander.new()
		stage.add_child(stander)
		stander.position = Vector3(3, deck + 1.5, 0).rotated(Vector3.UP, TAU * i / AHEAD) if ahead else Vector3(-44, deck + 1.5, i)
		stander.start(stage.ball, stage.ground, stage)
		stage.machines.append(stander)
	return stage


func _machines(stage: Stage, from: Vector3, spec: Dictionary) -> void:
	var count := 1
	if stage.kind == "swarm_remnant":
		var swarm := Swarm.new(spec.fleet)
		spec.swarm = swarm
		count = swarm.size()
	for i in count:
		var unit := _make(stage.kind, stage.place != Place.ALONE)
		unit.set_meta("bot_strafe", 1.0)
		stage.add_child(unit)
		unit.position = from + Vector3(0, 1.6, i * 1.8)
		unit.call("setup", stage.ball, stage.ground, stage, Callable(), 1.0, spec)
		for key: String in READY.get(stage.kind, {}):
			unit.set(key, READY[stage.kind][key])
		unit.position.y = maxf(unit.position.y, from.y + _clear_of(unit, stage.ground.rise))
		stage.line.spatial_hash.insert(unit)
		unit.track_movement(stage.line.spatial_hash)
		stage.machines.append(unit)
		if i == 0:
			stage.one = unit
			var _on := unit.attack_phase.connect(stage.on_phase)


# How high over the ground its middle stands so that no solid of it begins in a bank. Pushed out of one it goes deeper
# first, and how deep depends on the computer. A round foot touches at its side first, a wide part with its edge.
func _clear_of(unit: Enemy, rise: float) -> float:
	var up := unit.half_height + unit.radius * (Vector2(1, rise).length() - 1.0)
	for holder in unit.get_shape_owners():
		for i in unit.shape_owner_get_shape_count(holder):
			var box := unit.shape_owner_get_shape(holder, i) as BoxShape3D
			if box == null or unit.is_shape_owner_disabled(holder):
				continue
			var part := unit.shape_owner_get_transform(holder) * AABB(box.size * -0.5, box.size)
			var far := part.position.abs().max(part.end.abs())
			up = maxf(up, rise * Vector2(far.x, far.z).length() - part.position.y)
	return up + 0.05


func _make(kind: String, behind: bool) -> Enemy:
	var by_hand: GDScript = BY_HAND.get(kind)
	var unit: Enemy = by_hand.new() if BY_HAND.has(kind) else fleet.make(kind)
	if _plant == "" or not behind:
		return unit
	var path: String = unit.get_script().resource_path
	unit.free()
	if not _planted.has(path):
		var script := GDScript.new()
		script.source_code = "extends \"%s\"\n%s" % [path, _plant]
		var _made := script.reload()
		_planted[path] = script
	var planted: GDScript = _planted[path]
	return planted.new()


func _wall(stage: Node3D, reach: float, sides: int) -> void:
	var size := Vector3(WALL_M, 40, 2.0 * (reach + WALL_M) * tan(PI / sides))
	for i in sides:
		var turn := Basis(Vector3.UP, TAU * i / sides)
		_solid(stage, turn * Vector3(reach + WALL_M * 0.5, 15, 0), size, turn)


# The ground of a stage with banks, one sided as the game's own, and nothing under it.
func _valley(stage: Stage) -> void:
	var heights := PackedFloat32Array()
	for i in POINTS * POINTS:
		var _full := heights.append(stage.ground.height(stage.ground.middle_x + (i % POINTS - (POINTS - 1) * 0.5) * POINT_M, 0.0))
	var shape := HeightMapShape3D.new()
	shape.map_width = POINTS
	shape.map_depth = POINTS
	shape.map_data = heights
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.scale = Vector3(POINT_M, 1, POINT_M)
	var body := StaticBody3D.new()
	body.add_child(holder)
	stage.add_child(body)


func _solid(stage: Node3D, at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	holder.shape = box
	body.add_child(holder)
	body.transform = Transform3D(turn, at)
	stage.add_child(body)
