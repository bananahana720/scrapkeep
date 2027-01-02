# smoke: fixed-fps=60 timeout=60s
extends SceneTree
# guards: src/world/overtime.gd takes_rings pays at_stake ring cash _elite_fell _on_player_blow _spill _step_touches

# The bell's stake, on flat ground with stand-ins for the ball and the machines:
#   (a) a ring fills nothing, an elite's fall fills the pot by one, and the pot stays shut while an elite stands;
#   (b) the bell takes another ring only while an elite stands, and by ramming only once the ball has been away;
#   (c) one ring is safe; from the second on a hit that lands spills it all, until the last elite has fallen.

const EnemyBase := preload("res://src/combat/enemy.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Overtime := preload("res://src/world/overtime.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const LOCK := {"overtime": {"flow": [0.0, 0.0, 1.0]}, "radius_m": 26.0, "waves": [["chaser"]]}
const FAR := Vector3(0.0, 1.0, -60.0)


class Ground:
	var stage := 1

	func drop_point(x: float, z: float, up: float) -> Vector3:
		return Vector3(x, up, z)

	func height(_x: float, _z: float) -> float:
		return 0.0


class Ball:
	var tuning := Tuning.new()
	var at := FAR

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3.RIGHT * tuning.tier_cruise() * 1.3


class Foe:
	extends EnemyBase
	var down := false

	func _ready() -> void:
		pass

	func _physics_process(_delta: float) -> void:
		pass

	func is_dead() -> bool:
		return down

	func fall() -> void:
		down = true
		died.emit(global_position, 0)


class Spawner:
	extends Node3D
	var elites: Array[Foe] = []

	func spawn_enemy(kind: String, at: Vector3) -> Node3D:
		var foe := Foe.new()
		add_child(foe)
		foe.global_position = at
		if kind == Overtime.ELITE_KIND:
			elites.append(foe)
		return foe


class Run:
	var stage := 1
	var run_seed := 1
	var loop_tally := {}


class Build:
	var paid: Array[int] = []

	func overtime_paid(_at: Vector3, count: int) -> void:
		paid.append(count)


class Ctx:
	var terrain := Ground.new()
	var player := Ball.new()
	var events := GameEvents.new()
	var spawner := Spawner.new()
	var run := Run.new()
	var build := Build.new()

	func can_spawn() -> bool:
		return true


var _t := T.new("overtime_spill_test")
var _ctx: Ctx
var _bell: Overtime
var _facts: Array[String] = []


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


@warning_ignore_start("return_value_discarded")
func _run() -> void:
	_ctx = Ctx.new()
	_ctx.player.tuning.apply_args(PackedStringArray(["--overtime=on"]))
	root.add_child(_ctx.events)
	root.add_child(_ctx.spawner)
	_bell = Overtime.new()
	root.add_child(_bell)
	_bell.setup(_ctx)
	_ctx.events.world_fact.connect(func(kind: String, _at: Vector3) -> void: _facts.append(kind))
	_one_ring()
	_spill()
	_last_fall()
	await _ram()
	quit(_t.verdict())


func _offer() -> void:
	_ctx.spawner.elites.clear()
	_ctx.build.paid.clear()
	_facts.clear()
	_ctx.player.at = FAR
	_bell.offer(Vector3.ZERO, 0.0, LOCK)


func _hit(lost: float) -> void:
	_ctx.events.player_blow.emit({"amount": 5.0, "lost": lost})


func _pot() -> Array:
	return [_bell.state, _bell.rings, _bell.filled]


func _one_ring() -> void:
	_offer()
	_t.check("the bell takes a first ring", _bell.ring() and _ctx.spawner.elites.size() == 1)
	_t.eq("(a) a ring fills nothing", _pot(), ["offered", 1, 0])
	_hit(5.0)
	_t.eq("(c) a hit after one ring spills nothing", _pot(), ["offered", 1, 0])
	_ctx.spawner.elites[0].fall()
	_t.eq("(a) the elite's fall fills the pot by one", _pot(), ["offered", 1, 1])
	_t.check("(b) no ring once no elite stands", not _bell.ring() and _bell.rings == 1)
	_t.check("(a) then the pot pays what fell", _bell.cash() and _ctx.build.paid == [1], str(_ctx.build.paid))


func _spill() -> void:
	_offer()
	_t.check("(b) the bell takes a second ring while an elite stands", _bell.ring() and _bell.ring())
	_ctx.spawner.elites[0].fall()
	_t.check("(a) the pot is shut while an elite stands", not _bell.cash() and _ctx.build.paid.is_empty(), str(_pot()))
	_hit(0.0)
	_t.eq("(c) a deflected hit spills nothing", _pot(), ["offered", 2, 1])
	_hit(5.0)
	_t.eq("(c) a hit from the second ring on spills it all", [_bell.state, _bell.filled], ["spent", 0])
	_hit(5.0)
	_t.eq("(c) and says so once", _facts.count("overtime_spilled"), 1)
	_ctx.spawner.elites[1].fall()
	_t.check("(c) a spilled pot fills and pays no more", not _bell.cash() and _bell.filled == 0 and not _bell.ring())


func _last_fall() -> void:
	_offer()
	_t.check("the bell takes three rings", _bell.ring() and _bell.ring() and _bell.ring() and not _bell.ring())
	for elite in _ctx.spawner.elites:
		elite.fall()
	_hit(5.0)
	_t.eq("(c) after the last fall a hit spills nothing", _pot(), ["offered", 3, 3])
	_t.check("(a) and the pot pays all three", _bell.cash() and _ctx.build.paid == [3], str(_ctx.build.paid))


func _ram() -> void:
	_offer()
	var at := _bell.prop_at("bell")
	# Away from the pot and the sluice.
	var out := Vector3(at.x, 0.0, at.z).normalized()
	await _roll(at)
	_t.eq("(b) a ram rings the bell", _bell.rings, 1)
	await _roll(at + out * (Overtime.BELL_CLEAR_M - 1.0))
	await _roll(at)
	_t.eq("(b) a bounce off it does not ring again", _bell.rings, 1)
	await _roll(at + out * (Overtime.BELL_CLEAR_M + 1.0))
	await _roll(at)
	_t.eq("(b) a ram from farther off does", _bell.rings, 2)


# The ball is there for longer than the bell's own pause between two touches.
func _roll(to: Vector3) -> void:
	_ctx.player.at = to
	for i in ceili((Overtime.TOUCH_GAP_S + 0.1) * Engine.physics_ticks_per_second):
		await physics_frame
