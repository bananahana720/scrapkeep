extends SceneTree
# smoke: fixed-fps=60 timeout=180s
# guards: src/combat/enemy.gd needs_whole_step _wall_ahead _wall_between
# PLANT --plant-blind -> [chaser: no wall lets it through]
# PLANT --plant-old-looks -> [splitter_pod: no wall lets it through]
# PLANT --plant-blind -> [chaser: it stays on a deck]
# PLANT --plant-fast-clock -> [hooker: its warning is as long as if it were alone]
# PLANT --plant-no-strike -> [hooker: it strikes as if it were alone]
# PLANT --plant-no-strike -> [hooker: it strikes from a deck]

# In a crowd not every machine takes every step in full. Each kind in the roster stands here alone, first of nine and in
# ninth place, for its attack in ninth place of a crowd of thirty, each on a small flat stage of its own:
# - behind a closed round or cornered wall, now led along it and now let go to the ball, it never gets in;
# - on a deck over the ground it does not sink, and strikes from there;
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
		"vault": "is set down at the ground's own height",
		"warden": "is set down at the ground's own height",
		"kite_drone": "its dive ends at the ground's own height",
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
const KNOWN := {
	WALLS: {
		"kite_drone": "its dive flies through walls, in any place",
	},
	DECK: {
		"winch_drone": "its dive goes through the deck in the cheaper step",
		"swarm_remnant": "it falls through the deck in the cheaper step",
		"lamp_swarm": "it sinks through the deck in the cheaper step",
	},
	WARNING: {
		"lobber": "the crew's clock runs ahead in the cheaper step, its warning is too short",
	},
}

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
# Half the width inside a wall, whether it has corners, and how long a machine is led along it and then let go.
const RINGS := [[10.0, false, 1.3, 0.9], [10.0, true, 0.9, 0.6], [20.0, true, 1.3, 0.9]]
const WALL_S := 6.0
const DECK_S := 5.5
const ATTACK_S := 8.0
# Ticks in a second. The decks take the game's own rate: some kinds sink into one only then. The others need fewer.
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
	func height(_x: float, _z: float) -> float:
		return 0.0

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		var _sized := out.resize(points.size())
		return out

	func drop_point(x: float, z: float, lift := 0.0) -> Vector3:
		return Vector3(x, lift, z)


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
	var ball := Ball.new()
	var line := Line.new()
	var one: Enemy
	var machines: Array = []
	# The line is first looked at so many ticks late.
	var late := 0
	var tick := 0
	# Ticks of the cheaper step.
	var cheap := 0
	# How near its middle came to the ball, as the wall goes round it, and how low its feet were.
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
		lowest = minf(lowest, one.position.y - one.half_height)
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
var ground := Ground.new()
var kinds: Array = Roster.ROWS.keys()
var _plant := ""
var _planted := {}


func _initialize() -> void:
	for row: Array in [["--plant-blind", BLIND], ["--plant-old-looks", OLD_LOOKS],
			["--plant-fast-clock", FAST_CLOCK], ["--plant-no-strike", NO_STRIKE]]:
		if T.plant_active(row[0]):
			_plant = row[1]
	_run.call_deferred()


func _run() -> void:
	await _attacks()
	await _decks()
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


func _walls() -> void:
	var held := {}
	var said := {}
	for ring: Array in RINGS:
		var rows := await _play([Place.FIRST, Place.NINTH], WALL_S, 0.0, ring)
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
func _play(places: Array, seconds: float, deck := 0.0, ring := []) -> Dictionary:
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
			var stage := _stage(kind, place, at, deck, ring)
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


func _stage(kind: String, place: Place, at: Vector3, deck: float, ring: Array) -> Stage:
	var stage := Stage.new()
	stage.kind = kind
	stage.place = place
	stage.ring = ring
	# No machine waits for its turn to strike.
	stage.set_meta(AttackBudget.OFF_META, true)
	stage.set_meta("horde_pool", stage.line.horde_pool)
	stage.position = at
	root.add_child(stage)
	stage.add_child(stage.ball)
	stage.ball.position.y = deck + Tuning.RADIUS
	stage.ball.shown = stage.ball.global_position
	stage.ball.state.grounded = true
	_solid(stage, Vector3(0, -0.5, 0), Vector3(APART_M, 1, APART_M))
	if deck > 0.0:
		_solid(stage, Vector3(0, deck - 0.5, 0), Vector3(APART_M, 1, APART_M))
	if not ring.is_empty():
		_wall(stage, ring[0], 4 if ring[1] else 32)
	var ctx := Ctx.new()
	ctx.root = stage
	ctx.player = stage.ball
	stage.line.ctx = {"player": stage.ball}
	stage.line.ground = ground
	var holds := Holds.new()
	holds.player = stage.ball
	holds.ctx = ctx
	var crews := Crews.new()
	crews.ctx = ctx
	crews.combat = stage.line
	for node: Node in [ctx.events, holds, crews]:
		stage.add_child(node)
	var from := Vector3(16.0 if ring.is_empty() else ring[0] + 5.0, deck, 0.0 if ring.is_empty() else 3.0)
	_machines(stage, from, {"kind": kind, "holds": holds, "fleet": crews})
	# Near the ball they stand in front of it, far off behind it.
	for i: int in [0, AHEAD, AHEAD, AHEAD + CROWD_BEHIND][place]:
		var ahead := place >= Place.NINTH and i < AHEAD
		var stander := Stander.new()
		stage.add_child(stander)
		stander.position = Vector3(3, deck + 1.5, 0).rotated(Vector3.UP, TAU * i / AHEAD) if ahead else Vector3(-44, deck + 1.5, i)
		stander.start(stage.ball, ground, stage)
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
		unit.call("setup", stage.ball, ground, stage, Callable(), 1.0, spec)
		for key: String in READY.get(stage.kind, {}):
			unit.set(key, READY[stage.kind][key])
		stage.line.spatial_hash.insert(unit)
		unit.track_movement(stage.line.spatial_hash)
		stage.machines.append(unit)
		if i == 0:
			stage.one = unit
			var _on := unit.attack_phase.connect(stage.on_phase)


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


func _solid(stage: Node3D, at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	holder.shape = box
	body.add_child(holder)
	body.transform = Transform3D(turn, at)
	stage.add_child(body)
