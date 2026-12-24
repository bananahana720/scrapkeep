# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# A ball that rolls through the water in the first Warden's yard throws that water and no brown dust. On the sand beside it,
# and on the lane before the gate has opened, it throws dust. In the first part only the open lane is wet.
# Plant, must turn this red: --plant-unasked (nobody asks the yard's water).
const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const MPS := 14.0
const ROLLS_S := 0.8

var t := T.new("dam_water_no_dust_test")
var game
var w
var d
var hz := 90


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	for rate in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _fight()
		await _first_part()
		await _pool()
	game.free()
	quit(t.verdict())


func _fight() -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	var view = w.get_node_or_null("GateWinch")
	if view == null:
		view = Winch.new()
		w.add_child(view)
		d.bind_winch(view)
		view.build(w)
	if T.plant_active("--plant-unasked"):
		view.find_child("YardGround", true, false).remove_from_group(WorldFx.WATERS)
	game.player.reset_to(game.ctx.terrain.drop_point(w.home.x, w.home.z - 78.0, 1.05), Vector3.ZERO)
	game.ctx.spawner.strike(w, "bolt", 1.0)
	await physics_frame


# Rolls away from the dam past x, z with the gates' clock held at `clock`, and says what it throws at the end.
func _throws(x: float, z: float, clock: float) -> String:
	var dust := game.find_child("Fx_roll_dust_0", true, false) as GPUParticles3D
	game.player.reset_to(game.ctx.terrain.drop_point(x, z + MPS * ROLLS_S, 1.05), Vector3.FORWARD * MPS)
	for i in int(ROLLS_S * hz):
		d.count.time = clock
		await physics_frame
	var splashes: bool = WorldFx.current.wake.any(func(p): return p.emitting)
	if WorldFx.on_water():
		return "water" if splashes and not dust.visible else "water with dust"
	return "dust" if dust.visible and not splashes else "nothing"


func _count(phase: int) -> void:
	d.count = Count.new()
	d.count.phase = phase
	d.count.duration = 60.0


# Runs one opening until the water has come far into the yard.
func _open() -> void:
	d.count.time = Count.COUNT - 0.8
	for i in 4 * hz:
		await physics_frame


func _first_part() -> void:
	var at := "%d Hz, first part, " % hz
	_count(1)
	t.eq(at + "before the gate opens its lane is dry", await _throws(0.0, 524.0, 1.0), "dust")
	_count(1)
	await _open()
	t.eq(at + "the open lane is water", await _throws(0.0, 524.0, d.count.time), "water")
	t.eq(at + "the yard beside it is dry", await _throws(-34.0, 524.0, d.count.time), "dust")


func _pool() -> void:
	var at := "%d Hz, second part, " % hz
	_count(2)
	for x in [0.0, 20.0, -24.0]:
		t.eq(at + "the pool is water at x %d" % x, await _throws(x, 526.0, -2.0), "water")
	t.eq(at + "the sand beyond its edge is dry", await _throws(41.0, 526.0, -2.0), "dust")
